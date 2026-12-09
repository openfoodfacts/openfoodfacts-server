#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
$Data::Dumper::Indent = 1;
$Data::Dumper::Sortkeys = 1;

use ProductOpener::DataQuality qw/check_quality/;
use ProductOpener::DataQualityFood qw/:all/;
use ProductOpener::ProductsTags qw/has_tag/;
use ProductOpener::Ingredients qw/extract_ingredients_from_text/;
use ProductOpener::Nutrition qw/generate_nutrient_aggregated_set/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;

use Data::DeepAccess qw(deep_get);
use boolean;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

sub check_quality_and_test_product_has_quality_tag ($product_ref, $tag_name, $reason, $yesno,
	$tag_level = 'data_quality')
{
	# If the product has nutrition.input_sets, generate aggregated_set
	if (defined $product_ref->{nutrition}{input_sets}) {
		generate_nutrient_aggregated_set($product_ref);
	}
	ProductOpener::DataQuality::check_quality($product_ref);
	if ($yesno) {
		ok(has_tag($product_ref, $tag_level, $tag_name), $reason)
			or diag Dumper {tag => $tag_name, yesno => $yesno, product => $product_ref};
	}
	else {
		ok(!has_tag($product_ref, $tag_level, $tag_name), $reason)
			or diag Dumper {tag => $tag_name, yesno => $yesno, product => $product_ref};
	}

	return;
}

sub product_with_energy_has_quality_tag ($energy, $reason, $yesno) {

	my $product_ref = {
		lc => "de",
		nutrition => {
			input_sets => [
				{
					source => "packaging",
					preparation => "as_sold",
					per => "100g",
					nutrients => {
						"energy-kj" => {value => $energy, unit => "kj"}
					}
				}
			]
		}
	};

	check_quality_and_test_product_has_quality_tag($product_ref,
		'en:nutrition-packaging-as-sold-100g-value-over-3911-energy',
		$reason, $yesno);

	return;
}

# en:nutrition-value-over-3911-energy - does not add tag, if there is no nutrients.
my $product_ref_without_nutrients = {lc => "de"};
check_quality_and_test_product_has_quality_tag(
	$product_ref_without_nutrients,
	'en:nutrition-packaging-as-sold-100g-value-over-3911-energy',
	'product does not have en:nutrition-packaging-as-sold-100g-value-over-3911-energy tag as it has no nutrients', 0
);

# en:nutrition-value-over-3911-energy - does not add tag, if there is no energy.
my $product_ref_without_energy_value = {
	lc => "de",
	nutrition => {
		input_sets => [
			{
				source => "packaging",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fat" => {value => 10, unit => "g"}
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref_without_energy_value,
	'en:nutrition-packaging-as-sold-100g-value-over-3911-energy',
	'product does not have en:nutrition-packaging-as-sold-100g-value-over-3911-energy tag as it has no energy_value', 0
);
# en:nutrition-packaging-as-sold-100g-value-over-3911-energy - does not add tag, if energy_value is below 3911 - 40
product_with_energy_has_quality_tag(
	40,
	'product does not have en:nutrition-packaging-as-sold-100g-value-over-3911-energy tag as it has an energy_value below 3911: 40',
	0
);

# en:nutrition-packaging-as-sold-100g-value-over-3911-energy - does not add tag, if energy_value is equal 3911
product_with_energy_has_quality_tag(
	3911,
	'product does not have en:nutrition-packaging-as-sold-100g-value-over-3911-energy tag as it has an energy_value of 3911: 3911',
	0
);
# en:nutrition-packaging-as-sold-100g-value-over-3911-energy - does add tag, if energy_value is above 3911
product_with_energy_has_quality_tag(
	3999,
	'product does have en:nutrition-packaging-as-sold-100g-value-over-3911-energy tag as it has an energy_value of 3911: 3999',
	1
);

# ingredients-de-over-30-percent-digits - with more than 30%
my $over_30 = '(52,3 0) 0,2 (J 23 (J 2,3 g 0,15 g';
my $at_30 = '123abcdefg';
my $product_ref = {
	lc => 'de',
	languages_codes => {
		de => 1
	},
	ingredients_text_de => $over_30
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag($product_ref, 'data_quality', 'en:ingredients-de-over-30-percent-digits'),
	'product with more than 30% digits in the language-specific ingredients has tag ingredients-over-30-percent-digits'
) or diag Dumper $product_ref;

# ingredients-de-over-30-percent-digits - with exactly 30%
$product_ref = {
	lc => 'de',
	languages_codes => {
		de => 1
	},
	ingredients_text_de => $at_30
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag($product_ref, 'data_quality', 'en:ingredients-de-over-30-percent-digits'),
	'product with at most 30% digits in the language-specific ingredients has no ingredients-over-30-percent-digits tag'
) or diag Dumper $product_ref;

# ingredients-de-over-30-percent-digits - without a text
$product_ref = {
	lc => 'de',
	languages_codes => {
		de => 1
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag($product_ref, 'data_quality', 'en:ingredients-de-over-30-percent-digits'),
	'product with no language-specific ingredients text has no ingredients-over-30-percent-digits tag'
) or diag Dumper $product_ref;

# ingredients-over-30-percent-digits - with more than 30%
$product_ref = {
	lc => 'de',
	ingredients_text => $over_30
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag($product_ref, 'data_quality', 'en:ingredients-over-30-percent-digits'),
	'product with more than 30% digits in the ingredients has tag ingredients-over-30-percent-digits'
) or diag Dumper $product_ref;

# ingredients-over-30-percent-digits - with exactly 30%
$product_ref = {
	lc => 'de',
	ingredients_text => $at_30
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag($product_ref, 'data_quality', 'en:ingredients-over-30-percent-digits'),
	'product with at most 30% digits in the ingredients has no ingredients-over-30-percent-digits tag'
) or diag Dumper $product_ref;

# ingredients-over-30-percent-digits - without a text
$product_ref = {lc => 'de'};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag($product_ref, 'data_quality', 'en:ingredients-over-30-percent-digits'),
	'product with no ingredients text has no ingredients-over-30-percent-digits tag'
) or diag Dumper $product_ref;

# issue 1466: Add quality facet for dehydrated products that are missing prepared values

$product_ref = {categories_tags => undef};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:missing-nutrition-data-prepared-with-category-dried-products-to-be-rehydrated'
	),
	'product without dried category with no other qualities is not flagged for issue 1466'
) or diag Dumper $product_ref;

$product_ref = {categories_tags => ['en:dried-products-to-be-rehydrated']};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:missing-nutrition-data-prepared-with-category-dried-products-to-be-rehydrated'
	),
	'dried product category with no other qualities is flagged for issue 1466'
) or diag Dumper $product_ref;

# positive control 1
$product_ref = {
	categories_tags => ['en:dried-products-to-be-rehydrated'],
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "prepared",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"}
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:missing-nutrition-data-prepared-with-category-dried-products-to-be-rehydrated'
	),
	'dried product category with prepared data is not flagged for issue 1466'
) or diag Dumper $product_ref;

# positive control 2
$product_ref = {
	categories_tags => ['en:dried-products-to-be-rehydrated'],
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "prepared",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"},
					"fat" => {value => 2.7, unit => "g"}
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:missing-nutrition-data-prepared-with-category-dried-products-to-be-rehydrated'
	),
	'dried product category with 2 prepared data values is not flagged for issue 1466'
) or diag Dumper $product_ref;

