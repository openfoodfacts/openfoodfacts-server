#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';
use Log::Any::Adapter 'TAP', filter => "none";

use ProductOpener::Tags qw/:all/;
use ProductOpener::Ingredients qw/estimate_ingredients_percent_service parse_ingredients_text_service/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

my @tests = (

	['sugar', {lc => "en", ingredients_text => "sugar"},],

	['sugar-milk', {lc => "en", ingredients_text => "sugar, milk"},],

	['sugar-milk-water', {lc => "en", ingredients_text => "sugar, milk, water"},],

	['sugar-90-percent-milk', {lc => "en", ingredients_text => "sugar 90%, milk"},],

	['sugar-milk-10-percent', {lc => "en", ingredients_text => "sugar, milk 10%"},],

	['sugar-milk-10-percent-water', {lc => "en", ingredients_text => "sugar, milk 10%, water"},],

	['sugar-water-milk-10-percent', {lc => "en", ingredients_text => "sugar, water, milk 10%"},],

	# Ingredients with sub-ingredients

	['chocolate-1-sub-ingredient', {lc => "en", ingredients_text => "chocolate (cocoa)"},],

	['chocolate-2-sub-ingredients', {lc => "en", ingredients_text => "chocolate (cocoa, sugar), milk"},],

	[
		'chocolate-sub-sub-ingredients',
		{lc => "en", ingredients_text => "chocolate (cocoa [cocoa paste 70%, cocoa butter], sugar)"},
	],

	# Make sure we can handle impossible values gracefully

	# This ingredient string caused an infinite loop:
	#  "farine (12%), chocolat (beurre de cacao (15%), sucre [10%], protéines de lait, oeuf 1%) - émulsifiants : E463, E432 et E472 - correcteurs d'acidité : E322/E333 E474-E475, acidifiant (acide citrique, acide phosphorique) - sel"

	[
		'impossible-values-infinte-loop-bug',
		{lc => "fr", ingredients_text => "beurre de cacao (15%), sucre [10%], protéines de lait, oeuf 1%"},
	],

	[
		'impossible-values-sub-ingredients',
		{
			lc => "fr",
			ingredients_text =>
				"farine (12%), chocolat (beurre de cacao (15%), sucre [10%], protéines de lait, oeuf 1%)"
		},
	],

	['flour-chocolate-egg', {lc => "en", ingredients_text => "Flour, chocolate (cocoa, sugar, soy lecithin), egg"},],

	# For lists like  "Beans (52%), Tomatoes (33%), Water, Sugar, Cornflour, Salt, Spirit Vinegar"
	# we can set a maximum on Sugar, Cornflour etc. that takes into account that all ingredients
	# that appear before will have an higher quantity.
	# e.g. the percent max of Water to be set to 100 - 52 -33 = 15%
	# the max of sugar to be set to 15 / 2 = 7.5 %
	# the max of cornflour to be set to 15 / 3 etc.

	[
		'propagate-max-percent',
		{
			lc => "en",
			ingredients_text => "Beans (52%), Tomatoes (33%), Water, Sugar, Cornflour, Salt, Spirit Vinegar"
		},
	],

	['minimum-percent', {lc => "es", ingredients_text => "Leche. Cacao: 27% mínimo"},],

	# GMO threshold, not a percent of the ingredient
	[
		'fr-gmo-threshold-not-a-percent',
		{
			lc => "fr",
			ingredients_text =>
				"Jambon de porc issu d'animaux nourris sans OGM (< 0,9%), sel, dextrose, arômes naturels, conservateur : nitrite de sodium"
		},
	],
	[
		'fr-gmo-threshold-html-entity',
		{lc => "fr", ingredients_text => "Jambon de porc nourri sans OGM (&lt; 0.9 %), sel"},
	],
	['fr-gmo-threshold-no-space', {lc => "fr", ingredients_text => "Jambon de porc nourri sans OGM (<0,9%), sel"},],
	[
		'fr-gmo-threshold-followed-by-percent',
		{lc => "fr", ingredients_text => "Jambon de porc issu d'animaux nourris sans OGM (< 0,9%) 98%, sel 2%"},
	],

	# processing after a synonym in parenthesis: the percent applies once, to the roasted peanuts
	[
		'fr-peanuts-synonym-roasted-percent',
		{
			lc => "fr",
			ingredients_text => "CACAHUÈTES (ARACHIDES) GRILLÉES (91%), SUCRE, HUILE DE COLZA, HUILE DE COTON, SEL."
		},
	],

	# missing separators between ingredients with percents
	[
		'fr-missing-separators-between-percents',
		{
			lc => "fr",
			ingredients_text =>
				"carotte 23,4% oignon 9,9%, chou-fleur 9,9%, poireau 8,4% courgette 8,4%, eau, huile de tournesol, sel"
		},
	],
	# not split: the words after the percent are a content of the ingredient (cocoa of chocolate, fat of milk)
	['fr-no-split-cocoa-content-of-chocolate', {lc => "fr", ingredients_text => "chocolat noir 70% cacao 20%, sucre"},],
	[
		'fr-no-split-fat-content-of-milk',
		{lc => "fr", ingredients_text => "lait entier 3,5% matière grasse 90%, sucre"},
	],
	# split: cocoa is an ingredient after milk fat
	[
		'fr-split-cocoa-after-milk-fat',
		{lc => "fr", ingredients_text => "sucre, LAIT anhydre 21,8% cacao 10,9%, émulsifiant"},
	],
	# &amp; entity (no Ciqual / Ecobalyse data in this test)
	['en-amp-entity', {lc => "en", ingredients_text => "Tomatoes, salt &amp; pepper, sugar"},],
	# not split: "à 1,4% de matière grasse" is not an ingredient, "32,1%" is before the ingredient
	[
		'fr-no-split-between-percents',
		{
			lc => "fr",
			ingredients_text =>
				"lait partiellement écrémé à 1,4% de matière grasse 90%, sucre, FARINE DE BLÉ, 32,1% BEURRE 5,6% GRAINES DE SÉSAME"
		},
	],

	# All ingredients have % specified, but the total is not 100%
	# We now scale them to 100%.
	# Note: currently the min part is ignored, we set percent instead of percent_min
	[
		'scale-percents-when-sum-greater-than-100',
		{lc => "es", ingredients_text => "Leche min 12.2%, Cacao: min 7%, Avellanas (mínimo 0,8%)"},
	],

	# bug #3762 "min" in "cumin"
	# bug #3762 "min" in "cumin"
	[
		'min-in-cumin-bug',
		{
			lc => "fr",
			ingredients_text => "sel (min 20%), poivre (min. 10%), piment (min : 5%), cumin 0,4%, ail : 0.1%"
		},
	],

	# Minimum and maximum percent words in German, Italian, Portuguese and Dutch
	[
		'de-minimum-maximum-percent',
		{
			lc => "de",
			ingredients_text =>
				"Zucker, Kakaomasse mind. 30 %, Haselnüsse mindestens 12%, Milchpulver 10 % mindestens, Salz max. 1%, Vanille höchstens 0,5 %"
		},
	],
	[
		'it-minimum-maximum-percent',
		{
			lc => "it",
			ingredients_text =>
				"pomodoro min. 60%, cacao min 20%, nocciole minimo 10%, latte 5% minimo, sale max 1%, zucchero massimo 0,5%"
		},
	],
	[
		'pt-minimum-maximum-percent',
		{
			lc => "pt",
			ingredients_text =>
				"cacau mínimo 70%, açúcar, avelãs mín. 10%, leite no mínimo 5%, sal máx. 1%, baunilha máximo 0,5%"
		},
	],
	[
		'nl-minimum-maximum-percent',
		{
			lc => "nl",
			ingredients_text =>
				"cacao min 60%, suiker, hazelnoten minimaal 10%, melkpoeder ten minste 5%, zout max. 1%, vanille maximaal 0,5%"
		},
	],

	[
		'hu-minimum-maximum-percent',
		{
			lc => "hu",
			ingredients_text =>
				"kakaómassza min. 50%, cukor, mogyoró legalább 10%, tejpor 5% minimum, só max. 1%, vanília legfeljebb 0,5%"
		},
	],
	[
		'ro-minimum-maximum-percent',
		{
			lc => "ro",
			ingredients_text =>
				"cacao min. 50%, zahăr, alune minim 10%, lapte praf 5% minim, sare max. 1%, vanilie maxim 0,5%"
		},
	],
	[
		'sr-minimum-maximum-percent',
		{
			lc => "sr",
			ingredients_text =>
				"kikiriki pasta min. 90%, ugljen-dioksid (min 2 g/l), šećer najmanje 3%, so (max. 1.5%), ulje najviše 2%, aroma maksimum 0,5%"
		},
	],
	[
		'hr-minimum-maximum-percent',
		{
			lc => "hr",
			ingredients_text => "lješnjaci najmanje 13%, šećer, voda najviše 16%, sol maksimum 1%"
		},
	],

	# Relative percent

	[
		'relative-percent',
		{lc => "en", ingredients_text => "fruits 50% (apple 40%, pear 30%, cranberry, lemon), sugar"},
	],

	# Absolute percent

	[
		'absolute-percent',
		{lc => "en", ingredients_text => "fruits 50% (apple 20%, pear 15%, cranberry, lemon), sugar"},
	],

	# Relative percent with no indicated percent on the parent ingredient, but with a percent min = percent max on the parent ingredient
	[
		'relative-percent-with-no-percent-on-parent',
		{lc => "en", ingredients_text => "water (60%), fruit concentrate (apple 40%, mango 30%, citrus)"},
	],

	# Relative percent with a different percent min and percent max on the parent ingredient
	[
		'relative-percent-with-different-percent-min-and-percent-max-on-parent',
		{lc => "en", ingredients_text => "water (60%), fruit concentrate (apple 40%, mango 30%, citrus), sugar"},
	],

	# Missing % that is not the first or the last
	[
		'missing-percent-not-first-or-last',
		{lc => "fr", ingredients_text => "Jus de pomme (57,3%), jus de carotte, jus de gingembre (2,5%)."},
	],

	# Where flavourings or other ingredients with a maximum percentage are not the first ingredient then
	# use their maximum percentage
	['ingredient-with-max-percent', {lc => "en", ingredients_text => "milk, flavouring"},],

	# Can get percent_max from parent ingredient
	[
		'ingredient-with-max-percent-from-parent-ingredient',
		{lc => "en", ingredients_text => "milk, natural flavouring"},
	],

	# Where flavourings are the first ingredient then ignore maximum percentages
	[
		'ingredient-with-max-percent-is-first-ingredient',
		{lc => "en", ingredients_text => "flavouring, lemon flavouring"},
	],

	# Where maximum would prevent ingredients from adding up to 100% then ignore it
	[
		'ingredient-with-max-percent-but-sum-less-than-100-percent',
		{lc => "en", ingredients_text => "milk 80%, flavouring"},
	],

	# Where maximum is lower than later ingredients then ignore it
	[
		'ingredient-with-max-percent-but-lower-than-later-ingredients',
		{lc => "en", ingredients_text => "milk, flavouring, sugar 10%"},
	],

	# Where two ingredients have a maximum then apply it
	['2-ingredients-with-max-percent', {lc => "en", ingredients_text => "milk, lemon flavouring, orange flavouring"},],

	# Ingredients indicated in grams, with a sum different than 100 (here 200)
	# The percents need to be scaled to take into account the actual sum
	# This works only if we have actual percent values for all ingredients
	[
		'ingredients-in-grams-with-sum-greater-than-100',
		{lc => "en", ingredients_text => "milk (160g), sugar (30g), lemon flavouring (10g)"},
	],
	# smaller sum than 100, sub ingredients, ingredients not in quantity order (as in a recipe)
	[
		'ingredients-in-grams-with-sum-lesser-than-100-not-in-quantity-order',
		{lc => "en", ingredients_text => "milk (10g), fruits 30g (apples, pears), lemon flavouring (10g)"},
	],
	# This test currently does not give very good results, as we have one ingredient without quantity,
	# so we can't do much about it
	[
		'ingredients-in-grams-with-1-ingredient-missing-a-quantity',
		{lc => "en", ingredients_text => "milk (160g), sugar (30g), lemon flavouring"},
	],

	# Trigger illegal division by zero - https://github.com/openfoodfacts/openfoodfacts-server/issues/8782
	[
		'illegal-division-by-zero-bug-0-percent',
		{
			lc => "fr",
			ingredients_text => 'légumes 0% (épices et aromates (contient oignon et safran &lt;0.1%), sel)',
		},
	],

	# Ingredients in other quantities than grams
	[
		'ingredients-in-different-quantities',
		{
			lc => 'en',
			ingredients_text => "lemon 1 KG, orange juice 10cl, sugar 5g, salt 0.5mg, apple juice 1L, ice cream 100ml",
		}
	],
	# parse texts like: "Tomato (160g of tomato per 100g of final product)"
	[
		'specific-ingredients-en',
		{
			lc => "en",
			ingredients_text => "water. Total Milk Content 73%."
		},
	],
	[
		'specific-ingredients-da',
		{
			lc => "da",
			ingredients_text =>
				"40% solbær, sukker, vand, geleringsmiddel (E440), konserveringsmiddel (E202). Fremstillet af 40 g frugt pr. 100 g."
		},
	],
	[
		'specific-ingredients-es',
		{
			lc => "es",
			ingredients_text =>
				"Tomate* (160g de tomate por cada 100g de producto final), melocotón, azúcar moreno de caña integral, zumo de limon. Elabora con 59 g de fruta por 100 g. Contenido total de azúcares 60 g por 100g. 160g de tomate por cada 100g de producto final."
		},
	],
	[
		'specific-ingredients-hr',
		{
			lc => "hr",
			ingredients_text =>
				"Šećer, suha smokva (46%) (sumporni dioksid), voda, regulator kiselosti: limunska kiselina, zgušnjivač: voćni pektin. Proizvedeno od 80g voća na 100g gotovog proizvoda. Ukupni šećeri 65g na 100g proizvoda. Ukupni šećeri: 60g na 100g gotovog proizvoda. Proizvedeno od 42 g voća na 100 g gotovog proizvoda."
		},
	],
	[
		'specific-ingredients-nl',
		{
			lc => "nl",
			ingredients_text =>
				"perziken (50%), suiker, geleermiddel (citruspectine), citroensap uit concentraat, conserveermiddel (kaliumsorbaat),antioxidant (ascorbinezuur), zoetstof (steviolglycosiden). Bereid met 50g vruchten per 100g."
		},
	],
	[
		'specific-ingredients-sv',
		{
			lc => "sv",
			ingredients_text =>
				"Lingon 50%*, socker*, vatten, förtjockningsmedel (pektin), surhetsreglerande medel (citronsyra). *KRAV-certifierad ekologisk ingrediens. Fruktmängd: 50g per 100g. Total mängd socker är 35 g per 100 g sylt. Fruktmängd: 52g per 100 g sylt. Bärmängd: 40 g bär per 100g. Total mängd socker: 45g per 100g sylt. Total mängd socker 44 g, varav tillsatt socker 41g per 100g sylt."
		},
	],
	[
		'specific-ingredients-sv-2',
		{
			lc => "sv",
			ingredients_text =>
				"Hjortron* (Sverige), rörsocker*, vatten och pektin. Fruktmängd 55g hjortron per 100g. *= KRAV-Ekologisk."
		},
	],
	[
		'percentage-range',
		{
			lc => "fr",
			ingredients_text =>
				"Lait entier pasteurisé équitable (73,4-74,3%), sucre de canne (9 - 10%), crème (5.1-5.5%), amidon de mais 4-5%, café lyophilisé."
		},
	],
	[
		'percentage-range-negative-pl',
		{
			lc => "pl",
			ingredients_text =>
				"84% jabłka, 10% przecier z mango, 3% zagęszczony sok jabłkowy, 1,5% zagęszczony sok z marakuji, zagęszczony sok z aceroli."
		},
	],
	# max sugar and salt from nutrition facts
	[
		'max-sugar-salt-nutrition-facts',
		{
			lc => "en",
			ingredients_text => "water, sugar, salt",
			nutrition_data_per => "100g",
			nutrition => {
				input_sets => [
					{
						nutrients => {
							sugars => {unit => "g", value => 10},
							salt => {unit => "g", value => 5},
						},
						source => "nutrition-facts",
						per => "100g",
						preparation => "as_sold"
					}
				],
				aggregated_set => {
					nutrients => {
						sugars => {value => 10},
						salt => {value => 5},
					}
				}
			},
		},
	],

	# Products with valid specified percents that were wrongly flagged with ingredients_percent_analysis = -1
	# (the min / max computation did not converge and bailed out after too many loops,
	# as sub-ingredients lists are re-initialized at each loop, and the same changes were then made again)
	# The optional 3rd element is the expected value of ingredients_percent_analysis

	# The percent_max from the taxonomy deleted the percent_max computed in the previous loop
	[
		'fr-sub-ingredients-percent-max-reset',
		{
			lc => "fr",
			ingredients_text =>
				"Lait d'amande* (eau, amandes* 2,8%), sucre de canne non raffiné, amidon de riz*, sel marin."
		},
		1
	],

	# All sub-ingredients have a specified percent, with a sum equal to the parent percent:
	# floating point errors lowered the percent_max of sub-ingredients again at each loop
	[
		'fr-sub-ingredients-all-percents-sum-equal-to-parent',
		{
			lc => "fr",
			ingredients_text =>
				"Céréales 98,5 % (farine complète de blé 66,2 %, farine de seigle 12,1 %, farine de blé 10,1 %, farine de riz 3,2 %, farine de blé malté 2,1 %, farine de sarrasin 1,6 %, farine d'orge 1,6 %, semoule de blé 1,6 %), sucre, lactosérum en poudre (de lait), sel, huile de palme, germes de blé."
		},
		1
	],

	# Sub-ingredients with specified percents that are not in decreasing order (allowed for ingredients under 2%)
	[
		'en-sub-ingredients-percents-not-in-decreasing-order',
		{lc => "en", ingredients_text => "water, rice 30%, fruits 0.1% (e164 0.5%, natural flavouring 10%)"}, 1
	],

	# The percent_max of flavourings from the taxonomy (5%) also applies to sub-ingredients
	# of a parent ingredient without a specified percent
	[
		'fr-flavouring-sub-ingredient-percent-max',
		{
			lc => "fr",
			ingredients_text => "preparation pour dessert (lait entier en poudre, arômes naturels, sucre), eau"
		},
		1
	],

	# Impossible values: the first 3 ingredients must each be at least 53%
	['fr-impossible-minimum-percent', {lc => "fr", ingredients_text => "Sucre, farine, beurre, lait 53%"}, -1],
);

foreach my $test_ref (@tests) {

	my $testid = $test_ref->[0];
	my $product_ref = $test_ref->[1];

	parse_ingredients_text_service($product_ref, {}, {});
	estimate_ingredients_percent_service($product_ref, {}, {});

	if (defined $test_ref->[2]) {
		is($product_ref->{ingredients_percent_analysis}, $test_ref->[2], "$testid - ingredients_percent_analysis");
	}

	compare_to_expected_results(
		$product_ref->{ingredients},
		"$expected_result_dir/$testid.json",
		$update_expected_results
	);
}

done_testing();
