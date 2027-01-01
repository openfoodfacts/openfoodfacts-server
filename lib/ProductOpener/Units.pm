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

ProductOpener::Units - functions to convert or otherwise handle units

=head1 DESCRIPTION

=cut

package ProductOpener::Units;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

use Log::Any qw($log);

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		&unit_to_g
		&g_to_unit

		&unit_to_kcal

		&unit_to_kj

		&unit_to_mmoll
		&mmoll_to_unit

		&parse_serving_size
		&normalize_serving_size
		&normalize_quantity
		&extract_standard_unit
		&get_standard_unit
		&normalize_product_quantity_and_serving_size

		&get_unit_symbol
	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::Numbers qw/$number_regexp convert_string_to_number/;
use ProductOpener::Tags
	qw/%translations_to get_all_taxonomy_entries get_property get_taxonomy_tag_synonyms display_taxonomy_tag/;
use ProductOpener::Text qw/regexp_escape/;

=head1 FUNCTIONS

=head2 unit_to_kcal($value, $unit)

Converts <xx><unit> into <xx> kcal.

=cut

sub unit_to_kcal ($value, $unit) {
	$unit = lc($unit);

	(not defined $value) and return $value;

	($unit eq 'kj') and return int($value / 4.184 + 0.5);

	# return value without modification if it's already in kcal
	return $value + 0;    # + 0 to make sure the value is treated as number
}

=head2 unit_to_kj($value, $unit)

Converts <xx><unit> into <xx> kJ.

=cut

sub unit_to_kj ($value, $unit) {
	$unit = lc($unit);

	(not defined $value) and return $value;

	($unit eq 'kcal') and return int($value * 4.184);

	# return value without modification if it's already in kj
	return $value + 0;    # + 0 to make sure the value is treated as number
}

=head2 init_units_names()

Create a map of all synonyms in all languages in the units taxonomy to an internal standard unit and conversion factor
Also create a regexp matching all names.

=cut

my %units = ();
my %units_names = ();
my $units_regexp;
# Same without household measures (spoons, glasses, cups...), so that mass and volume units win when both are present
my $units_regexp_without_household_measures;

