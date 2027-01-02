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

ProductOpener::Numbers - normalize numbers sent as strings in various formats
with different sets of separators for digit grouping and to indicate decimals.

=head1 DESCRIPTION

=cut

package ProductOpener::Numbers;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

use Log::Any qw($log);
use ProductOpener::Text qw/get_number_symbol/;
use Unicode::UCD qw(num);
use POSIX qw(isfinite);

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(

		&remove_insignificant_digits
		&convert_string_to_number
		$number_regexp
		&round_to_max_decimal_places
		$fraction_regexp
		&convert_fraction_to_number

	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

=head1 VARIABLES

=head2 $number_regexp

Regular expression to match something that looks like a number:
32
32.5
0.5
.5
32,5

=cut

# dot followed by digits,
# or digits followed by a dot or a comma, optionnaly followed by 0 or more digits
$number_regexp = '\.\d+|\d+(?:(?:\,|\.)\d+)?';

=head2 $fraction_regexp

Regular expression to match a fraction, with an optional whole number before it,
as found in quantities of cooking recipes:
½
1½
1 ½
1/2
1 1/2
3⁄4 (with an Unicode fraction slash)

=cut

my %vulgar_fractions = (
	"½" => 1 / 2,
	"⅓" => 1 / 3,
	"⅔" => 2 / 3,
	"¼" => 1 / 4,
	"¾" => 3 / 4,
	"⅕" => 1 / 5,
	"⅖" => 2 / 5,
	"⅗" => 3 / 5,
	"⅘" => 4 / 5,
	"⅙" => 1 / 6,
	"⅚" => 5 / 6,
	"⅛" => 1 / 8,
	"⅜" => 3 / 8,
	"⅝" => 5 / 8,
	"⅞" => 7 / 8,
);

my $vulgar_fractions_chars = join('', keys %vulgar_fractions);

$fraction_regexp = '(?:\d+\s*)?(?:[' . $vulgar_fractions_chars . ']|(?<!\d)[1-9]\s*[\/\x{2044}]\s*(?:1[0-6]|[2-9]))';

=head1 FUNCTIONS

=head2 remove_insignificant_digits($)

Some apps send us nutrient values that they have stored internally as
floating point numbers.

So we get values like:

2.9000000953674
1.6000000238419
0.89999997615814
0.359999990463256
2.5999999046326

On the other hand, when we get values like 2.0, 2.50 or 2.500,
we want to keep the trailing 0s.

The goal is to keep the precision if it makes sense. The tricky part
is that we do not know in advance how many significant digits we can have,
it varies from products to products, and even nutrients to nutrients.

The desired output is thus:

2.9000000953674 -> 2.9
1.6000000238419 -> 1.6
0.89999997615814 -> 0.9
0.359999990463256 -> 0.36
2.5999999046326 -> 2.6
2 -> 2
2.0 -> 2.0
2.000 -> 2.000
2.0001 -> 2
0.0001 -> 0.0001

=cut

sub remove_insignificant_digits ($value) {

	# Make the value a string
	$value .= '';

	# Very small values may have been converted to scientific notation

	if ($value =~ /\.(\d*?[1-9]\d*?)0{3}/) {
		$value = $` . '.' . $1;
	}
	elsif ($value =~ /([1-9]0*)\.0{3}/) {
		$value = $` . $1;
	}
	elsif ($value =~ /\.(\d*)([0-8]+)9999/) {
		$value = $` . '.' . $1 . ($2 + 1);
	}
	elsif ($value =~ /\.9999/) {
		$value = $` + 1;
	}
	return $value;
}

# Parse a complete localized number or return undef. Check grouping before removing separators.
sub _parse_strict_number ($value) {
	$value =~ s/\A\s+|\s+\z//g;
	$value =~ s/((?![0-9])\p{Nd})/num($1)/ge;
	return unless $value =~ /\A([+-]?)([^eE]+)([eE][+-]?[0-9]+)?\z/;
	my ($sign, $mantissa, $exponent) = ($1, $2, $3 // '');

	# Without a locale, a single comma or dot always denotes a decimal.
	if ($mantissa =~ /\A(?:[0-9]+(?:[.,][0-9]*)?|[.,][0-9]+)\z/) {
		$mantissa =~ tr/,/./;
	}
	elsif ($mantissa =~ /\A[0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]+)?\z/) {
		$mantissa =~ s/,//g;
	}
	elsif ($mantissa =~ /\A[0-9]{1,3}(?:\.[0-9]{3})+(?:,[0-9]+)?\z/) {
		$mantissa =~ s/\.//g;
		$mantissa =~ tr/,/./;
	}
	# Preserve the producer format 3,697,00.
	elsif ($mantissa =~ /\A[0-9]{1,3}(?:,[0-9]{3})+,[0-9]{2}\z/) {
		$mantissa =~ s/,([0-9]{2})\z/.$1/;
		$mantissa =~ s/,//g;
	}
	elsif ($mantissa =~ /\A[0-9]{1,3}([ \x{a0}\x{202f}])[0-9]{3}(?:\1[0-9]{3})*(?:[.,][0-9]+)?\z/) {
		$mantissa =~ s/[ \x{a0}\x{202f}]//g;
		$mantissa =~ tr/,/./;
	}
	elsif ($mantissa =~ /[^\x00-\x7f]/) {
		state $decimal = get_number_symbol('arab', 'decimal', 'ar', 'und') || "\x{066b}";
		state $group = get_number_symbol('arab', 'group', 'ar', 'und') || "\x{066c}";
		my $integer = qr/(?:[0-9]+|[0-9]{1,3}(?:\Q$group\E[0-9]{3})+)/;
		return unless $mantissa =~ /\A(?:$integer(?:\Q$decimal\E[0-9]+)?|\Q$decimal\E[0-9]+)\z/;
		$mantissa =~ s/\Q$group\E//g;
		$mantissa =~ s/\Q$decimal\E/./;
	}
	else {
		return;
	}
	my $number = 0 + "$sign$mantissa$exponent";
	return unless isfinite($number);
	return $number;
}

=head2 convert_string_to_number ($value, $strict = 0)

Try to convert a number represented as a string to the actual number,
by guessing which characters (spaces, commas, dots) are used as
digit grouping separators or used to indicate decimals.

With $strict enabled, return undef for non-numeric or non-finite values instead
of coercing them to a number. Existing callers retain permissive conversion.

=cut

sub convert_string_to_number ($value, $strict = 0) {

	return if (not defined $value);
	return if ($strict and ref($value));
	return _parse_strict_number($value) if $strict;

	# Convert Arabic-Indic digits (٠١٢٣٤٥٦٧٨٩) and Extended Arabic-Indic digits (۰۱۲۳۴۵۶۷۸۹)
	# and other non-ASCII digit forms (e.g. Bengali ০-৯, Devanagari ०-९) to ASCII digits
	$value =~ tr/\x{0660}-\x{0669}/0-9/;    # Arabic-Indic
	$value =~ tr/\x{06F0}-\x{06F9}/0-9/;    # Extended Arabic-Indic (Persian/Urdu)
	$value =~ tr/\x{09E6}-\x{09EF}/0-9/;    # Bengali

	$value =~ s/(\d) (\d)/$1$2/g;

	# In some languages like French, a comma is used instead of a dot to indicate decimals
	# If we have 1 and only 1 comma, and no dot, change the comma to a dot
	if (($value !~ /\./) and ($value !~ /,.*,/)) {
		$value =~ s/,/\./;
	}
	# Number sent by a Spanish producer: 3,697,00 -> 3697
	# consider the last comma is the decimal separator if we have exactly 2 digits after
	elsif ($value =~ /,\d\d$/) {
		$value =~ s/,(\d\d)$/.$1/;
	}
	# Remove remaining commas that can be used as separators
	$value =~ s/,//g;
	$value += 0;

	return $value;
}

=head2 round_to_max_decimal_places($value, $max_decimal_places)

Round a number to a maximum number of decimal places.

Return undef if passed an undefined value.

=cut

sub round_to_max_decimal_places ($value, $max_decimal_places) {

	my $return_value = undef;

	if (defined $value) {

		# Round to the maximum number of decimal places
		$return_value = sprintf("%.${max_decimal_places}f", $value);
		# Necessary to remove trailing 0s, otherwise we get those trailing 0s in the JSON output of the API
		$return_value =~ s/\.(0+$)//;
		$return_value += 0;
	}

	return $return_value;
}

=head2 convert_fraction_to_number ($fraction)

Convert a fraction matched by $fraction_regexp to a number: "1 1/2" -> 1.5, "¾" -> 0.75

Return undef if $fraction is not a fraction of a quantity, or if it is not
a proper fraction (the numerator is greater than or equal to the denominator, as in "3/2"),
as such strings are more likely to be something else than a quantity.

=cut

sub convert_fraction_to_number ($fraction) {

	return if not defined $fraction;

	if ($fraction =~ /^\s*(?:(\d+)\s*)?(?:([$vulgar_fractions_chars])|(?<!\d)(\d+)\s*[\/\x{2044}]\s*(\d+))\s*$/) {
		my ($whole, $vulgar_fraction, $numerator, $denominator) = ($1, $2, $3, $4);
		my $value;
		if (defined $vulgar_fraction) {
			$value = $vulgar_fractions{$vulgar_fraction};
		}
		else {
			return if $numerator >= $denominator;
			$value = $numerator / $denominator;
		}
		$value += $whole if defined $whole;
		return $value;
	}

	return;
}

1;

