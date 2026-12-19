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

=encoding UTF-8

=head1 NAME

ProductOpener::Tags - multilingual tags taxonomies (hierarchies of tags)

=head1 SYNOPSIS

C<ProductOpener::Tags> provides functions to build multilingual tags taxonomies from source files,
to use those taxonomies to canonicalize lists of tags, and to display them in different languages.

    use ProductOpener::Tags qw/:all/;

..


=head1 DESCRIPTION

..

=cut

package ProductOpener::Tags;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		&init_taxonomies
		&retrieve_tags_taxonomy
		&init_languages
		&load_knowledge_content

		&canonicalize_tag
		&display_tag
		&canonicalize_tag_link

		&sanitize_taxonomy_line

		&is_a
		&get_taxonomy_tag_level
		&get_taxonomy_tag_depth

		&get_property
		&get_property_with_fallbacks
		&get_inherited_property
		&get_property_from_tags
		&get_inherited_property_and_matching_tag
		&get_inherited_property_from_tags
		&get_matching_regexp_property_from_tags
		&get_inherited_properties
		&get_tags_grouped_by_property
		&canonicalize_allergens_taxonomy_tag

		%tags_images
		%tags_texts
		%level
		%special_tags
		%translations_from

		&gen_tags_hierarchy_taxonomy
		&gen_ingredients_tags_hierarchy_taxonomy
		&display_tags_hierarchy_taxonomy

		&build_tags_taxonomy
		&build_all_taxonomies
		&list_taxonomy_tags_in_language

		&canonicalize_taxonomy_tag
		&canonicalize_taxonomy_tag_or_die
		&exists_taxonomy_entry
		&canonicalize_taxonomy_tag_linkeddata
		&canonicalize_taxonomy_tag_weblink
		&canonicalize_taxonomy_tag_link
		&exists_taxonomy_tag
		&display_taxonomy_tag
		&display_taxonomy_tag_name
		&display_taxonomy_tag_link
		&get_taxonomy_tag_and_link_for_lang
		&taxonomy_display_name

		&get_tag_image

		&display_tag_name
		&display_tag_link
		&display_tags_list
		&display_tag_and_parents_taxonomy
		&display_parents_and_children
		&display_tags_hierarchy
		&export_tags_hierarchy

		&init_tags_texts
		&get_knowledge_content
		&get_city_code
		%emb_codes_cities
		%emb_codes_geo
		&init_emb_codes

		%tags_fields
		%writable_tags_fields
		@writable_tags_fields_list
		%users_tags_fields
		%taxonomy_fields
		@drilldown_fields
		%language_fields

		%properties

		%language_codes

		%country_names
		%country_codes
		%country_codes_reverse
		%country_languages

		%loaded_taxonomies

		%stopwords
		%synonyms_for
		%just_synonyms
		%translations_to

		%Languages

		&country_to_cc
		&cc_to_country

		&add_user_translation
		&translation_value_is_valid
		&load_users_translations_for_lc
		&add_users_translations_to_taxonomy

		&remove_stopwords_from_start_or_end_of_string
		&remove_stopwords
		&remove_plurals
		&get_lc_tagid

		&generate_tags_taxonomy_extract

		&get_all_taxonomy_entries
		&get_taxonomy_tag_synonyms

		&generate_regexps_matching_taxonomy_stopwords
		&generate_regexps_matching_taxonomy_entries
		&get_taxonomy_entry_synonyms_regexps
		&join_regexps_longest_first

		&cmp_taxonomy_tags_alphabetically

		&cached_display_taxonomy_tag

		&create_property_to_tag_mapping_table

		&get_taxonomy_tag_path
		&get_tag_with_parents
		&get_tag_direct_children

		&get_minimal_tags_subset
		&gen_tags_list_with_parents
		&get_taxonomyid

	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::Store qw/:all/;
use ProductOpener::Config qw/:all/;
use ProductOpener::Paths qw/%BASE_DIRS ensure_dir_created_or_die get_files_for_taxonomy get_path_for_taxonomy_file/;
use ProductOpener::Lang qw/$lc  %Lang %tag_type_plural %tag_type_singular lang/;
use ProductOpener::Text qw/normalize_percentages regexp_escape/;
use ProductOpener::PackagerCodes qw/localize_packager_code normalize_packager_codes/;
use ProductOpener::Texts qw/$lang_dir/;
use ProductOpener::HTTP qw/create_user_agent/;
use ProductOpener::PackagerCodes qw/$ec_code_regexp/;

use Clone qw(clone);
use List::MoreUtils qw(uniq);

use URI::Escape::XS;
use List::Util qw(first);
use Log::Any qw($log);
use Digest::SHA1;
use File::Copy;
use MIME::Base64 qw(encode_base64);
use POSIX qw(strftime);
use Encode;
use IO::Compress::Gzip qw(gzip $GzipError);
use IO::Uncompress::AnyInflate qw(anyinflate $AnyInflateError);

use GraphViz2;
use JSON::MaybeXS;

use Data::DeepAccess qw(deep_get deep_exists deep_set);

binmode STDERR, ":encoding(UTF-8)";

=head1 GLOBAL VARIABLES

=cut

=head2 %tags_fields

This defines which are the fields that are list of values.
To this initial list, taxonomized fields will be added by retrieve_tags_taxonomy

=cut

# Fields that are tags
%tags_fields = (
	packaging => 1,
	brands => 1,
	categories => 1,
	labels => 1,
	origins => 1,
	manufacturing_places => 1,
	emb_codes => 1,
	allergens => 1,
	traces => 1,
	purchase_places => 1,
	stores => 1,
	countries => 1,
	states => 1,
	codes => 1,
	debug => 1,
	environment_impact_level => 1,
	storage_conditions_tags => 1,
	data_sources => 1,
	teams => 1,
	categories_properties => 1,
	owners => 1,
	environmental_score => 1,
	# users tags:
	editors => 1,
	photographers => 1,
	informers => 1,
	checkers => 1,
	correctors => 1,
	weighers => 1,
);

# Writable tags fields that can be written directly (e.g. categories, labels) and that are not derived from other fields (e.g. states)
%writable_tags_fields = (
	brands => 1,
	categories => 1,
	labels => 1,
	origins => 1,
	manufacturing_places => 1,
	emb_codes => 1,
	allergens => 1,
	traces => 1,
	purchase_places => 1,
	stores => 1,
	countries => 1,
);
@writable_tags_fields_list = sort keys %writable_tags_fields;

# Fields that are tags related to users
%users_tags_fields = (
	editors => 1,
	photographers => 1,
	informers => 1,
	checkers => 1,
	correctors => 1,
	weighers => 1,
);

# Fields, that is property, that have an associated taxonomy
# most of the time it associate the taxonomy name with itself,
# but their might be other property refering to a taxonomy under an other name
%taxonomy_fields = ();    # populated by retrieve_tags_taxonomy and init_taxonomies

# Fields that can have different values by language
%language_fields = (
	front_image => 1,
	ingredients_image => 1,
	nutrition_image => 1,
	packaging_image => 1,
	product_name => 1,
	abbreviated_product_name => 1,
	generic_name => 1,
	ingredients_text => 1,
	conservation_conditions => 1,
	other_information => 1,
	packaging_text => 1,
	recycling_instructions_to_recycle => 1,
	recycling_instructions_to_discard => 1,
	producer => 1,
	origin => 1,
	preparation => 1,
	warning => 1,
	recipe_idea => 1,
	customer_service => 1,
	product_infocard => 1,
	ingredients_infocard => 1,
	nutrition_infocard => 1,
	environment_infocard => 1,
);

%stopwords = ();
%just_synonyms = ();

my %just_tags = ();    # does not include synonyms that are only synonyms
my %synonyms = ();
%synonyms_for = ();
my %synonyms_for_extended = ();
%translations_from = ();
%translations_to = ();
%level = ();    # level of a tag is the maximum length of the chain of children from that tag to a leaf
my %direct_parents = ();
# depth of a tag is the maximum length of the chain of parents from that tag to a root, computed on demand
my %depth = ();
my %direct_children = ();
my %all_parents = ();
my %root_entries = ();

%properties = ();

%tags_images = ();
%tags_texts = ();

my %cities;

my $logo_height = 90;

=head1 FUNCTIONS

=cut

sub get_property ($tagtype, $canon_tagid, $property) {

	if ((exists $properties{$tagtype}{$canon_tagid}) and (exists $properties{$tagtype}{$canon_tagid}{$property})) {
		return $properties{$tagtype}{$canon_tagid}{$property};
	}
	else {
		return;
	}
}

sub get_property_with_fallbacks ($tagtype, $tagid, $property, $fallback_lcs = ["xx", "en"]) {

	my $property_value = get_property($tagtype, $tagid, $property);
	if (!defined $property_value) {
		# is it language dependent ?
		if ($property =~ /(.+):..$/) {
			my $bare_name = $1;
			# try fallbacks
			foreach my $lc (@$fallback_lcs) {
				$property_value = get_property($tagtype, $tagid, "$bare_name:$lc");
				last if defined $property_value;
			}
		}
	}
	return $property_value;
}

sub get_inherited_property ($tagtype, $canon_tagid, $property) {

	my ($value, $matching_tagid) = get_inherited_property_and_matching_tag($tagtype, $canon_tagid, $property);
	return $value;
}

sub get_inherited_property_and_matching_tag ($tagtype, $canon_tagid, $property) {

	my @parents = ($canon_tagid);
	my %seen = ();

	foreach my $tagid (@parents) {
		if (not defined $tagid) {
			$log->warn("undefined parent for tag", {parent_tagid => $tagid, canon_tagid => $canon_tagid})
				if $log->is_warn();
		}
		else {
			defined $seen{$tagid} and next;
			$seen{$tagid} = 1;
			my $property_value = deep_get(\%properties, $tagtype, $tagid, $property);
			if (defined $property_value) {

				if ($property_value eq "undef") {
					# stop the propagation to parents of this tag, but continue with other parents
				}
				else {
					#Return only one occurence of the property if several are defined in ingredients.txt
					return ($property_value, $tagid);
				}
			}
			elsif (exists $direct_parents{$tagtype}{$tagid}) {
				# check if one of the parents has the property
				push @parents, sort keys %{$direct_parents{$tagtype}{$tagid}};
			}
		}
	}
	return (undef, undef);
}

=head2 get_property_from_tags ($tagtype, $tags_ref, $property)

Return the value of a property for the first tag of a list that has this property.

=head3 Parameters

=head4 $tagtype

=head4 $tags_ref Reference to a list of tags

=head4 $property

=cut

sub get_property_from_tags ($tagtype, $tags_ref, $property) {

	my $value;
	if (defined $tags_ref) {
		foreach my $tagid (@$tags_ref) {
			$value = get_property($tagtype, $tagid, $property);
			last if defined $value;
		}
	}
	return $value;
}

=head2 get_inherited_property_from_tags ($tagtype, $tags_ref, $property)

Return the value of an inherited property for the first tag of a list that has this property, and the corresponding matching tag.

=head3 Parameters

=head4 $tagtype

=head4 $tags_ref Reference to a list of tags

=head4 $property

=head3 Return values

=head4 $property_value

=head4 $matching_tagid

=cut

sub get_inherited_property_from_tags ($tagtype, $tags_ref, $property) {

	my $value;
	my $matching_tagid;
	if (defined $tags_ref) {
		foreach my $tagid (@$tags_ref) {
			$value = get_inherited_property($tagtype, $tagid, $property);
			if (defined $value) {
				$matching_tagid = $tagid;
				last;
			}
		}
	}
	return ($value, $matching_tagid);
}

=head2 get_matching_regexp_property_from_tags ($tagtype, $tags_ref, $property, $regexp)

Return the value of a property for the first tag of a list that has this property that matches the regexp.

=head3 Parameters

=head4 $tagtype

=head4 $tags_ref Reference to a list of tags

=head4 $property

=head4 $regexp

=cut

sub get_matching_regexp_property_from_tags ($tagtype, $tags_ref, $property, $regexp) {

	my $matching_value;
	if (defined $tags_ref) {
		foreach my $tagid (@$tags_ref) {
			my $value = get_property($tagtype, $tagid, $property);
			if ((defined $value) and ($value =~ /$regexp/)) {
				$matching_value = $value;
				last;
			}
		}
	}
	return $matching_value;
}