sub init_units_names() {

	foreach my $tagid (get_all_taxonomy_entries("units")) {

		my $standard_unit = get_property("units", $tagid, "standard_unit:en");
		my $conversion_factor = get_property("units", $tagid, "conversion_factor:en");
		my $symbol = get_property("units", $tagid, "symbol:en");
		my $household_measure = get_property("units", $tagid, "household_measure:en");

		# Count units used in recipes (packet, bunch...) cannot be converted to g or ml,
		# so we do not use them to parse product quantities like "10 sachets"
		next if (($standard_unit // '') eq 'count');

		$units{$tagid} = {
			standard_unit => $standard_unit,
			conversion_factor => $conversion_factor,
			symbol => $symbol,
			household_measure => (($household_measure // '') eq 'yes'),
		};

		# If there is a symbol, add it to the unit names
		if (defined $symbol) {
			$units_names{lc($symbol)} = $tagid;
		}

		foreach my $language (sort keys %{$translations_to{"units"}{$tagid}}) {

			foreach my $synonym (get_taxonomy_tag_synonyms($language, "units", $tagid)) {

				# using lc as we want to match case insensitive
				# but not using get_string_id_for_lang as we want to keep symbols like %
				$units_names{lc($synonym)} = $tagid;
			}
		}
	}

	# Construct a regexp that match all unit names
	# We want to match the longest strings first

	my @sorted_units_names = sort {(length $b <=> length $a) || ($a cmp $b)} keys %units_names;

	$units_regexp = join('|', map {regexp_escape($_)} @sorted_units_names);
	$units_regexp_without_household_measures
		= join('|', map {regexp_escape($_)} grep {not $units{$units_names{$_}}{household_measure}} @sorted_units_names);

	return;
}

=head2 unit_to_g($value, $unit)

Converts <xx><unit> into <xx>grams. Eg.:
unit_to_g(2,kg) => returns 2000
unit_to_g(520,mg) => returns 0.52

=cut

sub unit_to_g ($value, $unit) {

	# Return undef if not passed a defined value
	not defined $value and return;

	$value =~ s/,/\./;
	$value =~ s/^(<|environ|max|maximum|min|minimum)( )?//;
	$value =~ /^\s*$/ and return $value;

	# Normalize the unit name
	$unit = lc($unit);
	my $unit_id = $units_names{$unit};

	if (defined $unit_id) {

		# For kcal, we want to return a rounded value
		if ($unit eq 'kcal') {
			return int($value * 4.184 + 0.5);
		}

		if (defined $units{$unit_id}{conversion_factor}) {
			return $value * $units{$unit_id}{conversion_factor};
		}
	}
	else {
		$log->warn("unit not found", {unit => $unit}) if $log->is_warn();
	}

	# If the unit is not recognized, we return with + 0 to make sure the value is treated as number
	# (needed when outputting json and to store in mongodb as a number)
	return $value + 0;
}

=head2 g_to_unit($value, $unit)

Converts <xx>grams into <xx><unit>. Eg.:
g_to_unit(2000,kg) => returns 2
g_to_unit(0.52,mg) => returns 520

=cut

sub g_to_unit ($value, $unit) {

	# Return undef if not passed a defined value
	not defined $value and return;

	$value =~ s/,/\./;
	$value =~ s/^(<|environ|max|maximum|min|minimum)( )?//;
	$value =~ /^\s*$/ and return $value;

	# Normalize the unit name
	$unit = lc($unit);
	my $unit_id = $units_names{$unit};

	if (defined $unit_id) {

		# For kcal, we want to return a rounded value
		if ($unit eq 'kcal') {
			return int($value / 4.184 + 0.5);
		}

		if (defined $units{$unit_id}{conversion_factor}) {
			return $value / $units{$unit_id}{conversion_factor};
		}
	}
	else {
		$log->warn("unit not found", {unit => $unit}) if $log->is_warn();
	}

	# If the unit is not recognized, we return with + 0 to make sure the value is treated as number
	# (needed when outputting json and to store in mongodb as a number)
	return $value + 0;
}

sub unit_to_mmoll ($value, $unit) {
	return unit_to_g($value, $unit);
}

sub mmoll_to_unit ($value, $unit) {
	return g_to_unit($value, $unit);
}

=head2 parse_quantity_unit($quantity)

Returns the quantity ($q), the multiplicator ($m, optional) and the unit ($u)
that may be found in the quantity field entered by contributors

parse_quantity_unit(1 barquette de 40g) returns (40, 1, g)
parse_quantity_unit(20 tranches 500g)   returns (500, 20, g)
parse_quantity_unit(6x90g)              returns (90, 6, g)
parse_quantity_unit(2kg)                returns (2, undef, kg)

Returns (undef, undef, undef) if no quantity was detected.

Household measures (spoons, glasses, cups...) are used only if there is no mass or volume unit:
parse_quantity_unit(1 glass jar 450 g) returns (450, undef, g)

=cut

sub parse_quantity_unit ($quantity, $standard_unit_bool = undef) {

	return (undef, undef, undef) if not defined $quantity;

	foreach my $regexp ($units_regexp_without_household_measures, $units_regexp) {

		# 12 pots x125 g
		# 6 bouteilles de 33 cl
		# 6 bricks de 1 l
		# 10 unités, 170 g
		# 4 bouteilles en verre de 20cl
		if ($quantity
			=~ /(?<number>\d+)(\s(\p{Letter}| )+)?(\s)?( de | of |x|\*)(\s)?(?<quantity>$number_regexp)(\s)?(?<unit>$regexp)\b/i
			)
		{
			return (lc($+{quantity}), $+{number}, $+{unit});
		}
		elsif ($quantity =~ /(?<quantity>$number_regexp)(\s)?(?<unit>$regexp)\s*\b/i) {
			return (lc($+{quantity}), undef, $+{unit});
		}
	}

	return (undef, undef, undef);
}

=head2 normalize_quantity($quantity)

Returns the size in g or ml for the whole product. Eg.:
normalize_quantity(1 barquette de 40g) returns 40
normalize_quantity(20 tranches 500g)   returns 500
normalize_quantity(6x90g)              returns 540
normalize_quantity(2kg)                returns 2000

Returns undef if no quantity was detected.

=cut

sub normalize_quantity ($quantity_field) {

	my ($quantity, $multiplier, $unit) = parse_quantity_unit($quantity_field);

	$quantity = convert_string_to_number($quantity);

	if (defined $multiplier) {
		$quantity = unit_to_g($quantity * $multiplier, $unit);
	}
	else {
		$quantity = unit_to_g($quantity, $unit);
	}
	return $quantity;
}

=head2 extract_standard_unit($quantity)

Returns the standard_unit corresponding to the extracted unit

extract_standard_unit(1 barquette de 40g, 1) returns g
extract_standard_unit(2kg)                   returns g
extract_standard_unit(33cl)                  returns ml

Returns undef if no unit was detected.

=cut

sub extract_standard_unit ($quantity_field) {

	my (undef, undef, $unit) = parse_quantity_unit($quantity_field);

	my $standard_unit = get_standard_unit($unit);

	return $standard_unit;
}

=head2 get_standard_unit ($unit)

Converts the given unit to its corresponding standard unit.

e.g. "kg" -> "g"
	 "l"  -> "ml"

=head3 Parameters

=head4 $unit

Unit to convert.

=head3 Return values

Standard unit corresponding to the given unit.

=cut

sub get_standard_unit ($unit) {

	my $standard_unit = undef;

	if (defined $unit) {

		# search in the map of all synonyms in all languages ($units_names)
		$unit = lc($unit);
		my $unit_id = $units_names{$unit};    # $unit_id can be undefined
		if (defined $unit_id) {

			$standard_unit = $units{$unit_id}{standard_unit};    # standard_unit can be undefined
		}
	}
	return $standard_unit;
}

=head2 parse_serving_size($serving)

Returns the quantity and the unit (as written) of the serving. Eg.:
parse_serving_size(1 barquette de 40g) returns (40, "g")
parse_serving_size(2 tbsp (32 g)) returns (32, "g")

The last quantity with an unit is used. Household measures (spoons, glasses, cups...) are used only if there
is no mass or volume unit, so that both "2 tbsp (32 g)" and "6 g (1 c. à soupe)" give a quantity in g.

=cut

sub parse_serving_size ($serving) {

	return if not defined $serving;

	foreach my $regexp ($units_regexp_without_household_measures, $units_regexp) {
		# Regex captures any <number>( )?<unit-identifier> group, but leaves allowances for a preceding
		# token to allow for patterns like "One bag (32g)", "1 small bottle (180ml)" etc
		if ($serving =~ /^(.*[ \(])?(?<quantity>$number_regexp)( )?(?<unit>$regexp)\b/i) {
			return (convert_string_to_number($+{quantity}), $+{unit});
		}
	}
	return;
}

=head2 normalize_serving_size($serving)

Returns the size in g or ml for the serving. Eg.:
normalize_serving_size(1 barquette de 40g)->returns 40
normalize_serving_size(2.5kg)->returns 2500

=cut

sub normalize_serving_size ($serving) {

	my ($q, $u) = parse_serving_size($serving);

	return if not defined $q;

	return unit_to_g($q, $u);
}

=head2 normalize_product_quantity_and_serving_size ($product_ref)

Normalize the product quantity and serving size fields.

=head3 Parameters

=head4 $product_ref

Reference to a product.

=cut

sub normalize_product_quantity_and_serving_size ($product_ref) {

	(defined $product_ref->{product_quantity}) and delete $product_ref->{product_quantity};
	(defined $product_ref->{product_quantity_unit}) and delete $product_ref->{product_quantity_unit};
	if ((defined $product_ref->{quantity}) and ($product_ref->{quantity} ne "")) {
		my $product_quantity = normalize_quantity($product_ref->{quantity});
		if (defined $product_quantity) {
			$product_ref->{product_quantity} = $product_quantity;
		}
		my $product_quantity_unit = extract_standard_unit($product_ref->{quantity});
		if (defined $product_quantity_unit) {
			$product_ref->{product_quantity_unit} = $product_quantity_unit;
		}
	}

	(defined $product_ref->{serving_quantity_unit}) and delete $product_ref->{serving_quantity_unit};
	if ((defined $product_ref->{serving_size}) and ($product_ref->{serving_size} ne "")) {
		$product_ref->{serving_quantity} = normalize_serving_size($product_ref->{serving_size});

		# Use the same quantity as serving_quantity: "2 tbsp (32 g)" -> g, not ml
		my (undef, $serving_unit) = parse_serving_size($product_ref->{serving_size});
		my $serving_quantity_unit = get_standard_unit($serving_unit)
			// extract_standard_unit($product_ref->{serving_size});
		if (defined $serving_quantity_unit) {
			$product_ref->{serving_quantity_unit} = $serving_quantity_unit;
		}
	}
	else {
		(defined $product_ref->{serving_quantity}) and delete $product_ref->{serving_quantity};
		(defined $product_ref->{serving_size})
			and ($product_ref->{serving_size} eq "")
			and delete $product_ref->{serving_size};
	}

	return;
}

=head2 get_unit_symbol ($unit)

Gets the symbol for the given unit.

e.g. "percent" -> "%"
     "g"       -> "g"

=head3 Parameters

=head4 $unit

Unit to get symbol of.

=head3 Return values

The symbol used to represent the given unit.
Returns undef if the unit isn't recognised.

=cut

sub get_unit_symbol ($unit) {
	if (defined $unit) {
		$unit =~ s/^\s+|\s+$//g;
		if ($unit eq '') {
			return $unit;
		}
		$unit = lc($unit);
		# search in the map of all synonyms in all languages ($units_names)
		my $unit_id = $units_names{$unit};    # $unit_id can be undefined
		if (defined $unit_id) {
			if (defined $units{$unit_id}{symbol}) {
				return $units{$unit_id}{symbol};
			}
			else {
				# if no symbol is specifically defined, return the first language agnostic synonym
				return display_taxonomy_tag('xx', 'units', $unit_id);
			}
		}
	}
	return;
}

init_units_names();

1;

