# This file is part of Product Opener.
#
# Product Opener
# Copyright (C) 2011-2026 Association Open Food Facts
# Contact: contact@openfoodfacts.org
# Address: 21 rue des Iles, 94100 Saint-Maur des Fossés, France
#
# Product Opener is free software: you can redistribute it and/or modify
# it under the terms of the GNU Affero General Public License as
# published by the Free Software Foundation, either version 3 of the
# License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU Affero General Public License for more details.
#
# You should have received a copy of the GNU Affero General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

=head1 NAME

ProductOpener::KnowledgePanelsContribution - Generate knowledge panels around contribution

=head1 SYNOPSIS

This is a subpart of Knowledge Panels where we concentrate around contribution information

=cut

package ProductOpener::KnowledgePanelsTags;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

use Log::Any qw($log);

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		&create_tag_knowledge_panels
	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::KnowledgePanels
	qw(create_panel_from_json_template add_taxonomy_properties_in_target_languages_to_object remove_backticks);
use ProductOpener::Tags
	qw(canonicalize_taxonomy_tag cc_to_country display_taxonomy_tag_name get_knowledge_content get_property get_tag_with_parents get_tag_direct_children cmp_taxonomy_tags_alphabetically);
use ProductOpener::Packaging qw(load_categories_packagings_materials_stats);
use ProductOpener::PackagerCodes qw(%packager_codes);
use ProductOpener::Stats qw(%categories_stats_per_country);
use ProductOpener::ProductsFeatures qw/feature_enabled/;
use ProductOpener::Display qw/data_to_display_nutrition_table generate_query_cache_key get_packager_code_coordinates/;
use ProductOpener::Data qw/can_use_off_query execute_aggregate_tags_query/;
use ProductOpener::Cache qw/get_cache_results set_cache_results/;
use ProductOpener::RequestStats qw/set_request_stats_time_start set_request_stats_time_end/;
use ProductOpener::Lang qw/lang_in_other_lc/;
use ProductOpener::Orgs qw/org_name retrieve_org/;

use Encode;
use Scalar::Util qw(looks_like_number);
use Data::DeepAccess qw(deep_get deep_exists);

=head2 create_tag_knowledge_panels ($tag_ref, $target_lc, $target_cc, $options_ref, $tagtype, $canon_tagid)

Create all knowledge panels for a tag, with strings (descriptions, recommendations etc.)
in a specific language, and return them in an array of panels.

=head3 Arguments

=head4 tag reference $tag_ref

Hash structure for the tag. Can be empty. Will be used to return the panels.

=head4 language code $target_lc (or "data")

Returned panels contain both data and strings intended to be displayed to users.
This parameter sets the desired language for the user facing strings.

If $target_lc is equal to "data", no strings are returned.

=head4 country code $target_cc

Needed for some country specific panels like the Environmental-Score.

=head4 options $options_ref

Defines how some panels should be created (or not created)

- deactivate_[panel_id] : do not create a default panel -- currently unimplemented
- activate_[panel_id] : create an on demand panel -- currently only for physical_activities, related_categories and nova_unknown panels

=head4 tag type $tagtype

=head4 canonical tagid $canon_tagid

=head3 Return values

Panels are returned in the "knowledge_panels_[$target_lc]" hash of the tag reference
passed as input.

=cut