=head2 get_inherited_properties ($tagtype, $canon_tagid, $properties_names_ref, $fallback_lcs = ["xx", "en"]) {

Try to get a set of properties for a tag by exploring the taxonomy (using parents).

This methods take into account if a property is defined as "undef"
(but it cuts value only for the considered branch
and might still lead to a value if there are multiple parents branches).

B<Warning:> The algorithm is a bit rough and my not work as you would expect on a DAG.
It does not (currently) respect exploration of nodes that joins from multiple parent
(in those case you would expect to first explore children from both branches).
If we want to change the algorithm for this to work we should first explore parents,
and then decide the order, but this methods is more eager to save time.

=head3 Parameters

=head4 $tagtype - str, name of taxonomy

=head4 $canon_tagid - tag id for which we want properties

=head4 $properties_names - ref to a list of property name

=head4 $fallback_lcs - fallback language code to try

If may search a description:fr but if fallback is ['xx', 'en']
and we find a description:xx or description:en property we will use this value.

=head3 Return

A ref to a hashmap where keys are property names and values are found value.
If a property name is not present it means it was not found.

=cut

sub get_inherited_properties ($tagtype, $canon_tagid, $properties_names_ref, $fallback_lcs = ["xx", "en"]) {

	my @parents = ([0, $canon_tagid]);
	my @fallback_langs = @$fallback_lcs;
	my %seen = ($canon_tagid => 1);
	my %found_properties = ();
	# we have to handle properties that explicitely have "undef" as value
	# we will do it by retaining and propagating this undef value for each target tagid
	my %undef_properties = ();
	my %unfound_properties = ();
	foreach my $property (@{$properties_names_ref}) {
		$unfound_properties{$property} = 1;
	}

	while (scalar @parents) {
		my ($depth, $tagid) = @{shift @parents};
		if (not defined $tagid) {
			$log->warn("undefined parent for tag", {parent_tagid => $tagid, canon_tagid => $canon_tagid})
				if $log->is_warn();
		}
		else {
			# harvest properties
			foreach my $property (keys %unfound_properties) {
				my $property_value = deep_get(\%properties, $tagtype, $tagid, $property);
				if (!defined $property_value) {
					# is it language dependent ?
					if ($property =~ /(.+):..$/) {
						my $bare_name = $1;
						# try fallbacks
						foreach my $lang (@fallback_langs) {
							$property_value = deep_get(\%properties, $tagtype, $tagid, "$bare_name:$lang");
							last if defined $property_value;
						}
					}
				}
				if (defined $property_value) {
					# skip if propagation by a previous children with "undef" value
					next if defined $undef_properties{$tagid} && defined $undef_properties{$tagid}{$property};
					if ($property_value eq "undef") {
						# stop the propagation to parents of this tag, but continue with other parents
						defined $undef_properties{$tagid} or $undef_properties{$tagid} = {};
						$undef_properties{$tagid}{$property} = 1;
					}
					else {
						#Return only one occurence of the property if several are defined in ingredients.txt
						$found_properties{$property} = $property_value;
						delete $unfound_properties{$property};
					}
				}
			}
			# add parents to the search ?
			my $propagate = 0;
			if (exists $direct_parents{$tagtype}{$tagid}) {
				if (!defined $unfound_properties{$tagid}) {
					$propagate = scalar %unfound_properties;
				}
				else {
					# check if we have at least one unfound property which not "undef"
					for my $property (keys %unfound_properties) {
						if (!defined $unfound_properties{$tagid}{$property}) {
							$propagate = 1;
							last;
						}
					}
				}
			}

			if ($propagate) {
				# propagate search to parents
				foreach my $parent (keys %{$direct_parents{$tagtype}{$tagid}}) {
					if (!defined $seen{$parent}) {
						$seen{$parent} = 1;
						push @parents, [$depth + 1, $parent];
					}
					# propagate undef, we merge with maybe existing items
					if (defined $undef_properties{$tagid}) {
						defined $undef_properties{$parent} or $undef_properties{$parent} = {};
						foreach my $property (keys %{$undef_properties{$tagid}}) {
							$undef_properties{$parent}{$property} = 1;
						}
					}
				}

				# sort parents, lower depth first, name second
				@parents = sort {(@$a[0] <=> @$b[0]) || (@$a[1] cmp @$b[1])} @parents;
			}

			# no need to keep undef_properties for $tagid
			delete $undef_properties{$tagid} if defined $undef_properties{$tagid};
		}
	}
	return \%found_properties;
}

=head2 get_tags_grouped_by_property ($tagtype, $tagids_ref, $prop_name, $props_ref, $inherited_props_ref, $fallback_lcs = ["xx", "en"])

Retrieve properties of a series of tags given in C<$tagids_ref>
and return them, but grouped by C<$prop_name>,
also fetching C<$props_ref> and C<$inherited_props_ref>

=head3 Return

A ref to a hashmap, where keys are property C<$prop_name> values,
and values are in turn hashmaps where keys are tag ids,
and values are a hashmap with of properties and their values.

Tags with undefined property are with group under "undef" value.

=head4 Example

we asks for quality tags, grouped by fix_action, while getting descriptions
{
	"add_nutrition_facts" => {
		"en:kcal-does-not-match-other-nutrients" => {
			"description:en" => "Kcal is not matching value computed from other nutriments"
		},
		"en:kcal-does-not-match-kj" => {
			"description:en" => "Kcal is not matching kJ value"
		},
	},
	"add_categories" =>
	{
		"en:detected-category-baby-milk" {
			"description:en" => "Detected category … may be missing baby milks"
		}
	}
}

=cut

sub get_tags_grouped_by_property ($tagtype, $tagids_ref, $prop_name, $props_ref, $inherited_props_ref,
	$fallback_lcs = ["xx", "en"])
{
	my @tagids = @{$tagids_ref};
	my @props_to_fetch = (@{$inherited_props_ref});
	push @props_to_fetch, $prop_name;

	my $grouped_tags = {};

	foreach my $tagid (@tagids) {
		my $found_ref = get_inherited_properties($tagtype, $tagid, \@props_to_fetch);
		my $prop_value = $found_ref->{$prop_name} // "undef";
		delete $found_ref->{$prop_name} if defined $found_ref->{$prop_name};
		defined $grouped_tags->{$prop_value} or $grouped_tags->{$prop_value} = {};
		# properties only on first level
		foreach my $property (@$props_ref) {
			my $value = get_property_with_fallbacks($tagtype, $tagid, $property, $fallback_lcs);
			if (defined $value) {
				$found_ref->{$property} = $value;
			}
		}
		$grouped_tags->{$prop_value}{$tagid} = $found_ref;
	}

	return $grouped_tags;
}

# Determine if a tag is a child of another tag (or the same tag)
# assume tags are already canonicalized
sub is_a ($tagtype, $child, $parent) {

	if (not defined $tagtype) {
		$log->error("is_a() function called with undefined $tagtype: should not happen",
			{child => $child, parent => $parent})
			if $log->is_error();
		return 0;
	}

	#$log->debug("is_a", { tagtype => $tagtype, child => $child, parent => $parent }) if $log->is_debug();

	my $found = 0;

	if ($child eq $parent) {
		$found = 1;
	}
	elsif ( (defined $all_parents{$tagtype})
		and (defined $all_parents{$tagtype}{$child}))
	{

		#$log->debug("is_a - parents found") if $log->is_debug();

		foreach my $tagid (@{$all_parents{$tagtype}{$child}}) {
			#$log->debug("is_a - comparing parents", {tagid => $tagid}) if $log->is_debug();
			if ($tagid eq $parent) {
				$found = 1;
				last;
			}
		}
	}

	return $found;
}

=head2 get_taxonomy_tag_level ($tagtype, $tagid)

Determine the taxonomy level (height) of a tag: the length of the longest chain of children
from the tag to a leaf. Leaves have level 1, and broader tags have higher levels
(e.g. en:plant-based-foods has a higher level than en:mueslis).
Returns 0 if the tag is not in the taxonomy.

To measure how specific a tag is, use get_taxonomy_tag_depth() instead.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tagid

The tag id for which we want to get the taxonomy level.

=cut

sub get_taxonomy_tag_level ($tagtype, $tagid) {
	return $level{$tagtype}{$tagid} // 0;
}

=head2 get_taxonomy_tag_depth ($tagtype, $tagid)

Determine the taxonomy depth of a tag: the length of the longest chain of parents
from the tag to a root entry. Root entries have depth 1, their children have depth 2, etc.
If a tag has multiple direct parents, its depth is the maximum of the depths of its parents + 1.

This is the counterpart of get_taxonomy_tag_level(): higher means more specific
(e.g. en:mueslis has a higher depth than en:plant-based-foods).

Depths are computed from the direct parents when first requested, and cached.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tagid

The canonical tag id.

=head3 Return value

The depth of the tag, or 0 if the tag is not in the taxonomy.

=cut

sub get_taxonomy_tag_depth ($tagtype, $tagid) {
	return 0 if not exists_taxonomy_tag($tagtype, $tagid);
	return _compute_taxonomy_tag_depth($tagtype, $tagid, {});
}

=head2 _compute_taxonomy_tag_depth ($tagtype, $tagid, $path_ref)

Recursive helper for get_taxonomy_tag_depth(): return the depth of $tagid (1 + the maximum depth of its
direct parents, or 1 if it has none), and store it in %depth.

$path_ref is a hash of the tags on the current chain of parents, to stop on circular parents
(they are reported as errors when the taxonomy is built).

=cut

sub _compute_taxonomy_tag_depth ($tagtype, $tagid, $path_ref) {

	if (defined $depth{$tagtype}{$tagid}) {
		return $depth{$tagtype}{$tagid};
	}

	my $max_parent_depth = 0;
	$path_ref->{$tagid} = 1;

	foreach my $parentid (sort keys %{$direct_parents{$tagtype}{$tagid} // {}}) {
		# Skip circular parents
		next if $path_ref->{$parentid};
		my $parent_depth = _compute_taxonomy_tag_depth($tagtype, $parentid, $path_ref);
		if ($parent_depth > $max_parent_depth) {
			$max_parent_depth = $parent_depth;
		}
	}

	delete $path_ref->{$tagid};
	$depth{$tagtype}{$tagid} = $max_parent_depth + 1;
	return $depth{$tagtype}{$tagid};
}

sub load_tags_images ($lc, $tagtype) {

	defined $tags_images{$lc} or $tags_images{$lc} = {};
	defined $tags_images{$lc}{$tagtype} or $tags_images{$lc}{$tagtype} = {};

	if (opendir(DH2, "$www_root/images/lang/$lc/$tagtype")) {
		foreach my $file (sort readdir(DH2)) {
			# Note: readdir returns bytes, which may be utf8 on some systems
			# see https://perldoc.perl.org/perlunicode#When-Unicode-Does-Not-Happen
			$file = decode('utf8', $file);
			if ($file =~ /^((.*)\.\d+x${logo_height}.(png|svg))$/) {
				if ((not defined $tags_images{$lc}{$tagtype}{$2}) or ($3 eq 'svg')) {
					$tags_images{$lc}{$tagtype}{$2} = $1;
				}
			}
		}
		closedir DH2;
	}

	return;
}

# Cache the stopwords regexps to remove stopwords from strings and tagids
my %stopwords_regexps = ();

sub _invalidate_stopwords_regexps ($tagtype) {
	delete $stopwords_regexps{$_} for grep {index($_, "$tagtype.") == 0} keys %stopwords_regexps;
	return;
}

=head2 remove_stopwords_from_start_or_end_of_string ( $tagtype, $lc, $string )

Remove stopwords (that are specific to each category) from the start or end of a string that has not been normalized.
This function differs from remove_stopwords() that works on normalized tags instead of strings and that also removes stopwords in the middle.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $lc - Language code

The language the string is in.

=head4 $string - string

The string to remove stopwords from.

=cut

sub remove_stopwords_from_start_or_end_of_string ($tagtype, $lc, $string) {

	if (defined $stopwords{$tagtype}{$lc . ".strings"}) {

		if (not defined $stopwords_regexps{$tagtype . '.' . $lc . '.strings'}) {
			$stopwords_regexps{$tagtype . '.' . $lc . '.strings'}
				= join('|', uniq(@{$stopwords{$tagtype}{$lc . '.strings'}}));
		}

		my $regexp = $stopwords_regexps{$tagtype . '.' . $lc . '.strings'};

		$string =~ s/^(\s*($regexp)\s*\b)+//ig;
		$string =~ s/(\b\s*($regexp)\s*)+$//ig;
	}
	return $string;
}

=head2 remove_stopwords ( $tagtype, $lc, $tagid )

Remove stopwords (that are specific to each category) from a normalized tag.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $lc - Language code

The language the tagid is in.

=head4 $tagid - normalized tag

Lowercased, unaccented depending on language, non-alphanumeric chars turned to dash.

=cut

sub remove_stopwords ($tagtype, $lc, $tagid) {

	if (defined $stopwords{$tagtype}{$lc}) {

		my $uppercased_stopwords_overrides = 0;

		if ($lc eq 'en') {
			# in English, "a" is a stopwords for ingredients, but we do not want to remove it at the end of a tag
			# e.g. "Cochineal Red A" -> "cochineal-red-a" --> "a" should not be a stopword
			$tagid =~ s/a$/A/;
			$uppercased_stopwords_overrides = 1;
		}

		if ($lc eq 'fr') {
			# "Dés de tomates" -> "des-de-tomates" --> "dés" should not be a stopword
			$tagid =~ s/\bdes-de\b/DES-DE/g;
			$tagid =~ s/\ben-des\b/EN-DES/g;
			$uppercased_stopwords_overrides = 1;
		}

		# In Japanese, do not require a word boundary, and do not introduce a hyphen
		# In other languages, require a word boundary, and replace stopwords with a hyphen
		# The regexp is compiled once: the tagtype and language change from one call to the next
		my $regexp = $stopwords_regexps{$tagtype . '.' . $lc} //= do {
			my $stopwords = join('|', uniq(@{$stopwords{$tagtype}{$lc}}));
			($lc eq 'ja') ? qr/$stopwords/ : qr/(^|-)($stopwords)(-($stopwords))*(-|$)/;
		};

		if ($lc eq 'ja') {
			$tagid =~ s/$regexp//g;
		}
		else {
			$tagid =~ s/$regexp/-/g;
		}

		$tagid =~ tr/-/-/s;
		$tagid =~ s/^-//;
		$tagid =~ s/-$//;

		if ($uppercased_stopwords_overrides) {
			$tagid = lc($tagid);
		}
	}
	return $tagid;
}

sub remove_plurals ($lc, $tagid) {

	if ($lc eq 'en') {
		$tagid =~ s/s$//;
		$tagid =~ s/(s)-/-/g;
	}
	if ($lc eq 'fr') {
		$tagid =~ s/(s|x)$//;
		$tagid =~ s/(s|x)-/-/g;
	}
	if ($lc eq 'es') {
		$tagid =~ s/s$//;
		$tagid =~ s/(s)-/-/g;
	}

	return $tagid;

}

=head2 sanitize_taxonomy_line( $line )

Sanitize a taxonomy line before processing

=head3 Arguments

=head4 str $line - the line read from the file

=cut

sub sanitize_taxonomy_line ($line) {

	chomp($line);

	$line =~ s/’/'/g;    # normalize quotes

	# assume commas between numbers are part of the name
	# e.g. en:2-Bromo-2-Nitropropane-1,3-Diol, Bronopol
	# replace by a lower comma ‚

	$line =~ s/(\d),(\d)/$1‚$2/g;

	# replace escaped comma \, by a lower comma ‚
	$line =~ s/\\,/‚/g;

	# remove parenthesis for roman numerals
	# fr:E333(iii), Citrate tricalcique
	# -> E333iii

	$line =~ s/\(((i|v|x)+)\)/$1/i;

	# strip spaces at end of line
	$line =~ s/\s+$//;

	return $line;
}

=head2 taxonomy_display_name( $name )

Turn a name loaded from a taxonomy into a name ready to be displayed to users.

=head3 Arguments

=head4 $name - a name (or list of names) loaded from a taxonomy

=head3 Notes

Taxonomy files escape the commas that are part of a name (e.g. "Fruits\, vegetables\, legumes"),
because a plain comma separates the values of a line. sanitize_taxonomy_line() replaces those
escaped commas by a U+201A lower comma when loading the taxonomy.

The lower comma must be kept in the loaded taxonomies, as it ends up in the identifiers computed
by get_string_id_for_lang(), but it must not be shown to users, which would display
"Fruits‚ vegetables‚ legumes" instead of "Fruits, vegetables, legumes".

Both characters are turned into "-" when computing an identifier, so replacing the lower comma by
a plain comma does not change any identifier, nor the lookups that are keyed on them.

=head3 Return values

The name with the U+201A lower commas replaced by plain commas.

=cut

sub taxonomy_display_name ($name) {

	if (defined $name) {
		$name =~ s/\N{U+201A}/,/g;
	}

	return $name;

}

=head2 get_lc_tagid( $synonyms_ref, $lc, $tagtype, $tag, $warning )

Search for "current tag" (tag at start of line) for a given tag

=head3 Arguments

=head4 str $tag - tag string for which we search

=head4 reference to hash map $synonyms_ref - ref to %synonyms for $tagtype

=head4 str $tagtype - tag type

=head4 str $lc - language

=head4 str $warning

An optional prefix to display errors if we had to use stopwords / plurals.

If empty, no warning will be displayed.

=head3 return str - found current tagid or undef

=cut

sub get_lc_tagid ($synonyms_ref, $lc, $tagtype, $tag, $warning) {
	$tag =~ s/^\s+//;    # normalize spaces
	$tag = normalize_percentages($tag, $lc);
	my $tagid = get_string_id_for_lang($lc, $tag);
	# search if this tag is associated to a canonical tag id
	my $lc_tagid = $synonyms_ref->{$lc}{$tagid};
	if (not defined $lc_tagid) {
		# try to remove stop words and plurals
		my $stopped_tagid = remove_stopwords($tagtype, $lc, $tagid);
		$stopped_tagid = remove_plurals($lc, $stopped_tagid);
		# and try again to see if it is associated to a canonical tag id
		$lc_tagid = $synonyms_ref->{$lc}{$stopped_tagid};
		if ($warning) {
			$log->info(
				'tagid not found, trying with stopped_tagid',
				{
					warning => $warning,
					tagid => $tagid,
					stopped_tagid => $stopped_tagid,
					canon_tagid => $lc_tagid // ""
				}
			);
		}

	}
	return $lc_tagid;
}

sub get_file_from_cache ($source, $target) {
	my $cache_root = "$BASE_DIRS{CACHE_BUILD}/taxonomies";
	(-e $cache_root) or mkdir($cache_root, 0755);
	my $local_cache_source = "$cache_root/$source";

	# first, try to get it localy
	if (-e $local_cache_source) {
		copy($local_cache_source, $target);
		return 1;
	}

	# Else try to get it from the github project acting as cache
	my $ua = create_user_agent();
	my $response = $ua->get("https://raw.githubusercontent.com/$build_cache_repo/main/taxonomies/$source.gz");

	if ($response->is_success) {
		# inflate content
		anyinflate \$response->content => $local_cache_source or die "anyinflate of $source failed: $AnyInflateError\n";
		copy($local_cache_source, $target);
		if ($source =~ /\.result\.json$/) {
			# Only give one message rather than one for each individual file
			$log->info('Fetched source from GitHub cache', {source => $source});
		}

		return 2;
	}

	return 0;
}

# Add a version string to the taxonomy data
# Change this version string if you want to force the taxonomies to be rebuilt
# e.g. if the taxonomy building algorithm or configuration has changed
# This needs to be done also when the unaccenting parameters for languages set in Config.pm are changed

my $BUILD_TAGS_VERSION = "20261020 - faster computation of extended synonyms";

sub get_from_cache ($tagtype, @files) {
	# If the full set of cached files can't be found then returns the hash to be used
	# when saving the new cached files.
	my $tag_data_root = "$BASE_DIRS{CACHE_BUILD}/taxonomies-result/$tagtype";
	my $tag_www_root = "$BASE_DIRS{PUBLIC_DATA}/taxonomies/$tagtype";

	my $sha1 = Digest::SHA1->new;

	# marker for code version
	$sha1->add($BUILD_TAGS_VERSION);

	foreach my $source_file (@files) {
		# The source file can be prefixed by the product type
		my $source_path = get_path_for_taxonomy_file($source_file);
		open(my $IN, "<", $source_path)
			or die("Cannot open $source_path (tagtype: $tagtype - product_type: $options{product_type}): $!\n");

		binmode($IN);
		$sha1->addfile($IN);
		close($IN);
	}

	my $hash = $sha1->hexdigest;
	my $cache_prefix = "$tagtype.$hash";

	# disable by env variable, useful when iterating over Tags.pm (see make rebuild_taxonomies)
	return $cache_prefix if $ENV{TAXONOMY_NO_GET_FROM_CACHE};

	my $got_from_cache = get_file_from_cache("$cache_prefix.result.json", "$tag_data_root.result.json");
	if ($got_from_cache) {
		$got_from_cache = get_file_from_cache("$cache_prefix.result.txt", "$tag_data_root.result.txt");
	}
	if ($got_from_cache) {
		$got_from_cache = get_file_from_cache("$cache_prefix.json", "$tag_www_root.json");
	}
	if ($got_from_cache) {
		$got_from_cache = get_file_from_cache("$cache_prefix.full.json", "$tag_www_root.full.json");
	}
	if ($got_from_cache) {
		$got_from_cache = get_file_from_cache("$cache_prefix.extended.json", "$tag_www_root.extended.json");
	}
	if ($got_from_cache) {
		$log->info('obtained taxonomy from cache',
			{tagtype => $tagtype, origin => ('', 'local', 'GitHub')[$got_from_cache]});
		$cache_prefix = '';
		# Clean up old cache files when fetching from cache
		my $cache_root = "$BASE_DIRS{CACHE_BUILD}/taxonomies";
		cleanup_old_cache_files($tagtype, $cache_root);
	}

	return $cache_prefix;
}

sub put_file_to_cache ($source, $target) {
	my $local_target_path = "$BASE_DIRS{CACHE_BUILD}/taxonomies/$target";
	copy($source, $local_target_path);

	# Upload to github
	my $token = $ENV{GITHUB_TOKEN};
	if ($token) {
		my $buf;
		gzip $source => \$buf or die "gzip failed for $source: $GzipError\n";

		my $content = '{"message":"put_to_cache ' . strftime('%Y-%m-%d %H:%M:%S', gmtime) . '","content":"';
		$content .= encode_base64($buf, '');
		$content .= '"}';

		my $ua = create_user_agent(timeout => 300);
		my $url = "https://api.github.com/repos/$build_cache_repo/contents/taxonomies/$target.gz";
		my $response = $ua->put(
			$url,
			Accept => 'application/vnd.github+json',
			Authorization => "Bearer $token",
			'X-GitHub-Api-Version' => '2022-11-28',
			Content => $content
		);

		if (!$response->is_success()) {
			$log->error('Error uploading to GitHub cache', {target => $target, message => $response->message()});
		}
		elsif ($target =~ /\.result\.json$/) {
			# Only give one message rather than one for each individual file
			$log->info('Uploaded target to GitHub cache', {target => $target});
		}
	}

	return;
}

=head2 cleanup_old_cache_files ($tagtype, $cache_root)

Clean up old cache files for a taxonomy, keeping only the 5 most recent file sets.

=head3 Arguments

=head4 $tagtype - The taxonomy type (e.g., "labels", "categories")

=head4 $cache_root - The path to the cache directory

=cut

sub cleanup_old_cache_files ($tagtype, $cache_root) {
	# Maximum number of cache sets to keep per taxonomy
	my $max_cache_sets = 5;

	# Find all cache files for this taxonomy type
	opendir(my $dh, $cache_root) or return;
	my @files = readdir($dh);
	closedir($dh);

	# Extract unique hashes and their modification times
	my %hash_times;
	foreach my $file (@files) {
		if ($file =~ /^\Q$tagtype\E\.([a-f0-9]+)\./) {
			my $hash = $1;
			my $file_path = "$cache_root/$file";
			my $mtime = (stat($file_path))[9];
			# Keep track of the most recent modification time for each hash
			if (!defined $hash_times{$hash} || $mtime > $hash_times{$hash}) {
				$hash_times{$hash} = $mtime;
			}
		}
	}

	# Sort hashes by modification time (newest first)
	my @sorted_hashes = sort {$hash_times{$b} <=> $hash_times{$a}} keys %hash_times;

	# Delete all cache files for hashes beyond the maximum to keep
	if (scalar(@sorted_hashes) > $max_cache_sets) {
		my @hashes_to_delete = @sorted_hashes[$max_cache_sets .. $#sorted_hashes];
		my $deleted_files = 0;
		foreach my $hash (@hashes_to_delete) {
			# Delete all files prefixed with this hash
			foreach my $file (@files) {
				if ($file =~ /^\Q$tagtype\E\.\Q$hash\E\./) {
					my $file_path = "$cache_root/$file";
					if (-e $file_path) {
						unlink($file_path);
						$deleted_files++;
					}
				}
			}
		}
		my $deleted_count = scalar(@hashes_to_delete);
		$log->info('Cleaned up old cache set(s) for taxonomy',
			{count => $deleted_count, files => $deleted_files, tagtype => $tagtype});
	}

	return;
}

sub put_to_cache ($tagtype, $cache_prefix) {
	my $tag_data_root = "$BASE_DIRS{CACHE_BUILD}/taxonomies-result/$tagtype";
	my $tag_www_root = "$BASE_DIRS{PUBLIC_DATA}/taxonomies/$tagtype";
	my $cache_root = "$BASE_DIRS{CACHE_BUILD}/taxonomies";

	put_file_to_cache("$tag_www_root.json", "$cache_prefix.json");
	put_file_to_cache("$tag_www_root.full.json", "$cache_prefix.full.json");
	put_file_to_cache("$tag_www_root.extended.json", "$cache_prefix.extended.json");
	put_file_to_cache("$tag_data_root.result.txt", "$cache_prefix.result.txt");
	put_file_to_cache("$tag_data_root.result.json", "$cache_prefix.result.json");
	# note: we don't put errors to cache as it is a non sense, errors are to be fixed before
	# and you need them only if you touch the taxonomy hence rebuild it (and thus have them locally)

	# Clean up old cache files, keeping only the 5 most recent sets per taxonomy
	cleanup_old_cache_files($tagtype, $cache_root);

	return;
}

# create a struct for a taxonomy error
sub _taxonomy_error($severity, $type, $msg, $line = undef) {
	return {
		severity => $severity,
		type => $type,
		msg => $msg,
		line_num => $line,
	};
}

# error to string
sub _taxonomy_error_display($error_ref) {
	my %error = %$error_ref;
	my $line = "";
	$line = "$error{line_num} - " if $error{line_num};
	return "$error{severity} - $error{type} - $line$error{msg}";
}

=head2 build_tags_taxonomy( $tagtype, $file, $publish)

Build taxonomy from the taxonomy file

Taxonomy will be stored in global hash maps under the entry $tagtype

=head3 Arguments

=head4 str $tagtype - the tagtype

Like "categories", "ingredients"

=head3 $file - name of the file to read in taxonomies folder

=head3 $publish - if 1, store the result in sto

=cut

sub build_tags_taxonomy ($tagtype, $publish) {
	binmode STDERR, ":encoding(UTF-8)";
	binmode STDIN, ":encoding(UTF-8)";
	binmode STDOUT, ":encoding(UTF-8)";

	my $result_dir = "$BASE_DIRS{CACHE_BUILD}/taxonomies-result/";
	ensure_dir_created_or_die($result_dir);

	# Some taxonomy tag types include other tag types (e.g. origins includes countries)
	my @tagtypes = ($tagtype);

	# For the origins taxonomy, include the countries taxonomy
	if ($tagtype eq "origins") {
		@tagtypes = ("countries", "origins");
	}

	# For the Open Food Facts ingredients taxonomy, concatenate additives, minerals, vitamins, amino acids, nucleotides and other nutritional substances taxonomies
	elsif ( ($tagtype eq "ingredients")
		and (defined $options{product_type})
		and (($options{product_type} eq "food") or ($options{product_type} eq "petfood")))
	{
		@tagtypes = (
			"additives_classes", "additives", "minerals", "vitamins",
			"amino_acids", "nucleotides", "other_nutritional_substances", "ingredients"
		);
	}

	# Packaging
	elsif (($tagtype eq "packaging")) {
		@tagtypes = ("packaging_materials", "packaging_shapes", "packaging_recycling", "preservation");
	}

	# Traces - just a copy of allergens
	elsif ($tagtype eq "traces") {
		@tagtypes = ("allergens");
	}

	# List the individual taxonomy source files for all included tag types
	# Each tag type can have a common and/or a product type specific source file.

	my @files = ();
	foreach my $tagtype (@tagtypes) {
		my @tagtype_files = get_files_for_taxonomy($tagtype, $options{product_type});
		if (scalar @tagtype_files == 0) {
			die("No taxonomy file(s) found for $tagtype\n");
		}
		push @files, @tagtype_files;
	}

	# Check if we already have a cached version of the taxonomy
	my $cache_prefix = get_from_cache($tagtype, @files);
	if (!$cache_prefix) {
		return;
	}

	$log->info('building taxonomy', {tagtype => $tagtype, publish => $publish});

	# Concatenate taxonomy files if needed
	my $file_path;
	# Source file of each line of $file_path, as a list of [first line number, source file] (sorted by line number)
	# Used to tell apart intended merges of entries from different source files (e.g. additives and ingredients)
	# from accidental merges of entries within the same source file
	my @source_files_line_ranges = ();
	if ((scalar @files) == 1) {
		# Only 1 file
		$file_path = get_path_for_taxonomy_file($files[0]);
		push @source_files_line_ranges, [1, $files[0]];
	}
	else {
		# Multiple files
		$file_path = "$result_dir/$tagtype.all.txt";

		open(my $OUT, ">:encoding(UTF-8)", $file_path)
			or die("Cannot write $file_path : $!\n");

		my $output_lines = 0;
		foreach my $taxonomy_file (@files) {
			my $taxonomy_path = get_path_for_taxonomy_file($taxonomy_file);
			open(my $IN, "<:encoding(UTF-8)", $taxonomy_path)
				or die("Cannot open $taxonomy_path: $!\n");

			print $OUT "# $taxonomy_file\n\n";
			$output_lines += 2;
			push @source_files_line_ranges, [$output_lines + 1, $taxonomy_file];

			my $last_line = "\n";
			while (<$IN>) {
				print $OUT $_;
				$output_lines++;
				$last_line = $_;
			}

			print $OUT "\n\n";
			# if the file does not end with a newline, the first \n terminates its last line
			$output_lines += ($last_line =~ /\n$/) ? 2 : 1;
			close($IN);
		}

		close($OUT);
	}

	# we often use the term *tag* in the code to indicate a single entry between commas
	# that is most lines, are tags separated by commas.

	# when we speak about normalized entry, or tagid,
	# it's the tag value where we lowercased, replace separators by dash etc.,
	# see get_string_id_for_lang

	# language code tagid, aka lc_tagid in particular is the first entry in a line
	# that is the id for this tag in a particular language

	# when we speak about canonical tagid (or canon_tagid),
	# this is the lc_tagid for the first line of a definition block,
	# This is the id for the tag among languages,
	# we keep the language code as prefix, as it may be in any language

	# Need to be initialized as a taxonomy is probably already loaded by Tags.pm
	# stopwords contains three entry per language
	# * <lc> contains an array of normalized stop words
	# * <lc>.strings contains an array of stop words
	# * <lc>.orig the original lines as a string
	$stopwords{$tagtype} = {};
	_invalidate_stopwords_regexps($tagtype);
	# synonyms track know synonyms and associate to their tagid, by language
	# Note that it contains synonyms and extended synonyms
	# tagtype -> lc -> tagid stores the lc tagid for this tagid
	# Note: it could have been named synonym_of
	$synonyms{$tagtype} = {};
	# synonyms by language for each tagid (this is the reverse lookup of synonyms)
	# but only for direct synonyms (not extended one)
	# tagtype -> lc -> line_tagid stores synonyms tag strings
	$synonyms_for{$tagtype} = {};
	# this is a close parent to synonyms_for,
	# but this contains synonyms generated by substitutions
	# tagtype -> lc -> line_tagid -> tagid contains 1 if tagid in a synonym of line_tagid
	$synonyms_for_extended{$tagtype} = {};
	# given a tagid, with language prefix, gives the corresponding canonical tag id
	# tagtype -> lc:tagid gives you canon_tagid
	$translations_from{$tagtype} = {};
	# associtate each canonical tag id, to a hash where key is language code and value the tag text
	# eg: tagtype -> canon_tagid -> lc gives you text tag
	$translations_to{$tagtype} = {};
	$level{$tagtype} = {};
	$depth{$tagtype} = {};
	# list of parents for every tag as a hashmap (only canonical tagid)
	# $tagtype -> $canon_tagid -> $parentid contains 1
	$direct_parents{$tagtype} = {};
	# list of children for every tag as a hashmap
	# $tagtype -> $canon_tagid -> $childid contains 1
	$direct_children{$tagtype} = {};
	$all_parents{$tagtype} = {};
	$root_entries{$tagtype} = {};
	# a list of all canon_tagid as a hashmap
	# $tagtype -> $canon_tagid contains 1 for every canonical tagid
	$just_tags{$tagtype} = {};
	# synonyms that are not real entries, but only enrich existing tags
	# they correspond to synonyms: entries
	# this is a hashmap where keys are canonical tagid, and value is 1
	$just_synonyms{$tagtype} = {};
	# this stores properties for each canonical tagid
	# $tagtype -> $canon_tagid -> "$property:$lc" stores the value for property
	$properties{$tagtype} = {};

	my @taxonomy_errors = ();

	if (open(my $IN, "<:encoding(UTF-8)", $file_path)) {

		# Main name of a tag in a specific language (display form) - e.g. "Café au lait"
		my $lc_tag;
		# Main id of a tag in a specific language (normalized form) - e.g. "cafe-au-lait"
		my $lc_tagid;
		# Canonical id of the tag (main language prefix + normalized form in the main language)
		# e.g. "en:coffee-with-milk"
		my $canon_tagid = undef;

		$log->debug('load_tags_taxonomy', {tagtype => $tagtype}) if $log->is_debug();

		# All sources must contribute their stopwords before synonym lookups compile regexps.
		while (<$IN>) {
			my $line = sanitize_taxonomy_line($_);
			next unless $line =~ /^stopwords:(\w\w):(\s*)(.*)/;
			# stop words definition
			my $lc = $1;
			my $rest = $3;
			# store an orig version as is (but spaces)
			$stopwords{$tagtype}{$lc . ".orig"} .= "stopwords:$lc:$rest\n";
			$line = $rest;
			$line =~ s/^\s+//;    # normalize spaces
			my @tags = split(/\s*,\s*/, $line);    # split on comma
			foreach my $tag (@tags) {
				my $tagid = get_string_id_for_lang($lc, $tag);
				next if $tagid eq '';
				defined $stopwords{$tagtype}{$lc} or $stopwords{$tagtype}{$lc} = [];
				defined $stopwords{$tagtype}{$lc . ".strings"} or $stopwords{$tagtype}{$lc . ".strings"} = [];
				# normalized version
				push @{$stopwords{$tagtype}{$lc}}, $tagid;
				# full text version
				push @{$stopwords{$tagtype}{$lc . ".strings"}}, $tag;
			}
		}
		seek($IN, 0, 0) or die("Cannot rewind $file_path: $!\n");

		# 1st phase: read translations and synonyms

		my $line_number = 0;

		# line number of the first line of the block that defined each canonical tagid
		my %canon_tagid_line_number = ();
		# source taxonomy file of a line of $file_path, and line number in this source file
		my $get_source_file_and_line = sub ($n) {
			my ($start, $source_file) = @{$source_files_line_ranges[0]};
			foreach my $range_ref (@source_files_line_ranges) {
				last if $range_ref->[0] > $n;
				($start, $source_file) = @$range_ref;
			}
			return ($source_file, $n - $start + 1);
		};

		while (<$IN>) {

			my $line = sanitize_taxonomy_line($_);

			$line_number++;

			# empty line, means we change tag block
			if ($line =~ /^(\s*)$/) {
				$canon_tagid = undef;
				next;
			}

			# handle lines of comments
			next if ($line =~ /^\#/ or $line =~ /^stopwords:/);

			#print "new_line: $line\n";
			if ($line =~ /^</) {
				# Parent
				# Ignore in first pass as it may be a synonym, or a translation, for the canonical parent
			}

			elsif ($line =~ /^(synonyms:)?(\w\w):(.*)/) {
				# line with regular entry or a synonyms entry
				my $qualifier = $1;    # eventual synonyms prefix
				my $lc = $2;
				$line = $3;
				$line =~ s/^\s+//;

				# Make sure we don't have empty entries
				if ($line eq "") {
					die("Empty entry at line $line_number in $file_path\n");
				}
				# split on comma
				my @tags = split(/\s*,\s*/, $line);

				# first entry gives id of tag
				$lc_tag = $tags[0];
				$lc_tagid = get_string_id_for_lang($lc, $lc_tag);

				# check if we already have an entry listed for one of the synonyms
				# this is useful for taxonomies that need to be merged, and that are concatenated
				# In this case we want to use same canon_tagid and current_tag

				# should only be applied to ingredients (and not to additives)

				if ($tagtype eq 'ingredients') {
					# the other taxonomy may not have chosen the same tag as canonical tag
					# so we try them all until we eventually find
					foreach my $tag2 (@tags) {

						my $tag = $tag2;
						# Normalized search variants must not merge distinct declared concepts.
						my $possible_canon_tagid = $synonyms{$tagtype}{$lc}{get_string_id_for_lang($lc, $tag)};
						if ((not defined $canon_tagid) and (defined $possible_canon_tagid)) {
							# Merging entries is intended when they come from different source files
							# (e.g. an additive that is also listed in ingredients.txt), but merging two
							# entries of the same source file is almost always an accidental duplicate synonym
							my $existing_canon_tagid = $translations_from{$tagtype}{"$lc:$possible_canon_tagid"}
								// "$lc:$possible_canon_tagid";
							my $existing_line_number = $canon_tagid_line_number{$existing_canon_tagid};
							if (defined $existing_line_number) {
								my ($source_file, $source_line_number) = $get_source_file_and_line->($line_number);
								my ($existing_source_file, $existing_source_line_number)
									= $get_source_file_and_line->($existing_line_number);
								if ($source_file eq $existing_source_file) {
									my $msg;
									if ("$lc:$lc_tagid" eq $existing_canon_tagid) {
										# same entry defined twice: the blocks are merged, it is less harmful
										$msg
											= "WARNING - duplicate_entry - $source_file - entry $lc:$lc_tagid (line $source_line_number)"
											. " is defined again, it is merged with the entry at line $existing_source_line_number\n";
									}
									else {
										$msg
											= "WARNING - synonym_merge - $source_file - entry $lc:$lc_tagid (line $source_line_number)"
											. " is merged into entry $existing_canon_tagid (line $existing_source_line_number)"
											. " because they share the $lc synonym \"$tag\"\n";
									}
									print STDERR $msg;
								}
							}
							$canon_tagid = "$lc:" . $possible_canon_tagid;
							$lc_tagid = $possible_canon_tagid;
							# we already have a canon_tagid $canon_tagid for the tag
							last;
						}
					}

					# do we already have a translation from a previous definition?
					if ((defined $canon_tagid) and (defined $translations_to{$tagtype}{$canon_tagid}{$lc})) {
						# in this case change current_tag
						$lc_tag = $translations_to{$tagtype}{$canon_tagid}{$lc};
						$lc_tagid = get_string_id_for_lang($lc, $lc_tag);
					}

				}

				if (not defined $canon_tagid) {
					# this is the first entry for the block, so it defines the canonical tagid
					$canon_tagid = "$lc:$lc_tagid";
					$canon_tagid_line_number{$canon_tagid} //= $line_number;
					# print STDERR "new canon_tagid: $canon_tagid\n";
					if ((defined $qualifier) and ($qualifier eq 'synonyms:')) {
						# register that it's just a synonym
						$just_synonyms{$tagtype}{$canon_tagid} = 1;
					}
				}
				# update translations_from
				if (not defined $translations_from{$tagtype}{"$lc:$lc_tagid"}) {
					$translations_from{$tagtype}{"$lc:$lc_tagid"} = $canon_tagid;
					# print STDERR "taxonomy - translation_from{$tagtype}{$lc:$lc_tagid} = $canon_tagid \n";
				}
				# check that we have same canon_tagid as before
				elsif ($translations_from{$tagtype}{"$lc:$lc_tagid"} ne $canon_tagid) {
					# issue an error message and continue
					my $msg
						= "$lc:$lc_tagid already is associated to "
						. $translations_from{$tagtype}{"$lc:$lc_tagid"} . " ("
						. $tagtype . ")"
						. " - $lc:$lc_tagid cannot be mapped to entry $canon_tagid\n";
					push(@taxonomy_errors, _taxonomy_error("ERROR", "duplicate_synonym", $msg, $line_number));
					next;
				}

				defined $translations_to{$tagtype}{$canon_tagid} or $translations_to{$tagtype}{$canon_tagid} = {};
				# update translations_to
				if (not defined $translations_to{$tagtype}{$canon_tagid}{$lc}) {
					$translations_to{$tagtype}{$canon_tagid}{$lc} = $lc_tag;
					# print STDERR "taxonomy - translations_to{$tagtype}{$canon_tagid}{$lc} = $lc_tag \n";
				}

				# Initialize the synonyms list
				(defined $synonyms_for{$tagtype}{$lc}) or $synonyms_for{$tagtype}{$lc} = {};
				defined $synonyms_for{$tagtype}{$lc}{$lc_tagid} or $synonyms_for{$tagtype}{$lc}{$lc_tagid} = [];

				# note: Include the main tag as a synonym of itself,
				# useful later to compute other synonyms
				foreach my $tag (@tags) {
					my $tagid = get_string_id_for_lang($lc, $tag);
					next if $tagid eq '';

					# Check if the synonym is already associated with another tag
					if (
							(defined $synonyms{$tagtype}{$lc}{$tagid})
						and ($synonyms{$tagtype}{$lc}{$tagid} ne $lc_tagid)
						# we have some exception when we merge packaging shapes and materials
						# in packaging
						and (not($tagtype eq 'packaging'))
						)
					{
						# issue an error
						my $msg
							= "$lc:$tagid already is a synonym of $lc:"
							. $synonyms{$tagtype}{$lc}{$tagid}
							. " for entry "
							. $translations_from{$tagtype}{$lc . ":" . $synonyms{$tagtype}{$lc}{$tagid}}
							. " ($tagtype)"
							. " - $lc:$tagid cannot be mapped to entry $canon_tagid / $lc:$lc_tagid\n";
						push(@taxonomy_errors, _taxonomy_error("ERROR", "duplicate_synonym", $msg, $line_number));
						next;
					}
					# add synonym to both tracking lists
					push @{$synonyms_for{$tagtype}{$lc}{$lc_tagid}}, $tag;
					$synonyms{$tagtype}{$lc}{$tagid} = $lc_tagid;
					# print STDERR "taxonomy - synonyms - synonyms{$tagtype}{$lc}{$tagid} = $lc_tagid \n";
				}

			}
			elsif ($line =~ /^expected_nutriscore_grade:en: */) {
				# the line should be the nutriscore grade: a, b, c, d or e
				my $nutriscore_grade = $';    # everything after the matched string

				if (not($nutriscore_grade =~ /^([a-e]){1}$/i)) {
					my $msg
						= "expected_nutriscore_grade:en: in "
						. $tagtype
						. " should be followed by a single letter between a and e. expected_nutriscore_grade:en: "
						. $nutriscore_grade
						. " is incorrect\n";

					push(@taxonomy_errors, _taxonomy_error("ERROR", "unknown_nutriscore", $msg, $line_number));
				}
			}
			elsif ($line =~ /^expected_ingredients:en: */) {
				# the line should contain a single ingredient
				my $expected_ingredients = $';    # everything after the matched string

				if ($expected_ingredients =~ /,/i) {
					my $msg
						= "expected_ingredients:en: in "
						. $tagtype
						. " should contain a single value "
						. $expected_ingredients
						. " is incorrect\n";

					push(@taxonomy_errors,
						_taxonomy_error("ERROR", "multiple_expected_ingredients", $msg, $line_number));
				}
			}
			else {
				$log->debug("unrecognized line in taxonomy", {tagtype => $tagtype, line => $line}) if $log->is_warn();
			}

		}

		close($IN);

		if (scalar @taxonomy_errors) {

			$log->error("Errors in the $tagtype taxonomy definition:");
			$log->error(join('', map {_taxonomy_error_display($_)} @taxonomy_errors));
			# do we only have duplicate synonyms errors ?
			my $only_duplicate_errors = !(first {$_->{type} ne "duplicate_synonym"} @taxonomy_errors);
			# Disable die for the ingredients taxonomy that is merged with additives, minerals etc.
			# Disable die for the packaging taxonomy as some legit material and shape might have same name
			my $taxonomy_with_duplicate_tolerated
				= (($tagtype eq "ingredients") or ($tagtype eq "packaging") or ($tagtype eq "inci_functions"));
			unless ($only_duplicate_errors and $taxonomy_with_duplicate_tolerated) {
				store_config("$result_dir/$tagtype.errors", {errors => \@taxonomy_errors});
				die("Errors in the $tagtype taxonomy definition");
			}
		}

		# 2nd phase: compute synonyms
		# e.g.
		# en:yogurts, yoghurts
		# ..
		# en:banana yogurts
		#
		# --> also compute banana yoghurts
		# Note that this does not happen on tag string but on tagid (banana-yoghurts)

		#print "synonyms: initializing synonyms_for_extended - tagtype: $tagtype - lc keys: " . scalar(keys %{$synonyms_for{$tagtype}{$lc}}) . "\n";

		# synonym_contains_synonyms is the memory of substitutions that where done
		# $lc -> $tagid -> $canon_tagid2 stores 1
		# if $tagid had a substitution of a tag which canonical tag is $canon_tagid2
		my %synonym_contains_synonyms = ();

		# first pass to build synonyms_for_extended without any reccursion yet
		foreach my $lc (sort keys %{$synonyms_for{$tagtype}}) {
			# initialize synonym_contains_synonyms that we will use later on
			# synonym_contains_synonyms tracks already made substitutions
			# lc -> tagid -> synonym_canonical_tagid
			$synonym_contains_synonyms{$lc} = {};
			# for each list of synonyms
			foreach my $lc_tagid (sort keys %{$synonyms_for{$tagtype}{$lc}}) {
				# print STDERR "synonyms_for{$tagtype}{$lc} - $lc_tagid - " . scalar(@{$synonyms_for{$tagtype}{$lc}{$lc_tagid}}) . "\n";

				(defined $synonyms_for_extended{$tagtype}{$lc}) or $synonyms_for_extended{$tagtype}{$lc} = {};
				# iterate over synonyms to register in synonyms_for_extended
				foreach my $tag (@{$synonyms_for{$tagtype}{$lc}{$lc_tagid}}) {
					my $tagid = get_string_id_for_lang($lc, $tag);
					(defined $synonyms_for_extended{$tagtype}{$lc}{$lc_tagid})
						or $synonyms_for_extended{$tagtype}{$lc}{$lc_tagid} = {};
					$synonyms_for_extended{$tagtype}{$lc}{$lc_tagid}{$tagid} = 1;
					# print STDERR "synonyms_for_extended{$tagtype}{$lc}{$lc_tagid}{$tagid} = 1 \n";
				}
			}
		}

		# Limit the number of passes for big taxonomies to avoid generating tons of useless synonyms
		my $max_pass = 2;
		if (($tagtype eq 'additives') or ($tagtype eq 'ingredients')) {
			$max_pass = 2;
		}

		for (my $pass = 1; $pass <= $max_pass; $pass++) {

			$log->info('computing synonyms', {tagtype => $tagtype, pass => $pass});

			foreach my $lc (sort keys %{$synonyms{$tagtype}}) {

				# this hash will contain all tags that are possible synonyms
				# that are smaller than current tag and that we may substitute in it
				# the value is the rank of the tag in the sort order below,
				# so that candidates are tried in the same order as they were added
				my %smaller_synonyms = ();
				my $smaller_synonyms_rank = 0;

				# synonyms don't support non roman languages at this point
				next if ($lc eq 'ar');
				next if ($lc eq 'he');

				# iterate over synonyms for this tagtype
				# sort from shorter to longuest string and then in lexical order
				# the size sort, enables us to only loop once,
				# as we already harvested all smaller tagsid when we loop over a tag
				foreach my $tagid (sort {length($a) <=> length($b) || ($a cmp $b)} keys %{$synonyms{$tagtype}{$lc}}) {

					my $max_length = length($tagid) - 3;
					# don't lengthen already long synonyms
					# but for the first pass, allow longer synonyms
					$max_length > (60 / $pass) and next;

					# check if the synonym contains another small synonym

					# the canonical tagid this tag is a synonym for
					my $lc_tagid1 = $synonyms{$tagtype}{$lc}{$tagid};

					#print "computing synonyms for $tagid (canon: $lc_tagid1)\n";

					# Does $tagid have other synonyms?
					if (scalar @{$synonyms_for{$tagtype}{$lc}{$lc_tagid1}} > 1) {
						# limit length of synonyms for performance
						if (length($tagid) < (30 / $pass)) {
							$smaller_synonyms{$tagid} = $smaller_synonyms_rank++;
							#print "$tagid (canon: $lc_tagid1) has other synonyms\n";
						}
					}

					# A smaller synonym can only be substituted if it matches whole words of $tagid
					# so instead of testing all smaller synonyms, we look up each sequence of consecutive words
					# (tagids never start or end with a dash, and never contain 2 consecutive dashes)
					my @words = split(/-/, $tagid);
					next if @words < 2;
					my %candidates = ();
					for (my $i = 0; $i <= $#words; $i++) {
						my $words_sequence = $words[$i];
						for (my $j = $i; $j <= $#words; $j++) {
							$words_sequence .= '-' . $words[$j] if $j > $i;
							last if length($words_sequence) > $max_length;    # avoid generating long strings
							if (exists $smaller_synonyms{$words_sequence}) {
								$candidates{$words_sequence} = $smaller_synonyms{$words_sequence};
							}
						}
					}

					# try each candidate synonyms
					foreach my $tagid2 (sort {$candidates{$a} <=> $candidates{$b}} keys %candidates) {

						# try to avoid looping:
						# e.g. bio, agriculture biologique, biologique -> agriculture bio -> agriculture agriculture biologique etc.

						# canonical tagid for tagid2
						my $lc_tagid2 = $synonyms{$tagtype}{$lc}{$tagid2};

						# tag is not candidate to its own sustitution !
						next if $lc_tagid2 eq $lc_tagid1;

						# do not apply same synonym twice
						next
							if ((defined $synonym_contains_synonyms{$lc}{$tagid})
							and (defined $synonym_contains_synonyms{$lc}{$tagid}{$lc_tagid2}));

						my $replace;
						my $before = '';
						my $after = '';

						# replace whole words/phrases only

						# String comparisons are many times faster than the regexps, as long as tags only ever need simple string matching.
						# despite how convoluted it is, this is still faster than the regexp.
						# looks in the middle of $tagid
						#if ($tagid =~ /-${tagid2}-/) {
						if (index($tagid, "-${tagid2}-") >= 0) {
							$replace = "-${tagid2}-";
							$before = '-';
							$after = '-';
						}
						# looks at the end of $tagid
						#elsif ($tagid =~ /-${tagid2}$/) {
						elsif (rindex($tagid, "-${tagid2}") + length("-${tagid2}") == length($tagid)) {
							$replace = "-${tagid2}\$";
							$before = '-';
						}
						# looks at the start of $tagid
						#elsif ($tagid =~ /^${tagid2}-/) {
						elsif (index($tagid, "${tagid2}-") == 0) {
							$replace = "^${tagid2}-";
							$after = '-';
						}
						# note that exact match is not a case here (eliminated earlier)

						if (defined $replace) {

							#print "computing synonyms for $tagid ($lc_tagid1): replace: $replace \n";

							# now that we know we have a candidate, we will substitute with all its synonyms
							foreach my $tagid2_s (sort keys %{$synonyms_for_extended{$tagtype}{$lc}{$lc_tagid2}}) {

								# don't replace a synonym by itself
								next if $tagid2_s eq $tagid2;

								# oeufs, oeufs frais -> oeufs frais frais -> oeufs frais frais frais
								# synonym already contained? skip if we are not shortening
								next if ((length($tagid2_s) > length($tagid2)) and ($tagid =~ /${tagid2_s}/));
								next if ($tagid2_s =~ /$tagid/);

								# generate the tag with substitution
								my $tagid_new = $tagid;
								my $replaceby = "${before}${tagid2_s}${after}";
								# TODO: why do we need /e here ?
								$tagid_new =~ s/$replace/$replaceby/e;

								#print "computing synonyms for $tagid ($tagid0): replaceby: $replaceby - tagid4: $tagid4\n";

								if (not defined $synonyms_for_extended{$tagtype}{$lc}{$lc_tagid1}{$tagid_new}) {
									# register substitution as a new synonym
									$synonyms_for_extended{$tagtype}{$lc}{$lc_tagid1}{$tagid_new} = 1;
									# register in synonyms
									$synonyms{$tagtype}{$lc}{$tagid_new} = $lc_tagid1;
									# and register the supstitution happened
									if (defined $synonym_contains_synonyms{$lc}{$tagid_new}) {
										# we inherit substitutions already made on original tagid
										$synonym_contains_synonyms{$lc}{$tagid_new}
											= clone($synonym_contains_synonyms{$lc}{$tagid});
									}
									else {
										$synonym_contains_synonyms{$lc}{$tagid_new} = {};
									}
									$synonym_contains_synonyms{$lc}{$tagid_new}{$lc_tagid2} = 1;
									# print STDERR "synonyms_extended : synonyms{$tagtype}{$lc}{$tagid_new} = $lc_tagid1 (tagid: $tagid - tagid2: $tagid2 - tagid2_c: $lc_tagid2 - tagid2_s: $tagid2_s - replace: $replace - replaceby: $replaceby)\n";
								}
							}
						}

					}

				}    # end of substitutions on a tagid

			}    # end of language code $lc loop

		}    # on of pass loop

		# add more synonyms: remove stopwords and deal with simple plurals
		# -> should not be done on some taxonomies that contain only proper names
		# TODO we could mark this kind of thing in a header for taxonomy
		if (($tagtype ne "countries") and ($tagtype ne "origins")) {

			# Remember: synonyms also contains extended synonyms
			foreach my $lc (sort keys %{$synonyms{$tagtype}}) {

				foreach my $tagid (sort keys %{$synonyms{$tagtype}{$lc}}) {

					my $tagid2 = $tagid;

					# remove stopwords if have at least 3 words in the tag name
					# for this check that we have at least 2 word separators (dashes)
					if ($tagid2 =~ /-.+-/) {
						$tagid2 = remove_stopwords($tagtype, $lc, $tagid);
					}

					$tagid2 = remove_plurals($lc, $tagid2);
					next if $tagid2 eq "";

					if (not defined $synonyms{$tagtype}{$lc}{$tagid2}) {
						# this is a new synonym, add it using same canonical tagid
						my $lc_tagid = $synonyms{$tagtype}{$lc}{$tagid};
						$synonyms{$tagtype}{$lc}{$tagid2} = $lc_tagid;
						# also add it to extended synonyms
						$synonyms_for_extended{$tagtype}{$lc}{$lc_tagid}{$tagid2} = 1;
						#print STDERR "taxonomy - more synonyms - tagid2: $tagid2 - tagid: $tagid\n";
					}
				}
			}
		}

		# 3rd phase: compute the hierarchy
		# there we will associate each tags with its parent
		# the complexity arise by the fact we let taxonomy contains parents written using synonyms
		# or in a different language than the canonical language for this tag

		# we will also collect properties

		# Nectars de fruits, nectar de fruits, nectars, nectar
		# < Jus et nectars de fruits, jus et nectar de fruits
		# > Nectars de goyave, nectar de goyave, nectar goyave
		# > Nectars d'abricot, nectar d'abricot, nectars d'abricots, nectar

		open(my $IN, "<:encoding(UTF-8)", $file_path) or die;

		# print STDERR "Tags.pm - load_tags_taxonomy - tagtype: $tagtype - phase 3, computing hierarchy\n";

		# counts for children for each parent
		my %parents = ();

		$canon_tagid = undef;

		$line_number = 0;

		while (<$IN>) {

			my $line = sanitize_taxonomy_line($_);
			$line_number++;

			# consider parenthesis as spaces
			$line =~ s/\(|\)/-/g;

			if ($line =~ /^(\s*)$/) {
				# empty line, this is the end of current block
				$canon_tagid = undef;
				%parents = ();
				#print STDERR "taxonomy: next tag\n";
				next;
			}
			# skip comments lines
			next if ($line =~ /^\#/);

			if ($line =~ /^<(\s*)(\w\w):/) {
				# Parent lines, starting with "<".

				my $lc = $2;
				my $parent = $';
				my $canon_parentid = get_lc_tagid($synonyms{$tagtype}, $lc, $tagtype, $parent,
					"taxonomy : $tagtype : did not find parent");
				my $main_parentid = $translations_from{$tagtype}{"$lc:" . $canon_parentid};
				$parents{$main_parentid}++;
				# display a warning if the same parent is specified twice?
			}
			elsif ($line =~ /^(\w\w):/) {
				# Synonym/translation lines, starting with a language code.

				my $lc = $1;
				$line = $';
				$line =~ s/^\s+//;
				my @tags = split(/\s*,\s*/, $line);
				$lc_tag = normalize_percentages($tags[0], $lc);
				$lc_tagid = get_string_id_for_lang($lc, $lc_tag);

				# we are only interested with the line that defines the canonical tagid
				if (not defined $canon_tagid) {

					$canon_tagid = "$lc:$lc_tagid";

					# check if we already have an entry listed for one of the synonyms
					# this is useful for taxonomies that need to be merged, and that are concatenated

					# should only be applied to ingredients (and not to additives)

					if ($tagtype eq 'ingredients') {

						foreach my $tag2 (@tags) {

							my $tag = $tag2;
							my $possible_canon_tagid = get_lc_tagid($synonyms{$tagtype}, $lc, $tagtype, $tag, "");

							if ((not defined $canon_tagid) and (defined $possible_canon_tagid)) {
								# this is the first line of a block
								$canon_tagid = "$lc:" . $possible_canon_tagid;
								$log->warn(
									'already have a canon_tagid for the tag',
									{
										tagtype => $tagtype,
										canon_tagid => $canon_tagid,
										tag => $tag
									}
								);
								last;
							}
						}

					}
					# register as canonical tag
					$just_tags{$tagtype}{$canon_tagid} = 1;
					# register direct parents and direct children
					foreach my $parentid (sort keys %parents) {
						# Make sure the parent is not equal to the child
						if ($parentid eq $canon_tagid) {
							my $msg = "$canon_tagid is a parent of itself\n";
							push(@taxonomy_errors, _taxonomy_error("ERROR", "circular_parent", $msg, $line_number));
							next;
						}
						defined $direct_parents{$tagtype}{$canon_tagid} or $direct_parents{$tagtype}{$canon_tagid} = {};
						$direct_parents{$tagtype}{$canon_tagid}{$parentid} = 1;
						defined $direct_children{$tagtype}{$parentid} or $direct_children{$tagtype}{$parentid} = {};
						$direct_children{$tagtype}{$parentid}{$canon_tagid} = 1;
					}
				}
			}
			elsif ($line =~ /^([a-z0-9_\-\.]+):(\w\w):(\s*)/) {
				# property lines - wikidata:en:, description:fr:, etc.

				my $property = $1;
				my $lc = $2;
				$line = $';
				$line =~ s/^\s+//;
				next if $property eq 'synonyms';
				next if $property eq 'stopwords';

				if (defined $canon_tagid) {
					defined $properties{$tagtype}{$canon_tagid} or $properties{$tagtype}{$canon_tagid} = {};

					# TODO print a warning if the property is already defined
					# add property value
					$properties{$tagtype}{$canon_tagid}{"$property:$lc"} = $line;
				}
				else {
					$log->warn(
						'discarding orphan line in taxonomy',
						{
							tagtype => $tagtype,
							property => $property,
							line => substr($line, 0, 50) . "..."
						}
					);
				}
			}
		}

		close $IN;

		# allow a second file for wikipedia abstracts -> too big, so don't include it in the main file
		# only process properties
		my $properties_path = $file_path;
		$properties_path =~ s/\.txt$/.properties.txt/;

		if (-e $properties_path) {

			open(my $IN, "<:encoding(UTF-8)", $properties_path);

			# print STDERR "Tags.pm - load_tags_taxonomy - tagtype: $tagtype - phase 3, computing hierarchy\n";

			$canon_tagid = undef;

			$line_number = 0;
			while (<$IN>) {

				my $line = sanitize_taxonomy_line($_);
				$line_number++;

				# consider parenthesis as spaces
				$line =~ s/\(|\)/-/g;

				# blank line, is the start of a new block
				if ($line =~ /^(\s*)$/) {
					$canon_tagid = undef;
					next;
				}
				# ignore comments lines
				next if ($line =~ /^\#/);

				if ($line =~ /^(\w\w):/) {
					my $lc = $1;
					$line = $';
					# TODO: why not use get_lc_tagid here ?
					$line =~ s/^\s+//;
					my @tags = split(/\s*,\s*/, $line);
					$lc_tag = normalize_percentages($tags[0], $lc);
					$lc_tagid = get_string_id_for_lang($lc, $lc_tag);

					# this is the first line of the block
					if (not defined $canon_tagid) {
						$canon_tagid = "$lc:$lc_tagid";
					}
				}
				elsif ($line =~ /^([a-z0-9_\-\.]+):(\w\w):(\s*)/) {
					my $property = $1;
					my $lc = $2;
					$line = $';
					$line =~ s/^\s+//;
					next if $property eq 'synonyms';
					next if $property eq 'stopwords';

					# register property value
					#print STDERR "taxonomy - property - tagtype: $tagtype - canon_tagid: $canon_tagid - lc: $lc - property: $property\n";
					defined $properties{$tagtype}{$canon_tagid} or $properties{$tagtype}{$canon_tagid} = {};
					$properties{$tagtype}{$canon_tagid}{"$property:$lc"} = $line;
				}
			}

			close $IN;
		}    # wikipedia file

		# Compute all parents, breadth first
		# Also compute the level of each tag
		# The level of leaves is 1, the level of their parents is 2, etc.
		# If a parent has multiple children, its level is the maximum of the levels of its children + 1
		# So the level of a tag is the maximum length of the chain of children from that tag to a leaf
		# The level of each tag is used in gen_tags_list_with_parents() to sort the resulting tags

		# Loop over all tags, and for each tag, loop over its parents, then their parents, etc.
		foreach my $tagid (sort keys %{$translations_to{$tagtype}}) {

			my @queue = ();

			if (defined $direct_parents{$tagtype}{$tagid}) {
				foreach my $parentid (sort keys %{$direct_parents{$tagtype}{$tagid}}) {
					push @queue, [$parentid, 2, {$tagid => 1, $parentid => 1}];
				}
			}
			elsif (not defined $just_synonyms{$tagtype}{$tagid}) {
				# Keep track of entries that are at the root level
				$root_entries{$tagtype}{$tagid} = 1;
			}

			if (not defined $level{$tagtype}{$tagid}) {
				$level{$tagtype}{$tagid} = 1;
			}

			my %seen = ();
			my %seen_with_level = ();
			my %seen_cycle = ();

			while ($#queue > -1) {
				my ($parentid, $parent_level, $path_ref) = @{shift @queue};

				if ($parentid eq $tagid) {
					my $msg = "$tagid is a parent of itself\n";
					push(@taxonomy_errors, _taxonomy_error("ERROR", "circular_parent", $msg));
				}
				elsif (not defined $seen_with_level{"$parentid\t$parent_level"}) {
					defined $all_parents{$tagtype}{$tagid} or $all_parents{$tagtype}{$tagid} = [];
					if (not defined $seen{$parentid}) {
						push @{$all_parents{$tagtype}{$tagid}}, $parentid;
						$seen{$parentid} = 1;
					}
					$seen_with_level{"$parentid\t$parent_level"} = 1;

					# Check that the level of the parent is at least the level of the child + 1 (parent level)
					if ((not defined $level{$tagtype}{$parentid}) or ($level{$tagtype}{$parentid} < $parent_level)) {
						$level{$tagtype}{$parentid} = $parent_level;
					}

					# Add the parent's parents to the queue
					if (defined $direct_parents{$tagtype}{$parentid}) {
						foreach my $grandparentid (sort keys %{$direct_parents{$tagtype}{$parentid}}) {
							if (defined $path_ref->{$grandparentid}) {
								my $cycle_key = "$parentid\t$grandparentid";
								if (not defined $seen_cycle{$cycle_key}) {
									my $msg
										= "$tagid has an indirect circular parent relation through $parentid -> $grandparentid\n";
									push(@taxonomy_errors, _taxonomy_error("ERROR", "circular_parent", $msg));
									$seen_cycle{$cycle_key} = 1;
								}
								next;
							}

							my $grandparent_level = $parent_level + 1;
							my %next_path = %{$path_ref};
							$next_path{$grandparentid} = 1;
							push @queue, [$grandparentid, $grandparent_level, \%next_path];
							if (   (not defined $level{$tagtype}{$grandparentid})
								or ($level{$tagtype}{$grandparentid} < $grandparent_level))
							{
								$level{$tagtype}{$grandparentid} = $grandparent_level;
							}
						}
					}
				}
			}
		}

		# Compute all children, breadth first

		my %sort_key_parents = ();
		foreach my $tagid (sort keys %{$level{$tagtype}}) {
			my $key = '';
			if (defined $just_synonyms{$tagtype}{$tagid}) {
				$key = '! synonyms ';    # synonyms first
			}
			if (defined $all_parents{$tagtype}{$tagid}) {
				$key .= '> ' . join((' > ', reverse @{$all_parents{$tagtype}{$tagid}})) . ' ';
			}
			$key .= '> ' . $tagid;
			$sort_key_parents{$tagid} = $key;
		}

		open(my $OUT, ">:encoding(UTF-8)", "$result_dir/$tagtype.result.txt");

		print $OUT
			"# The [taxonomy name].results.txt files are generated by build_tags_taxonomy.pl.\n# Do not edit this file manually. Edit instead the [taxonomy name].txt source.\n\n";

		# data structure to export the taxonomy to json format
		my %taxonomy_json = ();
		my %taxonomy_full_json = ();    # including wikipedia abstracts
		my %taxonomy_extended_json = ();    # with extended synonyms

		foreach my $lc (sort keys %{$stopwords{$tagtype}}) {
			next if $lc =~ /\./;    # .orig or .strings
			print $OUT $stopwords{$tagtype}{$lc . ".orig"};
		}
		print $OUT "\n\n";

		foreach my $tagid (
			sort {($sort_key_parents{$a} cmp $sort_key_parents{$b}) || ($a cmp $b)}
			keys %{$level{$tagtype}}
			)
		{

			$taxonomy_json{$tagid} = {name => {}};
			$taxonomy_full_json{$tagid} = {name => {}};
			$taxonomy_extended_json{$tagid} = {name => {}};

			if (defined $direct_parents{$tagtype}{$tagid}) {
				$taxonomy_json{$tagid}{parents} = [];
				$taxonomy_full_json{$tagid}{parents} = [];
				foreach my $parentid (sort keys %{$direct_parents{$tagtype}{$tagid}}) {
					my $lc = $parentid;
					$lc =~ s/^(\w\w):.*/$1/;
					if (not exists $translations_to{$tagtype}{$parentid}{$lc}) {
						my $msg = "$tagid has an undefined parent $parentid\n";
						push(@taxonomy_errors, _taxonomy_error("ERROR", "unknown_parent", $msg));

					}
					else {
						print $OUT "< $lc:" . $translations_to{$tagtype}{$parentid}{$lc} . "\n";
						push @{$taxonomy_json{$tagid}{parents}}, $parentid;
						push @{$taxonomy_full_json{$tagid}{parents}}, $parentid;
					}
				}
			}

			if (defined $direct_children{$tagtype}{$tagid}) {
				$taxonomy_json{$tagid}{children} = [];
				$taxonomy_full_json{$tagid}{children} = [];
				foreach my $childid (sort keys %{$direct_children{$tagtype}{$tagid}}) {
					my $lc = $childid;
					push @{$taxonomy_json{$tagid}{children}}, $childid;
					push @{$taxonomy_full_json{$tagid}{children}}, $childid;
				}
			}

			my $main_lc = $tagid;
			$main_lc =~ s/^(\w\w):.*/$1/;

			my $i = 0;

			# print "taxonomy - compute all children - $tagid - translations \n";

			my $qualifier = '';
			if (defined $just_synonyms{$tagtype}{$tagid}) {
				$qualifier = "synonyms:";

				# remove synonyms that are also tags from just_synonyms
				if (defined $just_tags{$tagtype}{$tagid}) {
					delete $just_synonyms{$tagtype}{$tagid};
				}
			}

			foreach my $lc ($main_lc, sort keys %{$translations_to{$tagtype}{$tagid}}) {
				$i++;

				$taxonomy_json{$tagid}{name}{$lc} = $translations_to{$tagtype}{$tagid}{$lc};
				$taxonomy_full_json{$tagid}{name}{$lc} = $translations_to{$tagtype}{$tagid}{$lc};
				$taxonomy_extended_json{$tagid}{name}{$lc} = $translations_to{$tagtype}{$tagid}{$lc};

				my $lc_tagid = get_string_id_for_lang($lc, $translations_to{$tagtype}{$tagid}{$lc});

				# print "taxonomy - lc: $lc - tagid: $tagid - lc_tagid: $lc_tagid\n";
				if (defined $synonyms_for{$tagtype}{$lc}{$lc_tagid}) {
					if (not(($lc eq $main_lc) and ($i > 1))) {
						print $OUT "$qualifier$lc:" . join(", ", @{$synonyms_for{$tagtype}{$lc}{$lc_tagid}}) . "\n";
					}

					# additives has e-number as their name, and the first synonym is the additive name
					if (    ($tagtype eq "additives")
						and (defined $synonyms_for{$tagtype}{$lc}{$lc_tagid}[1]))
					{
						$taxonomy_json{$tagid}{name}{$lc} .= " - " . $synonyms_for{$tagtype}{$lc}{$lc_tagid}[1];
						$taxonomy_full_json{$tagid}{name}{$lc} .= " - " . $synonyms_for{$tagtype}{$lc}{$lc_tagid}[1];
						$taxonomy_extended_json{$tagid}{name}{$lc}
							.= " - " . $synonyms_for{$tagtype}{$lc}{$lc_tagid}[1];
					}

					# add synonyms to the full taxonomy
					if (defined $synonyms_for{$tagtype}{$lc}{$lc_tagid}) {
						(defined $taxonomy_full_json{$tagid}{synonyms}) or $taxonomy_full_json{$tagid}{synonyms} = {};
						$taxonomy_full_json{$tagid}{synonyms}{$lc} = $synonyms_for{$tagtype}{$lc}{$lc_tagid};
						$taxonomy_extended_json{$tagid}{normalized_synonyms}{$lc}
							= [map {get_string_id_for_lang($lc, $_)} @{$synonyms_for{$tagtype}{$lc}{$lc_tagid}}];
					}

					# add extended synonyms to the extended taxonomy
					if (defined $synonyms_for_extended{$tagtype}{$lc}{$lc_tagid}) {
						(defined $taxonomy_extended_json{$tagid}{synonyms_extended})
							or $taxonomy_extended_json{$tagid}{synonyms_extended} = {};
						$taxonomy_extended_json{$tagid}{normalized_synonyms_extended}{$lc}
							= [sort keys %{$synonyms_for_extended{$tagtype}{$lc}{$lc_tagid}}];
					}
				}
			}

			if (defined $properties{$tagtype}{$tagid}) {

				foreach my $prop_lc (sort keys %{$properties{$tagtype}{$tagid}}) {
					print $OUT "$prop_lc: " . $properties{$tagtype}{$tagid}{$prop_lc} . "\n";
					if ($prop_lc =~ /^(.*):(\w\w)$/) {
						my $prop = $1;
						my $lc = $2;

						(defined $taxonomy_full_json{$tagid}{$prop}) or $taxonomy_full_json{$tagid}{$prop} = {};
						$taxonomy_full_json{$tagid}{$prop}{$lc} = $properties{$tagtype}{$tagid}{$prop_lc};

						if ($prop_lc !~ /^wikipedia/) {
							(defined $taxonomy_json{$tagid}{$prop}) or $taxonomy_json{$tagid}{$prop} = {};
							$taxonomy_json{$tagid}{$prop}{$lc} = $properties{$tagtype}{$tagid}{$prop_lc};
						}

					}
					else {
						$taxonomy_json{$tagid}{$prop_lc} = $properties{$tagtype}{$tagid}{$prop_lc};
						$taxonomy_full_json{$tagid}{$prop_lc} = $properties{$tagtype}{$tagid}{$prop_lc};
					}
				}
			}

			print $OUT "\n";

		}

		close $OUT;

		if (scalar @taxonomy_errors) {

			$log->error("Errors in the $tagtype taxonomy definition:");
			$log->error(join('', map {_taxonomy_error_display($_)} @taxonomy_errors));
			# do we only have duplicate synonyms errors ?
			my $only_duplicate_errors = !(first {$_->{type} ne "duplicate_synonym"} @taxonomy_errors);
			# Disable die for the ingredients taxonomy that is merged with additives, minerals etc.
			# Disable die for the packaging taxonomy as some legit material and shape might have same name

			# ignore errors for ingredients for beauty, pet food, products
			# TODO: reenable when we have cleaned the ingredients taxonomy for beauty, pet food, products
			my $taxonomy_with_duplicate_tolerated;
			if ($options{product_type} eq "food") {
				$taxonomy_with_duplicate_tolerated
					= (($tagtype eq "packaging") or ($tagtype eq "inci_functions"));
			}
			else {
				$taxonomy_with_duplicate_tolerated
					= (($tagtype eq "ingredients") or ($tagtype eq "packaging") or ($tagtype eq "inci_functions"));
			}

			unless ($only_duplicate_errors and $taxonomy_with_duplicate_tolerated) {
				store_config("$result_dir/$tagtype.errors", {errors => \@taxonomy_errors});
				die("Errors in the $tagtype taxonomy definition");
			}
		}

		(-e "$BASE_DIRS{PUBLIC_DATA}/taxonomies") or mkdir("$BASE_DIRS{PUBLIC_DATA}/taxonomies", 0755);

		{
			binmode STDOUT, ":encoding(UTF-8)";

			foreach my $extension_taxonomy_ref (
				["", \%taxonomy_json],
				[".full", \%taxonomy_full_json],
				[".extended", \%taxonomy_extended_json]
				)
			{
				my ($extension, $taxonomy_ref) = @$extension_taxonomy_ref;
				# Output the taxonomy in JSON format
				if (open(my $OUT_JSON, ">", "$BASE_DIRS{PUBLIC_DATA}/taxonomies/$tagtype$extension.json")) {
					print $OUT_JSON encode_json($taxonomy_ref);
					close($OUT_JSON);
				}
				else {
					print
						"Cannot open $BASE_DIRS{PUBLIC_DATA}/taxonomies/$tagtype$extension.json, skipping writing taxonomy to file.\n";
				}
			}
		}

		my $taxonomy_ref = {
			stopwords => $stopwords{$tagtype},
			synonyms => $synonyms{$tagtype},
			just_synonyms => $just_synonyms{$tagtype},
			synonyms_for => $synonyms_for{$tagtype},
			synonyms_for_extended => $synonyms_for_extended{$tagtype},
			translations_from => $translations_from{$tagtype},
			translations_to => $translations_to{$tagtype},
			level => $level{$tagtype},
			direct_parents => $direct_parents{$tagtype},
			direct_children => $direct_children{$tagtype},
			all_parents => $all_parents{$tagtype},
			root_entries => $root_entries{$tagtype},
			properties => $properties{$tagtype},
		};

		if ($publish) {
			store_config("$result_dir/$tagtype.result", $taxonomy_ref);
			store_config("$result_dir/$tagtype.errors", {errors => \@taxonomy_errors});
			put_to_cache($tagtype, $cache_prefix);
		}
	}

	return @taxonomy_errors;
}

=head2 build_all_taxonomies ( $pubish)

Build all taxonomies, including the test taxonomy

=head3 Parameters

=head4 Publish STO file $publish

=cut

sub build_all_taxonomies ($publish) {
	my %errors = ();
	foreach my $taxonomy (@taxonomy_fields, "test") {
		# traces and data_quality_xxx are not real taxonomy per se
		# (but built from allergens and data_quality)
		if ($taxonomy ne "traces" and rindex($taxonomy, 'data_quality_', 0) != 0) {
			my @taxonomy_errors = build_tags_taxonomy($taxonomy, $publish);
			$errors{$taxonomy} = \@taxonomy_errors if @taxonomy_errors;
		}
	}

	return \%errors;
}

=head2 generate_tags_taxonomy_extract ( $tagtype, $tags_ref, $options_ref, $lcs_ref)

Generate an extract of the taxonomy for a specific set of tags.

=head3 Parameters

=head4 tag type $tagtype

=head4 reference to a list of tags ids $tags_ref

=head4 reference to a hash of key/value options

Options:
- fields: comma separated lists of fields (e.g. "name,description,vegan:en,inherited:vegetarian:en" )

Properties can be requested with their name (e.g."description") or name + a specific language (e.g. "vegan:en").
Only properties directly defined for the entry are returned.
To include inherited properties from parents, prefix the property with "inherited:" (e.g. "inherited:vegan:en").

- include_parents: include entries for all direct parents of the requested tags
- include_children: include entries for all direct children of the requested tags

=head4 reference to an array of language codes

Languages for which we want to extract names, synonyms, properties.

=cut

sub generate_tags_taxonomy_extract ($tagtype, $tags_ref, $options_ref, $lcs_ref) {

	$log->debug("generate_tags_taxonomy_extract",
		{tagtype => $tagtype, tags_ref => $tags_ref, options_ref => $options_ref, lcs_ref => $lcs_ref})
		if $log->is_debug();

	# Return empty hash if tagtype is not defined or the taxonomy does not exist
	if ((not defined $tagtype) or (not defined $translations_to{$tagtype})) {
		$log->debug("taxonomy not found", {tagtype => $tagtype}) if $log->is_debug();
		return {};
	}

	# For the options include_children or include_parents,
	# we will need to include data for more tags than requested.
	# @tags will hold the tags to include

	my @tags = ();
	my %requested_tags = ();
	my %included_tags = ();

	# Requested tags
	foreach my $tagid (@$tags_ref) {
		push @tags, $tagid;
		$requested_tags{$tagid} = 1;
		$included_tags{$tagid} = 1;
	}

	# Root entries
	if ((defined $options_ref) and ($options_ref->{include_root_entries})) {
		if (defined $root_entries{$tagtype}) {
			foreach my $tagid (sort keys %{$root_entries{$tagtype}}) {
				push @tags, $tagid;
				$requested_tags{$tagid} = 1;
				$included_tags{$tagid} = 1;
			}
		}
	}

	my $include_all_fields = 0;
	my $fields_ref = {};
	my @inherited_properties = ();
	if ((defined $options_ref) and (defined $options_ref->{fields})) {
		foreach my $field (split(/,/, $options_ref->{fields})) {
			# Compute a list of the requested inherited properties,
			# as we will populate them directly
			if ($field =~ /^inherited:(.*):(\w\w)$/) {
				my $prop = $1;
				my $lc = $2;
				push @inherited_properties, [$prop, $lc];
			}
			# Compute a hash of the other requested fields
			# as we will go through all existing properties
			else {
				$fields_ref->{$field} = 1;
			}
		}
	}
	else {
		$include_all_fields = 1;
	}

	my $taxonomy_ref = {};

	while (my $tagid = shift @tags) {

		$taxonomy_ref->{$tagid} = {};

		# Handle parent fields

		if (defined $direct_parents{$tagtype}{$tagid}) {

			$taxonomy_ref->{$tagid}{parents} = [];
			foreach my $parentid (sort keys %{$direct_parents{$tagtype}{$tagid}}) {
				if (($include_all_fields) or (defined $fields_ref->{parents})) {
					exists $taxonomy_ref->{$tagid}{parents} or $taxonomy_ref->{$tagid}{parents} = [];
					push @{$taxonomy_ref->{$tagid}{parents}}, $parentid;
				}
				# Include parents if the tag is one of the initially requested tags
				# so that we don't also add parents of parents.
				# Also check that the parent has not been already included.
				if (    (defined $options_ref)
					and ($options_ref->{include_parents})
					and ($requested_tags{$tagid})
					and (not exists $included_tags{$parentid}))
				{
					# Add parent to list of tags to process and included_tags, while leaving it outside of requested_tags
					push @tags, $parentid;
					$included_tags{$parentid} = 1;
				}
			}
		}

		# Handle children fields

		if (defined $direct_children{$tagtype}{$tagid}) {

			foreach my $childid (sort keys %{$direct_children{$tagtype}{$tagid}}) {
				if (($include_all_fields) or (defined $fields_ref->{children})) {
					exists $taxonomy_ref->{$tagid}{children} or $taxonomy_ref->{$tagid}{children} = [];
					push @{$taxonomy_ref->{$tagid}{children}}, $childid;
				}
				# Include children if the tag is one of the initially requested tags
				# so that we don't also add children of children.
				# Also check that the child has not been already included.
				if (    (defined $options_ref)
					and ($options_ref->{include_children})
					and ($requested_tags{$tagid})
					and (not exists $included_tags{$childid}))
				{
					# Add child to list of tags to process and included_tags, while leaving it outside of requested_tags
					push @tags, $childid;
					$included_tags{$childid} = 1;
				}
			}
		}

		# Handle name and synonyms fields

		if (    (($include_all_fields) or (defined $fields_ref->{name}))
			and (defined $translations_to{$tagtype}{$tagid}))
		{

			$taxonomy_ref->{$tagid}{name} = {};

			foreach my $lc (@{$lcs_ref}) {

				if (defined $translations_to{$tagtype}{$tagid}{$lc}) {
					$taxonomy_ref->{$tagid}{name}{$lc} = $translations_to{$tagtype}{$tagid}{$lc};
				}

				my $lc_tagid = get_string_id_for_lang($lc, $translations_to{$tagtype}{$tagid}{$lc});

				if (defined $synonyms_for{$tagtype}{$lc}{$lc_tagid}) {

					# additives has e-number as their name, and the first synonym is the additive name
					if (    ($tagtype eq "additives")
						and (defined $synonyms_for{$tagtype}{$lc}{$lc_tagid}[1]))
					{
						$taxonomy_ref->{$tagid}{name}{$lc} .= " - " . $synonyms_for{$tagtype}{$lc}{$lc_tagid}[1];
					}

					# add synonyms to the full taxonomy
					if (    (($include_all_fields) or (defined $fields_ref->{synonyms}))
						and (defined $synonyms_for{$tagtype}{$lc}{$lc_tagid}))
					{
						(defined $taxonomy_ref->{$tagid}{synonyms}) or $taxonomy_ref->{$tagid}{synonyms} = {};
						$taxonomy_ref->{$tagid}{synonyms}{$lc} = $synonyms_for{$tagtype}{$lc}{$lc_tagid};
					}
				}
			}
		}

		# Handle properties that are directly defined for the tags

		if (defined $properties{$tagtype}{$tagid}) {

			foreach my $prop_lc (keys %{$properties{$tagtype}{$tagid}}) {

				# properties are of the form [property_name]:[2 letter language code]
				my ($prop, $lc) = split(/:/, $prop_lc);

				if (
					# Include the property in all requested languages if the property
					# is specified without a language in the fields parameter
					# or if the fields parameter is not specified.

					((($include_all_fields) or (defined $fields_ref->{$prop})) and (grep({/^$lc$/} @$lcs_ref)))

					# Also include the property if it was requested in a specific language
					# e.g. fields=vegan:en
					# as some properties are defined only for English

					or ((defined $fields_ref) and (defined $fields_ref->{$prop_lc}))

					)
				{

					(defined $taxonomy_ref->{$tagid}{$prop}) or $taxonomy_ref->{$tagid}{$prop} = {};
					$taxonomy_ref->{$tagid}{$prop}{$lc} = $properties{$tagtype}{$tagid}{$prop_lc};
				}
			}
		}

		# Handle inherited properties
		foreach my $property_ref (@inherited_properties) {

			my $prop = $property_ref->[0];
			my $lc = $property_ref->[1];
			my $property_value = get_inherited_property($tagtype, $tagid, "$prop:$lc");
			if (defined $property_value) {
				(defined $taxonomy_ref->{$tagid}{$prop}) or $taxonomy_ref->{$tagid}{$prop} = {};
				# If we already have a value for the property (because it's a direct property of the tag)
				# then the inherited value is the same.
				# For simplicity we return the value for both direct and inherited properties in the same field.
				$taxonomy_ref->{$tagid}{$prop}{$lc} = $property_value;
			}
		}
	}

	return $taxonomy_ref;
}

sub retrieve_tags_taxonomy ($tagtype, $die_if_taxonomy_cannot_be_loaded = 0) {

	$taxonomy_fields{$tagtype} = $tagtype;
	$tags_fields{$tagtype} = 1;

	my $result_dir = "$BASE_DIRS{CACHE_BUILD}/taxonomies-result";

	my $file = $tagtype;
	if ($tagtype eq "traces") {
		$file = "allergens";
	}
	elsif (rindex($tagtype, 'data_quality_', 0) == 0) {
		$file = "data_quality";
	}

	my $taxonomy_ref = retrieve_config("$result_dir/$file.result");

	if (not defined $taxonomy_ref) {
		if ($die_if_taxonomy_cannot_be_loaded) {
			$log->error("Could not load taxonomy $tagtype - dying") if $log->is_error();
			die("Could not load taxonomy: $result_dir/$file.result");
		}
		else {
			$log->info("Could not load taxonomy $tagtype - skipping") if $log->is_info();
			return;
		}
	}

	$loaded_taxonomies{$tagtype} = 1;
	$stopwords{$tagtype} = $taxonomy_ref->{stopwords};
	_invalidate_stopwords_regexps($tagtype);
	$synonyms{$tagtype} = $taxonomy_ref->{synonyms};
	$synonyms_for{$tagtype} = $taxonomy_ref->{synonyms_for};
	$synonyms_for_extended{$tagtype} = $taxonomy_ref->{synonyms_for_extended};
	$just_synonyms{$tagtype} = $taxonomy_ref->{just_synonyms};
	# %just_synonyms was not included in taxonomies previously
	if (not exists $just_synonyms{$tagtype}) {
		$just_synonyms{$tagtype} = {};
	}
	$translations_from{$tagtype} = $taxonomy_ref->{translations_from};
	$translations_to{$tagtype} = $taxonomy_ref->{translations_to};
	$level{$tagtype} = $taxonomy_ref->{level};
	$direct_parents{$tagtype} = $taxonomy_ref->{direct_parents};
	$depth{$tagtype} = {};
	$direct_children{$tagtype} = $taxonomy_ref->{direct_children};
	$all_parents{$tagtype} = $taxonomy_ref->{all_parents};
	$root_entries{$tagtype} = $taxonomy_ref->{root_entries};
	$properties{$tagtype} = $taxonomy_ref->{properties};

	$special_tags{$tagtype} = [];
	if (open(my $IN, "<:encoding(UTF-8)", "$BASE_DIRS{TAXONOMIES_SRC}/special_$file.txt")) {

		while (<$IN>) {

			my $line = $_;
			chomp($line);
			$line =~ s/\s+$//s;

			next if (($line =~ /^#/) or ($line eq ""));
			my $type = "with";
			if ($line =~ /^-(.*)/) {
				$type = "without";
				$line = $1;
			}
			my $tagid = canonicalize_taxonomy_tag("en", $tagtype, $line);

			print "special_tag - line:<$line> - tagid:<$tagid>\n";

			if ($tagid ne "") {
				push @{$special_tags{$tagtype}},
					{
					tagid => $tagid,
					type => $type,
					};
			}
		}

		close($IN);
	}

	return;
}

sub country_to_cc ($country) {
	if (not defined $country) {
		return;
	}
	if ($country eq 'en:world') {
		return 'world';
	}
	elsif (defined $properties{countries}{$country}{"country_code_2:en"}) {
		return lc($properties{countries}{$country}{"country_code_2:en"});
	}

	return;
}

sub cc_to_country($cc) {
	if (not defined $cc) {
		return "";
	}
	return $country_codes{$cc} // "";
}

sub init_languages() {
	# Build map of language codes and names

	%language_codes = ();
	my %language_codes_reverse = ();

	%Languages = ();    # Hash of language codes, will be used to initialize %Lang::Langs

	foreach my $language (keys %{$properties{languages}}) {

		my $lc = lc($properties{languages}{$language}{"language_code_2:en"});

		$language_codes{$lc} = $language;
		$language_codes_reverse{$language} = $lc;

		# %Languages will be passed to Lang::build_lang() to populate language names and
		# to initialize to the English value all missing values for all the languages
		$Languages{$lc} = $translations_to{languages}{$language};
	}

	return;
}

sub init_countries() {
	# Build map of local country names in official languages to (country, language)

	$log->info("Building a map of local country names in official languages to (country, language)") if $log->is_info();

	%country_names = ();
	%country_codes = ();
	%country_codes_reverse = ();
	%country_languages = ();

	foreach my $country (sort keys %{$properties{countries}}) {

		my $cc = country_to_cc($country);
		if (not(defined $cc)) {
			next;
		}

		$country_codes{$cc} = $country;
		$country_codes_reverse{$country} = $cc;

		$country_languages{$cc} = ['en'];
		if (defined $properties{countries}{$country}{"language_codes:en"}) {
			$country_languages{$cc} = [];
			foreach my $language (split(",", $properties{countries}{$country}{"language_codes:en"})) {
				$language = get_string_id_for_lang("no_language", $language);
				$language =~ s/-/_/;
				push @{$country_languages{$cc}}, $language;
				my $name = $translations_to{countries}{$country}{$language};
				my $nameid = get_string_id_for_lang("no_language", $name);
				if (not defined $country_names{$nameid}) {
					$country_names{$nameid} = [$cc, $country, $language];
				}
			}
		}
		elsif ($country ne 'en:world') {
			$log->warn("No language_codes:en for country $country") if $log->is_warn();
		}
	}
	return;
}

=head2 init_taxonomies($die_if_some_taxonomies_cannot_be_loaded = 0)

Initialize all taxonomies. This function is called when the Tags.pm module is loaded,
in order to load all available taxonomies, as most scripts / modules that load Tags.pm
expect taxonomies to be loaded.

It is also called by lib/startup_apache.pl startup script with the $die_if_some_taxonomies_cannot_be_loaded set to 1.

=head3 Parameters

=head4 die if some taxonomies cannot be loaded $die_if_some_taxonomies_cannot_be_loaded

If set to 1, the function will die if some taxonomies cannot be loaded.

=cut

sub init_taxonomies($die_if_some_taxonomies_cannot_be_loaded = 0) {
	# this is only to avoid loading data when we check compilation
	return if ($ENV{PO_NO_LOAD_DATA});

	# load all tags images

	# print STDERR "Tags.pm - loading tags images\n";
	if (opendir my $DH2, "$www_root/images/lang") {
		foreach my $langid (sort readdir($DH2)) {
			next if $langid eq '.';
			next if $langid eq '..';
			next if ((length($langid) ne 2) and not($langid eq 'other'));

			if (-e "$www_root/images/lang/$langid") {
				opendir my $DH, "$www_root/images/lang/$langid" or die "Couldn't open the current directory: $!";
				foreach my $tagtype (sort readdir($DH)) {
					next if $tagtype =~ /\./;
					#print STDERR "Tags: loading tagtype images $langid/$tagtype\n";
					load_tags_images($langid, $tagtype);
				}
				closedir($DH);
			}

		}
		closedir($DH2);
	}
	else {
		$log->warn("The $lang_dir directory could not be opened.") if $log->is_warn();
		$log->warn("Tags images could not be loaded.") if $log->is_warn();
	}

	foreach my $taxonomyid (@ProductOpener::Config::taxonomy_fields) {
		# Taxonomies are loaded when Tags.pm is loaded, and then again by load_data():
		# skip the ones that are already loaded (taxonomies that failed to load are retried)
		next if $loaded_taxonomies{$taxonomyid};
		$log->info("loading taxonomy $taxonomyid");
		retrieve_tags_taxonomy($taxonomyid, $die_if_some_taxonomies_cannot_be_loaded);
	}
	# ingredients_original uses the ingredients taxonomy
	$taxonomy_fields{"ingredients_original"} = "ingredients";
	# mandatory_additive_class uses additives_classes
	$taxonomy_fields{"mandatory_additive_class"} = "additives_classes";

	init_languages();
	init_countries();

	return;
}

my %and = (
	en => " and ",
	cs => " a ",
	da => " og ",
	de => " und ",
	es => " y ",
	fi => " ja ",
	fr => " et ",
	it => " e ",
	nl => " en ",
	pt => " e ",
);

=head2 gen_tags_hierarchy_taxonomy($tag_lc, $tagtype, $tags_list)

Generate a list of tags including the parents of the tags in the input list.

Tags are sorted by level (length of the longest chain of children: 1 for leaf nodes) and then alphabetically.

=head3 Parameters

=head4 tag type $tagtype

=head4 comma-separated list of tags $tags_list

=cut

sub gen_tags_hierarchy_taxonomy ($tag_lc, $tagtype, $tags_list) {

	# $tags_list  ->  comma-separated list of tags, not in a specific order

	if ((not defined $tags_list) or ($tags_list =~ /^\s*$/)) {
		return ();
	}

	return gen_tags_list_with_parents($tag_lc, $tagtype, [split(/\s*,\s*/, $tags_list)]);
}

=head2 gen_tags_list_with_parents($tag_lc, $tagtype, $tags_ref)

Generate a list of tags including the parents of the tags in the input list.

Tags are sorted by level (length of the longest chain of children: 1 for leaf nodes) and then alphabetically.

=head3 Parameters

=head4 tag type $tagtype

=head4 reference to a list of tags $tags_ref

=cut

sub gen_tags_list_with_parents($tag_lc, $tagtype, $tags_ref) {

	# If the tagtype is not a taxonomy, we just unique the tags and return them in the same order
	if (not defined $all_parents{$tagtype}) {
		my %seen = ();
		my @unique_tags = ();
		foreach my $tag (@$tags_ref) {
			next if $tag eq '';
			if (not exists $seen{$tag}) {
				push @unique_tags, $tag;
				$seen{$tag} = 1;
			}
		}
		return @unique_tags;
	}

	my %tags = ();

	my $and = $and{$tag_lc} || " and ";

	if (not defined $tags_ref) {
		return ();
	}

	foreach my $tag (@$tags_ref) {
		my $l = $tag_lc;
		if ($tag =~ /^(\w\w):/) {
			$l = $1;
			$tag = $';
		}
		next if $tag eq '';
		my $canon_tag = canonicalize_taxonomy_tag($l, $tagtype, $tag);
		my @canon_tags = ($canon_tag);

		# Try to split unrecognized tags (e.g. "known tag and other known tag" -> "known tag, other known tag"

		if (($tag =~ /^(.*)$and(.*)$/i) and (not exists_taxonomy_tag($tagtype, $canon_tag))) {

			my $tag1 = $1;
			my $tag2 = $2;

			my $canon_tag1 = canonicalize_taxonomy_tag($l, $tagtype, $tag1);
			my $canon_tag2 = canonicalize_taxonomy_tag($l, $tagtype, $tag2);

			if (    (exists_taxonomy_tag($tagtype, $canon_tag1))
				and (exists_taxonomy_tag($tagtype, $canon_tag2)))
			{
				@canon_tags = ($canon_tag1, $canon_tag2);
			}
		}

		foreach my $canon_tag_i (@canon_tags) {

			next if $canon_tag_i eq '';
			if ($canon_tag_i =~ /:$/) {
				#print STDERR "taxonomy - empty tag: $tag - l: $l - tagid: $tagid - tag_lc: >$tags_list< \n";
				next;
			}
			$tags{$canon_tag_i} = 1;
			if (defined $all_parents{$tagtype}{$canon_tag_i}) {
				foreach my $parentid (@{$all_parents{$tagtype}{$canon_tag_i}}) {
					$tags{$parentid} = 1;
				}
			}
		}
	}

	my @sorted_list = sort {
		(((defined $level{$tagtype}{$b}) ? $level{$tagtype}{$b} : 0)
			<=> ((defined $level{$tagtype}{$a}) ? $level{$tagtype}{$a} : 0))
			|| ($a cmp $b)
	} keys %tags;

	return @sorted_list;
}

=head2 get_tag_with_parents ($tagtype, $tagid)

Given a canonical tagid, return a list of the tag and all its parents,
sorted by closeness to the tag (the tag itself first, then its parents, then the parents of the parents, etc.)
and alphabetical order for parents with the same closeness.

=cut

sub get_tag_with_parents ($tagtype, $tagid) {

	my @tag_with_parents = ($tagid);

	if (defined $all_parents{$tagtype}{$tagid}) {
		push @tag_with_parents, @{$all_parents{$tagtype}{$tagid}};
	}

	return @tag_with_parents;
}

=head2 get_tag_direct_children ($tagtype, $tagid)

Given a canonical tagid, return the list of its direct children, in alphabetical order of their ids.

=cut

sub get_tag_direct_children ($tagtype, $tagid) {

	my @children = sort keys %{$direct_children{$tagtype}{$tagid} // {}};
	return @children;
}

sub gen_ingredients_tags_hierarchy_taxonomy ($tag_lc, $tags_list) {
	# $tags_list  ->  comma-separated list of tags, not in a specific order

	# for ingredients, we should keep the order
	# question: what do do with parents?
	# put the parents after the ingredient
	# do not put parents that have already been added after another ingredient

	my $tagtype = "ingredients";

	if (not defined $all_parents{$tagtype}) {
		$log->warning("all_parents{\$tagtype} not defined", {tagtype => $tagtype}) if $log->is_warning();
		return (split(/\s*,\s*/, $tags_list));
	}

	my @tags = ();
	my %seen = ();

	foreach my $tag2 (split(/\s*,\s*/, $tags_list)) {
		my $tag = $tag2;
		my $l = $tag_lc;
		if ($tag =~ /^(\w\w):/) {
			$l = $1;
			$tag = $';
		}
		next if $tag eq '';
		$tag = canonicalize_taxonomy_tag($l, $tagtype, $tag);
		next if $tag eq '';
		if ($tag =~ /:$/) {
			#print STDERR "taxonomy - empty tag: $tag - l: $l - tag_lc: >$tags_list< \n";
			next;
		}

		if (not exists $seen{$tag}) {
			push @tags, $tag;
			$seen{$tag} = 1;
		}

		if (defined $all_parents{$tagtype}{$tag}) {
			foreach my $parentid (@{$all_parents{$tagtype}{$tag}}) {
				if (not exists $seen{$parentid}) {
					push @tags, $parentid;
					$seen{$parentid} = 1;
				}
			}
		}
	}

	return @tags;
}

sub get_city_code ($tag) {

	my $city_code = uc(get_string_id_for_lang("no_language", $tag));
	$city_code =~ s/^(EMB|FR)/FREMB/i;
	$city_code =~ s/CE$//i;
	$city_code =~ s/-//g;
	$city_code =~ s/(\d{5})\d+/$1/;
	$city_code =~ s/[A-Z]+$//i;
	# print STDERR "get_city_code : tag: $tag - city_code: $city_code \n";
	return $city_code;
}

# This function is not efficient (calls too many other functions) and should be removed
sub get_tag_css_class ($target_lc, $tagtype, $tag) {

	$target_lc =~ s/_.*//;
	$tag = display_taxonomy_tag($target_lc, $tagtype, $tag);

	my $canon_tagid = canonicalize_taxonomy_tag($target_lc, $tagtype, $tag);

	# Don't treat users as tags.
	if (   ($tagtype eq 'photographers')
		or ($tagtype eq 'editors')
		or ($tagtype eq 'informers')
		or ($tagtype eq 'correctors')
		or ($tagtype eq 'checkers'))
	{
		return "";
	}

	my $css_class = "tag ";
	if (not exists_taxonomy_tag($tagtype, $canon_tagid)) {
		$css_class .= "user_defined";
	}
	else {
		$css_class .= "well_known";
	}

	return $css_class;
}

sub display_tag_name ($tagtype, $tag) {

	my $tag_name = display_tag($tagtype, $tag);

	# do not display UUIDs yuka-UnY4RExZOGpoTVVWb01aajN4eUY2UHRJNDY2cWZFVzhCL1U0SVE9PQ
	# but just yuka - user
	if ($tagtype =~ /^(users|correctors|editors|informers|correctors|photographers|checkers)$/) {
		$tag_name =~ s/\.(.*)/ - user/;
	}
	return $tag_name;
}

sub display_tag_link ($tagtype, $tag) {

	return "" if not defined $tag;

	$tag = canonicalize_tag($tagtype, $tag);

	my $path = $tag_type_plural{$tagtype}{$lc};

	my $tag_lc = $lc;
	if ($tag =~ /^(\w\w):/) {
		$tag_lc = $1;
		$tag = $';
	}

	if ($tagtype =~ /^(users|correctors|editors|informers|correctors|photographers|checkers|team)$/) {
		$tag_lc = "no_language";
	}

	my $tagid = $tag;
	my $tagurl = get_tag_url_id($tagtype, $tagid);

	my $display_tag = display_tag_name($tagtype, $tag);

	my $html;
	if ((defined $tag_lc) and ($tag_lc ne $lc)) {
		$html = "<a href=\"/facets/$path/$tagurl\" lang=\"$tag_lc\">$display_tag</a>";
	}
	else {
		$html = "<a href=\"/facets/$path/$tagurl\">$display_tag</a>";
	}

	if ($tagtype eq 'emb_codes') {
		my $city_code = get_city_code($tagid);

		init_emb_codes() unless %emb_codes_cities;
		if (defined $emb_codes_cities{$city_code}) {
			$html .= " - " . display_tag_link('cities', $emb_codes_cities{$city_code});
		}
	}

	return $html;
}

=head2 canonicalize_taxonomy_tag_link ($target_lc, $tagtype, $tag, $tag_prefix = undef)

Returns a link to the canonicalized tag

=head3 Arguments

=head4 $tagtype

=head4 $tagid

=head4 $tag_prefix (optional)

Can be - to indicate that the tag is a negative tag

=cut

sub canonicalize_taxonomy_tag_link ($target_lc, $tagtype, $tag, $tag_prefix = undef) {

	$target_lc =~ s/_.*//;
	$tag = display_taxonomy_tag($target_lc, $tagtype, $tag);
	my $tagurl = get_tag_url_id($tagtype, $tag);
	my $path = $tag_type_plural{$tagtype}{$target_lc};
	return "/$path/" . ($tag_prefix // '') . $tagurl;
}

# The display_taxonomy_tag_link function makes many calls to other functions, in particular it calls twice display_taxonomy_tag_link
# Will be replaced by display_taxonomy_tag_link_new function

sub display_taxonomy_tag_link ($target_lc, $tagtype, $tag) {

	my $taxonomy = $taxonomy_fields{$tagtype};

	$target_lc =~ s/_.*//;
	$tag = display_taxonomy_tag($target_lc, $taxonomy, $tag);
	my $tagid = $tag;
	my $tagurl = get_tag_url_id($tagtype, $tagid);

	my $tag_lc;
	if ($tag =~ /^(\w\w):/) {
		$tag_lc = $1;
		$tag = $';
	}

	my $path = $tag_type_plural{$tagtype}{$target_lc} // '';

	my $css_class = get_tag_css_class($target_lc, $tagtype, $tag);

	my $html;
	if ((defined $tag_lc) and ($tag_lc ne $target_lc)) {
		$html = "<a href=\"/facets/$path/$tagurl\" class=\"$css_class\" lang=\"$tag_lc\">$tag_lc:$tag</a>";
	}
	else {
		$html = "<a href=\"/facets/$path/$tagurl\" class=\"$css_class\">$tag</a>";
	}

	if ($tagtype eq 'emb_codes') {
		my $city_code = get_city_code($tagid);

		init_emb_codes() unless %emb_codes_cities;
		if (defined $emb_codes_cities{$city_code}) {
			$html .= " - " . display_tag_link('cities', $emb_codes_cities{$city_code});
		}
	}

	return $html;
}

# get_taxonomy_tag_and_link_for_lang computes the display text and link
# in a target language for a canonical tagid
# It returns a hash ref with:
# - display : text of the link in the target language, or English
# - display_lc : language code of the language returned in display
# - known : 0 or 1, indicates if the input tagid exists in the taxonomy
# - tagurl : escaped link to the tag, without the tag type path component

sub get_taxonomy_tag_and_link_for_lang ($target_lc, $tagtype, $tagid) {

	my $taxonomy = $taxonomy_fields{$tagtype};

	my $exists_in_taxonomy = exists_taxonomy_tag($tagtype, $tagid) || 0;
	my $display = display_taxonomy_tag($target_lc, $tagtype, $tagid);

	my $display_lc = $target_lc;
	my $display_lc_prefix = "";
	my $display_tag = $display;

	if ($display =~ /^((\w\w):)/) {
		$display_lc_prefix = $1;
		$display_lc = $2;
		$display_tag = $';
	}

	# 2024/04/13 new tag refactor: don't normalize tag urls
	# my $tagurlid = get_string_id_for_lang($display_lc, $display_tag);
	my $tagurlid = $display_tag;
	if ($tagurlid =~ /[^a-zA-Z0-9-]/) {
		$tagurlid = URI::Escape::XS::encodeURIComponent($display_tag);
	}

	my $tagurl = $display_lc_prefix . $tagurlid;

	my $css_class = "";
	my $html_lang = "";

	# Don't treat users as tags.
	if (
		not(   ($tagtype eq 'photographers')
			or ($tagtype eq 'editors')
			or ($tagtype eq 'informers')
			or ($tagtype eq 'correctors')
			or ($tagtype eq 'checkers'))
		)
	{
		$css_class = "tag ";

		if ($exists_in_taxonomy) {
			$css_class .= "known ";
		}
		else {
			$css_class .= "user_defined ";
		}

		if ($display_lc ne $lc) {
			$html_lang = ' lang="' . $display_lc . '"';
		}

	}

	my $tag_ref = {
		tagid => $tagid,
		display => $display,
		display_lc => $display_lc,
		tagurl => $tagurl,
		known => $exists_in_taxonomy,
		css_class => $css_class,
		html_lang => $html_lang,
	};

	return $tag_ref;
}

=head2 display_tags_list ($tagtype, $tags_list_ref)

Returns a comma-separated list of links for the tags in the input list.

This function is only for non taxonomized tags, like stores.

=head3 Arguments

=head4 $tagtype

The tag type of the tags in the input list.

=head4 $tags_list_ref

A reference to a list of tags (not tag ids).

=cut

sub display_tags_list ($tagtype, $tags_list_ref) {

	my $html = '';
	my $images = '';
	if (not defined $tags_list_ref) {
		return '';
	}
	foreach my $tag (@{$tags_list_ref}) {
		$html .= display_tag_link($tagtype, $tag) . ", ";

		my $tagid = get_string_id_for_lang($lc, $tag);
		if (defined $tags_images{$lc}{$tagtype}{$tagid}) {
			my $img = $tags_images{$lc}{$tagtype}{$tagid};
			my $size = '';
			if ($img =~ /\.(\d+)x(\d+)/) {
				$size = " width=\"$1\" height=\"$2\"";
			}
			my $alt = display_taxonomy_tag_name($lc, $tagtype, $tag);
			$images .= <<HTML
<img src="/images/lang/$lc/$tagtype/$img"$size/ style="display:inline" alt="$alt">
HTML
				;
		}
	}
	$html =~ s/, $//;
	if ($images ne '') {
		$html .= "<br />$images";
	}

	return $html;
}

sub display_tag_and_parents_taxonomy ($tagtype, $tagid) {

	my $target_lc = $lc;
	my $html = '';

	if ((defined $all_parents{$tagtype}) and (defined $all_parents{$tagtype}{$tagid})) {
		foreach my $parentid (@{$all_parents{$tagtype}{$tagid}}) {
			$html = display_taxonomy_tag_link($target_lc, $tagtype, $parentid) . ', ' . $html;
		}
	}

	$html =~ s/, $//;

	return $html;
}

sub display_parents_and_children ($target_lc, $tagtype, $tagid) {

	$target_lc =~ s/_.*//;
	my $html = '';

	if (defined $taxonomy_fields{$tagtype}) {

		# print STDERR "family - $target_lc - tagtype: $tagtype - tagid: $tagid - all_parents{$tagtype}{$tagid}: $all_parents{$tagtype}{$tagid} - direct_children{$tagtype}{$tagid}: $direct_children{$tagtype}{$tagid}\n";

		if ((defined $all_parents{$tagtype}) and (defined $all_parents{$tagtype}{$tagid})) {
			$html .= "<p>" . lang("tag_belongs_to") . "</p>\n";
			$html .= "<p>" . display_tag_and_parents_taxonomy($tagtype, $tagid) . "</p>\n";
		}

		if ((defined $direct_children{$tagtype}) and (defined $direct_children{$tagtype}{$tagid})) {
			$html .= "<p>" . lang("tag_contains") . "</p><ul>\n";
			foreach my $childid (sort keys %{$direct_children{$tagtype}{$tagid}}) {
				$html .= "<li>" . display_taxonomy_tag_link($target_lc, $tagtype, $childid) . "</li>\n";
			}
			$html .= "</ul>\n";
		}
	}

	return $html;
}

sub display_tags_hierarchy ($tagtype, $tags_ref) {

	my $html = '';
	my $images = '';
	if (defined $tags_ref) {
		foreach my $tag (@{$tags_ref}) {
			$html .= display_tag_link($tagtype, $tag) . ", ";

			#			print STDERR "abbio - lc: $lc - tagtype: $tagtype - tag: $tag\n";

			my $tagid = get_string_id_for_lang($lc, $tag);
			if (defined $tags_images{$lc}{$tagtype}{$tagid}) {
				my $img = $tags_images{$lc}{$tagtype}{$tagid};
				my $size = '';
				if ($img =~ /\.(\d+)x(\d+)/) {
					$size = " width=\"$1\" height=\"$2\"";
				}
				# print STDERR "abbio - lc: $lc - tagtype: $tagtype - tag: $tag - img: $img\n";
				my $alt = display_taxonomy_tag_name($lc, $tagtype, $tag);
				$images .= <<HTML
<img src="/images/lang/$lc/$tagtype/$img"$size/ style="display:inline" alt="$alt">
HTML
					;
			}
		}
		$html =~ s/, $//;
		if ($images ne '') {
			$html .= "<br />$images";
		}
	}
	return $html;
}

=head2 get_tag_image ( $target_lc, $tagtype, $canon_tagid )

If an image is associated to a tag, return its relative url, otherwise return undef.

=head3 Arguments

=head4 $target_lc

The desired language for the image. If an image is not available in the target language,
it can be returned in English or in the tag language.

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $canon_tagid

=cut

sub get_tag_image ($target_lc, $tagtype, $canon_tagid) {

	# Build an ordered list of languages that the image can be in
	my @languages = ($target_lc, "xx", "en");
	if ($canon_tagid =~ /^(\w\w):/) {
		push @languages, $1;
	}

	# Record which language we tested, as the list can contain the same language multiple times
	my %seen_lc = ();

	foreach my $l (@languages) {
		next if defined $seen_lc{$l};
		$seen_lc{$l} = 1;
		my $translation = display_taxonomy_tag($l, $tagtype, $canon_tagid);
		# Support both unaccented and possibly deaccented image file name
		foreach
			my $imgid (get_string_id_for_lang("no_language", $translation), get_string_id_for_lang($l, $translation))
		{
			if (defined $tags_images{$l}{$tagtype}{$imgid}) {
				return "/images/lang/$l/$tagtype/" . $tags_images{$l}{$tagtype}{$imgid};
			}
		}
	}

	return;
}

=head2 display_tags_hierarchy_taxonomy ( $target_lc, $tagtype, $tags_ref )

Generates a comma separated list of tags in the target language, with links and images.

=head3 Arguments

=head4 $target_lc

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tags_ref

Reference to a list of tags. (usually the *_tags field corresponding to the tag type)

=cut

sub display_tags_hierarchy_taxonomy ($target_lc, $tagtype, $tags_ref) {

	# $target_lc =~ s/_.*//;
	my $tag_lc = undef;

	my $html = '';
	my $images = '';
	if (defined $tags_ref) {
		foreach my $tag (@{$tags_ref}) {
			$html .= display_taxonomy_tag_link($target_lc, $tagtype, $tag) . ", ";

			my $canon_tagid = canonicalize_taxonomy_tag($target_lc, $tagtype, $tag);
			my $img = get_tag_image($target_lc, $tagtype, $canon_tagid);

			if ($img) {
				my $size = '';
				if ($img =~ /\.(\d+)x(\d+)/) {
					$size = " width=\"$1\" height=\"$2\"";
				}
				my $alt = display_taxonomy_tag_name($target_lc, $tagtype, $tag);

				$images .= <<HTML
<img src="$img"$size/ style="display:inline" alt="$alt">
HTML
					;
			}
		}
		$html =~ s/, $//;
		if ($images ne '') {
			$html .= "<br />$images";
		}
	}
	return $html;
}

=head2 list_taxonomy_tags_in_language ( $target_lc, $tagtype, $tags_ref )

Generates a comma separated (with a space after the comma) list of tags in the target language.

=head3 Arguments

=head4 $target_lc

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tags_ref

Reference to a list of tags. (usually the *_tags field corresponding to the tag type)

The tags are expected to be in their canonical format.

=cut

sub list_taxonomy_tags_in_language ($target_lc, $tagtype, $tags_ref) {

	# $target_lc =~ s/_.*//;

	if (defined $tags_ref) {
		return join(', ', map({display_taxonomy_tag($target_lc, $tagtype, $_)} @{$tags_ref}));
	}
	else {
		return "";
	}
}

=head2 display_tag ($tagtype, $tagid)

Return the display name of a tag.

=cut

sub display_tag ($tagtype, $tagid) {

	my $tag = $tagid;

	if ($tagtype eq 'emb_codes') {

		$tag = uc($tag);

		$tag = normalize_packager_codes($tag);
		$tag = localize_packager_code($tag);
	}

	elsif ($tagtype eq 'cities') {
		my $tagid = get_string_id_for_lang("no_language", $tag);
		if (defined $cities{$tagid}) {
			$tag = $cities{$tagid};
		}
	}

	return $tag;
}

=head2 canonicalize_tag ($tagtype, $tag)

Canonicalize a tag that is not in a taxonomy, to get a canonical id for it.

For most tag types, we do not normalize input tag ids (no lowercasing, unaccenting, turning non-alphanumeric chars to dash).

For EMB codes (packager codes), we have special functions to normalize the display name of the EMB code,
and we then normalize the string.

For cities, we normalize the string.

=cut

sub canonicalize_tag ($tagtype, $tag) {
	return $tag if !defined $tag;

	$tag =~ s/^ //g;
	$tag =~ s/ $//g;

	if ($tagtype =~ /^(users|correctors|editors|informers|correctors|photographers|checkers)$/) {
		my $tagid = get_string_id_for_lang("no_language", $tag);
		return $tagid;
	}

	if ($tagtype eq 'emb_codes') {

		$tag = uc($tag);

		$tag = normalize_packager_codes($tag);
		my $tagid = get_string_id_for_lang("no_language", $tag);
		return $tagid;
	}

	if ($tagtype eq 'cities') {
		my $tagid = get_string_id_for_lang("no_language", $tag);
		# EU packager codes are normalized to have -ec at the end
		$tagid =~ s/-($ec_code_regexp)$/-ec/ie;
		return $tagid;
	}

	return $tag;
}

=head2 canonicalize_taxonomy_tag_or_die ($tag_lc, $tagtype, $tag)

Canonicalize a string to check if matches an entry in a taxonomy, and die otherwise.

This function is used during initialization, to check that some initialization data has matching entries in taxonomies.

=head3 Arguments

=head4 $tag_lc

The language of the string.

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tag

The string that we want to match to a tag.

=head4 $exists_in_taxonomy_ref

A reference to a variable that will be assigned 1 if we found a matching taxonomy entry, or 0 otherwise.

=head3 Return value

If the string could be matched to an existing taxonomy entry, the canonical id for the entry is returned.

Otherwise, the function dies.

=cut

sub canonicalize_taxonomy_tag_or_die ($tag_lc, $tagtype, $tag) {

	my $exists_in_taxonomy;
	my $tagid = canonicalize_taxonomy_tag($tag_lc, $tagtype, $tag, \$exists_in_taxonomy);
	if (not $exists_in_taxonomy) {
		die("$tag ($tag_lc) could not be matched to an entry in the $tagtype taxonomy");
	}
	return $tagid;
}

=head2 exists_taxonomy_entry ($tag_lc, $tagtype, $tag)

Check if a string matches an entry (name or synonym) of a taxonomy.

e.g. exists_taxonomy_entry("nl", "ingredients", "tarwezemelen") returns 1

=head3 Arguments

=head4 $tag_lc

The language of the string.

=head4 $tagtype

The type of the tag (e.g. categories, labels, ingredients)

=head4 $tag

The string that we want to match to an entry.

=head3 Return value

1 if the string matches an existing taxonomy entry, 0 otherwise.

Words that are only listed in a "synonyms:" group (e.g. "synonyms:sv: fullkorn" for en:wholemeal)
are not entries: 0 is returned for them.

Note: we do not use the $exists_in_taxonomy_ref parameter of canonicalize_taxonomy_tag(),
as it is set to 1 for words of "synonyms:" groups in languages other than the one of the canonical id.

=cut

sub exists_taxonomy_entry ($tag_lc, $tagtype, $tag) {

	return exists_taxonomy_tag($tagtype, canonicalize_taxonomy_tag($tag_lc, $tagtype, $tag)) ? 1 : 0;
}

=head2 canonicalize_taxonomy_tag ($tag_lc, $tagtype, $tag, $exists_in_taxonomy_ref = undef)

Canonicalize a string to check if matches an entry in a taxonomy

=head3 Arguments

=head4 $tag_lc

The language of the string.

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tag

The string that we want to match to a tag.

=head4 $exists_in_taxonomy_ref

A reference to a variable that will be assigned 1 if we found a matching taxonomy entry, or 0 otherwise.

=head3 Return value

If the string could be matched to an existing taxonomy entry, the canonical id for the entry is returned.

Otherwise, we return the string prefixed with the language code (e.g. en:An unknown entry)

=cut

sub canonicalize_taxonomy_tag ($tag_lc, $tagtype, $tag, $exists_in_taxonomy_ref = undef) {

	my $taxonomy = $taxonomy_fields{$tagtype};
	if (not defined $taxonomy) {
		$log->warn("canonicalize_taxonomy_tag() called for not taxonomized tagtype: $tagtype") if $log->is_warn();
		return canonicalize_tag($tagtype, $tag);
	}

	if (not defined $tag) {
		if (defined $exists_in_taxonomy_ref) {
			$$exists_in_taxonomy_ref = 0;
		}
		return "";
	}

	#$tag = lc($tag);
	$tag =~ s/^ //g;
	$tag =~ s/ $//g;

	my $linked_data_tag = canonicalize_taxonomy_tag_linkeddata($taxonomy, $tag);
	if ($linked_data_tag) {
		return $linked_data_tag;
	}

	my $weblink_tag = canonicalize_taxonomy_tag_weblink($taxonomy, $tag);
	if ($weblink_tag) {
		return $weblink_tag;
	}

	# If we are passed a tag string that starts with a language code (e.g. fr:café)
	# override the input language
	if ($tag =~ /^(\w\w):/) {
		$tag_lc = $1;
		$tag = $';
	}

	# Language less taxonomies (e.g. brands): consider the input to be in the xx language
	if ($tagtype eq "brands") {
		$tag_lc = "xx";
	}

	$tag = normalize_percentages($tag, $tag_lc);
	my $tagid = get_string_id_for_lang($tag_lc, $tag);

	if ($taxonomy =~ /^additives/) {
		# convert the E-number + name into just E-number (we get those in urls like /additives/e330-citric-acid)
		# check E + 1 digit in order to not convert Erythorbate-de-sodium to Erythorbate
		$tagid =~ s/^e(\d.*?)-(.*)$/e$1/i;
	}

	if (   ($taxonomy eq "ingredients")
		or ($taxonomy eq "packaging")
		or ($taxonomy =~ /^additives/)
		or ($taxonomy =~ /^(vitamins|minerals|amino_acids|nucleotides|other_nutritional_substances)$/))
	{
		# A food or feed code can refine its accompanying name only when both
		# resolve to the same entry, or the code denotes a child of that entry.
		my $code_regexp = qr/(?:e|[1-9][ab])\d{3,4}[a-z]*/i;
		my $additive_tagid;
		my $name;
		if ($tagid =~ /^($code_regexp)-(.+)$/) {
			$additive_tagid = $1;
			$name = $2;
		}
		elsif ($tagid =~ /^(.+)-($code_regexp)$/) {
			$name = $1;
			$additive_tagid = $2;
		}
		if (defined $name) {
			my $code_taxonomy
				= ($taxonomy eq 'packaging' or ($taxonomy eq 'ingredients' and $additive_tagid =~ /^e/i))
				? 'additives'
				: $taxonomy;
			my ($code_exists, $name_exists);
			my $code_id = canonicalize_taxonomy_tag('xx', $code_taxonomy, $additive_tagid, \$code_exists);
			my $name_id = canonicalize_taxonomy_tag($tag_lc, $code_taxonomy, $name, \$name_exists);
			# Some E-number variants (notably E150c / E150) have no parent edge.
			my $e_variant = ($name_id =~ /^en:e\d{3,4}[a-h]?$/ and $code_id =~ /^\Q$name_id\E[a-z]+$/);
			# A repeated prefix ("E E110") is not an accompanying ingredient name.
			my $repeated_prefix = ($name eq 'e' and $additive_tagid =~ /^e/i);
			if ($code_exists
				and ($repeated_prefix or ($name_exists and (is_a($code_taxonomy, $code_id, $name_id) or $e_variant))))
			{
				$$exists_in_taxonomy_ref = 1 if defined $exists_in_taxonomy_ref;
				return $code_id;
			}
		}
	}

	# EU feed additive code (Regulation 1831/2003) + name, or name + code: "3a672a vitamine A", "vitamine E 3a700"
	# keep the entry of the code if the name is the same entry or one of its parents
	my ($feed_code, $feed_code_name);
	if ($tagid =~ /^(\d[a-e]\d{3}[a-z]*)-(.+)$/) {
		($feed_code, $feed_code_name) = ($1, $2);
	}
	elsif ($tagid =~ /^(.+)-(\d[a-e]\d{3}[a-z]*)$/) {
		($feed_code_name, $feed_code) = ($1, $2);
	}
	if (defined $feed_code) {
		my $feed_code_exists = 0;
		my $feed_code_id = canonicalize_taxonomy_tag($tag_lc, $tagtype, $feed_code, \$feed_code_exists);
		my $name_id = canonicalize_taxonomy_tag($tag_lc, $tagtype, $feed_code_name);
		if ($feed_code_exists and is_a($taxonomy, $feed_code_id, $name_id)) {
			$$exists_in_taxonomy_ref = 1 if defined $exists_in_taxonomy_ref;
			return $feed_code_id;
		}
	}

	my $found = 0;

	if (    (defined $synonyms{$taxonomy})
		and (defined $synonyms{$taxonomy}{$tag_lc})
		and (defined $synonyms{$taxonomy}{$tag_lc}{$tagid}))
	{
		$tagid = $synonyms{$taxonomy}{$tag_lc}{$tagid};
		$found = 1;
	}
	else {
		# try removing stopwords and plurals
		my $tagid2 = remove_stopwords($taxonomy, $tag_lc, $tagid);
		$tagid2 = remove_plurals($tag_lc, $tagid2);

		# try to add / remove hyphens (e.g. antioxydant / anti-oxydant)
		my $tagid3 = $tagid2;
		my $tagid4 = $tagid2;
		$tagid3 =~ s/(anti)(-| )/$1/;
		$tagid4 =~ s/(anti)([a-z])/$1-$2/;

		if (    (defined $synonyms{$taxonomy})
			and (defined $synonyms{$taxonomy}{$tag_lc})
			and (defined $synonyms{$taxonomy}{$tag_lc}{$tagid2}))
		{
			$tagid = $synonyms{$taxonomy}{$tag_lc}{$tagid2};
			$found = 1;
		}
		elsif ( (defined $synonyms{$taxonomy})
			and (defined $synonyms{$taxonomy}{$tag_lc})
			and (defined $synonyms{$taxonomy}{$tag_lc}{$tagid3}))
		{
			$tagid = $synonyms{$taxonomy}{$tag_lc}{$tagid3};
			$found = 1;
		}
		elsif ( (defined $synonyms{$taxonomy})
			and (defined $synonyms{$taxonomy}{$tag_lc})
			and (defined $synonyms{$taxonomy}{$tag_lc}{$tagid4}))
		{
			$tagid = $synonyms{$taxonomy}{$tag_lc}{$tagid4};
			$found = 1;
		}
		else {

			# try matching in other languages (by default, in the "language-less" language xx, and in English)
			# note that there may be conflicts where a non-English word matches an English entry,
			# so this should be disabled in taxonomies with many small entries such as ingredients
			my @test_languages = ("xx", "en");

			if (defined $options{product_type}) {

				if ($options{product_type} eq "food") {

					# Latin animal species (e.g. for fish)
					if ($taxonomy eq "ingredients") {
						@test_languages = ("xx", "la");
					}
				}
				elsif ($options{product_type} eq "beauty") {

					# Beauty products ingredients are often in English or Latin
					if ($taxonomy eq "ingredients") {
						@test_languages = ("xx", "en", "la");
					}
				}
			}

			foreach my $test_lc (@test_languages) {

				next if ($test_lc eq $tag_lc);

				# get a tagid with the unaccenting rules for the language we are trying to match
				my $test_lc_tagid = get_string_id_for_lang($test_lc, $tag);

				if (    (defined $synonyms{$taxonomy})
					and (defined $synonyms{$taxonomy}{$test_lc})
					and (defined $synonyms{$taxonomy}{$test_lc}{$test_lc_tagid}))
				{
					$tagid = $synonyms{$taxonomy}{$test_lc}{$test_lc_tagid};
					$tag_lc = $test_lc;
					$found = 1;
				}
				else {

					# try removing stopwords and plurals
					my $tagid2 = remove_stopwords($taxonomy, $test_lc, $test_lc_tagid);
					$tagid2 = remove_plurals($test_lc, $tagid2);
					if (    (defined $synonyms{$taxonomy})
						and (defined $synonyms{$taxonomy}{$test_lc})
						and (defined $synonyms{$taxonomy}{$test_lc}{$tagid2}))
					{
						$tagid = $synonyms{$taxonomy}{$test_lc}{$tagid2};
						$tag_lc = $test_lc;
						$found = 1;
						last;
					}
				}
			}
		}
	}

	# If we have not found the tag in the taxonomy, try to see if it is of the form
	# "Parent / Children" or "Synonym 1 / Synonym 2", "Synonym 1 (Synonym 2)"
	if (not $found) {
		if ($tag =~ /\/|\(/) {    # Match / or the ( opening parenthesis
			my $tag1 = $`;
			# we might get closing parenthesis, but canonicalize will get rid of it
			my $tag2 = $';
			my $exists_tag1;
			my $exists_tag2;
			my $tagid1 = canonicalize_taxonomy_tag($tag_lc, $taxonomy, $tag1, \$exists_tag1);
			my $tagid2 = canonicalize_taxonomy_tag($tag_lc, $taxonomy, $tag2, \$exists_tag2);

			$log->debug(
				"Checking for multiple tags separated by a slash",
				{
					tagtype => $tagtype,
					tag => $tag,
					tag1 => $tag1,
					tag2 => $tag2,
					tagid1 => $tagid1,
					tagid2 => $tagid2,
					exists_tag1 => $exists_tag1,
					exists_tag2 => $exists_tag2
				}
			) if $log->is_debug();

			if ($exists_tag1 and $exists_tag2) {
				# "Synonym 1 / Synonym 2"
				if ($tagid1 eq $tagid2) {
					$tagid = $tagid1;
				}
				# "Parent / Child"
				elsif (is_a($taxonomy, $tagid2, $tagid1)) {
					$tagid = $tagid2;
				}
				# "Child / Parent"
				elsif (is_a($taxonomy, $tagid1, $tagid2)) {
					$tagid = $tagid1;
				}
			}
		}
	}

	# $tagid may already be a canon tagid with a language prefix, in which case do not add the language prefix
	if ($tagid !~ /^\w\w:/) {
		$tagid = $tag_lc . ':' . $tagid;
	}

	my $exists_in_taxonomy = 0;

	if (    (defined $translations_from{$taxonomy})
		and (defined $translations_from{$taxonomy}{$tagid})
		and not((exists $just_synonyms{$taxonomy}) and (exists $just_synonyms{$taxonomy}{$tagid})))
	{
		$tagid = $translations_from{$taxonomy}{$tagid};
		$exists_in_taxonomy = 1;
	}
	elsif (defined $tag) {
		# no translation available, tag is not in known taxonomy
		$tagid = $tag_lc . ':' . $tag;
	}
	else {
		# If $tag is not defined, we don't want to return "$tag_lc:", but we also cannot return undef, because consumers assume an assigned value.
		$tagid = "";
	}

	if (defined $exists_in_taxonomy_ref) {
		$$exists_in_taxonomy_ref = $exists_in_taxonomy;
	}

	return $tagid;
}

sub canonicalize_taxonomy_tag_linkeddata ($tagtype, $tag) {

	if (   (not defined $tagtype)
		or (not defined $tag)
		or (not($tag =~ /^(\w+:\w\w):(.+)/))
		or (not defined $properties{$tagtype}))
	{
		return;
	}

	# Test for linked data, ie. wikidata:en:Q1234
	my $property_key = $1;
	my $property_value = $2;
	my $matched_tagid;
	foreach my $canon_tagid (keys %{$properties{$tagtype}}) {
		if (    (defined $properties{$tagtype}{$canon_tagid}{$property_key})
			and ($properties{$tagtype}{$canon_tagid}{$property_key} eq $property_value))
		{
			if (defined $matched_tagid) {
				# Bail out on multiple matches for a single tag.
				undef $matched_tagid;
				last;
			}

			$matched_tagid = $canon_tagid;
		}
	}

	return $matched_tagid;
}

sub canonicalize_taxonomy_tag_weblink ($tagtype, $tag) {

	if (   (not defined $tagtype)
		or (not defined $tag)
		or (not($tag =~ /^https?:\/\/.+/)))
	{
		return;
	}

	# Test for linked data URLs, ie. https://www.wikidata.org/wiki/Q1234
	my $matched_tagid;
	foreach my $property_key (keys %weblink_templates) {
		next if not defined $weblink_templates{$property_key}{parse};
		my $property_value = $weblink_templates{$property_key}{parse}->($tag);
		if (defined $property_value) {
			foreach my $canon_tagid (keys %{$properties{$tagtype}}) {
				if (    (defined $properties{$tagtype}{$canon_tagid}{$property_key})
					and ($properties{$tagtype}{$canon_tagid}{$property_key} eq $property_value))
				{
					if (defined $matched_tagid) {
						# Bail out on multiple matches for a single tag.
						undef $matched_tagid;
						last;
					}

					$matched_tagid = $canon_tagid;
				}
			}
		}
	}

	return $matched_tagid;
}

=head2 get_taxonomy_tag_synonyms ( $tagtype )

Return all entries in a taxonomy.

=head3 Arguments

=head4 $tagtype

=head4 $canon_tagid

=head3 Return values

- undef is the taxonomy does not exist or is not loaded
- or a list of all tags

=cut

sub get_all_taxonomy_entries ($tagtype) {

	if (defined $translations_to{$tagtype}) {

		my @list = ();
		foreach my $tagid (keys %{$translations_to{$tagtype}}) {
			# Skip entries that are just synonyms
			next if (defined $just_synonyms{$tagtype}{$tagid});
			push @list, $tagid;
		}
		return @list;
	}
	else {
		return;
	}
}

=head2 get_taxonomy_tag_synonyms ( $target_lc, $tagtype, $canon_tagid )

Return all synonyms (including extended synonyms) in a specific language for a taxonomy entry.

=head3 Arguments

=head4 $target_lc

=head4 $tagtype

=head4 $canon_tagid

=head3 Return values

- undef is the taxonomy does not exist or is not loaded, or if the tag does not exist
- or a list of all synonyms

=cut

sub get_taxonomy_tag_synonyms ($target_lc, $tagtype, $tagid) {

	if ((defined $translations_to{$tagtype}) and (defined $translations_to{$tagtype}{$tagid})) {

		my $target_lc_tagid = get_string_id_for_lang($target_lc, $translations_to{$tagtype}{$tagid}{$target_lc});

		if (defined $synonyms_for_extended{$tagtype}{$target_lc}{$target_lc_tagid}) {
			return (@{$synonyms_for{$tagtype}{$target_lc}{$target_lc_tagid}},
				sort keys %{$synonyms_for_extended{$tagtype}{$target_lc}{$target_lc_tagid}});
		}
		elsif (defined $synonyms_for{$tagtype}{$target_lc}{$target_lc_tagid}) {
			return @{$synonyms_for{$tagtype}{$target_lc}{$target_lc_tagid}};
		}
		else {
			return;
		}
	}
	else {
		return;
	}
}

sub exists_taxonomy_tag ($tagtype, $tagid) {

	my $taxonomy = $taxonomy_fields{$tagtype};
	return 0 if not defined $taxonomy;

	return (    (exists $translations_from{$taxonomy})
			and (exists $translations_from{$taxonomy}{$tagid})
			and not((exists $just_synonyms{$taxonomy}) and (exists $just_synonyms{$taxonomy}{$tagid})));
}

=head2 cached_display_taxonomy_tag ( $target_lc, $tagtype, $canon_tagid )

Return the name of a tag for displaying it to the user.
This function builds a cache of the resulting names, in order to reduce execution time.
The cache is an ever-growing hash of input parameters.
This function should only be used in batch scripts, and not in code called from the Apache mod_perl processes.

=head3 Arguments

=head4 $target_lc - target language code

=head4 $tagtype

=head4 $canon_tagid

=head3 Return values

The tag translation if it exists in target language,
otherwise, the tag id.

=cut

my %cached_display_taxonomy_tags = ();
my $cached_display_taxonomy_tag_calls = 0;
my $cached_display_taxonomy_tag_misses = 0;

sub cached_display_taxonomy_tag ($target_lc, $tagtype, $tag) {
	$cached_display_taxonomy_tag_calls++;
	my $key = $target_lc . ':' . $tagtype . ':' . $tag;
	return $cached_display_taxonomy_tags{$key} if exists $cached_display_taxonomy_tags{$key};

	$cached_display_taxonomy_tag_misses++;
	my $value = display_taxonomy_tag($target_lc, $tagtype, $tag);
	$cached_display_taxonomy_tags{$key} = $value;
	return $value;
}

=head2 display_taxonomy_tag ( $target_lc, $tagtype, $canon_tagid )

Return the name of a tag for displaying it to the user

=head3 Arguments

=head4 $target_lc - target language code

=head4 $tagtype

=head4 $canon_tagid

=head3 Return values

The tag translation if it exists in target language,
otherwise, the tag id.

=cut

sub display_taxonomy_tag ($target_lc, $tagtype, $tag) {

	$target_lc =~ s/_.*//;

	if (not defined $tag) {
		$log->warn("display_taxonomy_tag() called for undefined \$tag") if $log->is_warn();
		return "";
	}

	$tag =~ s/^ //g;
	$tag =~ s/ $//g;

	my $taxonomy = $taxonomy_fields{$tagtype};

	if (not defined $taxonomy) {

		return display_tag($tagtype, $tag);
	}

	my $tag_lc;

	if ($tag =~ /^(\w\w):/) {
		$tag_lc = $1;
		$tag = $';
	}
	else {
		# print STDERR "WARNING - display_taxonomy_tag - $tag has no language code, assuming target_lc: $lc\n";
		$tag_lc = $target_lc;
	}

	my $tagid_no_lc = get_string_id_for_lang($tag_lc, $tag);
	my $tagid = $tag_lc . ':' . $tagid_no_lc;

	my $display = '';

	if (    (defined $translations_to{$taxonomy})
		and (defined $translations_to{$taxonomy}{$tagid})
		and (defined $translations_to{$taxonomy}{$tagid}{$target_lc}))
	{
		# we have a translation for the target language
		$display = $translations_to{$taxonomy}{$tagid}{$target_lc};
	}
	elsif ( (defined $translations_to{$taxonomy})
		and (defined $translations_to{$taxonomy}{$tagid})
		and (defined $translations_to{$taxonomy}{$tagid}{xx}))
	{
		# we have a translation for the default xx language
		$display = $translations_to{$taxonomy}{$tagid}{xx};
	}
	else {
		# We may have changed a canonical en: entry into an language-less xx: entry,
		# or removed a canonical en: entry to replace it to a language-specific entry
		# (e.g. we used to have en:label-rouge, we now have fr:label-rouge + xx:label-rouge)

		my $xx_tagid = 'xx:' . $tagid_no_lc;

		# if we didn't find a language specific entry but there is a corresponding xx: synonym for it,
		# assume the language specific entry was changed to a language-less xx: entry
		if (    (defined $synonyms{$taxonomy})
			and (defined $synonyms{$taxonomy}{xx})
			and (defined $synonyms{$taxonomy}{xx}{$tagid_no_lc}))
		{
			$tagid = "xx:" . $synonyms{$taxonomy}{xx}{$tagid_no_lc};
			$tagid = $translations_from{$taxonomy}{$tagid};
		}

		if (    (defined $translations_to{$taxonomy})
			and (defined $translations_to{$taxonomy}{$tagid})
			and (defined $translations_to{$taxonomy}{$tagid}{$target_lc}))
		{
			# we have a translation for the target language
			$display = $translations_to{$taxonomy}{$tagid}{$target_lc};
		}
		elsif ( (defined $translations_to{$taxonomy})
			and (defined $translations_to{$taxonomy}{$tagid})
			and (defined $translations_to{$taxonomy}{$tagid}{xx}))
		{
			# we have a translation for the default xx language
			$display = $translations_to{$taxonomy}{$tagid}{xx};
		}

		elsif ( (defined $translations_to{$taxonomy})
			and (defined $translations_to{$taxonomy}{$xx_tagid})
			and (defined $translations_to{$taxonomy}{$xx_tagid}{xx}))
		{
			# we have a translation for the default xx language
			$display = $translations_to{$taxonomy}{$xx_tagid}{xx};
		}

		# use tag language
		elsif ( (defined $translations_to{$taxonomy})
			and (defined $translations_to{$taxonomy}{$tagid})
			and (defined $translations_to{$taxonomy}{$tagid}{$tag_lc}))
		{
			# we have a translation for the tag language
			# print STDERR "display_taxonomy_tag - translation for the tag language - translations_to{$taxonomy}{$tagid}{$tag_lc} : $translations_to{$taxonomy}{$tagid}{$tag_lc}\n";

			$display = "$tag_lc:" . $translations_to{$taxonomy}{$tagid}{$tag_lc};
		}
		else {
			$display = $tag;

			if ($target_lc ne $tag_lc) {
				# If the tag language is xx:, we don't want to add the language code
				# This happens for language less taxonomies (e.g. brands) when we don't have a taxonomized entry
				# So if someone enters SomeUnknownBrand in the brands field, it is normalized to xx:SomeUnknownBrand
				# and we display it as SomeUnknownBrand
				if ($tag_lc ne 'xx') {
					$display = "$tag_lc:$display";
				}
			}
			# print STDERR "display_taxonomy_tag - no translation available for $taxonomy $tagid in target language $lc or tag language $tag_lc - result: $display\n";
		}
	}

	# for additives, add the first synonym
	if ($taxonomy eq 'additives') {
		$tagid =~ s/.*://;
		if (    (defined $synonyms_for{$taxonomy}{$target_lc})
			and (defined $synonyms_for{$taxonomy}{$target_lc}{$tagid})
			and (defined $synonyms_for{$taxonomy}{$target_lc}{$tagid}[1]))
		{
			$display .= " - " . ucfirst($synonyms_for{$taxonomy}{$target_lc}{$tagid}[1]);
		}
	}

	#$log->debug("display_taxonomy_tag",
	#	{target_lc => $target_lc, tagtype => $tagtype, tag => $tag, tagid => $tagid, display => $display});

	# The U+201A lower commas are markers used when loading the taxonomy, they should not be displayed
	return taxonomy_display_name($display);

}

=head2 display_taxonomy_tag_name ( $target_lc, $tagtype, $canon_tagid )

A version of display_taxonomy_tag that removes eventual language prefix

=head3 Arguments

=head4 $target_lc - target language code

=head4 $tagtype

=head4 $canon_tagid

=head3 Return values

The tag translation if it exists in target language,
otherwise, the tag in its primary language

=cut

sub display_taxonomy_tag_name ($target_lc, $tagtype, $canon_tagid) {
	my $display_value = display_taxonomy_tag($target_lc, $tagtype, $canon_tagid);
	# remove eventual leading language code
	$display_value =~ s/^\w\w://;
	return $display_value;
}

=head2 canonicalize_tag_link ($tagtype, $tagid, $tag_prefix = undef)

Return a relative link to a tag page.

=head3 Arguments

=head4 $tagtype

=head4 $tagid

=head4 $tag_prefix (optional)

Can be - to indicate that the tag is a negative tag

=cut

sub canonicalize_tag_link ($tagtype, $tagid, $tag_prefix = undef) {

	if (not defined $tagtype) {
		$log->warn("canonicalize_tag_link called with undefined tagtype", {tagid => $tagid}) if $log->is_warn();
		return '';
	}

	if (defined $taxonomy_fields{$tagtype}) {
		die "ERROR: canonicalize_tag_link called for a taxonomy tagtype: $tagtype - tagid: $tagid - $!";
	}

	if ($tagtype eq 'missions') {
		if ($tagid =~ /\./) {
			$tagid = $';
		}
	}

	my $path = $tag_type_plural{$tagtype}{$lc};
	if (not defined $path) {
		$path = $tag_type_plural{$tagtype}{en};
	}

	my $link = "/$path/" . ($tag_prefix // '') . URI::Escape::XS::encodeURIComponent($tagid);

	$log->info("canonicalize_tag_link $tagtype $tagid $path $link") if $log->is_info();

	return $link;
}

sub export_tags_hierarchy ($lc, $tagtype) {

	# GEXF graph file (gephi, sigma.js etc.)
	# GraphViz dot file / png / svg

	my $gexf_example = <<GEXF
<?xml version="1.0" encoding="UTF-8"?>
<gexf xmlns="http://www.gexf.net/1.2draft" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="http://www.gexf.net/1.1draft http://www.gexf.net/1.2draft/gexf.xsd" version="1.2">
    <graph>
        <nodes>
            <node id="a" label="cheese"/>
            <node id="b" label="cherry"/>
            <node id="c" label="cake">
                <parents>
                    <parent for="a"/>
                    <parent for="b"/>
                </parents>
            </node>
        </nodes>

		<edges>
            <edge id="0" source="0" target="1" />
        </edges>

    </graph>
</gexf>
GEXF
		;

	my $gexf = <<GEXF
<?xml version="1.0" encoding="UTF-8"?>
<gexf xmlns="http://www.gexf.net/1.2draft" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="http://www.gexf.net/1.1draft http://www.gexf.net/1.2draft/gexf.xsd" version="1.2">
    <graph>
        <nodes>
GEXF
		;
	my $edges = '';

	my $graph = GraphViz2->new(
		edge => {color => 'grey'},
		global => {directed => 1},
		node => {shape => 'oval'},
	);

	if ((defined $level{$lc}) and (defined $level{$lc}{$tagtype})) {

		foreach my $tagid (keys %{$level{$lc}{$tagtype}}) {

			$gexf .= "\t\t\t" . "<node id=\"$tagid\" label=\"" . display_tag($tagtype, $tagid) . "\" ";

			$graph->add_node(
				name => $tagid,
				label => display_tag($tagtype, $tagid),
				URL => "http://$lc.openfoodfacts.org/facets/" . $tag_type_plural{$tagtype}{$lc} . "/" . $tagid
			);

			if (defined $direct_parents{$lc}{$tagtype}{$tagid}) {
				$gexf .= ">\n";
				$gexf .= "\t\t\t\t<parents>\n";
				foreach my $parentid (sort keys %{$direct_parents{$lc}{$tagtype}{$tagid}}) {
					$gexf .= "\t\t\t\t\t<parent for=\"$parentid\"/>\n";
					$edges .= "\t\t\t<edge id=\"${parentid}_$tagid\" source=\"$parentid\" target=\"$tagid\" />\n";

					$graph->add_edge(from => $parentid, to => $tagid);
				}
				$gexf .= "\t\t\t\t<\/parents>\n" . "\t\t\t<\/node>\n";
			}
			else {
				$gexf .= "\/>\n";
			}
		}
	}

	$gexf .= <<GEXF
        </nodes>
		<edges>
			$edges
		</edges>
    </graph>
</gexf>
GEXF
		;

	open(my $OUT, ">:encoding(UTF-8)",
		"$BASE_DIRS{PUBLIC_DATA}/$lc." . get_string_id_for_lang("no_language", lang($tagtype . "_p"), 1) . ".gexf")
		or die("write error: $!\n");
	print $OUT $gexf;
	close $OUT;

	eval {
		$graph->run(
			format => 'svg',
			output_file => "$BASE_DIRS{PUBLIC_DATA}/$lc."
				. get_string_id_for_lang("no_language", lang($tagtype . "_p"), 1) . ".svg"
		);
	};
	eval {
		$graph->run(
			format => 'png',
			output_file => "$BASE_DIRS{PUBLIC_DATA}/$lc."
				. get_string_id_for_lang("no_language", lang($tagtype . "_p"), 1) . ".png"
		);
	};

	return;
}

sub init_emb_codes {
	return if ((%emb_codes_geo) and (%emb_codes_cities));
	# Load cities for emb codes
	$log->info("Loading cities for packaging codes") if $log->is_info();

	# French departements
	my %departements = ();
	open(my $IN, "<:encoding(windows-1252)", "$data_root/emb_codes/france_departements.txt");
	while (<$IN>) {
		chomp();
		my ($code, $dep) = split(/\t/);
		$departements{$code} = $dep;
	}
	close($IN);

	# France
	# http://www.insee.fr/fr/methodes/nomenclatures/cog/telechargement/2012/txt/france2012.zip
	open($IN, "<:encoding(windows-1252)", "$data_root/emb_codes/france2012.txt");

	my @th = split(/\t/, <$IN>);
	my %th = ();
	my $i = 0;
	foreach my $h (@th) {
		$th{$h} = $i;
		$i++;
	}

	while (<$IN>) {
		chomp();
		my @td = split(/\t/);

		my $dep = $td[$th{DEP}];
		if (length($dep) == 1) {
			$dep = '0' . $dep;
		}
		my $com = $td[$th{COM}];
		if (length($com) == 1) {
			$com = '0' . $com;
		}
		if ((length($dep) == 2) and (length($com) == 2)) {
			$com = '0' . $com;
		}

		$emb_codes_cities{'FREMB' . $dep . $com} = $td[$th{NCCENR}] . " ($departements{$dep}, France)";
		#print STDERR 'FR' . $dep . $com. ' =  ' . $td[$th{NCCENR}] . " ($departements{$dep}, France)\n";

		$cities{get_string_id_for_lang("no_language", $td[$th{NCCENR}] . " ($departements{$dep}, France)")}
			= $td[$th{NCCENR}] . " ($departements{$dep}, France)";
	}
	close($IN);

	open($IN, "<:encoding(windows-1252)", "$data_root/emb_codes/insee.csv");
	while (<$IN>) {
		chomp();
		my @td = split(/;/);
		my $postal_code = $td[1];
		my $insee = $td[3];
		$insee =~ s/(\r|\n)+$//;
		if (length($insee) == 4) {
			$insee = '0' . $insee;
		}
		if (defined $emb_codes_cities{'FREMB' . $insee}) {
			$emb_codes_cities{'FR' . $postal_code} = $emb_codes_cities{'FREMB' . $insee};    # not used...
		}
	}
	close($IN);

	# geo coordinates

	my @geofiles = ("villes-geo-france-galichon-20130208.csv", "villes-geo-france-complement.csv");
	foreach my $geofile (@geofiles) {
		local $log->context->{geofile} = $geofile;
		$log->info("loading geofile $geofile") if $log->is_info();
		open(my $IN, "<:encoding(UTF-8)", "$data_root/emb_codes/$geofile");

		my @th = split(/\t/, <$IN>);
		my %th = ();

		my $i = 0;

		foreach my $h (@th) {
			$h =~ s/^\s+//;
			$h =~ s/\s+$//;
			$th{$h} = $i;
			$i++;
		}

		my $j = 0;
		while (<$IN>) {
			chomp();
			my @td = split(/\t/);

			my $insee = $td[$th{"Code INSEE"}];
			if (length($insee) == 4) {
				$insee = '0' . $insee;
			}

			($td[$th{"Latitude"}] == 0) and $td[$th{"Latitude"}] = 0;    # - => 0
			($td[$th{"Longitude"}] == 0) and $td[$th{"Longitude"}] = 0;
			$emb_codes_geo{'FREMB' . $insee} = [$td[$th{"Latitude"}], $td[$th{"Longitude"}]];

			$j++;
			# ($j < 10) and print STDERR "Tags.pm - geo - map - emb_codes_geo: FREMB$insee =  " . $td[$th{"Latitude"}] . " , " . $td[$th{"Longitude"}]. " \n";
		}

		close($IN);
	}

	$log->debug("Cities for packaging codes loaded") if $log->is_debug();

	return;
}

# load all tags texts
sub init_tags_texts {
	return if (%tags_texts);

	$log->info("loading tags texts") if $log->is_info();

	if (opendir DH2, $lang_dir) {
		foreach my $langid (readdir(DH2)) {
			next if $langid eq '.';
			next if $langid eq '..';

			# print STDERR "Tags.pm - reading texts for lang $langid\n";
			next if ((length($langid) ne 2) and not($langid eq 'other'));

			my $lc = $langid;

			defined $tags_texts{$lc} or $tags_texts{$lc} = {};

			if (-e "$lang_dir/$langid") {
				foreach my $tagtype (sort keys %tag_type_singular) {

					defined $tags_texts{$lc}{$tagtype} or $tags_texts{$lc}{$tagtype} = {};

					# this runs number-of-languages * number-of-tag-types times.
					if (-e "$lang_dir/$langid/$tagtype") {
						opendir DH, "$lang_dir/$langid/$tagtype" or die "Couldn't open the current directory: $!";
						foreach my $file (readdir(DH)) {
							next if $file !~ /(.*)\.html/;
							my $tagid = $1;
							open(my $IN, "<:encoding(UTF-8)", "$lang_dir/$langid/$tagtype/$file")
								or $log->error("cannot open file",
								{path => "$lang_dir/$langid/$tagtype/$file", error => $!});

							my $text = join("", (<$IN>));
							close $IN;

							$tags_texts{$lc}{$tagtype}{$tagid} = $text;
						}
						closedir(DH);
					}
				}
			}
		}
		closedir(DH2);
		$log->debug("tags texts loaded") if $log->is_debug();
	}
	else {
		$log->warn("The $lang_dir could not be opened.") if $log->is_warn();
		$log->warn("Tags texts could not be loaded.") if $log->is_warn();
	}

	return;
}

=head2 canonicalize_allergens_taxonomy_tag ( $ingredients_lc, $ingredient_or_allergen )

In the allergens provided by users, we may get ingredients that are not in the allergens taxonomy,
but that are in the ingredients taxonomy and have an inherited allergens:en property.
(e.g. the allergens taxonomy has an en:fish entry, but users may indicate specific fish species)

This function tries to match the ingredient with an allergen in the allergens taxonomy,
and otherwise return the taxonomy id for the original ingredient.

=head3 Parameters

=head4 $ingredients_lc

The language code of $ingredient_or_allergen.

=head4 $ingredient_or_allergen

The ingredient or allergen to match. Can also be an ingredient id or allergens id prefixed with a language code.

=head3 Return value

The taxonomy id for the allergen, or the original ingredient if no allergen was found.

=cut

sub canonicalize_allergens_taxonomy_tag($ingredients_lc, $ingredient_or_allergen) {

	# First try the complete input and common label clarifications such as
	# "Milk (including lactose)" or "gluten-containing cereals: wheat".
	my @candidate_phrases = ($ingredient_or_allergen);
	my $base_phrase = $ingredient_or_allergen;
	if ($base_phrase =~ s/\s*[:(].*$//) {
		push @candidate_phrases, $base_phrase;
	}

	foreach my $phrase (@candidate_phrases) {
		my $allergenid = _allergen_id_for_taxonomy_phrase($ingredients_lc, $phrase, $ingredient_or_allergen);
		return $allergenid if defined $allergenid;
	}

	# Check if any candidate phrase is already a known ingredient that has no allergen property (e.g. "cocoa butter").
	foreach my $phrase (@candidate_phrases) {
		my $ingredient_id = canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $phrase);
		if (exists_taxonomy_tag("ingredients", $ingredient_id)) {
			return canonicalize_taxonomy_tag($ingredients_lc, "allergens", $ingredient_or_allergen);
		}
	}

	# Some users enter a description around a known ingredient, e.g. Czech
	# wheat flour wording. Match whole taxonomy words inside that description,
	# but leave conjunctions to the caller so separate allergens can still split.
	my $text
		= Encode::is_utf8($ingredient_or_allergen)
		? $ingredient_or_allergen
		: Encode::decode_utf8($ingredient_or_allergen);

	if ($text
		!~ /\b(?:and|und|et|a|y|e|ja|og|en|no|not|none|without|free|sans|aucun|aucune|kein|keine|ohne|bez|\x{17E}\x{E1}dn[\x{FD}\x{E1}\x{E9}])\b/i
		)
	{
		my @words = $text =~ /([\p{L}\p{N}-]+)/g;
		my $max_length = scalar(@words) - 1;
		$max_length = 4 if $max_length > 4;
		for (my $phrase_length = $max_length; $phrase_length >= 2; $phrase_length--) {
			my %candidate_allergens;
			for (my $start = 0; $start + $phrase_length <= scalar(@words); $start++) {
				my $phrase = join(" ", @words[$start .. $start + $phrase_length - 1]);
				my $allergenid = _allergen_id_for_taxonomy_phrase($ingredients_lc, $phrase, $ingredient_or_allergen);
				$candidate_allergens{$allergenid} = 1 if defined $allergenid;
			}
			if (keys %candidate_allergens == 1) {
				return (keys %candidate_allergens)[0];
			}
			elsif (keys %candidate_allergens > 1) {
				last;
			}
		}
	}

	# If we did not recognize the allergen, return the allergen id
	return canonicalize_taxonomy_tag($ingredients_lc, "allergens", $ingredient_or_allergen);
}

sub _allergen_id_for_taxonomy_phrase ($ingredients_lc, $phrase, $original_input) {
	# Check if the phrase is in the allergen taxonomy.
	my $allergenid = canonicalize_taxonomy_tag($ingredients_lc, "allergens", $phrase);
	return $allergenid if exists_taxonomy_tag("allergens", $allergenid);

	# Otherwise, check whether it is an ingredient with an inherited allergen property.
	my $ingredient_id = canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $phrase);
	my $allergens = get_inherited_property("ingredients", $ingredient_id, "allergens:en");
	if (defined $allergens) {
		if ($allergens =~ /,/) {
			# Currently we support only 1 allergen for a single ingredient
			$log->warn(
				"canonicalize_allergens_taxonomy_tag - multiple allergens for ingredient",
				{ingredient_or_allergen => $original_input, allergens => $allergens}
			);
			$allergens = $`;
		}
		$allergenid = canonicalize_taxonomy_tag($ingredients_lc, "allergens", $allergens);
		return $allergenid if exists_taxonomy_tag("allergens", $allergenid);
	}

	return;
}

=head2 translation_value_is_valid ($value)

Returns 1 if $value can be stored in a users translation file, and 0 otherwise.

A translation record is one line of tab separated values, and
load_users_translations_for_lc() reads it back with a chomp() and a split() on tabs: the columns
it recovers are the time, the user id that is shown as the author of the translation, and the
source and target tags. A value holding a control character therefore changes the shape of the
record instead of its content. A tab shifts the remaining values into the wrong columns, and a
newline or a carriage return adds records: a request could forge a record that is attributed to
another user, or one that replaces a translation another contributor wrote.

remove_tags_and_quote(), which cgi/translate_taxonomy.pl passes the values through, trims
whitespace at the ends of a value but keeps a tab or a newline in the middle of one.

=head3 Arguments

=head4 String $value - the value to check

=head3 Return value

1 if the value can be stored, 0 otherwise

=cut

sub translation_value_is_valid ($value) {

	if (not defined $value) {
		return 0;
	}

	return $value !~ /[\x00-\x1f\x7f]/;
}

sub add_user_translation ($tag_lc, $tagtype, $user, $from, $to) {

	# The tagtype and the language code select the file we append to, and they come from the
	# request in cgi/translate_taxonomy.pl: only accept a known taxonomy and a language code.
	# The character check also rejects '/', '\', '..' and NUL, which remove_tags_and_quote()
	# does not remove, and which would let a request direct the write to another directory.
	if (($tagtype !~ /^[a-z0-9_]+$/) or ($tag_lc !~ /^[a-z]{2,3}$/) or (not defined $taxonomy_fields{$tagtype})) {
		$log->warn("add_user_translation - refusing an unknown tagtype or language code",
			{tagtype => $tagtype, tag_lc => $tag_lc})
			if $log->is_warn();
		return 0;
	}

	# The values are stored as one tab separated record per line: a control character in one of
	# them would change the shape of the record rather than its content.
	foreach my $value_ref (\$user, \$from, \$to) {
		if (not translation_value_is_valid(${$value_ref})) {
			$log->warn("add_user_translation - refusing a value with control characters",
				{tagtype => $tagtype, tag_lc => $tag_lc})
				if $log->is_warn();
			return 0;
		}
	}

	ensure_dir_created_or_die($BASE_DIRS{USERS_TRANSLATIONS});

	open(my $LOG, ">>:encoding(UTF-8)", "$BASE_DIRS{USERS_TRANSLATIONS}/$tagtype.$tag_lc.txt")
		or die("Cannot append to $BASE_DIRS{USERS_TRANSLATIONS}/$tagtype.$tag_lc.txt : $!\n");
	print $LOG join("\t", (time(), $user, $from, $to)) . "\n";
	close $LOG;

	return 1;
}

sub load_users_translations_for_lc ($users_translations_ref, $tagtype, $tag_lc) {

	if (not defined $users_translations_ref->{$tag_lc}) {
		$users_translations_ref->{$tag_lc} = {};
	}

	my $file = "$BASE_DIRS{USERS_TRANSLATIONS}/$tagtype.$tag_lc.txt";

	$log->debug("load_users_translations_for_lc", {file => $file}) if $log->is_debug();

	if (-e $file) {
		$log->debug("load_users_translations_for_lc, file exists", {file => $file}) if $log->is_debug();
		open(my $LOG, "<:encoding(UTF-8)", "$BASE_DIRS{USERS_TRANSLATIONS}/$tagtype.$tag_lc.txt");
		while (<$LOG>) {
			chomp();
			my ($time, $userid, $from, $to) = split(/\t/, $_);
			$users_translations_ref->{$tag_lc}{$from} = {t => $time, userid => $userid, to => $to};
			$log->debug("load_users_translations_for_lc, new translation $tagtype $userid $from $to",
				{userid => $userid, from => $from, to => $to})
				if $log->is_debug();
		}
		close($LOG);

		return 1;
	}
	else {
		$log->debug("load_users_translations_for_lc, file does not exist", {file => $file}) if $log->is_debug();
		return 0;
	}
}

sub load_users_translations ($users_translations_ref, $tagtype) {

	if (opendir(my $DH, $BASE_DIRS{USERS_TRANSLATIONS})) {
		foreach my $file (readdir($DH)) {
			if ($file =~ /^$tagtype.(\w\w).txt$/) {
				load_users_translations_for_lc($users_translations_ref, $tagtype, $1);
			}
		}
		closedir $DH;
	}

	return;
}

sub add_users_translations_to_taxonomy ($tagtype) {

	my $users_translations_ref = {};

	load_users_translations($users_translations_ref, $tagtype);

	my $file_path = get_path_for_taxonomy($tagtype, $options{product_type});

	if (open(my $IN, "<:encoding(UTF-8)", $file_path)) {

		binmode(STDIN, ":encoding(UTF-8)");
		binmode(STDOUT, ":encoding(UTF-8)");
		binmode(STDERR, ":encoding(UTF-8)");

		my $first_lc = "";
		my $first_language_tag = "";
		my $others = "";
		my $tagid;

		my %translations = ();

		while (<$IN>) {

			my $line = $_;
			chomp($line);

			if ($line =~ /^(<|stopwords|synonyms)/) {
				print $line . "\n";
			}
			elsif (($first_lc eq '') and (($line =~ /^#/) or ($line =~ /^\s*$/))) {
				# comments above the English definition
				print $line . "\n";
			}
			elsif (($line =~ /^(\w\w):(.*)$/) or ($line =~ /^(\w\w_\w\w):(.*)$/)) {
				my $l = $1;
				my $tag = $2;

				if ($first_lc eq "") {
					$first_language_tag = $tag;
					$first_lc = $l;
					$tag =~ s/,.*//;
					$tagid = $first_lc . ":" . get_string_id_for_lang($first_lc, $tag);
				}
				else {
					$translations{$l} = $tag;
				}
			}
			elsif ($line =~ /^#/) {
				$others .= $line . "\n";
			}
			elsif (($first_language_tag ne "") and ($line =~ /^\s*$/)) {

				foreach my $l (keys %{$users_translations_ref}) {
					if (defined $users_translations_ref->{$l}{$tagid}) {

						if (not defined $translations{$l}) {
							$translations{$l} = $users_translations_ref->{$l}{$tagid}{to};
						}
						elsif (defined $users_translations_ref->{$l}{$tagid}) {
							print STDERR "ignoring translation for already existing translation:\n";
							print STDERR "existing: " . $translations{$l} . "\n";
							print STDERR "new: " . $users_translations_ref->{$l}{$tagid}{to} . "\n";
						}
					}
				}

				print "$first_lc:$first_language_tag\n";
				foreach my $l (sort keys %translations) {
					print "$l:$translations{$l}\n";
				}
				print $others;
				print "\n";

				%translations = ();
				$first_lc = "";
				$first_language_tag = "";
				$others = "";
				$tagid = undef;

			}
			else {
				$others .= $line . "\n";
			}
		}

		if ($first_language_tag) {

			foreach my $l (keys %{$users_translations_ref}) {
				if (defined $users_translations_ref->{$l}{$tagid}) {
					if (not defined $translations{$l}) {
						$translations{$l} = $users_translations_ref->{$l}{$tagid}{to};
					}
					else {
						$log->warn(
							'ignoring translation for already existing translation',
							{
								lc => $l,
								tagid => $tagid,
								existing => $translations{$l},
								new => $users_translations_ref->{$l}{$tagid}{to}
							}
						);
					}
				}
			}

			print "$first_lc:$first_language_tag\n";
			foreach my $l (sort keys %translations) {
				print "$l:$translations{$l}\n";
			}
			print $others;
			print "\n";

		}
	}

	return;
}

=head2 generate_regexps_matching_taxonomy_stopwords($taxonomy)

Create regular expressions that will match stopwords of a taxonomy.

=head3 Arguments

=head4 $taxonomy

The type of the tag (e.g. categories, labels, allergens)

=head3 Return values

A reference to a hash of strings, with the language code as key, and a string containing a regular expression
that will match all stopwords of the taxonomy in that language.

=cut

sub generate_regexps_matching_taxonomy_stopwords ($taxonomy) {

	my $result_ref = {};

	foreach my $language (sort keys %{$stopwords{$taxonomy}}) {
		my $stopwords_ref = deep_get(\%stopwords, $taxonomy, $language . ".strings");
		if (defined $stopwords_ref) {
			my $regexp = join('|', map {regexp_escape($_)} @$stopwords_ref);
			$result_ref->{$language} = $regexp;
		}
	}

	return $result_ref;
}

=head2 get_taxonomy_entry_synonyms_regexps($taxonomy, $tagid, $language, $options_ref)

Create regular expressions that match the synonyms of one taxonomy entry in one language.

=head3 Arguments

=head4 $taxonomy

The type of the tag (e.g. categories, labels, allergens)

=head4 $tagid

The canonical id of the entry (e.g. en:coffee)

=head4 $language

The language of the synonyms (e.g. en, or xx for language-independent synonyms)

=head4 $options_ref

A reference to a hash to enable options to indicate how to match:

- add_simple_plurals : in some languages, like French, we will allow an extra "s" at the end of entries
- add_simple_singulars: same with removing the "s" at the end of entries
- match_space_with_dash: spaces or dashes in entries will match either a space or a dash (e.g. "South America" will match "South-America")
- loose_separators: runs of spaces, dashes and apostrophes in entries will match any run of whitespace, dashes
  and apostrophes, or nothing (e.g. "l'eau" will match "l' eau", "l eau" and "leau")

=head3 Return values

A list of regular expressions (strings), one for each synonym, in the order of the synonyms (the first synonym
is the main translation), each followed by its unaccented variant if it is different.

The list is empty if the entry has no synonyms in that language.

=cut

sub get_taxonomy_entry_synonyms_regexps ($taxonomy, $tagid, $language, $options_ref = {}) {

	my @regexps = ();

	foreach my $synonym (get_taxonomy_tag_synonyms($language, $taxonomy, $tagid)) {

		# Escape some characters
		my $regexp = regexp_escape($synonym);

		if ($options_ref->{add_simple_singulars}) {
			if ($regexp =~ /s$/) {
				# match entry without final s
				$regexp =~ s/s$/\(\?:s\?\)/;
			}
		}

		if ($options_ref->{add_simple_plurals}) {
			if ($regexp !~ /s$/) {
				# match entry with additional final s
				$regexp =~ s/$/\(\?:s\?\)/;
			}
		}

		if ($options_ref->{match_space_with_dash}) {
			# Make spaces match dashes and the reverse
			$regexp =~ s/( |-)/\(\?: \|-\)/g;
		}

		if ($options_ref->{loose_separators}) {
			# Make runs of spaces, dashes and apostrophes match any run of them, or nothing
			$regexp =~ s/[ \-'’]+/[\\s\\-'’]*/g;
		}

		push @regexps, $regexp;

		if ((my $unaccented_regexp = unac_string_perl($regexp)) ne $regexp) {
			push @regexps, $unaccented_regexp;
		}
	}

	return @regexps;
}

=head2 join_regexps_longest_first(@regexps)

Join regular expressions (strings) in one regular expression that tries the longest ones first,
so that the longest strings are matched.

=head3 Return values

A string with the regular expressions separated by |, sorted by decreasing length, then alphabetically.

=cut

sub join_regexps_longest_first (@regexps) {
	return join('|', sort {(length $b <=> length $a) || ($a cmp $b)} @regexps);
}

=head2 generate_regexps_matching_taxonomy_entries($taxonomy, $return_type, $options_ref)

Create regular expressions that will match entries of a taxonomy.

=head3 Arguments

=head4 $taxonomy

The type of the tag (e.g. categories, labels, allergens)

=head4 $return_type - string

Either "unique_regexp" to get one single regexp for all entries of one language.

Or "list_of_regexps" to get a list of regexps (1 per entry) for each language.
For each entry, we return an array with the entry id, and the the regexp for that entry.
e.g. ['en:coffee',"coffee|coffees"]

=head4 $options_ref

A reference to a hash to enable options to indicate how to match:

- add_simple_plurals : in some languages, like French, we will allow an extra "s" at the end of entries
- add_simple_singulars: same with removing the "s" at the end of entries
- match_space_with_dash: spaces or dashes in entries will match either a space or a dash (e.g. "South America" will match "South-America")

See get_taxonomy_entry_synonyms_regexps() for all options.

=cut

sub generate_regexps_matching_taxonomy_entries ($taxonomy, $return_type, $options_ref) {

	# We will return for each language an unique regexp or a list of regexps
	my $result_ref = {};

	# Lists of synonyms regular expressions per language
	my %synonyms_regexps = ();

	foreach my $tagid (get_all_taxonomy_entries($taxonomy)) {

		# Create the regexp entries for xx language first, so that we can add it to all other languages
		my $xx_generated = 0;
		foreach my $language ("xx", sort keys %{$translations_to{$taxonomy}{$tagid}}) {

			# Generate xx only once
			if ($language eq 'xx') {
				next if $xx_generated;
				$xx_generated = 1;
			}

			defined $synonyms_regexps{$language} or $synonyms_regexps{$language} = [];

			# the synonyms regexps also contain the regexps of the main translation first (first synonym, and
			# its unaccented variant), used to deterministically pick the entry that keeps a synonym listed
			# for several entries (3rd element of the triplets below)
			my @regexps = get_taxonomy_entry_synonyms_regexps($taxonomy, $tagid, $language, $options_ref);
			next if not @regexps;
			my %main_translation_regexps = map {$_ => 1} ($regexps[0], unac_string_perl($regexps[0]));

			push @{$synonyms_regexps{$language}}, map {[$tagid, $_, $main_translation_regexps{$_} ? 1 : 0]} @regexps;
		}
	}

	# Add xx entries to all other languages
	# This needs to be done once all entries have been processed: entries are iterated in hash order,
	# so adding xx synonyms while iterating would only add the xx synonyms of the entries processed so far.
	# e.g. a language with only 1 translated unit would randomly miss the xx unit "g"
	if (($options_ref->{include_xx}) and (defined $synonyms_regexps{"xx"})) {
		foreach my $language (keys %synonyms_regexps) {
			next if $language eq 'xx';
			push @{$synonyms_regexps{$language}}, @{$synonyms_regexps{"xx"}};
		}
	}

	# Unique the synonyms
	# A synonym can be listed for several entries (e.g. "dry roasted" for both
	# en:dry-baked and en:dry-roasted). Keep it for the entry for which it is the
	# main translation, or for the first entry id otherwise, so that the result
	# does not depend on the hash order in which the taxonomy entries were iterated
	foreach my $language (keys %synonyms_regexps) {
		my %seen = ();
		@{$synonyms_regexps{$language}} = sort {($a->[1] cmp $b->[1]) || ($b->[2] <=> $a->[2]) || ($a->[0] cmp $b->[0])}
			@{$synonyms_regexps{$language}};
		$synonyms_regexps{$language} = [grep {!$seen{$_->[1]}++} @{$synonyms_regexps{$language}}];
	}

	# We want to match the longest strings first
	if ($return_type eq 'unique_regexp') {
		foreach my $language (keys %synonyms_regexps) {
			$result_ref->{$language} = join_regexps_longest_first(map {$_->[1]} @{$synonyms_regexps{$language}});
		}
	}
	elsif ($return_type eq 'list_of_regexps') {
		foreach my $language (keys %synonyms_regexps) {
			# the third element is only used to pick which entry keeps a shared synonym
			@{$result_ref->{$language}} = map {[$_->[0], $_->[1]]}
				sort {(length $b->[1] <=> length $a->[1]) || ($a->[1] cmp $b->[1])} @{$synonyms_regexps{$language}};
		}
	}
	else {
		die(
			"unknown return type for generate_regexps_matching_taxonomy_entries: $return_type - must be unique_regexp or list_of_regexps"
		);
	}

	return $result_ref;
}

=head2 cmp_taxonomy_tags_alphabetically($tagtype, $target_lc, $a, $b)

Comparison function for canonical tags entries in a taxonomy.

To be used as a sort function in a sort() call.

Each tag is converted to a string, by priority:
1 - the tag name in the target language
2 - the tag name in the xx language
3 - the tag id

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $target_lc

=head4 $a

=head4 $b

=cut

sub cmp_taxonomy_tags_alphabetically ($tagtype, $target_lc, $a, $b) {

	return ($translations_to{$tagtype}{$a}{$target_lc} || $translations_to{$tagtype}{$a}{"xx"} || $a)
		cmp ($translations_to{$tagtype}{$b}{$target_lc} || $translations_to{$tagtype}{$b}{"xx"} || $b);
}

# To avoid doing file operations for each call to get_knowledge_content (e.g. for each ingredient of a product),
# we load all knowledge content in memory at startup.

my %knowledge_content = ();

=head2 load_knowledge_content()

Load all knowledge content in memory.
The content is in /lang/[flavor]?/[lc]/knowledge_panels/[tagtype]/[tagid]_[cc|world].html

=cut

sub load_knowledge_content() {
	# Parse the $lang_dir and $lang_dir/$flavor directories to load all knowledge content in memory
	foreach my $dir ("$lang_dir", "$lang_dir/$flavor") {
		if (opendir(my $DH, $dir)) {
			foreach my $langid (sort readdir($DH)) {
				next if $langid eq '.';
				next if $langid eq '..';
				next if (length($langid) ne 2);

				my $target_lc = $langid;

				if (-e "$dir/$langid/knowledge_panels") {
					# read the directories
					opendir my $DH2, "$dir/$langid/knowledge_panels" or die "Couldn't open the current directory: $!";
					foreach my $tagtype (sort readdir($DH2)) {
						next if $tagtype eq '.';
						next if $tagtype eq '..';

						opendir my $DH3, "$dir/$langid/knowledge_panels/$tagtype"
							or die "Couldn't open the current directory: $!";
						foreach my $file (readdir($DH3)) {
							next if $file !~ /(.*)_(\w\w|world)\.html/;
							my $tagid = $1;
							my $target_cc = $2;
							open(my $IN, "<:encoding(UTF-8)", "$dir/$langid/knowledge_panels/$tagtype/$file")
								or $log->error("cannot open file",
								{path => "$dir/$langid/knowledge_panels/$tagtype/$file", error => $!});

							my $text = join("", (<$IN>));
							deep_set(\%knowledge_content, $tagtype, $tagid, $target_lc, $target_cc, $text);
							close $IN;
						}
						closedir($DH3);
					}

					closedir($DH2);
				}
			}
			closedir($DH);
		}
	}
	return;
}

=head2 get_knowledge_content ($tagtype, $tagid, $target_lc, $target_cc)

Fetch knowledge content as HTML about additive, categories,...

This content is used in knowledge panels.

Content is stored as HTML files in `${lang_dir}/${target_lc}/knowledge_panels/${tagtype}`.
We first check the existence of a file specific to the country specified by `${target_cc}`,
with a fallback on `world` otherwise. This is useful to have a more specific description for some
countries compared to the `world` base content.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tagid

The tag we want to match, with language prefix (ex: `en:e255`).

=head4 $target_lc

The user language as a 2-letters code (fr, it,...)

=head4 $target_cc

The user country as a 2-letters code (fr, it, ch) or `world`

=head3 Return value

If a content exists for the tag type, tag value, language code and country code, return the HTML text,
return undef otherwise.

=cut

sub get_knowledge_content ($tagtype, $tagid, $target_lc, $target_cc) {
	# tag value is normalized:
	# en:250 -> en_250
	$tagid =~ s/:/_/g;

	foreach my $cc ($target_cc, "world") {
		if (my $content = deep_get(\%knowledge_content, $tagtype, $tagid, $target_lc, $cc)) {
			return $content;
		}
	}
	return;
}

=head2 create_property_to_tag_mapping_table ($tagtype, $property)

Given a tag type and a property name, create a mapping table from the property to the tag id.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $property

The property name (e.g. "gpc_category_code:en:")

=head3 Return value

A hash reference with the tag id as key and the property value as value.

=cut

sub create_property_to_tag_mapping_table ($tagtype, $property) {
	my %mapping = ();

	if (exists $properties{$tagtype}) {
		foreach my $tagid (keys %{$properties{$tagtype}}) {
			my $value = $properties{$tagtype}{$tagid}{$property};
			if (defined $value) {
				$mapping{$value} = $tagid;
			}
		}
	}

	return \%mapping;
}

=head2 get_taxonomy_tag_path ($tagtype, $tagid)

Returns the path of the tag in the taxonomy (from the root to the tag, included).

If there are multiple parents for the tag (or one of its parents), we take the first parent.

See also: get_tags_parents() if you need a list with all parents.

=head3 Arguments

=head4 $tagtype

=head4 $tagid

=head3 Return value

The path of the tag in the taxonomy (from the root to the tag, included), as a reference to an array of tagids.

=cut

sub get_taxonomy_tag_path ($tagtype, $tagid) {

	my @path = ();

	my $current_tagid = $tagid;

	while (defined $current_tagid) {
		unshift @path, $current_tagid;
		# Check if there are parents
		if (defined $direct_parents{$tagtype}{$current_tagid}) {
			# take the first parent
			$current_tagid = (sort keys %{$direct_parents{$tagtype}{$current_tagid}})[0];
		}
		else {
			$current_tagid = undef;
		}
	}

	$log->debug("get_taxonomy_tag_path", {tagtype => $tagtype, tagid => $tagid, path => \@path}) if $log->is_debug();

	return \@path;
}

=head2 get_minimal_tags_subset ($tagtype, $tags_ref)

Given a list of tagids, return the minimal subset of tagids that are not parents of any other tagid in the list.

=head3 Arguments

=head4 $tagtype

The type of the tag (e.g. categories, labels, allergens)

=head4 $tags_ref

A reference to a list of tagids.

=head3 Return value

A list of tagids that are not parents of any other tagid in the input list.

=cut

sub get_minimal_tags_subset ($tagtype, $tags_ref) {

	# If $tags_ref is undefined, return an empty list
	if (not defined $tags_ref) {
		return ();
	}

	# Generate a list of all parents (direct and indirect) of the tags in the input list
	my %parents = ();

	foreach my $tagid (@$tags_ref) {

		if (defined $all_parents{$tagtype}{$tagid}) {
			foreach my $parentid (@{$all_parents{$tagtype}{$tagid}}) {
				$parents{$parentid} = 1;
			}
		}
	}

	# Return the minimal subset of tagids that are not parents of any other tagid in the input list.
	# Also remove duplicates while preserving the order of first occurrence.
	my %seen = ();
	my @minimal_subset = grep {(!$parents{$_}) and (not $seen{$_}++)} @$tags_ref;

	return @minimal_subset;
}

=head2 get_tag_url_id ($tagtype, $tagid)

Given a tag type and a tag id, return the tag id to be used in URLs for this tag.

=cut

sub get_tag_url_id ($tagtype, $tagid) {

	# 2024/04/13 tags refactor - tags in urls are now not normalized
	# except cities that can have commas in their names (e.g. "Paris, Texas")
	# urls like /facets/cities/something,else will query for a combination of tag "something" and "else"
	# so we normalize cities tags in URLs
	if ($tagtype eq "cities") {
		$tagid = get_string_id_for_lang("no_language", $tagid);
	}

	if ($tagid =~ /[^a-zA-Z0-9-]/) {
		$tagid = URI::Escape::XS::encodeURIComponent($tagid);
	}

	$log->trace("get_tag_url_id", {in => $tagid, out => $tagid}) if $log->is_trace();

	return $tagid;
}

# With the 2026/04/13 tags refactor, the tag id is now the canonical id of the tag in the taxonomy, so we can return it directly.

sub get_taxonomyid($target_lc, $tag) {
	return $tag;
}

# Init the taxonomies, as most modules / scripts that load Tags.pm expect the taxonomies to be loaded
# only available taxonomies will be loaded, and missing taxonomies will not trigger an error.
# In almost all cases, all taxonomies should be available, with the exception of the build_tags_taxonomy.pl script

init_taxonomies(0);

$log->info("Tags.pm loaded") if $log->is_info();

1;
