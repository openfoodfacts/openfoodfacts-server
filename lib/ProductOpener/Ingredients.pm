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

ProductOpener::Ingredients - process and analyze ingredients lists

=head1 SYNOPSIS

C<ProductOpener::Ingredients> processes, normalize, parses and analyze
ingredients lists to extract and recognize individual ingredients,
additives and allergens, and to compute product properties related to
ingredients (is the product vegetarian, vegan, does it contain palm oil etc.)

    use ProductOpener::Ingredients qw/:all/;

	[..]

	clean_ingredients_text($product_ref);

	extract_ingredients_from_text($product_ref);

	extract_additives_from_text($product_ref);

	detect_allergens_from_text($product_ref);

=head1 DESCRIPTION

[..]

=cut

package ProductOpener::Ingredients;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(

		&parse_ingredients_text_service
		&extend_ingredients_service
		&estimate_ingredients_percent_service
		&get_missing_ecobalyse_ids

		&extract_ingredients_from_image

		&separate_additive_class

		&split_generic_name_from_ingredients
		&clean_ingredients_text_for_lang
		&cut_ingredients_text_for_lang
		&clean_ingredients_text
		&select_ingredients_lc

		&detect_allergens_from_text

		&normalize_a_of_b
		&normalize_enumeration

		&extract_additives_from_text
		&extract_ingredients_from_text
		&preparse_ingredients_text

		&flatten_sub_ingredients

		&compute_ingredients_percent_min_max_values
		&delete_ingredients_percent_values
		&compute_ingredients_percent_estimates

		&estimate_nutriscore_2021_milk_percent_from_ingredients
		&estimate_nutriscore_2023_red_meat_percent_from_ingredients
		&estimate_nutriscore_2021_fruits_vegetables_nuts_percent_from_ingredients
		&estimate_nutriscore_2023_fruits_vegetables_legumes_percent_from_ingredients
		&estimate_added_sugars_percent_from_ingredients

		&has_specific_ingredient_property

		&init_origins_regexps
		&match_ingredient_origin
		&parse_origins_from_text

		&assign_property_to_ingredients

		&get_ingredients_with_property_value
		&get_ingredients_with_parent

		&detect_rare_crops

		%may_contain_regexps
	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::Store qw/get_string_id_for_lang unac_string_perl/;
use ProductOpener::Config qw/:all/;
use ProductOpener::Users qw/:all/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::ProductsTags qw/:all/;
use ProductOpener::Products qw/remove_fields/;
use ProductOpener::URL qw/:all/;
use ProductOpener::Images qw/extract_text_from_image/;
use ProductOpener::Lang qw/$lc %Lang lang/;
use ProductOpener::Units qw/normalize_quantity get_standard_unit/;
use ProductOpener::Food qw/is_fat_oil_nuts_seeds_for_nutrition_score/;
use ProductOpener::APIProductServices qw/add_product_data_from_external_service/;
use ProductOpener::Nutrition qw/get_non_estimated_nutrient_per_100g_or_100ml_for_preparation/;
use ProductOpener::IngredientsStrings qw/:all/;
use ProductOpener::Numbers qw/$fraction_regexp convert_fraction_to_number round_to_max_decimal_places/;
use ProductOpener::Misspellings qw/apply_misspelling_replacements/;
use ProductOpener::Text qw/normalize_unicode_letter_variants/;

use Encode;
use Clone qw(clone);

use Encode;
use JSON::MaybeXS;
use Log::Any qw($log);
use List::MoreUtils qw(uniq);
use Data::DeepAccess qw(deep_get deep_exists);
use Storable qw(dclone);

my %allergens_stopwords = ();

my %allergens_regexps = ();

# Needs to be called after Tags.pm has loaded taxonomies

=head1 FUNCTIONS

=head2 init_allergens_regexps () - initialize regular expressions needed for ingredients parsing

This function initializes regular expressions needed to parse traces and allergens in ingredients lists.

=cut

sub init_allergens_regexps() {

	# Allergens stopwords

	foreach my $key (sort keys %{$stopwords{"allergens"}}) {
		if ($key =~ /\.strings/) {
			my $allergens_lc = $`;
			$allergens_stopwords{$allergens_lc} = join('|', uniq(@{$stopwords{"allergens"}{$key}}));
			#print STDERR "allergens_regexp - $allergens_lc - " . $allergens_stopwords{$allergens_lc} . "\n";
		}
	}

	# Allergens

	foreach my $allergens_lc (uniq(keys %contains_regexps, keys %may_contain_regexps)) {

		my @allergenssuffixes = ();

		# Add synonyms in target language
		if (defined $translations_to{allergens}) {
			foreach my $allergen (keys %{$translations_to{allergens}}) {
				if (defined $translations_to{allergens}{$allergen}{$allergens_lc}) {
					# push @allergenssuffixes, $translations_to{allergens}{$allergen}{$allergens_lc};
					# the synonyms below also contain the main translation as the first entry

					my $allergens_lc_allergenid
						= get_string_id_for_lang($allergens_lc, $translations_to{allergens}{$allergen}{$allergens_lc});

					foreach my $synonym (@{$synonyms_for{allergens}{$allergens_lc}{$allergens_lc_allergenid}}) {
						# Change parenthesis to dots
						# e.g. chemical formula in Open Beauty Facts ingredients
						$synonym =~ s/\(/./g;
						$synonym =~ s/\)/./g;
						push @allergenssuffixes, $synonym;
					}
				}
			}
		}

		$allergens_regexps{$allergens_lc} = "";

		foreach my $suffix (sort {length($b) <=> length($a)} @allergenssuffixes) {
			# simple singulars and plurals
			my $singular = $suffix;
			$singular =~ s/s$//;
			$allergens_regexps{$allergens_lc} .= '|' . $singular . '|' . $singular . 's';

			my $unaccented_suffix = unac_string_perl($singular);
			if ($unaccented_suffix ne $singular) {
				$allergens_regexps{$allergens_lc} .= '|' . $unaccented_suffix . '|' . $unaccented_suffix . 's';
			}

		}
		$allergens_regexps{$allergens_lc} =~ s/^\|//;
	}

	return;
}

=head1 FUNCTIONS

=head2 init_labels_regexps () - initialize regular expressions needed for ingredients parsing

This function creates regular expressions that match all variations of labels
that we want to recognize in ingredients lists, such as organic and fair trade.

=cut

# Labels that we want to recognize in the ingredients
# e.g. "fraises issues de l'agriculture biologique"

# Put composed labels like fair-trade-organic first
# There is no need to add labels in every language, synonyms are used automatically
my @labels = (
	"en:fair-trade-organic", "en:organic",
	"en:fair-trade", "en:pgi",
	"en:pdo", "fr:label-rouge",
	"en:sustainable-seafood-msc", "en:responsible-aquaculture-asc",
	"fr:aoc", "en:vegan",
	"en:vegetarian", "nl:beter-leven-1-ster",
	"nl:beter-leven-2-ster", "nl:beter-leven-3-ster",
	"en:halal", "en:kosher",
	"en:fed-without-gmos", "fr:crc",
	"en:without-gluten", "en:sustainable-farming",
	"en:krav", "en:whole-grain",
	"en:rainforest-alliance",
);
my %labels_regexps = ();

# Needs to be called after Tags.pm has loaded taxonomies

sub init_labels_regexps() {

	foreach my $labelid (@labels) {

		# Canonicalize the label ids in case the normalized id changed
		$labelid = canonicalize_taxonomy_tag("en", "labels", $labelid);

		foreach my $label_lc (keys %{$translations_to{labels}{$labelid}}) {

			# the synonyms below also contain the main translation as the first entry

			my $label_lc_labelid = get_string_id_for_lang($label_lc, $translations_to{labels}{$labelid}{$label_lc});

			my @synonyms = ();

			foreach my $synonym (@{$synonyms_for{labels}{$label_lc}{$label_lc_labelid}}) {
				push @synonyms, $synonym;

				# In Spanish, when preparsing ingredients text, we will replace " e " by " y ".
				# also replace and / or by and to match labels

				my $synonym2 = $synonym;
				# replace "and / or" by "and"
				# except if followed by a separator, a digit, or "and", to avoid false positives
				my $and_or = ' - ';
				my $and = $and{$label_lc} || " and ";
				my $and_without_spaces = $and;
				$and_without_spaces =~ s/^ //;
				$and_without_spaces =~ s/ $//;
				if (defined $and_or{$label_lc}) {
					$and_or = $and_or{$label_lc};
					$synonym2 =~ s/($and_or)(?!($and_without_spaces |\d|$separators))/$and/ig;
					if ($synonym2 ne $synonym) {
						push @synonyms, $synonym2;
					}
				}
			}

			# also add the xx: entries and synonyms
			if (($label_lc ne "xx") and (defined $translations_to{labels}{$labelid}{"xx"})) {
				my $label_xx_labelid = get_string_id_for_lang("xx", $translations_to{labels}{$labelid}{"xx"});

				foreach my $synonym (@{$synonyms_for{labels}{"xx"}{$label_xx_labelid}}) {
					push @synonyms, $synonym;
				}
			}

			my $label_regexp = "";
			foreach my $synonym (sort {length($b) <=> length($a)} @synonyms) {

				# IGP - Indication Géographique Protégée -> IGP: Indication Géographique Protégée
				$synonym =~ s/ - /\( - |: | : \)/g;

				# simple singulars and plurals
				my $singular = $synonym;
				$singular =~ s/s$//;
				# a final dot is optional, as it is often removed with the ingredient separators:
				# "Grana Padano D.O.P." -> "Grana Padano D.O.P"
				$singular =~ s/\.$/\\.?/;
				$label_regexp .= '|' . $singular . '|' . $singular . 's';

				my $unaccented_synonym = unac_string_perl($singular);
				if ($unaccented_synonym ne $singular) {
					$label_regexp .= '|' . $unaccented_synonym . '|' . $unaccented_synonym . 's';
				}

			}
			$label_regexp =~ s/^\|//;
			defined $labels_regexps{$label_lc} or $labels_regexps{$label_lc} = {};
			$labels_regexps{$label_lc}{$labelid} = $label_regexp;
			#print STDERR "labels_regexps - label_lc: $label_lc - labelid: $labelid - regexp: $label_regexp\n";
		}
	}

	return;
}

# Ingredients processing regexps

my %ingredients_processing_regexps = ();

sub init_ingredients_processing_regexps() {

	# Create a list of regexps with each synonyms of all ingredients processes
	%ingredients_processing_regexps = %{
		generate_regexps_matching_taxonomy_entries(
			"ingredients_processing",
			"list_of_regexps",
			{
				#add_simple_plurals => 1,
				#add_simple_singulars => 1,
				match_space_with_dash => 1,
			}
		)
	};

	return;
}

# Processing regexps compiled once per language, on first use: for each synonym,
# the ordered list of patterns that are tried for the start and end pass and for
# the inside pass, so that matching the first pattern of the list that matches
# gives the same result as the prefix/suffix/inside patterns tried in turn
my %compiled_ingredients_processing_regexps = ();

sub init_compiled_ingredients_processing_regexps ($ingredients_lc) {

	if (defined $compiled_ingredients_processing_regexps{$ingredients_lc}) {
		return;
	}

	# the synonym lists are initialized lazily by preparse_ingredients_text();
	# compiling before that would cache an empty list for the rest of the process
	if (not %ingredients_processing_regexps) {
		init_ingredients_processing_regexps();
	}

	my @compiled_regexps = ();

	if (defined $ingredients_processing_regexps{$ingredients_lc}) {

		# match before or after the ingredient, require a space
		my %start_and_end_boundaries = map {$_ => 1}
			qw(ar az be bg bs ca cs el en eo es eu fi fr he hr it lt mk pl pt ro ru sk sl sr tl tr tt uk vi);

		# match before or after the ingredient, does not require a space,
		# for German (H- for UHT will remove all H letters) handle 'h' separately
		my %start_and_end_no_boundaries = map {$_ => 1} qw(af de et fi hu is ja ko lv nl sv th zh);

		# match after the ingredient, does not require a space
		# match before the ingredient, require a space
		my %start_and_end_boundary_at_start = map {$_ => 1} qw(da fi hu nb no nn sv);

		foreach my $ingredient_processing_regexp_ref (@{$ingredients_processing_regexps{$ingredients_lc}}) {
			my $regexp = $ingredient_processing_regexp_ref->[1];

			my @start_and_end = ();
			if ($start_and_end_boundaries{$ingredients_lc}) {
				push @start_and_end, qr/(^($regexp)\b|\b($regexp)$)/i;
			}
			if ($start_and_end_no_boundaries{$ingredients_lc}
				and (($ingredients_lc ne 'de') or ($regexp ne 'h')))
			{
				push @start_and_end, qr/(^($regexp)|($regexp)$)/i;
			}
			if (($ingredients_lc eq 'de') and ($regexp eq 'h')) {
				push @start_and_end, qr/(^($regexp))/i;
			}
			if ($start_and_end_boundary_at_start{$ingredients_lc}) {
				push @start_and_end, qr/(^($regexp)\b|($regexp)$)/i;
			}

			# match inside the ingredient
			my @inside = (qr/\b$regexp\b/i);
			# without space before, with space after
			if ($ingredients_lc eq 'hu') {
				push @inside, qr/$regexp\b/i;
			}
			# without space before, without space after, set a minimal length (H- for UHT in German will remove all H letters)
			elsif (($ingredients_lc eq 'de') and (length($regexp) >= 3)) {
				push @inside, qr/-?$regexp-?/i;
			}
			# with space before, without space after
			elsif ($ingredients_lc eq 'fi') {
				push @inside, qr/\b$regexp/i;
			}

			push @compiled_regexps,
				{
				processing => $ingredient_processing_regexp_ref->[0],
				pattern => $regexp,
				start_and_end => \@start_and_end,
				inside => \@inside,
				};
		}
	}

	# Every pattern of the entries contains its synonym, so if this loose
	# alternation of all the synonyms does not match, none of the patterns can
	# match and the loop below can be skipped
	my $gate_regexp = qr/(?!)/;    # never matches when there are no synonyms
	if (@compiled_regexps) {
		my $gate_pattern = '(?:' . join('|', map {$_->{pattern}} @compiled_regexps) . ')';
		$gate_regexp = qr/$gate_pattern/i;
	}

	$compiled_ingredients_processing_regexps{$ingredients_lc} = {
		gate => $gate_regexp,
		entries => \@compiled_regexps,
	};

	return;
}

# Cache key is the full pattern string: callers must not interpolate per-product text
my %compiled_regexps = ();

sub compiled_regexp ($pattern) {

	if (not defined $compiled_regexps{$pattern}) {
		$compiled_regexps{$pattern} = qr/$pattern/i;
	}

	return $compiled_regexps{$pattern};
}

# Origins processing regexps

my %origins_regexps = ();

sub init_origins_regexps() {

	return if scalar keys %origins_regexps > 0;

	# Create a list of regexps with each synonyms of all ingredients processes
	%origins_regexps = %{
		generate_regexps_matching_taxonomy_entries(
			"origins",
			"unique_regexp",
			{
				match_space_with_dash => 1,
			}
		)
	};

	return;
}

# Additives classes regexps

my %additives_classes_regexps = ();

# roman numerals used for additive variants (E160a(ii)) and oxidation states (fer (III))
my $roman_numerals = "i|ii|iii|iv|v|vi|vii|viii|ix|x|xi|xii|xiii|xiv|xv";

# Find a name written with a roman numeral in parenthesis, "Azotan(III) potasu" or "ijzer (II) citraat".
# The name is followed by the whole $tail, by the $tail up to $end ("and", a quantity), or by nothing.
# Taxonomies store the numeral glued ("AzotanIII potasu") or spaced ("ijzer II citraat").
# Returns the known name, its part up to the numeral and the part of $tail it uses, or an empty list.
sub find_name_with_roman_numeral ($before, $numeral, $tail, $end, $is_known) {
	(my $name_tail = $tail) =~ s/$end.*//;
	foreach my $rest (uniq($tail, $name_tail, '')) {
		# glued, then spaced numeral
		foreach my $space ('', ' ') {
			my $prefix = "$before$space$numeral";
			(my $name = "$prefix$space$rest") =~ s/\s+/ /g;
			$name =~ s/\s+$//;
			return ($name, $prefix, $rest) if $is_known->($name);
		}
	}
	return;
}

sub init_additives_classes_regexps() {

	# Create a regexp with all synonyms of all additives classes
	%additives_classes_regexps = %{
		generate_regexps_matching_taxonomy_entries(
			"additives_classes",
			"unique_regexp",
			{
				add_simple_plurals => 1,
				add_simple_singulars => 1,
				# 2022-09-22: not sure if the following is still needed
				# before refactoring, we had a comment about not turning
				# "vitamin A" into "vitamin : A", but it does not happen
				# skip_entries_matching => '/^en:vitamins$/',
			}
		)
	};

	return;
}

if ((keys %labels_regexps) > 0) {exit;}

sub extract_ingredients_from_image ($product_ref, $image_type, $image_lc, $ocr_engine, $results_ref) {

	extract_text_from_image($product_ref, $image_type, $image_lc, "ingredients_text_from_image", $ocr_engine,
		$results_ref);

	# remove nutrition facts etc.
	if (($results_ref->{status} == 0) and (defined $results_ref->{ingredients_text_from_image})) {

		$results_ref->{ingredients_text_from_image_orig} = $product_ref->{ingredients_text_from_image};
		$results_ref->{ingredients_text_from_image}
			= cut_ingredients_text_for_lang($results_ref->{ingredients_text_from_image}, $image_lc);

		# fix common OCR misreads
		apply_misspelling_replacements("ingredients", $image_lc, \$results_ref->{ingredients_text_from_image});
	}

	return;
}

=head2 has_specific_ingredient_property ( product_ref, searched_ingredient_id, property )

Check if the specific ingredients structure (extracted from the end of the ingredients list and product labels)
contains a property for an ingredient. (e.g. do we have an origin specified for a specific ingredient)

=head3 Arguments

=head4 product_ref

=head4 searched_ingredient_id

If the ingredient_id parameter is undef, then we return the value for any specific ingredient.
(useful for products for which we do not have ingredients, but for which we have a label like "French eggs":
we can still derive the origin of the ingredients, e.g. for the Environmental-Score)

=head4 property

e.g. "origins"

=head3 Return values

=head4 value

- undef if we don't have a specific ingredient with the requested property matching the requested ingredient
- otherwise the value for the matching specific ingredient

=cut

sub has_specific_ingredient_property ($product_ref, $searched_ingredient_id, $property) {

	my $value;

	# If we have specific ingredients, check if we have a parent of searched ingredient
	if (defined $product_ref->{specific_ingredients}) {
		foreach my $specific_ingredient_ref (@{$product_ref->{specific_ingredients}}) {
			my $specific_ingredient_id = $specific_ingredient_ref->{id};
			if (
				(
					defined $specific_ingredient_ref->{$property}
				)    # we have a value for the property for the specific ingredient
					 # and we did not target a specific ingredient, or this is equivalent to the searched ingredient
				and (  (not defined $searched_ingredient_id)
					or (is_a("ingredients", $searched_ingredient_id, $specific_ingredient_id)))
				)
			{

				if (not defined $value) {
					$value = $specific_ingredient_ref->{$property};
				}
				elsif ($specific_ingredient_ref->{$property} ne $value) {
					$log->warn(
						"has_specific_ingredient_property: different values for property",
						{
							searched_ingredient_id => $searched_ingredient_id,
							property => $property,
							current_value => $value,
							specific_ingredient_id => $specific_ingredient_id,
							new_value => $specific_ingredient_ref->{$property}
						}
					) if $log->is_warn();
				}
			}
		}
	}

	return $value;
}

=head2 add_properties_from_specific_ingredients ( product_ref )

Go through the ingredients structure, and add properties to ingredients that match specific ingredients
for which we have extra information (e.g. origins from a label).

=cut

sub add_properties_from_specific_ingredients ($product_ref) {

	return if not defined $product_ref->{ingredients};

	# Traverse the ingredients tree, breadth first
	my @ingredients = @{$product_ref->{ingredients}};

	while (@ingredients) {

		# Remove and process the first ingredient
		my $ingredient_ref = shift @ingredients;
		my $ingredientid = $ingredient_ref->{id};

		# Add sub-ingredients at the beginning of the ingredients array
		if (defined $ingredient_ref->{ingredients}) {

			unshift @ingredients, @{$ingredient_ref->{ingredients}};
		}

		foreach my $property (qw(origins)) {
			my $property_value = has_specific_ingredient_property($product_ref, $ingredientid, $property);
			if ((defined $property_value) and (not defined $ingredient_ref->{$property})) {
				$ingredient_ref->{$property} = $property_value;
			}
		}
	}
	return;
}

=head2 scale_specific_ingredients_percent_in_intermediate_products ( product_ref )

Specific ingredients like "strawberries in the filling: 49.8%" have a percent relative to an
intermediate product (the filling), stored in percent_in_intermediate_product.

If the ingredients list contains exactly one ingredient for that intermediate product with a percent
(e.g. "filling 40%"), set the percent of the specific ingredient in the product (49.8 * 40 / 100).
Otherwise the specific ingredient has no percent, so that it is not used as a percent of the product.

=cut

sub scale_specific_ingredients_percent_in_intermediate_products ($product_ref) {

	return if not defined $product_ref->{specific_ingredients};

	foreach my $specific_ingredient_ref (@{$product_ref->{specific_ingredients}}) {

		my $intermediate_product_id = $specific_ingredient_ref->{intermediate_product};
		my $percent_in_intermediate_product = $specific_ingredient_ref->{percent_in_intermediate_product};
		next if ((not defined $intermediate_product_id) or (not defined $percent_in_intermediate_product));

		# percents of the intermediate product in the product: the percents of nested ingredients
		# are relative to their parent, so we multiply them, and we need all of them
		my @intermediate_products_percents = ();
		my @ingredients = map {[$_, 100]} @{$product_ref->{ingredients} || []};
		while (@ingredients) {
			my ($ingredient_ref, $parent_percent) = @{shift @ingredients};
			# undef if the percent of the ingredient in the product is unknown
			my $percent
				= ((defined $parent_percent) and (defined $ingredient_ref->{percent}))
				? $parent_percent * $ingredient_ref->{percent} / 100
				: undef;
			if (defined $ingredient_ref->{ingredients}) {
				unshift @ingredients, map {[$_, $percent]} @{$ingredient_ref->{ingredients}};
			}
			if (is_a("ingredients", $ingredient_ref->{id}, $intermediate_product_id)) {
				push @intermediate_products_percents, $percent;
			}
		}

		if (((scalar @intermediate_products_percents) == 1) and (defined $intermediate_products_percents[0])) {
			$specific_ingredient_ref->{percent}
				= $percent_in_intermediate_product * $intermediate_products_percents[0] / 100;
		}
	}
	return;
}

=head2 add_percent_max_for_ingredients_from_nutrition_facts ( $product_ref )

Add a percent_max value for salt and sugar ingredients, based on the nutrition facts.

=cut

sub add_percent_max_for_ingredients_from_nutrition_facts ($product_ref) {

	# If the preperation for the nutrition aggregated set is "as_sold",
	# we check if we have values for salt and sugar in the nutrition facts (with a source different than "estimate")
	# In that case we can set max values for any ingredient or sub-ingredient that is (or is a child of) sugar or salt.

	my @ingredient_max_values = ();

	my $sugars_100g = get_non_estimated_nutrient_per_100g_or_100ml_for_preparation($product_ref, "as_sold", "sugars");
	if (defined $sugars_100g) {
		push @ingredient_max_values, {ingredientid => "en:sugar", value => $sugars_100g};
	}
	my $salt_100g = get_non_estimated_nutrient_per_100g_or_100ml_for_preparation($product_ref, "as_sold", "salt");
	if (defined $salt_100g) {
		push @ingredient_max_values, {ingredientid => "en:salt", value => $salt_100g};
	}

	if (scalar @ingredient_max_values) {

		# Traverse the ingredients tree, depth first

		my @ingredients = @{$product_ref->{ingredients}};

		while (@ingredients) {

			# Remove and process the first ingredient
			my $ingredient_ref = shift @ingredients;
			my $ingredientid = $ingredient_ref->{id};

			# Add sub-ingredients at the beginning of the ingredients array
			if (defined $ingredient_ref->{ingredients}) {

				unshift @ingredients, @{$ingredient_ref->{ingredients}};
			}

			foreach my $ingredient_max_value_ref (@ingredient_max_values) {
				my $value = $ingredient_max_value_ref->{value};
				if (is_a("ingredients", $ingredient_ref->{id}, $ingredient_max_value_ref->{ingredientid})) {
					if (not defined $ingredient_ref->{percent_max}) {
						$ingredient_ref->{percent_max} = $value;
					}
				}

			}
		}
	}
	return;
}

=head2 add_specific_ingredients_from_labels ( product_ref )

Check if the product has labels that indicate properties (e.g. origins) for specific ingredients.

e.g.

en:French pork
fr:Viande Porcine Française, VPF, viande de porc française, Le Porc Français, Porc Origine France, porc français, porc 100% France
origins:en: en:france
ingredients:en: en:pork

This function extracts those mentions and adds them to the specific_ingredients structure.

=head3 Return values

=head4 specific_ingredients structure

Array of specific ingredients.

=head4

=cut

sub add_specific_ingredients_from_labels ($product_ref) {

	if (defined $product_ref->{labels_tags}) {
		foreach my $labelid (@{$product_ref->{labels_tags}}) {
			my $ingredients = get_property("labels", $labelid, "ingredients:en");
			if (defined $ingredients) {
				my $origins = get_property("labels", $labelid, "origins:en");

				if (defined $origins) {

					my $ingredient_id = canonicalize_taxonomy_tag("en", "ingredients", $ingredients);

					my $specific_ingredients_ref = {
						id => $ingredient_id,
						ingredient => $ingredients,
						label => $labelid,
						origins => join(",", map {canonicalize_taxonomy_tag("en", "origins", $_)} split(/,/, $origins))
					};

					push @{$product_ref->{specific_ingredients}}, $specific_ingredients_ref;
				}
			}
		}
	}
	return;
}

=head2 get_per_100g_prepared_with_regexp ( $ingredients_lc )

Return a regular expression to match phrases that give the quantity of ingredients used
to make 100 g of the finished product.

e.g. "100 g de rosette sont élaborés à partir de 135 g de viande de porc",
"100 g Salami werden aus 108 g Schweinefleisch und 20 g Rindfleisch hergestellt"

The regexp has 2 capturing groups: the separator before the phrase, and the list of quantities and ingredients
("108 g Schweinefleisch und 20 g Rindfleisch"), to be split with get_ingredients_and_quantities_from_list().

Return undef if we do not have a "prepared with" string or a quantity regexp for the language.

=cut

sub get_per_100g_prepared_with_regexp ($ingredients_lc) {

	my $prepared_with = $prepared_with{$ingredients_lc};
	my $quantity = $quantity_with_unit_regexps{$ingredients_lc};
	return if ((not defined $prepared_with) or (not defined $quantity));

	my $of = $of{$ingredients_lc} || ' ';
	my $and = $and{$ingredients_lc} || ' and ';
	my $prepared_with_end = $prepared_with_end{$ingredients_lc} || 'do not match';

	# 100 g, followed by the name of the product, an optional comma, and prepared with: "100 g de rosette sont élaborés à partir"
	my $per_100g_prepared_with
		= $one_hundred_grams_or_ml . '(?![[:alpha:]])[^,.;]*?,?\s*(?:' . $prepared_with . ')(?:' . $of . '|\s|:)+';

	# quantity followed by an ingredient: "135 g de viande de porc"
	my $quantity_and_ingredient = $quantity . '(?:' . $of . '|\s|:)+[^,.;]+?';

	return compiled_regexp(
		# separator before the phrase
		'((?:^|;|,|\.| - )\s*)' . $per_100g_prepared_with
			# list of quantities and ingredients: "92 g de viande de porc et 46 g de viande de bœuf"
			# (a following "100 g of [product] are made from" phrase is not part of the list)
			. '('
			. $quantity_and_ingredient
			. '(?:\s*(?:,|'
			. $and
			. ')\s*(?!'
			. $per_100g_prepared_with . ')'
			. $quantity_and_ingredient . ')*)'
			# optional verb at the end (e.g. in German), followed by a separator
			. '(?:\s+(?:' . $prepared_with_end . '))?\s*(?:;|,|\.| - |$)'
	);
}

=head2 get_ingredients_and_quantities_from_list ( $ingredients_lc, $ingredients_list, $percent_or_quantity_regexp )

Split a list of quantities and ingredients like "92 g de viande de porc et 46 g de viande de bœuf"
(matched by the regexp returned by get_per_100g_prepared_with_regexp()).

Return a list of hashes with the ingredient, percent_or_quantity_value and percent_or_quantity_unit keys,
that can be passed to add_specific_ingredient().

=cut

sub get_ingredients_and_quantities_from_list ($ingredients_lc, $ingredients_list, $percent_or_quantity_regexp) {

	my $of = $of{$ingredients_lc} || ' ';
	my $and = $and{$ingredients_lc} || ' and ';
	my $quantity = $quantity_with_unit_regexps{$ingredients_lc};

	my @ingredients_and_quantities = ();

	# split before each quantity that follows a comma or "and"
	foreach my $quantity_and_ingredient (split(/\s*(?:,|$and)\s*(?=$quantity)/i, $ingredients_list)) {
		if ($quantity_and_ingredient =~ /^\s*$percent_or_quantity_regexp(?:$of|\s|:)+(.+?)\s*$/i) {
			push @ingredients_and_quantities,
				{
				percent_or_quantity_value => convert_text_value_to_number($ingredients_lc, $1),
				percent_or_quantity_unit => $2,
				ingredient => $3,
				};
		}
	}
	return @ingredients_and_quantities;
}

=head2 add_specific_ingredient ( $product_ref, $ingredients_lc, $ingredient_and_quantity_ref, $matched_text, $origins, $intermediate_product )

Add an ingredient found by parse_specific_ingredients_from_text() to the specific_ingredients structure of the product.

=head3 Arguments

=head4 $ingredient_and_quantity_ref

Hash with the ingredient name (ingredient), and optional percent_or_quantity_value and percent_or_quantity_unit.

=head4 $matched_text

Text of the phrase that mentions the ingredient.

=head4 $origins

Optional comma separated list of origins.

=head4 $intermediate_product

Optional intermediate product (e.g. "filling") that the percent is relative to.

=cut

sub add_specific_ingredient ($product_ref, $ingredients_lc, $ingredient_and_quantity_ref, $matched_text, $origins,
	$intermediate_product)
{
	my $ingredient = $ingredient_and_quantity_ref->{ingredient};
	my $percent_or_quantity_value = $ingredient_and_quantity_ref->{percent_or_quantity_value};
	my $percent_or_quantity_unit = $ingredient_and_quantity_ref->{percent_or_quantity_unit};

	my $ingredient_id
		= get_taxonomyid($ingredients_lc, canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $ingredient));

	# remove starting or ending separators in matched text
	$matched_text =~ s/^(;|,|\.| - |\s)+//;
	$matched_text =~ s/(;|,|\.| - |\s)+$//;
	$matched_text =~ s/^\s+//;

	# remove ending separators for ingredient
	$ingredient =~ s/(:|\s)*$//;

	my $specific_ingredients_ref = {
		id => $ingredient_id,
		ingredient => $ingredient,
		text => $matched_text,
	};

	# Add percent and quantity fields

	if (defined $percent_or_quantity_value) {
		my ($percent, $quantity, $quantity_g, $quantity_ml)
			= get_ingredient_percent_or_quantity_and_normalized_quantity($ingredient_id,
			$percent_or_quantity_value, $percent_or_quantity_unit);

		defined $percent and $specific_ingredients_ref->{percent} = $percent + 0;
		defined $quantity and $specific_ingredients_ref->{quantity} = $quantity;
		defined $quantity_g and $specific_ingredients_ref->{quantity_g} = $quantity_g + 0;
		defined $quantity_ml and $specific_ingredients_ref->{quantity_ml} = $quantity_ml + 0;

		# the percent is relative to the intermediate product (e.g. the filling), it is turned to a percent
		# of the product by scale_specific_ingredients_percent_in_intermediate_products() if we know the
		# percent of the intermediate product
		if ((defined $intermediate_product) and (defined $specific_ingredients_ref->{percent})) {
			$specific_ingredients_ref->{intermediate_product}
				= canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $intermediate_product);
			$specific_ingredients_ref->{percent_in_intermediate_product} = delete $specific_ingredients_ref->{percent};
		}
	}

	# Add origin field

	my $and_or = $and_or{$ingredients_lc};

	defined $origins
		and $specific_ingredients_ref->{origins}
		= join(",", map {canonicalize_taxonomy_tag($ingredients_lc, "origins", $_)} split(/,|$and_or/, $origins));

	push @{$product_ref->{specific_ingredients}}, $specific_ingredients_ref;

	return;
}

=head2 parse_specific_ingredients_from_text ( product_ref, $text, $percent_or_quantity_regexp, $per_100g_regexp )

Lists of ingredients sometime include extra mentions for specific ingredients
at the end of the ingredients list. e.g. "Prepared with 50g of fruits for 100g of finished product".

This function extracts those mentions and adds them to the specific_ingredients structure.

This function is also used to parse the origins of ingredients field.

=head3 Arguments

=head4 product_ref

=head4 text $text

=head4 percent regular expression $percent_or_quantity_regexp

Used to find % values, language specific.

Pass undef in order to skip % recognition. This is useful if we know the text is only for the origins of ingredients.

=head4 per_100g regular expression $per_100g_regexp

=head3 Return values

=head4 specific_ingredients structure

Array of specific ingredients.

=head4

=cut

=head2 _match_ingredient_content_statement ($ingredients_lc, $text, $regexp)

Find the first "ingredient content" statement in $text whose ingredient is a known ingredient:
"Total milk content 73%", "Sugar content: 3 %".

The ingredient must be known so that ingredients of the list that end with a content word are not
taken as statements, e.g. "cocoa powder with reduced fat content 10%" is the reduced fat cocoa powder
at 10%, not a statement about a "cocoa powder with reduced fat" ingredient.

=head3 Arguments

$regexp captures: 1. the separator before the statement, 2. the ingredient, 3. and 4. the value and unit

=head3 Return value

A reference to an array with the prematch, the 4 captures, the matched text and the postmatch,
or undef if there is no statement about a known ingredient.

=cut

sub _match_ingredient_content_statement ($ingredients_lc, $text, $regexp) {

	while ($text =~ /$regexp/g) {
		# save the match variables before other regexps are run by exists_taxonomy_entry()
		my @match = ($`, $1, $2, $3, $4, $&, $');
		# continue the search after the separator of this statement, as it can start the next statement
		my $next_pos = $-[0] + length($1) + 1;
		if (exists_taxonomy_entry($ingredients_lc, "ingredients", $match[2])) {
			return \@match;
		}
		pos($text) = $next_pos;
	}
	return;
}

sub parse_specific_ingredients_from_text ($product_ref, $text, $percent_or_quantity_regexp, $per_100g_regexp) {

	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);

	# ingredient found in the current pass of the loop below
	my $ingredient;

	# total or minimum
	my %minimum_or_total = (
		en => "min|minimum|total",
		es => "total",
		fr => "min|minimum|minimal|minimale|total|totale",
		hr => "najmanje|najviše",
		sv => "total",
	);
	my $minimum_or_total = $minimum_or_total{$ingredients_lc} || '';

	# followed by an ingredient (e.g. "total content of fruit")
	my %content_of_ingredient = (
		en => "(?:(?:$minimum_or_total) )?content",
		es => "contenido(?: (?:$minimum_or_total))",
		fr => "(?:teneur|taux)(?: (?:$minimum_or_total))?(?: en)?",   # need to have " en" as it's not in the $of regexp
		hr => "ukupni(?: udio)?|udio",
		sl => "vsebuje",
		sv => "(?:(?:$minimum_or_total) )?(?:frukt)?mängd",
	);
	my $content_of_ingredient = $content_of_ingredient{$ingredients_lc};

	my $of = $of{$ingredients_lc} || ' ';    # default to space in order to not match an empty string

	# following an ingredient (e.g. "milk content")
	# include space if mandatory
	my %ingredient_content = (
		en => " content",
		it => " utilizzat[aoie]",    # "Frutta utilizzata: 50 g per 100 g di prodotto finito"
		sv => "mängd"
	);
	my $ingredient_content = $ingredient_content{$ingredients_lc};

	# content statements of chocolate products, with a minimum, e.g. "Cacao : 46% minimum."
	# "milk chocolate contains cocoa solids 30% minimum", "cacao 52% minimum dans le chocolat"
	# The ingredients are restricted, as "Pomme 60% minimum" can be part of the ingredients list
	my %content_statement_prefix = (
		en => '(?:(?:(?:organic|milk|dark|white|plain)\s+)*chocolate\s+)?(?:contains:?\s+)?',
		fr => '(?:(?:le\s+)?chocolat(?:\s+(?:au lait|noir|blanc))?\s+contient\s+(?:au\s+)?(?:minimum\s+)?)?',
	);
	my %content_statement_cocoa = (
		en => 'cocoa solids?|cocoa|cacao',
		fr => 'cacao|solides de cacao|extrait sec de cacao',
	);
	my %content_statement_milk = (
		en => 'milk solids',
		fr => 'mati[èe]re s[èe]che (?:de |issue du |du )lait',
	);
	my %content_statement_suffix = (fr => '(?:\s+dans le chocolat(?:\s+(?:au lait|noir|blanc))?)?',);
	# the minimum is required: "cacao 30%" can be part of the ingredients list
	my $minimum = $min_regexp{$ingredients_lc} || 'do not match';
	my $number = '\d+(?:[,.\N{U+201A}]\d+)?';
	my $minimum_lookahead = "(?=(?:(?:$minimum)(?::|\\s)*$number\\s*%|$number\\s*%\\s*(?:$minimum)(?![[:alpha:]])))";

	my $content_statement;
	if ((defined $percent_or_quantity_regexp) and (defined $content_statement_prefix{$ingredients_lc})) {
		my $content_statement_regexp = sub ($names) {
			return
				  '((?:^|;|,|\.| - )\s*)'
				. $content_statement_prefix{$ingredients_lc} . '('
				. $names . ')'
				. ($content_statement_suffix{$ingredients_lc} // '')
				. '(?::|\s)*'
				. $minimum_lookahead
				. $percent_or_quantity_regexp
				. '(?:;|,|\.| - |$)';
		};
		# a statement is about an ingredient of the list: if the list has no other cocoa,
		# "Sucre, lait en poudre, cacao 30% minimum, sel" is the cocoa ingredient of the list
		my $text_without_statements = $text;
		my $all_statements_regexp = compiled_regexp(
			$content_statement_regexp->(
				$content_statement_cocoa{$ingredients_lc} . '|' . $content_statement_milk{$ingredients_lc}
			)
		);
		$text_without_statements =~ s/$all_statements_regexp/ /g;
		my @names = ();
		($text_without_statements =~ /cacao|cocoa|chocola/i) and push @names, $content_statement_cocoa{$ingredients_lc};
		($text_without_statements =~ /lait|milk/i) and push @names, $content_statement_milk{$ingredients_lc};
		(scalar @names) and $content_statement = $content_statement_regexp->(join('|', @names));
	}

	# ingredient of an intermediate product, e.g. "strawberries in the filling: 49.8%"
	# the percent is relative to the intermediate product, not to the product
	my %intermediate_products = (en => 'filling|cream|topping|chocolate|sauce');
	my $intermediate_products = $intermediate_products{$ingredients_lc};
	my $ingredient_in_intermediate_product
		= (defined $intermediate_products) ? '([^,.;:()]+?)\s+in the (?:' . $intermediate_products . ')' : undef;

	my $prepared_with = $prepared_with{$ingredients_lc} || '';

	# "100 g of product are made from 130 g of pork and 20 g of beef"
	# (only if we look for quantities: not when parsing the origins of ingredients field)
	my $per_100g_prepared_with_regexp
		= (defined $percent_or_quantity_regexp) ? get_per_100g_prepared_with_regexp($ingredients_lc) : undef;

	# Go through the text as long as we find a phrase
	my $found_phrase = 1;

	while ($found_phrase) {

		# Initialize values
		$ingredient = undef;
		my $matched_ingredient_ref = {};
		my $matched_text;
		my ($percent_or_quantity_value, $percent_or_quantity_unit);
		my $origins;
		my $intermediate_product;
		# ingredients and quantities, for phrases that list several ingredients
		my @ingredients_and_quantities = ();

		# Note: in regular expressions below, use non-capturing groups (starting with (?: )
		# for all groups, except groups that capture actual data: ingredient name, percent, origins

		# Regexps should match until we reach a , . ; - or the end of the text

		$log->debug("parse_specific_ingredients_from_text - text: $text") if $log->is_debug();

		# fruit content: 50%, minimum fruit content 40g per 100g
		# sv: Fruktmängd: 50g per 100g (no space)
		my $ingredient_content_match_ref = undef;
		if ((defined $percent_or_quantity_regexp) and (defined $ingredient_content)) {
			$ingredient_content_match_ref = _match_ingredient_content_statement(
				$ingredients_lc, $text,
				# optional minimum, followed by ingredient, content, : and/or spaces, percent or quantity, optional per 100g, separator
				compiled_regexp(
						  '((?:^|;|,|\.| - )\s*)(?:(?:'
						. $minimum_or_total
						. ') )?\s*([^,.;]+?)\s*(?:'
						. $ingredient_content
						. ')(?::|\s)+'
						. $percent_or_quantity_regexp
						. '\s*(?:'
						. $per_100g_regexp
						. ')?(?:;|,|\.| - |$)'
				)
			);
		}

		# quantity of the ingredients used for 100 g of the finished product
		# Often found on dry-cured meat, as meat loses water: quantities are often more than 100 g
		# e.g.
		# - 100 g de rosette sont élaborés à partir de 135 g de viande de porc
		# - 100 g de salami sont élaborés à partir de 92 g de viande de porc et 46 g de viande de bœuf
		# - 100 g Salami werden aus 128 g Schweinefleisch hergestellt
		if (    (defined $per_100g_prepared_with_regexp)
			and ($text =~ $per_100g_prepared_with_regexp))
		{
			my $ingredients_list = $2;
			$matched_text = $&;
			# Remove the matched text
			$text = $` . $1 . ' ' . $';

			@ingredients_and_quantities
				= get_ingredients_and_quantities_from_list($ingredients_lc, $ingredients_list,
				$percent_or_quantity_regexp);
		}
		# text in this order: ingredient - quantity - percent
		# e.g.
		# - minimum content of fruit : 150g
		# - fruit content: minimum 80%
		# - total fruit content: 150g per 100g
		elsif (
			(defined $percent_or_quantity_regexp)
			and (
				(defined $ingredient_content_match_ref)
				or (
					# minimum content of fruit: 150% / content of fruit: 150g per 100g of finished product
					# (fr) teneur en citron de 40%
					(defined $content_of_ingredient)
					and (
						# content, of or : or space, ingredient, percent or quantity, optional per 100g, separator
						$text =~ compiled_regexp(
								  '((?:^|;|,|\.| - )\s*)(?:'
								. $content_of_ingredient . ')(?:'
								. $of
								. '|\s|:)+([^,.;]+?)(?:'
								. $of . '|\s)+'
								. $percent_or_quantity_regexp
								. '\s*(?:'
								. $per_100g_regexp
								. ')?(?:;|,|\.| - |$)'
						)
					)
				)
				or (
					# Cacao : 46% minimum. / cocoa solids 34% min.
					(defined $content_statement) and ($text =~ compiled_regexp($content_statement))
				)
				or (
					# strawberries in the filling: 49.8%
					(defined $ingredient_in_intermediate_product)
					and (
						$text =~ compiled_regexp(
								  '((?:^|;|,|\.| - )\s*)'
								. $ingredient_in_intermediate_product
								. '\s*:\s*'
								. $percent_or_quantity_regexp
								. '(?:;|,|\.| - |$)'
						)
					)
				)

			)
			)
		{
			$log->debug("parse_specific_ingredients_from_text - text in this order: ingredient - quantity - percent")
				if $log->is_debug();

			# the captures of the matched regexp: prematch, separator before, ingredient,
			# 2 groups captured by $percent_or_quantity_regexp (value and unit), matched text, postmatch
			my ($prematch, $before, $postmatch);
			if (defined $ingredient_content_match_ref) {
				(
					$prematch, $before, $ingredient, $percent_or_quantity_value, $percent_or_quantity_unit,
					$matched_text, $postmatch
				) = @$ingredient_content_match_ref;
			}
			else {
				(
					$prematch, $before, $ingredient, $percent_or_quantity_value, $percent_or_quantity_unit,
					$matched_text, $postmatch
				) = ($`, $1, $2, $3, $4, $&, $');
			}

			# Remove the matched text
			$text = $prematch . $before . ' ' . $postmatch;

			$percent_or_quantity_value = convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);

			# strawberries in the filling: 49.8%
			if (    (defined $intermediate_products)
				and ($matched_text =~ /^\W*\Q$ingredient\E\s+in the ($intermediate_products)\b/i))
			{
				$intermediate_product = $1;
			}

			$log->debug("parse_specific_ingredients_from_text - ingredient: $ingredient") if $log->is_debug();
			$log->debug("parse_specific_ingredients_from_text - percent_or_quantity_value: $percent_or_quantity_value")
				if $log->is_debug();
			$log->debug("parse_specific_ingredients_from_text - percent_or_quantity_unit: $percent_or_quantity_unit")
				if $log->is_debug();
		}
		# text in this order: quantity - ingredient - percent
		# e.g.
		# - 75g of tomatoes per 100g
		# - prepared with 60g of fruits
		# - prepared with 40g of fruits per 100g of finished product
		elsif (
			(
					(defined $percent_or_quantity_regexp)
				and (defined $of)
				and ($of ne "")
				and (defined $per_100g_regexp)
				and ($per_100g_regexp ne "")
			)
			and (
				# if the string does not start with "prepared with", it needs to finish with "per 100g",
				# otherwise we will match items that could be part of the ingredients list such as "75% of tomatoes

				# prepared with, percent, ingredient, optional per 100g, separator
				# $of needs to be first in (?:$of|\s|:) so that " of " is matched by it, instead of the ingredient capturing group
				(
					(defined $prepared_with) and ($prepared_with ne "")
					and (
						$text =~ compiled_regexp(
								  '((?:^|;|,|\.| - )\s*)'
								. $prepared_with . '(?:'
								. $of
								. '|\s|:)+'
								. $percent_or_quantity_regexp . '(?:'
								. $of
								. '|\s|:)+\s*([^,.;]+?)\s*(?:'
								. $per_100g_regexp
								. ')?(?:;|,|\.| - |$)'
						)
					)
				)
				or
				# percent, ingredient, per 100g, separator
				(
					$text =~ compiled_regexp(
							  '((?:^|;|,|\.| - )\s*)'
							. $percent_or_quantity_regexp . '(?:'
							. $of
							. '|\s|:)+\s*([^,.;]+?)\s*(?:'
							. $per_100g_regexp
							. ')(?:;|,|\.| - |$)'
					)
				)
			)
			)
		{
			$log->debug("parse_specific_ingredients_from_text - text in this order: quantity - ingredient - percent")
				if $log->is_debug();

			my $before = $1;
			# 2 groups captured by $percent_or_quantity_regexp:
			$percent_or_quantity_value = $2;
			$percent_or_quantity_unit = $3;
			$ingredient = $4;    # ([^,.;]+?)
			$matched_text = $&;
			# Remove the matched text
			$text = $` . $1 . ' ' . $';

			$percent_or_quantity_value = convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);

			$log->debug("parse_specific_ingredients_from_text - ingredient: $ingredient") if $log->is_debug();
			$log->debug("parse_specific_ingredients_from_text - percent_or_quantity_value: $percent_or_quantity_value")
				if $log->is_debug();
			$log->debug("parse_specific_ingredients_from_text - percent_or_quantity_unit: $percent_or_quantity_unit")
				if $log->is_debug();
		}

		# Keeping English and French first, since those are (by far) the most common languages OFF is used in/with
		# Sorting alphabetically after those
		if (   ($ingredients_lc eq "en")
			|| ($ingredients_lc eq "fr")
			|| ($ingredients_lc eq "da")
			|| ($ingredients_lc eq "it")
			|| ($ingredients_lc eq "sv"))
		{
			# Origin of the milk: United Kingdom
			# Origine du Cacao: Pérou
			# Paese di coltivazione del grano: Italia
			# Oprindelse jalapeño chili: Peru
			# Ursprung fullkornsrågmjöl: Sverige och Danmark
			# Only if nothing matched above: otherwise the origin would replace the ingredient
			# but keep its percent (e.g. "Cacao: 30% minimum. Lait: origine UE" -> milk 30%).
			# The origin is matched in the next pass of the loop.
			if ((not defined $ingredient)
				and match_origin_of_the_ingredient_origin($ingredients_lc, \$text, $matched_ingredient_ref))
			{
				$origins = $matched_ingredient_ref->{origins};
				$ingredient = $matched_ingredient_ref->{ingredient};
				$matched_text = $matched_ingredient_ref->{matched_text};
				# Remove extra spaces
				$ingredient =~ s/\s+$//;
			}
		}

		# If we found an ingredient, save it in specific_ingredients
		if (defined $ingredient) {
			push @ingredients_and_quantities,
				{
				ingredient => $ingredient,
				percent_or_quantity_value => $percent_or_quantity_value,
				percent_or_quantity_unit => $percent_or_quantity_unit,
				};
		}

		foreach my $ingredient_and_quantity_ref (@ingredients_and_quantities) {
			add_specific_ingredient($product_ref, $ingredients_lc, $ingredient_and_quantity_ref,
				$matched_text, $origins, $intermediate_product);
		}

		$found_phrase = scalar @ingredients_and_quantities;
	}

	return $text;
}

# Note: in regular expressions below, use non-capturing groups (starting with (?: )
# for all groups, except groups that capture actual data: ingredient name, percent, origins

# Regexps should match until we reach a . ; or the end of the text

sub match_ingredient_origin ($ingredients_lc, $text_ref, $matched_ingredient_ref) {

	my $origins_regexp = $origins_regexps{$ingredients_lc};
	my $and_or = $and_or{$ingredients_lc} || ',';
	my $from = $from{$ingredients_lc} || ':';

	# Strawberries: Spain, Italy and Portugal
	# Strawberries from Spain, Italy and Portugal
	if (defined $origins_regexp) {
		if ($$text_ref
			=~ /\s*([^,.;:]+)(?::|$from)\s*((?:$origins_regexp)(?:(?:,|$and_or)(?:\s?)(?:$origins_regexp))*)\s*(?:,|;|\.| - |$)/i
			)
		{
			# Note: the regexp above does not currently match multiple origins with commas (e.g. "Origins of milk: UK, UE")
			# in order to not overmatch something like "Origin of milk: UK, some other mention."
			# In the future, we could try to be smarter and match more if we can recognize the next words exist in the origins taxonomy.

			$matched_ingredient_ref->{ingredient} = $1;
			$matched_ingredient_ref->{origins} = $2;
			$matched_ingredient_ref->{matched_text} = $&;

			# Remove the matched text
			$$text_ref = $` . ' ' . $';

			return 1;
		}
		# Try to match without a "from" marker (e.g. "Strawberry France")
		elsif ($$text_ref
			=~ /\s*([^,.;:]+)\s+((?:$origins_regexp)(?:(?:,|$and_or)(?:\s?)(?:$origins_regexp))*)\s*(?:,|;|\.| - |$)/i)
		{
			# Note: the regexp above does not currently match multiple origins with commas (e.g. "Origins of milk: UK, UE")
			# in order to not overmatch something like "Origin of milk: UK, some other mention."
			# In the future, we could try to be smarter and match more if we can recognize the next words exist in the origins taxonomy.

			$matched_ingredient_ref->{ingredient} = $1;
			$matched_ingredient_ref->{origins} = $2;
			$matched_ingredient_ref->{matched_text} = $&;

			# keep the matched ingredient only if it is a known ingredient in the taxonomy, in order to avoid false positives
			# e.g. "something made in France" should not be turned into ingredient "something made in" + origin "France"
			if (not(exists_taxonomy_entry($ingredients_lc, "ingredients", $matched_ingredient_ref->{ingredient}))) {
				$matched_ingredient_ref = {};
			}
			else {
				# Remove the matched text
				$$text_ref = $` . ' ' . $';

				return 1;
			}
		}
	}
	return 0;
}

sub match_origin_of_the_ingredient_origin ($ingredients_lc, $text_ref, $matched_ingredient_ref) {

	my %origin_of_the_regexp_in_lc = (
		en => "(?:origin of (?:the )?)",
		al => "(?:vendi i origjinës)",
		ar => "(?:بلد المنشأ|المنشأ)",
		bg => "(?:страна на произход)",
		ca => "(?:origen)",
		cs => "(?:země původu)",
		da => "(?:oprindelse)",
		de => "(?:ursprungsland|herkunftsland|Herkunft)",
		el => "(?:χώρα προέλευσης|προέλευση)",
		es => "(?:origen)",
		et => "(?:päritolu(?:riik)?)",
		fi => "(?:alkuperä)",
		fr => "(?:origine (?:de |du |de la |des |de l'))",
		hi => "(?:उत्पत्ति का देश|मूल)",
		hr => "(?:zemlja (?:porijekla|podrijetla|podrijetlo|porekla)|uzgojeno u)",
		hu => "(?:származási (?:hely|ország))",
		id => "(?:asal|negara asal)",
		is => "(?:upprunaland|uppruni)",
		# "Origine del latte: Italia", "Paese di coltivazione del grano: Italia"
		# the ingredient is captured after the article ("grano"), as for French
		# (not "Paese di molitura": the country where the wheat was milled is not its origin)
		it =>
			"(?:(?:paese di )?(?:origine|coltivazione|provenienza)(?: (?:del |della |dello |dei |degli |delle |dell'|di ))?)",
		ja => "(?:原産国(?:名)?|原産地)",
		ko => "(?:원산지)",
		lt => "(?:kilmės (?:šalis|valstybė)|kilmė)",
		lv => "(?:izcelsmes valsts)",
		mk => "(?:земја на потекло)",
		mt => "(?:(?:pajjiż ta' )?ori[gġ]ini)",
		nb => "(?:opprinnelse)",
		nl => "(?:land van )?(?:oorsprong|herkomst)",
		pl => "(?:kraj pochodzenia)",
		pt => "(?:origem(?: de)?|país de origem)",
		ro => "(?:tara de origine)",
		rs => "(?:zemlja porekla)",
		ru => "(?:страна происхождени[яи]|происхождение)",
		sk => "(?:krajina pôvodu|pôvod)",
		sl => "(?:(?:država|krajina) porekla|gojeno(?: v))",
		sv => "(?:ursprung(?:sland)?|odla(?:de|t) i(?:nom)?)",
		th => "(?:ประเทศที่ผลิต|แหล่งกำเนิด)",
		tr => "(?:menşei?|üretim yeri|menşe ülkesi)",
		uk => "(?:країна походження)",
		vi => "(?:xuất xứ|nguồn gốc)",
		zh => "(?:原产(?:国|地)|產(?:地|國))",
	);

	my $origin_of_the_regexp = $origin_of_the_regexp_in_lc{$ingredients_lc} || $origin_of_the_regexp_in_lc{en};
	my $origins_regexp = $origins_regexps{$ingredients_lc};
	my $and_or = $and_or{$ingredients_lc} || ',';

	# Origin of the milk: United Kingdom.
	if (
		$origins_regexp
		and (
			$$text_ref =~ compiled_regexp(
					  '\s*'
					. $origin_of_the_regexp
					. '([^,.;:]+)(?::| )+((?:'
					. $origins_regexp
					. ')(?:(?:,|'
					. $and_or
					. ')(?:\s?)(?:'
					. $origins_regexp
					. '))*)\s*(?:,|;|\.| - |$)'
			)
		)
		)
	{

		$matched_ingredient_ref->{ingredient} = $1;
		$matched_ingredient_ref->{origins} = $2;
		$matched_ingredient_ref->{matched_text} = $&;

		# Remove the matched text
		$$text_ref = $` . ' ' . $';

		# replace and / or
		#$matched_ingredient_ref->{origins} =~ s/($origins_regexp)(?:$and_or)($origins_regexp)/$1,$2/g;

		return 1;
	}

	# Ingredient first, after the end of the ingredients list: "... arômes. *Lait : origine UE et/ou non UE (Royaume-Uni)"
	# Only after a . or ; or a starting *: after a comma or in parenthesis, it can be an ingredient of the list
	# e.g. "Cheddar 36% : origine Belgique (lait pasteurisé, sel)"
	my %ingredient_origin_regexp_in_lc = (
		en => "(?:origins?|country of origin)",
		fr => "(?:origines?|provenance)",
	);
	my $ingredient_origin_regexp = $ingredient_origin_regexp_in_lc{$ingredients_lc};
	my $origins_list_regexp = '(?:' . $origins_regexp . ')(?:(?:,|' . $and_or . ')(?:\s?)(?:' . $origins_regexp . '))*';

	return 0 if not($origins_regexp and (defined $ingredient_origin_regexp));

	my $statement_regexp
		= compiled_regexp('((?:\.|;)\s*\**|^\s*\*+)\s*([^,.;:()*]+?)\s*\**\s*:\s*'
			. $ingredient_origin_regexp
			. '\s*:?\s*('
			. $origins_list_regexp
			. ')(?:\s*\(\s*('
			. $origins_list_regexp
			. ')\s*\))?\s*(?=,|;|\.| - |$)');

	# Try each candidate: a rejected one must not prevent the following statements from being matched
	# e.g. "... sel. Machin : origine France. Lait : origine UE"
	while ($$text_ref =~ /$statement_regexp/g) {

		# save the match variables before other regexps are run by exists_taxonomy_entry()
		my ($before, $ingredient, $origins, $origins_in_parenthesis) = ($1, $2, $3, $4);
		my ($start, $end, $pos) = ($-[0], $+[0], pos($$text_ref));
		my $prematch = substr($$text_ref, 0, $start);
		my $matched_text = substr($$text_ref, $start, $end - $start);
		my $postmatch = substr($$text_ref, $end);

		my $is_origin_statement = exists_taxonomy_entry($ingredients_lc, "ingredients", $ingredient);

		# After a ;, it can be an ingredient of a list separated by ; : "Sucre; beurre : origine France; farine"
		# It is an origin statement only if the ingredient is also in the text before it
		if ($is_origin_statement and ($before =~ /^;/)) {
			$is_origin_statement = ($prematch =~ /(?<!\p{L})\Q$ingredient\E(?!\p{L})/i);
		}

		if (not $is_origin_statement) {
			pos($$text_ref) = $pos;
			next;
		}

		$matched_ingredient_ref->{ingredient} = $ingredient;
		# "UE et/ou non UE (Royaume-Uni)": the origins in parenthesis are added
		$matched_ingredient_ref->{origins}
			= $origins . ((defined $origins_in_parenthesis) ? ",$origins_in_parenthesis" : '');
		$matched_ingredient_ref->{matched_text} = $matched_text;

		# Remove the matched text, but keep the separator before it
		my $separator = ($before =~ /^([.;])/) ? $1 : '';
		$$text_ref = $prematch . $separator . ' ' . $postmatch;

		return 1;
	}
	return 0;
}

# Clean what is left of an ingredient after a processing was removed from it
sub clean_ingredient_after_removing_processing ($ingredient, $and) {

	# remove starting or ending " and "
	# viande traitée en salaison et cuite -> viande et
	$ingredient =~ s/($and)+$//i;
	$ingredient =~ s/^($and)+//i;
	# trim leading and trailing whitespaces or hyphens
	$ingredient =~ s/(\s|-)+$//;
	$ingredient =~ s/^(\s|-)+//;
	# remove extra spaces
	$ingredient =~ s/\s+/ /g;

	return $ingredient;
}

# When a processing synonym is removed from inside an ingredient, a long synonym can also remove
# a word that belongs to the rest of the ingredient.
# e.g. removing "concentré de" from "jus concentré de baies de sureau" gives "jus baies de sureau",
# but we need the "de" to then remove "jus de" and get "baies de sureau".
# This returns the ingredients we get by removing a shorter synonym of the same processing instead
# (e.g. "concentré"), so that the rest of the removed text is kept (e.g. "jus de baies de sureau").
sub get_alternatives_with_shorter_processing_synonyms ($entries_ref, $processing, $text_before, $removed_text,
	$text_after, $and)
{
	my @alternatives = ();

	foreach my $entry_ref (@$entries_ref) {
		next if $entry_ref->{processing} ne $processing;

		foreach my $regexp (@{$entry_ref->{inside}}) {
			# the shorter synonym must be at the start of the removed text
			if (($removed_text =~ $regexp) and ($-[0] == 0) and ($+[0] < length($removed_text))) {
				push @alternatives, clean_ingredient_after_removing_processing($text_before . $' . $text_after, $and);
				last;
			}
		}
	}

	return @alternatives;
}

# Canonicalize an ingredient name, rejecting a match that exists only because the conjunction is a stopword:
# "milk and cream" must not become "cream" unless a name of the matched entry contains the conjunction.
# This checks that the conjunction is present, not where it is.
sub _canonicalize_ingredient ($lc, $text) {
	my $exists;
	my $id = canonicalize_taxonomy_tag($lc, 'ingredients', $text, \$exists);
	my $conjunction = $and{$lc} || ' and ';
	if (   $exists
		&& $text =~ /$conjunction/i
		&& !grep {/$conjunction/i} get_taxonomy_tag_synonyms($lc, 'ingredients', $id))
	{
		# Same value as canonicalize_taxonomy_tag() returns for a name that is not in the taxonomy
		$id = "$lc:$text";
	}
	return $id;
}

# Recognising a name can go through the processing prefixes and suffixes, and the same names come back all the time
# ("huiles et graisses végétales"): remember the answers, up to a limit.
my %known_ingredient_names = ();
my $names_cache_limit = 5000;

# "d'origine végétale (ou animale)" states an origin, not a diet
my $explicit_origin_words = q{\b(?:de origine|d'origine|origine|origin|alkuperä|iz)\s?:?\s?};
my $plant_origin_regexp = qr/${explicit_origin_words}(?:vegetal|végétal)/i;
my $plant_or_animal_origin_regexp = qr/${explicit_origin_words}(?:vegetal|végétal|animal)/i;

sub _split_explicit_ingredient_origin ($ingredient) {
	my ($start, $end);
	while ($ingredient =~ /\b(?:de origine|d'origine|origine|origin|alkuperä|iz)\s?:?\s?\b/ig) {
		($start, $end) = ($-[0], $+[0]);
	}
	return ($ingredient, undef) unless defined $end;
	return (substr($ingredient, 0, $start), substr($ingredient, $end));
}

sub _is_known_ingredient_name ($lc, $name) {
	my $key = "$lc\t$name";
	if (not exists $known_ingredient_names{$key}) {
		%known_ingredient_names = () if scalar(keys %known_ingredient_names) >= $names_cache_limit;
		$known_ingredient_names{$key} = (parse_processing_from_ingredient($lc, $name))[3] ? 1 : 0;
	}
	return $known_ingredient_names{$key};
}

# Regexps matching the fat content of an ingredient, by language, built once by _get_fat_content_regexps()
my %fat_content_regexps = ();

=head2 _get_fat_content_regexps ($ingredients_lc)

Build (once per language) the regexps that match a fat content statement, from the words
in %fat_content_strings (IngredientsStrings.pm).

The fat content can be:
- after the percent: "3,5 % Fett", "à 2 % de matières grasses", "45 % Fett in der Trockenmasse"
- before the percent, for explicit fat content words: "Fettgehalt 3,5 %", "массовая доля жира 9%",
"tuk v sušině 30 %"
- a "48+" cheese grade (fat in dry matter) in some languages

Each regexp has the named captures "min" (minimum word), "max_word" (maximum word), "value", "max" (end of a range)
and "fat" (the whole fat content statement, to check if it is in dry matter).

=head3 Return value

A hash ref with the regexps, or undef if we have no fat content words for the language:
- statement: a whole fat content statement, e.g. the content of the parenthesis of "cream (35% fat)"
- after: an ingredient followed by its fat content, the ingredient name is in the "name" capture
- middle: a fat content in the middle of the name, the name is in the "name" and "end" captures
- before: a fat content followed by the ingredient, e.g. "25% fat milk", the ingredient name is in the "name" capture
- dry_matter_plus: an ingredient followed by a "48+" grade, or undef
- dry_matter: the dry matter words, to check if a statement is about fat in dry matter
- reduced: matches a name that ends with a "reduced" word, or undef

=cut

sub _get_fat_content_regexps ($ingredients_lc) {

	return $fat_content_regexps{$ingredients_lc} if exists $fat_content_regexps{$ingredients_lc};

	my $strings_ref = $fat_content_strings{$ingredients_lc};
	if (not defined $strings_ref) {
		$fat_content_regexps{$ingredients_lc} = undef;
		return;
	}

	my $number = '\d+(?:[.,\N{U+201A}]\d+)?';
	my $min = join('|', grep {defined} ($min_regexp{$ingredients_lc}, $strings_ref->{min}));
	$min = undef if $min eq '';
	my $max = join('|', grep {defined} ($max_regexp{$ingredients_lc}, $strings_ref->{max}));
	my @min_or_max = ();
	push @min_or_max, '(?<min>' . $min . ')' if defined $min;
	push @min_or_max, '(?<max_word>' . $max . ')' if $max ne '';
	my $min_group = @min_or_max ? '(?:(?:' . join('|', @min_or_max) . ')\s*)?' : '';
	# "3.5%", "min. 3.5%", "max. 0.3%", "82.5-85%", Hungarian suffixes: "20%-os"
	my $percent = $min_group . '(?<value>' . $number . ')(?:\s*[-–]\s*(?<max>' . $number . '))?\s*%(?:-\p{L}+)?';
	my $dry_matter = $strings_ref->{dry_matter} // '(?!)';
	my $dry = '(?:\s*[,\/]?\s*(?:' . $dry_matter . '))?';
	my $of = defined $strings_ref->{of} ? '(?:(?:' . $strings_ref->{of} . ')\s*)?' : '';
	my $fat_words = join('|', grep {defined} ($strings_ref->{fat_content}, $strings_ref->{fat}));
	# the fat words must end at a word end, but some of them end with a dot: "m.g."
	my $word_end = '(?![\p{L}\d])';

	my @alternatives = ($percent . '\s*' . $of . '(?:' . $fat_words . ')' . $word_end . $dry);
	if (defined $strings_ref->{fat_content}) {
		unshift @alternatives,
			'(?:' . $strings_ref->{fat_content} . ')' . $word_end . $dry . '\s*[:\-]?\s*' . $percent . $dry;
	}
	# branch reset: the named captures have the same numbers in all alternatives
	my $statement = '(?<fat>(?|' . join('|', @alternatives) . '))';
	my $with = defined $strings_ref->{with} ? '(?:(?:' . $strings_ref->{with} . ')\s+)?' : '';

	$fat_content_regexps{$ingredients_lc} = {
		# the statement can end with the dot of an abbreviation: "(3,6% M.G., origine France)"
		statement => qr/^\s*$with$statement\s*\.?\s*$/i,
		# a space or separator is needed before the fat content: "panna 35% di grassi" is not "pann" + "a 35% di grassi"
		after => qr/^(?<name>.*?[^\s,:\-])(?:\s*[,:\-]\s*|\s+)$with$statement\s*$/i,
		# "Lait à 2,6% de matières grasses pasteurisé": the end of the name is after the fat content
		middle => qr/^(?<name>.*?[^\s,:\-])\s+$with$statement\s+(?<end>\p{L}[\p{L}\s'\-]*)$/i,
		before => qr/^\s*$percent\s*(?:$strings_ref->{fat})\s+(?<name>\p{L}.*)$/i,
		dry_matter_plus => $strings_ref->{dry_matter_plus}
		# greedy .* and \S: a lazy match with a letter in it is quadratic on long texts that end with "+"
		# (_can_have_a_fat_content() checks that the name has letters)
		? qr/^(?<name>.*\S)\s+(?<value>[1-7]\d)\s?\+$/
		: undef,
		dry_matter => qr/(?<![\p{L}\d])(?:$dry_matter)(?![\p{L}\d])/i,
		# "kakaový prášek se sníženým obsahem tuku 10%": the fat content words are part of the name
		# of a reduced fat ingredient, if the name ends with a "reduced" word
		reduced => defined $strings_ref->{reduced} ? qr/(?<![\p{L}\d])(?:$strings_ref->{reduced})$/i : undef,
	};
	return $fat_content_regexps{$ingredients_lc};
}

=head2 _fat_content_fields_from_match ($regexps_ref, $dry_matter)

Turn the named captures of the last successful match of a fat content regexp into ingredient fields.

The fat content is stored in fat_percent, or in fat_in_dry_matter_percent if it is a fat content in dry matter.
A range ("82,5-85%") is stored in the _min and _max fields, a minimum ("min. 3,2%") in the _min field,
a maximum ("max. 0,3%") in the _max field.

=head3 Arguments

$regexps_ref: the fat content regexps of the language, from _get_fat_content_regexps()

$dry_matter: 1 if the fat content is in dry matter even if the match does not say it ("48+" cheese grades)

=head3 Return value

A hash ref with the ingredient fields, e.g. { fat_percent => 3.5 }

=cut

sub _fat_content_fields_from_match ($regexps_ref, $dry_matter) {
	# copy the captures first: any other regexp match resets %+
	my ($min, $max_word, $value, $max, $fat) = ($+{min}, $+{max_word}, $+{value}, $+{max}, $+{fat});

	if ((defined $fat) and ($fat =~ $regexps_ref->{dry_matter})) {
		$dry_matter = 1;
	}
	my $field = ($dry_matter ? 'fat_in_dry_matter_percent' : 'fat_percent');
	# decimal commas (possibly protected as U+201A by the preparsing) -> dots
	$value =~ s/[,\N{U+201A}]/./g;
	$value += 0;
	my %fields = ();
	if (defined $max) {
		$max =~ s/[,\N{U+201A}]/./g;
		$fields{$field . '_min'} = $value;
		$fields{$field . '_max'} = $max + 0;
	}
	elsif ((defined $min) and ($min ne '')) {
		$fields{$field . '_min'} = $value;
	}
	elsif ((defined $max_word) and ($max_word ne '')) {
		$fields{$field . '_max'} = $value;
	}
	else {
		$fields{$field} = $value;
	}
	return \%fields;
}

=head2 _can_have_a_fat_content ($ingredients_lc, $name)

Check that the name before a fat content can be an ingredient: it needs a word of 3 letters or more,
and it must not be a unit. It can end with the percent of the ingredient ("lait 90% à 3,5% de MG"),
but not with 2 percents or with a percent alone. Nutrition tables copied in the ingredients
("465 kcal 23% Fett", "&lt;1% 8% Fett"), or a maximum word that we do not know ("Max 2% fat")
are not ingredients with a fat content.

=head3 Return value

1 if the name can have a fat content, 0 otherwise

=cut

sub _can_have_a_fat_content ($ingredients_lc, $name) {
	return 0 if $name !~ /\p{L}{3}/;
	# the name can end with the percent of the ingredient: "lait 90% à 3,5% de MG"
	# but not with 2 percents, as in nutrition tables: "&lt;1% 8% Fett", or with a percent alone
	my $name_without_percent = $name =~ s/\s+\d+(?:[.,\N{U+201A}]\d+)?\s*%\s*$//r;
	return 0 if $name_without_percent =~ /%\s*$/;
	return 0 if $name_without_percent !~ /\p{L}{3}/;
	# "465 kcal"
	my $name_without_numbers = $name =~ s/[\d.,\s]+/ /gr;
	return 0 if unit_only_string($ingredients_lc, $name_without_numbers);
	return 1;
}

=head2 extract_fat_content_from_ingredient ($ingredients_lc, $ingredient)

Remove the fat content from the text of an ingredient, so that it can be stored as a property
of the ingredient (and so that its percent is not taken as the percent of the ingredient).

e.g. "Vollmilch 3,5 % Fett" -> "Vollmilch", "lait à 2,2 % de matières grasses" -> "lait",
"Speisequark 40 % Fett in der Trockenmasse" -> "Speisequark", "25% fat milk" -> "milk",
"Lait à 2,6% de matières grasses pasteurisé" -> "Lait pasteurisé",
"Gouda 48+" -> "Gouda" (in languages where "48+" is a cheese grade)

=head3 Arguments

$ingredients_lc: language of the ingredient

$ingredient: text of the ingredient

=head3 Return value

A list with the text of the ingredient without its fat content, and a hash ref with the fat content
fields (see _fat_content_fields_from_match()), or undef if there is no fat content.

If the whole text is a fat content statement (e.g. "3,5% Fett"), the returned text is empty.

=cut

sub extract_fat_content_from_ingredient ($ingredients_lc, $ingredient) {

	my $regexps_ref = _get_fat_content_regexps($ingredients_lc);
	return ($ingredient, undef) if not defined $regexps_ref;

	if ($ingredient =~ $regexps_ref->{statement}) {
		return ('', _fat_content_fields_from_match($regexps_ref, 0));
	}
	if ($ingredient =~ $regexps_ref->{after}) {
		my $name = $+{name};
		my $fields_ref = _fat_content_fields_from_match($regexps_ref, 0);
		if (    (not((defined $regexps_ref->{reduced}) and ($name =~ $regexps_ref->{reduced})))
			and (_can_have_a_fat_content($ingredients_lc, $name)))
		{
			return ($name, $fields_ref);
		}
	}
	if ((defined $regexps_ref->{dry_matter_plus}) and ($ingredient =~ $regexps_ref->{dry_matter_plus})) {
		my $name = $+{name};
		my $fields_ref = _fat_content_fields_from_match($regexps_ref, 1);
		return ($name, $fields_ref) if _can_have_a_fat_content($ingredients_lc, $name);
	}
	# "Lait à 2,6% de matières grasses pasteurisé": only if the name without the fat content is a known ingredient
	if ($ingredient =~ $regexps_ref->{middle}) {
		my $name = $+{name} . ' ' . $+{end};
		my $fields_ref = _fat_content_fields_from_match($regexps_ref, 0);
		# the end of the name can be a processing: "lait pasteurisé"
		if (_is_known_ingredient_name($ingredients_lc, $name)) {
			return ($name, $fields_ref);
		}
	}
	# "25% fat milk": only if the name without the fat content is a known ingredient,
	# and the name with the fat word is not ("10% fat reduced cocoa powder" is 10% of fat reduced cocoa powder)
	if ($ingredient =~ $regexps_ref->{before}) {
		my $name = $+{name};
		my $fields_ref = _fat_content_fields_from_match($regexps_ref, 0);
		my $name_with_fat = $ingredient =~ s/^\s*[^%]*%\s*//r;
		if (
			exists_taxonomy_tag("ingredients", canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $name))
			and not exists_taxonomy_tag(
				"ingredients", canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $name_with_fat)
			)
			)
		{
			return ($name, $fields_ref);
		}
	}
	return ($ingredient, undef);
}

# Remove the labels (organic, fair-trade...) from an ingredient name.
# Returns the name without its labels, the list of labels and the last label text found (to name a standalone label).
sub _extract_ingredient_labels ($lc, $ingredient) {
	my @ingredient_labels;
	my $last_label;
	my $label_regexps_ref = $labels_regexps{$lc} // {};
	# Parsing the whole name is costly: decide once whether a dietary word belongs to a known name.
	my $dietary_word_in_known_name;
	# Start with uncomposed labels first, so that "fair-trade organic" yields both labels.
	# Vegan and vegetarian labels are checked last, as their synonyms can be part of the name of the ingredient,
	# e.g. "huile végétale bio" -> "huile végétale" + organic
	my @dietary_labels = grep {/^en:(vegan|vegetarian)$/} @labels;
	my @other_labels = grep {!/^en:(vegan|vegetarian)$/} @labels;
	foreach my $labelid ((reverse @other_labels), (reverse @dietary_labels)) {
		my $regexp = $label_regexps_ref->{$labelid};
		next unless defined $regexp;
		my $is_dietary = $labelid =~ /^en:(?:vegan|vegetarian)$/;
		# Use lookarounds instead of \b, as labels can end with a dot ("g.U.", "D.O.P.")
		while ($ingredient =~ compiled_regexp('(?<!\w)(' . $regexp . ')(?!\w)')) {
			my $label = $1;
			my $before_the_label = $`;
			my $after_the_label = $';
			my $name_to_check = $ingredient;
			if ($is_dietary) {
				# An explicit plant or animal origin is left to the origin step.
				last if $ingredient =~ $plant_or_animal_origin_regexp;
				($name_to_check) = _split_explicit_ingredient_origin($ingredient);
			}
			# Remove stopwords before the label, e.g. "Abricots from sustainable farming" -> "Abricots"
			$before_the_label = remove_stopwords_from_start_or_end_of_string('labels', $lc, $before_the_label);
			# Keep stopwords after the label: "cacao biologique de Madagascar" needs "de".
			my $ingredient_without_label = $before_the_label . ' ' . $after_the_label;
			$ingredient_without_label =~ s/\s+/ /g;
			push @ingredient_labels, $labelid;

			# Some label synonyms (e.g. "végétal" for vegan) can be part of the name of an ingredient,
			# e.g. "charbon végétal" (E153), "extraits végétaux à pouvoir colorant", "huiles végétales".
			# A dietary word stays in a known name, even one that needs a processing removed
			# ("extraits de protéines végétales"). Another label stays only if the name without it is not known.
			if ($is_dietary) {
				$dietary_word_in_known_name //= _is_known_ingredient_name($lc, $name_to_check);
				last if $dietary_word_in_known_name;
			}
			else {
				my $ingredient_is_known = 0;
				canonicalize_taxonomy_tag($lc, 'ingredients', $ingredient, \$ingredient_is_known);
				if ($ingredient_is_known) {
					my $ingredient_without_label_is_known = 0;
					canonicalize_taxonomy_tag($lc, 'ingredients', $ingredient_without_label,
						\$ingredient_without_label_is_known);
					last if not $ingredient_without_label_is_known;
				}
			}

			$last_label = $label;
			$ingredient = $ingredient_without_label;
		}
	}
	$ingredient =~ s/\s+/ /g;
	$ingredient =~ s/^\s+|\s+$//g;
	return ($ingredient, [uniq(@ingredient_labels)], $last_label);
}

# "from milk" -> "milk", "z mleka" -> "mleka", "af mælk" -> "mælk", "contains milk" -> "milk"
# so that an allergen named after a "from" or "contains" word is recognized as an allergen.
sub _remove_from_or_contains_prefix ($lc, $text) {
	# %from and %of entries are plain words surrounded by spaces, e.g. " de la | de | d'"
	# a word ending with an apostrophe is directly followed by the allergen: "d'oeuf", "dall'uovo"
	my %prefix_regexps = ();
	foreach my $words ($from{$lc}, $of{$lc}) {
		next if not defined $words;
		foreach my $word (split(/\|/, $words)) {
			$word =~ s/^\s+|\s+$//g;
			next if $word eq '';
			my $space_after = ($word =~ /'$/) ? '\s*' : '\s+';
			$prefix_regexps{quotemeta($word) . $space_after} = 1;
		}
	}
	# %contains_regexps entries are regexps
	if (defined $contains_regexps{$lc}) {
		$prefix_regexps{'(?:' . $contains_regexps{$lc} . ')\s+'} = 1;
	}
	return $text if not %prefix_regexps;
	my $prefixes_regexp = join('|', sort keys %prefix_regexps);
	$text =~ s/${\compiled_regexp('^\s*(?:' . $prefixes_regexp . ')')}//i;
	return $text;
}

# Returns 1 if an allergen that follows a "from" or "contains" word in parentheses
# says nothing more than its parent ingredient, so that it can be turned into an allergen indication
# instead of a sub-ingredient: "whey powder (from milk)", "lactose (from milk)", "tuorlo (dall'uovo)".
# Only milk and eggs, and only when the parent is already known to be non-vegan:
# - "lecithin (from soy)" or "vegetable oil (from soya)" keep their sub-ingredient,
#   as it tells the ingredients analysis that the parent is vegetarian or palm oil free
# - "lecithin (from egg)" keeps its sub-ingredient, as it tells the analysis that the parent is not vegan
sub _from_allergen_is_redundant_with_parent ($lc, $parent_text, $allergen_text) {
	my $allergen_id = canonicalize_taxonomy_tag($lc, "allergens", $allergen_text);
	if (($allergen_id ne "en:milk") and ($allergen_id ne "en:eggs")) {
		return 0;
	}
	my $parent_id = canonicalize_taxonomy_tag($lc, "ingredients", $parent_text);
	my $parent_vegan = get_inherited_property("ingredients", $parent_id, "vegan:en");
	if ((defined $parent_vegan) and ($parent_vegan eq "no")) {
		return 1;
	}
	return 0;
}

# "huile végétale" -> "huile": the generic name of a plant parent, to compose it with its children.
sub _remove_dietary_words ($lc, $text) {
	foreach my $labelid ('en:vegan', 'en:vegetarian') {
		my $regexp = $labels_regexps{$lc}{$labelid};
		next unless defined $regexp;
		$text =~ s/${\compiled_regexp('\b(' . $regexp . ')\b')}//g;
	}
	$text =~ s/\s+/ /g;
	$text =~ s/^\s+|\s+$//g;
	return $text;
}

=head2 parse_processing_from_ingredient ( $ingredients_lc, $ingredient )

This function extract processing method from one ingredient.
If processing methods are found and remaining ingredient text exists without the processing method,
then, it returns:
	- $processing (concatenate if more than one),
	- $ingredient (without processing) and
	- $ingredient_id (without processing)
If it does not result in known ingredient, then it returns the same but unchanged.

=head3 Arguments

=head4 ingredients_lc

language abbreviation (en for English, for example)

=head4 ingredient

string ("pear", for example)

=head3 Return values

=head4 processings_ref

reference to an array of processings

=head4 ingredient

updated ingredient without processing methods

=head4 ingredient_id

English first element for that ingredient (en:pear, for example)

=head4 ingredient_recognized

0 or 1

=cut

sub parse_processing_from_ingredient ($ingredients_lc, $ingredient) {
	my $ingredient_recognized = 0;
	my @processings = ();
	my $debug_parse_processing_from_ingredient = 0;

	# do not match anything if we don't have a translation for "and"
	my $and = $and{$ingredients_lc} || " will not match ";

	# canonicalize_taxonomy_tag also remove stopwords, etc.
	my $ingredient_id = _canonicalize_ingredient($ingredients_lc, $ingredient);

	# return if ingredient exists as is
	if (exists_taxonomy_tag("ingredients", $ingredient_id)) {
		$ingredient_recognized = 1;
	}
	else {

		init_compiled_ingredients_processing_regexps($ingredients_lc);

		my $found_a_known_ingredient = 0;
		my $new_ingredient = $ingredient;
		my @new_processings = ();
		# if we don't find a known ingredient, we try again with a shorter synonym of the first processing
		# that was removed from inside the ingredient (see get_alternatives_with_shorter_processing_synonyms)
		my @alternatives = ();
		my $trying_alternatives = 0;
		my $removed_a_processing = 1;    # remove prefixes / suffixes one by one
		while ($removed_a_processing) {
			$removed_a_processing = 0;

			# First pass: match all prefixes / suffixes at the start and at the end of the ingredient
			# Second pass: possibly match inside the ingredient (e.g. "soupe déshydratée de légumes" -> "soupe de légumes")
			# Don't mix the two passes in order to avoid removing processings that are part of actual ingredients
			# e.g. "pur jus de fruits" -> we don't want to remove "jus" before "pur", so that we can stop at "jus de fruits"

			foreach my $pass ("start_and_end", "inside") {

				# Skip the second pass if we already matched a processing ($removed_a_processing = 1) or if found a known ingredient ($found_a_known_ingredient = 1)
				if ((not $removed_a_processing) and (not $found_a_known_ingredient)) {

					my $compiled_ingredients_processing_ref = $compiled_ingredients_processing_regexps{$ingredients_lc};

					if ($new_ingredient !~ $compiled_ingredients_processing_ref->{gate}) {
						next;
					}

					foreach my $ingredient_processing_ref (@{$compiled_ingredients_processing_ref->{entries}}) {

						$debug_parse_processing_from_ingredient
							and $log->is_trace()
							and $log->trace("processing - checking processing regexps",
							{new_ingredient => $new_ingredient, regexp => $ingredient_processing_ref->{pattern}});

						# $`, $& and $' are dynamically scoped to the block with the match:
						# consume them before leaving it
						my $matched = 0;
						my ($text_before, $removed_text, $text_after);
						foreach my $regexp (@{$ingredient_processing_ref->{$pass}}) {
							if ($new_ingredient =~ $regexp) {
								($text_before, $removed_text, $text_after) = ($`, $&, $');
								$new_ingredient = $text_before . $text_after;
								$matched = 1;
								last;
							}
						}

						if ($matched) {

							$debug_parse_processing_from_ingredient
								and $log->is_debug()
								and $log->debug(
								"processing - found processing",
								{
									ingredient => $ingredient,
									new_ingredient => $new_ingredient,
									processing => $ingredient_processing_ref->{processing},
									regexp => $ingredient_processing_ref->{pattern}
								}
								);

							$removed_a_processing = 1;

							my $processing = $ingredient_processing_ref->{processing};
							unless (grep {$_ eq $processing} @new_processings) {
								push @new_processings, $processing;
							}

							$new_ingredient = clean_ingredient_after_removing_processing($new_ingredient, $and);

							if (($pass eq "inside") and (not $trying_alternatives) and (not @alternatives)) {
								foreach my $alternative_ingredient (
									get_alternatives_with_shorter_processing_synonyms(
										$compiled_ingredients_processing_ref->{entries},
										$processing, $text_before, $removed_text, $text_after, $and
									)
									)
								{
									push @alternatives,
										{ingredient => $alternative_ingredient, processings => [@new_processings]};
								}
							}

							# Stop if we now have a known ingredient.
							# e.g. "jambon cru en tranches" -> keep "jambon cru".
							my $new_ingredient_id = _canonicalize_ingredient($ingredients_lc, $new_ingredient);

							if (exists_taxonomy_tag("ingredients", $new_ingredient_id)) {
								$debug_parse_processing_from_ingredient
									and $log->is_debug()
									and $log->debug(
									"processing - found existing ingredient, stop matching",
									{
										ingredient => $ingredient,
										new_ingredient => $new_ingredient,
										new_ingredient_id => $new_ingredient_id
									}
									);

								$found_a_known_ingredient = 1;
							}
							else {
								$debug_parse_processing_from_ingredient
									and $log->is_debug()
									and $log->debug(
									"processing - NOT found existing ingredient >$new_ingredient_id<, stop matching");
							}

							last;
						}
					}
				}
			}

			# If we can't remove more processings and did not find a known ingredient,
			# try again from an alternative where a shorter processing synonym was removed
			if ((not $removed_a_processing) and (not $found_a_known_ingredient) and (@alternatives)) {
				my $alternative_ref = shift @alternatives;
				$trying_alternatives = 1;
				$new_ingredient = $alternative_ref->{ingredient};
				@new_processings = @{$alternative_ref->{processings}};
				# continue removing processings from the alternative
				$removed_a_processing = 1;

				$debug_parse_processing_from_ingredient
					and $log->is_debug()
					and $log->debug(
					"processing - trying alternative with a shorter processing synonym",
					{ingredient => $ingredient, new_ingredient => $new_ingredient}
					);

				my $new_ingredient_id = _canonicalize_ingredient($ingredients_lc, $new_ingredient);
				if (exists_taxonomy_tag("ingredients", $new_ingredient_id)) {
					$found_a_known_ingredient = 1;
				}
			}
		}
		if ($found_a_known_ingredient) {

			my $new_ingredient_id = _canonicalize_ingredient($ingredients_lc, $new_ingredient);
			if (exists_taxonomy_tag("ingredients", $new_ingredient_id)) {
				$debug_parse_processing_from_ingredient
					and $log->is_debug()
					and $log->debug(
					"processing - found existing ingredient after removing processing",
					{
						ingredient => $ingredient,
						new_ingredient => $new_ingredient,
						new_ingredient_id => $new_ingredient_id,
						new_processings => \@new_processings,
					}
					);
				$ingredient = $new_ingredient;
				$ingredient_id = $new_ingredient_id;
				$ingredient_recognized = 1;
				@processings = @new_processings;
			}
			else {
				$debug_parse_processing_from_ingredient
					and $log->is_debug()
					and $log->debug(
					"processing - did not find existing ingredient after removing processing",
					{
						ingredient => $ingredient,
						new_ingredient => $new_ingredient,
						new_ingredient_id => $new_ingredient_id,
						new_processinsg => \@new_processings,
					}
					);
			}
		}
	}

	$debug_parse_processing_from_ingredient
		and $log->is_debug()
		and $log->debug(
		"processing - return",
		{
			processings => \@processings,
			ingredient => $ingredient,
			ingredient_id => $ingredient_id,
			ingredient_recognized => $ingredient_recognized
		}
		);

	return (\@processings, $ingredient, $ingredient_id, $ingredient_recognized);
}

=head2 parse_origins_from_text ( product_ref, $text, $ingredients_lc)

This function parses the origins of ingredients field to extract the origins of specific ingredients.
The origins are stored in the specific_ingredients structure of the product.

Note: this function is similar to parse_specific_ingredients_from_text() that operates on ingredients lists.
The difference is that parse_specific_ingredients_from_text() only extracts and recognizes text that is
an extra mention at the end of an ingredient list (e.g. "Origin of strawberries: Spain"),
while parse_origins_from_text() will also recognize text like "Strawberries: Spain".

=head3 Arguments

=head4 product_ref

=head4 text $text

=head4 $ingredients_lc : language for the origins text

In most cases it is the same as $product_ref->{ingredients_lc}, except if there are no ingredients listed,
in which case we can have origins listed in the main language of the product.

=head3 Return values

=head4 specific_ingredients structure

Array of specific ingredients.

=head4

=cut

sub parse_origins_from_text ($product_ref, $text, $ingredients_lc) {

	# The origin field is parsed before the ingredients list, so the regexps may not be built yet
	init_origins_regexps();

	# Normalize single quotes
	$text =~ s/’/'/g;

	# Go through the ingredient lists multiple times
	# as long as we have one match
	my $matched_ingredient = "start";

	while ($matched_ingredient) {

		# Initialize values
		$matched_ingredient = undef;
		my $matched_ingredient_ref = {};
		my $origins;

		# Call match functions to look for different ways to specify origins etc.

		foreach my $match_function_ref (\&match_origin_of_the_ingredient_origin, \&match_ingredient_origin) {
			if ($match_function_ref->($ingredients_lc, \$text, $matched_ingredient_ref)) {

				my $matched_text = $matched_ingredient_ref->{matched_text};
				my $ingredient = $matched_ingredient_ref->{ingredient};
				my $ingredient_id
					= get_taxonomyid($ingredients_lc,
					canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $ingredient));

				# Remove extra spaces
				$ingredient =~ s/\s+$//;
				$matched_text =~ s/^\s+//;

				my $specific_ingredients_ref = {
					id => $ingredient_id,
					ingredient => $ingredient,
					text => $matched_text,
				};

				if (defined $matched_ingredient_ref->{origins}) {
					my $and_or = $and_or{$ingredients_lc};
					$specific_ingredients_ref->{origins} = join(",",
						map {canonicalize_taxonomy_tag($ingredients_lc, "origins", $_)}
							split(/,|$and_or/, $matched_ingredient_ref->{origins}));
				}

				push @{$product_ref->{specific_ingredients}}, $specific_ingredients_ref;

				$matched_ingredient = $ingredient;
				last;
			}
		}
	}

	return $text;
}

=head2 select_ingredients_lc ($product_ref)

Select, set and return the `ingredients_lc` field in $product_ref.

This is the language that will be used to parse ingredients. We first check that ingredients_text_{lang}
exists and is non-empty for the product main language (`lc`), and return it if it does.
Otherwise we look for non-empty ingredients_text_{lang} fields, preferring the language whose selected
ingredients image was uploaded most recently. Equal or missing upload timestamps use alphabetical order.

If we find a language with non empty ingredients in ingredients_text_{lang}:
- we copy the value to the `ingredients_text` field in the product
- we set the `ingredients_lc` field in the product and return it,
otherwise we unset it.

=head3 Arguments

=head4 $product_ref

=head3 Return values

=head4 ingredients_lc

Language code for ingredients parsing.

=cut

sub select_ingredients_lc ($product_ref) {
	# Get all languages that have ingredients_text_{lang} defined, capture the language code
	# Note: we don't use language_codes here, as it might not have been computed if we are called from a service
	# with minimal product data
	my @ingredients_text_fields = grep {/^ingredients_text_(\w\w)$/} (keys %$product_ref);

	# Use the source image upload time, not the selection revision: selecting an old photo again
	# should not make its ingredients take priority over a more recently uploaded photo.
	my %ingredients_image_uploaded_t;
	foreach my $field (@ingredients_text_fields) {
		my $imgid = deep_get($product_ref, 'images', 'selected', 'ingredients', substr($field, -2), 'imgid');
		my $uploaded_t = defined $imgid ? deep_get($product_ref, 'images', 'uploaded', $imgid, 'uploaded_t') : undef;
		$ingredients_image_uploaded_t{$field} = $uploaded_t // 0;
	}
	@ingredients_text_fields
		= sort {$ingredients_image_uploaded_t{$b} <=> $ingredients_image_uploaded_t{$a} || $a cmp $b}
		@ingredients_text_fields;

	# Put the main language first
	if (defined $product_ref->{lc}) {    # Should always be defined, except in old unit tests
		unshift @ingredients_text_fields, "ingredients_text_" . $product_ref->{lc};
	}

	$log->debug("select_ingredients_lc - ingredients_text_fields",
		{ingredients_text_fields => \@ingredients_text_fields})
		if $log->is_debug();

	foreach my $ingredient_text_field (@ingredients_text_fields) {
		if (    (defined $product_ref->{$ingredient_text_field})
			and ($product_ref->{$ingredient_text_field} ne ""))
		{
			$product_ref->{ingredients_text} = $product_ref->{$ingredient_text_field};
			my $language = substr($ingredient_text_field, -2);
			$product_ref->{ingredients_lc} = $language;
			return $language;
		}
	}

	# If we have ingredients_text set (but no ingredients_text_{lang}), we use the main language of the product
	# This might happen with very old revisions before we had language specific fields
	# or in unit test cases
	if (    (defined $product_ref->{ingredients_text})
		and ($product_ref->{ingredients_text} ne "")
		and (defined $product_ref->{lc}))
	{
		$product_ref->{ingredients_lc} = $product_ref->{lc};
		return $product_ref->{lc};
	}
	delete $product_ref->{ingredients_lc};
	return;
}

=head2 get_or_select_ingredients_lc ($product_ref)

Return the ingredients_lc field if already set, otherwise call select_ingredients_lc() to select it.

This function is used in ingredients related services, to ensure that the ingredients_lc field is set.

=cut

sub get_or_select_ingredients_lc ($product_ref) {
	return $product_ref->{ingredients_lc} || select_ingredients_lc($product_ref);
}

=head2 get_ingredient_percent_or_quantity_and_normalized_quantity($ingredient_id, $percent_or_quantity_value, $percent_or_quantity_unit)

Used to assign percent or quantity for strings parsed with $percent_or_quantity_regexp.

=head3 Arguments

=head3 ingredient_id Canonical id of the ingredient in the ingredients taxonomy. Needed to get density for liquids.

=head4 percent_or_quantity_value

=head4 percent_or_quantity_unit

=head3 Return values

If the percent_or_quantity_unit is %, we return a defined value for percent, otherwise we return quantity and quantity_g

=head4 percent

=head4 quantity

If the unit is not %, quantity is a concatenation of the quantity value and unit

=head4 quantity_g

Normalized quantity in grams. For liquids, this is derived from quantity_ml.
We default to a density of 1g per ml unless the ingredient has the density_g_per_ml:en: property defined.

=head4 quantity_ml

Normalized quantity in ml.

=head3 Example

$ingredient = "100% cocoa";	# or "milk 10cl"

if ($ingredient =~ compiled_regexp('\s' . $percent_or_quantity_regexp . '$')) {
	$percent_or_quantity_value = $1;
	$percent_or_quantity_unit = $2;

	my ($percent, $quantity, $quantity_g, $quantity_ml)
		= get_ingredient_percent_or_quantity_and_normalized_quantity($percent_or_quantity_value, $percent_or_quantity_unit);

=cut

sub get_ingredient_percent_or_quantity_and_normalized_quantity ($ingredient_id, $percent_or_quantity_value,
	$percent_or_quantity_unit, $size = undef)
{

	my ($percent, $quantity, $quantity_g, $quantity_ml);

	# Normalize protected solidus (U+2044) and fullwidth solidus back to '/'
	# and drop whitespace around slashes only (e.g. "mg / kg" -> "mg/kg").
	# Do not strip spaces inside multi-word units such as "fl oz".
	$percent_or_quantity_unit =~ s/[\N{U+2044}\N{U+FF0F}]/\//g;
	$percent_or_quantity_unit =~ s/\s*\/\s*/\//g;

	# Fold the Greek mu and ASCII spellings of the microgram symbol onto the
	# micro sign spelling that the units taxonomy carries as its symbol:
	# only that one has a conversion to g.
	$percent_or_quantity_unit =~ s/^(?i:\N{U+03BC}g|ug)$/µg/;

	# Normalize decimal separators in the numeric value (plain comma and U+201A lower comma
	# used to protect decimals from list splitting) to a dot for storage / math.
	$percent_or_quantity_value =~ s/[\N{U+201A},]/./g;

	# % unit
	if ($percent_or_quantity_unit =~ /\%/) {
		$percent = $percent_or_quantity_value;
	}
	# Empty unit
	elsif ($percent_or_quantity_unit eq "") {
		$quantity = $percent_or_quantity_value;
		# Check if the ingredient has properties like:
		# average_weight_per_unit:en: 70
		# average_weight_per_unit_large:en: 100
		# average_weight_per_unit_small:en: 50

		my $average_weight_per_unit;
		my $size_conversion_factor = 1;

		# First check exact match for the size if we have one
		if (defined $size) {
			my $size_id = $size;
			$size_id =~ s/^en://;
			$size_id =~ s/-/_/g;
			$average_weight_per_unit
				= get_inherited_property("ingredients", $ingredient_id, "average_weight_per_unit_${size_id}:en");
		}
		# Otherwise check for a generic average_weight_per_unit property
		if (not defined $average_weight_per_unit) {
			$average_weight_per_unit
				= get_inherited_property("ingredients", $ingredient_id, "average_weight_per_unit:en");

			if (defined $average_weight_per_unit) {
				# Check if we have a size and a conversion_factor:en property for it in the sizes taxonomy
				$size_conversion_factor
					= (defined $size)
					? get_inherited_property("sizes", $size, "conversion_factor:en") || 1
					: 1;
			}
		}

		if (defined $average_weight_per_unit) {
			$quantity_g = $quantity * $average_weight_per_unit * $size_conversion_factor;
		}
	}
	# Other units
	else {
		$quantity = $percent_or_quantity_value . " " . $percent_or_quantity_unit;
		# Concentrations (mg/kg) and activity units (IU, UFC) have a standard_unit
		# that is neither g nor ml, so they keep quantity and do not get quantity_g.
		my $standard_unit = get_standard_unit($percent_or_quantity_unit);
		if (defined $standard_unit) {
			my $normalized_quantity = normalize_quantity($quantity);
			if ($standard_unit eq 'g') {
				$quantity_g = $normalized_quantity;
			}
			elsif ($standard_unit eq 'ml') {
				$quantity_ml = $normalized_quantity;
				# Check if the ingredient or its parent have the density_g_per_ml:en property
				my $ingredient_density
					= get_inherited_property("ingredients", $ingredient_id, "density_g_per_ml:en") || 1;
				$quantity_g = $quantity_ml * $ingredient_density;
			}
		}
	}

	return ($percent, $quantity, $quantity_g, $quantity_ml);
}

=head2 parse_ingredients_text_service ( $product_ref, $updated_product_fields_ref, $errors_ref )

Parse the ingredients_text field to extract individual ingredients.

This function is a product service that can be run through ProductOpener::ApiProductServices

=head3 Arguments

=head4 $product_ref

product object reference

=head4 $updated_product_fields_ref

reference to a hash of product fields that have been created or updated

=head4 $errors_ref

reference to an array of error messages

=cut

sub _calculate_recognition_rate ($ingredients_ref) {

	return 0 if not defined $ingredients_ref or scalar(@$ingredients_ref) == 0;

	my $recognized = 0;
	foreach my $ingredient (@$ingredients_ref) {
		$recognized++ if $ingredient->{is_in_taxonomy};
	}

	return $recognized / scalar(@$ingredients_ref);
}

sub _matches_declared_ingredient_name ($ingredients_lc, $text, $ingredient_id) {
	my $name = $translations_to{ingredients}{$ingredient_id}{$ingredients_lc};
	return 0 unless defined $name;
	my $lc_tagid = get_string_id_for_lang($ingredients_lc, $name);
	my $of = $of{$ingredients_lc};
	# Use source synonyms, without the compiler's generated stopword variants.
	# Only grammatical "of" connectors and plural endings may be omitted here.
	my @keys = map {
		my $source = $_;
		$source =~ s/$of/ /ig if defined $of;
		ProductOpener::Tags::remove_plurals($ingredients_lc, get_string_id_for_lang($ingredients_lc, $source));
	} ($text, @{$synonyms_for{ingredients}{$ingredients_lc}{$lc_tagid} // []});
	my $key = shift @keys;
	return scalar grep {$_ eq $key} @keys;
}

sub parse_ingredients_text_service ($product_ref, $updated_product_fields_ref, $errors_ref) {

	my $debug_ingredients = 0;

	delete $product_ref->{ingredients};

	# indicate that the service is creating the "ingredients" structure
	$updated_product_fields_ref->{ingredients} = 1;

	# Run select_ingredients_lc() to set the ingredients_lc field in the product
	my $ingredients_lc = select_ingredients_lc($product_ref);

	if (   (not defined $product_ref->{ingredients_text})
		or ($product_ref->{ingredients_text} eq "")
		or (not defined $ingredients_lc))
	{
		$log->debug(
			"parse_ingredients_text_service - missing ingredients_text or ingredients_lc",
			{ingredients_text => $product_ref->{ingredients_text}, ingredients_lc => $ingredients_lc}
		) if $log->is_debug();
		if ((not defined $product_ref->{ingredients_text}) or ($product_ref->{ingredients_text} eq "")) {

			push @{$errors_ref},
				{
				message => {id => "missing_field"},
				field => {
					id => "ingredients_text",
					impact => {id => "skipped_service"},
					service => {id => "parse_ingredients_text"}
				}
				};
		}
		if (not defined $ingredients_lc) {
			push @{$errors_ref},
				{
				message => {id => "missing_field"},
				field => {
					id => "ingredients_lc",
					impact => {id => "skipped_service"},
					service => {id => "parse_ingredients_text"}
				}
				};
		}

		return;
	}

	my $text = $product_ref->{ingredients_text};

	# If the original text contains newlines, we may need to try parsing with newlines as separators
	my $has_newlines = ($product_ref->{ingredients_text} =~ /[\r\n]/);
	my $original_ingredients_text;
	my $original_ingredients_text_lc;
	# Make a deep copy of the original specific_ingredients structure, so that we can reset it if we need to reparse with newlines as separators
	my $original_specific_ingredients_ref;
	if ($has_newlines) {
		$original_ingredients_text = $product_ref->{ingredients_text};
		$original_ingredients_text_lc = $product_ref->{"ingredients_text_" . $ingredients_lc};
		$original_specific_ingredients_ref
			= (defined $product_ref->{specific_ingredients}) ? dclone($product_ref->{specific_ingredients}) : undef;
	}

	$text = preparse_ingredients_text($ingredients_lc, $text);

	# Remove allergens and traces that have been preparsed
	# jus de pomme, eau, sucre. Traces possibles de c\x{e9}leri, moutarde et gluten.",
	# -> jus de pomme, eau, sucre. Traces éventuelles : céleri, Traces éventuelles : moutarde, Traces éventuelles : gluten.

	my $traces = $Lang{traces}{$ingredients_lc};
	my $allergens = $Lang{allergens}{$ingredients_lc};
	if (defined $traces and defined $allergens) {
		# Languages with a "contains" suffix: the allergens cannot always be found in the original text
		# by detect_allergens_from_text, so save them before they are removed
		if (defined $contains_suffix_regexps{$ingredients_lc}) {
			while ($text =~ /\b$allergens\s?:\s?([^,\.]+)/ig) {
				my $tagid = canonicalize_taxonomy_tag($ingredients_lc, "allergens", $1);
				if (($tagid ne "en:none") and (exists_taxonomy_tag("allergens", $tagid))) {
					$product_ref->{"allergens_from_ingredients"} .= $tagid . ", ";
				}
			}
		}
		$text =~ s/\b($traces|$allergens)\s?:\s?([^,\.]+)//ig;
		# remove the parenthesis if nothing else was in it: salt (milk, soy contains)
		$text =~ s/\s*\([\s,.]*\)//g if (defined $contains_suffix_regexps{$ingredients_lc});
	}
	else {
		$log->warn("No translation for traces or allergens", {ingredients_lc => $ingredients_lc}) if $log->is_warn();
	}

	# unify newline feeds to \n
	$text =~ s/\r\n/\n/g;
	$text =~ s/\R/\n/g;

	# remove ending . and ending whitespaces
	$text =~ s/(\s|\.)+$//;

	# initialize the structure to store the parsed ingredients and specific ingredients
	$product_ref->{ingredients} = [];

	# farine (12%), chocolat (beurre de cacao (15%), sucre [10%], protéines de lait, oeuf 1%) - émulsifiants : E463, E432 et E472 - correcteurs d'acidité : E322/E333 E474-E475, acidifiant (acide citrique, acide phosphorique) - sel : 1% ...

	# assume commas between numbers are part of the name
	# e.g. en:2-Bromo-2-Nitropropane-1,3-Diol, Bronopol
	# replace by a lower comma ‚

	$text =~ s/(\d),(\d)/$1‚$2/g;

	# Protect mg/kg, IU/kg, UFC/g, … so '/' is not treated as an ingredient separator
	# (issue #6132). Additive lists like E322/E333 are left untouched.
	$text = protect_compound_unit_slashes($text);

	# Now that the solidus of compound units is protected, the accidental '/'
	# splits that used to separate e.g. "L-carnitine 450 mg/kg sulfate de
	# glucosamine" are gone: restore list boundaries around compound-unit
	# quantities glued between two words, so quantities can be extracted and
	# the following ingredient can be matched (#6132 follow-up).
	$text = isolate_compound_unit_quantities($ingredients_lc, $text);

	my $and = $and{$ingredients_lc} || " and ";

	my $per = $per{$ingredients_lc} || ' per ';
	my $of_finished_product = $of_finished_product{$ingredients_lc} || '';
	my $per_100g_regexp = "(${per}|\/)${one_hundred_grams_or_ml}(?:$of_finished_product)?";

	my $percent_or_quantity_regexp = $percent_or_quantity_regexps{$ingredients_lc};

	my $current_parser_additive_class = undef;

	# Extract phrases related to specific ingredients at the end of the ingredients list
	$text = parse_specific_ingredients_from_text($product_ref, $text, $percent_or_quantity_regexp, $per_100g_regexp);

=head2 analyze_ingredient_function($analyze_ingredients_self, $ingredients_ref, $parent_ref, $level, $s)

This function is used to analyze the ingredients text and extract individual ingredients.
It identifies one ingredient at a time, and calls itself recursively to identify other ingredients and sub ingredients

=head3 Arguments

=head4 $analyze_ingredients_self

Reference to itself in order to call itself recursively

=head4 $ingredients_ref

Reference to an array of ingredients that will be filled with the extracted ingredients

=head4 $parent_ref

Reference to the parent ingredient (if any)

=head4 $level

Level of depth of sub ingredients

=head4 $s

Text to analyze

=cut

	# original text of names looked up with a roman numeral: "Sulfate de cuivreII" -> "Sulfate de cuivre (II)"
	my %numeral_text = ();
	# such a name stops before "and" or a quantity: "Azotan(III) potasu i sól"
	my $numeral_name_end = qr/$and|\s$percent_or_quantity_regexp/i;

	my $analyze_ingredients_function = sub ($analyze_ingredients_self, $ingredients_ref, $parent_ref, $level, $s) {

		# print STDERR "analyze_ingredients level $level: $s\n";

		my $last_separator = undef;    # default separator to find the end of "acidifiants : E330 - E472"

		my $after = '';
		my $before = '';
		my $between = '';
		my $between_level = $level;
		my $percent_or_quantity_value = undef;
		my $percent_or_quantity_unit = undef;
		# fat content fields of the ingredient (fat_percent etc.), see extract_fat_content_from_ingredient()
		my $fat_content_ref = undef;
		my $origin = undef;
		my $labels = undef;
		my $vegan = undef;
		my $vegetarian = undef;
		my $size = undef;
		my @processings = ();
		my $previous_parser_additive_class;
		my $started_additive_class_scope = 0;

		$debug_ingredients and $log->debug("analyze_ingredients_function", {string => $s}) if $log->is_debug();
		# find the first separator or ( or [ or : etc.
		if ($s =~ $separators) {

			$before = $`;
			my $sep = $1;
			$after = $';

			$debug_ingredients
				and $log->debug("found the first separator",
				{string => $s, before => $before, sep => $sep, after => $after})
				if $log->is_debug();

			# If the first separator is a column : or a start of parenthesis etc. we may have sub ingredients

			if ($sep =~ /(:|\[|\{|\(|\N{U+FF08})/i) {

				# Single separators like commas and dashes
				my $match = '.*?';    # non greedy match
				my $ending = $last_separator;
				if (not defined $ending) {
					$ending = "$commas|;|:|( $dashes )";
				}
				$ending .= '|$';

				# For parenthesis etc. we will try to find the corresponding ending parenthesis
				if ($sep eq '(') {
					$ending = '\)';
					# Match can include groups with embedded parenthesis
					$match = '([^\(\)]|(\([^\(\)]+\)))*';
				}
				elsif ($sep eq '[') {
					$ending = '\]';
				}
				elsif ($sep eq '{') {
					$ending = '\}';
				}
				# brackets type used in some countries (Japan) "（" and "）"
				elsif ($sep =~ '\N{U+FF08}') {
					$ending = '\N{U+FF09}';
				}

				$ending = '(' . $ending . ')';

				$debug_ingredients and $log->debug("try to match until the ending separator",
					{sep => $sep, ending => $ending, after => $after})
					if $log->is_debug();

				# try to match until the ending separator
				if ($after =~ /^($match)$ending/i) {

					# We have found sub-ingredients
					$between = $1;
					$after = $';

					# Remove dot at the end
					# e.g. (Contains milk.) -> Contains milk.
					$between =~ s/(\s|\.)+$//;

					# A processing or the end of the name of the ingredient can be after the closing parenthesis
					# e.g. "cacao maigre (11 % de beurre de cacao) en poudre (50%)", "cacahuètes (arachides) grillées*",
					# "oignons (France) émincés 5%", "farine (blé) complète"
					if (($sep eq '(') and ($before =~ /\S/) and ($between !~ /^\s*($roman_numerals)\s*$/i)) {
						my $tail = ($after =~ $separators) ? $` : $after;
						my $words = $tail;
						$words =~ s/^\s+//;
						$words =~ s/(\s|$symbols_regexp|')+$//;
						my $percent_or_quantity;
						if ($words =~ /^(.*?)\s+($percent_or_quantity_regexp)$/) {
							$words = $1;
							$percent_or_quantity = $2;
							$words =~ s/(\s|$symbols_regexp|')+$//;
						}
						# labels at the end, from symbols like * replaced by preparse_ingredients_text()
						# e.g. "cacahuètes (arachides) grillées*" -> "grillées Bio"
						my $words_labels = '';
						if (defined $labels_regexps{$ingredients_lc}) {
							foreach my $labelid (@labels) {
								my $regexp = $labels_regexps{$ingredients_lc}{$labelid};
								if ((defined $regexp) and ($words =~ compiled_regexp('^(.*?)\s*\b(' . $regexp . ')$')))
								{
									$words = $1;
									$words_labels = " $2" . $words_labels;
								}
							}
						}
						my $before_without_spaces = $before =~ s/\s+$//r;
						if (
							(($words eq '') and ($words_labels ne ''))
							or (
								($words =~ /^[[:alpha:]]/)
								and (
									(
										scalar check_if_text_is_a_taxonomy_tags_enumeration(
											$ingredients_lc, "ingredients_processing", $words
										)
									)
									or exists_taxonomy_entry(
										$ingredients_lc, "ingredients", $before_without_spaces . " " . $words
									)
								)
							)
							)
						{
							$debug_ingredients and $log->debug(
								"processing or end of name after the closing parenthesis",
								{before => $before, words => $words, after => $after}
							) if $log->is_debug();
							$before = $before_without_spaces . ($words ne '' ? " " . $words : '') . $words_labels;
							$after = substr($after, length($tail));
							# the percent after the processing applies to the ingredient: "émincés 5%", "en poudre (50%)"
							if (defined $percent_or_quantity) {
								$percent_or_quantity =~ /^$percent_or_quantity_regexp$/;
								$percent_or_quantity_value = convert_text_value_to_number($ingredients_lc, $1);
								$percent_or_quantity_unit = $2;
							}
							elsif ($after =~ /^\s*\(\s*$percent_or_quantity_regexp\s*\)/) {
								$percent_or_quantity_value = convert_text_value_to_number($ingredients_lc, $1);
								$percent_or_quantity_unit = $2;
								$after = $';
							}
						}
					}

					# a lone roman numeral is an oxidation state or a variant, not a sub-ingredient:
					# "sulfate de cuivre (II)", "Azotan(III) potasu", "1b306(i)".
					# Look the name up with its numeral, never without it: "Azotan potasu" is E252, not E249.
					if (($sep eq '(') and ($before =~ /\S/) and ($between =~ /^\s*($roman_numerals)\s*$/i)) {
						my $numeral = $1;
						(my $original = "$before($numeral)") =~ s/^\s+//;
						$before =~ s/^\s+|\s+$//g;
						my $tail = ($after =~ $separators) ? $` : $after;
						$tail = '' if $tail !~ /^\s*[[:alpha:]]/;
						# the name can end with processing words: "copper (II) sulfate powder"
						my $is_known = sub ($name) {
							(parse_processing_from_ingredient($ingredients_lc, $name))[3];
						};
						my ($name, $prefix, $rest)
							= find_name_with_roman_numeral($before, $numeral, $tail, $numeral_name_end, $is_known);
						if (defined $name) {
							$numeral_text{$prefix} = $original;
							$before = $name;
							# the rest of the tail ("i sól", "0,1%") stays with the name, for the "and" split and the
							# percent parsing below; an unknown tail ("pentahydraté") is parsed on its own
							if ($rest ne '') {
								$before .= substr($tail, length($rest));
								$after = substr($after, length($tail));
							}
						}
						$between = '';
					}

					# a lone unit in parenthesis is a dosage context, not a sub-ingredient:
					# "Additifs nutritionnels (/kg)" must not create a "kg" sub-ingredient.
					# unit_only_string matches the whole string, so it is checked before the
					# solidus of "/kg" is treated as an ingredient separator
					if (($between ne '') and (unit_only_string($ingredients_lc, $between))) {
						$between = '';
					}

					# a fat content in parenthesis is a property of the ingredient, not a sub-ingredient:
					# "crème (35% MG)", "Milch (Fettgehalt 3,5 %)", "lait (3,6 % MG, origine France)"
					# The whole content is tried first, as it can contain a separator: "(zsírtartalom a szárazanyagban: 45%)"
					if (    ($sep eq '(')
						and ($between ne '')
						and (_can_have_a_fat_content($ingredients_lc, $before =~ s/^\s+|\s+$//gr)))
					{
						my @parts = ($between);
						if ($between =~ $separators) {
							push @parts, $`;
						}
						foreach my $part (@parts) {
							my ($rest, $fields_ref) = extract_fat_content_from_ingredient($ingredients_lc, $part);
							next if not((defined $fields_ref) and ($rest eq ''));
							# "fromage frais (0 % de matière grasse)" is a taxonomy entry with the fat content
							# in its name: the parent and its fat content are combined later as for other children
							last
								if (($part eq $between)
								and _is_known_ingredient_name($ingredients_lc, ($before =~ s/\s+$//r) . ' ' . $part));
							$fat_content_ref = $fields_ref;
							$between = substr($between, length($part));
							$between =~ s/^$separators//;
							$between =~ s/^\s+//;
							$debug_ingredients and $log->debug("fat content in parenthesis",
								{fat_content => $fat_content_ref, between => $between})
								if $log->is_debug();
							last;
						}
					}

					$debug_ingredients and $log->debug("parse_ingredients_text - sub-ingredients found: $between")
						if $log->is_debug();

					# percent followed by a separator, assume the percent applies to the parent (e.g. tomatoes)
					# tomatoes (64%, origin: Spain)
					# tomatoes (145g per 100g of finished product)
					if (($between =~ $separators) and ($` =~ compiled_regexp('^' . $percent_or_quantity_regexp . '$')))
					{
						$percent_or_quantity_value = $1;
						$percent_or_quantity_unit = $2;
						$percent_or_quantity_value
							= convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);
						# remove what is before the first separator
						$between =~ s/(.*?)$separators//;
						$debug_ingredients
							and $log->debug(
							"separator found after percent",
							{
								between => $between,
								percent_or_quantity_value => $percent_or_quantity_value,
								percent_or_quantity_unit => $percent_or_quantity_unit
							}
							) if $log->is_debug();
					}

					# sel marin (France, Italie)
					# -> if we have origins, put "origins:" before
					if ((($between =~ /$separators|$and/) and (exists_taxonomy_entry($ingredients_lc, "origins", $`)))
						or ($between =~ /産|製造/))
					{
						# prepend "origins:" in the beginning of the text, that will be reused below
						$between = "origins:" . $between;
					}

					# allergens or traces
					# single allergen in parenthesis, for example: Krupica od durum pšenice (gluten) -> durum wheat semolina (gluten)
					# more than a single allergen is handled just after
					# in Japanese, 豚肉を含む (contains (を含む) pork (豚肉))
					# 一部に卵・小麦・乳成分・大豆を含む (contains (を含む) parts of (一部に), eggs, wheat, milk, soybeans (卵・小麦・乳成分・大豆)
					# 香料(乳由来) (Spices (from milk origin))
					# The allergen may follow a "from" or "contains" word:
					# whey powder (from milk), serwatka w proszku (z mleka), lactose (contains milk)
					my $allergen_text = _remove_from_or_contains_prefix($ingredients_lc, $between);
					# Keep the sub-ingredient if it tells more than the parent ingredient:
					# lecithin (from soy) is a soy lecithin, which is vegetarian, while lecithin is maybe vegetarian
					if (    ($allergen_text ne $between)
						and (not _from_allergen_is_redundant_with_parent($ingredients_lc, $before, $allergen_text)))
					{
						$allergen_text = $between;
					}
					my $cano = canonicalize_taxonomy_tag($ingredients_lc, "allergens", $allergen_text);
					$log->debug("parse_ingredients_text - BEFORE $cano.")
						if $log->is_debug();
					$log->debug("parse_ingredients_text - BEFORE2 $ingredients_lc:$between.")
						if $log->is_debug();
					if (
						(
							# only one sub-ingredient
							($allergen_text !~ /$separators|$and/)
							and (
								(
									# The ingredient in parenthesis is in the allergens taxonomy
									exists_taxonomy_entry($ingredients_lc, "allergens", $allergen_text)
									# The ingredient in parenthesis is the actual allergen, not an ingredient that contains the allergen
									# e.g. in the allergens taxonomy, "cheese" and "parmigiano" are synonyms of "en:milk"
									# because they contain the allergen milk
									# but we don't want to turn "cheese (parmigiano)" to "cheese".
									# The regexp below only contain the main allergen names, not ingredients that contain that allergen
									and (canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $allergen_text)
										=~ /^en:(celery|crustacean|egg|fish|gluten|lactose|lupin-bean|lupin|milk|mollusc|mustard|nut|peanut|sesame|sesame-seeds|soy|soya|sulfite|e220)$/
									)
									# Also check that the parent ingredient is not just a label
									# so that we don't transform "MSC (fish)" to just "MSC" with a fish allergen.
									and (not exists_taxonomy_entry($ingredients_lc, "labels", $before))
								)
							)
						)
						or ($between =~ /を含む|由来/)
						)
					{
						# prepend ">allergens<:" in the beginning of the text, that will be reused below
						# avoid "allergens:" to avoid false positive (for example, "salt, egg, spice.
						#   allergen advice: for allergens including cereals containing gluten, see ingredients
						#   in bold. May contain traces of nuts.")
						$between = ">allergens<:" . $allergen_text;

						$log->debug(
							"parse_ingredients_text - sub-ingredients: single allergen or keyword for allergen.")
							if $log->is_debug();
					}

					# # allergens or traces
					# # 香料(小麦, 大豆) -> Flavoring (wheat, soybean)
					# # 1- first occurence is allergen
					# if (
					# 	($between =~ /$separators|$and/)
					# 	and (
					# 		exists_taxonomy_tag(
					# 			"allergens", canonicalize_taxonomy_tag($ingredients_lc, "allergens", $`)
					# 		)
					# 	)
					# 	)
					# {
					# 	$log->debug("parse_ingredients_text - sub-ingredients: first word is an allergen.")
					# 		if $log->is_debug();

					# 	# 2- all elements should be allergens
					# 	# to avoid false positive. Because allergen can be ingredient (eggs, for example)
					# 	my @between_to_array = split /$separators|$and/, $between;
					# 	my $all_allergens = 1;
					# 	my $exist_allergen_bool;
					# 	foreach my $between_element (@between_to_array) {
					# 		$exist_allergen_bool = exists_taxonomy_tag("allergens",
					# 			canonicalize_taxonomy_tag($ingredients_lc, "allergens", $`));
					# 		if (defined $exist_allergen_bool && !$exist_allergen_bool) {
					# 			$all_allergens = 0;

					# 			$log->debug(
					# 				"parse_ingredients_text - sub-ingredients: further words are not all allergens or are not known."
					# 			) if $log->is_debug();
					# 		}
					# 	}
					# 	if ($all_allergens == 1) {
					# 		# prepend "allergens:" in the beginning of the text, that will be reused below
					# 		$between = "allergens:" . $between;

					# 		$log->debug(
					# 			"parse_ingredients_text - sub-ingredients: further words are allergens as well.")
					# 			if $log->is_debug();
					# 	}

					# }

					$debug_ingredients and $log->debug(
						"initial processing of percent and origins",
						{
							between => $between,
							after => $after,
							percent_or_quantity_value => $percent_or_quantity_value,
							percent_or_quantity_unit => $percent_or_quantity_unit
						}
					) if $log->is_debug();

					# Check if $between is a processing or an enumeration of processings
					# e.g. "dried", "dried, rehydrated and fried"
					my @between_processings
						= check_if_text_is_a_taxonomy_tags_enumeration($ingredients_lc, "ingredients_processing",
						$between);

					if (scalar @between_processings > 0) {
						push @processings, @between_processings;
						$debug_ingredients and $log->debug("between is a processing enumeration",
							{between => $between, processings => \@processings})
							if $log->is_debug();
						$between = '';
					}

					if (
						($between =~ $separators)
						and ($`
							!~ /\s*(origin|origins|origine|origem(?!\s+(?:protegida|controlada))|alkuperä|ursprung)\s*/i
						)
						and ($` !~ /\s*(allergens)\s*/i)
						and ($between !~ compiled_regexp('^' . $percent_or_quantity_regexp . '$'))
						)
					{
						$between_level = $level + 1;
						$log->debug(
							"parse_ingredients_text - sub-ingredients: between contains a separator and is not origin nor allergen nor has percent",
							{between => $between}
						) if $log->is_debug();
					}
					else {
						# no separator found : 34% ? or single ingredient
						$log->debug(
							"parse_ingredients_text - sub-ingredients: between does not contain a separator or is origin or allergen or has percent",
							{between => $between}
						) if $log->is_debug();

						if (
							$between =~ compiled_regexp(
									  '^'
									. $percent_or_quantity_with_symbols_regexps{$ingredients_lc} . '(?:'
									. $per_100g_regexp . ')?$'
							)
							)
						{

							$percent_or_quantity_value = $1;
							$percent_or_quantity_unit = $2;
							$percent_or_quantity_value
								= convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);
							$log->debug(
								"parse_ingredients_text - sub-ingredients: between is a percent",
								{
									between => $between,
									percent_or_quantity_value => $percent_or_quantity_value,
									percent_or_quantity_unit => $percent_or_quantity_unit
								}
							) if $log->is_debug();
							$between = '';
						}
						else {
							# label? (organic)
							# origin? (origine : France)
							# allergens? (豚肉を含む) - (contains (を含む) pork (豚肉)) - in Japanese allergens are not separated from the ingredients list
							$log->debug("parse_ingredients_text - sub-ingredients: label? origin? allergen? ($between)")
								if $log->is_debug();

							# try to remove the origin and store it as property
							if ($between
								=~ /\s*(?:de origine|d'origine|origine|origin|origins|alkuperä|ursprung|oorsprong|pa[ií]s de origem|origem(?!\s+(?:protegida|controlada)))\s?:?\s?\b(.*)$/i
								)
							{
								$log->debug("parse_ingredients_text - sub-ingredients: contains origin in $between")
									if $log->is_debug();

								$between = '';
								# rm first occurence (origin:)
								my $origin_string = $1;

								# rm additional parenthesis and its content that are sub-ingredient of origing (not parsed for now)
								# example: "トマト (輸入又は国産 (未満 5%))"" (i.e., "Tomatoes (imported or domestically produced (less than 5%)))"")
								$origin_string =~ s/\s*\([^)]*\)//g;

								if ($ingredients_lc eq 'ja') {
									# rm all occurences at the end of words (ブラジル産、エチオピア産)
									$origin_string =~ s/(産|製造)//g;
									# remove "and more" その他
									$origin_string =~ s/(?: and )?その他//g;
								}

								# d'origine végétale -> not a geographic origin, add en:vegan
								if ($origin_string =~ /vegetal|végétal/i) {
									$vegan = "yes";
									$vegetarian = "yes";
								}
								else {

									$origin = join(",",
										map {canonicalize_taxonomy_tag($ingredients_lc, "origins", $_)}
											split(/$commas|$and/, $origin_string));
								}
							}
							# try to remove the allergens and store them as allergens
							# in Japanese allergens are not separated from the ingredients list, instead they are in parenthesis.
							if ($between =~ /\s*(?:>allergens<:)(.*)$/i) {
								$log->debug("parse_ingredients_text - sub-ingredients: contains allergens in $between")
									if $log->is_debug();

								$between = '';
								# rm first occurence (allergens:)
								my $allergen_string = $1;

								if ($ingredients_lc eq 'ja') {
									# if allergens are listed at the end of ingredients list
									# it starts by 一部に
									# it ends by を含む
									$allergen_string =~ s/(一部に|を含む|由来)//g;
								}

								$allergens = join(",",
									map {canonicalize_taxonomy_tag($ingredients_lc, "allergens", $_)}
										split(/$commas|$and|\N{U+30FB}/, $allergen_string));

								if (    (defined $product_ref->{"allergens_from_ingredients"})
									and ($product_ref->{"allergens_from_ingredients"} ne ""))
								{
									$product_ref->{"allergens_from_ingredients"} .= $allergens . ", ";
								}
								else {
									$product_ref->{"allergens_from_ingredients"} = $allergens . ", ";
								}

								$log->debug("parse_ingredients_text - sub-ingredients: allergens. $allergens")
									if $log->is_debug();

								$log->debug("parse_ingredients_text - sub-ingredients: allergens in product. ",
									$product_ref->{"allergens"})
									if $log->is_debug();

								$log->debug("parse_ingredients_text - sub-ingredients: traces in product. ",
									$product_ref->{"traces"})
									if $log->is_debug();

								$between = '';

							}

							else {
								$log->debug(
									"parse_ingredients_text - sub-ingredients: origin not explicitly written in: $between"
								) if $log->is_debug();

								# origins:   Fraise (France)
								my $originid = canonicalize_taxonomy_tag($ingredients_lc, "origins", $between);
								if (exists_taxonomy_tag("origins", $originid)) {
									$origin = $originid;
									$debug_ingredients
										and
										$log->debug("between is an origin", {between => $between, origin => $origin})
										if $log->is_debug();
									$between = '';
									$log->debug(
										"parse_ingredients_text - sub-ingredients: between is an origin: $between")
										if $log->is_debug();
								}
								# put origins first because the country can be associated with the label "Made in ..."
								# Skip too short entries (1 or 2 letters) to avoid false positives
								elsif (length($between) >= 3) {

									my $labelid = canonicalize_taxonomy_tag($ingredients_lc, "labels", $between);
									if (exists_taxonomy_tag("labels", $labelid)) {
										if (defined $labels) {
											$labels .= ", " . $labelid;
										}
										else {
											$labels = $labelid;
										}

										# some labels are in fact ingredients. e.g. "sustainable palm oil"
										# in that case, add the corresponding ingredient

										my $label_ingredient_id
											= get_inherited_property("labels", $labelid, "ingredients:en");

										$debug_ingredients and $log->debug(
											"between is a known label",
											{
												between => $between,
												label => $labelid,
												label_ingredient_id => $label_ingredient_id
											}
										) if $log->is_debug();

										if (defined $label_ingredient_id) {
											$between = $label_ingredient_id;
										}
										else {
											# Check if the ingredient before + the label exists as an ingredient (e.g. "présure animale" in French)
											# in which case we also add the label to the ingredient in order to match the specific ingredient + label
											my $before_trimmed = $before =~ s/^\s+|\s+$//gr;
											my $before_plus_between_text
												= ($ingredients_lc eq "en")
												? $between . ' ' . $before_trimmed
												: $before_trimmed . ' ' . $between;
											my $before_plus_between_id
												= canonicalize_taxonomy_tag($ingredients_lc, "ingredients",
												$before_plus_between_text);

											if (
												exists_taxonomy_tag("ingredients", $before_plus_between_id)
												and (
													$before_plus_between_id ne canonicalize_taxonomy_tag(
														$ingredients_lc, "ingredients", $before_trimmed
													)
												)
												)
											{
												$debug_ingredients and $log->debug(
													"before + between is a different known ingredient",
													{
														before => $before,
														between => $between,
														before_plus_between_id => $before_plus_between_id
													}
												) if $log->is_debug();

												$before = $before_plus_between_text;
											}
											$between = '';
										}
									}
								}
							}

							# for a single ingredient, we used to stay at same level
							# now consider that it is a sub-ingredient anyway:
							$between_level = $level + 1;
						}
					}
				}
				else {
					# ! could not find the ending separator
					$debug_ingredients and $log->debug("could not find an ending separator") if $log->is_debug();
				}
			}
			else {
				# simple separator
				$last_separator = $sep;
			}

			if ($after =~ compiled_regexp('^' . $percent_or_quantity_regexp . '(' . $separators . '|$)')) {
				$percent_or_quantity_value = $1;
				$percent_or_quantity_unit = $2;
				$after = $';
				$percent_or_quantity_value = convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);
				$debug_ingredients
					and $log->debug(
					"after started with a percent",
					{
						after => $after,
						percent_or_quantity_value => $percent_or_quantity_value,
						percent_or_quantity_unit => $percent_or_quantity_unit
					}
					) if $log->is_debug();
			}
		}
		else {
			# no separator found: only one ingredient
			$debug_ingredients and $log->debug("no separator found, only one ingredient", {string => $s})
				if $log->is_debug();
			$before = $s;
		}

		# remove ending parenthesis
		$before =~ s/(\),\],\])*//;
		# trim leading and trailing whitespaces or hyphens
		$before =~ s/(\s|-)+$//;
		$before =~ s/^(\s|-)+//;

		$debug_ingredients and $log->debug("processed first separator",
			{string => $s, before => $before, between => $between, after => $after})
			if $log->is_debug();

		my @ingredients = ();

		# Split known ingredients separated by "and", preserving declared compounds.
		# Coordinated processing such as "cut and fried potatoes" describes a single ingredient.
		if ($before =~ /$and/i) {

			my @ingredient_parts = split(/$and/i, $before);

			# check if the whole ingredient is an ingredient
			my ($whole_ingredient) = _extract_ingredient_labels($ingredients_lc, $before);
			$whole_ingredient =~ s/${\compiled_regexp('\s' . $percent_or_quantity_regexp . '$')}//;
			my $canon_ingredient = _canonicalize_ingredient($ingredients_lc, $whole_ingredient);

			if (not exists_taxonomy_tag("ingredients", $canon_ingredient)) {

				$debug_ingredients
					and $log->debug(
					"parse_ingredient_text - and - whole ingredient >$before< containing 'and' is unknown ingredient")
					if $log->is_debug();

				my $ingredients_recognized = 0;
				my $labelled_parts = 0;

				foreach my $part (@ingredient_parts) {
					my ($part_name, $part_labels_ref) = _extract_ingredient_labels($ingredients_lc, $part);
					$labelled_parts++ if @$part_labels_ref;
					# Remove percent
					$part_name =~ s/${\compiled_regexp('\s' . $percent_or_quantity_regexp . '$')}//;

					# Check if we recognize the ingredient
					(undef, undef, undef, my $is_recognized)
						= parse_processing_from_ingredient($ingredients_lc, $part_name);

					$ingredients_recognized += $is_recognized;
				}
				# Split the original parts, so that each part keeps its own labels, even if one name is unknown.
				# Without labels, keep the whole name when a part is unknown: it is usually a description
				# of the first part, not another ingredient, and a trailing percentage belongs to the whole name
				# e.g. "pomme de terre cuite et assaisonnée 12,5%", "saumon kéta et/ou rose du Pacifique 8,10 %",
				# "viande et gras de porc origine Union Européenne et non-Union Européenne"
				my $split = ($ingredients_recognized == scalar @ingredient_parts);
				if ($ingredients_recognized > 0 and $labelled_parts > 0 and not $split) {
					# Keep a single processed ingredient when only its processing spans are unknown.
					my ($compound_processings_ref)
						= parse_processing_from_ingredient($ingredients_lc, $whole_ingredient);
					$split = (not @$compound_processings_ref);
				}
				if ($split) {

					push @ingredients, @ingredient_parts;
				}
				else {
					$debug_ingredients
						and $log->debug("parse_ingredient_text - and - at least one ingredient of >$before< is unknown")
						if $log->is_debug();
				}
			}
		}

		if (scalar @ingredients == 0) {

			# if we have nothing before, then we can be in the case where between applies to the last ingredient
			# e.g. if we have "Vegetables (97%) (Potatoes, Tomatoes)"
			if (($before =~ /^\s*$/) and ($between !~ /^\s*$/) and ((scalar @{$ingredients_ref}) > 0)) {
				my $last_ingredient = (scalar @{$ingredients_ref}) - 1;
				$debug_ingredients and $log->debug("between applies to last ingredient",
					{between => $between, last_ingredient => $ingredients_ref->[$last_ingredient]{text}})
					if $log->is_debug();

				(defined $ingredients_ref->[$last_ingredient]{ingredients})
					or $ingredients_ref->[$last_ingredient]{ingredients} = [];
				$analyze_ingredients_self->(
					$analyze_ingredients_self, $ingredients_ref->[$last_ingredient]{ingredients},
					$parent_ref, $between_level, $between
				);
			}

			if ($before !~ /^\s*$/) {
				push @ingredients, $before;
			}
		}

		my $i = 0;    # Counter for ingredients, used to know if it is the last ingredient
		my $parenthetical_labels = $labels;
		# percent or quantity for the next ingredient, when an unknown ingredient is split in 2 below
		my $next_percent_or_quantity_ref;
		# What is given inline belongs to one ingredient, unlike what is given in parentheses.
		my ($parenthetical_origin, $parenthetical_vegan, $parenthetical_vegetarian) = ($origin, $vegan, $vegetarian);
		# same for a fat content in parentheses: "lait et crème (35% MG)" -> 35% of fat for both
		my $parenthetical_fat_content_ref = $fat_content_ref;

		# Note: we use a while loop instead of a foreach as we may modify the array @ingredients when we split ingredients
		$debug_ingredients
			and
			$log->debug("initial number of ingredients", {count => scalar @ingredients, ingredients => \@ingredients})
			if $log->is_debug();
		while (@ingredients) {

			$labels = $parenthetical_labels;
			if (defined $next_percent_or_quantity_ref) {
				($percent_or_quantity_value, $percent_or_quantity_unit) = @$next_percent_or_quantity_ref;
				$next_percent_or_quantity_ref = undef;
			}
			($origin, $vegan, $vegetarian) = ($parenthetical_origin, $parenthetical_vegan, $parenthetical_vegetarian);
			$fat_content_ref = $parenthetical_fat_content_ref;
			my $ingredient = shift @ingredients;
			chomp($ingredient);

			# underscores are markup (emphasis copied from the interface or OCR,
			# or the allergen bolding "_lait_") and are not part of ingredient
			# names: strip them at word edges so that they do not leak into the
			# texts and ids, and keep word-internal underscores ("coca_cola"
			# style names). The stored ingredients_text keeps the underscores,
			# the allergen markup is read later by detect_allergens_from_text.
			$ingredient =~ s/(?<!\w)_+//g;
			$ingredient =~ s/_+(?!\w)//g;
			next unless $ingredient =~ /\S/;

			$debug_ingredients and $log->debug("analyzing ingredient", {ingredient => $ingredient})
				if $log->is_debug();

			# Repeat the removal of parts of the ingredient (that corresponds to labels, origins, processing, % etc.)
			# as long as we have removed something and that we haven't recognized the ingredient

			my $current_ingredient = '';
			my $skip_ingredient = 0;
			my $ingredient_recognized = 0;
			my $ingredient_id;

			while (($ingredient ne $current_ingredient) and (not $ingredient_recognized) and (not $skip_ingredient)) {

				$current_ingredient = $ingredient;

				# fat content is not part of the name of the ingredient, and its percent is not the percent of the ingredient
				# e.g. "Lait pasteurisé à 2,2 % de matières grasses", "Vollmilch 3,5 % Fett", "25% fat milk"
				# It is removed before the percent of the ingredient: "fromage frais à 40% de MG 30%"
				# is parsed on the next iteration, once "30%" is removed.
				my ($ingredient_without_fat_content, $fat_content_fields_ref)
					= extract_fat_content_from_ingredient($ingredients_lc, $ingredient);
				if (defined $fat_content_fields_ref) {
					if ($ingredient_without_fat_content ne '') {
						# Some taxonomy entries include the fat content, e.g. "crème à 20% de matière grasse"
						# (en:cream-with-20-milk-fat, with its own Ciqual code): keep the name, but store the fat content.
						# The name can have a percent before it and processing words, removed later in this loop:
						# "66% pasterizirano vrhnje s 10% mliječne masti"
						my $name_with_fat_content = $ingredient =~ s/^\s*\d+(?:[.,\N{U+201A}]\d+)?\s*%\s*//r;
						if (not _is_known_ingredient_name($ingredients_lc, $name_with_fat_content)) {
							$ingredient = $ingredient_without_fat_content;
						}
						$fat_content_ref = $fat_content_fields_ref;
					}
					elsif ($between eq '') {
						# A fat content alone ("Käse, 45% Fett i. Tr.") is a statement about the product
						# or the previous ingredient, it is not an ingredient
						$skip_ingredient = 1;
						$debug_ingredients and $log->debug("fat content statement, skip", {ingredient => $ingredient})
							if $log->is_debug();
						last;
					}
				}

				# Strawberry 10.3%
				if ($ingredient =~ compiled_regexp('\s' . $percent_or_quantity_regexp . '$')) {

					# False positive: "Red Cochineal A"
					# "A" is a quantity (e.g. "A" = "1" in English)
					# -> require a non-empty unit to avoid that false positive
					# This means "Strawberry 2" will not be recognized, we could also check for "a" and "A",
					# but "[something] [number]" might generate other false positives
					if ($2 ne '') {

						$percent_or_quantity_value = $1;
						$percent_or_quantity_unit = $2;
						$debug_ingredients and $log->debug(
							"percent found after",
							{
								ingredient => $ingredient,
								percent_or_quantity_value => $percent_or_quantity_value,
								percent_or_quantity_unit => $percent_or_quantity_unit,
								new_ingredient => $`
							}
						) if $log->is_debug();
						$ingredient = $`;
						$percent_or_quantity_value
							= convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);
					}
				}

				# 50% beef, 20g of oranges
				# 90% boeuf, 100% pur jus de fruit, 45% de matière grasses
				# 3 carrots
				my $of = $of{$ingredients_lc} || ' ';    # default to space in order to not match an empty string
				if ($ingredient =~ compiled_regexp('^\s*' . $percent_or_quantity_regexp . '(?:' . $of . '|\s)+')) {
					$percent_or_quantity_value = $1;
					$percent_or_quantity_unit = $2;
					$debug_ingredients and $log->debug(
						"percent found before",
						{
							ingredient => $ingredient,
							percent_or_quantity_value => $percent_or_quantity_value,
							percent_or_quantity_unit => $percent_or_quantity_unit,
							new_ingredient => $'
						}
					) if $log->is_debug();
					$ingredient = $';
					$percent_or_quantity_value
						= convert_text_value_to_number($ingredients_lc, $percent_or_quantity_value);
				}

				# remove * and other chars before and after the name of ingredients
				$ingredient =~ s/(\s|$symbols_regexp|\)|\]|\}|$stops|$dashes|')+$//;
				$ingredient =~ s/^(\s|$symbols_regexp|\)|\]|\}|$stops|$dashes|')+//;

				$ingredient =~ s/\s*(\d+((\,|\.)\d+)?)\s*\%\s*$//;

				# Check if we have an ingredient + some specific labels like organic and fair-trade.
				# If we do, remove the label from the ingredient and add the label to labels
				my ($ingredient_without_labels, $ingredient_labels_ref, $last_label)
					= _extract_ingredient_labels($ingredients_lc, $ingredient);
				if (@{$ingredient_labels_ref}) {
					$labels
						= join(', ', uniq((defined $labels ? split(/,\s*/, $labels) : ()), @{$ingredient_labels_ref}));
					$ingredient = $ingredient_without_labels;
					if ($ingredient eq '') {
						# A standalone label can qualify sub-ingredients or the product itself.
						if ((defined $between) and ($between =~ /\S/)) {
							$ingredient = $between;
							$between = '';
						}
						else {
							$ingredient = $last_label;
						}
					}
				}

				# Preserve names such as "sous-produits d'origine végétale" before extracting origins.
				my ($name, $origin_string) = _split_explicit_ingredient_origin($ingredient);
				if (defined $origin_string) {
					# A plant origin can be followed by a geographic one: "sous-produits d'origine végétale origine France".
					# "d'origine végétale ou animale" states nothing about the ingredient.
					my $vegan_origin = $ingredient =~ $plant_origin_regexp && $ingredient !~ /animal/i;
					if ($vegan_origin) {
						$vegan = "yes";
						$vegetarian = "yes";
					}
					# A plant or animal origin can be part of a name ("sous-produits d'origine animale"),
					# a geographic origin always leaves it.
					my $known_name = $ingredient =~ $plant_or_animal_origin_regexp
						&& _is_known_ingredient_name($ingredients_lc, $ingredient);
					if (not $known_name) {
						$ingredient = $name;
						# "gélatine d'origine animale" keeps the animal origin, as "gélatine (origine animale)" does
						if ($origin_string !~ /vegetal|végétal/i) {
							my $origins = join(",",
								map {canonicalize_taxonomy_tag($ingredients_lc, "origins", $_)}
									split(/,/, $origin_string));
							# but does not replace a geographic origin: "gélatine d'origine animale origine France"
							$origin = $origins if $origins ne '' and not($origin and $origin_string =~ /animal/i);
						}
					}
				}

				$ingredient =~ s/^\s+//;
				$ingredient =~ s/\s+$//;

				# Restore protected solidus after structural handling and label promotion.
				$ingredient =~ s/\N{U+2044}/\//g;

				$ingredient_id
					= canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $ingredient, \$ingredient_recognized);

				if ($ingredient_recognized) {
					$debug_ingredients and $log->trace("ingredient recognized", {ingredient_id => $ingredient_id})
						if $log->is_trace();
				}
				else {

					$debug_ingredients
						and $log->trace("ingredient not recognized", {ingredient_id => $ingredient_id})
						if $log->is_trace();

					# Try to see if we have an origin somewhere
					# Build an array of origins / ingredients possibilities

					my @maybe_origins_ingredients = ();

					# Currently does not work: pitted California prunes

					# Oranges from Florida
					# done first as for sentences like "Cacao de Madagascar" we want the "de" (from) not to be included in the ingredient
					# other matches below this one will try "Cacao de" for the ingredient and "Madagascar" for the origin.
					if (defined $from{$ingredients_lc}) {
						my $from = $from{$ingredients_lc};
						if ($ingredient =~ /^(.+)($from)(.+)$/i) {
							push @maybe_origins_ingredients, [$3, $1];
						}
					}

					# California almonds, Swedish strawberries
					if (($ingredients_lc eq "en") or ($ingredients_lc eq "sv")) {
						if ($ingredient =~ /^(\S+) (.+)$/) {
							push @maybe_origins_ingredients, [$1, $2];
						}
						# South Carolina black olives
						if ($ingredient =~ /^(\S+ \S+) (.+)$/) {
							push @maybe_origins_ingredients, [$1, $2];
						}
						if ($ingredient =~ /^(\S+ \S+ \S+) (.+)$/) {
							push @maybe_origins_ingredients, [$1, $2];
						}
					}
					elsif (($ingredients_lc eq "es")
						or ($ingredients_lc eq "fr")
						or ($ingredients_lc eq "it")
						or ($ingredients_lc eq "pt"))
					{
						# Tomates italiennes
						if ($ingredient =~ /^(.+) (\S+)$/) {
							push @maybe_origins_ingredients, [$2, $1];
						}
					}

					foreach my $maybe_origin_ingredient_ref (@maybe_origins_ingredients) {

						my ($maybe_origin, $maybe_ingredient) = @{$maybe_origin_ingredient_ref};

						# skip origins that are too small (avoid false positives with country initials etc.)
						next if (length($maybe_origin) < 4);

						# Check if it is an origin
						my $origin_id = canonicalize_taxonomy_tag($ingredients_lc, "origins", $maybe_origin);
						if ((exists_taxonomy_tag("origins", $origin_id)) and ($origin_id ne "en:unknown")) {

							$debug_ingredients and $log->debug(
								"ingredient includes known origin",
								{
									ingredient => $ingredient,
									new_ingredient => $maybe_ingredient,
									origin_id => $origin_id
								}
							) if $log->is_debug();

							$origin = $origin_id;
							$ingredient = $maybe_ingredient;
							$ingredient_id = canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $ingredient);
							last;
						}

						# Check if it is an origin adjective (e.g. Swedish strawberries, tomates italiennes)
						my $origin_adjective_id
							= canonicalize_taxonomy_tag($ingredients_lc, "origins_adjectives", $maybe_origin);
						if (exists_taxonomy_tag("origins_adjectives", $origin_adjective_id)) {

							my $origins
								= get_inherited_property("origins_adjectives", $origin_adjective_id, "origins:en");

							if (defined $origins) {

								$debug_ingredients and $log->debug(
									"ingredient includes known origin adjective",
									{
										ingredient => $ingredient,
										new_ingredient => $maybe_ingredient,
										origin_adjective_id => $origin_adjective_id,
										origins => $origins
									}
								) if $log->is_debug();

								$origin = $origins;
								$ingredient = $maybe_ingredient;
								$ingredient_id = canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $ingredient);
								last;
							}
						}
					}

					# Try to remove ingredients processing "cooked rice" -> "rice"
					if (defined $ingredients_processing_regexps{$ingredients_lc}) {
						(my $new_processings_ref, $ingredient, $ingredient_id, $ingredient_recognized)
							= parse_processing_from_ingredient($ingredients_lc, $ingredient);
						# Add the newly extracted processings to possibly already existing processings
						push @processings, @$new_processings_ref;
					}

					# Unknown ingredient, check if it is a label
					# -> treat as a label only if there are no sub-ingredients
					if ((not $ingredient_recognized) and ($between eq "") and (length($ingredient) > 5)) {
						# Avoid matching single letters or too short abbreviations, bug #3300

						# We need to be careful with stopwords, "produit" was a stopword,
						# and "France" matched "produit de France" / made in France (bug #2927)
						my $label_id = canonicalize_taxonomy_tag($ingredients_lc, "labels", $ingredient);
						if (exists_taxonomy_tag("labels", $label_id)) {

							# Add the label to the product
							add_tags_to_field($product_ref, $ingredients_lc, "labels", $label_id);

							$ingredient_recognized = 1;

							# some labels are in fact ingredients. e.g. "sustainable palm oil"
							# in that case, add the corresponding ingredient

							my $label_ingredient_id = get_inherited_property("labels", $label_id, "ingredients:en");

							$debug_ingredients and $log->debug(
								"between is a known label",
								{
									between => $between,
									label => $label_id,
									label_ingredient_id => $label_ingredient_id
								}
							) if $log->is_debug();

							if (defined $label_ingredient_id) {

								# The label is specific to an ingredient

								$ingredient_id = $label_ingredient_id;

								if (defined $labels) {
									$labels .= ", " . $label_id;
								}
								else {
									$labels = $label_id;
								}

								$debug_ingredients and $log->debug(
									"unknown ingredient is a label, add label and add corresponding ingredient",
									{
										ingredient => $ingredient,
										label_id => $label_id,
										ingredient_id => $ingredient_id
									}
								) if $log->is_debug();
							}
							else {
								# The label is not specific to an ingredient

								$skip_ingredient = 1;
								$debug_ingredients and $log->debug(
									"unknown ingredient is a label, add label and skip ingredient",
									{ingredient => $ingredient, label_id => $label_id}
								) if $log->is_debug();
							}
						}
					}

					# Check if we have a size (e.g. "small onions", "carottes moyennes", "carottes de taille moyenne")
					if (not $ingredient_recognized) {

						my $regexp = $sizes_regexps{$ingredients_lc};
						my $stopwords_regexp = $sizes_stopwords_regexps{$ingredients_lc};
						if (defined $regexp) {
							my $size_of_ingredient;
							my $ingredient_without_size;
							# "small sized cucumber", "petite carotte"
							if ($ingredient =~ /^(?:$stopwords_regexp|\s)*($regexp)(?:$stopwords_regexp|\s)*\s(.*$)/i) {
								$size_of_ingredient = $1;
								$ingredient_without_size = $2;
								$ingredient_without_size =~ s/^($stopwords_regexp|\s)*//i;
							}
							# "concombre de taille moyenne"
							elsif (
								$ingredient =~ /^(.*)\s+(?:$stopwords_regexp|\s)*($regexp)(?:$stopwords_regexp|\s)*$/i)
							{
								$ingredient_without_size = $1;
								$size_of_ingredient = $2;
								$ingredient_without_size =~ s/($stopwords_regexp|\s)*$//i;
							}
							# Only remove the size if we recognize the ingredient without the size,
							# to avoid removing words that are part of the ingredient name (e.g. "small leaved spinach")
							if (defined $ingredient_without_size) {
								my $ingredient_without_size_id
									= canonicalize_taxonomy_tag($ingredients_lc, "ingredients",
									$ingredient_without_size, \$ingredient_recognized);

								if ($ingredient_recognized) {
									$ingredient_id = $ingredient_without_size_id;
									$size = canonicalize_taxonomy_tag($ingredients_lc, "sizes", $size_of_ingredient);
									$debug_ingredients
										and $log->debug(
										"ingredient with size found, remove size from ingredient",
										{
											ingredient => $ingredient,
											size => $size,
											size_of_ingredient => $size_of_ingredient,
											new_ingredient => $ingredient_without_size,
											ingredient_id => $ingredient_id
										}
										) if $log->is_debug();
								}
							}
						}
					}

					if (not $ingredient_recognized) {
						# Check if it is a phrase we want to ignore
						# NB: If these match, the whole ingredient is ignored, so they're not suitable for ignoring *part* of an ingredient.

						# Remove some sentences
						my %ignore_regexps = (
							'bs' => [
								'u promjenljivom odnosu',    # in a variable ratio
							],
							'cs' => [
								'v různém poměru',    # in variable proportions
							],

							'da' => [
								'^Mælkechokoladen indeholder (?:også andre vegetabilske fedtstoffer end kakaosmør og )?mindst',
								'^produktet indeholder \d{1,3}\s*% fuldkorn$',
								'^svarende til \d{1,3}\s*% af tørvægten$',
								'^kan indeholde(?: spor af)?',    # may contain (traces of)
								'^Mælken er pasteuriseret$',
								'inden servering$',    # before serving
							],

							'de' => [
								'^in ver[äa]nderlichen Gewichtsanteilen$',
								'^Unter Schutzatmosph.re verpackt$',
								'Fett gedruckte Zutaten enthalten allergene Inhaltsstoffe',    # allergens are in bold
							],

							'en' => [
								# breaking this regexp into the comma separated combinations (because each comma makes a new ingredient):
								# (allerg(en|y) advice[:!]? )?(for allergens[,]? )?(including cereals containing gluten, )?see ingredients (highlighted )?in bold
								# We can't just trim it from the end of the ingredients, because trace allergens can come after it.
								'^(!|! )?allerg(en|y) advice([:!]? for allergens)?( including cereals containing gluten)?( see ingredients (highlighted )?in bold)?$',
								'^for allergens( including cereals containing gluten)?( see ingredients (highlighted )?in bold)?$',
								'^including cereals containing gluten( see ingredients (highlighted )?in bold)?$',
								'^see ingredients in bold$',
								'^in var(iable|ying) proportions$',
								'^dietary advice[:]?$',
								'^in milk chocolate cocoa solids',
								'^the milk chocolate contains vegetable fats in addition to cocoa butter and cocoa solids',
								'^meat content',
								'^packaged in a protective atmosphere',
							],

							'fr' => [
								'(\%|pourcentage|pourcentages) (.*)(exprim)',
								'pour( | faire | fabriquer )100'
								,    # x g de XYZ ont été utilisés pour fabriquer 100 g de ABC
								'contenir|présence',    # présence exceptionnelle de ... peut contenir ... noyaux etc.
								'^soit ',    # soit 20g de beurre reconstitué
								'en proportions variables',
								'en proportion variable',
								'^équivalent ',    # équivalent à 20% de fruits rouges
								'^malgré ',    # malgré les soins apportés...
								'^il est possible',    # il est possible qu'il contienne...
								'^(facultatif|facultative)'
								,    # sometime indicated by producers when listing ingredients is not mandatory
								'^(éventuellement|eventuellement)$'
								,    # jus de citrons concentrés et, éventuellement, gélifiant : pectine de fruits.
								'^(les )?informations ((en (gras|majuscule|italique))|soulign)'
								,    # Informations en gras destinées aux personnes allergiques.
								'^(pour les )?allerg[èe]nes[:]?$',    # see english above.
								'^y compris les cereales contenant du gluten$',
								'^voir (les )?ingr[ée]dients (indiqu[ée]s )?en gras$',
								'^(les allerg[èe]nes )?sont indiques en gras$',
								'^allerg[èe]nes? signal[ée]s? en majuscules? et en gras$',
								'^Conditionné[es]* sous atmosph[èe]re',    # ... protectrice/contrôlée/modifiée/etc
									# remaining words of footnotes: "* Ingrédients d'origine végétale"
								'^ingr[ée]dients?$',
								'^(origines?|conservation|informations?|allergies?|poids net( total)?|net total)$',
								'^traces( (de|d\'autres|possibles|[ée]ventuelles|potentielles))*$',
								# Fabriqué dans un atelier utilisant également...
								'^(fabriqu|[ée]labor|produit|conditionn|transform)[ée]?e?s? dans un (atelier|site|[ée]tablissement|usine)',
								# Fabriqué en France, the origin is extracted
								'^(chocolat |produit )?(fabriqu|[ée]labor|produit|conditionn|transform)[ée]?e?s? en$',
								# Elaboré à partir de lait origine France, élaboré à partir de porc
								'^[ée]labor[ée]e?s? (à|a) partir d',
								'^contient (naturellement|des sucres naturellement)',
								'^naturellement (riche|sans|source)',
								'^sans sucres? ajout[ée]s?$',
								# jus de citron concentré (si nécessaire pour réguler l'acidité)
								'^si n[ée]cessaire',
								# Le chocolat utilisé est un chocolat pur beurre de cacao
								'^(le|la|les) \w+ (utilis[ée]e?s? )?(est|sont|provien)',
								# Sur le total : produits laitiers 31%. 51% du total des ingrédients
								'^sur le total',
								'total des ingr[ée]dients',
								# Souligné : ingrédients issus du commerce équitable
								'^(soulign[ée]e?s?|en gras|en majuscules?)$',
								# Bilan massique certifié Rainforest Alliance. Plus d'informations sur ra.org
								'rainforest alliance',
								'^bilan (massique|de masse)',
								'dans le respect du bilan de masse',
								'^(plus d.informations?|pour en savoir plus|rendez-vous|informations?) sur\b',
								'\b[a-z0-9-]+\.(org|com|fr)$',
								'ach[èe]te une quantit[ée] de cacao',
								'^f[èe]ves de cacao issues du programme',
								# Issu d'animaux nés, élevés, abattus et transformés en France
								'^(issue?s?|provenant) d.animaux',
								# Peut contenir des traces de gluten provenant d'autres céréales
								'^provenant d.autres c[ée]r[ée]ales',
								'^(n[ée]e?s|[ée]lev[ée]e?s|abattue?s|transform[ée]e?s|d[ée]coup[ée]e?s)( (et )?(n[ée]e?s|[ée]lev[ée]e?s|abattue?s|transform[ée]e?s|d[ée]coup[ée]e?s))*( en)?$',
								'^(issue?s? de )?poules? [ée]lev[ée]es? (en plein air|au sol|en cage|en libert[ée])',
								'^sans pr[ée]sure animale$',
								'^organisme g[ée]n[ée]tiquement modifi[ée]',
								# Nos ingrédients sont originaires de
								'^nos ingr[ée]dients sont',
								# Tous ces légumes sont cultivés en France
								'^(tous )?(ces|nos) .* sont (cultiv|r[ée]colt|issu|origin|p[êe]ch)',
								'^zone de p[êe]che',
								'^selon (les )?(approvisionnements?|arrivages?|saisons?)$',
								'^consomm[ée]e?s? en grande partie',
								'^contient plus de \d',
								'^(à|a) la mise en (oe|œ)uvre$',
								# Pourcentage de matières grasses inférieur à, Rapport collagène sur protéines de viande inférieur à
								'^(r[ée]duction|pourcentage|rapport collag[èe]ne|teneur (moyenne|garantie))',
								# storage
								'^((à|a) )?(conserver|tenir)\b',
								'^(à|a) l.abri',
								'^(apr[èe]s|avant) ouverture',
								'^non ouvert$',
								# mineral water composition
								'^min[ée]ralisation',
								'^r[ée]sidu sec',
								'^(calcium|magn[ée]sium|sodium|potassium|sulfates?|nitrates?|bicarbonates?|chlorures?|fluorures?|silice)\s*\d',
								'^naturellement sans lactose$',
								'^intol[ée]rances?\b',
								'^convient aux',
							],

							'et' => [
								'^(?:Kakao )?vähemalt(?: \d{1,3}\s*% piimašokolaadis)?$',
								'^Šokolaadis kakaod vähemalt',
								'^(?:(?:Tume |piima)?šokolaad\s?-?\s?)?Kakao ?sisaldus(?: šokolaadis)? vähemalt',
								'^(?:Piimašokolaad )?sisaldab lisaks kakaovõile (?:ka )?(?:teisi|muid) taimseid rasvu',
								'^Sisaldab fenüülalaniini allikat$',
							],

							'fi' => [
								'^(?:Täysjyvää|Kauraa) \d{1,3}\s*% leivän viljasta ja \d{1,3}\s*% leivän painosta$',
								'^jyviä ja siemeniä \d{1,3}\s*% leivontaan käytettyjen jauhojen määrästä$',
								'^(?:Täysjyvä(?:ruista|ä)|Kauraa) \d{1,3}\s*% viljaraaka-aineesta',
								'^Lihaa? ja lihaan verrattav(?:at|ia) valmistusaine(?:et|ita)',
								'^Maitosuklaa sisältää maidon kiinteitä aineita vähintään',
								'^Leivontaan käytetyistä viljasta \d{1,3}\s*% on ruista$',
								'^(?:Maito|Tummassa )?suklaassa(?: kaakaota)? vähintään',
								'^(?:Jauhelihapihvin )?(?:Suola|Liha|Rasva)pitoisuus',
								'^sisältää kaakaovoin lisäksi muita kasvirasvoja$',
								'^Vähintään \d{1,3}\s*% kaakaota maitosuklaassa$',
								'^(?:Täysmehu|hedelmä|ruis)(?:osuus|pitoisuus)',
								'(?:saattaa|voi) sisältää (?:ruotoja|luuta)?',    # may contain
								'^Sisältää \d{1,3}\s*% (?:siemeniä|kauraa)$',
								'^Maitosuklaa sisältää kaakaota vähintään',
								'^vastaa \d{1,3}\s*% viljaraaka-aineista$',
								'^Kuorta ei ole tarkoitettu syötäväksi$',
								'^Kollageeni\/liha-proteiinisuhde alle',
								'^Valmistettu (?:myllyssä|tehtaassa)'
								,    # Valmistettu myllyssä, jossa käsitellään vehnää.
								'^Kuiva-aineiden täysjyväpitoisuus',
								'^Tuote on valmistettu linjalla'
								,    # Tuote on valmistettu linjalla, jossa käsitellään myös muita viljoja.
								'^jota käytetään leivonnassa'
								,    # Sisältää pienen määrän vehnää, jota käytetään leivonnassa alus- ja päällijauhona.
								'^Leivottu tuotantolinjalla'
								,    # Leivottu tuotantolinjalla, jossa käsitellään myös muita viljoja.
								'^vastaa 100 g porkkanaa$',
								'^Pakattu suojakaasuun$',    # packaged in a protective atmosphere
								'^Tuotteessa mustikkaa$',
								'vaihtelevina osuuksina',
								'^lakritsin osuudesta$',
								'^Kaakaota vähintään',
								'^(?:Maito)?rasvaa',
								'^täysjyväsisältö',
							],

							'hr' => [
								'^u tragovima$',    # in traces
								'čokolada sadrži biljne masnoće uz kakaov maslac'
								,    #  Chocolate contains vegetable fats along with cocoa butter
								'minimalno \d{1,3}\s*% mliječne masti i do \d{1,3}\s*% vode'
								,    # minimum 82% milk fat and up to 16% water
								'može imati štetno djelovanje na aktivnosti pažnju djece'
								,    # can have a detrimental effect on children's attention activities (E122)
								'označene podebljano',    # marked in bold
								'sastojci (su )otisnuti',    # ingredients written in bold are allergens
								'sastojci otisnuti'
								, # ingredients written in bold are allergens: Alergeni sastojci su otisnuti debljim slovima
								'savjet kod alergije',    # allergy advice
								'u čokoladi kakaovi dijelovi'
								, # Cocoa parts in chocolate 48%. Usually at the end of the ingredients list. Chocolate can contain many sub-ingredients (cacao, milk, sugar, etc.)
								'u promjenjivim omjerima|u promjenjivim udjelima|u promijenljivom udjelu'
								,    # in variable proportions
								'uključujući žitarice koje sadrže gluten',    # including grains containing gluten
								'za alergene',    # for allergens

							],

							'id' => [
								'^mengandung (bahan )?alergen$',    # contains allergens
								'^lihat daftar bahan yang dicetak tebal',    # see the ingredients in bold
							],

							'it' => [
								'^in proporzion[ei] variabil[ei]$',
								# Statements that producers print inside the ingredients list.
								# Text that is not part of the list (nutrition facts, lot numbers...)
								# is cut by %phrases_after_ingredients_list when extracted from a photo.
								# storage: "Conservare in luogo fresco e asciutto, al riparo dalla luce"
								'^conservare\b',
								'^al riparo\b',
								'^(dopo l.apertura|una volta aperto)\b',
								'^agitare bene\b',
								# best before / use by: "Da consumarsi preferibilmente entro il: vedi retro"
								'^da consumar(si|e)\b',
								# packaged in a protective atmosphere
								'^(prodotto )?confezionato in atmosfera\b',
								# "Paese di molitura: Italia": where the wheat was milled, not its origin.
								# "Paese di coltivazione del grano: Italia" is an origin, see
								# match_origin_of_the_ingredient_origin()
								'^paese di (molitura|trasformazione|confezionamento)\b',
								# "Prodotto nello stabilimento di Lavis (TN)": mandatory in Italy
								'^(prodotto nello )?stabilimento (di|in)\b',
								# "Il prodotto contiene glucosio e galattosio in conseguenza della scissione del lattosio"
								'in conseguenza della scissione del lattosio$',
								# "Certificato Rainforest Alliance"
								'^certificato\b',
								# "L'eventuale separazione dell'olio è un processo naturale"
								'^l.eventuale separazione\b',
								# choking warning
								'^non adatto a bambini\b',
								# "Le percentuali sono espresse sul prodotto finito"
								'^(le )?percentuali (sono )?(espresse|riferite) (sul|al) prodotto finito$',
							],

							'ja' => [
								'その他',    # etc.
							],

							'nb' => [
								'^Pakket i beskyttende atmosfære$',
								'^kan inneholde(?: rester av)?',    # may contain (traces of)
								'^Minst \d+ ?% kakao',
							],

							'nl' => [
								'^allergie.informatie$',
								'in wisselende verhoudingen',
								'harde fractie',
								'o\.a\.',    # "onder andere" = "among others"
							],

							'pl' => [
								'^czekolada( deserowa)?: masa kakaowa min(imum)?$',
								'^masa kakaowa( w czekoladzie mlecznej)? min(imum)?$',
								'^masa mleczna min(imum)?$',
								'^zawartość tłuszczu$',
								'^(?>\d+\s+g\s+)?(?>\w+\s?)*?100\s?g(?> \w*)?$'
								,    # "pomidorów zużyto na 100 g produktu"
								'^\w*\s?z \d* g (?>\w+\s?)*?100\s?g\s(?>produktu)?$'
								,    # "Sporządzono z 40 g owoców na 100 g produktu"
								'^(?>\d+\s+g\s+)?(?>\w+\s?)*?ze\s+\d+\s?g(?>\s+\w*)*$' # "produktu wyprodukowano ze 133 g mięsa wieprzowego"
							],

							# The cedilla forms ş and ţ are normalized to ș and ț in preparse_ingredients_text(),
							# diacritics are often missing: use [ăa] [âa] [îi] [șs] [țt]
							'ro' => [
								# in variable proportions
								'^[îi]n propor[țt]i[ei]? (variabil[ăae]?|variate)$',
								# allergens in capitals
								'^informa[țt]iile scrise cu (majuscule|litere (ingro[șs]ate|bold))',
								'^pentru alergici',
								'^alergeni$',
								'^poate con[țt]ine( urme de)?$',    # may contain traces of
								'^con[țt]ine o surs[ăa] de fenilalanin[ăa]',    # contains a source of phenylalanine
								'^con[țt]ine [îi]ndulcitori?$',    # contains sweeteners
								'^ingrediente$',
								# "lapte și produse derivate" in traces
								'^([șs]i )?(alte )?(produse )?derivate( ale acestuia| din lapte)?$',
								# packaged in protective atmosphere / vacuum
								'^(produs )?ambala[tț][ăei]*( [îi]n)? (atmosfer[ăa]|vid)',
								# best before, use by
								'^a se consuma',
								'^(a se consuma )?de preferin[țt][ăa]',
								'^[îi]nainte de( data| sf[âa]r[șs]itul)?',
								'^expir[ăa]',
								'^data (expir[ăa]rii|durabilit[ăa][țt]ii|fabrica[țt]iei|ambal[ăa]rii)',
								'^termen(ul)? de valabilitate',
								# storage
								'^a se (p[ăa]stra|depozita|re[țt]ine|agita|consuma|servi)\b',
								'^a nu se\b',
								'^condi[țt]ii de (p[ăa]strare|depozitare)',
								'^dup[ăa] deschidere',
								'^ferit[ăe]? de',
								'^(la )?loc (uscat|r[ăa]coros)',
								'^r[ăa]coros$',
								'\d\s*°\s*c\b',    # temperature
								'^min(im|imum)?\.?$',
								# lot, net quantity
								'^(nr\.?|num[ăa]r(ul)?)( de)? lot',
								'^lot(ul)?\b',
								'^nr\.?$',
								'^cantitate(a)? net[ăa]',
								# nutrition facts
								'^valoare(a)? (energetic[ăa]|nutri[țt]ional[ăa])',
								'^valori(le)? nutri[țt]ionale',
								'^(declara[țt]ie|informa[țt]ii) nutri[țt]ional[ăe]',
								'^din care (zaharuri|acizi gra[șs]i)',
								'^glucide$',
								'^energie$',
								'^\d+([.,]\d+)?\s*(kj|kcal)\b',
								'^consumul de referin[țt][ăa]',
								'^vnr\b',
								# manufacturer, distributor, address
								'^(produc[ăa]tor|fabricant|distribuitor|importator|ambalator)\b',
								'^(produs|fabricat|ambalat|distribuit|importat) (de|pentru)\b',
								'^(produs|fabricat) [îi]n ',    # made in
								'^(str|jud|tel|fax|cod po[șs]tal)\b',
								'^sector(ul)? \d',
								'^s\.?c\.?\s',    # S.C. (company)
								'\bs\.?r\.?l\.?$',    # S.R.L. (company)
								'\bnr\.?\s*\d*$',    # street number
								'^(rom[âa]nia|republica moldova|moldova|bucure[șs]ti|chi[șs]in[ăa]u)$',
								'^www\.',
								'^e-?mail\b',
								# see packaging
								'^vezi\b',
								'^a se vedea',
								# instructions
								'^mod(ul)? de (utilizare|preparare|preg[ăa]tire|[îi]ntrebuin[țt]are|servire)',
								# processing of the whole product
								'^produs (pasteurizat|sterilizat|tratat termic|ultrapasteurizat|refrigerat|congelat|ambalat)',
								'^(pasteurizat|sterilizat|standardizat|omogenizat|ultrapasteurizat|tratat termic)( [șs]i (pasteurizat|sterilizat|standardizat|omogenizat|ultrapasteurizat))*$',
							],

							'ru' => [
								'^россия$', '^состав( продукта)?$',
								'^энергетическая ценность$', '^калорийность$',
								'^углеводы$', '^не менее$',
								'^средние значения$', '^содержат$',
								'^идентичный натуральному$', '^(g|ж|ул)$'
							],

							'sk' => [
								'^v rôzn(?:ych|om) pomer(?:och|e)$',    # in variable proportions
							],

							'sl' => [
								'lahko vsebuje',
								'lahko vsebuje sledi',    # may contain traces
							],

							'sr' => ['klasa ii',],

							'sv' => [
								'^till 100\s*g färdig vara har \d+\s*g [\w\s]+ använts$',
								'^Någon kärna (?:och|eller) del kan finnas kvar$',
								'motsvarande \d{1,3}\s*% av torrvikten$',
								'^Minst \d{1,3}\s*% kakao I chokladen$',
								'^Förpacka[dt](?: i (?:en )?skyddande atmosfär)?$'
								,    # packaged (in a protective atmosphere)
								'^Mjölkchokladen innehåller minst',
								'^kan innehälla(?: spår av)?',    # may contain (traces of)
								'^(?:fri|fritt|fria) från ',    # free from
								'^Mjölken är pastöriserad$',
								'innehåller \d+\s*(?:g|%)',
								'är maskinellt urkärnade$',    # pitted by machine
								'^Kakaohalt i chokladen$',
								'varierande proportion',
								'kan innehålla ben$',
								'^Kakao minst',
								'^fetthalt',
								# TODO: Store the amount wholegrain as a nutrition fact or otherwise utilise it
								'^fullkornshalten i brödet är \d{1,3}\s*% vilket motsvarar \d{1,3}\s+% av torrvikten$',
								'^Fullkorn \d{1,3}\s*%$',
								# TODO: Recognise as ingredient origin denominator
								'^Odla(?:de?|t) i ',    # Grown/cultivated (ie., origin/from) in …
								'^Ursprung\b',    # origin: "*Ursprung: Sverige"
								'^F[öo](?:dd|tt)$'
								,    # "Fött, uppfött och slaktat i Sverige" (born, raised and slaughtered in)
								'^uppf[öo](?:dd|tt)\b',
								'^Enstaka ben kan förekomma$',    # occasional bones may occur
								'^inga jordnötter$',    # "Kan innehålla spår av nötter (inga jordnötter)"
								'^Förvar(?:a|as|ing)\b',    # storage
								'^Bäst före\b',    # best before
								'^Se (?:botten|baksidan|förpackning|sidan|ovan|toppen|datum|stämpel|fet text)'
								,    # "Bäst före: se botten"
								'^Nettovikt\b',    # net weight
								'^Energi\b',    # nutrition table
								'^Närings(?:värde|innehåll|deklaration)\b',
								'^Varav (?:mättat fett|mättade fettsyror|sockerarter)\b',
							],

						);
						if (defined $ignore_regexps{$ingredients_lc}) {
							foreach my $regexp (@{$ignore_regexps{$ingredients_lc}}) {
								if ($ingredient =~ compiled_regexp($regexp)) {

									$debug_ingredients and $log->debug(
										"unknown ingredient matches a phrase to ignore",
										{ingredient => $ingredient, regexp => $regexp}
									) if $log->is_debug();

									$skip_ingredient = 1;
									$ingredient_recognized = 1;
									last;
								}
							}
						}
					}

					if (not $ingredient_recognized) {
						# 2 ingredients separated by "and" ? -> split them in 2 ingredients
						# We split if we find at least 1 known ingredient
						# We might have some false positives as "and" could be part of processing
						if ($ingredient =~ /$and/i) {

							my $ingredient1 = $`;
							my $ingredient2 = $';

							$debug_ingredients
								and $log->debug(
								"parse_ingredient_text - and - whole ingredient >$ingredient< containing 'and' is still an unknown ingredient"
								) if $log->is_debug();

							# Create a copy of $ingredients1 and $ingredients2, as we will remove percents to $ingredientX,
							# but we will push $ingredientX_orig if it is a known ingredient after we remove the processing
							my $ingredient1_orig = $ingredient1;
							my $ingredient2_orig = $ingredient2;

							my $ingredients_recognized = 0;
							my @is_recognized;

							foreach ($ingredient1, $ingredient2) {
								# Remove percent
								$_ =~ s/${\compiled_regexp('\s' . $percent_or_quantity_regexp . '$')}//;

								# Check if we recognize the ingredient
								(undef, undef, undef, my $is_recognized)
									= parse_processing_from_ingredient($ingredients_lc, $_);

								push @is_recognized, $is_recognized;
								$ingredients_recognized += $is_recognized;
							}
							# Did we recognize one of the two ingredients?
							if ($ingredients_recognized >= 1) {
								$debug_ingredients
									and $log->debug("parse_ingredient_text - split $ingredient1 - $ingredient2")
									if $log->is_debug();
								$ingredient = $ingredient1_orig;
								$ingredient_id = canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $ingredient);
								unshift @ingredients, "$ingredient2_orig";
								# A percent or quantity already read for the whole name is not counted twice:
								# it goes to the first ingredient if it is known, otherwise to the second one
								# e.g. "Saumon kéta et/ou rose du Pacifique 8,10 %" -> 8.1% for the chum salmon only
								if ($is_recognized[0]) {
									$next_percent_or_quantity_ref = [undef, undef];
								}
								else {
									$next_percent_or_quantity_ref
										= [$percent_or_quantity_value, $percent_or_quantity_unit];
									$percent_or_quantity_value = undef;
									$percent_or_quantity_unit = undef;
								}
							}
							else {
								$debug_ingredients
									and $log->debug(
									"parse_ingredient_text - and - both ingredients of >$before< are unknown")
									if $log->is_debug();

							}
						}
					}
				}
			}

			if (not $skip_ingredient) {

				# If we have a parent ingredient, check if "parent ingredient + child ingredient" is a known ingredient
				# e.g. "vegetal oil (palm, rapeseed)" -> if we have "palm" as the child, try to transform it in "palm vegetal oil"

				if (defined $parent_ref) {

					# Generate the text for the canonicalized parent ingredient (so that we don't get percentages, labels etc. in it)
					my $parent_ingredient_text
						= display_taxonomy_tag($ingredients_lc, "ingredients", $parent_ref->{id});
					my $canonical_child_text = display_taxonomy_tag($ingredients_lc, "ingredients", $ingredient_id);

					my $known_child = exists_taxonomy_tag('ingredients', $ingredient_id);
					# A plant parent such as "huile végétale" may only compose with its children by its generic name:
					# "huile végétale (maïs)" -> "huile maïs"
					foreach my $parent_text (
						uniq(
							grep {length} (
								$parent_ingredient_text, _remove_dietary_words($ingredients_lc, $parent_ingredient_text)
							)
						)
						)
					{
						my $parent_plus_child_ingredient_text;
						my $parent_plus_canonical_child_text;

						if ($ingredients_lc eq "en") {
							# oil (palm) -> palm oil
							$parent_plus_child_ingredient_text = $ingredient . ' ' . $parent_text;
							$parent_plus_canonical_child_text = $canonical_child_text . ' ' . $parent_text;
						}
						else {
							# huile (palme) -> huile palme
							$parent_plus_child_ingredient_text = $parent_text . ' ' . $ingredient;
							$parent_plus_canonical_child_text = $parent_text . ' ' . $canonical_child_text;
						}

						# Check if the parent + child ingredient is a known ingredient
						my $exists_in_taxonomy;
						my $parent_plus_child_ingredient_id
							= canonicalize_taxonomy_tag($ingredients_lc, "ingredients",
							$parent_plus_child_ingredient_text,
							\$exists_in_taxonomy);

						next unless $exists_in_taxonomy;
						# The generic name of a plant parent must not turn a known child into the parent itself:
						# "bouillon" + "légumes" is the broth again, which says nothing about this ingredient.
						next
							if $known_child
							&& $parent_text ne $parent_ingredient_text
							&& $parent_plus_child_ingredient_id eq $parent_ref->{id};
						# Generated stopword variants must not change the meaning of an already known child.
						if (
							   not $known_child
							or is_a('ingredients', $parent_plus_child_ingredient_id, $ingredient_id)
							or _matches_declared_ingredient_name(
								$ingredients_lc, $parent_plus_child_ingredient_text,
								$parent_plus_child_ingredient_id
							)
							or _matches_declared_ingredient_name(
								$ingredients_lc,
								$parent_plus_canonical_child_text,
								$parent_plus_child_ingredient_id
							)
							)
						{
							$ingredient_id = $parent_plus_child_ingredient_id;
							$log->debug(
								"parse_ingredient_text - parent + child ingredient recognized",
								{
									parent => $parent_text,
									child => $ingredient,
									parent_plus_child_ingredient_text => $parent_plus_child_ingredient_text,
									parent_plus_child_ingredient_id => $parent_plus_child_ingredient_id
								}

							) if $log->is_debug();
							last;
						}
					}
				}

				# put back the roman numeral in parenthesis that was glued for the taxonomy lookup
				my $ingredient_text = $ingredient;
				foreach my $prefix (sort {length($b) <=> length($a)} keys %numeral_text) {
					last if $ingredient_text =~ s/^\Q$prefix\E/$numeral_text{$prefix}/;
				}

				# put back the decimal commas that were protected from list splitting
				# during preparsing (U+201A lower comma), so that the stored text keeps
				# the original comma of "2,3-diol" style names. The id of unknown
				# ingredients keeps the protected form: ids feed the tag fields, where
				# a comma would split one ingredient into two tags.
				$ingredient_text =~ s/\N{U+201A}/,/g;

				my %ingredient = (
					id => get_taxonomyid($ingredients_lc, $ingredient_id),
					text => $ingredient_text
				);

				my $is_additive_class = exists_taxonomy_tag("additives_classes", $ingredient{id});
				my $is_additive = exists_taxonomy_tag("additives", $ingredient{id});

				my $is_flattenable_additive_class
					= $is_additive_class
					&& $ingredient{id} ne "en:vitamins"
					&& $ingredient{id} ne "en:minerals"
					&& $ingredient{id} ne "en:amino-acids"
					&& $ingredient{id} ne "en:nucleotides"
					&& $ingredient{id} ne "en:other-nutritional-substances";

				if (defined $current_parser_additive_class && $is_additive) {
					$ingredient{additive_class} = $current_parser_additive_class;
				}

				my $is_in_taxonomy = exists_taxonomy_tag("ingredients", $ingredient_id) ? 1 : 0;
				$ingredient{is_in_taxonomy} = $is_in_taxonomy;

				if (defined $percent_or_quantity_value) {
					my ($percent, $quantity, $quantity_g, $quantity_ml)
						= get_ingredient_percent_or_quantity_and_normalized_quantity($ingredient_id,
						$percent_or_quantity_value, $percent_or_quantity_unit, $size);

					defined $percent and $ingredient{percent} = $percent + 0;
					defined $quantity and $ingredient{quantity} = $quantity;
					defined $quantity_g and $ingredient{quantity_g} = $quantity_g + 0;
					defined $quantity_ml and $ingredient{quantity_ml} = $quantity_ml + 0;
				}
				if (defined $fat_content_ref) {
					%ingredient = (%ingredient, %$fat_content_ref);
				}

				if (defined $origin) {
					$ingredient{origins} = $origin;
				}

				if (defined $vegan) {
					$ingredient{vegan} = $vegan;
				}
				if (defined $vegetarian) {
					$ingredient{vegetarian} = $vegetarian;
				}
				if (defined $size) {
					$ingredient{size} = $size;
				}

				if (defined $labels) {
					$ingredient{labels} = join(", ", uniq(split(/\s*,\s*/, $labels)));

					# If we have a label for the ingredient that indicates if it is vegan or not, override the value
					if ($labels =~ /\ben:vegan\b/) {
						$ingredient{vegan} = "yes";
						$ingredient{vegetarian} = "yes";
					}
					if ($labels =~ /\ben:vegetarian\b/) {
						$ingredient{vegetarian} = "yes";
					}
				}

				if (scalar @processings) {
					# TODO: we could keep the array of processings instead of creating a comma separated list
					# we should do it together with other fields like origins and labels, and provide backward compatibility
					# for API v3 and below
					$ingredient{processing} = join(',', @processings);
					# reset @processings because for "a and b" we don't want to reuse for b the same processing as a
					@processings = ();
				}

				if ($ingredient ne '') {

					# ingredients tags that are too long (greater than 1024, mongodb max index key size)
					# will cause issues for the mongodb ingredients_tags index, just drop them
					if (length($ingredient{id}) < 500) {
						# Only require recognizable children when protected compound-unit slashes
						# could flatten the class into unknown text, e.g. "mg/kg 1b306(i)".
						my $flatten_children = $is_flattenable_additive_class && $between ne '';
						if ($flatten_children && $between =~ /\N{U+2044}/) {
							$flatten_children = 0;
							foreach my $raw_chunk (split(/$separators/, $between)) {
								# $separators contains capturing groups, so split
								# also yields undef delimiter slots.
								next if not defined $raw_chunk;
								# copy: chunks aliased to split captures are read-only
								my $chunk = $raw_chunk;
								$chunk =~ s/^\s+|\s+$//g;
								next if $chunk eq '';

								my @candidate_chunks = ($chunk);
								if ($chunk =~ /$and/i) {
									push @candidate_chunks, ($`, $');
								}

								foreach my $candidate_chunk (@candidate_chunks) {
									$candidate_chunk =~ s/^\s+|\s+$//g;
									if (   $candidate_chunk =~ compiled_regexp('\s' . $percent_or_quantity_regexp . '$')
										&& $2 ne '')
									{
										$candidate_chunk = $`;
									}
									next if $candidate_chunk eq '';

									my $candidate_recognized
										= exists_taxonomy_entry($ingredients_lc, "additives", $candidate_chunk)
										|| exists_taxonomy_entry($ingredients_lc, "ingredients", $candidate_chunk);

									if ((not $candidate_recognized)
										and defined $ingredients_processing_regexps{$ingredients_lc})
									{
										(undef, undef, undef, $candidate_recognized)
											= parse_processing_from_ingredient($ingredients_lc, $candidate_chunk);
									}

									if ($candidate_recognized) {
										$flatten_children = 1;
										last;
									}
								}
								last if $flatten_children;
							}
						}
						if ($flatten_children) {
							$previous_parser_additive_class = $current_parser_additive_class;
							$started_additive_class_scope = 1;
							$current_parser_additive_class = $ingredient{id};
							if ((scalar @ingredients) == 0) {
								$analyze_ingredients_self->(
									$analyze_ingredients_self, $ingredients_ref, $parent_ref, $between_level, $between
								);
							}
						}
						else {

							push @{$ingredients_ref}, \%ingredient;

							if ($between ne '') {
								# Ingredient has sub-ingredients

								# we may have separated 2 ingredients:
								# e.g. "salt and acid (acid citric)" -> salt + acid
								# the sub ingredients only apply to the last ingredient

								if ((scalar @ingredients) == 0) {
									$ingredient{ingredients} = [];
									$analyze_ingredients_self->(
										$analyze_ingredients_self,
										$ingredient{ingredients},
										$ingredients_ref->[-1],
										$between_level, $between
									);
								}
							}
						}
					}
				}
			}

			$i++;
		}

		if ($after ne '') {
			$analyze_ingredients_self->($analyze_ingredients_self, $ingredients_ref, $parent_ref, $level, $after);
		}

		if ($started_additive_class_scope) {
			$current_parser_additive_class = $previous_parser_additive_class;
		}

	};

	$analyze_ingredients_function->($analyze_ingredients_function, $product_ref->{ingredients}, undef, 0, $text);

	$log->debug("ingredients: ", {ingredients => $product_ref->{ingredients}}) if $log->is_debug();

	# If the original text had newlines (e.g. cooking recipe with 1 ingredient per line), try parsing with newlines as separators
	# to see if we get a better recognition rate. If so, keep the new parse.
	# Some ingredient lists may have new lines in the middle of an ingredient, so we don't want to always parse with newlines as separators.
	if ($has_newlines) {
		# Save Parse A results
		my $parse_a_ingredients_ref = $product_ref->{ingredients};
		my $parse_a_specific_ingredients_ref = $product_ref->{specific_ingredients};

		# Reset specific ingredients, to their original value, as they may have been modified by Parse A
		# $parse_a_specific_ingredients_ref will be a reference to a different object
		# that will not be affected by Parse B.
		if (defined $original_specific_ingredients_ref) {
			$product_ref->{specific_ingredients} = $original_specific_ingredients_ref;
		}
		else {
			delete $product_ref->{specific_ingredients};
		}

		# Replace newlines with ", " for Parse B
		if (defined $product_ref->{ingredients_text}) {
			$product_ref->{ingredients_text} =~ s/(\r|\n)+/, /g;
		}
		if (defined $product_ref->{"ingredients_text_" . $ingredients_lc}) {
			$product_ref->{"ingredients_text_" . $ingredients_lc} =~ s/(\r|\n)+/, /g;
		}

		# Call recursively for Parse B
		parse_ingredients_text_service($product_ref, $updated_product_fields_ref, $errors_ref);

		# Calculate recognition rates
		my $rate_a = _calculate_recognition_rate($parse_a_ingredients_ref);
		my $rate_b = _calculate_recognition_rate($product_ref->{ingredients});

		$log->debug(
			"parse_ingredients_text_service - dual-parse comparison",
			{
				rate_a => $rate_a,
				rate_b => $rate_b,
				kept_parse => ($rate_b > $rate_a * 1.10) ? 'B' : 'A'
			}
		) if $log->is_debug();

		# Keep Parse B only if it's at least 10% better
		if ($rate_b <= $rate_a * 1.10) {
			# Restore Parse A
			$product_ref->{ingredients} = $parse_a_ingredients_ref;
			$product_ref->{specific_ingredients} = $parse_a_specific_ingredients_ref;
		}

		# Restore original ingredients_text
		if (defined $original_ingredients_text) {
			$product_ref->{ingredients_text} = $original_ingredients_text;
		}
		if (defined $original_ingredients_text_lc) {
			$product_ref->{"ingredients_text_" . $ingredients_lc} = $original_ingredients_text_lc;
		}
	}

	scale_specific_ingredients_percent_in_intermediate_products($product_ref);

	return;
}

=head2 extend_ingredients_service ( $product_ref, $updated_product_fields_ref, $errors_ref )

After the nested ingredients structure has been built with the parse_ingredients_text_service,
this service adds some properties to the ingredients:

- Origins, labels etc. that have been extracted from other fields
- Ciqual and Ecobalyse codes

=head3 Arguments

=head4 $product_ref

product object reference

=head4 $updated_product_fields_ref

reference to a hash of product fields that have been created or updated

=head4 $errors_ref

reference to an array of error messages

=cut

sub extend_ingredients_service ($product_ref, $updated_product_fields_ref, $errors_ref) {

	# Do nothing and return if we don't have the ingredients structure
	return if not defined $product_ref->{ingredients};

	# indicate that the service is modifying the "ingredients" structure
	$updated_product_fields_ref->{ingredients} = 1;

	# Add properties like origins from specific ingredients extracted from labels or the end of the ingredients list
	add_properties_from_specific_ingredients($product_ref);

	# Add Ciqual codes
	# Used in particular for ingredients estimation from nutrients
	assign_property_to_ingredients($product_ref);

	return;
}

=head2 flatten_sub_ingredients ( product_ref )

Flatten the nested list of ingredients.

=cut

sub flatten_sub_ingredients ($product_ref) {

	my $rank = 1;

	# The existing first level ingredients will be ranked
	my $first_level_ingredients_n = scalar @{$product_ref->{ingredients}};

	for (my $i = 0; $i < @{$product_ref->{ingredients}}; $i++) {

		# We will copy the sub-ingredients of an ingredient at the end of the ingredients array
		# and if they contain sub-ingredients themselves, they will be also processed with
		# this for loop.

		if (defined $product_ref->{ingredients}[$i]{ingredients}) {
			$product_ref->{ingredients}[$i]{has_sub_ingredients} = "yes";
			push @{$product_ref->{ingredients}}, @{clone $product_ref->{ingredients}[$i]{ingredients}};
		}
		if ($i < $first_level_ingredients_n) {
			# Add a rank for all first level ingredients
			$product_ref->{ingredients}[$i]{rank} = $rank++;
		}

		# Delete the sub-ingredients, as they have been pushed at the end of the list
		delete $product_ref->{ingredients}[$i]{ingredients};
	}
	return;
}

=head2 compute_ingredients_tags ( product_ref )

Go through the nested ingredients and:

Compute ingredients_original_tags and ingredients_tags.

Compute the total % of "leaf" ingredients (without sub-ingredients) with a specified %, and unspecified %.

- ingredients_with_specified_percent_n : number of "leaf" ingredients with a specified %
- ingredients_with_specified_percent_sum : % sum of "leaf" ingredients with a specified %
- ingredients_with_unspecified_percent_n
- ingredients_with_unspecified_percent_sum

=cut

sub compute_ingredients_tags ($product_ref) {

	# Delete ingredients related fields
	# They will be recreated, unless the ingredients list was deleted
	remove_fields(
		$product_ref,
		[
			"ingredients_hierarchy", "ingredients_tags",
			"ingredients_original_tags", "ingredients_n",
			"known_ingredients_n", "unknown_ingredients_n",
			"ingredients_n_tags", "ingredients_with_specified_percent_n",
			"ingredients_with_unspecified_percent_n", "ingredients_with_specified_percent_sum",
			"ingredients_with_unspecified_percent_sum"
		]
	);

	return if not defined $product_ref->{ingredients};

	$product_ref->{ingredients_tags} = [];
	$product_ref->{ingredients_original_tags} = [];

	$product_ref->{ingredients_with_specified_percent_n} = 0;
	$product_ref->{ingredients_with_unspecified_percent_n} = 0;
	$product_ref->{ingredients_with_specified_percent_sum} = 0;
	$product_ref->{ingredients_with_unspecified_percent_sum} = 0;

	# Traverse the ingredients tree, breadth first

	my @ingredients = @{$product_ref->{ingredients}};

	my $ingredients_n = 0;
	my $known_ingredients_n = 0;

	while (@ingredients) {

		my $ingredient_ref = shift @ingredients;

		push @{$product_ref->{ingredients_original_tags}}, $ingredient_ref->{id};

		# Count ingredients and unknown ingredients
		$ingredients_n += 1;
		$known_ingredients_n += $ingredient_ref->{is_in_taxonomy};

		if (defined $ingredient_ref->{ingredients}) {

			push @ingredients, @{$ingredient_ref->{ingredients}};
		}
		else {
			# Count specified percent only for ingredients that do not have sub ingredients
			if (defined $ingredient_ref->{percent}) {
				$product_ref->{ingredients_with_specified_percent_n} += 1;
				$product_ref->{ingredients_with_specified_percent_sum} += $ingredient_ref->{percent};
			}
			else {
				$product_ref->{ingredients_with_unspecified_percent_n} += 1;
				if (defined $ingredient_ref->{percent_estimate}) {
					$product_ref->{ingredients_with_unspecified_percent_sum} += $ingredient_ref->{percent_estimate};
				}
			}
		}
	}

	$product_ref->{ingredients_n} = $ingredients_n;
	$product_ref->{known_ingredients_n} = $known_ingredients_n;
	$product_ref->{unknown_ingredients_n} = $ingredients_n - $known_ingredients_n;

	# ingredients_original_tags contains the ingredients that are listed in the ingredients list
	# ingredients_tags also contains the parent ingredients (from the ingredients taxonomy)
	# Note: we used to also compute a field ingredients_hierarchy that contained exactly the same information as ingredients_tags
	# we now remove it, and the API will add it back for backward compatibility depending on API version

	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);

	$product_ref->{"ingredients_tags"} = [
		gen_ingredients_tags_hierarchy_taxonomy(
			$ingredients_lc, join(", ", @{$product_ref->{ingredients_original_tags}})
		)
	];

	if ($product_ref->{ingredients_text} ne "") {

		my $d = int(($product_ref->{ingredients_n} - 1) / 10);
		my $start = $d * 10 + 1;
		my $end = $d * 10 + 10;

		$product_ref->{ingredients_n_tags} = [$product_ref->{ingredients_n} . "", "$start" . "-" . "$end"];
		# ensure $product_ref->{ingredients_n} is last used as an int so that it is not saved as a strings
		$product_ref->{ingredients_n} += 0;
	}

	return;
}

=head2 extract_ingredients_from_text ( product_ref )

This function calls:

- parse_ingredients_text_service() to parse the ingredients text in the main language of the product
to extract individual ingredients and sub-ingredients

- compute_ingredients_percent_min_max_values() to create the ingredients array with nested sub-ingredients arrays

- compute_ingredients_tags() to create a flat array ingredients_original_tags and ingredients_tags (with parents)

- analyze_ingredients_service() to analyze ingredients to see the ones that are vegan, vegetarian, from palm oil etc.
and to compute the resulting value for the complete product

=cut

sub extract_ingredients_from_text ($product_ref, $services_ref = {}) {

	delete $product_ref->{ingredients_percent_analysis};

	foreach my $field ("allergens", "traces") {

		# temporary fields for allergens detected from ingredient list
		$product_ref->{$field . "_from_ingredients"} = "";
	}

	# The specific ingredients array will contain indications regarding the percentage,
	# origins, labels etc. of specific ingredients. Those information may come from:
	# - the origin of ingredients field ("origin")
	# - labels (e.g. "British eggs")
	# - the end of the list of the ingredients. e.g. "Origin of the rice: Thailand"

	$product_ref->{specific_ingredients} = [];

	# It is possible that we could have origins info listed without having ingredients listed
	# (also in unit tests)
	# so we fall back to the main language of the product in that case
	my $origin_lc = get_or_select_ingredients_lc($product_ref) || $product_ref->{lc};

	# Ingredients origins may be listed in the origin field
	# e.g. "Origin of the rice: Thailand."
	if (defined $product_ref->{"origin_" . $origin_lc}) {
		parse_origins_from_text($product_ref, $product_ref->{"origin_" . $origin_lc}, $origin_lc);
	}

	# Add specific ingredients from labels
	add_specific_ingredients_from_labels($product_ref);

	# Parse the ingredients list to extract individual ingredients and sub-ingredients
	# to create the ingredients array with nested sub-ingredients arrays

	parse_ingredients_text_service($product_ref, {}, []);

	remove_tag($product_ref, "misc", "en:estimated-ingredients-with-product-opener");
	remove_tag($product_ref, "misc", "en:estimated-ingredients-with-recipe-estimator");
	remove_tag($product_ref, "misc", "en:estimated-ingredients-with-recipe-estimator-glop");
	remove_tag($product_ref, "misc", "en:estimated-ingredients-with-recipe-estimator-scipy");
	remove_tag($product_ref, "misc", "en:estimated-ingredients-with-recipe-estimator-cvxpy");

	if (defined $product_ref->{ingredients}) {

		# - Add properties like origins from specific ingredients extracted from labels or the end of the ingredients list
		# - Obtain Ciqual codes ready for ingredients estimation from nutrients
		extend_ingredients_service($product_ref, {}, []);

		# Compute minimum and maximum percent ranges and percent estimates for each ingredient and sub ingredient

		# We can be passed an external percent estimate service to call in $services_ref
		my $ingredients_percent_estimated = 0;
		if (    (defined $services_ref->{estimate_ingredients_percent})
			and ($services_ref->{estimate_ingredients_percent} =~ /^recipe_estimator(_.+)?$/))
		{
			# Use the recipe estimator service
			my $services_url = $recipe_estimator_url;
			# Change the URL for the glop, scipy or cvxpy version of the recipe estimator if specified
			# /api/v3/estimate_recipe -> /api/v3/estimate_recipe_glop for the glop version, /api/v3/estimate_recipe_scipy for the scipy version, /api/v3/estimate_recipe_cvxpy for the cvxpy version
			$services_url .= $1 if defined $1;
			my $services_ref = undef;
			my $request_ref = {};
			$ingredients_percent_estimated
				= add_product_data_from_external_service($request_ref, $product_ref, $services_url, $services_ref,
				undef);
		}

		# IF we don't have an estimate_ingredients_percent service or if we had an error when calling it
		# we compute a simple estimate based on the legacy Product Opener algorithm
		if (not $ingredients_percent_estimated) {
			estimate_ingredients_percent_service($product_ref, {}, []);
			$product_ref->{estimate_ingredients_percent_service} = "product_opener";
			add_tag($product_ref, "misc", "en:estimated-ingredients-with-product-opener");
		}
		else {
			$product_ref->{estimate_ingredients_percent_service} = $services_ref->{estimate_ingredients_percent};
			my $service_name = $services_ref->{estimate_ingredients_percent};
			$service_name =~ s/_/-/g;
			add_tag($product_ref, "misc", "en:estimated-ingredients-with-" . $service_name);
		}
	}
	else {
		remove_fields(
			$product_ref,
			[
				# assign_property_to_ingredients - may have been introduced in previous version
				"ingredients_without_ciqual_codes",
				"ingredients_without_ciqual_codes_n",
			]
		);
	}

	# Keep the nested list of sub-ingredients, but also copy the sub-ingredients at the end for apps
	# that expect a flat list of ingredients

	compute_ingredients_tags($product_ref);

	# Analyze ingredients to see the ones that are vegan, vegetarian, from palm oil etc.
	# and compute the resulting value for the complete product

	analyze_ingredients_service($product_ref, {}, []);

	# Delete specific ingredients if empty
	if ((exists $product_ref->{specific_ingredients}) and (scalar @{$product_ref->{specific_ingredients}} == 0)) {
		delete $product_ref->{specific_ingredients};
	}

	# Delete allergens_from_ingredients and traces_from_ingredients if empty
	foreach my $field ("allergens", "traces") {
		if (    (exists $product_ref->{$field . "_from_ingredients"})
			and ($product_ref->{$field . "_from_ingredients"} eq ""))
		{
			delete $product_ref->{$field . "_from_ingredients"};
		}
	}

	return;
}

sub assign_property_to_ingredients ($product_ref) {
	# If the ingredient list is not defined, the function immediately returns
	return if not defined $product_ref->{ingredients};

	# ------------------------------------ PART 1 : Getting CIQUAL codes ------------------------------------ #
	# Retrieves a unique and sorted list of ingredients missing Ciqual codes
	my @ingredients_without_ciqual_codes = uniq(sort(get_missing_ciqual_codes($product_ref->{ingredients})));

	# Stores this list in the product under the key 'ingredients_without_ciqual_codes'
	$product_ref->{ingredients_without_ciqual_codes} = \@ingredients_without_ciqual_codes;

	# Also stores the total number of ingredients without Ciqual codes
	$product_ref->{ingredients_without_ciqual_codes_n} = @ingredients_without_ciqual_codes + 0.0;

	# ------------------------------------ PART 2 : Getting Ecobalyse ids ------------------------------------ #
	# Retrieves a unique and sorted list of ingredients missing Ecobalyse ids
	my @ingredients_without_ecobalyse_ids = uniq(sort(get_missing_ecobalyse_ids($product_ref->{ingredients})));

	# Stores this list in the product under the key 'ingredients_without_ecobalyse_ids'
	$product_ref->{ingredients_without_ecobalyse_ids} = \@ingredients_without_ecobalyse_ids;

	# Also stores the total number of ingredients without Ecobalyse ids
	$product_ref->{ingredients_without_ecobalyse_ids_n} = @ingredients_without_ecobalyse_ids + 0.0;

	return;
}

=head2 get_missing_ciqual_codes ($ingredients_ref)

Assign a ciqual_food_code or a ciqual_proxy_food_code to ingredients and sub ingredients.

=head3 Arguments

=head4 $ingredients_ref

reference to an array of ingredients

=head3 Return values

=head4 @ingredients_without_ciqual_codes

=cut

sub get_missing_ciqual_codes ($ingredients_ref) {
	my @ingredients_without_ciqual_codes = ();
	foreach my $ingredient_ref (@{$ingredients_ref}) {

		# Also add sub-ingredients
		if (defined $ingredient_ref->{ingredients}) {
			push(@ingredients_without_ciqual_codes, get_missing_ciqual_codes($ingredient_ref->{ingredients}));
		}

		# Assign a ciqual_food_code or a ciqual_proxy_food_code to the ingredient
		delete $ingredient_ref->{ciqual_food_code};
		delete $ingredient_ref->{ciqual_proxy_food_code};

		my $ciqual_food_code = get_inherited_property("ingredients", $ingredient_ref->{id}, "ciqual_food_code:en");
		if (defined $ciqual_food_code) {
			$ingredient_ref->{ciqual_food_code} = $ciqual_food_code;
		}
		else {
			my $ciqual_proxy_food_code
				= get_inherited_property("ingredients", $ingredient_ref->{id}, "ciqual_proxy_food_code:en");
			if (defined $ciqual_proxy_food_code) {
				$ingredient_ref->{ciqual_proxy_food_code} = $ciqual_proxy_food_code;
			}
			else {
				push(@ingredients_without_ciqual_codes, $ingredient_ref->{id});
			}
		}
	}

	return @ingredients_without_ciqual_codes;
}

=head2 get_missing_ecobalyse_ids ($ingredients_ref)

Assign a ecobalyse_id or a ecobalyse_proxy_id to ingredients and sub ingredients.

=head3 Arguments

=head4 $ingredients_ref

reference to an array of ingredients

=head3 Return values

=head4 @ingredients_without_ecobalyse_ids

=cut

sub get_missing_ecobalyse_ids ($ingredients_ref) {
	my @ingredients_without_ecobalyse_ids = ();
	foreach my $ingredient_ref (@{$ingredients_ref}) {

		# Also add sub-ingredients
		if (defined $ingredient_ref->{ingredients}) {
			push(@ingredients_without_ecobalyse_ids, get_missing_ecobalyse_ids($ingredient_ref->{ingredients}));
		}

		# Assign a ecobalyse_id or a ecoalyse_proxy_code to the ingredient
		# (remove the previous match, including its name and unit, as the new match may not have them)
		foreach my $prefix ("ecobalyse", "ecobalyse_proxy") {
			delete $ingredient_ref->{$prefix . $_} for qw(_id _name _unit);
		}

		# We are now looking for the appropriate ecobalyse id :
		# ecobalyse_origins_france_labels_organic (if the product comes from france, and is organic)
		# ecobalyse_origins_european-union_labels_organic (if the product comes from europe, and is organic)
		# ecobalyse_labels_organic (if the product is organic)
		# ecobalyse_origins_france (if the product comes from france)
		# ecobalyse_origins_en_europe_and_maghreb (if the product comes from Europe and Maghreb region)
		# ecobalyse_origins_en_france_overseas (if the product comes from France overseas, e.g. Guadeloupe)
		# ecobalyse (else)

		# List of suffixes
		my @suffixes = ();
		# If the ingredient is both organic and French...
		if (    (defined $ingredient_ref->{labels})
			and ($ingredient_ref->{labels} =~ /\ben:organic\b/)
			and (defined $ingredient_ref->{origins})
			and (get_geographical_area($ingredient_ref->{origins}) eq "fr"))
		{
			push @suffixes, "_labels_en_organic_origins_en_france";
			push @suffixes, "_labels_en_organic_origins_en_europe_and_maghreb";
		}
		# If the ingredient is both organic and European...
		if (    (defined $ingredient_ref->{labels})
			and ($ingredient_ref->{labels} =~ /\ben:organic\b/)
			and (defined $ingredient_ref->{origins})
			and (get_geographical_area($ingredient_ref->{origins}) eq "eu"))
		{
			push @suffixes, "_labels_en_organic_origins_en_europe_and_maghreb";
		}
		# If the ingredient is both organic and from France overseas...
		if (    (defined $ingredient_ref->{labels})
			and ($ingredient_ref->{labels} =~ /\ben:organic\b/)
			and (defined $ingredient_ref->{origins})
			and (get_geographical_area($ingredient_ref->{origins}) eq "france_overseas"))
		{
			push @suffixes, "_labels_en_organic_origins_en_france_overseas";
		}
		# If the ingredient is organic...
		if ((defined $ingredient_ref->{labels}) and ($ingredient_ref->{labels} =~ /\ben:organic\b/)) {
			push @suffixes, "_labels_en_organic";
		}
		# If the ingredient is French...
		if ((defined $ingredient_ref->{origins}) and (get_geographical_area($ingredient_ref->{origins}) eq "fr")) {
			push @suffixes, "_origins_en_france";
			push @suffixes, "_origins_en_europe_and_maghreb";
		}
		# If the ingredient is European...
		if ((defined $ingredient_ref->{origins}) and (get_geographical_area($ingredient_ref->{origins}) eq "eu")) {
			push @suffixes, "_origins_en_europe_and_maghreb";
		}
		# If the ingredient is from France overseas...
		if (    (defined $ingredient_ref->{origins})
			and (get_geographical_area($ingredient_ref->{origins}) eq "france_overseas"))
		{
			push @suffixes, "_origins_en_france_overseas";
		}
		push @suffixes, '';

		# First try an exact match, and then a proxy match
		my @prefixes = ("ecobalyse", "ecobalyse_proxy");
		# If the proxy comes from a closer level of the taxonomy than the exact match,
		# the proxy is more specific and is tried first
		# (e.g. en:chicken has a chicken breast proxy, and its parent en:poultry has an exact match:
		# en:chicken and its children like en:chicken-fillet should use the chicken breast proxy)
		my (undef, $exact_tagid)
			= get_inherited_property_and_matching_tag("ingredients", $ingredient_ref->{id}, "ecobalyse_id:en");
		my (undef, $proxy_tagid)
			= get_inherited_property_and_matching_tag("ingredients", $ingredient_ref->{id}, "ecobalyse_proxy_id:en");
		if (    (defined $exact_tagid)
			and (defined $proxy_tagid)
			and ($proxy_tagid ne $exact_tagid)
			and (is_a("ingredients", $proxy_tagid, $exact_tagid)))
		{
			@prefixes = ("ecobalyse_proxy", "ecobalyse");
		}
		my %base_tagids = (ecobalyse => $exact_tagid, ecobalyse_proxy => $proxy_tagid);
		foreach my $prefix (@prefixes) {
			# Loop through each suffix to retrieve ecobalyse code
			foreach my $suffix (@suffixes) {
				# Construct the property name using the prefix and suffix
				my $property_name = $prefix . $suffix . "_id" . ":en";

				# Attempt to retrieve the ecobalyse code for the current property name
				my ($ecobalyse_id, $matching_tagid)
					= get_inherited_property_and_matching_tag("ingredients", $ingredient_ref->{id}, $property_name);
				next if not defined $ecobalyse_id;

				# A label or origin variant is used only if it comes from the taxonomy level
				# that has the base match (without label and origin), or from a level below it.
				# Variants of parents above the base match are for a different product
				# (e.g. for organic rice flour, en:rice-flour has a base match but no organic variant:
				# we use the rice flour base match, and not the organic rice variant of the en:rice parent)
				# Without a base match (e.g. when the base match of the parents is blocked with an "undef"
				# value, as for foie gras), no variant is used.
				my $base_tagid = $base_tagids{$prefix};
				next if not defined $base_tagid;
				next
					if ($matching_tagid ne $base_tagid)
					and (not is_a("ingredients", $matching_tagid, $base_tagid));

				# Assign the ecobalyse code if found
				$ingredient_ref->{$prefix . "_id"} = $ecobalyse_id;
				# Also retrieve the corresponding French display name, from the same taxonomy level
				my $ecobalyse_name = get_property("ingredients", $matching_tagid, $prefix . $suffix . "_name:fr");
				$ingredient_ref->{$prefix . "_name"} = $ecobalyse_name if defined $ecobalyse_name;
				# and the unit, only for ingredients that are not in kg (e.g. L for spring water and wine)
				my $ecobalyse_unit = get_property("ingredients", $matching_tagid, $prefix . $suffix . "_unit:en");
				$ingredient_ref->{$prefix . "_unit"} = $ecobalyse_unit if defined $ecobalyse_unit;
				last;
			}
			# Exit the loop if a valid ecobalyse code was found
			last if defined $ingredient_ref->{$prefix . "_id"};
		}

		# If no ecobalyse code was found, add ingredient ID to list of missing codes
		if (not((defined $ingredient_ref->{ecobalyse_id}) or (defined $ingredient_ref->{ecobalyse_proxy_id}))) {
			push(@ingredients_without_ecobalyse_ids, $ingredient_ref->{id});
		}

	}
	return @ingredients_without_ecobalyse_ids;
}

=head2 get_geographical_area ($originid)

Retrieve the geographical area for ecobalyse. (NOTE : this is a first version that'll soon be improved)

=head3 Arguments

=head4 $originid

reference to the name of the country

=head3 Return values

=head4 $ecobalyse_area

"fr" (France), "eu" (Europe and Maghreb), "france_overseas" (France d'outre-mer) or "" (other / unknown)

=cut

sub get_geographical_area ($originid) {
	# Getting information about the country
	my $ecobalyse_area = "";
	my $ecobalyse_is_part_of_eu_result = get_inherited_property("countries", $originid, "ecobalyse_is_part_of_eu:en");
	if (defined $ecobalyse_is_part_of_eu_result
		&& $ecobalyse_is_part_of_eu_result eq "yes")
	{
		$ecobalyse_area = "eu";
	}
	if ($originid eq "en:france") {
		$ecobalyse_area = "fr";
	}
	# France overseas (France d'outre-mer, ROF in Ecobalyse): e.g. en:guadeloupe, en:reunion
	if (($originid eq "en:france-overseas") or (is_a("origins", $originid, "en:france-overseas"))) {
		$ecobalyse_area = "france_overseas";
	}

	return $ecobalyse_area;
}

=head2 estimate_ingredients_percent_service ( $product_ref, $updated_product_fields_ref, $errors_ref )

Compute minimum and maximum percent ranges and percent estimates for each ingredient and sub ingredient.

This function is a product service that can be run through ProductOpener::ApiProductServices

=head3 Arguments

=head4 $product_ref

product object reference

=head4 $updated_product_fields_ref

reference to a hash of product fields that have been created or updated

=head4 $errors_ref

reference to an array of error messages

=cut

sub estimate_ingredients_percent_service ($product_ref, $updated_product_fields_ref, $errors_ref) {

	# Do nothing and return if we don't have the ingredients structure
	return if not defined $product_ref->{ingredients};

	# Add a percent_max value for salt and sugar ingredients, based on the nutrition facts.
	add_percent_max_for_ingredients_from_nutrition_facts($product_ref);

	# Compute the min and max range for each ingredient
	if (compute_ingredients_percent_min_max_values(100, 100, $product_ref->{ingredients}) < 0) {

		# The computation yielded seemingly impossible values, delete the values
		delete_ingredients_percent_values($product_ref->{ingredients});
		$product_ref->{ingredients_percent_analysis} = -1;
	}
	else {
		$product_ref->{ingredients_percent_analysis} = 1;
	}

	remove_tag($product_ref, "misc", "en:some-ingredients-with-specified-percent");
	remove_tag($product_ref, "misc", "en:all-ingredients-with-specified-percent");
	remove_tag($product_ref, "misc", "en:at-least-5-ingredients-with-specified-percent");
	remove_tag($product_ref, "misc", "en:at-least-10-ingredients-with-specified-percent");

	# Count ingredients with specified percent
	my ($ingredients_n, $ingredients_with_specified_percent_n, $total_specified_percent)
		= count_ingredients_with_specified_percent($product_ref->{ingredients});
	if ($ingredients_with_specified_percent_n > 0) {
		add_tag($product_ref, "misc", "en:some-ingredients-with-specified-percent");
		if ($ingredients_with_specified_percent_n == $ingredients_n) {
			add_tag($product_ref, "misc", "en:all-ingredients-with-specified-percent");
		}
		if ($ingredients_with_specified_percent_n >= 5) {
			add_tag($product_ref, "misc", "en:at-least-5-ingredients-with-specified-percent");
			if ($ingredients_with_specified_percent_n >= 10) {
				add_tag($product_ref, "misc", "en:at-least-10-ingredients-with-specified-percent");
			}
		}
	}

	# Estimate the percent values for each ingredient for which we don't have a specified percent
	compute_ingredients_percent_estimates(100, $product_ref->{ingredients});

	# Indicate which fields were created or updated
	$updated_product_fields_ref->{ingredients} = 1;
	$updated_product_fields_ref->{ingredients_percent_analysis} = 1;

	return;
}

=head2 count_ingredients_with_specified_percent($product_ref)

Count ingredients with specified percent, including sub-ingredients.

=head3 Return values

=head4 $ingredients_n

Number of ingredients.

=head4 $ingredients_with_specified_percent_n

Number of ingredients with a specified percent value.

=head4 $total_specified_percent

Sum of the specified percent values.

Note: this can be greater than 100 if percent values are specified for ingredients and their sub ingredients.

=cut

sub count_ingredients_with_specified_percent ($ingredients_ref) {

	my ($ingredients_n, $ingredients_with_specified_percent_n, $total_specified_percent) = (0, 0, 0);

	if (defined $ingredients_ref) {
		foreach my $ingredient_ref (@{$ingredients_ref}) {
			$ingredients_n++;
			if (defined $ingredient_ref->{percent}) {
				$ingredients_with_specified_percent_n++;
				$total_specified_percent += $ingredient_ref->{percent};
			}
			if (defined $ingredient_ref->{ingredients}) {
				my (
					$sub_ingredients_n,
					$sub_ingredients_with_specified_percent_n,
					$sub_ingredients_total_specified_percent
				) = count_ingredients_with_specified_percent($ingredient_ref->{ingredients});
				$ingredients_n += $sub_ingredients_n;
				$ingredients_with_specified_percent_n += $sub_ingredients_with_specified_percent_n;
				$total_specified_percent += $sub_ingredients_total_specified_percent;
			}
		}
	}

	return ($ingredients_n, $ingredients_with_specified_percent_n, $total_specified_percent);
}

=head2 delete_ingredients_percent_values ( ingredients_ref )

This function deletes the percent_min and percent_max values of all ingredients.

It is called if the compute_ingredients_percent_min_max_values() encountered impossible
values (e.g. "Water, Sugar 80%" -> Water % should be greater than 80%, but the
total would be more than 100%)

The function is recursive to also delete values for sub-ingredients.

=cut

sub delete_ingredients_percent_values ($ingredients_ref) {

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		delete $ingredient_ref->{percent_min};
		delete $ingredient_ref->{percent_max};

		if (defined $ingredient_ref->{ingredients}) {
			delete_ingredients_percent_values($ingredient_ref->{ingredients});
		}
	}

	return;
}

=head2 compute_ingredients_percent_min_max_values ( total_min, total_max, ingredients_ref )

This function computes the possible minimum and maximum ranges for the percent
values of each ingredient and sub-ingredients.

Ingredients lists sometimes specify the percent value for some ingredients,
but usually not all. This functions computes minimum and maximum percent
values for all other ingredients.

Ingredients list are ordered by descending order of quantity.

This function is recursive and it calls itself for each ingredients with sub-ingredients.

=head3 Arguments

=head4 total_min - the minimum percent value of the total of all the ingredients in ingredients_ref

0 when the function is called on all ingredients of a product, but can be different than 0 if called on sub-ingredients of an ingredient that has a minimum value set.

=head4 total_max - the maximum percent value of all ingredients passed in ingredients_ref

100 when the function is called on all ingredients of a product, but can be different than 0 if called on sub-ingredients of an ingredient that has a maximum value set.

=head4 ingredient_ref : nested array of ingredients and sub-ingredients

=head3 Return values

=head4 Negative value - analysis error

The analysis encountered an impossible value.
e.g. "Flour, Sugar 80%": The % of Flour must be greated to the % of Sugar, but the sum would then be above 100%.

Or there were too many loops to analyze the values.

=head4 0 or positive value - analysis ok

The return value is the number of times we adjusted min and max values for ingredients and sub ingredients.

=cut

sub compute_ingredients_percent_min_max_values ($total_min, $total_max, $ingredients_ref) {

	init_percent_values($total_min, $total_max, $ingredients_ref);

	my $changed = 1;
	my $changed_total = 0;

	my $i = 0;

	while ($changed) {
		my $changed_max = set_percent_max_values($total_min, $total_max, $ingredients_ref);
		# bail out if there was an error / impossible values
		($changed_max < 0) and return -1;

		my $changed_min = set_percent_min_values($total_min, $total_max, $ingredients_ref);
		($changed_min < 0) and return -1;

		my $changed_sub_ingredients = set_percent_sub_ingredients($ingredients_ref);
		($changed_sub_ingredients < 0) and return -1;

		$changed = $changed_min + $changed_max + $changed_sub_ingredients;

		$changed_total += $changed;

		$i++;

		# bail out if we loop too much
		if ($i > 5) {

			$log->debug(
				"compute_ingredients_percent_min_max_values - too many loops, bail out",
				{
					ingredients_ref => $ingredients_ref,
					total_min => $total_min,
					total_max => $total_max,
					changed_total => $changed_total
				}
			) if $log->is_debug();
			return -1;
		}
	}

	$log->debug(
		"compute_ingredients_percent_min_max_values - done",
		{
			ingredients_ref => $ingredients_ref,
			total_min => $total_min,
			total_max => $total_max,
			changed_total => $changed_total
		}
	) if $log->is_debug();

	return $changed_total;
}

=head2 init_percent_values($total_min, $total_max, $ingredients_ref)

Initialize the percent, percent_min and percent_max value for each ingredient in list.

$ingredients_ref is the list of ingredients (as hash), where parsed percent are already set.

$total_min and $total_max might be set if we have a parent ingredient and are parsing a sub list.

When a percent is specifically set, use this value for percent_min and percent_max.

Warning: percent listed for sub-ingredients can be absolute (e.g. "Sugar, fruits 40% (pear 30%, apple 10%)")
or they can be relative to the parent ingredient (e.g. "Sugar, fruits 40% (pear 75%, apple 25%)".
We try to detect those cases and rescale the percent accordingly.

Otherwise use 0 for percent_min and total_max for percent_max.

=cut

sub init_percent_values ($total_min, $total_max, $ingredients_ref) {
	# Set maximum percentages if defined in the taxonomy (only do this for top-level ingredients)
	if ($total_max == 100) {
		set_percent_max_from_taxonomy($ingredients_ref);
	}

	# Determine if percent listed are absolute (default) or relative to a parent ingredient

	# Check if all ingredients have a set quantity
	# and compute the sum of all percents and quantities

	my $percent_sum = 0;
	my $all_ingredients_have_a_set_percent = 1;
	my $quantity_sum = 0;
	my $all_ingredients_have_a_set_quantity = 1;
	foreach my $ingredient_ref (@{$ingredients_ref}) {
		if (defined $ingredient_ref->{percent}) {
			$percent_sum += $ingredient_ref->{percent};
		}
		else {
			$all_ingredients_have_a_set_percent = 0;
		}

		if (defined $ingredient_ref->{quantity_g}) {
			$quantity_sum += $ingredient_ref->{quantity_g};
		}
		else {
			$all_ingredients_have_a_set_quantity = 0;
		}
	}

	my $percent_mode;

	# If the parent ingredient percent is known (total_min = total_max)
	# and we have set quantity for all ingredients,
	# we will need to scale the quantities to get actual percent values
	# This is the case in particular for recipes that can be specified in grams with a total greater than 100g
	# So we start supposing it's grams (as if it's percent it will also work).

	# In scale_percents or scale_grams mode, the percent/quantity sum must be greater than 0
	if (($total_min == $total_max) and ($all_ingredients_have_a_set_percent) and ($percent_sum > 0)) {
		$percent_mode = "scale_percents";
	}
	elsif (($total_min == $total_max) and ($all_ingredients_have_a_set_quantity) and ($quantity_sum > 0)) {
		$percent_mode = "scale_grams";
	}
	elsif ($percent_sum > $total_max) {
		$percent_mode = "relative";    # percents are relative to the parent ingredient
	}
	else {
		$percent_mode = "absolute";    # percents are absolute (relative to the whole product)
	}

	$log->debug(
		"init_percent_values - percent mode",
		{
			percent_mode => $percent_mode,
			ingredients_ref => $ingredients_ref,
			total_min => $total_min,
			total_max => $total_max,
			percent_sum => $percent_sum,
			all_ingredients_have_a_set_percent => $all_ingredients_have_a_set_percent,
			quantity_sum => $quantity_sum,
			all_ingredients_have_a_set_quantity => $all_ingredients_have_a_set_quantity,
		}
	) if $log->is_debug();

	# Go through each ingredient to set percent_min, percent_max, and if we can an absolute percent

	foreach my $ingredient_ref (@{$ingredients_ref}) {
		if (   ((defined $ingredient_ref->{percent}) and ($ingredient_ref->{percent} > 0))
			or ($percent_mode eq "scale_grams"))
		{
			# There is a specified percent for the ingredient (or we can derive it from grams)

			if ($percent_mode eq "scale_percents") {
				# The parent percent is known, and we have set values for the percent of all ingredients
				# We can scale the percent of the ingredients so that their sum matches the parent percent
				my $percent = $ingredient_ref->{percent} * $total_max / $percent_sum;
				$ingredient_ref->{percent} = $percent;
				$ingredient_ref->{percent_min} = $percent;
				$ingredient_ref->{percent_max} = $percent;
			}
			elsif ($percent_mode eq "scale_grams") {
				# Convert gram values to percent
				my $percent = $ingredient_ref->{quantity_g} * $total_max / $quantity_sum;
				$ingredient_ref->{percent} = $percent;
				$ingredient_ref->{percent_min} = $percent;
				$ingredient_ref->{percent_max} = $percent;
			}
			elsif (($percent_mode eq "absolute") or ($total_min == $total_max)) {
				# We can assign an absolute percent to the ingredient because
				# 1. the percent mode is absolute
				# or 2. we have a specific percent for the parent ingredient
				# so we can rescale the relative percent of the ingredient to make it absolute
				my $percent
					= ($percent_mode eq "absolute")
					? $ingredient_ref->{percent}
					: $ingredient_ref->{percent} * $total_max / 100;
				$ingredient_ref->{percent} = $percent;
				$ingredient_ref->{percent_min} = $percent;
				$ingredient_ref->{percent_max} = $percent;
			}
			else {
				# The percent mode is relative and we do not have a specific percent for the parent ingredient
				# We cannot compute an absolute percent for the ingredient, but we can apply the relative percent
				# to percent_min and percent_max
				$ingredient_ref->{percent_min} = $ingredient_ref->{percent} * $total_min / 100;
				$ingredient_ref->{percent_max} = $ingredient_ref->{percent} * $total_max / 100;
				# The absolute percent is unknown, delete it
				delete $ingredient_ref->{percent};
			}
		}
		else {
			if (not defined $ingredient_ref->{percent_min}) {
				$ingredient_ref->{percent_min} = 0;
			}
			if ((not defined $ingredient_ref->{percent_max}) or ($ingredient_ref->{percent_max} > $total_max)) {
				$ingredient_ref->{percent_max} = $total_max;
			}
		}
	}

	$log->debug("init_percent_values - result", {ingredients_ref => $ingredients_ref}) if $log->is_debug();

	return;
}

=head2 set_percent_max_from_taxonomy ( ingredients_ref )

Set the percentage maximum for ingredients like flavouring where this is defined
on the Ingredients taxonomy. The percent_max will not be applied in the following cases:

 - if applying the percent_max would mean that it is not possible for the ingredient
   total to add up to 100%
 - If a later ingredient has a higher percentage than the percent_max of the restricted ingredient

=cut

sub set_percent_max_from_taxonomy ($ingredients_ref) {
	# Exit if the first ingredient is constrained
	if (!@{$ingredients_ref}
		|| defined get_inherited_property("ingredients", $ingredients_ref->[0]{id}, "percent_max:en"))
	{
		return;
	}

	# Loop backwards through ingredients, checking that we don't set a percent_max that
	# would be lower than the defined percentage of any ingredient that comes afterwards
	my $highest_later_percent = 0;
	for (my $index = scalar @{$ingredients_ref} - 1; $index > 0; $index--) {
		my $ingredient = $ingredients_ref->[$index];
		my $current_percent = $ingredient->{percent};
		if (defined $current_percent) {
			if ($current_percent > $highest_later_percent) {
				$highest_later_percent = $current_percent;
			}
		}
		else {
			# See if taxonomy defines a maximum percent
			my $percent_max = get_inherited_property("ingredients", $ingredient->{id}, "percent_max:en");
			if (defined $percent_max and $percent_max >= $highest_later_percent) {
				# Maximum percantage for ingredients like flavourings
				$ingredient->{percent_max} = $percent_max;
			}
		}
	}

	# Loop forwards through the ingredients to make sure that the maximum
	# does not limit preceding ingredients where percent is specified
	my $remaining_percent = 100;
	for my $ingredient (@{$ingredients_ref}) {
		my $defined_percent = $ingredient->{percent};
		if (!defined $defined_percent) {
			my $percent_max = $ingredient->{percent_max};
			if (defined $percent_max && $percent_max < $remaining_percent) {
				delete $ingredient->{percent_max};
			}
			last;
		}
		else {
			$remaining_percent = $remaining_percent - $defined_percent;
		}
	}

	return;
}

sub set_percent_max_values ($total_min, $total_max, $ingredients_ref) {

	my $changed = 0;

	my $current_max = $total_max;
	my $sum_of_mins_before = 0;
	my $sum_of_maxs_before = 0;

	my $i = 0;
	my $n = scalar @{$ingredients_ref};

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		$i++;

		# The max of an ingredient must be lower or equal to
		# the max of the ingredient that appear before.
		if ($ingredient_ref->{percent_max} > $current_max) {
			$ingredient_ref->{percent_max} = $current_max;
			$changed++;
		}
		else {
			$current_max = $ingredient_ref->{percent_max};
		}

		# The max of an ingredient must be lower or equal to
		# the total max minus the sum of the minimums of all
		# other ingredients

		my $sum_of_mins_after = 0;
		for (my $j = $i; $j < $n; $j++) {
			$sum_of_mins_after += $ingredients_ref->[$j]{percent_min};
		}
		my $max_percent_max = $total_max - $sum_of_mins_before - $sum_of_mins_after;

		if (($max_percent_max >= 0) and ($ingredient_ref->{percent_max} > $max_percent_max)) {
			$ingredient_ref->{percent_max} = $max_percent_max;
			$changed++;
		}

		# For lists like  "Beans (52%), Tomatoes (33%), Water, Sugar, Cornflour, Salt, Spirit Vinegar"
		# we can set a maximum on Sugar, Cornflour etc. that takes into account that all ingredients
		# that appear before will have an higher quantity.
		# e.g. the percent max of Water to be set to 100 - 52 -33 = 15%
		# the max of sugar to be set to 15 / 2 = 7.5 %
		# the max of cornflour to be set to 15 / 3 etc.

		if ($i > 2) {    # This rule applies to the third ingredient and ingredients after
						 # We check that the current ingredient + the ingredient before it have a max
						 # inferior to the ingredients before, divided by 2.
						 # Then we do the same with 3 ingredients instead of 2, then 4 etc.
			for (my $j = 2; $j + 1 < $i; $j++) {
				my $max = $total_max - $sum_of_mins_before;
				for (my $k = $j; $k + 1 < $i; $k++) {
					$max += $ingredients_ref->[$i - $k]{percent_min};
				}
				$max = $max / $j;
				if ($ingredient_ref->{percent_max} > $max + 0.1) {
					$ingredient_ref->{percent_max} = $max;
					$changed++;
				}
			}
		}

		# The min of an ingredient must be greater or equal to
		# the total min minus the sum of the maximums of all
		# ingredients that appear before, divided by the number of
		# ingredients that appear after + the current ingredient

		my $min_percent_min = ($total_min - $sum_of_maxs_before) / (1 + $n - $i);

		if ($ingredient_ref->{percent_min} < $min_percent_min - 0.1) {

			# Bail out if the values are not possible
			if (($min_percent_min > $total_min) or ($min_percent_min > $ingredient_ref->{percent_max})) {
				$log->debug(
					"set_percent_max_values - impossible value, bail out",
					{
						ingredients_ref => $ingredients_ref,
						total_min => $total_min,
						min_percent_min => $min_percent_min
					}
				) if $log->is_debug();
				return -1;
			}

			$ingredient_ref->{percent_min} = $min_percent_min;
			$changed++;
		}

		$sum_of_mins_before += $ingredient_ref->{percent_min};
		$sum_of_maxs_before += $ingredient_ref->{percent_max};
	}

	return $changed;
}

sub set_percent_min_values ($total_min, $total_max, $ingredients_ref) {

	my $changed = 0;

	my $current_min = 0;
	my $sum_of_mins_after = 0;
	my $sum_of_maxs_after = 0;

	my $i = 0;
	my $n = scalar @{$ingredients_ref};

	foreach my $ingredient_ref (reverse @{$ingredients_ref}) {

		$i++;

		# The min of an ingredient must be greater or equal to the mean of the
		# ingredient that appears after.
		if ($ingredient_ref->{percent_min} < $current_min) {
			$ingredient_ref->{percent_min} = $current_min;
			$changed++;
		}
		else {
			$current_min = $ingredient_ref->{percent_min};
		}

		# The max of an ingredient must be lower or equal to
		# the total max minus the sum of the minimums of all
		# the ingredients after, divided by the number of
		# ingredients that appear before + the current ingredient

		my $max_percent_max = ($total_max - $sum_of_mins_after) / (1 + $n - $i);

		if ($ingredient_ref->{percent_max} > $max_percent_max + 0.1) {

			# Bail out if the values are not possible
			if (($max_percent_max > $total_max) or ($max_percent_max < $ingredient_ref->{percent_min})) {
				$log->debug(
					"set_percent_max_values - impossible value, bail out",
					{
						ingredients_ref => $ingredients_ref,
						total_min => $total_min,
						max_percent_max => $max_percent_max
					}
				) if $log->is_debug();
				return -1;
			}

			$ingredient_ref->{percent_max} = $max_percent_max;
			$changed++;
		}

		# The min of the ingredient must be greater or equal
		# to the total min minus the sum of the maximums of all the other ingredients

		my $sum_of_maxs_before = 0;
		for (my $j = 0; $j < ($n - $i); $j++) {
			$sum_of_maxs_before += $ingredients_ref->[$j]{percent_max};
		}
		my $min_percent_min = $total_min - $sum_of_maxs_before - $sum_of_maxs_after;

		if (($min_percent_min > 0) and ($ingredient_ref->{percent_min} < $min_percent_min - 0.1)) {

			# Bail out if the values are not possible
			if (($min_percent_min > $total_min) or ($min_percent_min > $ingredient_ref->{percent_max})) {
				$log->debug(
					"set_percent_max_values - impossible value, bail out",
					{
						ingredients_ref => $ingredients_ref,
						total_min => $total_min,
						min_percent_min => $min_percent_min
					}
				) if $log->is_debug();
				return -1;
			}

			$ingredient_ref->{percent_min} = $min_percent_min;
			$changed++;
		}

		$sum_of_mins_after += $ingredient_ref->{percent_min};
		$sum_of_maxs_after += $ingredient_ref->{percent_max};
	}

	return $changed;
}

# Compare 2 percent values, allowing for floating point errors (relative tolerance, as some values can be very small)
sub percent_values_are_equal ($value1, $value2) {
	return 0 if ((not defined $value1) or (not defined $value2));
	return (abs($value1 - $value2) <= 1e-9 * (abs($value1) + abs($value2)));
}

sub set_percent_sub_ingredients ($ingredients_ref) {

	my $changed = 0;

	my $i = 0;
	my $n = scalar @{$ingredients_ref};

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		$i++;

		if (defined $ingredient_ref->{ingredients}) {

			# Set values for sub-ingredients from ingredient values

			# The sub-ingredients values are re-initialized by init_percent_values() each time,
			# and the same min / max adjustments are then made again, so the number of changes
			# returned is never 0 for some lists (e.g. fixed percents that are not in decreasing order,
			# or floating point errors when the percents of all sub-ingredients are specified).
			# To make sure the computation converges, we count only the sub-ingredients
			# that have different min / max values than before.
			my @previous_values = map {[$_->{percent_min}, $_->{percent_max}]} @{$ingredient_ref->{ingredients}};

			my $changed_sub_ingredients = compute_ingredients_percent_min_max_values(
				$ingredient_ref->{percent_min},
				$ingredient_ref->{percent_max},
				$ingredient_ref->{ingredients}
			);

			if ($changed_sub_ingredients < 0) {
				$changed += $changed_sub_ingredients;
			}
			else {
				my $j = 0;
				foreach my $sub_ingredient_ref (@{$ingredient_ref->{ingredients}}) {
					my ($previous_min, $previous_max) = @{$previous_values[$j++]};
					if (   (not percent_values_are_equal($previous_min, $sub_ingredient_ref->{percent_min}))
						or (not percent_values_are_equal($previous_max, $sub_ingredient_ref->{percent_max})))
					{
						$changed++;
					}
				}
			}

			# Set values for ingredient from sub-ingredients values

			my $total_min = 0;
			my $total_max = 0;

			foreach my $sub_ingredient_ref (@{$ingredient_ref->{ingredients}}) {

				$total_min += $sub_ingredient_ref->{percent_min};
				$total_max += $sub_ingredient_ref->{percent_max};
			}

			if ($ingredient_ref->{percent_min} < $total_min - 0.1) {
				$ingredient_ref->{percent_min} = $total_min;
				$changed++;
			}
			if ($ingredient_ref->{percent_max} > $total_max + 0.1) {
				$ingredient_ref->{percent_max} = $total_max;
				$changed++;
			}

			$log->debug("set_percent_sub_ingredients", {ingredient_ref => $ingredient_ref, changed => $changed})
				if $log->is_debug();

		}
	}

	return $changed;
}

=head2 compute_ingredients_percent_estimates ( total, ingredients_ref )

This function computes a possible estimate for the percent values of each ingredient and sub-ingredients.

The sum of all estimates must be 100%, and the estimates try to match the min and max constraints computed previously with the compute_ingredients_percent_min_max_values() function.

=head3 Arguments

=head4 total - the total of all the ingredients in ingredients_ref

100 when the function is called on all ingredients of a product, but can be different than 100 if called on sub-ingredients of an ingredient.

=head4 ingredient_ref : nested array of ingredients and sub-ingredients

=head3 Return values

=cut

sub compute_ingredients_percent_estimates ($total, $ingredients_ref) {

	my $current_total = 0;
	my $i = 0;
	my $n = scalar(@{$ingredients_ref});

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		$i++;

		# Last ingredient?
		if ($i == $n) {
			$ingredient_ref->{percent_estimate} = $total - $current_total;
		}
		# Specified percent
		elsif (defined $ingredient_ref->{percent}) {
			if ($ingredient_ref->{percent} <= $total - $current_total) {
				$ingredient_ref->{percent_estimate} = $ingredient_ref->{percent};
			}
			else {
				$ingredient_ref->{percent_estimate} = $total - $current_total;
			}
		}
		else {

			# Take the middle of the possible range

			my $max = $total - $current_total;
			my $min = 0;
			if ((defined $ingredient_ref->{percent_max}) and ($ingredient_ref->{percent_max} < $max)) {
				$max = $ingredient_ref->{percent_max};
			}
			if (defined $ingredient_ref->{percent_min}) {
				$min = $ingredient_ref->{percent_min};
			}
			$ingredient_ref->{percent_estimate} = ($max + $min) / 2;
		}

		$current_total += $ingredient_ref->{percent_estimate};

		if (defined $ingredient_ref->{ingredients}) {
			compute_ingredients_percent_estimates($ingredient_ref->{percent_estimate}, $ingredient_ref->{ingredients});
		}
	}

	$log->debug("compute_ingredients_percent_estimates - done", {ingredients_ref => $ingredients_ref})
		if $log->is_debug();
	return;
}

=head2 analyze_ingredients_service ( $product_ref, $updated_product_fields_ref, $errors_ref )

Analyzes ingredients to see the ones that are vegan, vegetarian, from palm oil etc.
and computes the resulting value for the complete product.

The results are overridden by labels like "Vegan", "Vegetarian" or "Palm oil free"

Results are stored in the ingredients_analysis_tags array.

This function is a product service that can be run through ProductOpener::ApiProductServices

=head3 Arguments

=head4 $product_ref

product object reference

=head4 $updated_product_fields_ref

reference to a hash of product fields that have been created or updated

=head4 $errors_ref

reference to an array of error messages

=cut

sub analyze_ingredients_service ($product_ref, $updated_product_fields_ref, $errors_ref) {

	# Delete any existing values for the ingredients analysis fields
	delete $product_ref->{ingredients_analysis};
	delete $product_ref->{ingredients_analysis_tags};

	# and indicate that the service is creating or updatiing them
	$updated_product_fields_ref->{ingredients_analysis} = 1;
	$updated_product_fields_ref->{ingredients_analysis_tags} = 1;

	my @properties = ("from_palm_oil", "vegan", "vegetarian");
	my %properties_unknown_tags = (
		"from_palm_oil" => "en:palm-oil-content-unknown",
		"vegan" => "en:vegan-status-unknown",
		"vegetarian" => "en:vegetarian-status-unknown",
	);

	# Structure to store the result of the ingredient analysis for each property
	my $ingredients_analysis_properties_ref = {};

	# Store the lists of ingredients that resulted in a product being non vegetarian/vegan/palm oil free
	my $ingredients_analysis_ref = {};

	if ((defined $product_ref->{ingredients}) and ((scalar @{$product_ref->{ingredients}}) > 0)) {

		foreach my $property (@properties) {

			# Ingredient values for the property
			my %values = ();

			# Traverse the ingredients tree, breadth first

			my @ingredients = @{$product_ref->{ingredients}};
			my $ingredients_n = 0;

			while (@ingredients) {

				# Remove and process the first ingredient
				my $ingredient_ref = shift @ingredients;
				my $ingredientid = $ingredient_ref->{id};

				# Add sub-ingredients at the beginning of the ingredients array
				if (defined $ingredient_ref->{ingredients}) {

					unshift @ingredients, @{$ingredient_ref->{ingredients}};
				}

				# We may already have a value. e.g. for "matières grasses d'origine végétale" or "gélatine (origine végétale)"
				my $value = $ingredient_ref->{$property};

				if (not defined $value) {

					$value = get_inherited_property("ingredients", $ingredientid, $property . ":en");

					if (defined $value) {
						$ingredient_ref->{$property} = $value;
					}
					else {
						if (not(exists_taxonomy_tag("ingredients", $ingredientid))) {
							$values{unknown_ingredients} or $values{unknown_ingredients} = [];
							push @{$values{unknown_ingredients}}, $ingredientid;
						}

						# additives classes in ingredients are functions of a more specific ingredient
						# if we don't have a property value for the ingredient class
						# then ignore the additive class instead of considering the property undef
						elsif (exists_taxonomy_tag("additives_classes", $ingredientid)) {
							$value = "ignore";
							#$ingredient_ref->{$property} = $value;
						}
					}
				}

				# if the property value is undef or "maybe" and the ingredient has sub-ingredients,
				# we ignore the ingredient and only look at its sub-ingredients (already added)
				# e.g. "Vegetable oil (rapeseed oil, ...)""
				if (    ((not defined $value) or ($value eq "maybe"))
					and (defined $ingredient_ref->{ingredients}))
				{
					$value = "ignore";
				}

				not defined $value and $value = "undef";

				defined $values{$value} or $values{$value} = [];
				push @{$values{$value}}, $ingredientid;

				# print STDERR "ingredientid: $ingredientid - property: $property - value: $value\n";
				$ingredients_n++;
			}

			# Compute the resulting property value for the product
			my $property_value;

			if ($property =~ /^from_/) {

				my $from_what = $';
				my $from_what_with_dashes = $from_what;
				$from_what_with_dashes =~ s/_/-/g;

				# For properties like from_palm, one positive ingredient triggers a positive result for the whole product
				# We assume that all the positive ingredients have been marked as yes or maybe in the taxonomy
				# So all known ingredients without a value for the property are assumed to be negative

				# value can can be "ignore"

				my $unknown_but_not_ignore_ingredients_n
					= (defined $values{unknown_ingredients} ? scalar(@{$values{unknown_ingredients}}) : 0)
					- (defined $values{ignore} ? scalar(@{$values{ignore}}) : 0);

				if (defined $values{yes}) {
					# One yes ingredient -> yes for the whole product
					$property_value = "en:" . $from_what_with_dashes;    # en:palm-oil
					$ingredients_analysis_ref->{$property_value} = $values{yes};
				}
				elsif (defined $values{maybe}) {
					# One maybe ingredient -> maybe for the whole product
					$property_value = "en:may-contain-" . $from_what_with_dashes;    # en:may-contain-palm-oil
					$ingredients_analysis_ref->{$property_value} = $values{maybe};
				}
				# If some ingredients are not recognized, there is a possibility that they could be palm oil or contain palm oil
				# As there are relatively few ingredients with palm oil, we assume we are able to recognize them with the taxonomy
				# and that unrecognized ingredients do not contain palm oil.
				# --> We mark the product as palm oil free
				# Exception: If there are lots of unrecognized ingredients though (e.g. more than 1 third), it may be that the ingredients list
				# is bogus (e.g. OCR errors) and the likelyhood of missing a palm oil ingredient increases.
				# --> In this case, we mark the product as palm oil content unknown
				# Note: we substract ignore ingredients from the total count
				elsif ($unknown_but_not_ignore_ingredients_n > 0) {
					# Some ingredients were not recognized
					my $unknown_rate = $unknown_but_not_ignore_ingredients_n / $ingredients_n;

					$log->debug(
						"analyze_ingredients - unknown ingredients",
						{
							unknown_ingredients_n => (scalar @{$values{unknown_ingredients}}),
							unknown_but_not_ignore_ingredients_n => $unknown_but_not_ignore_ingredients_n,
							ingredients_n => $ingredients_n,
							unknown_rate => $unknown_rate,
						}
					) if $log->is_debug();
					# for palm-oil, as there are few products containing it, we consider status to be unknown only if there is more than 30% unknown ingredients (which may indicates bogus ingredient list, eg. OCR errors)
					if (($from_what_with_dashes eq "palm-oil") and ($unknown_rate <= 0.3)) {
						$property_value = "en:" . $from_what_with_dashes . "-free";    # en:palm-oil-free
					}
					else {
						$property_value = $properties_unknown_tags{$property};    # en:palm-oil-content-unknown
					}
					# In all cases, keep track of the unknown ingredients
					$ingredients_analysis_ref->{$properties_unknown_tags{$property}} = $values{unknown_ingredients};
				}
				else {
					# no yes, maybe or unknown ingredients
					$property_value = "en:" . $from_what_with_dashes . "-free";    # en:palm-oil-free
				}
			}
			else {

				# For properties like vegan or vegetarian, one negative ingredient triggers a negative result for the whole product
				# Known ingredients without a value for the property: we do not make any assumption
				# We assume that all the positive ingredients have been marked as yes or maybe in the taxonomy
				# So all known ingredients without a value for the property are assumed to be negative

				if (defined $values{no}) {
					# One no ingredient -> no for the whole product
					$property_value = "en:non-" . $property;    # en:non-vegetarian
					$ingredients_analysis_ref->{$property_value} = $values{no};
				}
				elsif (defined $values{"undef"}) {
					# Some ingredients were not recognized or we do not have a property value for them
					$property_value = $properties_unknown_tags{$property};    # en:vegetarian-status-unknown
					$ingredients_analysis_ref->{$property_value} = $values{"undef"};
				}
				elsif (defined $values{maybe}) {
					# One maybe ingredient -> maybe for the whole product
					$property_value = "en:maybe-" . $property;    # en:maybe-vegetarian
					$ingredients_analysis_ref->{$property_value} = $values{maybe};
				}
				else {
					# all ingredients known and with a value, no no or maybe value -> yes
					$property_value = "en:" . $property;    # en:vegetarian
				}

				# In all cases, keep track of unknown ingredients so that we can display unknown ingredients
				# even if some ingredients also triggered non-vegan or non-vegetarian
				if (defined $values{"undef"}) {
					$ingredients_analysis_ref->{$properties_unknown_tags{$property}} = $values{"undef"};
				}
			}

			$property_value =~ s/_/-/g;

			$ingredients_analysis_properties_ref->{$property} = $property_value;
		}
	}

	# Apply labels overrides
	# also apply labels overrides if we don't have ingredients at all
	if (has_tag($product_ref, "labels", "en:palm-oil-free")) {
		# Labeled as palm oil free, but has a palm oil containing ingredient
		# Set to may-contain as a heads up to double-check
		if (    (defined $ingredients_analysis_properties_ref->{from_palm_oil})
			and ($ingredients_analysis_properties_ref->{from_palm_oil} eq "en:palm-oil"))
		{
			$ingredients_analysis_properties_ref->{from_palm_oil} = "en:may-contain-palm-oil";
		}
		else {
			$ingredients_analysis_properties_ref->{from_palm_oil} = "en:palm-oil-free";
		}
	}

	if (has_tag($product_ref, "labels", "en:vegan")) {
		# Labeled as vegan, but has non-vegan ingredients
		# Set to maybe-vegan as a heads up to double-check
		if (    (defined $ingredients_analysis_properties_ref->{vegetarian})
			and ($ingredients_analysis_properties_ref->{vegetarian} eq "en:non-vegetarian"))
		{
			$ingredients_analysis_properties_ref->{vegan} = "en:maybe-vegan";
			$ingredients_analysis_properties_ref->{vegetarian} = "en:maybe-vegetarian";
		}
		elsif ( (defined $ingredients_analysis_properties_ref->{vegan})
			and ($ingredients_analysis_properties_ref->{vegan} eq "en:non-vegan"))
		{
			$ingredients_analysis_properties_ref->{vegan} = "en:maybe-vegan";
		}
		else {
			$ingredients_analysis_properties_ref->{vegan} = "en:vegan";
			$ingredients_analysis_properties_ref->{vegetarian} = "en:vegetarian";
		}
	}
	elsif (has_tag($product_ref, "labels", "en:non-vegan")) {
		$ingredients_analysis_properties_ref->{vegan} = "en:non-vegan";
	}

	if (has_tag($product_ref, "labels", "en:vegetarian")) {
		# Labeled as vegetarian, but has non-vegetarian ingredients
		# Set to maybe-vegetarian as a heads up to double-check
		if (    (defined $ingredients_analysis_properties_ref->{vegetarian})
			and ($ingredients_analysis_properties_ref->{vegetarian} eq "en:non-vegetarian"))
		{
			$ingredients_analysis_properties_ref->{vegetarian} = "en:maybe-vegetarian";
		}
		else {
			$ingredients_analysis_properties_ref->{vegetarian} = "en:vegetarian";
		}
	}
	elsif (has_tag($product_ref, "labels", "en:non-vegetarian")) {
		$ingredients_analysis_properties_ref->{vegetarian} = "en:non-vegetarian";
		$ingredients_analysis_properties_ref->{vegan} = "en:non-vegan";
	}

	# Create ingredients_analysis_tags array

	if (scalar keys %$ingredients_analysis_properties_ref) {
		$product_ref->{ingredients_analysis_tags} = [];
		$product_ref->{ingredients_analysis} = {};

		foreach my $property (@properties) {
			my $property_value = $ingredients_analysis_properties_ref->{$property};
			if (defined $property_value) {
				# Store the property value in the ingredients_analysis_tags list
				push @{$product_ref->{ingredients_analysis_tags}}, $property_value;
				# Store the list of ingredients that caused a product to be non vegan/vegetarian/palm oil free
				if (defined $ingredients_analysis_ref->{$property_value}) {
					$product_ref->{ingredients_analysis}{$property_value}
						= $ingredients_analysis_ref->{$property_value};
				}

				# Also store the list of ingredients that are not recognized
				if (defined $ingredients_analysis_ref->{$properties_unknown_tags{$property}}) {
					$product_ref->{ingredients_analysis}{$properties_unknown_tags{$property}}
						= $ingredients_analysis_ref->{$properties_unknown_tags{$property}};
				}
			}
		}
	}

	# Uncomment the following line to add an extra field with more data for debugging purposes
	#$product_ref->{ingredients_analysis_debug} = $ingredients_analysis_ref;
	return;
}

# function to normalize strings like "Carbonate d'ammonium" in French
# x is the prefix
# y can contain de/d' (of in French)
sub normalize_fr_a_de_b ($a, $b) {

	$a =~ s/\s+$//;
	$b =~ s/^\s+//;

	$b =~ s/^(de |d')//;

	if ($b =~ /^(a|e|i|o|u|y|h)/i) {
		return $a . " d'" . $b;
	}
	else {
		return $a . " de " . $b;
	}
}

# This function removes labels like "organic" from ingredients, so that we can check if they exist
# with canonicalize_taxonomy_tag. The labels can be parsed out when doing ingredients analysis.

sub remove_parsable_labels ($ingredients_lc, $ingredient) {
	if ($ingredients_lc eq "en") {
		$ingredient =~ s/(?:organic |fair trade )*//ig;
	}
	elsif ($ingredients_lc eq "fr") {
		$ingredient =~ s/(?: bio| biologique| équitable|s|\s|' . $symbols_regexp . ')//ig;
	}
	return $ingredient;
}

=head2 normalize_a_of_b ( $lc, $a, $b, $of_bool, $alternate_names_ref = undef )

This function is called by normalize_enumeration()

Given a category ($a) and a type ($b), it will return the ingredient that result from the combination of these two.

English: oil, olive -> olive oil
Croatian: ječmeni, slad -> ječmeni slad
French: huile, olive -> huile d'olive
Russian: масло растительное, пальмовое -> масло растительное оливковое

=head3 Arguments

=head4 lc

language abbreviation (en for English, for example)

=head4 $a

string, category as defined in %ingredients_categories_and_types, example: 'oil' for 'oil (sunflower, olive and palm)'

=head4 $b

string, type as defined in %ingredients_categories_and_types, example: 'sunflower' or 'olive' or 'palm' for 'oil (sunflower, olive and palm)'

=head4 $of_bool - indicate if we want to construct entries like "<category> of <type>"

e.g. in French we combine "huile" and "olive" to "huile d'olive"
but we combine "poivron" and "rouge" to "poivron rouge".

=head4 $alternate_names_ref

Reference to an array of alternate names for the category

=head3 Return value

=head4 combined $a and $b (or $b and $a, depending of the language), that is expected to be an ingredient

string, comma-joined category and type, example: 'palm vegetal oil' or 'sunflower vegetal oil' or 'olive vegetal oil'

=cut

sub normalize_a_of_b ($ingredients_lc, $a, $b, $of_bool, $alternate_names_ref = undef) {

	$a =~ s/\s+$//;
	$b =~ s/^\s+//;

	my $a_of_b;

	if (   ($ingredients_lc eq "en")
		or ($ingredients_lc eq "et")
		or ($ingredients_lc eq "hr")
		or ($ingredients_lc eq "lt")
		or ($ingredients_lc eq "lv")
		or ($ingredients_lc eq "sl"))
	{
		# start by "with" (example: "mlijeko (s 1.0% mliječne masti)"), in which case it $b should be added after $a
		# start by "with etc." should be added at the end of the previous ingredient
		my %with = (hr => '(s | sa )',);
		my $with = $with{$ingredients_lc} || " will not match ";
		if ($b =~ /^$with/i) {
			$a_of_b = $a . " " . $b;
		}
		else {
			$a_of_b = $b . " " . $a;
		}
	}
	elsif ($ingredients_lc eq "es") {
		$a_of_b = $a . " de " . $b;
	}
	elsif ($ingredients_lc eq "fr") {
		$b =~ s/^(de |d')//;

		if (($b =~ /^(a|e|i|o|u|y|h)/i) && ($of_bool == 1)) {
			$a_of_b = $a . " d'" . $b;
		}
		elsif ($of_bool == 1) {
			$a_of_b = $a . " de " . $b;
		}
		else {
			$a_of_b = $a . " " . $b;
		}
	}
	elsif (($ingredients_lc eq "bg")
		or ($ingredients_lc eq "cs")
		or ($ingredients_lc eq "da")
		or ($ingredients_lc eq "de")
		or ($ingredients_lc eq "hu")
		or ($ingredients_lc eq "ru")
		or ($ingredients_lc eq "pl")
		or ($ingredients_lc eq "rs")
		or ($ingredients_lc eq "sk")
		or ($ingredients_lc eq "sv")
		or ($ingredients_lc eq "tr"))
	{
		$a_of_b = $a . " " . $b;
	}
	else {
		die("unsupported language in normalize_a_of_b: $ingredients_lc, $a, $b");
	}

	# If we have alternate categories, check if $a_of_b is an existing taxonomy entry,
	# otherwise check if we have entries with one of the alternate categories

	if (defined $alternate_names_ref) {

		my $name_exists;
		# remove labels like "organic", "fairtrade": they can be parsed out when doing ingredients analysis
		# TODO: use the labels regexps instead
		my $a_of_b_copy = remove_parsable_labels($ingredients_lc, $a_of_b);
		canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $a_of_b_copy, \$name_exists);
		# print STDERR "a: $a - b: $b - $a_of_b: $a_of_b - a_of_b_copy: $a_of_b_copy: - $name_exists\n";

		if (not $name_exists) {
			foreach my $alternate_name (@{$alternate_names_ref}) {
				my $alternate_name_copy
					= $alternate_name;    # make a copy so that we can modify it without changing the array entry
				$alternate_name_copy =~ s/<type>/$b/;
				my $alternate_name_exists;
				canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $alternate_name_copy,
					\$alternate_name_exists);
				# print STDERR
				# 	"alternate_name: $alternate_name - alternate_name_copy: $alternate_name_copy: - $alternate_name_exists\n";
				if ($alternate_name_exists) {
					$a_of_b = $alternate_name_copy;
					last;
				}
			}
		}
	}

	return $a_of_b;
}

=head2 normalize_enumeration ($ingredients_lc, $category, $types, $of_bool, $alternate_names_ref = undef, $do_not_output_parent = undef)


This function is called by develop_ingredients_categories_and_types()

Some ingredients are specified by an ingredient "category" (e.g. "oil") and a "types" string (e.g. "sunflower, palm").

This function combines the category to all elements of the types string
$category = "Vegetal oil" and $types = "palm, sunflower and olive"
will return
"vegetal oil (palm vegetal oil, sunflower vegetal oil, olive vegetal oil)"

=head3 Arguments

=head4 lc

language abbreviation (en for English, for example)

=head4 category

string, as matched from definition in %ingredients_categories_and_types, example: 'Vegetal oil' for 'Vegetal oil (sunflower, olive and palm)'

=head4 types

string, as matched from definition in %ingredients_categories_and_types, example: 'sunflower, olive and palm' for 'Vegetal oil (sunflower, olive and palm)'

=head4 $of_bool - indicate if we want to construct entries like "<category> of <type>"

e.g. in French we combine "huile" and "olive" to "huile d'olive"
but we combine "poivron" and "rouge" to "poivron rouge".

=head4 $alternate_names_ref

Reference to an array of alternate names for the category

=head4 $do_not_output_parent - indicate if we want to output the parent ingredient

e.g. for "carbonates d'ammonium et de sodium", we want only "carbonates d'ammonium, carbonates de sodium"
and not "carbonates (carbonates d'ammonium, carbonates de sodium)" as "carbonates" is another additive

=head3 Return value

=head4 Transformed ingredients list text

string, with the type + a list of comma-joined category with all elements of the types
example: 'vegetal oils (sunflower vegetal oil, olive vegetal oil, palm vegetal oil)'

=cut

sub normalize_enumeration (
	$ingredients_lc, $category, $types, $of_bool,
	$alternate_names_ref = undef,
	$do_not_output_parent = undef
	)
{
	$log->debug("normalize_enumeration", {category => $category, types => $types}) if $log->is_debug();

	# If there is a trailing space, save it and output it
	my $trailing_space = "";
	if ($types =~ /\s+$/) {
		$trailing_space = " ";
	}

	# do not match anything if we don't have a translation for "and"
	my $and = $and{$ingredients_lc} || " will not match ";

	# "-$and| -$and" is to match German "Palm- und Sonnenblumenöl" / "Palm - und Sonnenblumenöl"
	my @list = split(/-$and| -$and|$obrackets|$cbrackets|\/| \/ | $dashes |$commas |$commas|$and/i, $types);

	# If we have a percent or quantity, we output it only for the parent
	my $category_without_percent_or_quantity = $category;
	my $percent_or_quantity_regexp = $percent_or_quantity_regexps{$ingredients_lc};
	$category_without_percent_or_quantity =~ s/$percent_or_quantity_regexp//ig;

	my $list = join(
		", ",
		map {
			normalize_a_of_b($ingredients_lc, $category_without_percent_or_quantity, $_, $of_bool, $alternate_names_ref)
		} @list
	);

	unless ($do_not_output_parent) {
		$list = $category . " (" . $list . ")";
	}

	return $list . $trailing_space;
}

# iodure et hydroxide de potassium
sub normalize_fr_a_et_b_de_c ($a, $b, $c) {

	return normalize_fr_a_de_b($a, $c) . ", " . normalize_fr_a_de_b($b, $c);
}

sub normalize_additives_enumeration ($ingredients_lc, $enumeration) {

	$log->debug("normalize_additives_enumeration", {enumeration => $enumeration}) if $log->is_debug();

	# do not match anything if we don't have a translation for "and"
	my $and = $and{$ingredients_lc} || " will not match ";

	my @list = split(/$obrackets|$cbrackets|\/| \/ | $dashes |$commas |$commas|$and/i, $enumeration);

	return join(", ", map {"E" . $_} @list);
}

sub normalize_vitamin ($lc, $a) {

	$log->debug("normalize vitamin", {vitamin => $a}) if $log->is_debug();
	$a =~ s/\s+$//;
	$a =~ s/^\s+//;

	# does it look like a vitamin code?
	if ($a =~ /^[a-z][a-z]?-? ?\d?\d?$/i) {
		($lc eq 'ca') and return "vitamina $a";
		($lc eq 'es') and return "vitamina $a";
		($lc eq 'et') and return "$a-vitamiin";
		($lc eq 'fr') and return "vitamine $a";
		($lc eq 'fi') and return "$a-vitamiini";
		($lc eq 'it') and return "vitamina $a";
		($lc eq 'nl') and return "vitamine $a";
		($lc eq 'is') and return "$a-vítamín";
		($lc eq 'pl') and return "witamina $a";
		($lc eq 'pt') and return "vitamina $a";
		($lc eq 'ru') and return "витамин $a";
		return "vitamin $a";
	}
	else {
		return $a;
	}
}

my %vitamins_word = (
	ar => "فيتامينات",
	bg => "витамини",
	ca => "vitamines",
	cs => "vitamíny",
	da => "vitaminer",
	de => "vitamine",
	el => "βιταμίνες",
	es => "vitaminas",
	et => "vitamiinid",
	fi => "vitamiinit",
	fr => "vitamines",
	gl => "vitamina",
	hr => "vitamini",
	hu => "vitaminok",
	id => "vitamin",
	is => "vítamín",
	it => "vitamine",
	lt => "vitaminai",
	lv => "vitamīni",
	ms => "vitamin",
	nb => "vitaminer",
	nl => "vitaminen",
	nn => "vitaminer",
	no => "vitaminer",
	oc => "vitamina",
	pl => "witaminy",
	pt => "vitaminas",
	ro => "vitamine",
	ru => "витамины",
	sk => "vitamíny",
	sl => "vitamini",
	sq => "vitaminat",
	sr => "vitamini",
	sv => "vitaminer",
	tl => "bitamina",
	tr => "vitamin",
	uk => "вітаміни",
	uz => "vitaminlar",
	vi => "vitamin",
);

sub normalize_vitamins_enumeration ($lc, $vitamins_list) {

	# do not match anything if we don't have a translation for "and"
	my $and = $and{$lc} || " will not match ";
	$and =~ s/ /\\s+/g;

	# The ?: makes the group non-capturing, so that the split does not create an extra item for the group
	my @vitamins = split(/(?:\(|\)|\/| \/ | - |, |,|$and)+/i, $vitamins_list);

	$log->debug("splitting vitamins", {vitamins_list => $vitamins_list, vitamins => \@vitamins}) if $log->is_debug();

	# first output "vitamines," so that the current additive class is set to "vitamins"
	my $split_vitamins_list = $vitamins_word{$lc} // "vitamins";

	$split_vitamins_list .= ", " . join(", ", map {normalize_vitamin($lc, $_)} @vitamins);

	$log->debug("vitamins split", {input => $vitamins_list, output => $split_vitamins_list}) if $log->is_debug();

	return $split_vitamins_list;
}

sub normalize_allergen ($type, $lc, $allergen) {

	# $type  ->  allergens or traces

	$log->debug("normalize allergen", {allergen => $allergen})
		if $log->is_debug();

	my $of = ' - ';
	if (defined $of{$lc}) {
		$of = $of{$lc};
	}
	my $and_of = ' - ';
	if (defined $and_of{$lc}) {
		$and_of = $and_of{$lc};
	}

	# "de moutarde" -> moutarde
	# "et de la moutarde" -> moutarde

	$allergen = " " . $allergen;
	$allergen =~ s/^($and_of|$of)\b//;
	$allergen =~ s/\s+$//;
	$allergen =~ s/^\s+//;

	return $Lang{$type}{$lc} . " : " . $allergen;
}

sub normalize_allergens_enumeration ($type, $lc, $before, $allergens_list, $after) {

	# $type    ->  allergens or traces
	# $before  ->  may contain an opening parenthesis

	$log->debug("splitting allergens", {input => $allergens_list, before => $before, after => $after})
		if $log->is_debug();

	# do not match anything if we don't have a translation for "and"
	my $and = $and{$lc} || " will not match ";

	$log->debug("splitting allergens", {input => $allergens_list}) if $log->is_debug();

	# remove stopwords at the end
	# e.g. Kann Spuren von Senf und Sellerie enthalten.
	if (defined $allergens_stopwords{$lc}) {
		my $stopwords = $allergens_stopwords{$lc};
		$allergens_list =~ s/( ($stopwords)\b)+(\.|$)/$3/ig;
	}

	$log->debug("splitting allergens after removing stopwords", {input => $allergens_list}) if $log->is_debug();

	my @allergens = grep {/\S/} split(/\(|\)|\/| \/ | - |,(?:$and)|, |,|$and/i, $allergens_list);

	my $split_allergens_list = " " . join(", ", map {normalize_allergen($type, $lc, $_)} @allergens) . ".";
	# added ending . to facilite matching and removing when parsing ingredients

	# if there was a closing parenthesis after, remove it only if there is an opening parenthesis before
	# e.g. contains (milk) -> contains milk
	# but: (contains milk) -> (contains milk)

	if ((defined $after) and ($after eq ')') and ($before !~ /\(/)) {
		$split_allergens_list .= $after;
	}

	$log->debug("allergens split", {input => $allergens_list, output => $split_allergens_list}) if $log->is_debug();

	return $split_allergens_list;
}

# Ingredients: list of ingredients -> phrases followed by a colon, dash, or line feed

my %phrases_before_ingredients_list = (

	ar => ['المكونات',],

	az => ['Tarkibi',],

	bg => ['Съставки', 'Състав',],

	bs => ['Sastoji',],

	ca => ['Ingredient(s)?', 'composició',],

	cs => ['složení',],

	da => ['[Ii]ngrediens(?:er)?', '[Ii]ndhold', '[Ii]ndeholder', '[Ss]ammens(?:æ|ae)tning',],

	de => ['Zusammensetzung', 'zutat(en)?',],

	el => ['Συστατικά', 'Σύνθεση',],

	en => ['composition', 'ingredient(s?)',],

	es => ['composición', 'ingredientes',],

	et => ['koostisosad', 'Koostis',],

	eu => ['[Oo]sagaiak',],

	fi => ['aine(?:kse|s?osa)t(?:\s*\/\s*ingredienser)?', 'ainesosia', 'valmistusaineet', 'Kokoonpano', 'koostumus',],

	fr => [
		'ingr(e|é)dient(s?)',
		'Quels Ingr(e|é)dients ?',    # In Casino packagings
		'composition',    # pet food
	],

	hr =>
		['HR BiH', 'HR/BIH', 'naziv', 'naziv proizvoda', 'popis sastojaka', 'sastav', 'sastojci', 'sastojci/sestavine'],

	hu => ['(ö|ő|o)sszetev(ö|ő|o)k', 'összetétel',],

	id => ['komposisi',],

	is => ['innihald(?:slýsing|sefni)?', 'inneald',],

	it => ['ingredienti', 'composizione',],

	ja => ['原材料名',],

	ka => ['ინგრედიენტები',],

	kk => ['курамы',],

	ko => ['配料',],

	ky => ['курамы',],

	lt => ['Sudedamosios dalys', 'Sudėtis',],

	lv => ['sast[āäa]v(s|da[ļl]as)',],

	mk => ['Состојки', 'Состојќи', 'состојка'],

	md => ['(I|i)ngrediente',],

	nl => ['(I|i)ngredi(e|ë)nten', 'samenstelling', 'bestanddelen'],

	nb => ['sammensetning', 'ingredienser',],

	nn => ['ingrediensar',],

	no => ['sammensetning', 'ingrediens[ae]r',],

	pl => ['sk[łl]adniki', 'skład',],

	pt => ['ingredientes', 'composição',],

	ro => ['(I|i)ngrediente', 'compozi(ţ|ț)ie',],

	ru => ['состав', 'coctab', 'Ингредиенты',],

	sk => ['obsahuje', 'zloženie',],

	sl => ['(S|s)estavine', 'Sestava',],

	sq => ['P[eë]rb[eë]r[eë]sit',],

	sr => ['Sastojci',],

	sv => ['[Ii]ngrediens(?:er)?', '[Ii]nneh[åa]ll(?:er)?', '[Ss]ammans[äa]ttning',],

	tg => ['Таркиб',],

	th => ['ส่วนประกอบ', 'ส่วนประกอบที่สำคัญ',],

	tr => ['Bileşim', '(İ|i)çindekiler', 'içeriği',],

	uz => ['tarkib', 'Mahsulot tarkibi',],

	zh => ['配料', '成份',],

);

# INGREDIENTS followed by lowercase list of ingredients

my %phrases_before_ingredients_list_uppercase = (

	en => ['INGREDIENT(S)?', 'COMPOSITION',],

	bg => ['СЪСТАВ',],

	ca => ['INGREDIENT(S)?',],

	cs => ['SLOŽENÍ',],

	da => ['INGREDIENS(?:ER)?', 'INDHOLD', 'INDEHOLDER', 'SAMMENS(?:Æ|AE)TNING',],

	de => ['ZUTAT(EN)?', 'ZUSAMMENSETZUNG',],

	el => ['ΣΥΣΤΑΤΙΚΑ', 'ΣΎΝΘΕΣΗ',],

	es => ['COMPOSICIÓN', 'INGREDIENTE(S)?',],

	et => ['KOOSTIS',],

	fi => ['AINE(?:KSE|S?OSA)T(?:\s*\/\s*INGREDIENSER)?', 'KOKOONPANO', 'VALMISTUSAINEET',],

	fr => ['INGR(E|É)(D|0|O)IENTS', 'COMPOSITION'],

	hr => ['SASTAV',],

	hu => ['(Ö|O|0)SSZETEVOK', 'ÖSSZETÉTEL',],

	is => ['INNIHALD(?:SLÝSING|SEFNI)?', 'INNEALD',],

	it => ['INGREDIENTI(\s*)', 'COMPOSIZIONE'],

	lt => ['SUDĖTIS',],

	lv => ['SASTĀVS',],

	nb => ['SAMMENSETNING', 'INGREDIENSER',],

	nl => ['INGREDI(E|Ë)NTEN(\s*)', 'INGREDIENSER', 'SAMENSTELLING',],

	nn => ['INGREDIENSAR',],

	no => ['SAMMENSETNING', 'INGREDIENS[AE]R',],

	pl => ['SKŁADNIKI(\s*)', 'SKŁAD',],

	pt => ['COMPOSIÇÃO', 'INGREDIENTES(\s*)', 'COMPOSIÇÃO',],

	ro => ['COMPOZIȚIE',],

	ru => ['COCTАB', 'СОСТАВ',],

	sk => ['ZLOŽENIE',],

	sl => ['SESTAVINE', 'SESTAVA',],

	sv => ['INGREDIENSER', 'INNEH[ÅA]LL(?:ER)?', 'SAMMANS[ÄA]TTNING',],

	tr => ['BİLEŞİM',],

	uz => ['ІHГРЕДІЄНТИ',],

	uz => ['TARKIB',],

	vi => ['TH(A|À)NH PH(A|Â)N',],

);

my %phrases_after_ingredients_list = (

	# TODO: Introduce a common list for kcal

	al => [
		't(e|ë) ruhet n(e|ë)',    # store in
	],

	bg => [
		'да се съхранява (в закрити|на сухо)',    # store in ...
		'Аналитични съставки',    # pet food
		'(heотворен|Неотворен)',    # before opening ...
		'След отваряне',    # after opening ...
		'Опаковани в защитна атмосфера',    # packaged in protective atmosphere
		'най добър до',    # best before
	],

	ca => ['envasat en atmosfera protectora', 'conserveu-los en un lloc fresc i sec',],

	cs => [
		'analytické složky',    # pet food
		'balené v ochrannej atmosfére',    # packaged in protective atmosphere
		'doporu(c|č)eny zp(u|ů)sob p(r|ř)(i|í)pravy',
		'minim(a|á)ln(i|í) trvanlivost do',    # Expiration date
		'po otev(r|ř)en(i|í)',    # After opening
		'(návod k )?přípravě',    # preparation
		'V(ý|y)(ž|z)ivov(e|é) (ú|u)daje ve 100 g',
		'skladujte v suchu',    # keep in dried place
	],

	da => [
		'(?:gennemsnitlig )?n(æ|ae)rings(?:indhold|værdi|deklaration)',
		'analytiske bestanddele',    # pet food
		'beskyttes',
		'nettovægt', 'åbnet',
		'holdbarhed efter åbning', 'mindst holdbar til',
		'opbevar(?:ing|res)?', '(?:for )?allergener',
		'produceret af', 'tilberedning(?:svejledning)?',
		'blandingsforholdet kan variere',
	],

	de => [
		'analytische bestandteile',    # pet food
		'bei Raumtemperatur lagern',    # keep in dried place
		'Ern(â|a|ä)hrungswerte',
		'Mindestens altbar bis',
		'Mindestens haltbar bis',
		'davon ges(â|a|ä)tigte Fettsäuren',
		'davon Zuckerarten',
		'davon ges(â|a|ä)ttigte',
		'Durchschnittlich enthalten 100 (ml|g)',
		'Durchschnittliche N(â|a|ä)hrwerte',
		'DURCHSCHNITTLICHE NÄHRWERTE',
		'Durchschnittliche N(â|a|ä)hrwert(angaben|angabe)',
		'für Allergene',
		'g\. U\.',
		# 'Kakao: \d\d\s?% mindestens.', # allergens can appear after.
		'N(â|a|ä)hrwert(angaben|angabe|information|tabelle)',    #Nährwertangaben pro 100g
		'N(â|a|ä)hrwerte je',
		'Nâhrwerte',
		'(Ungeöffnet )?mindestens',
		'(k[uü]hl|bei Zimmertemperatur) und trocken lagern',
		'Rinde nicht zum Verzehr geeignet.',
		'Trocken und vor Wärme',    # keep in dried place
		'Unge(ö|o)ffnet (bei max.|unter)',
		'Unter Schutzatmosphäre verpackt',
		'verbrauchen bis',
		'Vor und nach dem Öffnen',    # keep in dried place
		'Vor Wärme geschützt (und trocken )?lagern',
		'Vor W(â|a|ä)rme und Feuchtigkeit sch(u|ü)tzen',
		'Vorbereitung Tipps',
		'zu verbrauchen bis',
		'100 (ml|g) enthalten durchschnittlich',
		'\d\d\d\sg\s\w*\swerden aus\s\d\d\d\sg\s\w*\shergestellt'
		,    # 100 g Salami werden aus 120 g Schweinefleisch hergestellt.
		'Alle Zutaten sind aus biologischem Anbau',
		'außer die mit * markierten Bestandteile',
		'Die Mischung kann variieren',
	],

	el => [
		'Αναλυτικές συστατικές',    # pet food
		'ΔΙΑΘΡΕΠΤΙΚΗ ΕΠΙΣΗΜΑΝΣΗ',    #Nutritional labelling
		'ΔΙΤΡΟΦΙΚΕΣ ΠΗΡΟΦΟΡΙΕΣ',
		'Διατηρήστε το σε ξηρό μέρος',    # keep in dried place
		'Για (τα )?αλλεργιογόνα',    # for allergens in bold
		'Συντηρείται στο ψυγείο',    # stored in the fridge
	],

	en => [
		'adds a trivial amount',    # e.g. adds a trivial amount of added sugars per serving
		'after opening',
		'allergy advice',
		'analytical constituents',    # pet food
		'best before',    #'Best before',
		'keep cool and dry',
		'Can be stored unopened at room temperature',
		'cooking time',
		'for allergens',    # usually preceded by "allergy advice" in UK
		'instruction',
		'nutrition(al)?[:]? (as sold|facts|information|typical|value[s]?)',
		# "nutrition advice" seems to appear before ingredients rather than after.
		# "nutritional" on its own would match the ingredient "nutritional yeast" etc.
		'of whlch saturates',
		'of which saturates',
		'of which saturated fat',
		'((\d+)(\s?)kJ\s+)?(\d+)(\s?)kcal',
		'once opened[,]? (consume|keep|refrigerate|store|use)',
		'Milk Chocolate contains',
		'packed in a modified atmosphere',
		'(Storage( instructions| conditions)?[: ]+)?Store in',
		'(dist(\.)?|distributed|sold)(\&|and|sold| )* (by|exclusively)',
		#'See bottom of tin',
	],

	es => [
		'alérgenos: ver',
		'componentes analíticos',    # pet food
		'conservaci(o|ó)n:',
		'conser(y|v)ar entre',
		'consumir? preferentemente antes del',
		'condiciones de conservaci(o|ó)n',
		'cons[eé]rv(ar|ese) en( un)? lug[ae]r (fresco y seco|seco y fresco)',
		'contiene azúcares naturalmente presentes',
		'distribuido por',    # distributed for
		'de los cuales az(u|ú)cares',
		'de las cuales saturadas',
		'envasado',    # Packaging in protective atmosphere.
		'Mantener en lugar fresco y seco',
		'modo de preparacion',
		'informaci(o|ó)n nutricional',
		#'pa(i|í)s de transformaci(o|ó)n',
		'obtenga más información',    # get more information
		'protegido de la luz',
		'una vez abierto',
		'valor energ(e|é)tico',
		'valores nutricionales',
		#Envasado por:
	],

	et => [
		'analüütilised komponendid',    # pet food
		'parim enne',    # best before
		'hoida kuivas ja jahedas',    # keep in dried place
	],

	fi => [
		'100 g:aan tuotetta käytetään',
		'analyyttiset ainesosat',    # pet food
		'Energiaa per',
		'Kypsennys',
		'Makeisten sekoitussuhde voi vaihdella',
		'Pakattu suojakaasuun',
		'Parasta ennen',
		'Viimeinen käyttöpäivä',
		'(?:Keskimääräinen )?Ravinto(?:arvo|sisältö)',
		'Sisältää aluspaperin',
		'Suositellaan säilytettäväksi',
		'Säily(?:tettävä|tetään|tys|y)',
		'Tämä tuote on tehty ihmisille',
		'Valmist(?:aja:|us)',
	],

	fr => [
		'constituants analytiques',    # pet food
		'valeur(s?) (e|é)nerg(e|é)tique',
		'valeur(s?) nutritives',
		'valeur nutritive',
		'valeurs mo(y|v)ennes',
		'valeurs nutritionelles moyennes',
		'valeur nutritionnelle mo(y|v)enne',
		'valeur nutritionnelle',
		'(va(l|t)eurs|informations|d(e|é)claration|analyse|rep(e|è)res) (nutritionnel)(s|le|les)?',
		'(a|à) consommer de pr[ée]f[ée]rence',
		'(a|à) consommer de',
		'(a|à) cons.de préférence avant',
		'(a|à) consommer (cuit|rapidement|dans|jusqu)',
		'(a|à)[ ]?conserver (entre|dans|de|au|a|à)',
		'Allergènes: voir les ingrédients en gras',
		'Attention: les enfants en bas âge risquent de',
		'apr(e|è)s (ouverture|achat)',
		'apport de r(e|é)ference pour un adulte type',
		'caractéristiques nu(t|f)ritionnelles',
		'Conditionné sous vide',
		'(conseil|conseils) de pr(e|é)paration',
		'(conditions|conseils) de conservation',
		'conseil d\'utilisation',
		'conserver dans un endroit',
		'conservation[ ]?:',
		'Croûte en matière plastique non comestible',
		'dans le compartiment (a|à) gla(c|ç)ons',
		'de préférence avant le',
		'dont sucres',
		'dont acides (gras|ras) satur(e|é)s',
		'Fabriquee à partir de fruits entiers',
		'Fabriqué dans un atelier qui utilise',
		'garder dans un endroit frais et sec',
		'information nutritionnelle',
		'((\d+)(\s?)kJ\s+)?(\d+)(\s?)kcal',
		'la pr(e|é)sence de vide',    # La présence de vide au fond du pot est due au procédé de fabrication.
		'Modes de pr(e|é)paration',
		'Mode de pr(e|é)paration',
		'moyennes pour 100(g|ml)',
		'Naturellement riche en fibres',
		'ne jamais recongeler un produit décongelé',
		'nutritionnelles mo(y|v)ennes'
		,    # in case of ocr issue on the first word "valeurs" v in case the y is cut halfway
		'nutritionnelles pour 100(g|ml)',    #Arôme Valeum nutritionnelles pour 100g: Energie
		'Nutrition pour 100 (g|ml)',
		'pensez au tri',
		'Peux contenir des morceaux de noyaux',
		'pour en savoir plus',
		'pr(e|é)paration au four',
		'Prépar(e|é)e? avec',
		'(produit )?(a|à) protéger de ',    # humidité, chaleur, lumière etc.
		'(produit )?conditionn(e|é) sous atmosph(e|è)re protectrice',
		'N(o|ò)us vous conseillons',
		'Non ouvert,',
		'Sans conservateur',    # remark: also label
		'(Utilisation: |Préparation: )?Servir frais',
		'Temps de Cuisson',
		'tenir à l\'abri',
		'Teneur en matière grasse',
		'(Chocolat: )?teneur en cacao',
		'Teneur totale en sucres',
		# Belgian products often mix languages and thus can have ending phrases in dutch
		'Gemiddelde voedingswaarde',
		#'Pour votre santé',
		#'La certification Fairtrade assure',
		#Préparation:
		#'ne pas laisser les enfants' # Ne pas laisser les enfants de moins de 36 mols sans surveillance avec le bouchon dévissable. BT Daonan ar
		#`etten/Matières grasses`, # (Vetten mais j'avais Netten/Matières grasses)
		#'dont sucres',
		#'dontSUcres',
		#'waarvan suikers/
		#`verzadigde vetzuren/ acides gras saturés`,
		#`Conditionné par`,
	],

	hr => [
		'(prije otvaranja )?((č|Č|c|C|ć|Ć)uvati|(č|Č|c|C|ć|Ć)uvajte)',    # store in...
		'analitički sastav',    # pet food
		'istaknuti sastojci',    # highlighted ingredients allergens
		'izvaditi',    # remove from the refrigerator half an hour before consumption
		'način pripreme',    # preparation
		'(najbolje )upotrijebiti',    # best before
		'nakon otvaranja',    # after opening
		'neotvoreno',    # not opened can be stored etc.
		'neto koli(č|Č|c|C|ć|Ć)ina',    # net weigth
		'nije potrebno kuhati',    # no need to keep
		'pakirano',    # packed in a ... atmosphere (Pakirano/Pakovano u)
		'pakiranje sadrži',    # pack contains x portions
		'prekomjerno konzumiranje',    # excessive consumption can have a laxative effect
		'preporučuje se',    # preparation
		'Prijedlog za serviranje',    # Proposal for serving
		'priprema(:| obroka)',    # meal preparation
		'proizvod je termički obrađen-pasteriziran',    # pasteurized
		'proizvod sadrži sumporni dioksid',    # The product contains sulfur dioxide
		'proizvođač',    # producer
		'prosječn(a|e) (hranjiva|hranjive|nutritivne) (vrijednost|vrijednosti)',    # Average nutritional value
		'(protresti )prije (i poslije )otvaranja',    # shake before opening
		'suha tvar min',    # dry matter min 9%
		'unato(č|Č|c|C|ć|Ć) vi(š|Š|s|S)estrukim kontrolama',    # despite numerous controls ...
		'upotreba u jelima',    # meal preparation
		'upozorenje',    # warning
		'uputa',    # instructions
		'upute za upotrebu',    # instructions
		'uvjeti čuvanja',    # storage conditions
		'uvoznik [i distributer ]za',    # importer
		'vakuumirana',    # Vacuumed
		'vrijeme kuhanja',    # Cooking time
		'zbog (mutan|prisutnosti)',    # Due to ...
	],

	hu => [
		'A termék összetételének',    # proportion of the product might vary
		'Atlagos tápérték 100g termékben',
		'((száraz|hűvös|(közvetlen )?napfénytől védett)[, ]*)+helyen tárolandó',    # store in cool/dry/etc
		'elemzési összetevők',    # pet food
		'elkészítési',    # preparation
		'felbontás után',    # after opening
		'hűvös, száraz helyen, közvetlen napfénytől védve tárolja',    # store in cool dry place away from the sunlight
		'bontatlan csomagolásban',    # keep in a closed/dark place
		'tárolás',    # conservation
		'szavatossági idő',    # keep until
	],

	is => ['n(æ|ae)ringargildi', 'geymi(st|ð) á', 'eftir opnum', 'aðferð',],

	it => [
		'componenti analitici',    # pet food
		'Confezionato in atmosfera protettiva',    # Packaged in a protective atmosphere
		'(dopo l\'apertura )?Conservare in (frigo|luogo)',
		'Conservare (al riparo|lontano|a temperatura)',
		'Dopo l.apertura',    # after opening
		'Agitare bene prima',    # shake well before use
		'consigli per la preparazione',
		'Da consumarsi',    # best before
		'Da consumare entro',    # use by
		'di cui zuccheri',
		'Energia\s*:?\s*\d+',    # start of the nutrition table: "Energia 627 kJ / 149 kcal"
		'Lotto',    # lot number
		'MODALITA D\'USO',
		'MODALITA DI CONSERVAZIONE',
		'Preparazione\:',
		'Una volta aperto',    # once opened...
		'Valori nutritivi',
		'valori nutrizionali',
	],

	ja => [
		'栄養価',    # nutritional value
		'内容量',    # weight
		'賞味期限',    # best before
	],

	lt => [
		'analizinės sudėties',    # pet food
		'geriausias iki',    # best before
		'tinka vartoti iki',    # valid until
		'data ant pakuotės',    #date on package
		'laikyti sausoje vietoje',    #Keep in dry place
	],

	lv => [
		'uzglabāt (sausā|vēsā)',    # keep in dry place
		'analītiskā sastāva',    # pet food
		'ieteicams līdz',    # recommended until
		'pēc iepakojuma atvēršanas izlietot',    # use after opening the package
		'Chocolate contains',    # chocolate contains
	],

	mk => [
		'Да се чува на темно место и на температура до',    # Store in a dark place at a temperature of up to
		'Употребливо до крајот на',    # Keep until
	],

	nb => [
		'netto(?:innhold|vekt)', 'oppbevar(?:ing|es)', 'næringsinnh[oa]ld', 'kjølevare',
		'minst holdbar',    # keep until
		'blandingsforholdet kan variere',
	],

	nl => [
		'analytische bestanddelen',    # pet food
		'Beter Leven keurmerk 1 ster.',
		'Beter Leven keurmerk 3 sterren',
		'Bewaren bij kamertemperatuur',
		'Cacao: ten minste ',
		'(koel en )?droog bewaren',
		'E = door EU goedgekeurde hulpstof',
		'E door EU goedgekeurde hulpstoffen',
		'"E"-nummers zijn door de EU goedgekeurde hulpstoffen',
		'gekoeld bewaren',    # keep in a cool place
		'gemiddelde voedingswaarden',
		'Gemiddeldevoedingswaardel',
		'gemiddelde voedingswaarde per 100 g',
		'Na openen beperkt houdbaar',
		'Ongeopend, ten minste houdbaar tot:',
		'o.a.',
		'te bewaren op een koele en droge plaats',    # keep in dry place
		'ten minste',
		'ten minste houdbaar tot',
		'Van nature rijk aan vezels',
		'Verpakt onder beschermende atmosfeer',
		'voedingswaarden',
		'voedingswaarde',
		'Voor allergenen',
		'voorbereidingstips',
		#'waarvan suikers',
		'(W|w)aarvan toegevoegde',
		'Witte chocolade: ten minste',
	],

	pl => [
		'przechowywać w chlodnym i ciemnym miejscu',    #keep in a dry and dark place
		'przechowywać w chłodnym i suchym miejscu',    #keep in a dry place
		'n(a|o)jlepiej spożyć przed',    #Best before
		'Przechowywanie',
		'pakowan(o|y|e) w atmosferze ochronnej',    # Packaged in protective environment
		'składniki analityczne',    # pet food
	],

	pt => [
		'constituintes analíticos',    # pet food
		'conservar em local (seco e )?fresco',
		'conservar em lugar fresco',
		'dos quais a(ç|c)(u|ü)ares',
		'dos quais a(ç|c)(u|ü)cares',
		'embalado',    # Packaging in protective atmosphere.
		'informa(ç|c)(a|ã)o nutricional',
		'modo de prepara(ç|c)(a|ã)o',
		'a consumir de prefer(e|ê)ncia antes do',
		'consumir de prefer(e|ê)ncia antes do',
	],

	ro => [
		'constituenți analitici',    # pet food
		'declaratie nutritional(a|ă)',
		'a se consuma de preferinţă înainte de',    # best before
		'a si pastra la frigider dup(a|ă) deschidere',
		'a se agita inainte de deschidere',
		'a se păstra',    # Store in a dry and cool place / at temperature
		'Valori nutritionale medii',
		'a se p[ăa]stra la',    # store in...
		'nedeschis',    # unopened best before
	],

	ru => [
		'Аналитические компоненты',    # pet food
		'(x|Х)ранить в сухом',    # store in a dry place
	],

	sk => [
		'analytické zložky',    # pet food
		'skladovanie',    # store at
		'spotrebujte do',    # keep until
		'najlepšie spotrebovať pred',    # keep until
		'minimálna trvanlivos(t|ť) do',    # keep until
		'skladujte',    # store in
	],

	sl => [
		'analitska sestava',    # pet food
		'hraniti',    # Store in a cool and dry place
		'opozorilo',    # warning
		'pakirano v kontrolirani atmosferi',    # packed in a ... atmosphere
		'porabiti',    # keep until
		'pred uporabo pretresti',    # shake before use
		'predlog za serviranje ',    # serving suggestion
		'prosječne hranjive vrijednosti 100 g proizvoda',    # average nutritional value of 100 g of product
		'številka serije',    # keep until
		'uporabno (?:najmanj )do',    # keep until
		'uvoznik',    # imported/distributed by
	],

	sr => [
		'(č|Č|c|C|ć|Ć)uvati na (hladnom|suvom|temperaturi od)',    # Store in a cool and dry place
		'napomena za potrošače',    # note for consumers
		'pakovano',    # packed in a protective atmosphere
		'priprema',    # preparation
		'proizvodi i puni',    # Produced and filled
		'upotrebljivo',    # keep until
		'najbolje (upotrijebiti|upotrebiti)do',    # keep until
		'чувати на',    # store in a cool and dry place
	],

	sv => [
		'analytiska beståndsdelar',    # pet food
		'bäst före',    # best before
		'närings(?:deklaration|innehåll|värde)', '(?:bör )?förvar(?:ing|as?)',
		'till(?:agning|redning)', 'produkten innehåller',
		'serveringsförslag', 'produkterna bör',
		'bruksanvisning', 'källsortering',
		'anvisningar', 'skyddas mot',
		'uppvärmning', 'återvinning',
		'hållbarhet', 'producerad',
		'upptining', 'o?öppnad',
		'bevaras', 'kylvara',
		'tappat',
		'(?:proportionerna|blandningsförhållandet) kan variera(?: något mellan olika förpackningar)?',
	],

	tr => [
		'analitik bileşenler',    # pet food
	],

	uk => [
		'Зберігати в сухому',    # store in dry place
		'kраще спожити',    # best before
	],

	vi => ['GI(Á|A) TR(Ị|I) DINH D(Ư|U)(Ỡ|O)NG (TRONG|TRÊN)',],
);

# turn demi - écrémé to demi-écrémé
my %prefixes_before_dash = (fr => ['demi', 'saint',],);

# phrases that can be removed
my %ignore_phrases = (
	bg => [
		'Продукт с естествено ниско съдържание на лактоза',    # lactose content <0,1g/100 g
	],
	cs => [
		's obsahem laktózy',    # lactose content <0,1g/100 g
	],
	de => [
		'\d\d?\s?%\sFett\si(\.|,)\s?Tr(\.|,)?',    # 45 % Fett i.Tr.
		'inklusive',
	],
	en => ['not applicable',],
	fr => ['non applicable|non concerné',],
	hr => [
		'u gotovom proizvodu',    # 5%* ... % u gotovom proizvodu
		'za više informacija posjetiti stranicu ra\.org',
	],
	hu => [
		'a késztermékben',    # in the finished product
		'valamennyi százalékos adat a késztermékre vonatkozik',    # All percentages refer to the finished product.
	],
	sk => [
		'obsah laktózy',    # lactose content <0,1g/100 g
	],

);

=head2 split_generic_name_from_ingredients ( product_ref language_code )

Some producers send us an ingredients list that starts with the generic name followed by the actual ingredients list.

e.g. "Pâtes de fruits aromatisées à la fraise et à la canneberge, contenant de la maltodextrine et de l'acérola. Source de vitamines B1, B6, B12 et C.  Ingrédients : Pulpe de fruits 50% (poire William 25%, fraise 15%, canneberge 10%), sucre, sirop de glucose de blé, maltodextrine 5%, stabilisant : glycérol, gélifiant : pectine, acidifiant : acide citrique, arôme naturel de fraise, arôme naturel de canneberge, poudre d'acérola (acérola, maltodextrine) 0,4%, vitamines : B1, B6 et B12. Fabriqué dans un atelier utilisant: GLUTEN*, FRUITS A COQUE*. * Allergènes"

This function splits the list to put the generic name in the generic_name_[lc] field and the ingredients list
in the ingredients_text_[lc] field.

If there is already a generic name, it is not overridden.

WARNING: This function should be called only during the import of data from producers.
It should not be called on lists that can be the result of an OCR, as there is no guarantee that the text before the ingredients list is the generic name.
It should also not be called when we import product data from the producers platform to the public database.

=cut

sub split_generic_name_from_ingredients ($product_ref, $language) {

	if (    (defined $phrases_before_ingredients_list{$language})
		and (defined $product_ref->{"ingredients_text_$language"}))
	{

		$log->debug("split_generic_name_from_ingredients",
			{language => $language, "ingredients_text_$language" => $product_ref->{"ingredients_text_$language"}})
			if $log->is_debug();

		foreach my $regexp (@{$phrases_before_ingredients_list{$language}}) {
			if ($product_ref->{"ingredients_text_$language"} =~ /(\s*)\b($regexp(\s*)(-|:|\r|\n)+(\s*))/is) {

				my $generic_name = $`;
				$product_ref->{"ingredients_text_$language"} = ucfirst($');

				if (
					($generic_name ne '')
					and (  (not defined $product_ref->{"generic_name_$language"})
						or ($product_ref->{"generic_name_$language"} eq ""))
					)
				{
					$product_ref->{"generic_name_$language"} = $generic_name;
					$log->debug("split_generic_name_from_ingredients",
						{language => $language, generic_name => $generic_name})
						if $log->is_debug();
				}
				last;
			}
		}
	}

	return;
}

=head2 clean_ingredients_text_for_lang ( product_ref language_code )

Perform some cleaning of the ingredients list.

The operations included in the cleaning must be 100% safe.

The function can be applied multiple times on the ingredients list.

=cut

sub clean_ingredients_text_for_lang ($text, $language) {

	$log->debug("clean_ingredients_text_for_lang - start", {language => $language, text => $text}) if $log->is_debug();

	# Remove phrases before ingredients list, but only when they are at the very beginning of the text
	# 2026/09/18: do not necessarily require a separator after, as with OCR we can have new lines replaced by spaces
	# and text like "INGREDIENTS Salt, Flour"

	foreach my $regexp (@{$phrases_before_ingredients_list{$language}}) {
		if ($text =~ /^(\s*)\b($regexp(\s*)(-|:|\r|\n)*(\s*))/is) {

			$text = ucfirst($');
		}
	}

	# turn demi - écrémé to demi-écrémé

	if (defined $prefixes_before_dash{$language}) {

		foreach my $prefix (@{$prefixes_before_dash{$language}}) {
			$text =~ s/\b($prefix) - (\w)/$1-$2/is;
		}
	}

	# Non language specific cleaning
	# Try to add missing spaces around dashes - separating ingredients

	# jus d'orange à base de concentré 14%- sucre
	$text =~ s/(\%)- /$1 - /g;

	# persil- poivre blanc -ail
	$text =~ s/(\w|\*)- /$1 - /g;
	$text =~ s/ -(\w)/ - $1/g;

	$text =~ s/^\s*(:|-)\s*//;
	$text =~ s/\s+$//;

	$log->debug("clean_ingredients_text_for_lang - done", {language => $language, text => $text}) if $log->is_debug();

	return $text;
}

=head2 cut_ingredients_text_for_lang ( product_ref language_code )

This function should be called once when getting text data from the OCR that includes an ingredients list.

It tries to remove phrases before and after the list that are not ingredients list.

It MUST NOT be applied multiple times on the ingredients list, as it could otherwise
remove parts of the ingredients list. (e.g. it looks for "Ingredients: " and remove everything before it.
If there are multiple "Ingredients:" listed, it would keep only the last one if called multiple times.

=cut

sub cut_ingredients_text_for_lang ($text, $language) {

	$log->debug("cut_ingredients_text_for_lang - start", {language => $language, text => $text}) if $log->is_debug();

	# Remove phrases before ingredients list lowercase

	$log->debug("cut_ingredients_text_for_lang - 1", {language => $language, text => $text}) if $log->is_debug();

	my $cut = 0;

	if (defined $phrases_before_ingredients_list{$language}) {

		foreach my $regexp (@{$phrases_before_ingredients_list{$language}}) {
			# The match before the regexp must be not greedy so that we don't cut too much
			# if we have multiple times "Ingredients:" (e.g. for products with 2 sub-products)
			if ($text =~ /^(.*?)\b$regexp(\s*)(-|:|\r|\n)+(\s*)/is) {
				$text = ucfirst($');
				$log->debug("removed phrases_before_ingredients_list",
					{removed => $1, kept => $text, regexp => $regexp})
					if $log->is_debug();
				$cut = 1;
				last;
			}
		}
	}

	# Remove phrases before ingredients list UPPERCASE

	$log->debug("cut_ingredients_text_for_lang - 2", {language => $language, text => $text}) if $log->is_debug();

	if ((not $cut) and (defined $phrases_before_ingredients_list_uppercase{$language})) {

		foreach my $regexp (@{$phrases_before_ingredients_list_uppercase{$language}}) {
			# INGREDIENTS followed by lowercase

			if ($text =~ /^(.*?)\b$regexp(\s*)(\s|-|:|\r|\n)+(\s*)(?=(\w?)(\w?)[a-z])/s) {
				$text =~ s/^(.*?)\b$regexp(\s*)(\s|-|:|\r|\n)+(\s*)(?=(\w?)(\w?)[a-z])//s;
				$text = ucfirst($text);
				$log->debug("removed phrases_before_ingredients_list_uppercase", {kept => $text, regexp => $regexp})
					if $log->is_debug();
				$cut = 1;
				last;
			}
		}
	}

	# Remove phrases after ingredients list

	$log->debug("cut_ingredients_text_for_lang - 3", {language => $language, text => $text}) if $log->is_debug();

	if (defined $phrases_after_ingredients_list{$language}) {

		foreach my $regexp (@{$phrases_after_ingredients_list{$language}}) {
			if ($text =~ /(?:$symbols_regexp)?\s*\b$regexp\b(.*)$/is) {
				$text = $`;
				$log->debug("removed phrases_after_ingredients_list", {removed => $1, kept => $text, regexp => $regexp})
					if $log->is_debug();
			}
		}
	}

	# Remove phrases

	$log->debug("cut_ingredients_text_for_lang - 4", {language => $language, text => $text}) if $log->is_debug();

	if (defined $ignore_phrases{$language}) {

		foreach my $regexp (@{$ignore_phrases{$language}}) {
			# substract regexp
			$text =~ s/\s*\b(?:$regexp)\s*/ /gi;
			# rm opened-closed parenthesis
			$text =~ s/\(\s?\)//g;
			# rm double commas
			$text =~ s/\s?,\s?,/,/g;
			# rm double spaces
			$text =~ s/\s+/ /g;
			# rm space before comma
			$text =~ s/\s,\s?/, /g;
		}
	}

	$log->debug("cut_ingredients_text_for_lang - 5", {language => $language, text => $text}) if $log->is_debug();

	$text = clean_ingredients_text_for_lang($text, $language);

	$log->debug("cut_ingredients_text_for_lang - done", {language => $language, text => $text}) if $log->is_debug();

	return $text;
}

sub clean_ingredients_text ($product_ref) {
	if (defined $product_ref->{languages_codes}) {

		foreach my $language (keys %{$product_ref->{languages_codes}}) {

			if (defined $product_ref->{"ingredients_text_" . $language}) {

				my $text = $product_ref->{"ingredients_text_" . $language};

				$text = clean_ingredients_text_for_lang($text, $language);

				if ($text ne $product_ref->{"ingredients_text_" . $language}) {
					$product_ref->{"ingredients_text_" . $language} = $text;
				}

				if ($language eq ($product_ref->{ingredients_lc} || $product_ref->{lc})) {
					$product_ref->{"ingredients_text"} = $product_ref->{"ingredients_text_" . $language};
				}
			}
		}
	}

	return;
}

sub is_compound_word_with_dash ($word_lc, $compound_word) {

	if (exists_taxonomy_entry($word_lc, "ingredients", $compound_word)) {
		$compound_word =~ s/ - /-/;
		return $compound_word;
	}
	else {
		return $compound_word;
	}
}

# Languages where compound words that share a part can be abbreviated with a dash:
# "rogge- en tarwebloem" (shared end), "tarwekiemen en -zemelen" (shared start)
my %languages_with_dash_abbreviated_compound_words = map {$_ => 1} qw(da de et fi is nb nl nn sv);

=head2 match_letter_case ( $word, $part )

Returns $part in uppercase if $word is in uppercase, in lowercase if $word is in lowercase, unchanged otherwise.

Used to join parts of compound words: "MALZ" + "extraktpulver" -> "MALZEXTRAKTPULVER", "solsikke" + "LECITHIN" -> "solsikkelecithin"

=cut

sub match_letter_case ($word, $part) {
	if ($word eq uc($word)) {
		return uc($part);
	}
	if ($word eq lc($word)) {
		return lc($part);
	}
	return $part;
}

=head2 complete_word_with_shared_end ( $ingredients_lc, $first_word, $complete_word )

In "rogge- en tarwebloem", "rogge" ($first_word) shares its end with "tarwebloem" ($complete_word).

Returns $first_word completed with the longest end of $complete_word that makes a known ingredient
(e.g. "roggebloem"), or undef if there is none.

=cut

sub complete_word_with_shared_end ($ingredients_lc, $first_word, $complete_word) {
	# try the longest ends first: "Weizen- und Roggenvollkornmehl" -> "Weizenvollkornmehl" rather than "Weizenmehl"
	# the end must leave at least 1 letter of $complete_word, and be at least 3 letters long
	for (my $start = 1; $start <= length($complete_word) - 3; $start++) {
		my $candidate = $first_word . match_letter_case($first_word, substr($complete_word, $start));
		# "palm- en palmpitolie": "palm" + "pitolie" gives back the complete word, it is not the shared end
		next if lc($candidate) eq lc($complete_word);
		if (exists_taxonomy_entry($ingredients_lc, "ingredients", $candidate)) {
			return $candidate;
		}
	}
	return;
}

=head2 complete_word_with_shared_start ( $ingredients_lc, $complete_word, $last_word )

In "tarwekiemen en -zemelen", "zemelen" ($last_word) shares its start with "tarwekiemen" ($complete_word).

Returns $last_word preceded by the longest start of $complete_word that makes a known ingredient
(e.g. "tarwezemelen"), or undef if there is none.

=cut

sub complete_word_with_shared_start ($ingredients_lc, $complete_word, $last_word) {
	# try the longest starts first, they must leave at least 1 letter of $complete_word, and be at least 2 letters long
	for (my $length = length($complete_word) - 1; $length >= 2; $length--) {
		my $start = substr($complete_word, 0, $length);
		my $candidate = $start . match_letter_case($start, $last_word);
		next if lc($candidate) eq lc($complete_word);
		if (exists_taxonomy_entry($ingredients_lc, "ingredients", $candidate)) {
			return $candidate;
		}
	}
	return;
}

=head2 expand_shared_end_compound_words ( $ingredients_lc, $first_words, $and_word, $complete_word, $original )

Callback for develop_dash_abbreviated_compound_words(): "rogge- , spelt- en tarwebloem" -> "roggebloem, speltbloem, tarwebloem"

$first_words contains the words with a dash before $and_word, $complete_word the full word after it.
Returns $original unchanged if the abbreviated form is itself a known ingredient
(e.g. Estonian "lõhna- ja maitseained" for flavouring), or if one of the completed words is not a known ingredient.

=cut

=head2 join_expanded_compound_words ( $ingredients_lc, $complete_word, @expanded_words )

Returns the expanded words separated by commas ("roggebloem, tarwebloem"),
or only $complete_word if all the expanded words are synonyms of the same ingredient:
Finnish "aromi- ja makuaineet" -> "makuaineet", as "aromiaineet" and "makuaineet" are both flavourings,
and listing them separately would count 1 ingredient twice.

=cut

sub join_expanded_compound_words ($ingredients_lc, $complete_word, @expanded_words) {
	my %ingredient_ids = ();
	foreach my $expanded_word (@expanded_words) {
		$ingredient_ids{canonicalize_taxonomy_tag($ingredients_lc, "ingredients", $expanded_word)} = 1;
	}
	if (scalar(keys %ingredient_ids) == 1) {
		return $complete_word;
	}
	return join(", ", @expanded_words);
}

sub expand_shared_end_compound_words ($ingredients_lc, $first_words, $and_word, $complete_word, $original) {
	if (exists_taxonomy_entry($ingredients_lc, "ingredients", "$first_words- $and_word $complete_word")) {
		return $original;
	}
	my @expanded_words = ();
	foreach my $first_word (split(/[\s,-]+/, $first_words)) {
		next if $first_word eq '';
		my $expanded_word = complete_word_with_shared_end($ingredients_lc, $first_word, $complete_word);
		if (not defined $expanded_word) {
			return $original;
		}
		push @expanded_words, $expanded_word;
	}
	push @expanded_words, $complete_word;
	return join_expanded_compound_words($ingredients_lc, $complete_word, @expanded_words);
}

=head2 expand_shared_start_compound_words ( $ingredients_lc, $complete_word, $last_word, $original )

Callback for develop_dash_abbreviated_compound_words(): "tarwekiemen en -zemelen" -> "tarwekiemen, tarwezemelen"

Returns $original unchanged if $last_word cannot be completed with the start of $complete_word to make a known ingredient.

=cut

sub expand_shared_start_compound_words ($ingredients_lc, $complete_word, $last_word, $original) {
	my $expanded_word = complete_word_with_shared_start($ingredients_lc, $complete_word, $last_word);
	if (not defined $expanded_word) {
		return $original;
	}
	return join_expanded_compound_words($ingredients_lc, $complete_word, $complete_word, $expanded_word);
}

=head2 develop_dash_abbreviated_compound_words ( $ingredients_lc, $text, $and_without_spaces )

In languages with compound words, two words that share a part can be abbreviated with a dash:

- shared end: "rogge- en tarwebloem" -> "roggebloem, tarwebloem", "Weizen- und Roggenmehl" -> "Weizenmehl, Roggenmehl"
- shared start: "tarwekiemen en -zemelen" -> "tarwekiemen, tarwezemelen", "Weizenkeime und -kleie" -> "Weizenkeime, Weizenkleie"

The split point is not known, so we try all of them and keep the first one that gives a known ingredient
in the taxonomy. If there is none, the text is left unchanged.

This is called after the dashes have been normalized (so "rogge- en" may have become "rogge - en"),
and after develop_ingredients_categories_and_types() which handles some of those cases with the category
(e.g. Danish "solsikke- og rapsolie" -> "olie (solsikkeolie, rapsolie)").

Returns the modified $text.

=cut

sub develop_dash_abbreviated_compound_words ($ingredients_lc, $text, $and_without_spaces) {

	return $text if not $languages_with_dash_abbreviated_compound_words{$ingredients_lc};

	# mono-, di-, tri- prefixes are handled separately: "mono- en diglyceriden" must stay 1 ingredient (E471)
	my $multi_prefix = '(?:mono|di|tri|tetra|poly)';

	# shared end: "rogge- en tarwebloem", "rogge-, spelt- en tarwebloem"
	$text =~ s/
		(?<![\p{L}-])
		((?:(?!$multi_prefix\b)\p{L}{2,}\s*-\s*,\s*)*(?!$multi_prefix\b)\p{L}{2,})\s*-\s*($and_without_spaces)\s+(\p{L}{3,})\b
		/expand_shared_end_compound_words($ingredients_lc, $1, $2, $3, $&)/igex;

	# shared start: "tarwekiemen en -zemelen"
	$text =~ s/
		(?<![\p{L}-])
		(\p{L}{3,})\s+(?:$and_without_spaces)\s*-\s*(\p{L}{3,})\b
		/expand_shared_start_compound_words($ingredients_lc, $1, $2, $&)/igex;

	return $text;
}

=head2 develop_coordinated_modifiers_with_shared_noun ( $ingredients_lc, $text, $and_without_spaces )

"rode en witte druiven" -> "rode druiven, witte druiven", "red and white grapes" -> "red grapes, white grapes"

Several coordinated modifiers (e.g. adjectives) can share the last word (the noun) of an ingredient.
The noun is repeated for each modifier, but only if every "modifier noun" combination is a known
ingredient in the taxonomy, so that e.g. "zoute en zoete drop" is left unchanged.

Lists of modifiers separated by commas ("rode, witte en gele druiven") are not expanded:
the comma is an ingredients separator, so the match starts after it.

Returns the modified $text.

=cut

sub develop_coordinated_modifiers_with_shared_noun ($ingredients_lc, $text, $and_without_spaces) {

	# work on one ingredient at a time: the shared noun is the last word before a separator, a percentage or the end
	# named captures, as $separators contains capturing groups
	$text =~ s/
		(?<prefix>^|$separators\s*)
		(?<modifiers>(?:\p{L}{2,}\s+)+?)
		($and_without_spaces)(?!\p{L})\s+
		(?<last_modifier>\p{L}{2,})\s+
		(?<noun>\p{L}{2,})
		(?=$separators|\d|$)
		/expand_coordinated_modifiers_with_shared_noun($ingredients_lc, $+{prefix}, $+{modifiers}, $+{last_modifier}, $+{noun}, $&)/igex;

	return $text;
}

=head2 expand_coordinated_modifiers_with_shared_noun ( $ingredients_lc, $prefix, $modifiers, $last_modifier, $noun, $original )

Callback for develop_coordinated_modifiers_with_shared_noun():
"rode en witte druiven" -> "rode druiven, witte druiven"

Returns $original unchanged if:

- the whole phrase is a known ingredient,
- one of the modifiers is a known ingredient on its own: in "fish and fish derivatives", "egg and egg yolk",
"sugar and glucose syrup" or "milk and cocoa powder", the words before "and" are ingredients, not modifiers,
- or one of the "modifier noun" combinations is not a known ingredient.

=cut

sub expand_coordinated_modifiers_with_shared_noun ($ingredients_lc, $prefix, $modifiers, $last_modifier, $noun,
	$original)
{

	# the phrase without the separator before it, e.g. "rode en witte druiven"
	my $phrase = substr($original, length($prefix));
	if (exists_taxonomy_entry($ingredients_lc, "ingredients", $phrase)) {
		return $original;
	}

	my @modifiers = (split(/\s+/, $modifiers), $last_modifier);
	my @expanded_words = ();
	foreach my $modifier (@modifiers) {
		next if $modifier eq '';
		if (exists_taxonomy_entry($ingredients_lc, "ingredients", $modifier)) {
			return $original;
		}
		my $expanded_word = "$modifier $noun";
		if (not exists_taxonomy_entry($ingredients_lc, "ingredients", $expanded_word)) {
			return $original;
		}
		push @expanded_words, $expanded_word;
	}
	# if all the expanded words are the same ingredient, keep the first one rather than the bare noun
	return $prefix . join_expanded_compound_words($ingredients_lc, $expanded_words[0], @expanded_words);
}

# additive class + additive (e.g. "colour caramel" -> "colour : caramel"
# warning: the additive class may also be the start of the name of an additive.
# e.g. "regulatory kwasowości: kwas cytrynowy i cytryniany sodu." -> "kwas" means acid / acidifier.
sub separate_additive_class ($ingredients_lc, $additive_class, $spaces, $colon, $after) {

	my $and = $and{$ingredients_lc} || " and ";

	# check that we have an additive after the additive class
	# keep only what is before the first separator
	$after =~ s/^$separators+//;
	#print STDERR "separate_additive_class - after 1 : $after\n";
	$after =~ s/^(.*?)$separators(.*)$/$1/;
	#print STDERR "separate_additive_class - after 2 : $after\n";

	# A class directly followed by "and" starts a list, not its substance.
	# Check before stopword removal, and keep a comma so additive extraction sees each item.
	if ((" $after" =~ s/\s+/ /gr) =~ /^(?:$and)/i) {
		return $additive_class . ", ";
	}

	# also look if we have additive 1 and additive 2
	my ($after1, $after2);
	if ($after =~ /$and/i) {
		$after1 = $`;
		$after2 = $`;
	}

	# also check that we are not separating an actual ingredient
	# e.g. acide acétique -> acide : acétique

	if (
		(
			not(
				exists_taxonomy_entry($ingredients_lc, "ingredients", $additive_class . " " . $after)
				or ((defined $after1)
					and exists_taxonomy_entry($ingredients_lc, "ingredients", $additive_class . " " . $after1))
			)
		)
		and (
			# we use the ingredients taxonomy here as some additives like "soy lecithin" are currently in the ingredients taxonomy
			# but not in the additives taxonomy
			exists_taxonomy_entry($ingredients_lc, "ingredients", $after)
			or ((defined $after2)
				and exists_taxonomy_entry($ingredients_lc, "ingredients", $after2))
		)
		)
	{
		#print STDERR "separate_additive_class - after is an additive\n";
		return $additive_class . " : ";
	}
	else {
		#print STDERR "separate_additive_class - after is not an additive\n";
		return $additive_class . $spaces . $colon;
	}
}

=head2 normalize_additive_code ($prefix, $number, $letter, $variant, $original) - normalize a food or feed code

This function is used inside regular expressions to turn additives to a normalized form.

Feed codes are normalized only when the complete code is a known synonym. Unlike
E-number variants, an unknown feed-code suffix must not fall back to a base code.

=cut

sub normalize_additive_code ($prefix, $number, $letter, $variant, $original) {

	# $number  ->  e.g. 160
	# $letter  ->  e.g. a
	# $variant ->  e.g. ii

	my $additive = lc($prefix) . $number . ($letter // '');
	(my $variant_id = lc($variant // '')) =~ s/[^a-z]//g;
	if (lc($prefix) ne 'e') {
		$additive = lc($additive);
		my $exists;
		canonicalize_taxonomy_tag('xx', 'ingredients', $additive . $variant_id, \$exists);
		return $original if not $exists;
		# Keep parentheses: they also delimit the code from an unknown trailing name.
		return $additive . (($original =~ /\(/) ? "($variant_id)" : $variant_id);
	}
	if (defined $variant) {
		$variant =~ s/^\(//;
		$variant =~ s/\)$//;
		# keep the variant only if the additives taxonomy knows it: "E330 (i)" is E330,
		# while "E160a (ii)" is a distinct additive (plant carotenes)
		if (exists_taxonomy_tag("additives", "en:" . lc($additive . $variant_id))) {
			$additive .= $variant;
		}
	}
	return $additive;
}

=head2 develop_ingredients_categories_and_types ( $ingredients_lc, $text ) - turn "oil (sunflower, olive and palm)" into "sunflower oil, olive oil, palm oil"

Some ingredients are specified by an ingredient "category" (e.g. "oil", "flavouring") and a "type" (e.g. "sunflower", "palm" or "strawberry", "vanilla").

Sometimes, the category is mentioned only once for several types:
"strawberry and vanilla flavourings", "vegetable oil (palm, sunflower)".

This function lists each individual ingredient:
"oil (sunflower, olive and palm)" becomes "sunflower oil, olive oil, palm oil"

=head3 Arguments

=head4 Language

=head4 Ingredients list text

=head3 Return value

=head4 Transformed ingredients list text

=cut

=head3 %ingredients_categories_and_types

For each language, we list the categories and types of ingredients that can be combined when the ingredient list
contains something like "<category> (<type1>, <type2> and <type3>)"

We can also provide a list of alternate_names, so that we can have a category like "oils and fats" and generate
entries like "sunflower oil", "cocoa fat" when the ingredients list contains "oils and fats (sunflower, cocoa)".

Alternate names need to contain "<type>" which will be replaced by the type.

This can be especially useful in languages like German where we can create compound words with the type and the category*
like "Kokosnussöl" or "Sonnenblumenfett":

	de => [
		{
			categories => ["pflanzliches Fett", "pflanzliche Öle", "pflanzliche Öle und Fette", "Fett", "Öle"],
			types => ["Avocado", "Baumwolle", "Distel", "Kokosnuss", "Palm", "Palmkern", "Raps", "Shea", "Sonnenblumen",],
			# Kokosnussöl, Sonnenblumenfett
			alternate_names => ["<type>fett", "<type>öl"],
		},
	],

Simple plural (just an additional "s" at the end) will be added in the regexp.

Note that a "<categories> ([list of types])" enumeration will be developed only if all the types can be matched
to the specified types in ingredients_categories_and_types.

=cut

# plant names in Slovenian oil and fat lists, shared by the oils and fats entries
my @sl_oil_and_fat_plants
	= ("kokosov oreh", "oljna ogrščica", "oljna palma", "palma", "palmina koščica", "palmine koščice", "sončnica",);

my @fr_oil_and_fat_types = (
	"arachide", "avocat", "carthame", "chanvre",
	"coco", "colza", "coprah", "coton",
	"graines de colza", "illipe", "karité", "lin",
	"mangue", "noisette", "noix", "noyaux de mangue",
	"olive", "olive extra", "olive vierge", "olive extra vierge",
	"olive vierge extra", "palme", "palmiste", "pépins de raisin",
	"sal", "sésame", "soja", "tournesol",
	"tournesol oléique",
);
my $fr_oil_and_fat_modifiers
	= '(?: (?:végétale|bio|biologique|(?:partiellement |totalement |non(?:-| |))hydrogénée?)s?)*';

my %ingredients_categories_and_types = (

	en => [
		# flavours
		{
			# categories
			categories => ["flavouring",],
			# types
			types => ["natural", "nature identical",],
		},
		# oils
		{
			# categories
			categories => ["oil", "vegetable oil", "vegetal oil",],
			# types
			# note: multi-word types (e.g. "palm kernel", "palm stearin") must be listed
			# before "palm", otherwise the regex matches only "palm" and leaves the
			# trailing word (e.g. "stearin") as an unexpanded ingredient.
			types => [
				"avocado", "coconut", "colza", "cottonseed", "olive", "palm kernel",
				"palm stearin", "palm", "rapeseed", "safflower", "shea", "sunflower",
			],
		},
	],

	bg => [
		# oil and fat
		{
			categories => ["растителни масла"],
			types => ["рапично", "слънчогледово",],
			alternate_names => ["<type> масло"],
		},
	],

	cs => [
		# oil
		{
			categories => ["rostlinný olej", "rostlinné oleje"],
			types => ["bambucký", "kokosový", "olivový", "palmojádrový", "palmový", "řepkový", "slunečnicový",],
			alternate_names => ["<type> olej"],
		},
		# fat
		{
			categories => ["rostlinný tuk", "rostlinné tuky"],
			types => ["bambucký", "kokosový", "olivový", "palmojádrový", "palmový", "řepkový", "slunečnicový",],
			alternate_names => ["<type> tuk"],
		},
	],

	da => [
		# oil
		# (separate from fat, so that "vegetabilsk olie (palme)" gives "palmeolie" and not "palmefedt")
		{
			categories => ["olie", "olier", "vegetabilsk olie", "vegetabilske olier"],
			types => ["avocado", "kokos", "majs", "oliven", "palme", "raps", "sal", "shea", "soja", "solsikke"],
			alternate_names => ["<type>olie"],
		},
		# fat
		{
			categories => ["fedt", "fedtstoffer", "vegetabilsk fedt", "vegetabilske fedtstoffer"],
			types => ["avocado", "kokos", "majs", "oliven", "palme", "raps", "sal", "shea", "soja", "solsikke"],
			alternate_names => ["<type>fedt"],
		},
		# protein
		{
			categories => ["protein", "proteiner", "vegetabilsk protein", "vegetabilske proteiner"],
			types => [
				"ærte", "havre", "kartoffel", "kikærte", "mælke", "majs",
				"raps", "ris", "soja", "svampe", "solsikke", "hvede"
			],
			alternate_names => ["<type>protein"],
		},
	],

	de => [
		# oil
		{
			categories => ["pflanzliche Öle", "pflanzliches Öl", "Pflanzenöl", "Öle"],
			# note: "Oliven" and "Sonnenblumen" must be listed before "Olive" and "Sonnenblume",
			# otherwise the regex matches only the singular and leaves the trailing "n"
			types => [
				"Avocado", "Baumwolle", "Distel", "Kokosnuss", "Oliven", "Olive",
				"Palm", "Palmkern", "Raps", "Shea", "Sonnenblumen", "Sonnenblume",
			],
			# Kokosnussöl, Olivenöl (from "Olive"), Sonnenblumenöl (from "Sonnenblume")
			alternate_names => ["<type>öl", "<type>nöl", "<type>fett", "<type>nfett"],
		},
		# oil and fat
		{
			categories => ["pflanzliches Fett", "pflanzliche Öle und Fette", "Fett", "Pflanzenfett"],
			types => [
				"Avocado", "Baumwolle", "Distel", "Kokosnuss", "Oliven", "Olive",
				"Palm", "Palmkern", "Raps", "Shea", "Sonnenblumen", "Sonnenblume",
			],
			# Kokosnussöl, Sonnenblumenfett
			alternate_names => ["<type>fett", "<type>nfett", "<type>öl", "<type>nöl"],
		},
		# plant protein
		{
			categories => ["pflanzliche Proteine", "Pflanzliches Eiweiß", "Pflanzliches Eiweiss"],
			types => [
				"Ackerbohnen", "Erbsen", "Hafer", "Kartoffel", "Kichererbsen", "Pilz",
				"Reis", "Soja", "Sonnenblumen", "Weizen"
			],
			# haferprotein
			alternate_names => ["<type>protein", "<type>eiweiß"],
		},
		# starch
		{
			categories => ["Stärke"],
			types => ["Mais", "Weizen"],
		},
	],

	es => [
		# oils
		{
			categories => ["aceite", "aceite vegetal", "aceites vegetales"],
			types =>
				["aguacate", "coco", "colza", "girasol", "linaza", "nabina", "oliva", "palma", "palmiste", "soja",],
			alternate_names => ["aceite de <type>", "aceite d'<type>"],
		},
	],

	et => [
		# oils
		{
			categories => ["taimne õli", "taimsed õlid",],
			types => ["palmituuma", "päevalille", "kookose", "kookos", "palmi", "rapsi", "shea",],
			alternate_names => ["<type>õli"],
		},
		# fats
		{
			categories => ["taimne rasv", "taimsed rasvad",],
			types => ["palmituuma", "võiseemiku", "päevalille", "kookose", "kookos", "palmi", "rapsi", "shea",],
			alternate_names => ["<type>rasv"],
		},
	],

	fr => [
		# huiles, and mixed categories such as "huiles et graisses"
		{
			categories => [
				'(?:(?:graisse|stéarine|matière\s? grasse)s? et )?huiles?(?: et (?:graisse|stéarine|matière\s? grasse)s?)?'
					. $fr_oil_and_fat_modifiers,
			],
			types => [@fr_oil_and_fat_types],
			alternate_names => [
				"huile de <type>",
				"huile d'<type>",
				"matière grasse de <type>",
				"graisse de <type>",
				"stéarine de <type>"
			],
		},
		# graisses: fat names first, the oil only for a type with no fat name
		{
			categories => ['(?:graisse|stéarine|matière\s? grasse)s?' . $fr_oil_and_fat_modifiers,],
			types => [@fr_oil_and_fat_types],
			alternate_names => [
				"graisse de <type>",
				"graisse d'<type>",
				"matière grasse de <type>",
				"matière grasse d'<type>",
				"stéarine de <type>",
				"huile de <type>",
				"huile d'<type>"
			],
		},
		# (natural) extract
		{
			categories => ["extrait", "extrait naturel",],
			types => [
				"café", "chicorée", "curcuma", "houblon", "levure", "malt",
				"muscade", "poivre", "poivre noir", "romarin", "thé", "thé vert",
				"thym",
			]
		},
		# plant protein
		{
			categories => ["protéines végétales",],
			types => [
				"avoine", "blé", "champignon", "colza", "fève", "pois",
				"pois chiche", "pomme de terre", "riz", "soja", "tournesol",
			],
			alternate_names => ["protéine de <type>", "protéine d'<type>", "protéines de <type>", "protéines d'<type>"],
		},
		# lecithin
		{
			categories => ["lécithine",],
			types => ["colza", "soja", "soja sans ogm", "tournesol",]
		},
		# natural flavouring
		{
			categories => [
				"arôme naturel",
				"arômes naturels",
				"arôme artificiel",
				"arômes artificiels",
				"arômes naturels et artificiels", "arômes",
			],
			types => [
				"abricot", "ail", "amande", "amande amère",
				"agrumes", "aneth", "boeuf", "cacao",
				"cannelle", "caramel", "carotte", "carthame",
				"cassis", "céleri", "cerise", "curcuma",
				"cumin", "citron", "citron vert", "crustacés",
				"estragon", "fenouil", "figue", "fraise",
				"framboise", "fromage de chèvre", "fruit", "fruit de la passion",
				"fruits de la passion", "fruits de mer", "fumée", "gentiane",
				"herbes", "jasmin", "laurier", "lime",
				"limette", "mangue", "menthe", "menthe crêpue",
				"menthe poivrée", "muscade", "noix", "noix de coco",
				"oignon", "olive", "orange", "orange amère",
				"origan", "pamplemousse", "pamplemousse rose", "pêche",
				"piment", "pistache", "porc", "pomme",
				"poire", "poivre", "poisson", "poulet",
				"réglisse", "romarin", "rose", "rhum",
				"sauge", "saumon", "sureau", "thé",
				"thym", "vanille", "vanille de Madagascar", "autres agrumes",
			]
		},
		# chemical substances
		{
			categories => [
				"carbonate", "carbonates acides", "chlorure", "citrate",
				"iodure", "nitrate", "diphosphate", "diphosphate",
				"phosphate", "sélénite", "sulfate", "hydroxyde",
				"sulphate",
			],
			types => [
				"aluminium", "ammonium", "calcium", "cuivre", "fer", "magnésium",
				"manganèse", "potassium", "sodium", "zinc",
			],
			# avoid turning "carbonates d'ammonium et de sodium" into "carbonates (carbonates d'ammonium, carbonates de sodium)"
			# as "carbonates" is an additive
			do_not_output_parent => 1,
		},
		# peppers
		{categories => ["piment", "poivron"], types => ["vert", "jaune", "rouge",], of_bool => 0,},
	],

	hu => [
		# oils
		{
			categories => ["növényi olajok"],
			types => ["repce", "napraforgó",],
			alternate_names => ["<type>olaj"],
		},
		# starch
		{
			categories => ["keményítő"],
			types => ["kukorica", "búza",],
			alternate_names => ["<type>keményítő"],
		},
	],

	hr => [
		# cheeses
		{
			categories => ["sirevi",],
			types => ["polutvrdi", "meki",]
		},
		# coffees
		{
			categories => ["kave",],
			types => ["arabica", "robusta",]
		},
		# concentrated (juice)
		{
			categories =>
				["koncentrat soka", "koncentrati", "koncentrirane kaše", "koncentrirani sok od", "ugośćeni sok",],
			types => [
				"banana", "biljni", "breskva", "cikle", "crne mrkve", "crnog korijena",
				"guava", "hibiskusa", "jabuka", "limuna", "mango", "naranče",
				"voćni",
			]
		},
		# flavouring
		{
			categories => ["prirodna aroma", "prirodne arome",],
			types => ["citrusa sa ostalim prirodnim aromama", "limuna", "mente", "mente s drugim prirodnim aromama",]
		},
		# flours
		{
			categories => ["brašno",],
			types => ["pšenično bijelo tip 550", "pšenično polubijelo tip 850", "pšenično",]
		},
		# leaves
		{
			categories => ["list",],
			types => ["gunpowder", "Camellia sinensis", "folium",]
		},
		# malts
		{
			categories => ["slad",],
			types => ["ječmeni", "pšenični",]
		},
		# meats
		{
			categories => ["meso",],
			types => ["svinjsko", "goveđe",]
		},
		# milk
		{
			categories => ["mlijeko",],
			types => ["s 1.0% mliječne masti",]
		},
		# oils and fats
		{
			categories => ["biljna mast", "biljna ulja", "biljne masti", "ulja",],
			types => [
				"koskos", "kukuruzno u različitim omjerima",
				"palma", "palmina", "palmine", "repičina", "repičino", "sojino", "suncokretovo",
			]
		},
		# seeds
		{
			categories => ["sjemenke",],
			types => ["lan", "suncokret",]
		},
		# starchs
		{
			categories => ["škrob",],
			types => ["kukuruz", "kukuruzni", "krumpirov", "pšenica"]
		}
	],

	lt => [
		# oils
		{
			categories => ["augaliniai aliejai", "augalinis aliejus", "aliejai", "aliejus",],
			types => [
				"palmių branduolių", "alyvpalmių branduolių", "alyvpalmių", "palmių",
				"kokosų", "rapsų", "saulėgrąžų", "kukurūzų",
				"sviestmedžių", "sviestmedžio", "taukmedžio", "avižų",
			],
			alternate_names => ["<type> aliejus"],
		},
		# fats
		{
			categories => ["augaliniai riebalai", "riebalai",],
			types => [
				"palmių branduolių", "alyvpalmių branduolių", "alyvpalmių", "palmių",
				"kokosų", "rapsų", "saulėgrąžų", "kukurūzų",
				"sviestmedžių", "sviestmedžio", "taukmedžio",
			],
			alternate_names => ["<type> riebalai"],
		},
	],

	lv => [
		# fibres
		{
			categories => ["šķiedrvielas",],
			types => ["kartupeļu", "ceļmalītes",],
		},
		# oils and fats
		{
			categories => ["augu eļļas un tauki", "augu tauki un eļļas",],
			types => ["kokosriekstu", "palmu kodolu", "palmu sēklu", "palmu", "rapšu sēklu", "rapšu", "saulespuķu",],
			alternate_names => ["<type> eļļa", "<type> tauki"],
		},
		# oils
		{
			categories => ["augu eļļa",],
			types => ["kokosriekstu", "palmu kodolu", "palmu sēklu", "palmu", "rapšu sēklu", "rapšu", "saulespuķu",],
			alternate_names => ["<type> eļļa"],
		},
		# fats
		{
			categories => ["augu tauki",],
			types => ["kokosriekstu", "palmu kodolu", "palmu sēklu", "palmu", "rapšu sēklu", "rapšu", "saulespuķu",],
			alternate_names => ["<type> tauki"],
		},
	],

	pl => [
		# oils and fats
		{
			categories => [
				"olej",
				"olej roślinny",
				"oleje",
				"oleje roślinne",
				"tłuszcze",
				"tłuszcze roślinne",
				"tłuszcz roślinny",
			],
			types => [
				"rzepakowy", "z oliwek", "palmowy", "słonecznikowy",
				"kokosowy", "sojowy", "shea", "palmowy utwardzony",
				"palmowy nieutwardzony",
			],
		},
		# concentrates
		{
			categories => [
				"koncentraty",
				"koncentraty roślinne",
				"soki z zagęszczonych soków z",
				"soki owocowe", "przeciery", "przeciery z", "soki owocowe z zagęszczonych soków owocowych",
			],
			types => [
				"jabłek", "pomarańczy", "marchwi", "bananów", "brzoskwiń", "gujawy",
				"papai", "ananasów", "mango", "marakui", "liczi", "kiwi",
				"limonek", "jabłkowy", "marchwiowy", "bananowy", "pomarańczowy"
			],
		},
		# flours
		{
			categories => ["mąki", "mąka"],
			types => [
				"pszenna", "kukurydziana", "ryżowa", "pszenna pełnoziarnista",
				"orkiszowa", "żytnia", "jęczmienna", "owsiana",
				"jaglana", "gryczana",
			],
		},
		#meat
		{
			categories => ["mięso", "mięsa"],
			types => ["wieprzowe", "wołowe", "drobiowe", "z kurczaka", "z indyka", "cielęce"],
		},
	],

	ru => [
		# oils
		{
			categories => ['масло(?: растительное)?',],
			types => [
				"Подсолнечное", "Пальмовое", "Рапсовое", "Кокосовое", "горчицы", "Соевое",
				"Пальмоядровое", "Оливковое", "пальм",
			],
		},
	],

	rs => [
		# starcgh
		{
			categories => ['škrob'],
			types => ["kukuruzni", "pšenični",],
		},
	],

	sk => [
		# oils
		{
			categories => ['rastlinné oleje', 'rastlinný olej'],
			types => [
				"kokosový", "kukuričný", "ľanový", "olivový", "palmojadrový", "palmový",
				"repkový", "slnečnicový", "sójový",
			],
			alternate_names => ["<type> olej"],
		},
		# fats
		{
			categories => ['rastlinné tuky', 'rastlinný tuk'],
			types => ["kokosový", "palmojadrový", "palmový",],
			alternate_names => ["<type> tuk"],
		},
	],

	sl => [
		# oils: neuter adjectives (palmovo olje)
		{
			categories => [
				'rastlinska olja',
				'rastlinski olji',
				'rastlinsko olje',
				'rastlinska olja in maščobe',
				'rastlinske maščobe in olja',
			],
			types => [
				@sl_oil_and_fat_plants, "kokosovo", "koruzno", "laneno",
				"palmino", "palmovo", "repično", "sojino",
				"sončnično",
			],
			alternate_names => ["<type> olje"],
		},
		# fats: feminine adjectives (palmova maščoba)
		{
			categories => ['rastlinska maščoba', 'rastlinska mast', 'rastlinske maščobe', 'rastlinski maščobi',],
			types => [@sl_oil_and_fat_plants, "karitejeva", "kokosova", "palmina", "palmova", "repična", "sojina",],
			alternate_names => ["<type> maščoba"],
		},
		# starch
		{
			categories => ['škrob'],
			types => ["koruzni", "pšenični",],
		},
	],

	sv => [
		# concentrate from …
		{
			categories => ['koncentrat från'],
			types => [
				"fläderbär", "hallon", "hibiskus", "jordgubb", "lime", "morot",
				"persika", "rädisa", "safflor", "spirulina", "svarta vinbär", "svart morot",
				"äpple",
			],
			alternate_names => ["<type> från koncentrat"],
		},
	],

	tr => [
		# oil
		{
			categories => ["bitkisel yağ", "bitkisel yağlar", "bitkisel sıvı yağ",],
			# longer types first: "palm çekirdeği" before "palm çekirdek" before "palm"
			types => [
				"ayçiçek", "fındık", "hindistan cevizi", "kanola",
				"kolza", "mısır", "palm çekirdeği", "palm çekirdek",
				"palm", "pamuk", "soya", "susam",
			],
			alternate_names => ["<type> yağı"],
		},
	],

);

# Keyed by language: the patterns depend only on $ingredients_lc
my %categories_and_types_regexps = ();

sub init_categories_and_types_regexps($ingredients_lc) {

	if (not exists $categories_and_types_regexps{$ingredients_lc}) {

		init_percent_or_quantity_regexps($ingredients_lc);

		my $percent_or_quantity_regexp = $percent_or_quantity_regexps{$ingredients_lc};
		# Make capturing groups non-capturing, while keeping escaped and special (?...) groups unchanged
		$percent_or_quantity_regexp =~ s/\((?!\?)/(?:/g;

		my $and = ' - ';
		if (defined $and{$ingredients_lc}) {
			$and = $and{$ingredients_lc};
		}
		my $of = ' - ';
		if (defined $of{$ingredients_lc}) {
			$of = $of{$ingredients_lc};
		}
		my $and_of = ' - ';
		if (defined $and_of{$ingredients_lc}) {
			$and_of = $and_of{$ingredients_lc};
		}
		my $and_or = ' - ';
		if (defined $and_or{$ingredients_lc}) {
			$and_or = $and_or{$ingredients_lc};
		}

		foreach my $categories_and_types_ref (@{$ingredients_categories_and_types{$ingredients_lc}}) {
			my $category_regexp = "";
			foreach my $category (@{$categories_and_types_ref->{categories}}) {
				$category_regexp .= '|' . $category . '|' . $category . 's';
				my $unaccented_category = unac_string_perl($category);
				if ($unaccented_category ne $category) {
					$category_regexp .= '|' . $unaccented_category . '|' . $unaccented_category . 's';
				}
			}
			$category_regexp =~ s/^\|//;

			if ($ingredients_lc eq "en") {
				$category_regexp = '(?:organic |fair trade )*(?:' . $category_regexp . ')(?:' . $symbols_regexp . ')*';
			}
			elsif ($ingredients_lc eq "fr") {
				$category_regexp
					= '(?:' . $category_regexp . ')(?: bio| biologique| équitable|s|\s|' . $symbols_regexp . ')*';
			}
			else {
				$category_regexp = '(?:' . $category_regexp . ')(?:' . $symbols_regexp . ')*';
			}

			# Also match % after the category (e.g. "vegetal oil 45% (palm, rapeseed)"
			$category_regexp .= '\s*(?:' . $percent_or_quantity_regexp . ')?';

			my $type_regexp = "";
			foreach my $type (@{$categories_and_types_ref->{types}}) {
				$type_regexp .= '|' . $type . '|' . $type . 's';
				my $unaccented_type = unac_string_perl($type);
				if ($unaccented_type ne $type) {
					$type_regexp .= '|' . $unaccented_type . '|' . $unaccented_type . 's';
				}
			}
			$type_regexp =~ s/^\|//;

			#$log->debug("develop_ingredients_categories_and_types", { category_regexp => $category_regexp, type_regexp => $type_regexp}) if $log->is_debug();

			my $of_bool = 1;
			if (defined $categories_and_types_ref->{of_bool}) {
				$of_bool = $categories_and_types_ref->{of_bool};
			}

			push @{$categories_and_types_regexps{$ingredients_lc}}, {

				categories_and_types_ref => $categories_and_types_ref,
				of_bool => $of_bool,

				# arôme naturel de citron-citron vert et d'autres agrumes
				# -> separate types
				dash_separated_types => qr/($type_regexp)-($type_regexp)/i,

				# vegetable oil (palm, sunflower and olive) -> palm vegetable oil, sunflower vegetable oil, olive vegetable oil
				# Note: not using the /x modifier to put spaces in the regexp, as it doesn't work if the interpolated variables contain spaces themselves...
				category_then_enumeration =>
					qr/($category_regexp)(?::|\(|\[| | $of )+((($type_regexp)($symbols_regexp|\s)*(\s|\/|\s\/\s|\s-\s|,|,\s|$and|$of|$and_of|$and_or)+)+($type_regexp)($symbols_regexp|\s)*)\b(\s?(\)|\]))?/i,

				# vegetable oil (palm) -> palm vegetable oil
				# huile végétale (colza)
				category_then_single_type =>
					qr/($category_regexp)\s?(?:\(|\[)\s?($type_regexp)($symbols_regexp|\s)*\b(\s?(\)|\]))/i,

				# vegetable oil: palm
				# huile végétale : colza,
				category_colon_type => qr/($category_regexp)\s?(?::)\s?($type_regexp)(?=$separators|.|$)/i,

				# ječmeni i pšenični slad (barley and wheat malt) -> ječmeni slad, pšenični slad
				# Also match German "A und B-C" where C is a category (e.g. "Palm und Kokosnuss-Pflanzenfett")
				# We have |-$and| and | -$and| to match "Palm- und Kokosnuss-Pflanzenfett" and "Palm - und Kokosnuss-Pflanzenfett"
				types_then_category =>
					qr/((?:(?:$type_regexp)(?: |\/| \/ | - |- |,|, |$and|-$and| -$and|$of|$and_of|$and_or)+)+(?:$type_regexp))\s*(?:-)?($category_regexp)/i,

				# fr: huiles végétales en quantité variable et huile de palme -> huile végétale en quantité variable, huile végétale de palme
				a_et_b_de_c => qr/($category_regexp) et ($category_regexp)(?:$of)?($type_regexp)/i,

				# $text =~ s/($category_regexp)(?::|\(|\[| | de | d')+((($type_regexp)($symbols_regexp|\s)*( |\/| \/ | - |,|, | et | de | et de | et d'| d')+)+($type_regexp)($symbols_regexp|\s)*)\b(\s?(\)|\]))?/normalize_enumeration($ingredients_lc,$1,$2,$of_bool,$categories_and_types_ref->{alternate_names})/ieg;
				# Huiles végétales de palme, de colza et de tournesol
				# warning: Nutella has "huile de palme, noisettes" -> we do not want "huiles de palme, huile de noisettes"
				# require a " et " and/or " de " at the end of the enumeration
				#
				fr_category_then_enumeration =>
					qr/($category_regexp)(?::| | de | d')+((($type_regexp)($symbols_regexp|\s)*( |\/| \/ | - |,|, | et | de | et de | et d'| d')+)*($type_regexp)($symbols_regexp|\s)*( |\/| \/ | - |,|, )*( et | de | et de | et d'| d'| d'autres | et d'autres )( |\/| \/ | - |,|, )*($type_regexp)($symbols_regexp|\s)*)\b/i,

				# Huiles végétales (palme, colza et tournesol)
				fr_category_paren_enumeration =>
					qr/($category_regexp)(?:\(|\[)(?:de |d')?((($type_regexp)($symbols_regexp|\s)*( |\/| \/ | - |,|, | et | de | et de | et d'| d')+)+($type_regexp)($symbols_regexp|\s)*)\b(\s?(\)|\]))/i,
			};
		}
	}

	return;
}

sub develop_ingredients_categories_and_types ($ingredients_lc, $text) {
	$log->debug("develop_ingredients_categories_and_types", {ingredients_lc => $ingredients_lc, text => $text})
		if $log->is_debug();

	if (defined $ingredients_categories_and_types{$ingredients_lc}) {

		init_categories_and_types_regexps($ingredients_lc);

		foreach my $regexps_ref (@{$categories_and_types_regexps{$ingredients_lc}}) {

			my $categories_and_types_ref = $regexps_ref->{categories_and_types_ref};
			my $of_bool = $regexps_ref->{of_bool};

			# arôme naturel de citron-citron vert et d'autres agrumes
			# -> separate types
			$text =~ s/$regexps_ref->{dash_separated_types}/$1, $2/ig;

			if (   ($ingredients_lc eq "en")
				or ($ingredients_lc eq "cs")
				or ($ingredients_lc eq "da")
				or ($ingredients_lc eq "de")
				or ($ingredients_lc eq "et")
				or ($ingredients_lc eq "hr")
				or ($ingredients_lc eq "lt")
				or ($ingredients_lc eq "lv")
				or ($ingredients_lc eq "ru")
				or ($ingredients_lc eq "sk")
				or ($ingredients_lc eq "sl")
				or ($ingredients_lc eq "sv")
				or ($ingredients_lc eq "tr")
				or ($ingredients_lc eq "pl"))
			{
				# vegetable oil (palm, sunflower and olive) -> palm vegetable oil, sunflower vegetable oil, olive vegetable oil
				$text
					=~ s/$regexps_ref->{category_then_enumeration}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool, $categories_and_types_ref->{alternate_names},$categories_and_types_ref->{do_not_output_parent})/ieg;

				# vegetable oil (palm) -> palm vegetable oil
				$text
					=~ s/$regexps_ref->{category_then_single_type}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool, $categories_and_types_ref->{alternate_names},$categories_and_types_ref->{do_not_output_parent})/ieg;
				# vegetable oil: palm
				$text
					=~ s/$regexps_ref->{category_colon_type}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool, $categories_and_types_ref->{alternate_names},$categories_and_types_ref->{do_not_output_parent})/ieg;

				# ječmeni i pšenični slad (barley and wheat malt) -> ječmeni slad, pšenični slad
				# Also handles German "A und B-C" where C is a category (e.g. "Palm und Kokosnuss-Pflanzenfett")
				# Turkish adds a suffix to the category ("palm ve ayçiçek bitkisel yağı"), which would be left behind
				$text
					=~ s/$regexps_ref->{types_then_category}/normalize_enumeration($ingredients_lc,$2,$1,$of_bool, $categories_and_types_ref->{alternate_names},$categories_and_types_ref->{do_not_output_parent})/ieg
					unless $ingredients_lc eq "tr";
			}
			elsif ($ingredients_lc eq "fr") {
				# arôme naturel de pomme avec d'autres âromes
				$text =~ s/ (ou|et|avec) (d')?autres / et /g;

				$text =~ s/$regexps_ref->{a_et_b_de_c}/normalize_fr_a_et_b_de_c($1, $2, $3)/ieg;

				# Carbonate de magnésium, fer élémentaire -> should not trigger carbonate de fer élémentaire. Bug #3838
				# TODO 18/07/2020 remove when we have a better solution
				$text =~ s/fer (é|e)l(é|e)mentaire/fer_élémentaire/ig;

				$text
					=~ s/$regexps_ref->{fr_category_then_enumeration}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool,$categories_and_types_ref->{alternate_names},$categories_and_types_ref->{do_not_output_parent})/ieg;

				$text
					=~ s/$regexps_ref->{fr_category_paren_enumeration}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool,$categories_and_types_ref->{alternate_names},$categories_and_types_ref->{do_not_output_parent})/ieg;

				$text =~ s/fer_élémentaire/fer élémentaire/ig;

				# huile végétale (colza)
				$text
					=~ s/$regexps_ref->{category_then_single_type}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool,$categories_and_types_ref->{alternate_names}, $categories_and_types_ref->{do_not_output_parent})/ieg;
				# huile végétale : colza,
				$text
					=~ s/$regexps_ref->{category_colon_type}/normalize_enumeration($ingredients_lc,$1,$2,$of_bool,$categories_and_types_ref->{alternate_names}, $categories_and_types_ref->{do_not_output_parent})/ieg;
			}
		}

		# Some additives have "et" in their name: need to recombine them

		if ($ingredients_lc eq "fr") {

			# Sels de sodium et de potassium de complexes cupriques de chlorophyllines,

			my $info = <<INFO
Complexe cuivrique des chlorophyllines avec sels de sodium et de potassium,
oxyde et hydroxyde de fer rouge,
oxyde et hydroxyde de fer jaune et rouge,
Tartrate double de sodium et de potassium,
Éthylènediaminetétraacétate de calcium et de disodium,
Phosphate d'aluminium et de sodium,
Diphosphate de potassium et de sodium,
Tripoliphosphates de sodium et de potassium,
Sels de sodium de potassium et de calcium d'acides gras,
Mono- et diglycérides d'acides gras,
Esters acétiques des mono- et diglycérides,
Esters glycéroliques de l'acide acétique et d'acides gras,
Esters glycéroliques de l'acide citrique et d'acides gras,
Esters monoacétyltartriques et diacétyltartriques,
Esters mixtes acétiques et tartriques des mono- et diglycérides d'acides gras,
Esters lactyles d'acides gras du glycérol et du propane-1,
Silicate double d'aluminium et de calcium,
Silicate d'aluminium et calcium,
Silicate d'aluminium et de calcium,
Silicate double de calcium et d'aluminium,
Glycine et son sel de sodium,
Cire d'abeille blanche et jaune,
Acide cyclamique et ses sels,
Saccharine et ses sels,
Acide glycyrrhizique et sels,
Sels et esters de choline,
Octénylesuccinate d'amidon et d'aluminium,
INFO
				;

			# Phosphate d'aluminium et de sodium --> E541. Should not be split.

			$text
				=~ s/(di|tri|tripoli|)(phosphate|phosphates) d'aluminium,\s?(di|tri|tripoli)?(phosphate|phosphates) de sodium/$1phosphate d'aluminium et de sodium/ig;

			# Sels de sodium et de potassium de complexes cupriques de chlorophyllines -> should not be split...
			$text =~ s/(sel|sels) de sodium,\s?(sel|sels) de potassium/sels de sodium et de potassium/ig;
		}
	}

	return $text;
}

# Used to remove underscores around allergens, e.g. "_milk_" -> "milk"

sub _replace_underscores_around_allergens ($ingredients_lc, $allergen) {

	my $exists_in_taxonomy = 0;
	canonicalize_taxonomy_tag($ingredients_lc, "allergens", $allergen, \$exists_in_taxonomy);

	if ($exists_in_taxonomy) {
		return $allergen;
	}

	return "_" . $allergen . "_";
}

sub remove_underscores_around_allergens ($ingredients_lc, $text_ref) {

	# We want to remove underscores only when they around an allergen
	$$text_ref =~ s/___([^_,;]+)___/_replace_underscores_around_allergens($ingredients_lc, $1)/eg;
	$$text_ref =~ s/__([^_,;]+)__/_replace_underscores_around_allergens($ingredients_lc, $1)/eg;
	$$text_ref =~ s/_([^_,;]+)_/_replace_underscores_around_allergens($ingredients_lc, $1)/eg;

	return;
}

=head2 is_missing_separator_between_percents ($ingredients_lc, $before, $words)

In "carotte 23,4% oignon 9,9%", check if the words between the 2 percents ("oignon") are a new ingredient,
and not a content of the ingredient before the first percent.

=head3 Arguments

=head4 $before

Text before the first percent: "carotte"

=head4 $words

Words between the 2 percents: "oignon"

=head3 Return value

1 if a separator is missing after the first percent, 0 otherwise.

=cut

# words that start or end a description of the percent, not an ingredient:
# "lait 3,5% de matière grasse", "fraise 50% ou abricot 50%", "lait écrémé à 1,4% de matière grasse"
my $missing_separator_connectors
	= "de|du|des|d|dont|ou|et|and|or|of|with|avec|soit|min|minimum|max|maximum|à|a|au|aux|en|in|at";

# contents of the ingredient before the percent: "lait entier 3,5% matière grasse 90%"
my $missing_separator_contents = 'mati[èe]res?\s+grasses?|m\.?\s?g\.?|fat|mati[èe]res?\s+s[èe]ches?|extrait sec'
	. '|dry matter|(?:milk |cocoa |non-fat )?solids|prot[ée]ines?|proteins?';

# cocoa content of chocolate: "chocolat noir 70% cacao 20%" (but "lait anhydre 21,8% cacao 10,9%" are 2 ingredients)
my $missing_separator_cocoa = 'cacao|cocoa|cocoa solids';

sub is_missing_separator_between_percents ($ingredients_lc, $before, $words) {

	return 0 if $words =~ /^(?:$missing_separator_connectors)(?:\s|'|$)|\s(?:$missing_separator_connectors)$/i;
	return 0 if $words =~ /^(?:$missing_separator_contents)$/i;

	# last ingredient before the first percent
	my ($ingredient_before) = ($before =~ /([^,;()\[\]]*)$/);
	return 0 if (($words =~ /^(?:$missing_separator_cocoa)$/i) and ($ingredient_before =~ /chocola|cocoa|cacao/i));

	return exists_taxonomy_entry($ingredients_lc, "ingredients", $words);
}

=head2 preparse_ingredients_text ($ingredients_lc, $text) - normalize the ingredient list to make parsing easier

This function transform the ingredients list in a more normalized list that is easier to parse.

It does the following:

- Normalize quote characters
- Normalize Unicode bold and stylistic-variant characters
- Fix common misspellings (from misspellings/ingredients_misspellings.txt )
- Replace abbreviations by their full name
- Remove extra spaces in compound words width dashes (e.g. céléri - rave -> céléri-rave)
- Split vitamins enumerations
- Normalize additives and split additives enumerations
- Split other enumerations (e.g. oils, some minerals)
- Split allergens and traces
- Deal with signs like * to indicate labels (e.g. *: Organic)

=head3 Arguments

=head4 Language

=head4 Ingredients list text

=head3 Return value

=head4 Transformed ingredients list text

=cut

sub preparse_ingredients_text ($ingredients_lc, $text) {

	not defined $text and return;

	$log->debug("preparse_ingredients_text", {text => $text}) if $log->is_debug();

	# if we're called twice with the same input in succession, such as in update_all_products.pl,
	# cache the result, so we can instantly return the 2nd time.
	state $prev_lc = '';
	state $prev_text = '';
	state $prev_return = '';

	if (($ingredients_lc eq $prev_lc) && ($text eq $prev_text)) {
		return $prev_return;
	}

	$prev_lc = $ingredients_lc;
	$prev_text = $text;

	if ((scalar keys %labels_regexps) == 0) {
		init_labels_regexps();
		init_ingredients_processing_regexps();
		init_additives_classes_regexps();
		init_allergens_regexps();
		init_origins_regexps();
	}

	init_percent_or_quantity_regexps($ingredients_lc);
	init_sizes_regexps();

	my $and = $and{$ingredients_lc} || " and ";
	my $and_without_spaces = $and;
	$and_without_spaces =~ s/(?:^|(?<=\|)) +| +(?=\||$)//g;

	my $of = ' - ';
	if (defined $of{$ingredients_lc}) {
		$of = $of{$ingredients_lc};
	}

	my $and_of = ' - ';
	if (defined $and_of{$ingredients_lc}) {
		$and_of = $and_of{$ingredients_lc};
	}

	# Spanish "and" is y or e when before "i" or "hi"
	# E can also be in a vitamin enumeration (vitamina B y E)
	# colores E (120, 124 y 125)
	# color E 120

	# replace "and / or" by "and"
	# except if followed by a separator, a digit, or "and", to avoid false positives
	my $and_or = ' - ';
	if (defined $and_or{$ingredients_lc}) {
		$and_or = $and_or{$ingredients_lc};
		$text =~ s/($and_or)(?!($and_without_spaces |\d|$separators))/$and/ig;
	}

	# superscript parentheses used as footnote markers: "extrait de thé vert⁽¹⁾" -> "extrait de thé vert(1)"
	$text =~ s/\N{U+207D}\s*([\N{U+00B9}\N{U+00B2}\N{U+00B3}\N{U+2070}\N{U+2074}-\N{U+2079}]+|[0-9]+|\*+)\s*\N{U+207E}/
		my $s = $1; $s =~ tr{\N{U+2070}\N{U+00B9}\N{U+00B2}\N{U+00B3}\N{U+2074}-\N{U+2079}}{0-9}; "($s)"/eg;

	$text =~ s/\&quot;/"/g;
	$text =~ s/\&lt;/</g;
	$text =~ s/\&gt;/>/g;
	$text =~ s/\&apos;/'/g;
	$text =~ s/\&nbsp;/ /g;
	$text =~ s/\&#(?:39|x27);/'/gi;
	$text =~ s/\&#(?:34|x22);/"/gi;
	# HTML entities mangled by an import where & and ; became commas:
	# "farina di grano tenero tipo ,quot,0,quot," -> "farina di grano tenero tipo "0""
	# "zucchero ,lt,1%" -> "zucchero <1%"
	# Only the exact tokens, and < > only before a number.
	$text =~ s/,quot,/"/g;
	$text =~ s/,apos,/'/g;
	$text =~ s/,amp,/&/g;
	$text =~ s/,lt,(?=\s*\d)/</g;
	$text =~ s/,gt,(?=\s*\d)/>/g;

	# Subscript digits to ASCII digits: "Vitamine (B₁, B₂, B₁₂, D₃)" -> "Vitamine (B1, B2, B12, D3)"
	# (superscript digits are not converted: they are often footnote markers, as in "sucre¹")
	$text =~ tr/\x{2080}-\x{2089}/0-9/;

	# last, so that "&amp;lt;" is decoded once to "&lt;" and not to "<"
	$text =~ s/\&amp;/&/g;
	$text =~ s/’/'/g;

	# GMO threshold, not a percent of the ingredient:
	# "Jambon de porc issu d'animaux nourris sans OGM (< 0,9%)" -> "... nourris sans OGM"
	$text =~ s/\b(OGM|GMOs?|OGG|GVO)\s*(?:\(\s*<\s*\d+(?:[,.]\d+)?\s*%\s*\)|<\s*\d+(?:[,.]\d+)?\s*%)/$1/ig;

	# missing separator between ingredients with percents:
	# "carotte 23,4% oignon 9,9%, chou-fleur 9,9%" -> "carotte 23,4%, oignon 9,9%, chou-fleur 9,9%"
	$text
		=~ s/(?:(?<=[[:alpha:]*)\]]\s)|(?<=[[:alpha:]*)\]]))(\d+(?:[,.]\d+)?\s*%)\s+([[:alpha:]][^,;.()\[\]{}:%\d*\/-]*?)(?=\s*\d+(?:[,.]\d+)?\s*%)/
		my ($matched, $before, $percent, $words) = ($&, $`, $1, $2);
		is_missing_separator_between_percents($ingredients_lc, $before, $words) ? "$percent, $words" : $matched/ge;

	# remove urls: "Bilan massique certifié Rainforest Alliance www.ra.org/fr"
	$text =~ s/\b(?:https?:\/\/|www\.)[^\s,;()]*[^\s,;().]//ig;

	# combined symbols: "ŒUFS*/** entiers frais" -> "ŒUFS* ** entiers frais"
	# so that the labels of both symbols are applied to the ingredient
	$text =~ s/(\*+)\s*\/\s*(\*+)/$1 $2/g;

	# turn special chars to spaces
	$text =~ s/[\000-\037]/ /g;

	# Normalize Unicode bold and stylistic-variant characters to plain ASCII
	$text = normalize_unicode_letter_variants($text);

	# Romanian: normalize the legacy cedilla forms ş and ţ to the correct comma below forms ș and ț
	# so that regexps (traces, phrases to ignore etc.) only need to handle one form
	if ($ingredients_lc eq 'ro') {
		# ş ţ Ş Ţ -> ș ț Ș Ț
		$text =~ tr/\x{15F}\x{163}\x{15E}\x{162}/\x{219}\x{21B}\x{218}\x{21A}/;
	}

	# zero width space
	$text =~ s/\x{200B}/-/g;

	# Misspelling corrections (applied early so they don't interfere with other normalizations)
	apply_misspelling_replacements("ingredients", $ingredients_lc, \$text);

	# Fractions at the start of an ingredient, as in cooking recipes:
	# "½ litre de lait", "1/2 cuillère à café de sel", "1 1/2 tasse de farine" -> "0.5 litre de lait"
	# Only at the start of an ingredient, so that "lait 1/2 écrémé" is kept.
	$text
		=~ s{(^|[,;\n]\s*)($fraction_regexp)(?=\s|\p{L})}{$1 . (round_to_max_decimal_places(scalar convert_fraction_to_number($2), 2) // $2)}eg;

	# Ranges in cooking recipes in French
	if ($ingredients_lc eq 'fr') {
		# Ranges: "2 à 3 gousses d'ail", "2 ou 3 œufs" -> "2-3 gousses d'ail" (ranges with an hyphen are already parsed)
		# Not after a letter, to keep "E330 ou 331"
		$text =~ s/(?<![\w,.])(\d+(?:[,.]\d+)?)\s+(?:à|ou)\s+(\d+(?:[,.]\d+)?)(?=\s)/$1-$2/g;
	}

	if (defined $non_ingredient_statements{$ingredients_lc}) {
		$text =~ s/\s?\b(?:$non_ingredient_statements{$ingredients_lc})\b\.?//ig;
	}

	# Remove _ underscores around allergens, e.g. "_milk_" -> "milk"
	remove_underscores_around_allergens($ingredients_lc, \$text);

	# vegetable oil (coconut & rapeseed)
	# turn & to and
	$text =~ s/ \& /$and/g;

	# number + gr / grams -> g
	$text =~ s/(\d\s*)(gr|gram|grams)\b/$1g/ig;
	if ($ingredients_lc eq 'fr') {
		$text =~ s/(\d\s*)(gramme|grammes)\b/$1g/ig;
	}

	# Farine de blé 56 g* ; beurre concentré 25 g* (soit 30 g* en beurre reconstitué); sucre 22 g* ; œufs frais 2 g
	# 56 g -> 56%
	$text =~ s/(\d| )g(\*)/$1g/ig;

	# transform 0,2% into 0.2%
	# but not a concentration: "Extraktgehalt: 1,2 g/l" must not become "1.2%/l"
	# (per 100 g / 100 ml is a percentage: "Fruchtgehalt: 45,5 g/100 g" -> 45.5%)
	$text =~ s/(\d),(\d+)( )?(\%|g\b(?!\s*[\/\N{U+2044}\N{U+FF0F}](?!\s*100\s*(?:g|ml)\b)))/$1.$2\%/ig;
	$text =~ s/—/-/g;
	# transform 0,1-0.2% into 0.1-0.2%
	$text =~ s/(\d),(\d+( )?-( )?\d)/$1.$2/ig;

	# abbreviations, replace language specific abbreviations first
	foreach my $abbreviations_lc ($ingredients_lc, "all") {
		if (defined $abbreviations{$abbreviations_lc}) {
			foreach my $abbreviation_ref (@{$abbreviations{$abbreviations_lc}}) {
				my $source = $abbreviation_ref->[0];
				my $target = $abbreviation_ref->[1];
				# A dot followed by a space matches ". ", "." or " ", other dots match "." or ". "
				# "c. à s." matches "c. à s.", "c.à s." and "c à s", "c.s." matches "c.s." and "c. s."
				my $trailing_dot = ($source =~ s/\.$//);
				$source = join(
					'(?:\\.| |\\. )',
					map {
						join('\\. ?', map {quotemeta} split(/\./, $_, -1))
					} split(/\. /, $source, -1)
				);
				# A trailing dot matches ". ", " " or "."
				if ($trailing_dot) {
					$source .= '(?:\\. | |\\.)';
					$target .= " ";
				}
				# also allow a separator after the abbreviation, e.g. "Parmigiano Reggiano g.U., Salz"
				$text =~ s/(\b|^)$source(?= |\b|$|$separators)/$target/ig;
			}
		}
	}

	# remove extra spaces in compound words width dashes
	# e.g. céleri - rave -> céleri-rave

	# céleri - rave 3.9% -> stop at numbers
	$text
		=~ s/((^|$separators)([^,;\-\/\.0-9]+?) - ([^,;\-\/\.0-9]+?)(?=[0-9]|$separators|$))/is_compound_word_with_dash($ingredients_lc,$1)/ieg;

	# vitamins...
	# vitamines A, B1, B2, B5, B6, B9, B12, C, D, H, PP et E (lactose, protéines de lait)

	my $split_vitamins = sub ($vitamin, $list) {

		my $return = '';
		foreach my $vitamin_code (split(/(\W|\s|-|n|;|et|and)+/, $list)) {
			next if $vitamin_code =~ /^(\W|\s|-|n|;|et|and)*$/;
			$return .= $vitamin . " " . $vitamin_code . " - ";
		}
		return $return;
	};

	# vitamin code: 1 or 2 letters followed by 1 or 2 numbers (e.g. PP, B6, B12)
	# $text =~ s/(vitamin|vitamine)(s?)(((\W+)((and|et) )?(\w(\w)?(\d+)?)\b)+)/$split_vitamins->($1,$3)/eig;

	# 2018-03-07 : commenting out the code above as we are now separating vitamins from additives,
	# and PP, B6, B12 etc. will be listed as synonyms for Vitamine PP, Vitamin B6, Vitamin B12 etc.
	# we will need to be careful that we don't match a single letter K, E etc. that is not a vitamin, and if it happens, check for a "vitamin" prefix

	# vitamines A, B1, B2, B5, B6, B9, B12, C, D, H, PP et E
	# vitamines (A, B1, B2, B5, B6, B9, B12, C, D, H, PP et E)

	my @vitaminssuffixes = (
		"a", "rétinol", "b", "b1",
		"b2", "b3", "b4", "b5",
		"b6", "b7", "b8", "b9",
		"b10", "b11", "b12", "thiamine",
		"riboflavine", "niacine", "pyridoxine", "cobalamine",
		"biotine", "acide pantothénique", "acide folique", "c",
		"acide ascorbique", "d", "d2", "d3",
		"cholécalciférol", "e", "tocophérol", "alphatocophérol",
		"alpha-tocophérol", "f", "h", "k",
		"k1", "k2", "k3", "p",
		"pp",
	);
	my @vitaminsprefixes = ('vit', 'vit.', 'vitamine', 'vitamines');

	# Add synonyms in target language
	if (defined $translations_to{vitamins}) {
		foreach my $vitamin (sort keys %{$translations_to{vitamins}}) {
			if (defined $translations_to{vitamins}{$vitamin}{$ingredients_lc}) {
				push @vitaminssuffixes, $translations_to{vitamins}{$vitamin}{$ingredients_lc};
			}
		}
	}

	# Include English, which normalize_vitamin() also uses as a fallback.
	foreach my $vitamin_lc (uniq($ingredients_lc, 'en')) {
		next if not defined $translations_to{ingredients}{'en:vitamins'}{$vitamin_lc};
		push @vitaminsprefixes, get_taxonomy_tag_synonyms($vitamin_lc, 'ingredients', 'en:vitamins');
	}
	my $vitaminsprefixregexp
		= join('|', map {quotemeta($_)} sort {length($b) <=> length($a) || $a cmp $b} uniq(@vitaminsprefixes));
	$vitaminsprefixregexp =~ s/\\ /\\s+/g;

	my $vitaminssuffixregexp = "";
	foreach my $suffix (@vitaminssuffixes) {
		$vitaminssuffixregexp .= '|' . quotemeta($suffix);
		# vitamines [E, thiamine (B1), riboflavine (B2), B6, acide folique)].
		# -> also put (B1)
		$vitaminssuffixregexp .= '|\(' . quotemeta($suffix) . '\)';

		my $unaccented_suffix = unac_string_perl($suffix);
		if ($unaccented_suffix ne $suffix) {
			$vitaminssuffixregexp .= '|' . quotemeta($unaccented_suffix);
		}
		if ($suffix =~ /[a-z]\d/) {

			$suffix =~ s/([a-z])(\d)/$1 $2/;
			$vitaminssuffixregexp .= '|' . quotemeta($suffix);
			$suffix =~ s/ /-/;
			$vitaminssuffixregexp .= '|' . quotemeta($suffix);

		}

	}
	$vitaminssuffixregexp =~ s/^\|//;

	# Preserve the standalone E in "vitamine E 105 mg" and "vitamines A, C et E
	# 105 mg" until vitamin enumeration and quantity parsing run. Match forward
	# to allow arbitrary whitespace. All groups must be non-capturing: the
	# additive substitutions below rely on their existing capture numbers.
	my $vitamins_and = $and;
	$vitamins_and =~ s/ /\\s+/g;
	my $vitamin_e_regexp
		= '\b(?:'
		. $vitaminsprefixregexp
		. ')(?:[:\(\[]|\s)+'
		. '(?:(?:'
		. $vitaminssuffixregexp
		. ')(?:\s|/| - |,|'
		. $vitamins_and . ')+)*'
		. '[eе](?=\s|\)|\]|$)(*SKIP)(*F)|';

	# A separated prefix followed by a quantity is not a code: "Omega 3b 103 mg"
	# must keep its dose even though 3b103 exists. Apply the same rule to E / INS.
	my $e_number_prefix = 'e|е|ins|sin|i-n-s|s-i-n|i\.n\.s\.?|s\.i\.n\.?';
	my $protected_additive_context
		= $vitamin_e_regexp
		. '-?\b(?:'
		. $e_number_prefix
		. '|[1-9][ab])\s+'
		. $quantity_with_unit_regexps{$ingredients_lc}
		. '(*SKIP)(*F)|';

	# colorants alimentaires E (124,122,133,104,110)
	my $additivesregexp;
	# special cases, when $and (" a ", " e " or " i ") conflict with variants (E470a, E472e or E451i or E451(i))
	# in these cases, we fetch variant only if there is no space before
	# E470a	 -> ok, E470 a -> not ok, E470 a, -> ok
	# E451i -> ok, E451 i -> not ok, E451 i, -> ok
	if ($and eq " a " || $and eq " e ") {
		# based on $additivesregexp below in the else, with following modifications
		# no space before abcdefgh
		$additivesregexp
			= '(\d{3}|\d{4})((-|\.)?([abcdefgh]))?(( |,|\.)?(('
			. $roman_numerals . ')|\(('
			. $roman_numerals
			. ')\)))?';
	}
	elsif ($and eq " i ") {
		# based on $additivesregexp below in the else, with following modifications
		# no space before i
		$additivesregexp
			= '(\d{3}|\d{4})(( |-|\.)?([abcdefgh]))?((-|\.)?(('
			. $roman_numerals . ')|\(('
			. $roman_numerals
			. ')\)))?';
	}
	else {
		$additivesregexp
			= '(\d{3}|\d{4})(( |-|\.)?([abcdefgh]))?(( |-|\.)?(('
			. $roman_numerals . ')|\(('
			. $roman_numerals
			. ')\)))?';
	}

	my $additives_enumeration_regexp
		= compiled_regexp($protected_additive_context
			. '\b(e|ins|sin|i-n-s|s-i-n|i\.n\.s\.?|s\.i\.n\.?)(:|\(|\[| | n| nb|#|°)+((('
			. $additivesregexp
			. ')( |/| / | - |,|, |'
			. $and . '))+('
			. $additivesregexp
			. '))\b(\s?(\)|\]))?');
	$text =~ s/$additives_enumeration_regexp/normalize_additives_enumeration($ingredients_lc,$3)/eg;

	# in India: INS 240 instead of E 240, bug #1133)
	# also INS N°420, bug #3618
	# Russian е (!= e), https://github.com/openfoodfacts/openfoodfacts-server/issues/4931
	my $additive_prefix_regexp = compiled_regexp($protected_additive_context
			. q{\b(е|ins|sin|i-n-s|s-i-n|i\.n\.s\.?|s\.i\.n\.?)( |-| n| nb|#|°|'|"|\.|\W)*(\d{3}|\d{4})});
	$text =~ s/$additive_prefix_regexp/E$3/g;

	# E 240, E.240, E-240..
	# E250-E251-E260
	my $additive_dash_regexp = compiled_regexp($protected_additive_context . '-e( |-|\.)?(' . $additivesregexp . ')');
	$text =~ s/$additive_dash_regexp/- E$2/g;
	# do not turn E172-i into E172 - i
	my $additive_dash_list_regexp
		= compiled_regexp($protected_additive_context . 'e( |-|\.)?(' . $additivesregexp . ')-(e)');
	$text =~ s/$additive_dash_list_regexp/E$2 - E/g;

	# Canonicalize additives to remove the dash that can make further parsing break
	# Match E + number + letter a to h + i to xv, followed by a space or separator
	# $3 would be either \d{3} or \d{4} in $additivesregexp
	# $6 would be ([abcdefgh]) in $additivesregexp
	# $9 would be (( |-|\.)?((' . $roman_numerals . ')|\((' . $roman_numerals . ')\))) in $additivesregexp
	# Feed codes use the same normalization, but require a known complete code.
	my $additive_code_regexp
		= compiled_regexp($protected_additive_context
			. '(\b)(e|[1-9][ab])(?:\s+|-|\.)?'
			. $additivesregexp
			. '(?=\b|\s|,|\.|;|/|-|\\\\|\)|\]|$)');
	$text =~ s/$additive_code_regexp/normalize_additive_code($2,$3,$6,$9,$&)/eg;

	# Split feed-code lists only when both complete codes are known. Splitting
	# an unknown code can change the parser's choice of newline separators.
	my $compact_code = '(?:e|[1-9][ab])\d{3,4}[a-z]*';
	my $separate_codes = sub ($first, $second, $original) {
		foreach my $code ($first, $second) {
			my $exists;
			canonicalize_taxonomy_tag('xx', 'ingredients', $code, \$exists);
			return $original if not $exists;
		}
		return $first . ', ';
	};
	$text =~ s/\b($compact_code)(?:$and|\s+)(?=($compact_code)\b)/$separate_codes->($1,$2,$&)/ige;

	# E100 et E120 -> E100, E120
	$text =~ s/\be($additivesregexp)(?:$and)/'e' . $1 . ', '/ige;
	$text =~ s/(?:$and)e($additivesregexp)/', e' . $1/ige;

	# E100 E122 -> E100, E122
	$text =~ s/\be($additivesregexp)\s+e(?=\d)/e$1, e/ig;

	# ! caramel E150d -> caramel - E150d -> e150a - e150d ...
	$text =~ s/(caramel|caramels)(\W*)e150/e150/ig;

	# re-attach orphan additive variants like "e160a (ii)" that survived the normalization
	# above: the additives regexp does not allow a space before the parenthetical variant
	# when the language "and" word is " i " (ca, hr, pl, uk). The letter is optional so
	# that "e451 (i)" is re-attached like "e451a (i)".
	# Oxidation states (e.g. "fer (ii)") are left untouched: the ingredient parser splits
	# parenthetical content before taxonomy matching, and the parent name without the
	# numeral is usually already a synonym, so stripping would only remove a small unknown
	# child at the cost of misattributing additives elsewhere.
	$text
		=~ s/\b(e|[1-9][ab])(\d{3,4})([a-h]?)\s*\(\s*($roman_numerals)\s*\)(?=\W|$)/normalize_additive_code($1,$2,$3,$4,$&)/ieg;

	# dash with 1 missing space
	$text =~ s/(\w)- /$1 - /ig;
	$text =~ s/ -(\w)/ - $1/ig;
	# a dash before "and" stands for the shared end of two compound words, it is not a separator:
	# "lõhna - ja maitseaine" -> "lõhna- ja maitseaine"
	if ($ingredients_lc eq "et") {
		$text =~ s/(\p{L}) - ((?:$and_without_spaces)\s)/$1- $2/ig;
		# "taimsed rasvad (rapsi-, palmi-, kookos-)" -> "taimsed rasvad (rapsi, palmi, kookos)"
		$text =~ s/(\p{L})-(?=\s*[,)])/$1/g;
		# "Kakao: vähemalt 30% piimašokolaadis" is a cocoa content claim, not cocoa with a sub-ingredient
		$text =~ s/\b(kakao):\s*(?=vähemalt\b)/$1 /ig;
	}

	# "taimsed rasvad muutuvas suhtes (palmi, kookose)" -> "taimsed rasvad (palmi, kookose)"
	if (defined $variable_proportions{$ingredients_lc}) {
		# (?<!\s): start only at the beginning of a whitespace run, else a long run of spaces is scanned quadratically
		$text =~ s/(?<!\s)\s*\b(?:$variable_proportions{$ingredients_lc})\b\s*/ /ig;
	}

	# "including" introduces sub-ingredients of the preceding ingredient. Without brackets, only the first item is nested:
	# "vürtsid (sh sinep, must pipar)" -> "vürtsid (sinep, must pipar)"
	# "maitsetaimed sh seller, vürtsid" -> "maitsetaimed (seller), vürtsid"
	if (defined $including{$ingredients_lc}) {
		my $including = $including{$ingredients_lc};
		$text =~ s/\(\s*\b(?:$including)(?:\s+|(?<=\.))/(/ig;
		# \s++, {1,200} and (?<!\s) bound the backtracking, else a long "a sh   ... (" text takes super-linear time
		my $item_end = qr/(?<!\s)(?=\s*(?:[,;:)\]]|\.\s|\.?$))/;
		$text =~ s/(?<=[\p{L}_])\s+\b(?:$including)\s++([^,;:()\[\]]{1,200}?)$item_end/ ($1)/ig;
	}

	# mono-, di-, tri-, tetra- and poly- prefixes followed by "and" and another prefix:
	# "mono - et diglycérides", "mono-et diglycérides", "di - et triphosphates", "tri - and dicalcium phosphate"
	# -> "mono- et diglycérides", "di- et triphosphates", "tri- and dicalcium phosphate"
	my $multi_prefix = '(?:mono|di|tri|tetra|poly)';
	$text =~ s/\b($multi_prefix)\s*-\s*($and_without_spaces)\s+(?=$multi_prefix)/$1- $2 /ig;
	# same with another short word (typo, or "and" in another language), so that the dash is not a separator
	# and we keep 1 ingredient: "mono - ti digliceride" -> "mono- ti digliceride"
	$text =~ s/\b($multi_prefix)\s*-\s*(\p{L}{1,3})\s+(?=$multi_prefix)/$1- $2 /ig;
	# "mono et diglycérides" -> "mono- et diglycérides"
	$text =~ s/\b($multi_prefix)\s+($and_without_spaces)\s+(?=$multi_prefix)/$1- $2 /ig;
	# "mono-diglycérides", "mono - di-glycérides" -> "mono- et diglycérides"
	my ($first_and) = split(/\|/, $and);
	$first_and =~ s/^\s+|\s+$//g;
	$text =~ s/\b(mono)\s*-\s*(?=di\s?-?\s?gl[iy]c)/$1- $first_and /ig;
	# mono-glycéride -> monoglycérides, di-potassium -> dipotassium
	# only before words of 4+ letters, so that we do not join "and" words of other languages ("mono - und")
	# or "di-t-butyl"
	$text =~ s/\b(mono|di)\s?-\s?(\p{L}{4})/$1$2/ig;

	# stabilisant e420 (sans : ) -> stabilisant : e420
	# but not acidifier (pectin) : acidifier : (pectin)
	# This is done after the normalization of mono-, di- prefixes above, so that the additive that follows
	# the class is recognized: "Emulgator Mono - und Diglyceride" -> "Emulgator : Mono- und Diglyceride"

	# additive class + additive (e.g. "colour caramel" -> "colour : caramel"
	# warning: the additive class may also be the start of the name of an additive.
	# e.g. "regulatory kwasowości: kwas cytrynowy i cytryniany sodu." -> "kwas" means acid / acidifier.
	if (defined $additives_classes_regexps{$ingredients_lc}) {
		my $regexp = $additives_classes_regexps{$ingredients_lc};
		# negative look ahead so that the additive class is not preceded by other words
		# e.g. "de l'acide" should not match "acide"
		my $separate_additive_class_regexp = compiled_regexp('(?<!\w( |\'))\b(' . $regexp . ')(\s+)(:?)(?!\(| \()');
		$text =~ s/$separate_additive_class_regexp/separate_additive_class($ingredients_lc,$2,$3,$4,$')/eg;
	}

	# acide gras -> acides gras
	$text =~ s/acide gras/acides gras/ig;
	$text =~ s/glycéride /glycérides /ig;

	# !! mono et diglycérides ne doit pas donner mono + diglycérides : keep the whole version too.
	# $text =~ s/(,|;|:|\)|\(|( - ))(.+?)( et )(.+?)(,|;|:|\)|\(|( - ))/$1$3_et_$5$6 , $1$3 et $5$6/ig;

	# e432 et lécithines -> e432 - et lécithines
	$text =~ s/ - et / - /ig;

	# print STDERR "additives: $text\n\n";

	#$product_ref->{ingredients_text_debug} = $text;

	# separator followed by and
	# aceite de girasol (70%) y aceite de oliva virgen (30%)
	$text =~ s/($cbrackets)(?:$and)/$1, /ig;

	$log->debug("preparse_ingredients_text - before language specific preparsing", {text => $text}) if $log->is_debug();

	if ($ingredients_lc eq 'de') {
		# deletes comma in "Bienenwachs, weiß und gelb" since it is just one ingredient
		$text =~ s/Bienenwachs, weiß und gelb/Bienenwachs weiß und gelb/ig;
		# deletes brackets in "Bienenwachs, weiß und gelb" since it is just one ingredient
		$text =~ s/Bienenwachs \(weiß und gelb\)/Bienenwachs weiß und gelb/ig;
	}
	elsif ($ingredients_lc eq 'es') {

		# Special handling for sal as it can mean salt or shorea robusta
		# aceites vegetales (palma, shea, sal (shorea robusta), hueso de mango)
		$text =~ s/\bsal \(shorea robusta\)/shorea robusta/ig;
		$text =~ s/\bshorea robusta \(sal\)/shorea robusta/ig;
	}
	elsif ($ingredients_lc eq 'fi') {

		# Organic label can appear as a part of a longer word.
		# Separate it so it can be detected
		$text =~ s/\b(luomu)\B/$1 /ig;
	}
	elsif ($ingredients_lc eq 'fr') {

		# missing apostrophe after l: "issu de l agriculture biologique", "à l huile"
		$text =~ s/(?<=[[:alpha:]] )l ([aeiouyhàâéèêëîïôûœ])/l'$1/ig;
		# missing apostrophe after d, except for vitamin D: "extraits d épices", "d origine"
		$text =~ s/(?<![Vv]itamine )(?<![Vv]itamines )(?<=[[:alpha:]] )d ([aeiouyhàâéèêëîïôûœ])/d'$1/g;

		# space before the colon so that the "of" word is matched: "Traces de: lait" -> "Traces de : lait"
		$text =~ s/\b(de|d'autres|du|des)\s*:/$1 :/ig;

		# "Ingrédients :" header that was not removed at the start of the text
		# e.g. "Ingrédients (pourcentages exprimés sur le poids total de la recette) : ..."
		# e.g. "Salade de pâtes. Ingrédients : ...", "Les 5 ingrédients de notre recette sont : ..."
		$text
			=~ s/(^|\.\s|\s\.\s)\s*(?:(?:les \d+|nos) )?ingr[ée]dients?(?: de (?:notre|la) recette)?(?: sont)?\s*(?:\([^()]*\)\s*)?:\s*/$1/ig;

		# "saumon (poissons) qualité sans arête* 10%"
		$text =~ s/\s*\bqualit[ée] sans ar[êe]tes?\b//ig;

		# " or ' used instead of * as a footnote symbol (e.g. OCR)
		# e.g. "huile de tournesol", sucre de canne". "Ingrédients issus de l'agriculture biologique."
		if ($text !~ /\*/) {
			if ($text =~ /(^|[\s.,;])"\s*(ingr[ée]dients?\s+)?(issue?s?|bio\b|biologique|provenant)/i) {
				$text =~ s/"/*/g;
			}
			elsif ($text =~ /(^|[\s.,;])'\s*(ingr[ée]dients?\s+)?(issue?s?|bio\b|biologique|provenant)/i) {
				$text =~ s/(^|[\s.,;])'(?=\s*\w)/$1*/g;
				$text =~ s/(?<=[[:alpha:]])'(?=[\s.,;)]|$)/*/g;
			}
		}

		# huiles de palme et de

		# carbonates d'ammonium et de sodium

		# carotène et extraits de paprika et de curcuma

		# Minéraux (carbonate de calcium, chlorures de calcium, potassium et magnésium, citrates de potassium et de sodium, phosphate de calcium,
		# sulfates de fer, de zinc, de cuivre et de manganèse, iodure de potassium, sélénite de sodium).

		# graisses végétales de palme et de colza en proportion variable
		# remove stopwords
		$text =~ s/( en)? proportion(s)? variable(s)?//i;

		# Ingrédient(s) : lentilles vertes* - *issu(e)(s) de l'agriculture biologique.
		# -> remove the parenthesis

		$text =~ s/dient\(s\)/dients/ig;
		$text =~ s/\bissu(\(e\))?(\(s\))?/issu/ig;
	}
	elsif ($ingredients_lc eq 'pl') {

		# remove stopwords
		$text =~ s/w? (zmiennych|różnych)? proporcjach?//i;

	}

	$text = develop_ingredients_categories_and_types($ingredients_lc, $text);

	# "rogge- en tarwebloem" -> "roggebloem, tarwebloem", "tarwekiemen en -zemelen" -> "tarwekiemen, tarwezemelen"
	$text = develop_dash_abbreviated_compound_words($ingredients_lc, $text, $and_without_spaces);

	# "rode en witte druiven" -> "rode druiven, witte druiven"
	$text = develop_coordinated_modifiers_with_shared_noun($ingredients_lc, $text, $and_without_spaces);

	#$log->debug("vitamins regexp", { regex => "s/($vitaminsprefixregexp)(:|\(|\[| )?(($vitaminssuffixregexp)(\/| \/ | - |,|, | et | and | y ))+/" }) if $log->is_debug();
	#$log->debug("vitamins text", { vitaminssuffixregexp => $vitaminssuffixregexp }) if $log->is_debug();

	# vitamines (B1, acide folique (B9)) <-- we need to match (B9) which is not followed by a \b boundary, hence the ((\s?((\)|\]))|\b)) in the regexp below

	# The last vitamin must not be followed by an apostrophe (elided word):
	# "vitamine D3 d'origine végétale" is not "vitamines D3, D"
	# (’ has already been changed to ' above, so we only check for ')

	my $vitamins_regexp
		= compiled_regexp('('
			. $vitaminsprefixregexp
			. ')(:|\(|\[|\s)+((('
			. $vitaminssuffixregexp
			. ')(\s|\/| \/ | - |,|, |'
			. $vitamins_and . ')+)+('
			. $vitaminssuffixregexp
			. '))((\s?((\)|\]))|\b))(?!\')');
	$text =~ s/$vitamins_regexp/normalize_vitamins_enumeration($ingredients_lc,$3)/eg;

	# Allergens and traces
	# Traces de lait, d'oeufs et de soja.
	# Contains: milk and soy.

	# TODO: we should use the allergens:en: property from the ingredients.txt taxonomy instead of relying
	# on having extensive "non synonyms" (like fish species) in allergens.txt

	foreach my $allergens_type ("allergens", "traces") {

		if (defined $contains_or_may_contain_regexps{$allergens_type}{$ingredients_lc}) {

			my $contains_or_may_contain_regexp = $contains_or_may_contain_regexps{$allergens_type}{$ingredients_lc};
			my $allergens_regexp = $allergens_regexps{$ingredients_lc};

			# stopwords
			# e.g. Kann Spuren von Senf und Sellerie enthalten.
			my $stopwords = "";
			if (defined $allergens_stopwords{$ingredients_lc}) {
				$stopwords = $allergens_stopwords{$ingredients_lc};
			}

			# $contains_or_may_contain_regexp may be the end of a sentence, remove the beginning
			# e.g. this product has been manufactured in a factory that also uses...
			# Some text with comma May contain ... -> Some text with comma, May contain
			# ! does not work in German and languages that have words with a capital letter
			if ($ingredients_lc ne "de") {
				my $ucfirst_contains_or_may_contain_regexp = $contains_or_may_contain_regexp;
				$ucfirst_contains_or_may_contain_regexp =~ s/(^|\|)(\w)/$1 . uc($2)/ieg;
				$text =~ s/([a-z]) ($ucfirst_contains_or_may_contain_regexp)/$1, $2/g;
			}

			#$log->debug("allergens regexp", { regex => "s/([^,-\.;\(\)\/]*)\b($contains_or_may_contain_regexp)\b(:|\(|\[| |$and|$of)+((($allergens_regexp)( |\/| \/ | - |,|, |$and|$of|$and_of)+)+($allergens_regexp))\b(s?(\)|\]))?" }) if $log->is_debug();
			#$log->debug("allergens", { lc => $ingredients_lc, may_contain_regexps => \%may_contain_regexps, contains_or_may_contain_regexp => $contains_or_may_contain_regexp, text => $text }) if $log->is_debug();

			# warning: we should remove a parenthesis at the end only if we remove one at the beginning
			# e.g. contains (milk, eggs) -> contains milk, eggs
			# chocolate (contains milk) -> chocolate (contains milk)
			# e.g. may contain nuts (almonds, hazelnuts) and milk
			my $allergens_in_parenthesis_regexp
				= '(?:\s?\(_?(?:'
				. $allergens_regexp
				. ')_?\b(?:(?:,\s?|\x{060C}\s?|\s?\/\s?|'
				. $and
				. ')_?(?:'
				. $allergens_regexp
				. ')_?\b)*\))?';
			my $allergens_enumeration_regexp
				= compiled_regexp('([^,-\.;\(\)\/\x{060C}]*)\b('
					. $contains_or_may_contain_regexp
					. ')\b((:|\(|\[| |'
					. $of
					. ')+)((_?('
					. $allergens_regexp . ')_?\b'
					. $allergens_in_parenthesis_regexp
					. '((\s)('
					. $stopwords
					. ')\b)*( |\/| \/ | - |,|, |\x{060C}\s?|'
					. $and . '|'
					. $of . '|'
					. $and_of
					. ')+)*_?('
					. $allergens_regexp . ')_?\b'
					. $allergens_in_parenthesis_regexp
					. ')((\s)('
					. $stopwords
					. ')\b)*(\s?(\)|\]))?');
			$text
				=~ s/$allergens_enumeration_regexp/normalize_allergens_enumeration($allergens_type,$ingredients_lc,$3,$5,$17)/eg;
			# we may have added an extra dot in order to make sure we have at least one
			$text =~ s/\.\./\./g;
		}
	}

	# Allergens and traces statements where the "contains" or "may contain" words come after the allergens
	# e.g. Hungarian: Nyomokban földimogyorót, dióféléket és glutént tartalmazhat.
	# e.g. Turkish: Buğday unu (gluten içerir)
	foreach my $allergens_type ("allergens", "traces") {

		my $suffix_regexp = $contains_or_may_contain_suffix_regexps{$allergens_type}{$ingredients_lc};
		next if ((not defined $suffix_regexp) or (not defined $allergens_regexps{$ingredients_lc}));

		my $allergens_regexp = $allergens_regexps{$ingredients_lc};
		my $prefix_regexp = $contains_or_may_contain_regexps{$allergens_type}{$ingredients_lc} || "";

		# optional "contains" or "may contain" words before the list, then the allergens, then the suffix
		# not a space alone for a "contains" statement: normalize_allergens_enumeration does not split on it
		my $space = ($allergens_type eq "allergens") ? '' : ' |';
		my $separators = '(?:' . $space . '\/| \/ | - |,|, |' . $and . '|' . $of . '|' . $and_of . ')+';
		my $list_regexp = '((?:(?:' . $allergens_regexp . ')' . $separators . ')*(?:' . $allergens_regexp . '))';
		# the statement must start the text or a sentence (not after a comma), otherwise the list would
		# grow back over the ingredients that come before it: sugar, milk, peanuts may contain
		# a "contains" statement may also qualify an ingredient in parenthesis: wheat flour (contains gluten)
		my $start_regexp = ($allergens_type eq "allergens") ? '(^\s*|[.;:]\s+|\(\s*)' : '(^\s*|[.;:]\s+)';
		my $prefix_part_regexp = $start_regexp . (($prefix_regexp ne "") ? '(?:(?:' . $prefix_regexp . ')\s+)?' : '');
		my $suffix_part_regexp = '\s+(?:' . $suffix_regexp . ')\b';
		# "süt ürünü içerir: ..." introduces a list
		$suffix_part_regexp .= '(?!\s*:)' if ($allergens_type eq "allergens");
		my $suffix_allergens_regexp = compiled_regexp($prefix_part_regexp . $list_regexp . $suffix_part_regexp);

		$text
			=~ s/$suffix_allergens_regexp/$1 . normalize_allergens_enumeration($allergens_type,$ingredients_lc,"",$2,"")/eg;
		# we may have added an extra dot in order to make sure we have at least one
		$text =~ s/\.\./\./g;
	}

	# Try to find the signification of symbols like *
	# Jus de pomme*** 68%, jus de poire***32% *** Ingrédients issus de l'agriculture biologique
	# Pâte de cacao°* du Pérou 65 %, sucre de canne°*, beurre de cacao°*. °Issus de l'agriculture biologique (100 %). *Issus du commerce équitable (100 % du poids total avec 93 % SPP).
	#  riz* de Camargue IGP(1) (16,5%) (riz complet*, riz rouge complet*, huiles* (tournesol*, olive* vierge extra), sel marin. *issus de l'agriculture biologique. (1) IGP : Indication Géographique Protégée.

	if (defined $labels_regexps{$ingredients_lc}) {

		foreach my $symbol (@symbols) {
			# Find the last occurence of the symbol or symbol in parenthesis:  * (*)
			# we need a negative look ahead (?!\)) to make sure we match (*) completely (otherwise we would match *)
			# we use (\b|\s) before and after the symbol, to make sure we don't match a symbol that is part of another symbol
			# e.g. * in **
			if ($text =~ /^(.*)(\b|\s|(?<=[,;.]))(\($symbol\)|$symbol)(?!\))\s*(:|=|\/)?\s*(\b|\s)/i) {
				my $after = $';
				#print STDERR "symbol: $symbol - after: $after\n";
				foreach my $labelid (@labels) {
					my $regexp = $labels_regexps{$ingredients_lc}{$labelid};
					if (defined $regexp) {
						#print STDERR "-- label: $labelid - regexp: $regexp\n";
						# try to also match optional precisions like "Issus de l'agriculture biologique (100 % du poids total)"
						# *Issus du commerce équitable (100 % du poids total avec 93 % SPP).
						if ($after =~ /^($regexp)\b\s*(\([^\)]+\))?\s*\.?\s*/i) {
							my $label = $1;
							$text
								=~ s/^(.*)(\b|\s|(?<=[,;.]))(\($symbol\)|$symbol)(?!\))\s*(:|=|\/)?\s*(\b|\s)$label\s*(\([^\)]+\))?\s*\.?\s*/$1 /i;
							my $ingredients_lc_label = display_taxonomy_tag($ingredients_lc, "labels", $labelid);
							# We don't want to match * in ** or ° in °° but we want to match them in *°
							my $not_char_from_matched_symbol = '.';
							if ($symbol =~ /\*/) {
								$not_char_from_matched_symbol = '[^*]';
							}
							elsif ($symbol =~ /°/) {
								$not_char_from_matched_symbol = '[^°]';
							}
							$text
								=~ s/(\b|\s|$not_char_from_matched_symbol)$symbol(\b|\s|$not_char_from_matched_symbol)/$1 $ingredients_lc_label $2/g;
							#print STDERR "found label for symbol $symbol: $labelid - new text: $text\n";
							last;
						}
					}
				}
			}
		}
	}

	# remove extra spaces
	$text =~ s/\s(\s)+/ /g;
	$text =~ s/ (\.|,|;)( |$)/$1$2/g;
	$text =~ s/^(\s|\.|,|;|-)+//;
	$text =~ s/(\s|,|;|-)+$//;

	$log->debug("preparse_ingredients_text result", {text => $text}) if $log->is_debug();

	$prev_return = $text;
	return $text;
}

=head2 extract_additives_from_text ($product_ref) - extract additives from the ingredients text

This function extracts additives from the ingredients text and adds them to the product_ref in the additives_tags array.

TODO: this function is independent of the ingredient parsing, we should combine the two.

=head3 Arguments

=head4 Product reference

=cut

sub extract_additives_from_text ($product_ref) {

	# delete additive fields (including some old debug fields)

	foreach
		my $tagtype ('additives', 'additives_prev', 'additives_next', 'additives_old', 'old_additives', 'new_additives')
	{

		delete $product_ref->{$tagtype};
		delete $product_ref->{$tagtype . "_debug"};
		delete $product_ref->{$tagtype . "_n"};
		delete $product_ref->{$tagtype . "_tags"};
		delete $product_ref->{$tagtype . "_original_tags"};
		delete $product_ref->{$tagtype . "_debug_tags"};
	}

	# Delete old fields, can be removed once all products have been reprocessed
	delete $product_ref->{with_sweeteners};
	delete $product_ref->{without_non_nutritive_sweeteners};

	# Sweeteners fields will be added by count_sweeteners_and_non_nutritive_sweeteners() if we have an ingredient list
	delete $product_ref->{ingredients_sweeteners_n};
	delete $product_ref->{ingredients_non_nutritive_sweeteners_n};

	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);

	if ((not defined $product_ref->{ingredients_text}) or (not defined $ingredients_lc)) {
		return;
	}

	my $text = preparse_ingredients_text($ingredients_lc, $product_ref->{ingredients_text});
	# do not match anything if we don't have a translation for "and"
	my $and = $and{$ingredients_lc} || " will not match ";
	$and =~ s/ /-/g;

	#  remove % / percent (to avoid identifying 100% as E100 in some cases)
	$text =~ s/(\d+((\,|\.)\d+)?)\s*\%$//g;

	# names with a roman numeral in parenthesis would be split at the parenthesis:
	# write "azotan(III) sodu" (E250, while "azotan sodu" is E251) as its known form "azotanIII sodu"
	my $and_text = $and{$ingredients_lc} || " will not match ";
	# the name stops before "and" or a quantity
	my $name_end = qr/$and_text|\s\d/i;
	my $is_known = sub ($name) {
		exists_taxonomy_entry($ingredients_lc, "ingredients", $name);
	};
	my $join_roman_numeral = sub ($match, $space, $before, $numeral, $tail) {
		# the name starts after "and"
		my ($lead, $name_before) = $before =~ /^(.*$and_text)?(.*)$/i;
		my (undef, $prefix) = find_name_with_roman_numeral($name_before, $numeral, $tail, $name_end, $is_known)
			or return $match;
		# a spaced numeral needs a space before the rest of the name
		$prefix .= ' ' if $prefix =~ / \Q$numeral\E$/;
		return $space . ($lead // '') . $prefix;
	};
	$text
		=~ s/(\s*)([^,;:()\[\]{}]*?)\s*\(\s*($roman_numerals)\s*\)(?=([^,;:()\[\]{}]*))/$join_roman_numeral->($&, $1, $2, $3, $4)/gie;

	my @ingredients = split($separators, $text);

	my @ingredients_ids = ();
	foreach my $ingredient (@ingredients) {
		my $ingredientid = get_string_id_for_lang($ingredients_lc, $ingredient);
		if ((defined $ingredientid) and ($ingredientid ne '')) {

			# split additives
			# caramel ordinaire et curcumine
			if ($ingredientid =~ /$and/i) {

				my $ingredientid1 = $`;
				my $ingredientid2 = $';

				#print STDERR "ingredients_classes - ingredient1: $ingredientid1 - ingredient2: $ingredientid2\n";

				# check if the whole ingredient is an additive
				my $canon_ingredient_additive = canonicalize_taxonomy_tag($ingredients_lc, "additives", $ingredientid);

				if (not exists_taxonomy_tag("additives", $canon_ingredient_additive)) {

					# otherwise check the 2 sub ingredients
					my $canon_ingredient_additive1
						= canonicalize_taxonomy_tag($ingredients_lc, "additives", $ingredientid1);
					my $canon_ingredient_additive2
						= canonicalize_taxonomy_tag($ingredients_lc, "additives", $ingredientid2);

					if (    (exists_taxonomy_tag("additives", $canon_ingredient_additive1))
						and (exists_taxonomy_tag("additives", $canon_ingredient_additive2)))
					{
						push @ingredients_ids, $ingredientid1;
						$ingredientid = $ingredientid2;
						#print STDERR "ingredients_classes - ingredient1: $ingredientid1 exists - ingredient2: $ingredientid2 exists\n";
					}
				}

			}

			push @ingredients_ids, $ingredientid;
			$log->debug("ingredient 3", {ingredient => $ingredient}) if $log->is_debug();
		}
	}

	my %all_seen = ();    # used to not tag "huile végétale" if we have seen "huile de palme" already

	# Additives using new global taxonomy

	next if (not exists $loaded_taxonomies{'additives'});

	$product_ref->{'additives_tags'} = [];
	$product_ref->{'vitamins_tags'} = [];
	$product_ref->{'minerals_tags'} = [];
	$product_ref->{'amino_acids_tags'} = [];
	$product_ref->{'nucleotides_tags'} = [];
	$product_ref->{'other_nutritional_substances_tags'} = [];

	my %seen = ();
	my %seen_tags = ();

	# Keep track of mentions of the additive class (e.g. "coloring: X, Y, Z") so that we can correctly identify additives after
	my $current_additive_class = "ingredient";

	foreach my $ingredient_id (@ingredients_ids) {

		my $ingredient_id_copy = $ingredient_id
			;    # can be modified later: soy-lecithin -> lecithin, but we don't change values of @ingredients_ids

		my $match = 0;

		while (not $match) {

			# additive class?
			my $canon_ingredient_additive_class
				= canonicalize_taxonomy_tag($ingredients_lc, "additives_classes", $ingredient_id_copy);

			if (exists_taxonomy_tag("additives_classes", $canon_ingredient_additive_class)) {
				$current_additive_class = $canon_ingredient_additive_class;
				$log->debug("current additive class", {current_additive_class => $canon_ingredient_additive_class})
					if $log->is_debug();
				$match = 1;
			}

			# additive?
			my $canon_ingredient = canonicalize_taxonomy_tag($ingredients_lc, 'additives', $ingredient_id_copy);
			# in Hong Kong, the E- can be omitted in E-numbers
			my $canon_e_ingredient = canonicalize_taxonomy_tag($ingredients_lc, 'additives', "e" . $ingredient_id_copy);
			my $canon_ingredient_vitamins = canonicalize_taxonomy_tag($ingredients_lc, "vitamins", $ingredient_id_copy);
			my $canon_ingredient_minerals = canonicalize_taxonomy_tag($ingredients_lc, "minerals", $ingredient_id_copy);
			my $canon_ingredient_amino_acids
				= $loaded_taxonomies{"amino_acids"}
				? canonicalize_taxonomy_tag($ingredients_lc, "amino_acids", $ingredient_id_copy)
				: "";
			my $canon_ingredient_nucleotides
				= $loaded_taxonomies{"nucleotides"}
				? canonicalize_taxonomy_tag($ingredients_lc, "nucleotides", $ingredient_id_copy)
				: "";
			my $canon_ingredient_other_nutritional_substances
				= $loaded_taxonomies{"other_nutritional_substances"}
				? canonicalize_taxonomy_tag($ingredients_lc, "other_nutritional_substances", $ingredient_id_copy)
				: "";

			$product_ref->{'additives'} .= " [ $ingredient_id_copy -> $canon_ingredient ";

			# vitamins: we have en:vitamins as a parent tag for all vitamins, so that we can have en:vitamins a parent in the ingredients taxonomy
			# but we do not want to list en:vitamins in the vitamins_tags
			if ($canon_ingredient_vitamins eq "en:vitamins") {
				$current_additive_class = "en:vitamins";
				$match = 1;
			}

			elsif (defined $seen{$canon_ingredient}) {
				$product_ref->{'additives'} .= " -- already seen ";
				$match = 1;
			}

			# For additives, first check if the current class is vitamins or minerals and if the ingredient
			# exists in the vitamins and minerals taxonomy

			elsif (
				(
					   ($current_additive_class eq "en:vitamins")
					or ($current_additive_class eq "en:minerals")
					or ($current_additive_class eq "en:amino-acids")
					or ($current_additive_class eq "en:nucleotides")
					or ($current_additive_class eq "en:other-nutritional-substances")
				)

				and (exists_taxonomy_tag("vitamins", $canon_ingredient_vitamins))
				)
			{
				$match = 1;
				$seen{$canon_ingredient} = 1;
				$product_ref->{'additives'}
					.= " -> exists as a vitamin $canon_ingredient_vitamins and current class is $current_additive_class ";
				if (not exists $seen_tags{'vitamins_tags' . $canon_ingredient_vitamins}) {
					push @{$product_ref->{'vitamins_tags'}}, $canon_ingredient_vitamins;
					$seen_tags{'vitamins_tags' . $canon_ingredient_vitamins} = 1;
				}
			}

			elsif ( ($current_additive_class eq "en:minerals")
				and (exists_taxonomy_tag("minerals", $canon_ingredient_minerals))
				and not($just_synonyms{"minerals"}{$canon_ingredient_minerals}))
			{
				$match = 1;
				$seen{$canon_ingredient} = 1;
				$product_ref->{'additives'}
					.= " -> exists as a mineral $canon_ingredient_minerals and current class is $current_additive_class ";
				if (not exists $seen_tags{'minerals_tags' . $canon_ingredient_minerals}) {
					push @{$product_ref->{'minerals_tags'}}, $canon_ingredient_minerals;
					$seen_tags{'minerals_tags' . $canon_ingredient_minerals} = 1;
				}
			}

			elsif (
				(exists_taxonomy_tag('additives', $canon_ingredient))
				# do not match synonyms
				and ($canon_ingredient !~ /^en:(fd|no|colour)/)
				)
			{

				$seen{$canon_ingredient} = 1;
				$product_ref->{'additives'} .= " -> exists ";

				if (    (defined $properties{'additives'}{$canon_ingredient})
					and (defined $properties{'additives'}{$canon_ingredient}{"mandatory_additive_class:en"}))
				{

					my $mandatory_additive_class
						= $properties{'additives'}{$canon_ingredient}{"mandatory_additive_class:en"};
					# make the comma separated list a regexp
					$product_ref->{'additives'}
						.= " -- mandatory_additive_class: $mandatory_additive_class (current: $current_additive_class) ";
					$mandatory_additive_class =~ s/,/\|/g;
					$mandatory_additive_class =~ s/\s//g;
					if ($current_additive_class =~ /^$mandatory_additive_class$/) {
						if (not exists $seen_tags{'additives_tags' . $canon_ingredient}) {
							push @{$product_ref->{'additives_tags'}}, $canon_ingredient;
							$seen_tags{'additives_tags' . $canon_ingredient} = 1;
						}
						# success!
						$match = 1;
						$product_ref->{'additives'} .= " -- ok ";
					}
					elsif ($ingredient_id_copy =~ /^(?:e|[1-9][ab])( |-)?\d/) {
						# An explicit food or feed code identifies the additive even without a class.
						if (not exists $seen_tags{'additives_tags' . $canon_ingredient}) {
							push @{$product_ref->{'additives_tags'}}, $canon_ingredient;
							$seen_tags{'additives_tags' . $canon_ingredient} = 1;
						}
						# success!
						$match = 1;
						$product_ref->{'additives'} .= " -- additive code ";

					}
				}
				else {
					if (not exists $seen_tags{'additives_tags' . $canon_ingredient}) {
						push @{$product_ref->{'additives_tags'}}, $canon_ingredient;
						$seen_tags{'additives_tags' . $canon_ingredient} = 1;
					}
					# success!
					$match = 1;
					$product_ref->{'additives'} .= " -- ok ";
				}
			}

			# continue to try to match a known additive, mineral or vitamin
			if (not $match) {

				# check if it is mineral or vitamin, even if we haven't seen "minerals" or "vitamins" before
				if ((exists_taxonomy_tag("vitamins", $canon_ingredient_vitamins))) {
					$match = 1;
					$seen{$canon_ingredient} = 1;
					$product_ref->{'additives'} .= " -> exists as a vitamin $canon_ingredient_vitamins ";
					if (not exists $seen_tags{'vitamins_tags' . $canon_ingredient_vitamins}) {
						push @{$product_ref->{'vitamins_tags'}}, $canon_ingredient_vitamins;
						$seen_tags{'vitamins_tags' . $canon_ingredient_vitamins} = 1;
					}
					# set current class to vitamins
					$current_additive_class = "en:vitamins";
				}

				elsif ((exists_taxonomy_tag("minerals", $canon_ingredient_minerals))
					and not($just_synonyms{"minerals"}{$canon_ingredient_minerals}))
				{
					$match = 1;
					$seen{$canon_ingredient} = 1;
					$product_ref->{'additives'} .= " -> exists as a mineral $canon_ingredient_minerals ";
					if (not exists $seen_tags{'minerals_tags' . $canon_ingredient_minerals}) {
						push @{$product_ref->{'minerals_tags'}}, $canon_ingredient_minerals;
						$seen_tags{'minerals_tags' . $canon_ingredient_minerals} = 1;
					}
					$current_additive_class = "en:minerals";
				}

				elsif ((exists_taxonomy_tag("amino_acids", $canon_ingredient_amino_acids))) {
					$match = 1;
					$seen{$canon_ingredient} = 1;
					$product_ref->{'additives'} .= " -> exists as a amino_acid $canon_ingredient_amino_acids ";
					if (not exists $seen_tags{'amino_acids_tags' . $canon_ingredient_amino_acids}) {
						push @{$product_ref->{'amino_acids_tags'}}, $canon_ingredient_amino_acids;
						$seen_tags{'amino_acids_tags' . $canon_ingredient_amino_acids} = 1;
					}
					$current_additive_class = "en:amino-acids";
				}

				elsif ((exists_taxonomy_tag("nucleotides", $canon_ingredient_nucleotides))) {
					$match = 1;
					$seen{$canon_ingredient} = 1;
					$product_ref->{'additives'} .= " -> exists as a nucleotide $canon_ingredient_nucleotides ";
					if (not exists $seen_tags{'nucleotides_tags' . $canon_ingredient_nucleotides}) {
						push @{$product_ref->{'nucleotides_tags'}}, $canon_ingredient_nucleotides;
						$seen_tags{'nucleotides_tags' . $canon_ingredient_nucleotides} = 1;
					}
					$current_additive_class = "en:nucleotides";
				}

				elsif (
					(
						exists_taxonomy_tag(
							"other_nutritional_substances",
							$canon_ingredient_other_nutritional_substances
						)
					)
					)
				{
					$match = 1;
					$seen{$canon_ingredient} = 1;
					$product_ref->{'additives'}
						.= " -> exists as a other_nutritional_substance $canon_ingredient_other_nutritional_substances ";
					if (
						not exists $seen_tags{
							'other_nutritional_substances_tags' . $canon_ingredient_other_nutritional_substances
						}
						)
					{
						push @{$product_ref->{'other_nutritional_substances_tags'}},
							$canon_ingredient_other_nutritional_substances;
						$seen_tags{'other_nutritional_substances_tags' . $canon_ingredient_other_nutritional_substances}
							= 1;
					}
					$current_additive_class = "en:other-nutritional-substances";
				}

				# in Hong Kong, the E- can be omitted in E-numbers

				elsif (
					(
						$canon_ingredient
						=~ /^en:(\d+)( |-)?([a-z])??(i|ii|iii|iv|v|vi|vii|viii|ix|x|xi|xii|xii|xiv|xv)?$/i
					)
					and (exists_taxonomy_tag('additives', $canon_e_ingredient))
					and ($current_additive_class ne "ingredient")
					)
				{

					$seen{$canon_e_ingredient} = 1;
					$product_ref->{'additives'} .= " -> e-ingredient exists  ";

					if (not exists $seen_tags{'additives_tags' . $canon_e_ingredient}) {
						push @{$product_ref->{'additives_tags'}}, $canon_e_ingredient;
						$seen_tags{'additives_tags' . $canon_e_ingredient} = 1;
					}
					# success!
					$match = 1;
					$product_ref->{'additives'} .= " -- ok ";
				}
			}

			if (not $match) {

				# try to shorten the ingredient to make it less specific, to see if it matches then
				# in last resort, try with the first (in French, Spanish) or last (in English) word only

				if (($ingredients_lc eq 'en') and ($ingredient_id_copy =~ /^([^-]+)-/)) {
					# soy-lecithin -> lecithin
					$ingredient_id_copy = $';
				}
				elsif ( (($ingredients_lc eq 'es') or ($ingredients_lc eq 'fr'))
					and ($ingredient_id_copy =~ /-([^-]+)$/))
				{
					# lecitina-de-girasol -> lecitina-de -> lecitina
					# lecithine-de-soja -> lecithine-de -> lecithine
					$ingredient_id_copy = $`;
				}
				else {
					# give up
					$match = 1;
				}
			}

			$product_ref->{'additives'} .= " ] ";
		}
	}

	# Also generate a list of additives with the parents (e.g. E500ii adds E500)
	$product_ref->{'additives_original_tags'} = $product_ref->{'additives_tags'};
	$product_ref->{'additives_tags'}
		= [
		sort(gen_tags_hierarchy_taxonomy("en", 'additives', join(', ', @{$product_ref->{'additives_original_tags'}})))
		];

	# No ingredients?
	if ($product_ref->{ingredients_text} eq '') {
		delete $product_ref->{'additives_n'};
	}
	else {
		# count the original list of additives, don't count E500ii as both E500 and E500ii
		if (defined $product_ref->{'additives_original_tags'}) {
			$product_ref->{'additives_n'} = scalar @{$product_ref->{'additives_original_tags'}};
		}
		else {
			delete $product_ref->{'additives_n'};
		}
	}

	# Delete debug info
	if (not has_tag($product_ref, "categories", 'en:debug')) {
		delete $product_ref->{'additives'};
	}

	# Delete empty arrays
	# -> not active
	# -> may be dangerous if some apps rely on them existing even if empty

	if (0) {
		foreach my $array (
			'additives_tags', 'additives_original_tags',
			'vitamins_tags', 'minerals_tags',
			'amino_acids_tags', 'nucleotides_tags',
			'other_nutritional_substances_tags'
			)
		{
			if ((defined $product_ref->{$array}) and ((scalar @{$product_ref->{$array}}) == 0)) {
				delete $product_ref->{$array};
			}
		}
	}

	# compute minus and debug values

	my $field = 'additives';

	# check if we have a previous or a next version and compute differences

	# previous version

	if (exists $loaded_taxonomies{$field . "_prev"}) {

		(defined $product_ref->{$field . "_debug_tags"}) or $product_ref->{$field . "_debug_tags"} = [];

		# compute differences
		foreach my $tag (@{$product_ref->{$field . "_tags"}}) {
			if (not has_tag($product_ref, $field . "_prev", $tag)) {
				my $tagid = $tag;
				$tagid =~ s/:/-/;
				push @{$product_ref->{$field . "_debug_tags"}}, "$tagid-added";
			}
		}
		foreach my $tag (@{$product_ref->{$field . "_prev_tags"}}) {
			if (not has_tag($product_ref, $field, $tag)) {
				my $tagid = $tag;
				$tagid =~ s/:/-/;
				push @{$product_ref->{$field . "_debug_tags"}}, "$tagid-removed";
			}
		}
	}
	else {
		delete $product_ref->{$field . "_prev_hierarchy"};
		delete $product_ref->{$field . "_prev_tags"};
	}

	# next version

	if (exists $loaded_taxonomies{$field . "_next"}) {

		(defined $product_ref->{$field . "_debug_tags"}) or $product_ref->{$field . "_debug_tags"} = [];

		# compute differences
		foreach my $tag (@{$product_ref->{$field . "_tags"}}) {
			if (not has_tag($product_ref, $field . "_next", $tag)) {
				my $tagid = $tag;
				$tagid =~ s/:/-/;
				push @{$product_ref->{$field . "_debug_tags"}}, "$tagid-will-remove";
			}
		}
		foreach my $tag (@{$product_ref->{$field . "_next_tags"}}) {
			if (not has_tag($product_ref, $field, $tag)) {
				my $tagid = $tag;
				$tagid =~ s/:/-/;
				push @{$product_ref->{$field . "_debug_tags"}}, "$tagid-will-add";
			}
		}
	}
	else {
		delete $product_ref->{$field . "_next_hierarchy"};
		delete $product_ref->{$field . "_next_tags"};
	}

	if (   (defined $product_ref->{ingredients_that_may_be_from_palm_oil_n})
		or (defined $product_ref->{ingredients_from_palm_oil_n}))
	{
		$product_ref->{ingredients_from_or_that_may_be_from_palm_oil_n}
			= $product_ref->{ingredients_that_may_be_from_palm_oil_n} + $product_ref->{ingredients_from_palm_oil_n};
	}

	# Determine if the product has sweeteners, and non nutritive sweeteners
	count_sweeteners_and_non_nutritive_sweeteners($product_ref);

	return;
}

=head2 count_sweeteners_and_non_nutritive_sweeteners

Check if the product contains sweeteners and non nutritive sweeteners (used for the Nutri-Score for beverages)

The NNS / Non nutritive sweeteners listed in the Nutri-Score Update report beverages_31 01 2023-voted
have been added as a non_nutritive_sweetener:en:yes property in the additives taxonomy.

=head3 Return values

The function sets the following fields in the product_ref hash.

If there are no ingredients specified for the product, the fields are not set.

=head4 ingredients_sweeteners_n

=head4 ingredients_non_nutritive_sweeteners_n

=cut

sub count_sweeteners_and_non_nutritive_sweeteners ($product_ref) {

	# Delete old fields, can be removed once all products have been reprocessed
	delete $product_ref->{with_sweeteners};
	delete $product_ref->{without_non_nutritive_sweeteners};

	# Set the number of sweeteners only if the product has specified ingredients
	if (not $product_ref->{ingredients_n}) {
		delete $product_ref->{ingredients_sweeteners_n};
		delete $product_ref->{ingredients_non_nutritive_sweeteners_n};
	}
	else {

		$product_ref->{ingredients_sweeteners_n} = 0;
		$product_ref->{ingredients_non_nutritive_sweeteners_n} = 0;

		# Go through additives and check if the product contains sweeteners and non-nutritive sweeteners
		if (defined $product_ref->{additives_tags}) {
			foreach my $additive (@{$product_ref->{additives_tags}}) {
				my $sweetener_property = get_inherited_property("additives", $additive, "sweetener:en") // "";
				if ($sweetener_property eq "yes") {
					$product_ref->{ingredients_sweeteners_n}++;
				}
				my $non_nutritive_sweetener_property
					= get_inherited_property("additives", $additive, "non_nutritive_sweetener:en") // "";
				if ($non_nutritive_sweetener_property eq "yes") {
					$product_ref->{ingredients_non_nutritive_sweeteners_n}++;
				}
			}
		}
	}

	return;
}

sub replace_allergen ($language, $product_ref, $allergen, $before) {

	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);
	my $field = "allergens";

	my $traces_regexp = $may_contain_regexps{$language};

	if ((defined $traces_regexp) and ($before =~ /\b($traces_regexp)\b/i)) {
		$field = "traces";
	}

	# to build the product allergens list, just use the ingredients in the main language
	if ($language eq $ingredients_lc) {
		# skip allergens like "moutarde et céleri" (will be caught later by replace_allergen_between_separators)
		if (not(($language eq 'fr') and $allergen =~ / et /i)) {
			my $tagid = canonicalize_taxonomy_tag($language, "allergens", $allergen);
			my $allergen_tag = exists_taxonomy_tag("allergens", $tagid) ? $tagid : ($language . ':' . $allergen);
			$product_ref->{$field . "_from_ingredients"} .= $allergen_tag . ', ';
		}
	}

	return '<span class="allergen">' . $allergen . '</span>';
}

sub replace_allergen_in_caps ($language, $product_ref, $allergen, $before) {

	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);
	my $field = "allergens";

	my $traces_regexp = $may_contain_regexps{$language};

	if ((defined $traces_regexp) and ($before =~ /\b($traces_regexp)\b/i)) {
		$field = "traces";
	}

	my $tagid = canonicalize_taxonomy_tag($language, "allergens", $allergen);

	if (exists_taxonomy_tag("allergens", $tagid)) {
		#$allergen = display_taxonomy_tag($product_ref->{lang},"allergens", $tagid);
		# to build the product allergens list, just use the ingredients in the main language
		if ($language eq $ingredients_lc) {
			$product_ref->{$field . "_from_ingredients"} .= $tagid . ', ';
		}
		return '<span class="allergen">' . $allergen . '</span>';
	}
	else {
		return $allergen;
	}
}

sub replace_allergen_between_separators ($language, $product_ref, $start_separator, $allergen, $end_separator, $before)
{
	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);
	my $field = "allergens";

	#print STDERR "replace_allergen_between_separators - allergen: $allergen\n";

	my $stopwords = $allergens_stopwords{$language};

	#print STDERR "replace_allergen_between_separators - language: $language - allergen: $allergen\nstopwords: $stopwords\n";

	my $before_allergen = "";
	my $after_allergen = "";

	my $may_contain_regexp = $may_contain_regexps{$language} || "";
	my $contains_or_may_contain_regexp
		= join('|', grep {defined} ($contains_regexps{$language}, $may_contain_regexps{$language}));

	# allergen or trace?

	if (($contains_or_may_contain_regexp ne "") and ($allergen =~ /\b($contains_or_may_contain_regexp)\b/i)) {
		$before_allergen .= $` . $1;
		$allergen = $';
	}

	# Remove stopwords at the beginning or end
	if (defined $stopwords) {
		if ($allergen =~ /^((\s|\b($stopwords)\b)+)/i) {
			$before_allergen .= $1;
			$allergen =~ s/^(\s|\b($stopwords)\b)+//i;
		}
		if ($allergen =~ /((\s|\b($stopwords)\b)+)$/i) {
			$after_allergen .= $1;
			$allergen =~ s/(\s|\b($stopwords)\b)+$//i;
		}
	}

	if (($may_contain_regexp ne "") and (($before . $before_allergen) =~ /\b($may_contain_regexp)\b/i)) {
		$field = "traces";
		#print STDERR "traces (before_allergen: $before_allergen - before: $before)\n";
	}

	# Farine de blé 97%
	if ($allergen =~ /( \d)/) {
		$allergen = $`;
		$end_separator = $1 . $' . $end_separator;
	}

	#print STDERR "before_allergen: $before_allergen - allergen: $allergen\n";

	my $tagid = canonicalize_taxonomy_tag($language, "allergens", $allergen);

	#print STDERR "before_allergen: $before_allergen - allergen: $allergen - tagid: $tagid\n";

	if (($tagid ne "en:none") and (exists_taxonomy_tag("allergens", $tagid))) {
		#$allergen = display_taxonomy_tag($product_ref->{lang},"allergens", $tagid);
		# to build the product allergens list, just use the ingredients in the main language
		if ($language eq $ingredients_lc) {
			$product_ref->{$field . "_from_ingredients"} .= $tagid . ', ';
		}
		return
			  $start_separator
			. $before_allergen
			. '<span class="allergen">'
			. $allergen
			. '</span>'
			. $after_allergen
			. $end_separator;
	}
	else {
		return $start_separator . $before_allergen . $allergen . $after_allergen . $end_separator;
	}
}

=head2 detect_allergens_from_ingredients ( $product_ref )

Detects allergens from the ingredients extracted from the ingredients text,
using the "allergens:en" property associated to some ingredients in the
ingredients taxonomy.

This functions needs to be run after the $product_ref->{ingredients} array
is populated from the ingredients text.

It is called by detect_allergens_from_text().
Allergens are added to $product_ref->{"allergens_from_ingredients"} which
is then used by detect_allergens_from_text() to populate the allergens_tags field.

=cut

sub detect_allergens_from_ingredients ($product_ref) {

	# Check the allergens:en property of each ingredient

	$log->debug("detect_allergens_from_ingredients -- start", {ingredients => $product_ref->{ingredients}})
		if $log->is_debug();

	if (not defined $product_ref->{ingredients}) {
		return;
	}

	my @ingredients = (@{$product_ref->{ingredients}});

	while (@ingredients) {
		my $ingredient_ref = pop(@ingredients);
		if (defined $ingredient_ref->{ingredients}) {
			foreach my $sub_ingredient_ref (@{$ingredient_ref->{ingredients}}) {
				push @ingredients, $sub_ingredient_ref;
			}
		}
		my $allergens = get_inherited_property("ingredients", $ingredient_ref->{id}, "allergens:en");
		$log->debug(
			"detect_allergens_from_ingredients -- ingredient",
			{id => $ingredient_ref->{id}, allergens => $allergens}
		) if $log->is_debug();

		if (defined $allergens) {
			$product_ref->{"allergens_from_ingredients"} .= $allergens . ', ';
			$log->debug("detect_allergens_from_ingredients -- found allergen", {allergens => $allergens})
				if $log->is_debug();
		}
	}
	return;
}

=head2 detect_allergens_from_text ( $product_ref )

This function:
- combines all the ways we have to detect allergens in order to populate
the allergens_tags and traces_tags fields.
- creates the ingredients_text_with_allergens_[lc] fields with added
HTML <span class="allergen"> tags

Allergens are recognized in the following ways:

0. from ingredient analysis (e.g. "cheese (milk)") in extract_ingredients_from_text()

1. using the list of ingredients that have been recognized through
ingredients analysis, by looking at the allergens:en property in the
ingredients taxonomy.
This is done with the function detect_allergens_from_ingredients()

2. when entered in ALL CAPS, or between underscores

3. when matching exact entries or synonyms of the allergens taxonomy

Allergens detected using 2. or 3. are marked with <span class="allergen">

=cut

sub detect_allergens_from_text ($product_ref) {

	$log->debug("detect_allergens_from_text - start", {}) if $log->is_debug();

	if ((scalar keys %allergens_stopwords) == 0) {
		init_allergens_regexps();
	}

	my $ingredients_lc = get_or_select_ingredients_lc($product_ref);

	# Add allergens from the ingredients analysis
	detect_allergens_from_ingredients($product_ref);

	# Remove ingredients_text_with_allergens_* fields
	# they will be recomputed for existing ingredients languages

	foreach my $field (keys %$product_ref) {
		if ($field =~ /^ingredients_text_with_allergens/) {
			delete $product_ref->{$field};
		}
	}

	if (defined $product_ref->{languages_codes}) {

		foreach my $language (keys %{$product_ref->{languages_codes}}) {

			my $text = $product_ref->{"ingredients_text_" . $language};
			next if not defined $text;

			# do not match anything if we don't have a translation for "and"
			my $and = $and{$language} || " will not match ";
			my $of = ' - ';
			if (defined $of{$language}) {
				$of = $of{$language};
			}
			my $the = ' - ';
			if (defined $the{$language}) {
				$the = $the{$language};
			}

			my $traces_regexp = "traces";
			if (defined $may_contain_regexps{$language}) {
				$traces_regexp = $may_contain_regexps{$language};
			}

			$text =~ s/\&quot;/"/g;

			# allergens between underscores
			# _allergen_ + __allergen__ + ___allergen___

			$text =~ s/\b___([^,;_\(\)\[\]]+?)___\b/replace_allergen($language,$product_ref,$1,$`)/iesg;
			$text =~ s/\b__([^,;_\(\)\[\]]+?)__\b/replace_allergen($language,$product_ref,$1,$`)/iesg;
			# Do not require a word boundary after the closing underscore: in some
			# languages, the marked allergen can be the beginning of a compound word
			# (e.g. Dutch _soja_lecithine or Swedish _vete_mjöl).
			$text =~ s/\b_([^,;_\(\)\[\]]+?)_/replace_allergen($language,$product_ref,$1,$`)/iesg;

			# allergens in all caps, with other ingredients not in all caps

			if ($text =~ /[a-z]/) {
				# match ALL CAPS including space (but stop at the dash in "FRUITS A COQUE - Something")
				$text
					=~ s/\b([A-ZÌÒÁÉÍÓÚÝÂÊÎÔÛÃÑÕÄËÏÖŸÇŒß][A-ZÌÒÁÉÍÓÚÝÂÊÎÔÛÃÑÕÄËÏÖŸÇŒß]([A-ZÌÒÁÉÍÓÚÝÂÊÎÔÛÃÑÕÄËÏÖŸÇŒß' ]+))\b/replace_allergen_in_caps($language,$product_ref,$1,$`)/esg;
				# match ALL-CAPS including space and - (for NOIX DE SAINT-JACQUES)
				$text
					=~ s/\b([A-ZÌÒÁÉÍÓÚÝÂÊÎÔÛÃÑÕÄËÏÖŸÇŒß][A-ZÌÒÁÉÍÓÚÝÂÊÎÔÛÃÑÕÄËÏÖŸÇŒß]([A-ZÌÒÁÉÍÓÚÝÂÊÎÔÛÃÑÕÄËÏÖŸÇŒß'\- ]+))\b/replace_allergen_in_caps($language,$product_ref,$1,$`)/esg;
			}

			# allergens between separators

			# positive look ahead for the separators so that we can properly match the next word
			# match at least 3 characters so that we don't match the separator
			# Farine de blé 97% -> make numbers be separators
			$text
				=~ s/(^| - |_|\(|\[|\)|\]|,|\x{060C}|$the|$and|$of|;|\.|(?=\s+(?:$traces_regexp)\b)|$)((\s*)\w.+?)(?=(\s*)(^| - |_|\(|\[|\)|\]|,|\x{060C}|$and|;|\.|\b($traces_regexp)\b|$))/replace_allergen_between_separators($language,$product_ref,$1, $2, "",$`)/iesg;

			# some allergens can be recognized in multiple ways.
			# e.g. _CELERY_ -> <span class="allergen"><span class="allergen"><span class="allergen">CELERI</span></span></span>
			$text =~ s/(<span class="allergen">)+/<span class="allergen">/g;
			$text =~ s/(<\/span>)+/<\/span>/g;

			$product_ref->{"ingredients_text_with_allergens_" . $language} = $text;

			my $ingredients_language = (defined $ingredients_lc) ? $ingredients_lc : '';
			if ($language eq $ingredients_language) {
				$product_ref->{"ingredients_text_with_allergens"} = $text;
			}

		}
	}

	foreach my $field ("allergens", "traces") {

		# Even if we don't have allergens / traces detected from the ingredients,
		# we call set_field_input_tags_for_source with an empty string to set the tags_source "ingredients" for allergens and traces
		my $allergens_from_ingredients = $product_ref->{$field . "_from_ingredients"} // "";
		$allergens_from_ingredients =~ s/,\s$//;    # remove last comma

		my $tag_lc = $ingredients_lc || $product_ref->{lc};

		# Set the tags_source "ingredients" for allergens and traces detected from ingredients
		set_field_input_tags_for_source($product_ref, $tag_lc, $field, "ingredients", $allergens_from_ingredients);

		# Delete the temporary field: we have tags_sources to indicate if allergens are from ingredients
		delete $product_ref->{$field . "_from_ingredients"};
	}

	$log->debug("detect_allergens_from_text - done", {}) if $log->is_debug();

	return;
}

=head2 add_ingredients_matching_function ( $ingredients_ref, $match_function_ref )

Recursive function to compute the percentage of ingredients that match a specific function.

The match function takes 2 arguments:
- ingredient id
- processing (comma separated list of ingredients_processing taxonomy entries)

Used to compute % of fruits and vegetables, % of milk etc. which is needed by some algorithm
like the Nutri-Score.

=head3 Return values

=head4 $percent

Sum of matching ingredients percent.

=head4 $water_percent

Percent of water (used to recompute the percentage for categories of products that are consumed after removing water)

=cut

sub add_ingredients_matching_function ($ingredients_ref, $match_function_ref) {

	my $percent = 0;
	my $water_percent = 0;

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		my $sub_ingredients_percent = 0;
		my $sub_ingredients_water_percent = 0;

		my $ingredient_percent;
		if (defined $ingredient_ref->{percent}) {
			$ingredient_percent = $ingredient_ref->{percent};
		}
		elsif (defined $ingredient_ref->{percent_estimate}) {
			$ingredient_percent = $ingredient_ref->{percent_estimate};
		}

		my $match = $match_function_ref->($ingredient_ref->{id}, $ingredient_ref->{processing});

		# We have a match and a percent
		if (($match) and (defined $ingredient_percent)) {
			$percent += $ingredient_percent;
		}
		# The ingredient does not match,
		# or we don't have percent_estimate if the ingredient analysis failed because of seemingly impossible values
		# in that case, try to get the possible percent values in nested sub ingredients
		elsif (defined $ingredient_ref->{ingredients}) {
			($sub_ingredients_percent, $sub_ingredients_water_percent)
				= add_ingredients_matching_function($ingredient_ref->{ingredients}, $match_function_ref);
			$percent += $sub_ingredients_percent;
		}
		# Keep track of water
		if ((is_a("ingredients", $ingredient_ref->{id}, 'en:water')) and (defined $ingredient_percent)) {
			# Count water only in the ingredient if we have something like "flavored water 80% (water, flavour)"
			$water_percent += $ingredient_percent;
		}
		else {
			# We may have water in sub ingredients
			$water_percent += $sub_ingredients_water_percent;
		}

	}
	return ($percent, $water_percent);
}

=head2 estimate_ingredients_matching_function ( $product_ref, $match_function_ref)

This function analyzes the ingredients to estimate the percentage of ingredients of a specific type
(e.g. fruits/vegetables/legumes for the Nutri-Score).

=head3 Parameters

=head4 $product_ref

=head4 $match_function_ref

Reference to a function that matches specific ingredients (e.g. fruits/vegetables/legumes)

=head3 Return value

Estimated percentage of ingredients matching the function.

=cut

sub estimate_ingredients_matching_function ($product_ref, $match_function_ref) {

	my ($percent, $water_percent);

	if ((defined $product_ref->{ingredients}) and ((scalar @{$product_ref->{ingredients}}) > 0)) {

		($percent, $water_percent)
			= add_ingredients_matching_function($product_ref->{ingredients}, $match_function_ref);

		$log->debug("estimate_ingredients_matching_function", {percent => $percent, water_percent => $water_percent})
			if $log->is_debug();

		# For product categories where water is not consumed (e.g canned vegetables),
		# we recompute the percent of matching ingredients in the product without water
		# en:canned-plant-based-foods may be a bit broad, as some canned vegetables are consumed with the sauce/water
		# en:canned-fruits are not included as those are often in syrup, which is consumed
		if (    (defined $water_percent)
			and ($water_percent > 0)
			and ($water_percent < 100)
			and (has_tag($product_ref, "categories", "en:canned-plant-based-foods"))
			and not(has_tag($product_ref, "categories", "en:canned-fruits")))
		{
			$percent = $percent * 100 / (100 - $water_percent);
		}
	}

	# If we have specific ingredients, check if we have a higher fruits / vegetables content
	if (defined $product_ref->{specific_ingredients}) {
		my $specific_ingredients_percent = 0;
		foreach my $ingredient_ref (@{$product_ref->{specific_ingredients}}) {
			my $ingredient_id = $ingredient_ref->{id};
			# We can have specific ingredients with % or grams
			my $percent_or_quantity_g = $ingredient_ref->{percent} || $ingredient_ref->{quantity_g};
			if (defined $percent_or_quantity_g) {

				if ($match_function_ref->($ingredient_id)) {
					$specific_ingredients_percent += $percent_or_quantity_g;
				}
			}
		}

		if (    ($specific_ingredients_percent > 0)
			and ((not defined $percent) or ($specific_ingredients_percent > $percent)))
		{
			$percent = $specific_ingredients_percent;
		}
	}

	return $percent;
}

=head2 is_fruits_vegetables_nuts_olive_walnut_rapeseed_oils ( $ingredient_id, $processing = undef )

Determine if an ingredient should be counted as "fruits, vegetables, nuts, olive / walnut / rapeseed oils"
in Nutriscore 2021 algorithm.

- we use the nutriscore_fruits_vegetables_nuts:en property to identify qualifying ingredients
- we check that the parent of those ingredients is not a flour
- we check that the ingredient does not have a processing like en:powder

NUTRI-SCORE FREQUENTLY ASKED QUESTIONS - UPDATED 27/09/2022:

"However, fruits, vegetables and pulses that are subject to further processing (e.g. concentrated fruit juice
sugars, powders, freeze-drying, candied fruits, fruits in stick form, flours leading to loss of water) do not
count. As an example, corn in the form of popcorn or soy proteins cannot be considered as vegetables.
Regarding the frying process, fried vegetables which are thick and only partially dehydrated by the process
can be taken into account, whereas crisps which are thin and completely dehydrated are excluded."

=cut

my $further_processing_regexp = 'en:candied|en:flour|en:freeze-dried|en:powder';

sub is_fruits_vegetables_nuts_olive_walnut_rapeseed_oils ($ingredient_id, $processing = undef) {

	my $nutriscore_fruits_vegetables_nuts
		= get_inherited_property("ingredients", $ingredient_id, "nutriscore_fruits_vegetables_nuts:en");

	# Check that the ingredient is not further processed
	my $is_a_further_processed_ingredient = is_a("ingredients", $ingredient_id, "en:flour");

	my $further_processed = ((defined $processing) and ($processing =~ /\b($further_processing_regexp)\b/));

	return (
		(
					(defined $nutriscore_fruits_vegetables_nuts)
				and ($nutriscore_fruits_vegetables_nuts eq "yes")
				and (not $is_a_further_processed_ingredient)
				and (not $further_processed)
		)
			or 0
	);
}

=head2 estimate_nutriscore_2021_fruits_vegetables_nuts_percent_from_ingredients ( product_ref )

This function analyzes the ingredients to estimate the minimum percentage of
fruits, vegetables, nuts, olive / walnut / rapeseed oil, so that we can compute
the Nutri-Score fruit points if we don't have a value given by the manufacturer
or estimated by users.

This function is called by ProductOpener::Nutrition::compute_estimated_nutrients ($product_ref)

=cut

sub estimate_nutriscore_2021_fruits_vegetables_nuts_percent_from_ingredients ($product_ref) {

	return estimate_ingredients_matching_function($product_ref, \&is_fruits_vegetables_nuts_olive_walnut_rapeseed_oils);

}

=head2 is_fruits_vegetables_legumes ( $ingredient_id, $processing = undef)

Determine if an ingredient should be counted as "fruits, vegetables, legumes"
in Nutriscore 2023 algorithm.

- we use the eurocode_2_group_1:en and eurocode_2_group_2:en  property to identify qualifying ingredients
- we check that the parent of those ingredients is not a flour
- we check that the ingredient does not have a processing like en:powder

1.2.2. Ingredients contributing to the "Fruit, vegetables and legumes" component

The list of ingredients qualifying for the "Fruit, vegetables and legumes" component has been revised
to include the following Eurocodes:
•
Vegetables groups
o 8.10 (Leaf vegetables);
o 8.15 (Brassicas);
o 8.20 (Stalk vegetables);
o 8.25 (Shoot vegetables);
o 8.30 (Onion-family vegetables);
o 8.38 (Root vegetables);
o 8.40 (Fruit vegetables);
o 8.42 (Flower-head vegetables);
o 8.45 (Seed vegetables and immature pulses);
o 8.50 (Edible fungi);
o 8.55 (Seaweeds and algae);
o 8.60 (Vegetable mixtures)
Fruits groups
o 9.10 (Malaceous fruit);
o 9.20 (Prunus species fruit);
o 9.25 (Other stone fruit);
o 9.30 (Berries);
o 9.40 (Citrus fruit);
o 9.50 (Miscellaneous fruit);
o 9.60 (Fruit mixtures).
Pulses groups
o 7.10 (Pulses).

Additionally, in the fats and oils category specifically, oils derived from ingredients in the list qualify
for the component (e.g. olive and avocado).

--

NUTRI-SCORE FREQUENTLY ASKED QUESTIONS - UPDATED 27/09/2022:

"However, fruits, vegetables and pulses that are subject to further processing (e.g. concentrated fruit juice
sugars, powders, freeze-drying, candied fruits, fruits in stick form, flours leading to loss of water) do not
count. As an example, corn in the form of popcorn or soy proteins cannot be considered as vegetables.
Regarding the frying process, fried vegetables which are thick and only partially dehydrated by the process
can be taken into account, whereas crisps which are thin and completely dehydrated are excluded."

=cut

my %fruits_vegetables_legumes_eurocodes = (
	"7.10" => 1,
	"8.10" => 1,
	"8.15" => 1,
	"8.20" => 1,
	"8.25" => 1,
	"8.30" => 1,
	"8.38" => 1,
	"8.40" => 1,
	"8.42" => 1,
	"8.45" => 1,
	"8.50" => 1,
	"8.55" => 1,
	"8.60" => 1,
	"9.10" => 1,
	"9.20" => 1,
	"9.25" => 1,
	"9.30" => 1,
	"9.40" => 1,
	"9.50" => 1,
	"9.60" => 1,
	"12.20" => 1,    # Herbs
);

sub is_fruits_vegetables_legumes ($ingredient_id, $processing = undef) {

	my $eurocode_2_group_1 = get_inherited_property("ingredients", $ingredient_id, "eurocode_2_group_1:en");
	my $eurocode_2_group_2 = get_inherited_property("ingredients", $ingredient_id, "eurocode_2_group_2:en");

	# Check that the ingredient is not further processed
	my $is_a_further_processed_ingredient = is_a("ingredients", $ingredient_id, "en:flour");

	my $further_processed = ((defined $processing) and ($processing =~ /\b($further_processing_regexp)\b/));

	# Some ingredients like coconut water are specifically excluded
	# check the status of the inherited property "nutriscore_fruits_vegetables_legumes:en:" that can be set to "yes" or "no"

	my $nutriscore_fruits_vegetables_legumes
		= get_inherited_property("ingredients", $ingredient_id, "nutriscore_fruits_vegetables_legumes:en");

	return (
		(
			(
				# All fruits groups
				# TODO: check that we don't have entries under en:fruits that are in fact not listed in Eurocode 9 "Fruits and fruit products"
				((defined $eurocode_2_group_1) and ($eurocode_2_group_1 eq "9"))
					# Vegetables and legumes
					or ((defined $eurocode_2_group_2)
					and ($fruits_vegetables_legumes_eurocodes{$eurocode_2_group_2}))
			)
				and (not $is_a_further_processed_ingredient)
				and (not $further_processed)
				and ((not defined $nutriscore_fruits_vegetables_legumes)
				or ($nutriscore_fruits_vegetables_legumes eq "yes"))
		)
			or ((defined $nutriscore_fruits_vegetables_legumes) and ($nutriscore_fruits_vegetables_legumes eq "yes"))
			or 0
	);
}

sub is_fruits_vegetables_legumes_for_fat_oil_nuts_seed ($ingredient_id, $processing = undef) {

	# for fat/oil/nuts/seeds products, oils of fruits and vegetables count for fruits and vegetables
	return (
		is_fruits_vegetables_legumes($ingredient_id, $processing)
			or (
			(
				   ($ingredient_id eq "en:olive-oil")
				or ($ingredient_id eq "en:avocado-oil")
			)
			)
			or 0
	);
}

=head2 estimate_nutriscore_2023_fruits_vegetables_legumes_percent_from_ingredients ( product_ref )

This function analyzes the ingredients to estimate the minimum percentage of
fruits, vegetables, legumes, so that we can compute the Nutri-Score (2023) fruit points.

This function is called by ProductOpener::Nutrition::compute_estimated_nutrients ($product_ref)

=cut

sub estimate_nutriscore_2023_fruits_vegetables_legumes_percent_from_ingredients ($product_ref) {

	# For fat/oil/nuts/seeds products, oils of fruits and vegetables count for fruits and vegetables
	my $matching_function_ref;
	if (is_fat_oil_nuts_seeds_for_nutrition_score($product_ref)) {
		$matching_function_ref = \&is_fruits_vegetables_legumes_for_fat_oil_nuts_seed;
	}
	else {
		$matching_function_ref = \&is_fruits_vegetables_legumes;
	}

	return estimate_ingredients_matching_function($product_ref, $matching_function_ref);
}

=head2 is_milk ( $ingredient_id, $processing = undef )

Determine if an ingredient should be counted as milk in Nutriscore 2021 algorithm

=cut

sub is_milk ($ingredient_id, $processing = undef) {

	return is_a("ingredients", $ingredient_id, "en:milk");
}

=head2 estimate_nutriscore_2021_milk_percent_from_ingredients ( product_ref )

This function analyzes the ingredients to estimate the percentage of milk in a product,
in order to know if a dairy drink should be considered as a food (at least 80% of milk) or a beverage.

Return value: estimated % of milk.

=cut

sub estimate_nutriscore_2021_milk_percent_from_ingredients ($product_ref) {

	return estimate_ingredients_matching_function($product_ref, \&is_milk);
}

=head2 is_red_meat ( $ingredient_id )

Determine if an ingredient should be counted as red meat in Nutriscore 2023 algorithm

=cut

sub is_red_meat ($ingredient_id, $ingredient_processing = undef) {

	my $red_meat_property = get_inherited_property("ingredients", $ingredient_id, "nutriscore_red_meat:en");
	if ((defined $red_meat_property) and ($red_meat_property eq "yes")) {
		return 1;
	}
	return 0;
}

=head2 estimate_nutriscore_2023_red_meat_percent_from_ingredients ( product_ref )

This function analyzes the ingredients to estimate the percentage of red meat,
so that we can determine if the maximum limit of 2 points for proteins
should be applied in the Nutri-Score 2023 algorithm.

=cut

sub estimate_nutriscore_2023_red_meat_percent_from_ingredients ($product_ref) {

	return estimate_ingredients_matching_function($product_ref, \&is_red_meat);
}

=head2 sub get_ingredients_with_property_value ($ingredients_ref, $property, $value)

Returns a list of ingredients that have a specific property value.

=cut

=head2 estimate_added_sugars_percent_from_ingredients ($product_ref)

This function analyzes the ingredients to estimate the percentage of added sugars in a product.

=cut

sub estimate_added_sugars_percent_from_ingredients ($product_ref) {

	return estimate_ingredients_matching_function(
		$product_ref,
		sub {
			my ($ingredient_id, $processing) = @_;
			return is_a("ingredients", $ingredient_id, "en:added-sugar");
		},
	);
}

sub get_ingredients_with_property_value ($ingredients_ref, $property, $value) {

	my @matching_ingredients = ();

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		my ($property_value, $matching_ingredient_id)
			= get_inherited_property_and_matching_tag("ingredients", $ingredient_ref->{id}, $property);
		if ((defined $property_value) and ($property_value eq $value)) {
			push @matching_ingredients, $matching_ingredient_id;
		}

		if (defined $ingredient_ref->{ingredients}) {
			push @matching_ingredients,
				get_ingredients_with_property_value($ingredient_ref->{ingredients}, $property, $value);
		}
	}

	return @matching_ingredients;
}

=head2 sub get_ingredients_with_parent ($ingredients_ref, $property, $value)

Returns a list of ingredients that have a specific parent.

=cut

sub get_ingredients_with_parent ($ingredients_ref, $parent) {

	my @matching_ingredients = ();

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		if (is_a("ingredients", $ingredient_ref->{id}, $parent)) {
			push @matching_ingredients, $ingredient_ref->{id};
		}

		if (defined $ingredient_ref->{ingredients}) {
			push @matching_ingredients, get_ingredients_with_parent($ingredient_ref->{ingredients}, $parent);
		}
	}

	return @matching_ingredients;
}

=head2 detect_rare_crops ( $product_ref )

Detects if the product contains rare crops, and adds the tag
en:ingredients-contain-rare-crops to the product.

Rare crops are defined by the EU project DIVINFOOD (that OFF is participating in),
which calls them NUCs (Neglected and Underutilized Crops).

=cut

sub detect_rare_crops($product_ref) {

	remove_tag($product_ref, "misc", "en:ingredients-contain-rare-crops");

	# Go through the ingredients structure, and check if they have the rare_crop:en:yes property
	my @rare_crops_ingredients
		= get_ingredients_with_property_value($product_ref->{ingredients}, "rare_crop:en", "yes");

	if ($#rare_crops_ingredients >= 0) {
		add_tag($product_ref, "misc", "en:ingredients-contain-rare-crops");
	}

	return;
}

=head2 check_if_text_is_a_taxonomy_tags_enumeration ($target_lc, $taxonomy, $text)

This function checks if a text is an enumeration of tags from a specific taxonomy.
e.g. ingredients processings, labels, etc. And returns the list of tags found in the text, or an empty list if none were found.

The values need to be separated by commas or semicolons (or the word "and" in the target language),
and can be preceded or followed by whitespace.


=head3 Parameters

=head4 $target_lc

The language code of the text to check.

=head4 $taxonomy

The taxonomy to check against (e.g. ingredients_processing, labels, etc.)

=head4 $text

=head3 Return value

A list of tags found in the text, or an empty list if none were found.

=cut

sub check_if_text_is_a_taxonomy_tags_enumeration($target_lc, $taxonomy, $text) {

	my @tags = ();

	my $and = $and{$target_lc} || " will not match ";

	# Split the text into parts using the separator regexp
	my @parts = split(/\s*(?:,|;|$and)\s*/, $text);

	foreach my $part (@parts) {
		if ($part ne '') {
			my $tagid = canonicalize_taxonomy_tag($target_lc, $taxonomy, $part);
			if (exists_taxonomy_tag($taxonomy, $tagid)) {
				push @tags, $tagid;
			}
			else {
				$log->debug("check_if_text_is_a_taxonomy_tags_enumeration - part not found in taxonomy",
					{part => $part, tagid => $tagid, taxonomy => $taxonomy})
					if $log->is_debug();
				return ();    # if any part is not found, return an empty list
			}
		}
	}

	return @tags;
}

1;