sub create_tag_knowledge_panels ($tag_ref, $target_lc, $target_cc, $options_ref, $tagtype, $canon_tagid, $request_ref) {

	$log->debug("create knowledge panels for tag",
		{tagtype => $tagtype, tagid => $canon_tagid, target_lc => $target_lc})
		if $log->is_debug();

	# Initialize panels

	$tag_ref->{"knowledge_panels_" . $target_lc} = {};

	my @panels = ();
	if ($tagtype eq "categories") {
		if (feature_enabled("nutrition")) {
			my $created
				= create_category_nutrition_stats_panel($tag_ref, $target_lc, $target_cc, $options_ref, $canon_tagid,
				$request_ref);
			push(@panels, $created) if $created;
		}

		my $created
			= create_category_packagings_materials_panel($tag_ref, $target_lc, $target_cc, $options_ref, $canon_tagid,
			$request_ref);
		push(@panels, $created) if $created;

		if ($options_ref->{activate_knowledge_panel_related_categories}) {
			$created
				= create_category_related_categories_panel($tag_ref, $target_lc, $target_cc, $options_ref,
				$canon_tagid, $request_ref);
			push(@panels, $created) if $created;
		}
	}
	elsif ( ($tagtype eq "nova_groups")
		and ($canon_tagid eq "en:unknown")
		and $options_ref->{activate_knowledge_panel_nova_unknown})
	{
		create_panel_from_json_template("nova_unknown", "api/knowledge-panels/tags/nova_groups/nova_unknown.tt.json",
			{}, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);
		push(@panels, "nova_unknown");
	}
	elsif ($tagtype eq "emb_codes") {
		my $created
			= create_packager_code_panel($tag_ref, $target_lc, $target_cc, $options_ref, $canon_tagid, $request_ref);
		push(@panels, $created) if $created;
	}
	elsif (($tagtype eq "additives") and $options_ref->{knowledge_panels_includes}->("additive_facts")) {
		my $created
			= create_additive_facts_panel($tag_ref, $target_lc, $target_cc, $options_ref, $canon_tagid, $request_ref);
		push(@panels, $created) if $created;
	}
	elsif ( ($tagtype =~ /^(users|correctors|editors|informers|photographers|checkers)$/)
		and ($canon_tagid =~ /^org-(.+)$/)
		and $options_ref->{knowledge_panels_includes}->("org_profile"))
	{
		my $created = create_org_profile_panel($tag_ref, $target_lc, $target_cc, $options_ref, $1, $request_ref);
		push(@panels, $created) if $created;
	}
	if (@panels) {
		my $panel_data_ref = {tags_panels => \@panels};
		# Create the root panel that contains the panels we want to show directly on the tag page
		create_panel_from_json_template("root", "api/knowledge-panels/tags/root.tt.json",
			$panel_data_ref, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);

		$log->debug("created tag knowledge panels",
			{tagtype => $tagtype, tagid => $canon_tagid, target_lc => $target_lc, panels => \@panels})
			if $log->is_debug();
	}

	return !!@panels;
}

sub create_category_nutrition_stats_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $category_id, $request_ref) {

	my $created;

	my $categories_stats_ref = $categories_stats_per_country{$request_ref->{cc}};

	$log->debug("checking if this category has stored statistics",
		{cc => $request_ref->{cc}, category_id => $category_id})
		if $log->is_debug();

	if ((defined $categories_stats_ref) and (deep_exists($categories_stats_ref, $category_id, "stats"))) {

		$log->debug(
			"statistics found for the tag, adding stats to description",
			{cc => $request_ref->{cc}, category_id => $category_id}
		) if $log->is_debug();

		my $panel_data_ref
			= data_to_display_nutrition_table($categories_stats_ref->{$category_id}, undef, $request_ref);
		$panel_data_ref->{subtitle} = sprintf(
			lang_in_other_lc($target_lc, "nutrition_data_average"),
			$categories_stats_ref->{$category_id}{n},
			display_taxonomy_tag_name($target_lc, "categories", $category_id),
			$categories_stats_ref->{$category_id}{count}
		);

		create_panel_from_json_template("nutrition_facts_table",
			"api/knowledge-panels/health/nutrition/nutrition_facts_table.tt.json",
			$panel_data_ref, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);

		$created = "nutrition_facts_table";
	}
	return $created;
}

=head2 create_category_packagings_materials_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $category_idf, $request_ref)

Creates a knowledge panel to show the packagings materials stats of a category

=head3 Arguments

=head4 category id $category_id

Canonical category id.

=head4 tag reference $tag_ref

Data about the tag, will store the knowledge panel.

=head4 language code $target_lc

Returned attributes contain both data and strings intended to be displayed to users.
This parameter sets the desired language for the user facing strings.

=head4 country code $target_cc

=cut

sub create_category_packagings_materials_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $category_id,
	$request_ref)
{

	my $created;

	my $categories_packagings_materials_stats_ref = load_categories_packagings_materials_stats();
	my $country = canonicalize_taxonomy_tag("en", "countries", $target_cc);

	$log->debug("create_category_packagings_materials_panel - start",
		{target_lc => $target_lc, target_cc => $target_cc, country => $country, category_id => $category_id})
		if $log->is_debug();

	my $categories_ref
		= deep_get($categories_packagings_materials_stats_ref, "countries", $country, "categories", $category_id);
	if ($categories_ref) {
		my $panel_data_ref = {
			category_id => $category_id,
			materials => $categories_ref->{materials},
		};
		create_panel_from_json_template("packagings_materials",
			"api/knowledge-panels/tags/categories/packagings_materials.tt.json",
			$panel_data_ref, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);
		$created = "packagings_materials";
	}

	$log->debug("create_category_packagings_materials_panel - end", {created => $created})
		if $log->is_debug();

	return $created;
}

=head2 create_category_related_categories_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $category_id, $request_ref)

Creates a panel listing the parents of the category, and its direct children with their number of products.

The panel is not created if the category has neither parents nor children with products,
or if the product counts could not be retrieved.

=cut