$product_ref = {
	categories_tags => ['en:dried-products-to-be-rehydrated'],
	nutrition => {
		input_sets => []
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:missing-nutrition-data-prepared-with-category-dried-products-to-be-rehydrated'
	),
	'dried product category with undefined nutrition hash is flagged for issue 1466'
) or diag Dumper $product_ref;

$product_ref = {
	categories_tags => ['en:dried-products-to-be-rehydrated'],
	nutrition_data_prepared => 'on',
	nutrition => {
		no_nutrition_data_on_packaging => true,
		input_sets => []
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:missing-nutrition-data-prepared-with-category-dried-products-to-be-rehydrated'
	),
	'dried product category with no nutrition data checked prepared data is flagged for issue 1466'
) or diag Dumper $product_ref;

use Log::Any::Adapter 'TAP', filter => "none";

check_quality_and_test_product_has_quality_tag(
	{
		'environmental_score_data' => {
			'adjustments' => {
				'origins_of_ingredients' => {
					'aggregated_origins' => [
						{
							'origin' => 'en:unknown',
							'percent' => 100
						}
					],
					'epi_score' => 0,
					'epi_value' => -5,
					'origins_from_origins_field' => ['en:unknown'],
					'transportation_score' => 0,
					'transportation_value' => 0,
					'value' => -5,
					'warning' => 'origins_are_100_percent_unknown'
				},
			}
		}
	},
	"en:environmental-score-origins-of-ingredients-origins-are-100-percent-unknown",
	"origins 100 percent unknown",
	1
);

# Specified percent of ingredients

$product_ref = {
	lc => 'en',
	ingredients_text => 'Strawberries 100%',
};
extract_ingredients_from_text($product_ref);
ProductOpener::DataQuality::check_quality($product_ref);
ok(has_tag($product_ref, 'data_quality', 'en:all-ingredients-with-specified-percent')) or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:sum-of-ingredients-with-unspecified-percent-lesser-than-10'))
	or diag Dumper $product_ref;

$product_ref = {
	lc => 'en',
	ingredients_text => 'Strawberries 90%, sugar 50%, water',
};
extract_ingredients_from_text($product_ref);
ProductOpener::DataQuality::check_quality($product_ref);
ok(has_tag($product_ref, 'data_quality', 'en:all-but-one-ingredient-with-specified-percent'))
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:sum-of-ingredients-with-unspecified-percent-lesser-than-10'))
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:sum-of-ingredients-with-specified-percent-greater-than-100'))
	or diag Dumper $product_ref;

# energy does not match nutrients
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"},
					"carbohydrates" => {value => 10, unit => "g"},
					"fat" => {value => 20, unit => "g"},
					"proteins" => {value => 30, unit => "g"},
					"fiber" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrients', 1
);
is(deep_get($product_ref, "nutrition", "input_sets", 0, "nutrients", "energy-kj", "value_computed"),
	1436, 'computed energy value is correct')
	or diag Dumper $product_ref;

# energy does not match nutrients but this alert is ignored for this category
$product_ref = {
	categories_tags => ['en:squeezed-lemon-juices'],
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"},
					"carbohydrates" => {value => 10, unit => "g"},
					"fat" => {value => 20, unit => "g"},
					"proteins" => {value => 30, unit => "g"},
					"fiber" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrients but category possesses ignore_energy_calculated_error:en:yes tag', 0
);

$product_ref = {
	categories_tags => ['en:sweeteners'],
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 550, unit => "kj"},
					"carbohydrates" => {value => 10, unit => "g"},
					"fat" => {value => 20, unit => "g"},
					"proteins" => {value => 30, unit => "g"},
					"fiber" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrients but category possesses ignore_energy_calculated_error:en:yes tag', 0
);
is(deep_get($product_ref, "nutrition", "input_sets", 0, "nutrients", "energy-kj", "value_computed"),
	1436, 'computed energy value is correct')
	or diag Dumper $product_ref;

$product_ref = {
	categories_tags => ['en:sweet-spreads'],
	nutrition => {
		input_sets => [
			{
				source => "packaging",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 8, unit => "kj"},
					"fat" => {value => 0.5, unit => "g"},
					"saturated-fat" => {value => 0.1, unit => "g"},
					"carbohydrates" => {value => 0.5, unit => "g"},
					"sugars" => {value => 0.5, unit => "g"},
					"proteins" => {value => 0.5, unit => "g"},
					"salt" => {value => 0.01, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrients but energy is lower than 55 kj', 0
);

# energy matches nutrients
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 1435, unit => "kj"},
					"carbohydrates" => {value => 10, unit => "g"},
					"fat" => {value => 20, unit => "g"},
					"proteins" => {value => 30, unit => "g"},
					"fiber" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy matching nutrients', 0
);

# Polyols in general contribute energy
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 0, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"polyols" => {value => 100, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrients - polyols', 1
);

# Erythritol is a polyol which does not contribute to energy
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 0, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"polyols" => {value => 100, unit => "g"},
					"erythritol" => {value => 100, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy matching nutrient - erythritol', 0
);

# Erythritol is a polyol which does not contribute to energy
# If we do not have a value for polyols but we have a value for erythritol,
# we should assume that the polyols are equal to erythritol when we check the nutrients to energy computation
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 0, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"erythritol" => {value => 100, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy matching nutrient - erythritol without polyols', 0
);

# Polyols in general contribute energy
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 0, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"polyols" => {value => 100, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrient but lower than 55 kj', 1
);

# Erythritol is a polyol which does not contribute to energy
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 0, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"polyols" => {value => 100, unit => "g"},
					"erythritol" => {value => 100, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrient', 0
);

# Isomalt is a polyol which contributes energy at the general polyols rate (10 kj / 2.4 kcal per g)
# If we do not have a value for polyols but we have a value for isomalt, we should assume that
# polyols are equal to isomalt when we check the nutrients to energy computation.
# (100 g carbohydrates, all of it isomalt -> 100 g * 10 kj/g = 1000 kj)
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 1000, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"isomalt" => {value => 100, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy matching nutrient - isomalt without polyols', 0
);

# Individual polyols values (isomalt and maltitol) should be summed when there is no value for polyols
# (100 g carbohydrates, 60 g isomalt + 40 g maltitol -> 100 g * 10 kj/g = 1000 kj)
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 1000, unit => "kj"},
					"carbohydrates" => {value => 100, unit => "g"},
					"isomalt" => {value => 60, unit => "g"},
					"maltitol" => {value => 40, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy matching nutrient - isomalt and maltitol without polyols', 0
);

# en:nutrition-value-negative-$nid should be raised - for nutrients below 0
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"proteins" => {value => -1, unit => "g"}
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-negative-proteins',
	'nutrient should have positive value', 1
);

# en:nutrition-value-negative-$nid warning only should be raised - for nutrients containing "estimate"
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "estimate",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fruits-vegetables-nuts" => {value => -0.0000194786420834592, unit => "g"}
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-estimate-as-sold-100g-value-negative-fruits-vegetables-nuts',
	'negative nutrients containg "estimate" should not raise error',
	0, 'data_quality_errors'
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-estimate-as-sold-100g-value-negative-fruits-vegetables-nuts',
	'negative nutrients containg "estimate" should raise warning only',
	0, 'data_quality_warnings'
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-value-negative-fruits-vegetables-nuts',
	'negative nutrients containg "estimate" should raise warning only',
	1, 'data_quality_warnings'
);

