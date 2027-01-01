#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
use Log::Any::Adapter 'TAP';

use JSON;

use ProductOpener::Config qw/:all/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::Test qw/init_expected_results/;
use ProductOpener::Ingredients qw/extract_ingredients_from_text/;
use ProductOpener::ForestFootprint2026 qw/compute_forest_footprint_2026 load_forest_footprint_2026_data/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

load_forest_footprint_2026_data();

my @tests = (

	[
		'empty-product',
		{
			lc => "en",
		}
	],
	[
		'fr-ingredients-cacao',
		{
			lc => "fr",
			ingredients_text => "cacao",
		}
	],
	[
		'fr-ingredients-cacao-50-percent',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
				}
			],
		}
	],
	[
		'fr-ingredients-cacao-with-origin',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
				}
			],
			origins_tags => ["en:brazil"],
		}
	],
	[
		'fr-ingredients-cacao-with-origin-and-label',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
				}
			],
			origins_tags => ["en:brazil"],
			labels_tags => ["en:organic"],
		}
	],
	[
		'fr-ingredients-cacao-100-percent',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 100,
					text => "cacao",
				}
			],
			origins_tags => ["en:brazil"],
			labels_tags => ["en:organic"],
		}
	],
	[
		'fr-ingredients-pate-de-cacao',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa-paste",
					percent => 100,
					text => "pâte de cacao",
				}
			],
			origins_tags => ["en:brazil"],
		}
	],
	[
		'fr-ingredients-beurre-de-cacao',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa-butter",
					percent => 100,
					text => "beurre de cacao",
				}
			],
			origins_tags => ["en:brazil"],
		}
	],
	[
		'fr-ingredients-chocolate-with-utz-label',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
				}
			],
			origins_tags => ["en:brazil"],
			labels_tags => ["en:utz"],
		}
	],
	[
		'fr-ingredients-cocoa-and-palm-oil-with-rspo-label',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
				},
				{
					id => "en:palm-oil",
					percent => 50,
					text => "huile de palme",
				}
			],
			origins_tags => ["en:unknown"],
			labels_tags => ["en:rspo"],
		}
	],
	[
		'fr-ingredients-cocoa-and-palm-oil-with-rspo-identity-preserved-label',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
				},
				{
					id => "en:palm-oil",
					percent => 50,
					text => "huile de palme",
				}
			],
			origins_tags => ["en:unknown"],
			labels_tags => ["en:rspo-identity-preserved", "en:rspo"],
		}
	],
	[
		'fr-chocolate-cookies',
		{
			lc => "fr",
			ingredients_text =>
				"Farine, eau, chocolat (beurre de cacao, pâte de cacao, cacao maigre, lait), oeufs, huile de palme, café, sucre, sel
",
		}
	],
	[
		'fr-ingredients-cocoa-with-ingredient-specific-label',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
					labels => "en:organic",
				}
			],
			origins_tags => ["en:brazil"],
		}
	],
	[
		'fr-ingredients-cocoa-with-ingredient-specific-utz-label',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
					labels => "en:utz-certified",
				}
			],
			origins_tags => ["en:brazil"],
		}
	],
	[
		'fr-ingredients-cocoa-and-palm-oil-mixed-labels',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:cocoa",
					percent => 50,
					text => "cacao",
					labels => "en:utz-certified",
				},
				{
					id => "en:palm-oil",
					percent => 50,
					text => "huile de palme",
				}
			],
			origins_tags => ["en:unknown"],
			labels_tags => ["en:organic"],
		}
	],
	[
		'fr-ingredients-coffee-with-fair-trade-and-organic-labels',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:coffee",
					percent => 100,
					text => "café",
					labels => "en:fair-trade, en:organic",
				}
			],
			origins_tags => ["en:unknown"],
		}
	],
	[
		'fr-ingredients-palm-oil',
		{
			lc => "fr",
			ingredients_text => "huile de palme",
		}
	],
	[
		'fr-ingredients-palm-oil-child',
		{
			lc => "fr",
			ingredients_text => "huiles végétales (palme, colza), eau, sel",
		}
	],
	[
		'fr-ingredients-cocoa-paste-no-origin',
		{
			lc => "fr",
			ingredients_text => "pâte de cacao",
		}
	],
	[
		'fr-ingredients-cocoa-paste-origin-not-in-database',
		{
			lc => "fr",
			ingredients_text => "pâte de cacao (origine Afrique)",
		}
	],
	[
		'fr-ingredients-coffee-with-origin-and-multiple-labels',
		{
			lc => "fr",
			ingredients_text => "café (origine : Colombie)",
			labels_tags => ["en:organic", "en:fair-trade", "en:fairtrade-international"],
		}
	],
	[
		'fr-no-risky-ingredients',
		{
			lc => "fr",
			ingredients_text => "pomme, poire, banane",
		}
	],
	[
		'fr-risky-ingredients',
		{
			lc => "fr",
			ingredients_text => "pomme, poire, banane, riz, manioc",
		}
	],
	[
		'fr-risky-ingredients-and-primary-ingredients',
		{
			lc => "fr",
			ingredients_text => "maïs doux, farine de manioc, sucre, huile de palme, sel",
		}
	],
	# Sub-ingredient that describes only part of the parent ingredient: keep the parent
	[
		'fr-cocoa-powder-with-cocoa-butter-sub-ingredient',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:sugar",
					percent_estimate => 57,
					text => "Sucre",
				},
				{
					id => "en:fat-reduced-cocoa-powder",
					percent => 32,
					text => "cacao maigre en poudre",
					ingredients => [
						{
							id => "en:cocoa-butter",
							percent => 11,
							text => "beurre de cacao",
						}
					],
				},
				{
					id => "en:flavouring",
					percent_estimate => 11,
					text => "arôme",
				},
			],
		}
	],
	# Sub-ingredients that detail the parent ingredient: keep the sub-ingredients
	[
		'fr-chocolate-with-cocoa-sub-ingredients',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:chocolate",
					percent => 20,
					text => "chocolat",
					ingredients => [
						{
							id => "en:cocoa-paste",
							percent => 12,
							text => "pâte de cacao",
						},
						{
							id => "en:cocoa-butter",
							percent => 8,
							text => "beurre de cacao",
						}
					],
				},
				{
					id => "en:wheat-flour",
					percent_estimate => 80,
					text => "farine de blé",
				},
			],
		}
	],
	# No sub-ingredient for the primary ingredient of the parent (cocoa):
	# keep the palm oil sub-ingredient and the parent chocolate
	[
		'fr-chocolate-with-palm-oil-sub-ingredient-and-no-cocoa-sub-ingredient',
		{
			lc => "fr",
			ingredients => [
				{
					id => "en:chocolate",
					percent => 20,
					text => "chocolat",
					ingredients => [
						{
							id => "en:sugar",
							percent => 12,
							text => "sucre",
						},
						{
							id => "en:palm-oil",
							percent => 8,
							text => "huile de palme",
						}
					],
				},
				{
					id => "en:wheat-flour",
					percent_estimate => 80,
					text => "farine de blé",
				},
			],
		}
	],
	[
		'fr-chicken-gizzards-ingredients',
		{
			lc => "fr",
			ingredients_text => "Gésiers de poulet confits 78%, graisse de canard : 13%, sel, arômes",
		}
	],
	[
		'fr-yellow-chicken-thigh-ingredients',
		{
			lc => "fr",
			ingredients_text => "100% cuisse de poulet jaune.",
		}
	],
	[
		'fr-category-eggs-without-ingredients',
		{
			lc => "fr",
			categories_tags => ["en:eggs"],
		}
	],
	[
		'fr-category-chicken-without-ingredients',
		{
			lc => "fr",
			categories_tags => ["en:whole-chickens"],
		}
	],
	[
		'en-chocolate-ingredients',
		{
			lc => "en",
			ingredients_text => "lean cocoa, cocoa butter, cocoa powder",
		}
	],
	[
		'fr-pepites-de-chocolat-ingredients',
		{
			lc => "fr",
			ingredients_text =>
				"pépites de chocolat (sucre, pâte de cacao), pépites de chocolat noir, pépites de chocolat, chocolat au lait",
		}
	]
);

my $json = JSON->new->allow_nonref->canonical;

foreach my $test_ref (@tests) {

	my $testid = $test_ref->[0];
	my $product_ref = $test_ref->[1];

	# Run the test
	if (defined $product_ref->{ingredients_text}) {
		extract_ingredients_from_text($product_ref);
	}

	compute_forest_footprint_2026($product_ref);

	# Save the result

	if ($update_expected_results) {
		open(my $result, ">:encoding(UTF-8)", "$expected_result_dir/$testid.json")
			or die("Could not create $expected_result_dir/$testid.json: $!\n");
		print $result $json->pretty->encode($product_ref);
		close($result);
	}

	# Compare the result with the expected result

	if (open(my $expected_result, "<:encoding(UTF-8)", "$expected_result_dir/$testid.json")) {

		local $/;    #Enable 'slurp' mode
		my $expected_product_ref = $json->decode(<$expected_result>);
		is($product_ref, $expected_product_ref) or diag Dumper $product_ref;
	}
	else {
		fail("could not load $expected_result_dir/$testid.json");
		diag Dumper $product_ref;
	}
}

done_testing();