sub create_category_related_categories_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $category_id,
	$request_ref)
{

	my @parents = get_tag_with_parents("categories", $category_id);
	shift @parents;

	my %is_child = map {$_ => 1} get_tag_direct_children("categories", $category_id);

	my @children = ();
	if (%is_child) {
		my $counts_ref = get_children_product_counts($category_id, \%is_child, $request_ref);
		if (not defined $counts_ref) {
			return;
		}
		@children = map {{id => $_, count => $counts_ref->{$_}}} sort {
			($counts_ref->{$b} <=> $counts_ref->{$a})
				|| cmp_taxonomy_tags_alphabetically("categories", $target_lc, $a, $b)
		} keys %{$counts_ref};
	}

	if (not(@parents or @children)) {
		return;
	}

	create_panel_from_json_template(
		"related_categories",
		"api/knowledge-panels/tags/categories/related_categories.tt.json",
		{parents => \@parents, children => \@children},
		$tag_ref, $target_lc, $target_cc, $options_ref, $request_ref
	);

	return "related_categories";
}

# Field with the packager's name, then the fields of each address part, in each country's packager codes data
my %packager_code_fields = (
	be => ["denomination", "street_address", "city"],
	ch => ["firmenname", "company_street", "company_city"],
	de => ["name_des_betriebs", "strasse", "ort"],
	ee => ["tegevuskoha_nimi", "tegevuskoha_aadress"],
	es => ["razon_social", "dom_indl", "localidad", "provincia"],
	fi => ["laitoksen_nimi", "kayntiosoite", "postinumero postitoimipaikka"],
	fr => ["raison_sociale_enseigne_commerciale", "adresse", "code_postal commune"],
	hr => ["approved_establishment", "street_address", "town_and_postal_code"],
	lt => ["name_of_establishment", "adress", "region"],
	rs => ["name", "place", "region"],
	se => ["namn", "postadress"],
	sk => ["nazov", "mesto", "okres"],
	uk => ["name", "district", "local_authority"],
);

=head2 create_packager_code_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $packager_code, $request_ref)

Creates a panel with the name and address of the packager, and a link to its location on OpenStreetMap.

The panel is not created if the packager code is unknown, or has no name or address.

=cut