# serving size should contains digits
$product_ref = {serving_size => "serving_size"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:serving-size-is-missing-digits',
	'serving size does not contain digits', 1
);
$product_ref = {serving_size => "120g"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:serving-size-is-missing-digits',
	'serving size contains digits', 0
);
$product_ref = {serving_size => ""};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:serving-size-is-missing-digits',
	'serving size is empty', 0
);
$product_ref = {serving_size => "-"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:serving-size-is-missing-digits',
	'serving size is -', 0
);

# serving size is missing
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "serving",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"}
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-missing-serving-size',
	'serving size should be provided if "per serving" is selected', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-0',
	'serving size equal to 0 is unexpected', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-not-recognized',
	'serving size cannot be parsed', 0
);
# serving size equal to 0
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "serving",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"}
				}
			}
		]
	},
	serving_quantity => "0",
	serving_size => "0g"
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-missing-serving-size',
	'serving size should be provided if "per serving" is selected', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-0',
	'serving size equal to 0 is unexpected', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-not-recognized',
	'serving size cannot be parsed', 0
);
# serving size cannot be parsed
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "serving",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"}
				}
			}
		]
	},
	serving_size => "1 container"
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-missing-serving-size',
	'serving size should be provided if "per serving" is selected', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-0',
	'serving size equal to 0 is unexpected', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-not-recognized',
	'serving size cannot be parsed', 1
);
# last 3 tests should not appears when expected serving size is provided
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "serving",
				nutrients => {
					"energy-kj" => {value => 5, unit => "kj"}
				}
			}
		]
	},
	serving_quantity => "50",
	serving_size => "50 mL"
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-missing-serving-size',
	'serving size should be provided if "per serving" is selected', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-0',
	'serving size equal to 0 is unexpected', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-not-recognized',
	'serving size cannot be parsed', 0
);

# serving size not recognized (leading to undefined serving quantity)
$product_ref = {serving_size => "50",};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-data-per-serving-serving-quantity-is-not-recognized',
	'serving size is not recognized', 1
);

# percentage for ingredient is higher than 100% in extracted ingredients from the picture
$product_ref = {
	ingredients => [
		{
			percent => 110,
			percent_estimate => 100
		},
		{
			percent => 5,
			percent_estimate => 0
		},
		{
			percent_estimate => 0
		}
	],
	ingredients_with_specified_percent_n => 2
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-extracted-ingredient-from-picture-with-more-than-100-percent',
	'percentage should not be above 100, error when extracting the ingredients from the picture', 1
);
$product_ref = {
	ingredients => [
		{
			percent => 1.1,
			percent_estimate => 1.1
		},
		{
			percent => 5,
			percent_estimate => 0
		},
		{
			percent_estimate => 0
		}
	],
	ingredients_with_specified_percent_n => 2
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-extracted-ingredient-from-picture-with-more-than-100-percent',
	'percentage should not be above 100, error when extracting the ingredients from the picture', 0
);

# en:nutrition-3-or-more-values-are-identical
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 0, unit => "g"},
					"fat" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-3-or-more-values-are-identical',
	'3 or more identical values and above 1 in the nutrition table', 0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 1, unit => "g"},
					"fat" => {value => 2, unit => "g"},
					"proteins" => {value => 3, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-3-or-more-values-are-identical',
	'3 or more identical values and above 1 in the nutrition table', 0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 3, unit => "g"},
					"fat" => {value => 3, unit => "g"},
					"proteins" => {value => 3, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-3-or-more-values-are-identical',
	'3 or more identical values and above 1 in the nutrition table', 1
);
## en:nutrition-values-are-all-identical but equal to 0
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 0, unit => "kj"},
					"energy-kcal" => {value => 0, unit => "kcal"},
					"fat" => {value => 0, unit => "g"},
					"saturated-fat" => {value => 0, unit => "g"},
					"carbohydrates" => {value => 0, unit => "g"},
					"sugars" => {value => 0, unit => "g"},
					"fiber" => {value => 0, unit => "g"},
					"proteins" => {value => 0, unit => "g"},
					"salt" => {value => 0, unit => "g"},
					"sodium" => {value => 0, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-values-are-all-identical',
	'all identical values and above 1 in the nutrition table 1', 0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 2, unit => "kj"},
					"energy-kcal" => {value => 2, unit => "kcal"},
					"fat" => {value => 2, unit => "g"},
					"saturated-fat" => {value => 2, unit => "g"},
					"carbohydrates" => {value => 2, unit => "g"},
					"sugars" => {value => 2, unit => "g"},
					"fiber" => {value => 2, unit => "g"},
					"proteins" => {value => 2, unit => "g"},
					"salt" => {value => 2, unit => "g"},
					"sodium" => {value => 0.8, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-values-are-all-identical',
	'all identical values and above 1 in the nutrition table 2', 1
);
## should have enough input nutrients
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 2, unit => "kj"},
					"salt" => {value => 2, unit => "g"},
					"sodium" => {value => 0.8, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-values-are-all-identical',
	'all identical values and above 1 in the nutrition table BUT not enough nutrients given', 0
);
# salt and sodium values should be aligned
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"salt" => {value => 2.5, unit => "g"},
					"sodium" => {value => 2, unit => "g"},
				}
			}
		]
	}
};

check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-salt-does-not-match-sodium',
	'salt and sodium values do not match', 1
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"salt" => {value => 2.5, unit => "g"},
					"sodium" => {value => 1, unit => "g"},
				}
			}
		]
	}
};

check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-salt-does-not-match-sodium',
	'salt and sodium values are consistent', 0
);

$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"salt" => {value => 2.5, unit => "g"},
					"sodium" => {value => 0.97, unit => "g"},
				}
			}
		]
	}
};

check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-salt-does-not-match-sodium',
	'salt and sodium values within 0.1g tolerance', 0
);

# sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars
$product_ref = {
	nutrition => {
		input_sets => []
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);

$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fructose" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 2, unit => "g"},
					"fructose" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 0, unit => "g"},
					"fructose" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	1
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 1, unit => "g"},
					"fructose" => {value => 1, unit => "g"},
				}
			}
		]
	}
};

ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 20, unit => "g"},
					"fructose" => {value => 1, unit => "g"},
					"glucose" => {value => 1, unit => "g"},
					"maltose" => {value => 1, unit => "g"},
					"lactose" => {value => 1, unit => "g"},
					"sucrose" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 4.5, unit => "g"},
					"fructose" => {value => 1, unit => "g"},
					"glucose" => {value => 1, unit => "g"},
					"maltose" => {value => 1, unit => "g"},
					"lactose" => {value => 1, unit => "g"},
					"sucrose" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	1
);

$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 20, unit => "g"},
					"fructose" => {value => 4, unit => "g"},
					"glucose" => {value => 4, unit => "g"},
					"maltose" => {value => 4, unit => "g"},
					"lactose" => {value => 4, unit => "g"},
					"sucrose" => {value => 4, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'sum of fructose plus glucose plus maltose plus lactose plus sucrose cannot be greater than sugars',
	0
);

# lactose < 0.01g
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 0, unit => "g"},
					"lactose" => {value => 0.01, unit => "g", modifier => '<'},
				}
			}
		]
	}
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(
	!has_tag(
		$product_ref,
		'data_quality_errors',
		'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars'
	),
	'Lactose and symbol lower than should be ignore'
) or diag Dumper $product_ref;

