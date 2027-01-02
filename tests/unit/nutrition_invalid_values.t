#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use ProductOpener::Nutrition qw/:all/;
use Data::DeepAccess qw(deep_get);
use Storable qw(dclone);

my @invalid_values = (
	'n/a', '?', 'unknown', 'abc', 'x', '12abc', '12 ml', '5%', 'abc g', '1.2.3 g', '12 g extra',
	'1.2.3', '<abc', 'Infinity', 'banana', 'unknown traces',
	'١٢٫٣٫٤', '١٬٢٣ g', '١٬٢٣٤.٥', '١٫٥abc', '1,2,3', '1 2', '1.2,34',
	'1<b>2', [], {}
);

foreach my $input (@invalid_values) {
	my $sets_ref = {};
	is(
		scalar assign_nutrient_modifier_value_string_and_unit(
			$sets_ref, 'packaging', 'as_sold', '100g', 'fat', undef, $input, 'g'
		),
		'invalid_type_must_be_number',
		'invalid value is reported'
	);
	is($sets_ref, {}, 'invalid value does not create a nutrient');

	assign_nutrient_modifier_value_string_and_unit($sets_ref, 'packaging', 'as_sold', '100g', 'fat', '<', '2.5', 'g');
	my $before_ref = dclone($sets_ref);
	assign_nutrient_modifier_value_string_and_unit($sets_ref, 'packaging', 'as_sold', '100g', 'fat', undef, $input,
		'mg');
	is($sets_ref, $before_ref, 'invalid update preserves the existing value, modifier and unit');
}

foreach my $test_ref (
	['0', 0, undef],
	['0.0', 0, undef],
	['2,5', 2.5, undef],
	['1,000.22', 1000.22, undef],
	['١٬٢٣٤٫٥', 1234.5, undef],
	['۱۲٫۵', 12.5, undef],
	['1.234,5', 1234.5, undef],
	["1\x{202f}234,5", 1234.5, undef],
	['1e-3', 0.001, undef],
	['١٢,٥', 12.5, undef],
	['<0.5', 0.5, '<'],
	['traces', 0, '~'],
	[' Trace amount ', 0, '~'],
	[' TrAzAs ', 0, '~'],
	[' NaN ', undef, undef],
	[undef, undef, undef],
	['', undef, undef],
	['   ', undef, undef],
	['-', undef, '-'],
	['NaN', undef, undef]
	)
{
	my ($input, $value, $modifier) = @{$test_ref};
	my $sets_ref = {};
	assign_nutrient_modifier_value_string_and_unit($sets_ref, 'packaging', 'as_sold', '100g', 'fat', '<', '2.5', 'g');
	is(
		scalar assign_nutrient_modifier_value_string_and_unit(
			$sets_ref, 'packaging', 'as_sold', '100g', 'fat', undef, $input, 'g'
		),
		undef,
		'valid or missing input is accepted'
	);
	my $nutrient_ref = $sets_ref->{packaging}{as_sold}{'100g'}{nutrients}{fat};
	is($nutrient_ref->{value}, $value, 'numeric or missing value is preserved');
	is($nutrient_ref->{modifier}, $modifier, 'modifier is preserved');
}

foreach my $test_ref (
	['fat', '12 g', 'g', 12, undef],
	['fat', '<250,5 mg', 'g', 0.2505, '<'],
	['fat', '<٢٥٠٫٥ mg', 'g', 0.2505, '<'],
	['fat', '1 g', 'mg', 1000, undef],
	['fat', '0 mg', 'g', 0, undef],
	['fruits-vegetables-nuts', '5%', '%', 5, undef]
	)
{
	my ($nid, $input, $unit, $value, $modifier) = @{$test_ref};
	my $sets_ref = {};
	my $error = assign_nutrient_modifier_value_string_and_unit($sets_ref, 'packaging', 'as_sold', '100g', $nid, undef,
		$input, $unit);
	is($error, undef, "$input is accepted for $nid");
	my $nutrient_ref = $sets_ref->{packaging}{as_sold}{'100g'}{nutrients}{$nid};
	is($nutrient_ref->{value}, $value, "$input is stored in $unit");
	is($nutrient_ref->{unit}, $unit, "$input retains the requested unit");
	is($nutrient_ref->{modifier}, $modifier, "$input preserves the modifier");
}

# Exercise the API v3 entry point and its structured validation response.
foreach my $input (@invalid_values) {
	my $product_ref = {product_type => 'food'};
	my $request_ref = {
		api_response => {},
		body_json => {
			product => {
				nutrition => {
					input_sets => [
						{
							source => 'packaging',
							preparation => 'as_sold',
							per => '100g',
							nutrients => {
								fat => {value_string => $input, unit => 'g'},
								sugars => {value_string => '0', unit => 'g'}
							}
						}
					]
				}
			}
		}
	};
	assign_nutrition_values_from_request_object($request_ref, $product_ref);
	is(
		$request_ref->{api_response}{errors},
		[
			{
				message => {id => 'invalid_type_must_be_number'},
				field => {id => 'nutrition.inputs_sets[0].nutrients.fat.value_string', value => $input},
				impact => {id => 'nutrient_ignored'}
			}
		],
		'API v3 identifies the rejected nutrient value'
	);
	is($request_ref->{api_response}{status_code}, 200, 'API v3 retains partial update status');
	my $sets_ref = get_nutrition_input_sets_in_a_hash($product_ref);
	is(deep_get($sets_ref, qw/packaging as_sold 100g nutrients fat/), undef, 'API v3 does not store invalid fat');
	is(deep_get($sets_ref, qw/packaging as_sold 100g nutrients sugars value/), 0, 'API v3 stores genuine zero');
}

# Web, legacy API and both producer CSV formats use the same assignment boundary.
foreach my $path ('web', 'legacy_api', 'csv', 'legacy_csv') {
	foreach my $input ('n/a', '?', 'unknown', 'abc', 'x', '0', '<0.5', 'traces') {
		my $product_ref = {product_type => 'food'};
		if ($path eq 'web') {
			assign_nutrition_values_from_request_parameters(
				{body_json => {nutrition_input_sets_as_sold_100g_nutrients_fat_value_string => $input}},
				$product_ref, 'off_europe', 'packaging');
		}
		elsif ($path eq 'legacy_api') {
			assign_nutrition_values_from_old_request_parameters({body_json => {nutriment_fat => $input}},
				$product_ref, 'off_europe', 'packaging');
		}
		elsif ($path eq 'csv') {
			assign_nutrition_values_from_imported_csv_product(
				{'nutrition.input_sets.packaging.as_sold.100g.nutrients.fat.value_string' => $input}, $product_ref);
		}
		else {
			my ($modified, $differing, $nutrients_edited) = (0, 0, 0);
			assign_nutrition_values_from_imported_csv_product_old_fields({},
				{code => '12345678', fat_100g_value => $input},
				$product_ref, {}, \$modified, {}, \$differing, {}, \$nutrients_edited, 0, 'packaging');
		}
		my $sets_ref = get_nutrition_input_sets_in_a_hash($product_ref);
		my $expected = undef;
		if (($input eq '0') or ($input eq 'traces')) {
			$expected = 0;
		}
		elsif ($input eq '<0.5') {
			$expected = 0.5;
		}
		is(deep_get($sets_ref, qw/packaging as_sold 100g nutrients fat value/), $expected, "$path handles $input");
	}
}

done_testing();