sub create_packager_code_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $packager_code, $request_ref) {

	my $data_ref = $packager_codes{$packager_code} or return;

	my $join_fields = sub ($fields) {
		my $value = join(" ", grep {defined $_ and /\S/} @$data_ref{split(/ /, $fields)});
		# backticks delimit strings in panel templates, and the title must be a single line
		$value =~ tr/`/'/;
		$value =~ s/\s+/ /g;
		$value =~ s/^ | $//g;
		return $value;
	};
	my ($name_field, @address_parts) = @{$packager_code_fields{$data_ref->{cc}} // ["name", "address"]};
	my $name = $join_fields->($name_field);
	my $address = join(", ", grep {$_ ne ""} map {$join_fields->($_)} @address_parts);
	return if ($name eq "") or ($address eq "");

	my ($lat, $lng) = get_packager_code_coordinates($packager_code);
	my $panel_data_ref = {
		name => $name,
		address => $address,
		country => cc_to_country($data_ref->{cc}),
		siret => $data_ref->{siret},
	};
	# some packager codes have empty coordinates
	if (looks_like_number($lat) and looks_like_number($lng)) {
		$panel_data_ref->{lat} = $lat + 0.0;
		$panel_data_ref->{lng} = $lng + 0.0;
	}

	create_panel_from_json_template("packager_code", "api/knowledge-panels/tags/emb_codes/packager_code.tt.json",
		$panel_data_ref, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);

	return "packager_code";
}

=head2 create_additive_facts_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $additive_id, $request_ref)

Creates a panel with facts about the additive from the additives taxonomy:
description, functions and their purpose, vegan and vegetarian status, and links to Wikipedia and its EFSA evaluation.

The panel is not created if the additive has none of these facts.

=cut

sub create_additive_facts_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $additive_id, $request_ref) {

	my $target_lcs_ref = [$target_lc];
	if ($target_lc ne "en") {
		push @$target_lcs_ref, "en";
	}

	my $panel_data_ref = {
		additive_id => $additive_id,
		additive_description => scalar get_knowledge_content("additives", $additive_id, $target_lc, $target_cc),
		evaluation => scalar get_property("additives", $additive_id, "efsa_evaluation:en"),
		evaluation_date => scalar get_property("additives", $additive_id, "efsa_evaluation_date:en"),
		evaluation_url => scalar get_property("additives", $additive_id, "efsa_evaluation_url:en"),
	};

	add_taxonomy_properties_in_target_languages_to_object($panel_data_ref, "additives", $additive_id,
		["wikipedia_url", "wikipedia_title", "wikipedia_abstract", "wikipedia"],
		$target_lcs_ref);

	my $classes = get_property("additives", $additive_id, "additives_classes:en");
	if (defined $classes) {
		$panel_data_ref->{classes} = [];
		foreach my $class (split(/\s*,\s*/, $classes)) {
			my $class_ref = {id => $class};
			add_taxonomy_properties_in_target_languages_to_object($class_ref, "additives_classes", $class,
				["description"], $target_lcs_ref);
			push(@{$panel_data_ref->{classes}}, $class_ref);
		}
	}

	my %diet_tags = (yes => "", no => "non-", maybe => "maybe-");
	foreach my $diet ("vegan", "vegetarian") {
		my $value = get_property("additives", $additive_id, "$diet:en");
		next if not defined $value;
		$panel_data_ref->{$diet} = "en:" . $diet_tags{$value} . $diet if exists $diet_tags{$value};
	}

	if (not grep {defined $panel_data_ref->{$_}}
		qw(additive_description wikipedia_abstract wikipedia_url wikipedia classes vegan vegetarian evaluation))
	{
		return;
	}

	create_panel_from_json_template("additive_facts", "api/knowledge-panels/tags/additives/additive_facts.tt.json",
		$panel_data_ref, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);

	return "additive_facts";
}

=head2 create_org_profile_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $org_id, $request_ref)

Creates a panel with the official site and the customer and commercial service contacts of an organization.

The panel is not created if the organization does not exist or has none of these.

=cut

sub create_org_profile_panel ($tag_ref, $target_lc, $target_cc, $options_ref, $org_id, $request_ref) {

	my $org_ref = retrieve_org($org_id) or return;

	# links are typed in by the organization: only web links, "www.example.com" gets https:// added
	my $web_link = sub ($url) {
		$url = $url // "";
		$url =~ s/^\s+|\s+$//g;
		return remove_backticks($url) if $url =~ /^https?:\/\/[^\s"'<>]+$/i;
		return remove_backticks("https://$url") if $url =~ /^[a-z0-9-]+(\.[a-z0-9-]+)+(\/[^\s"'<>]*)?$/i;
		return;
	};

	my $panel_data_ref = {name => remove_backticks(org_name($org_ref)), contacts => []};
	if (my $link = $web_link->($org_ref->{link})) {
		$panel_data_ref->{link} = $link;
	}
	foreach my $contact ("customer_service", "commercial_service") {
		my $contact_ref = $org_ref->{$contact} or next;
		my %fields = map {$_ => remove_backticks($contact_ref->{$_})}
			grep {($contact_ref->{$_} // "") ne ""} qw(name address email phone info);
		if (my $link = $web_link->($contact_ref->{link})) {
			$fields{link} = $link;
		}
		push(@{$panel_data_ref->{contacts}}, {id => $contact, %fields}) if %fields;
	}
	return if (not $panel_data_ref->{link}) and (not @{$panel_data_ref->{contacts}});

	create_panel_from_json_template("org_profile", "api/knowledge-panels/tags/orgs/org_profile.tt.json",
		$panel_data_ref, $tag_ref, $target_lc, $target_cc, $options_ref, $request_ref);

	return "org_profile";
}

sub get_children_product_counts ($category_id, $is_child_ref, $request_ref) {

	my %match = (categories_tags => $category_id);
	if ((defined $request_ref->{country}) and ($request_ref->{cc} ne 'world')) {
		$match{countries_tags} = $request_ref->{country};
	}

	my $aggregate_parameters = [
		{"\$match" => \%match},
		{"\$unwind" => "\$categories_tags"},
		{"\$group" => {"_id" => "\$categories_tags", "count" => {"\$sum" => 1}}}
	];

	my $key = generate_query_cache_key("related_categories", $aggregate_parameters, $request_ref);
	my $data_debug = '';
	my $counts_ref = get_cache_results($key, \$data_debug);
	if (defined $counts_ref) {
		return $counts_ref;
	}

	my $results;
	if (can_use_off_query(\$data_debug)) {
		set_request_stats_time_start($request_ref->{stats}, "off_query_related_categories");
		$results = eval {execute_aggregate_tags_query($aggregate_parameters)};
		set_request_stats_time_end($request_ref->{stats}, "off_query_related_categories");
	}

	if (ref($results) ne 'ARRAY') {
		$log->warn("related categories: no aggregate results", {category_id => $category_id, error => $@})
			if $log->is_warn();
		return;
	}

	$counts_ref = select_children_counts($results, $is_child_ref);
	set_cache_results($key, $counts_ref, \$data_debug);

	return $counts_ref;
}

sub select_children_counts ($results_ref, $is_child_ref) {

	return {map {$_->{_id} => $_->{count}} grep {$is_child_ref->{$_->{_id}}} @{$results_ref}};
}

1;