$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"sugars" => {value => 3, unit => "g"},
					"fructose" => {value => 4, unit => "g", modifier => '<'},
					"glucose" => {value => 4, unit => "g", modifier => '<'},
					"maltose" => {value => 4, unit => "g", modifier => '<'},
					"lactose" => {value => 4, unit => "g", modifier => '<'},
					"sucrose" => {value => 4, unit => "g", modifier => '<'},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-fructose-plus-glucose-plus-maltose-plus-lactose-plus-sucrose-greater-than-sugars',
	'component sugars should not be included if they have a < modifier',
	0
);

# salt_100g is very small warning (may be in mg)
## lower than 0.001
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"salt" => {value => 0.0009, unit => "g"}
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-under-0-001-g-salt',
	'value for salt is lower than 0.001g', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-under-0-01-g-salt',
	'value for salt is lower than 0.001g, should not trigger warning for 0.01', 0
);
## lower than 0.01
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"salt" => {value => 0.009, unit => "g"}
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-under-0-001-g-salt',
	'value for salt is above 0.001g', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-under-0-01-g-salt',
	'value for salt is lower than 0.001g, and above 0.01', 1
);
## above 0.01
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"salt" => {value => 0.02, unit => "g"}
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-under-0-001-g-salt',
	'value for salt is above 0.001g', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-value-under-0-01-g-salt',
	'value for salt is above 0.001g', 0
);

# testing of ProductOpener::DataQualityFood::check_quantity subroutine
$product_ref = {quantity => "300g"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e',
	'quantity does not contain e', 0);
$product_ref = {quantity => "1 verre"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e',
	'quantity does not contain e', 0);
$product_ref = {quantity => "1 litre"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e',
	'quantity does not contain e', 0);
$product_ref = {quantity => "225 g ℮"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity does not contain e',
	0);
$product_ref = {quantity => "300ge"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity contains e', 1);
$product_ref = {quantity => "300mge"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity contains e', 1);
$product_ref = {quantity => "300 mg e"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity contains e', 1);
$product_ref = {quantity => "200 g e (2x100g)"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity contains e', 1);
$product_ref = {quantity => "1kge35.27oz"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity contains e', 1);
$product_ref = {quantity => "300 ml e / 342 g"};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:quantity-contains-e', 'quantity contains e', 1);

# testing of ProductOpener::DataQualityFood::check_nutrition_data kJ vs kcal
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 686, unit => "kj"},
					"energy-kcal" => {value => 165, unit => "kcal"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-greater-than-in-kj',
	'1 kcal = 4.184 kJ', 0
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-does-not-match-value-in-kj',
	'1 kcal = 4.184 kJ, value in kJ is between 165*3.7-2=608.5 and 165*4.7+2=777.5', 0
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 100, unit => "kj"},
					"energy-kcal" => {value => 200, unit => "kcal"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-greater-than-in-kj',
	'1 kcal = 4.184 kJ', 1
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 496, unit => "kj"},
					"energy-kcal" => {value => 105, unit => "kcal"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-does-not-match-value-in-kj',
	'1 kcal = 4.184 kJ, value in kJ is larger than 105*4.7+2=495.5', 1
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 386, unit => "kj"},
					"energy-kcal" => {value => 105, unit => "kcal"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-does-not-match-value-in-kj',
	'1 kcal = 4.184 kJ, value in kJ is lower than 105*3.7-2=495.5', 1
);
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"energy-kj" => {value => 165, unit => "kj"},
					"energy-kcal" => {value => 686, unit => "kcal"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-greater-than-in-kj',
	'1 kcal = 4.184 kJ', 1
);
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-energy-value-in-kcal-and-kj-are-reversed',
	'1 kcal = 4.184 kJ, value in kcal is between 165*3.7-2=608.5 and 165*4.7+2=777.5', 1
);

# nutrition - saturated fat is greater than fat
## trigger the error because saturated-fat_100g is greated than fat
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fat" => {value => 0, unit => "g"},
					"saturated-fat" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-saturated-fat-greater-than-fat',
	'saturated fat greater than fat', 1
);
## if undefined fat, error should not be triggered
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"saturated-fat" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-producer-as-sold-100g-saturated-fat-greater-than-fat',
	'saturated fat may be greater than fat but fat is missing', 0
);

# category with expected nutriscore grade. Prerequisite: "expected_nutriscore_grade:en:c" under "en:Extra-virgin olive oils" category, in the taxonomy
# category with expected nutriscore grade. Different nutriscore grade as compared to the expected nutriscore grade
$product_ref = {
	categories_tags => [
		'en:plant-based-foods-and-beverages', 'en:plant-based-foods',
		'en:fats', 'en:vegetable-fats',
		'en:olive-tree-products', 'en:vegetable-oils',
		'en:olive-oils', 'en:virgin-olive-oils',
		'en:extra-virgin-olive-oils'
	],
	nutriscore_grade => "d",
	nutriscore => {
		2023 => {"nutrients_available" => 1,},
	},
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutri-score-grade-from-category-does-not-match-calculated-grade',
	'Calculate nutriscore grade should be the same as the one provided in the taxonomy for this category', 1
);
# category with expected nutriscore grade. Different nutriscore grade as compared to the expected nutriscore grade. Two specific categories
$product_ref = {
	categories_tags => [
		"en:plant-based-foods-and-beverages", "en:plant-based-foods",
		"en:desserts", "en:fats",
		"en:frozen-foods", "en:vegetable-fats",
		"en:frozen-desserts", "en:olive-tree-products",
		"en:vegetable-oils", "en:ice-creams-and-sorbets",
		"en:olive-oils", "en:ice-creams",
		"en:ice-cream-tubs", "en:virgin-olive-oils",
		"en:extra-virgin-olive-oils", "fr:glace-aux-calissons"
	],
	nutriscore_grade => "d",
	nutriscore => {
		2023 => {"nutrients_available" => 1,},
	},
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutri-score-grade-from-category-does-not-match-calculated-grade',
	'Calculate nutriscore grade should be the same as the one provided in the taxonomy for this category even if some other categories tags do not have expected nutriscore grade',
	1
);
# category with expected nutriscore grade. Not calculated (missing nutriscore grade)
$product_ref = {
	categories_tags => [
		'en:plant-based-foods-and-beverages', 'en:plant-based-foods',
		'en:fats', 'en:vegetable-fats',
		'en:olive-tree-products', 'en:vegetable-oils',
		'en:olive-oils', 'en:virgin-olive-oils',
		'en:extra-virgin-olive-oils'
	],
	nutriscore => {
		2023 => {"nutrients_available" => 0,},
	},
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutri-score-grade-from-category-does-not-match-calculated-grade',
	'Calculate nutriscore grade should be the same as the one provided in the taxonomy for this category', 0
);
# category with expected nutriscore grade. Same nutriscore grade as compared to the expected nutriscore grade
$product_ref = {
	categories_tags => [
		'en:plant-based-foods-and-beverages', 'en:plant-based-foods',
		'en:fats', 'en:vegetable-fats',
		'en:olive-tree-products', 'en:vegetable-oils',
		'en:olive-oils', 'en:virgin-olive-oils',
		'en:extra-virgin-olive-oils'
	],
	nutrition_grade_fr => "b",
	nutriscore => {
		2023 => {"nutrients_available" => 1,},
	},
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutri-score-grade-from-category-does-not-match-calculated-grade',
	'Calculate nutriscore grade should be the same as the one provided in the taxonomy for this category', 0
);

# category with expected ingredient. Prerequisite: "expected_ingredients:en: en:olive-oil" under "en:Extra-virgin olive oils" category, in the taxonomy
# category with expected ingredient. Missing ingredients
$product_ref = {
	categories_tags => [
		'en:plant-based-foods-and-beverages', 'en:plant-based-foods',
		'en:fats', 'en:vegetable-fats',
		'en:olive-tree-products', 'en:vegetable-oils',
		'en:olive-oils', 'en:virgin-olive-oils',
		'en:extra-virgin-olive-oils'
	],
	# Missing ingredients
	# ingredients => [
	# 	{id => "en:olive-oil"}
	# ]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-single-ingredient-from-category-missing',
	'We expect the ingredient given in the taxonomy for this product', 1
);
# category with expected ingredient. More than one ingredient
$product_ref = {
	categories_tags => [
		'en:plant-based-foods-and-beverages', 'en:plant-based-foods',
		'en:fats', 'en:vegetable-fats',
		'en:olive-tree-products', 'en:vegetable-oils',
		'en:olive-oils', 'en:virgin-olive-oils',
		'en:extra-virgin-olive-oils'
	],
	ingredients => [{id => "en:extra-virgin-olive-oil"}, {id => "en:virgin-olive-oil"}]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-single-ingredient-from-category-does-not-match-actual-ingredients',
	'We expect the ingredient given in the taxonomy for this product', 1
);
# category with expected ingredient. Single ingredient that is a child of the expected one.
$product_ref = {
	categories_tags => [
		'en:plant-based-foods-and-beverages', 'en:plant-based-foods',
		'en:fats', 'en:vegetable-fats',
		'en:olive-tree-products', 'en:vegetable-oils',
		'en:olive-oils', 'en:virgin-olive-oils',
		'en:extra-virgin-olive-oils'
	],
	ingredients => [{id => 'en:extra-virgin-olive-oil'}]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-single-ingredient-from-category-does-not-match-actual-ingredients',
	'We expect the ingredient given in the taxonomy for this product', 0
);
# category with expected ingredient. Single ingredient that is a child of the expected one. Two specific categories
$product_ref = {
	categories_tags => [
		"en:plant-based-foods-and-beverages", "en:plant-based-foods",
		"en:desserts", "en:fats",
		"en:frozen-foods", "en:vegetable-fats",
		"en:frozen-desserts", "en:olive-tree-products",
		"en:vegetable-oils", "en:ice-creams-and-sorbets",
		"en:olive-oils", "en:ice-creams",
		"en:ice-cream-tubs", "en:virgin-olive-oils",
		"en:extra-virgin-olive-oils", "fr:glace-aux-calissons"
	],
	ingredients => [{id => 'en:extra-virgin-olive-oil'}]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-single-ingredient-from-category-does-not-match-actual-ingredients',
	'We expect the ingredient given in the taxonomy for this product', 0
);
# category with expected ingredient. Single ingredient identical as expected one
$product_ref = {
	categories_tags => [
		"en:plant-based-foods-and-beverages", "en:plant-based-foods",
		"en:desserts", "en:fats",
		"en:frozen-foods", "en:vegetable-fats",
		"en:frozen-desserts", "en:olive-tree-products",
		"en:vegetable-oils", "en:ice-creams-and-sorbets",
		"en:olive-oils", "en:ice-creams",
		"en:ice-cream-tubs", "en:virgin-olive-oils",
		"en:extra-virgin-olive-oils", "fr:glace-aux-calissons"
	],
	ingredients => [{id => 'en:olive-oil'}]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-single-ingredient-from-category-does-not-match-actual-ingredients',
	'We expect the ingredient given in the taxonomy for this product', 0
);

# category minimum number of ingredients. Raise error
$product_ref = {
	categories_tags => [
		"en:dairies", "en:fermented-foods",
		"en:fermented-milk-products", "en:cheeses",
		"en:italien-cheeses", "en:strected-curd-cheeses",
		"en:frozen-desserts", "en:olive-tree-products",
		"en:mozzarella"
	],
	ingredients => [{id => 'en:buffalo milk'}, {id => 'en:salt'}]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-count-lower-than-expected-for-the-category',
	'2 ingredients provided, at least 3 expected (rennet is missing)', 1
);
# category minimum number of ingredients. More ingredients
$product_ref = {
	categories_tags => [
		"en:dairies", "en:fermented-foods",
		"en:fermented-milk-products", "en:cheeses",
		"en:italien-cheeses", "en:strected-curd-cheeses",
		"en:frozen-desserts", "en:olive-tree-products",
		"en:mozzarella"
	],
	ingredients => [{id => 'en:buffalo milk'}, {id => 'en:salt'}, {id => 'en:e330'}]
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-count-lower-than-expected-for-the-category',
	'4 ingredients provided, at least 3 expected', 0
);
# category minimum number of ingredients. No ingredients at all
$product_ref = {
	categories_tags => [
		"en:dairies", "en:fermented-foods",
		"en:fermented-milk-products", "en:cheeses",
		"en:italien-cheeses", "en:strected-curd-cheeses",
		"en:frozen-desserts", "en:olive-tree-products",
		"en:mozzarella"
	],
	ingredients => []
};
ProductOpener::DataQuality::check_quality($product_ref);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:ingredients-count-lower-than-expected-for-the-category',
	'0 ingredients provided, at least 3 expecte, but do not raise error', 0
);

