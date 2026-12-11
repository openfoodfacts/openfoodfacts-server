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

ProductOpener::NutritionCiqual - load data from the Ciqual nutritional database

=head1 DESCRIPTION

A copy of the Ciqual 2025 table is in external-data/ciqual/ciqual

The present data and information are made available to the public by the French Agency for Food, Environmental and Occupational Health & Safety (ANSES).
They must not be reproduced in any form without clear indication of the source:

"Anses. 2025. Ciqual French food composition table."

https://ciqual.anses.fr/

=cut

package ProductOpener::NutritionCiqual;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

use Log::Any qw($log);

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(

		&load_ciqual_data
		%ciqual_data

	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::Config qw/:all/;
use ProductOpener::Store qw/:all/;
use ProductOpener::Tags qw/canonicalize_taxonomy_tag/;
use ProductOpener::Numbers qw/convert_string_to_number/;
use ProductOpener::Nutrition
	qw/compute_energy_from_nutrients_for_nutrients_set convert_sodium_to_salt convert_salt_to_sodium/;

use Storable qw(dclone freeze);
use Text::CSV();
use Data::DeepAccess qw(deep_get deep_exists);

=head1 VARIABLES

=head2 %ciqual_data

Hash table with the Ciqual ingredient id as a key, mapped to a hash of Open Food Facts nutrients id to values.

=cut

=head1 FUNCTIONS

=head2 load_ciqual_data()

Loads the Ciqual table.

We do not use the Ciqual CALNUT table (that fills the missing values of the Ciqual table),
as there is no CALNUT table for Ciqual 2025.

=cut

sub load_ciqual_data() {

	load_ciqual_table();

	return;
}

# Unit factors to convert Ciqual values to grams (or kJ / kcal for energy)

my %unit_factor = (
	'g' => 1,
	'mg' => 1000,
	'mcg' => 1000 * 1000,
	'µg' => 1000 * 1000,
	'kj' => 1,
	'kcal' => 1,
);

=head2 load_ciqual_table()

Loads the Ciqual table (external-data/ciqual/ciqual/CIQUAL.csv, a link to the current version).
Some Ciqual categories may have missing values for some nutrients.

=cut

sub load_ciqual_table() {
	my $ciqual_dir = $data_root . "/external-data/ciqual/ciqual";

	open(my $version_fh, '<:encoding(UTF-8)', "$ciqual_dir/CIQUAL_version.txt")
		or die("Cannot open $ciqual_dir/CIQUAL_version.txt: " . $! . "\n");
	chomp(my $ciqual_version = <$version_fh>);
	close($version_fh);

	$log->info("Loading Ciqual data", {version => $ciqual_version}) if $log->is_info();

	_load_ciqual_csv_file("$ciqual_dir/CIQUAL.csv");

	return;
}

=head2 _load_ciqual_csv_file ($ciqual_csv_file)

Loads the nutrient values of a Ciqual CSV file (English version, tab separated) into %ciqual_data.

Dies if a nutrient column is not recognized by the nutrients taxonomy and is not explicitly ignored.

=cut

sub _load_ciqual_csv_file ($ciqual_csv_file) {

	# If the table contains nutrients that we cannot recognize with the nutrients taxonomy,
	# this function will die, unless we explicitly ignore them here.
	# This is to make sure that we do not miss any nutrients that we should recognize, especially when a new version of the CIQUAL table is released.
	my %nutrients_that_can_be_ignored = (
		"Protein, crude, N x 6.25" => 1,
		"Organic acids" => 1,
		# vitamin-a is the vitamin A activity (retinol equivalent), that includes retinol and beta-carotene
		"Retinol" => 1,
		# vitamin-k is vitamin K1, there is no vitamin K2 in the nutrients taxonomy
		"Vitamin K2" => 1,
		# vitamin-b9 is the total folates
		"Vitamin B9 or total folates, dietary folate equivalents, DFE" => 1,
		"Intrinsic folate" => 1,
		"Folic acid (enrichment)" => 1,
	);

	# Nutrients whose Ciqual name is not a synonym in the nutrients taxonomy
	my %nutrient_ids_for_ciqual_names = (
		"Vitamin A activity, retinol equivalent" => "vitamin-a",
		"Vitamin B9 or total folates" => "vitamin-b9",
		"Alpha-tocopherol (vitamine E)" => "vitamin-e",
	);

	# Nutrients that are in several columns that are never filled for the same food:
	# the Ciqual 2025 table has vitamin E in an "Alpha-tocopherol" column for some foods, and in a "Vitamin E" column for others.
	# We use the first column that has a value.
	my %nutrients_in_several_columns = ("vitamin-e" => 1,);

	my $encoding = "UTF-8";

	$log->debug("opening ciqual CSV file", {file => $ciqual_csv_file})
		if $log->is_debug();

	my $csv = Text::CSV->new({binary => 1, sep_char => "\t", auto_diag => 1})
		or die("Cannot use CSV: " . Text::CSV->error_diag());

	if (open(my $io, "<:encoding($encoding)", $ciqual_csv_file)) {

		my $header_row_ref = $csv->getline($io);

		# this array will contain hashmaps with a column number, corresponding nid and unit
		my @nutrients = ();
		my $col = 0;
		# nutrient names we could not recognize, and nutrient ids already used by a column
		my @unrecognized_nutrients = ();
		my %columns_for_nid = ();

		# read headers to populate @nutrients, corresponding to each columns
		foreach my $nutrient (@$header_row_ref) {
			# Normalize header text for both English and French
			# The 2025 table headers contain line breaks, and units like "(g 100g)" instead of "(g/100g)"
			$nutrient =~ s/\s+/ /g;
			$nutrient =~ s/\((\w+) 100 ?g\)/($1\/100g)/;
			# The 2025 table has a typo in the header of the vitamin A activity: "(µg 100mg)" instead of "(µg 100g)"
			$nutrient =~ s/\(µg 100mg\)/(µg\/100g)/;
			$nutrient =~ s/\/100 g/\/100g/g;

			# Energy: keep the columns computed with the factors of the EU Regulation 1169/2011 (used on labels)
			# as energy-kj and energy-kcal, and skip the columns computed with Jones factors
			if ($nutrient =~ /^Energ/) {
				if ($nutrient =~ /(Regulation|Règlement).*\((kJ|kcal)\/100g\)/i) {
					my $unit = lc($2);
					$nutrient = "energy-$unit ($unit/100g)";
				}
				else {
					$col++;
					next;
				}
			}

			# Some headers have no space before the unit, e.g. "Alpha-tocopherol (vitamine E)(mg 100g)"
			if ($nutrient =~ /\s*\((g|mg|mcg|µg|kj|kcal)\/100g\)/) {
				my $nutrient_name = $`;
				my $unit = $1;

				if (exists $nutrients_that_can_be_ignored{$nutrient_name}) {
					$col++;
					next;
				}

				# Check if we recognize the name of the nutrient
				my $exists_in_taxonomy;
				my $nid = $nutrient_ids_for_ciqual_names{$nutrient_name};
				if (defined $nid) {
					$exists_in_taxonomy = 1;
				}
				else {
					$nid = canonicalize_taxonomy_tag("en", "nutrients", $nutrient_name, \$exists_in_taxonomy);
					if (!$exists_in_taxonomy) {
						$nid = canonicalize_taxonomy_tag("fr", "nutrients", $nutrient_name, \$exists_in_taxonomy);
					}
				}
				if ($exists_in_taxonomy) {
					$nid =~ s/^zz://;
					push @{$columns_for_nid{$nid}}, $nutrient_name;
					push @nutrients,
						{
						col => $col,
						nid => $nid,
						unit => $unit,
						};
				}
				else {
					push @unrecognized_nutrients, $nutrient_name;
				}
			}
			$col++;
		}

		# Die if some columns are not recognized, or if several columns are recognized as the same nutrient
		# (the value of the last column would silently override the others)
		my @errors = map {"Unrecognized nutrient in Ciqual CSV $ciqual_csv_file: $_\n"} @unrecognized_nutrients;
		foreach my $nid (sort keys %columns_for_nid) {
			if ((scalar @{$columns_for_nid{$nid}} > 1) and (not $nutrients_in_several_columns{$nid})) {
				push @errors,
					"Several columns of Ciqual CSV $ciqual_csv_file are the nutrient $nid: "
					. join(", ", @{$columns_for_nid{$nid}}) . "\n";
			}
		}
		die(join("", @errors)) if @errors;

		my $row_ref;

		while ($row_ref = $csv->getline($io)) {
			my $ciqual_id = $row_ref->[6];    # alim_code
			my $name = $row_ref->[7];    # FOOD_LABEL

			if (!exists $ciqual_data{$ciqual_id}) {
				$ciqual_data{$ciqual_id} = {
					name_en => $name,
					nutrients => {}
				};
			}
			else {
				$ciqual_data{$ciqual_id}{name_en} = $name;
			}

			# nutrients whose value is below a limit (e.g. "< 0,5")
			my %below_limit = ();

			# fetch each nutrients we need
			foreach my $nutrient_ref (@nutrients) {
				my $value = $row_ref->[$nutrient_ref->{col}];

				# values like "< 0,5" are below the limit of detection or quantification:
				# as in the middle bound hypothesis of the Ciqual CALNUT table, we use half of the limit
				my $is_below_limit = ($value =~ s/^<\s*//);

				# convert "traces" to 0
				$value =~ s/^traces$/0/;

				# an empty value or a dash - indicates a missing value
				my $nid = $nutrient_ref->{nid};
				# for nutrients in several columns, keep the value of the first column that has one
				my $already_has_value
					= ($nutrients_in_several_columns{$nid} and defined $ciqual_data{$ciqual_id}{nutrients}{$nid});
				if (($value ne "") and ($value ne '-') and (not $already_has_value)) {
					my $number = convert_string_to_number($value) / $unit_factor{$nutrient_ref->{unit}};
					if ($is_below_limit) {
						$number = $number / 2;
						$below_limit{$nid} = 1;
					}
					$ciqual_data{$ciqual_id}{nutrients}{$nid} = $number;
				}
			}

			_add_missing_ciqual_nutrients($ciqual_data{$ciqual_id}{nutrients}, \%below_limit);
		}
	}
	else {
		die("Could not open CIQUAL CSV $ciqual_csv_file: $!");
	}
	return;
}

=head2 _add_missing_ciqual_nutrients ($nutrients_ref, $below_limit_ref)

Computes some key nutrients (used for the Nutri-Score) that are missing in the Ciqual table from the other nutrients:

- energy (kJ and kcal) from fat, carbohydrates, proteins etc. with the factors of the EU Regulation 1169/2011
- salt from sodium, or sodium from salt

Salt is also computed from sodium when salt is only given as below a limit, as some foods of the Ciqual 2025 table
have the sodium limit in mg/100g as a salt limit in g/100g (e.g. "< 2" for red wine).

$nutrients_ref is a reference to a hash of nutrient ids to values for 100g, it is modified in place.
$below_limit_ref is a reference to a hash of the nutrient ids whose value was given as below a limit.

=cut

sub _add_missing_ciqual_nutrients ($nutrients_ref, $below_limit_ref) {

	# Energy: compute_energy_from_nutrients_for_nutrients_set() expects nutrients in the input sets format
	if (not defined $nutrients_ref->{"energy-kj"}) {
		my %nutrients_set = ();
		foreach my $nid (keys %$nutrients_ref) {
			$nutrients_set{$nid} = {value => $nutrients_ref->{$nid}};
		}
		foreach my $unit ("kJ", "kcal") {
			my $energy = compute_energy_from_nutrients_for_nutrients_set(\%nutrients_set, $unit);
			if (defined $energy) {
				$nutrients_ref->{"energy-" . lc($unit)} = $energy;
			}
		}
	}

	# Salt and sodium
	if (defined $nutrients_ref->{sodium}) {
		if ((not defined $nutrients_ref->{salt}) or ($below_limit_ref->{salt})) {
			$nutrients_ref->{salt} = convert_sodium_to_salt($nutrients_ref->{sodium});
		}
	}
	elsif (defined $nutrients_ref->{salt}) {
		$nutrients_ref->{sodium} = convert_salt_to_sodium($nutrients_ref->{salt});
	}

	return;
}

1;