# product quantity warnings and errors
$product_ref = {product_quantity => "123456789",};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:product-quantity-over-10kg',
	'raise warning because the product quantity is above 10000g', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:product-quantity-over-30kg',
	'raise error because the product quantity is above 30000g', 1
);
# product quantity warnings and errors
$product_ref = {product_quantity => "20000",};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:product-quantity-over-10kg',
	'raise warning because the product quantity is above 10000g', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:product-quantity-over-30kg',
	'raise error because the product quantity is above 30000g', 0
);
$product_ref = {
	product_quantity => "0.001",
	quantity => "1 mg",
};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:product-quantity-under-1g',
	'raise warning because the product quantity is under 1g', 1
);
check_quality_and_test_product_has_quality_tag($product_ref, 'en:product-quantity-in-mg',
	'raise warning because the product quantity is in mg', 1);

# Brands - Detected category from brand
$product_ref = {brands_tags => ["bledina", "camel", "purina", "yves-rocher",],};
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:detected-category-from-brand-baby-foods',
	'Detected category from brand - Baby', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:detected-category-from-brand-cigarettes',
	'Detected category from brand - Cigarettes', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:detected-category-from-brand-pet-foods',
	'Detected category from brand - Pet Foods', 1
);
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:detected-category-from-brand-beauty',
	'Detected category from brand - Beauty', 1
);

# Nutrition errors - sugar + starch > carbohydrates
## without "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 4, unit => "g"},
					"sugars" => {value => 2, unit => "g"},
					"starch" => {value => 3, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'sum of sugars and starch greater carbohydrates'
) or diag Dumper $product_ref;
## with "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 1, unit => "g"},
					"sugars" => {value => 1, unit => "g", modifier => "<"},
					"starch" => {value => 1, unit => "g", modifier => "<"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'sum of sugars and starch greater carbohydrates, presence of "<" symbol,  and sugars or starch is smaller than carbohydrates'
) or diag Dumper $product_ref;

## with "<" symbol on sugars
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 1, unit => "g"},
					"sugars" => {value => 2, unit => "g", modifier => "<"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'sugars greater carbohydrates but presence of "<" symbol on sugars'
) or diag Dumper $product_ref;

## sugar or starch is greater than carbohydrates, with "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 3, unit => "g"},
					"sugars" => {value => 1, unit => "g", modifier => "<"},
					"starch" => {value => 5, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'sum of sugars and starch greater carbohydrates, presence of "<" symbol, and sugars or starch is greater than carbohydrates'

) or diag Dumper $product_ref;
## should not be triggered
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 3, unit => "g"},
					"sugars" => {value => 2, unit => "g"},
					"starch" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'sum of sugars and starch greater carbohydrates'
) or diag Dumper $product_ref;

## Carbohydrates may be quoted as 0 or traces if there are less than 0.5g
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 0, unit => "g"},
					"sugars" => {value => 0.4, unit => "g"},
					"starch" => {value => 0.05, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'sum of sugars and starch less than minimal traces of carbohydrates'
) or diag Dumper $product_ref;

## Don't go more than 3 significant figures for larger values
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 10, unit => "g"},
					"sugars" => {value => 9, unit => "g"},
					"starch" => {value => 1.09, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'check no more than 3 significant figures'
) or diag Dumper $product_ref;

## should not check if totalling nutrient is an estimate
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 3, unit => "g", modifier => "~"},
					"sugars" => {value => 2, unit => "g"},
					"starch" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'check should not be triggered if carbohydrates is an estimate'
) or diag Dumper $product_ref;

## Less than or equal values should also be ignored
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 3, unit => "g"},
					"sugars" => {value => 2, unit => "g", modifier => "≤"},
					"starch" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'Less than or equal values should also be ignored'
) or diag Dumper $product_ref;

## should ignore component nutrients that are estimates
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates" => {value => 3, unit => "g"},
					"sugars" => {value => 2, unit => "g", modifier => "~"},
					"starch" => {value => 2, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-greater-than-carbohydrates'
	),
	'estimated nutrient should be ignored'
) or diag Dumper $product_ref;

# Nutrition errors - sugar + starch + fiber > total-carbohydrates
## without "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates-total" => {value => 1, unit => "g"},
					"sugars" => {value => 2, unit => "g"},
					"starch" => {value => 3, unit => "g"},
					"fiber" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-plus-fiber-greater-than-carbohydrates-total'
	),
	'sum of sugars, starch and fiber greater total carbohydrates'
) or diag Dumper $product_ref;
## with "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates-total" => {value => 1, unit => "g"},
					"sugars" => {value => 1, unit => "g", modifier => "<"},
					"starch" => {value => 1, unit => "g", modifier => "<"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-plus-fiber-greater-than-carbohydrates-total'
	),
	'sum of sugars, starch and fiber greater total carbohydrates, presence of "<" symbol,  and sugars, starch or fiber is smaller than total carbohydrates'
) or diag Dumper $product_ref;
## sugar, starch or fiber is greater than total carbohydrates, with "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates-total" => {value => 3, unit => "g"},
					"sugars" => {value => 5, unit => "g"},
					"starch" => {value => 1, unit => "g", modifier => "<"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-plus-fiber-greater-than-carbohydrates-total'
	),
	'sum of sugars, starch and fiber greater total carbohydrates, presence of "<" symbol, and sugars, starch or fiber is greater than total carbohydrates'
) or diag Dumper $product_ref;
## should not be triggered
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"carbohydrates-total" => {value => 3, unit => "g"},
					"sugars" => {value => 2, unit => "g"},
					"starch" => {value => 1, unit => "g"},
				}
			}
		]
	}
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-sugars-plus-starch-plus-fiber-greater-than-carbohydrates-total'
	),
	'sum of sugars, starch and fiber greater total carbohydrates'
) or diag Dumper $product_ref;

# unexpected character in ingredients
$product_ref = {
	languages_codes => {
		en => 1
	},
	lc => 'en',
	ingredients_text_en => 'AaaAAa, BbbBBB, $, @, !, ?, Https://,',
};
ProductOpener::DataQuality::check_quality($product_ref);

ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-5-vowels'), '5 vowel in a row')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-5-consonants'), '5 consonants in a row')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-4-repeated-chars'), '4 repeated characters')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-unexpected-chars-currencies'), '$')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-unexpected-chars-arobase'), '@')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-unexpected-chars-exclamation-mark'), '!')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-unexpected-chars-question-mark'), '?')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-ending-comma'), ',')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-en-unexpected-url'), 'detected url')
	or diag Dumper $product_ref;

# jam and related categories and fruit (specific ingredients) content
## missing specific ingredients
$product_ref = {
	categories_tags => ["en:jams"],
	countries_tags => ["en:slovenia",],
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(has_tag($product_ref, 'data_quality', 'en:missing-specific-ingredient-for-this-category'),
	'specific ingredients missing')
	or diag Dumper $product_ref;
## missing specific ingredients for fruit
$product_ref = {
	categories_tags => ["en:jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:other",
			ingredient => "other",
			quantity => "50 g",
			quantity_g => 50,
			text => "other",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(has_tag($product_ref, 'data_quality', 'en:missing-specific-ingredient-for-this-category'),
	'specific ingredients but en:fruit missing')
	or diag Dumper $product_ref;
## specific ingredients for fruit ok
$product_ref = {
	categories_tags => ["en:jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "50 g",
			quantity_g => 50,
			text => "Prepared with 50g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(!has_tag($product_ref, 'data_quality', 'en:missing-fruit-content-for-jams-or-jellies'),
	'specific ingredients with en:fruit ok')
	or diag Dumper $product_ref;
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-45-for-category-jams'
	),
	'en:fruit content ok'
) or diag Dumper $product_ref;
## specific ingredients for fruit is given but content is too small
$product_ref = {
	categories_tags => ["en:jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "5 g",
			quantity_g => 5,
			text => "Prepared with 5g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(!has_tag($product_ref, 'data_quality', 'en:missing-fruit-content-for-jams-or-jellies'),
	'specific ingredients with en:fruit ok')
	or diag Dumper $product_ref;
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-45-for-category-jams'
	),
	'en:fruit content too small'
) or diag Dumper $product_ref;
## specific ingredients for fruit is given but content is too small with more specific category
$product_ref = {
	categories_tags => ["en:jams", "en:redcurrants-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "10 g",
			quantity_g => 10,
			text => "Prepared with 10g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-45-for-category-jams'
	),
	'en:fruit content too small for jam but has more specific category with smaller threshold'
) or diag Dumper $product_ref;
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-redcurrants-jams'
	),
	'en:fruit content too small'
) or diag Dumper $product_ref;
## specific ingredients for fruit is given but content is too small for jams but high enough for more specific category
$product_ref = {
	categories_tags => ["en:jams", "en:redcurrants-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "40 g",
			quantity_g => 40,
			text => "Prepared with 40g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-45-for-category-jams'
	),
	'en:fruit content too small for jam but has more specific category with smaller threshold'
) or diag Dumper $product_ref;
ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-redcurrants-jams'
	),
	'en:fruit content too small'
) or diag Dumper $product_ref;
## extra jams
$product_ref = {
	categories_tags => ["en:extra-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "1 g",
			quantity_g => 1,
			text => "Prepared with 1g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-50-for-category-extra-jams'
	),
	'en:fruit content too small extra jams'
) or diag Dumper $product_ref;
## Blackcurrant jams
$product_ref = {
	categories_tags => ["en:blackcurrant-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "2 g",
			quantity_g => 3,
			text => "Prepared with 2g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-blackcurrant-jams'
	),
	'en:fruit content too small blackcurrant jams'
) or diag Dumper $product_ref;
## ginger jams
$product_ref = {
	categories_tags => ["en:ginger-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "3 g",
			quantity_g => 3,
			text => "Prepared with 3g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-18-for-category-ginger-jams'
	),
	'en:fruit content too small ginger jams'
) or diag Dumper $product_ref;
## quince jams
$product_ref = {
	categories_tags => ["en:quince-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "4 g",
			quantity_g => 4,
			text => "Prepared with 4g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-quince-jams'
	),
	'en:fruit content too small quince jams'
) or diag Dumper $product_ref;
## rosehip jams
$product_ref = {
	categories_tags => ["en:rosehip-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "5 g",
			quantity_g => 5,
			text => "Prepared with 5g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-rosehip-jams'
	),
	'en:fruit content too small rosehip jams'
) or diag Dumper $product_ref;
## Sea-buckthorn jams
$product_ref = {
	categories_tags => ["en:sea-buckthorn-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "6 g",
			quantity_g => 6,
			text => "Prepared with 6g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-sea-buckthorn-jams'
	),
	'en:fruit content too small sea-buckthorn jams'
) or diag Dumper $product_ref;
## marmalades
$product_ref = {
	categories_tags => ["en:marmalades"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "7 g",
			quantity_g => 7,
			text => "Prepared with 7g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-20-for-category-marmalades'
	),
	'en:fruit content too small marmalades jams'
) or diag Dumper $product_ref;
## citrus jams
$product_ref = {
	categories_tags => ["en:citrus-jams"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "8 g",
			quantity_g => 8,
			text => "Prepared with 8g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-20-for-category-citrus-jams'
	),
	'en:fruit content too small citrus jams'
) or diag Dumper $product_ref;
## blackcurrant jellies
$product_ref = {
	categories_tags => ["en:blackcurrant-jellies"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "9 g",
			quantity_g => 9,
			text => "Prepared with 9g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-blackcurrant-jellies'
	),
	'en:fruit content too small blackcurrant jellies'
) or diag Dumper $product_ref;
## passion fruit jellies
$product_ref = {
	categories_tags => ["en:passion-fruit-jellies"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "1 g",
			quantity_g => 1,
			text => "Prepared with 1g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-8-for-category-passion-fruit-jellies'
	),
	'en:fruit content too small passion fruit jellies'
) or diag Dumper $product_ref;
## Quince jellies
$product_ref = {
	categories_tags => ["en:quince-jellies"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "10 g",
			quantity_g => 10,
			text => "Prepared with 10g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-quince-jellies'
	),
	'en:fruit content too small quince jellies'
) or diag Dumper $product_ref;
## Redcurrants jellies
$product_ref = {
	categories_tags => ["en:redcurrants-jellies"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "11 g",
			quantity_g => 11,
			text => "Prepared with 11g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-redcurrants-jellies'
	),
	'en:fruit content too small redcurrants jellies'
) or diag Dumper $product_ref;
## sea-buckthorn jellies
$product_ref = {
	categories_tags => ["en:sea-buckthorn-jellies"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "12 g",
			quantity_g => 12,
			text => "Prepared with 12g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-35-for-category-sea-buckthorn-jellies'
	),
	'en:fruit content too small sea-buckthorn jellies'
) or diag Dumper $product_ref;
## chestnut spreads
$product_ref = {
	categories_tags => ["en:chestnut-spreads"],
	countries_tags => ["en:slovenia",],
	specific_ingredients => [
		{
			id => "en:fruit",
			ingredient => "fruit",
			quantity => "13 g",
			quantity_g => 13,
			text => "Prepared with 13g of fruit per 100g",
		},
	]
};
ProductOpener::DataQuality::check_quality($product_ref);
ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:specific-ingredient-fruit-quantity-is-below-the-minimum-value-of-38-for-category-chestnut-spreads'
	),
	'en:fruit content too small chestnut-spreads'
) or diag Dumper $product_ref;

# Test case for fiber content
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fiber" => {value => 5, unit => "g"},
					"soluble-fiber" => {value => 3, unit => "g"},
					"insoluble-fiber" => {value => 3, unit => "g"},
				}
			}
		]
	},
	data_quality_errors_tags => [],
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-soluble-fiber-plus-insoluble-fiber-greater-than-fiber'
	),
	'Soluble fiber + Insoluble fiber exceeds total fiber'
) or diag Dumper $product_ref;

# Test case for fiber content having "<" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fiber" => {value => 5, unit => "g"},
					"soluble-fiber" => {value => 1, unit => "g", modifier => '<'},
					"insoluble-fiber" => {value => 5, unit => "g"},
				}
			}
		]
	},
	data_quality_errors_tags => [],
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-soluble-fiber-plus-insoluble-fiber-greater-than-fiber'
	),
	'Soluble fiber + Insoluble fiber exceeds total fiber but there is < symbol'
) or diag Dumper $product_ref;

# Test case for fiber content having ">" symbol
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fiber" => {value => 5, unit => "g"},
					"soluble-fiber" => {value => 1, unit => "g", modifier => '>'},
					"insoluble-fiber" => {value => 5, unit => "g"},
				}
			}
		]
	},
	data_quality_errors_tags => [],
};
ProductOpener::DataQuality::check_quality($product_ref);

# FIXME: missing a test here?

# Test case for fiber content beside other element having "<"
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fiber" => {value => 5, unit => "g"},
					"soluble-fiber" => {value => 1, unit => "g", modifier => '<'},
					"insoluble-fiber" => {value => 10, unit => "g"},
				}
			}
		]
	},
	data_quality_errors_tags => [],
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-soluble-fiber-plus-insoluble-fiber-greater-than-fiber'
	),
	'insoluble-fiber_100g larger than fiber_100g'
) or diag Dumper $product_ref;

# Test case for sum fiber sub-nutrient comparison with fiber (0.01 difference should be fine)
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fiber" => {value => 3.57, unit => "g"},
					"soluble-fiber" => {value => 1.79, unit => "g"},
					"insoluble-fiber" => {value => 1.79, unit => "g"},
				}
			}
		]
	},
	data_quality_errors_tags => [],
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(
	!has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-soluble-fiber-plus-insoluble-fiber-greater-than-fiber'
	),
	'insoluble-fiber_100g larger than fiber_100g'
) or diag Dumper $product_ref;

# Test case for sum fiber sub-nutrient comparison with fiber (0.02 difference should be raise error)
$product_ref = {
	nutrition => {
		input_sets => [
			{
				source => "producer",
				preparation => "as_sold",
				per => "100g",
				nutrients => {
					"fiber" => {value => 3.57, unit => "g"},
					"soluble-fiber" => {value => 1.79, unit => "g"},
					"insoluble-fiber" => {value => 1.80, unit => "g"},
				}
			}
		]
	},
	data_quality_errors_tags => [],
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(
	has_tag(
		$product_ref, 'data_quality',
		'en:nutrition-producer-as-sold-100g-soluble-fiber-plus-insoluble-fiber-greater-than-fiber'
	),
	'insoluble-fiber_100g larger than fiber_100g'
) or diag Dumper $product_ref;

# Product with ingredients in multiple languages

$product_ref = {
	ingredients_text => 'wheat flour, water, eau, wasser, agua, acqua, farine de maïs',
	ingredients_lc => 'en',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(has_tag($product_ref, 'data_quality', 'en:ingredients-number-of-languages-5'), 'Multiple languages in ingredients')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-en-contains-fr'),
	'Ingredients language mismatch: en contains fr')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-en-contains-de'),
	'Ingredients language mismatch: en contains de')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-en-contains-es'),
	'Ingredients language mismatch: en contains es')
	or diag Dumper $product_ref;

# Product with ingredients in wrong language

$product_ref = {
	ingredients_text => 'wheat flour, water',
	ingredients_lc => 'fr',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-fr-contains-en'),
	'Ingredients language mismatch: fr contains en')
	or diag Dumper $product_ref;

# "sucre" and "farina" are also Catalan words for sugar and flour (#15769)

$product_ref = {
	ingredients_text =>
		'Taronja (suc de taronja concentrat 40%), Taronja (suc 10%), aigua, sucre, polpa de taronja 5%, vitamina C',
	ingredients_lc => 'ca',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(!has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-ca-contains-fr'),
	'No ingredients language mismatch: sucre in ca')
	or diag Dumper $product_ref;

$product_ref = {
	ingredients_text =>
		"farina de blat de moro (96,5%), farina d'ordi torrat i sal. Pot contenir traces de soja, llet, fruita seca i sèsam.",
	ingredients_lc => 'ca',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(!has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-ca-contains-it'),
	'No ingredients language mismatch: farina in ca')
	or diag Dumper $product_ref;

$product_ref = {
	ingredients_text => 'Farina de blat, sucre, aigua, sal',
	ingredients_lc => 'ca',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(!has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-ca-contains-fr'),
	'No ingredients language mismatch: farina and sucre in ca (fr)')
	or diag Dumper $product_ref;
ok(!has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-ca-contains-it'),
	'No ingredients language mismatch: farina and sucre in ca (it)')
	or diag Dumper $product_ref;
ok(
	!has_tag($product_ref, 'data_quality', 'en:ingredients-number-of-languages-2'),
	'No multiple languages warning when only sucre and farina appear in ca'
) or diag Dumper $product_ref;

$product_ref = {
	ingredients_text => 'Farina de blat, sucre, eau, sel',
	ingredients_lc => 'ca',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-ca-contains-fr'),
	'Ingredients language mismatch: ca contains other fr marker words')
	or diag Dumper $product_ref;

$product_ref = {
	ingredients_text => 'Farina de blat, sucre, acqua, zucchero',
	ingredients_lc => 'ca',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-ca-contains-it'),
	'Ingredients language mismatch: ca contains other it marker words')
	or diag Dumper $product_ref;

$product_ref = {
	ingredients_text => 'oats, sucre, farina',
	ingredients_lc => 'en',
};

ProductOpener::DataQuality::check_quality($product_ref);

ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-en-contains-fr'),
	'Ingredients language mismatch: sucre still counts as fr outside ca')
	or diag Dumper $product_ref;
ok(has_tag($product_ref, 'data_quality', 'en:ingredients-language-mismatch-en-contains-it'),
	'Ingredients language mismatch: farina still counts as it outside ca')
	or diag Dumper $product_ref;

# Test is_european_product function

# Test EU country (France should return 1)
$product_ref = {countries_tags => ["en:france"],};
is(is_european_product($product_ref), 1, 'France is an EU country');

# Test non-EU country (USA should return 0)
$product_ref = {countries_tags => ["en:united-states"],};
is(is_european_product($product_ref), 0, 'USA is not an EU country');

# Test another EU country (Germany should return 1)
$product_ref = {countries_tags => ["en:germany"],};
is(is_european_product($product_ref), 1, 'Germany is an EU country');

# Test product with no countries
$product_ref = {};
is(is_european_product($product_ref), 0, 'Product with no countries returns 0');

# Test product with multiple countries including EU
$product_ref = {countries_tags => ["en:united-states", "en:france"],};
is(is_european_product($product_ref), 1, 'Product with mixed countries including EU country returns 1');

# Test comma-separated regional entities (if any country has it)
$product_ref = {countries_tags => ["en:spain"],};
is(is_european_product($product_ref), 1, 'Spain is an EU country');

# tests on aggregated nutrient set

# energy does not match nutrients
$product_ref = {
	nutrition => {
		aggregated_set => {
			preparation => "as_sold",
			per => "100g",
			nutrients => {
				"energy-kj" => {value => 5, unit => "kj"},
				"carbohydrates" => {value => 10, unit => "g"},
				"fat" => {value => 20, unit => "g"},
				"proteins" => {value => 30, unit => "g"},
				"fiber" => {value => 2, unit => "g"},
			}
		}
	}
};

# Note: currently the energy mismatch is only checked on input sets, not on the aggregated set.
check_quality_and_test_product_has_quality_tag(
	$product_ref,
	'en:nutrition-energy-value-in-kj-does-not-match-value-computed-from-other-nutrients',
	'energy not matching nutrients', 0
);

my @tests = (
	[
		'all-types-of-errors-in-nutrition',
		{
			nutrition => {
				input_sets => [
					{
						source => "packaging",
						preparation => "as_sold",
						per => "100g",
						nutrients => {
							"energy-kj" => {value => 5, unit => "kj"},
							"energy-kcal" => {value => 20, unit => "kcal"},
							"carbohydrates" => {value => 10, unit => "mg"},
							"fat" => {value => 70, unit => "g"},
							"saturated-fat" => {value => 125, unit => "g"},
							"proteins" => {value => 40, unit => "g"},
							"fiber" => {value => 2, unit => "g"},
							"soluble-fiber" => {value => 1, unit => "g"},
							"insoluble-fiber" => {value => 3, unit => "g"},
							"sugars" => {value => 11, unit => "mg"},
							"starch" => {value => 1, unit => "g"},
							"sodium" => {value => 5000, unit => "mg"},
							"salt" => {value => 0.00004, unit => "mg"},
							"lactose" => {value => 25, unit => "g"},
						}
					}
				]
			}
		}
	],
	[
		'vitamin-in-mcg-with-value-over-105',
		{
			nutrition => {
				input_sets => [
					{
						source => "producer",
						preparation => "as_sold",
						per => "100g",
						nutrients => {
							"vitamin-b12" => {value => 110, unit => "µg"},
						}
					}
				]
			}
		}
	],
	[
		'sugars-in-mcg-carbohydrates-in-g',
		{
			nutrition => {
				input_sets => [
					{
						source => "producer",
						preparation => "as_sold",
						per => "100g",
						nutrients => {
							"carbohydrates" => {value => 10, unit => "g"},
							"sugars" => {value => 500, unit => "µg"},
						}
					}
				]
			}
		}
	],
	[
		'energy-in-kj-main-nutrients-in-mg',
		{
			nutrition => {
				input_sets => [
					{
						source => "producer",
						preparation => "as_sold",
						per => "100g",
						nutrients => {
							"energy-kj" => {value => 500, unit => "kJ"},
							"fat" => {value => 2000, unit => "mg"},
							"carbohydrates" => {value => 3000, unit => "mg"},
							"proteins" => {value => 4000, unit => "mg"},
						}
					}
				]
			}
		}
	],

);

for my $test_ref (@tests) {
	my ($testid, $product_ref) = @$test_ref;
	ProductOpener::DataQuality::check_quality($product_ref);
	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json",
		$update_expected_results, {id => $testid});
}

done_testing();
