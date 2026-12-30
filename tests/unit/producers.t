#!/usr/bin/perl -w

# HARNESS-TIMEOUT-EVENT 240

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
#use Log::Any::Adapter 'TAP', filter => "none";
use Log::Any::Adapter 'TAP';

use ProductOpener::Producers
	qw/init_columns_fields_match init_fields_columns_names_for_lang match_column_name_to_field normalize_column_name/;
use ProductOpener::Store qw/get_string_id_for_lang/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;
use ProductOpener::Display qw/$nutrient_table/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));
my $inputs_dir = "$test_dir/inputs/$test_id/";

# Initializing the column names must not change the nutrient table selected for the request
# (e.g. off_us), which is used to list the nutrients in the import menu
$nutrient_table = "off_us";
init_fields_columns_names_for_lang("it");
is($nutrient_table, "off_us", "initializing column names keeps the selected nutrient table");

# Generate the files that match potential column names from producers to OFF fields
foreach my $l (qw(en fr es de)) {
	init_fields_columns_names_for_lang($l)
	# 2023/04/24: the files are growing too much (currently 100Mb), which is too much for GitHub
	# commenting out this test
	#compare_to_expected_results(
	#	init_fields_columns_names_for_lang($l),
	#	$expected_result_dir . "/column_names_$l.json",
	#	$update_expected_results
	#);
}

my @tests = (
	["fr", "glucides", {field => "carbohydrates_100g_value_unit"}],
	["fr", "nom-produit", {field => "product_name", lc => "fr"}],
	["fr", "Nom du produit", {field => 'product_name', lc => 'fr'}],
	["fr", "marque", {field => "brands"}],
	["fr", "Liste des ingrédients", {field => 'ingredients_text', lc => 'fr'}],
	["fr", "liste-ingredients", {field => "ingredients_text", lc => "fr"}],
	["fr", "bio", {field => "labels_specific", tag => "Bio"}],

	["fr", "glucides", {field => "carbohydrates_100g_value_unit"}],
	["fr", "glucides preparé", {field => "carbohydrates_prepared_100g_value_unit"}],
	["fr", "glucides (valeur)", {field => "carbohydrates_100g_value_unit", value_unit => "value"}],
	["fr", "glucides - unité", {field => "carbohydrates_100g_value_unit", value_unit => "unit"}],
	["fr", "glucides-100g", {field => "carbohydrates_100g_value_unit"}],
	["fr", "glucides-100-gr", {field => "carbohydrates_100g_value_unit"}],
	["fr", "glucides-par-portion", {field => "carbohydrates_serving_value_unit"}],
	["fr", "glucides-prepare-par-portion", {field => "carbohydrates_prepared_serving_value_unit"}],
	["fr", "fer-mg-par-portion", {field => "iron_serving_value_unit", value_unit => 'value_in_mg'}],
	["fr", "Fer (portion) mg", {field => "iron_serving_value_unit", value_unit => 'value_in_mg'}],

	# Did not work following change to the nutrients taxonomy
	["fr", "Matières grasses / Lipides pour 100 g / 100 ml", {}],

	["en", "energy-kj_prepared", {field => "energy-kj_prepared_100g_value_unit", value_unit => 'value_in_kj'}],
	[
		"en", "energy-kcal_prepared",
		{field => "energy-kcal_prepared_100g_value_unit", value_unit => 'value_in_kcal'}
	],
	["en", "energy-kcal_prepared_value", {field => "energy-kcal_prepared_100g_value_unit", value_unit => 'value'}],

	["es", "proteinas", {field => "proteins_100g_value_unit"}],
	["es", "proteinas g", {field => "proteins_100g_value_unit", value_unit => "value_in_g"}],
	["es", "sal", {field => "salt_100g_value_unit"}],
	["es", "sal mg", {field => "salt_100g_value_unit", value_unit => "value_in_mg"}],

	["en", "image_front_url", {field => "image_front_url_en"}],
	["fr", "image_front_url", {field => "image_front_url_fr"}],
	["fr", "image_front_url_fr", {field => "image_front_url_fr"}],
	["fr", "image_front_fr_url", {field => "image_front_url_fr"}],

	["es", "Valor Energético", {field => "energy_100g_value_unit"}],
	["es", "Valor Energético KJ", {field => "energy-kj_100g_value_unit", value_unit => 'value_in_kj'}],
	["es", "Valor Energético 100 gr", {field => "energy_100g_value_unit"}],
	["es", "Valor Energético 100gr", {field => "energy_100g_value_unit"}],
	["es", "Valor Energético KJ / 100 gr", {field => "energy-kj_100g_value_unit", value_unit => 'value_in_kj'}],
	["es", "Valor Energético KJ / 100gr", {field => "energy-kj_100g_value_unit", value_unit => 'value_in_kj'}],
	[
		"es",
		"Valor Energético KJ por porción",
		{field => "energy-kj_serving_value_unit", value_unit => 'value_in_kj'}
	],

	["en", "vitamin c (µg)", {field => "vitamin-c_100g_value_unit", value_unit => "value_in_mcg"}],
	["en", "folates_ug_100g", {field => 'folates_100g_value_unit', value_unit => 'value_in_mcg'}],
	["en", "vitamin-a_iu_100g", {field => 'vitamin-a_100g_value_unit', value_unit => 'value_in_iu'}],
	["en", "soluble-fiber_g_100g", {field => 'soluble-fiber_100g_value_unit', value_unit => 'value_in_g'}],

	# English field names, in another language
	["fr", "name", {field => 'product_name', lc => 'fr'}],
	["fr", "product name", {field => 'product_name', lc => 'fr'}],
	["fr", "product name (French)", {field => 'product_name', lc => 'fr'}],
	["fr", "product name (Français)", {field => 'product_name', lc => 'fr'}],
	["fr", "product name - fr", {field => 'product_name', lc => 'fr'}],
	["fr", "nom du produit - fr", {field => 'product_name', lc => 'fr'}],
	["fr", "nom du produit - nl", {field => 'product_name', lc => 'nl'}],
	["en", "product_name_it", {field => 'product_name', lc => 'it'}],

	# nutrient in unit
	["en", "energy in kJ", {field => 'energy-kj_100g_value_unit', value_unit => 'value_in_kj'}],
	["en", "carbohydrates in mg", {field => 'carbohydrates_100g_value_unit', value_unit => 'value_in_mg'}],
	["fr", "énergie en kJ", {field => 'energy-kj_100g_value_unit', value_unit => 'value_in_kj'}],

	[
		"fr", "% Fruits et Légumes",
		{field => 'fruits-vegetables-nuts_100g_value_unit', value_unit => 'value_in_percent'}
	],
	["fr", "Fruits et Légumes", {field => 'fruits-vegetables-nuts_100g_value_unit'}],
	["fr", "Glucides (%)", {field => 'carbohydrates_100g_value_unit', value_unit => 'value_in_percent'}],
	["fr", "Fibres (en g)", {field => 'fiber_100g_value_unit', value_unit => 'value_in_g'}],
	["fr", "Fibres 100g", {field => 'fiber_100g_value_unit'}],
	["fr", "Fibres (en g) / 100g", {field => 'fiber_100g_value_unit', value_unit => 'value_in_g'}],
	["fr", "Fibres / 100g (en g)", {field => 'fiber_100g_value_unit', value_unit => 'value_in_g'}],

	["es", "azucar", {field => 'sugars_100g_value_unit'}],
	["es", "hidratos de carbono", {field => 'carbohydrates_100g_value_unit'}],
	["es", "grasas saturadas (g)", {field => 'saturated-fat_100g_value_unit', value_unit => 'value_in_g'}],
	["es", "fibra alimenticia", {field => 'fiber_100g_value_unit'}],
	["en", "energy per 100g or 100ml", {field => 'energy_100g_value_unit'}],
	["fr", "énergie (100g / 100ml)", {field => 'energy_100g_value_unit'}],

	["fr", "Fibres (g) pour 100 g / 100 ml", {field => 'fiber_100g_value_unit', value_unit => 'value_in_g'}],

	# per 100 ml
	["en", "fat per 100ml", {field => 'fat_100ml_value_unit'}],
	["en", "Fat (g) per 100 ml", {field => 'fat_100ml_value_unit', value_unit => 'value_in_g'}],
	["en", "fat_100ml_unit", {field => 'fat_100ml_value_unit', value_unit => 'unit'}],
	["en", "energy-kcal_100ml", {field => 'energy-kcal_100ml_value_unit', value_unit => 'value_in_kcal'}],
	["en", "sugars prepared per 100 ml", {field => 'sugars_prepared_100ml_value_unit'}],
	["fr", "Fibres (en g) pour 100 ml", {field => 'fiber_100ml_value_unit', value_unit => 'value_in_g'}],
	["es", "Azúcares por 100 ml", {field => 'sugars_100ml_value_unit'}],
	["de", "Fett für 100 ml", {field => 'fat_100ml_value_unit'}],

	["es", "Energía", {field => 'energy_100g_value_unit'}],
	["es", "Energía (kJ) ", {field => 'energy-kj_100g_value_unit', value_unit => 'value_in_kj'}],
	["es", "Energía / 100 g", {field => 'energy_100g_value_unit'}],
	["es", "Energía por 100g", {field => 'energy_100g_value_unit'}],
	["es", "Energía por 100 g", {field => 'energy_100g_value_unit'}],
	["es", "Energía (kJ) por 100 g", {field => 'energy-kj_100g_value_unit', value_unit => 'value_in_kj'}],

	["es", "Energía (kJ) por 100 g / 100 ml", {field => 'energy-kj_100g_value_unit', value_unit => 'value_in_kj'}],
	["es", "Azúcares por 100 g / 100 ml", {field => 'sugars_100g_value_unit'}],
	["es", "Energía (kJ) por 100 g / 100 ml", {field => 'energy-kj_100g_value_unit', value_unit => 'value_in_kj'}],
	["es", "Grasas saturadas preparado por 100 g / 100 ml", {field => 'saturated-fat_prepared_100g_value_unit'}],

);

foreach my $test_ref (@tests) {

	my $fieldid = get_string_id_for_lang("no_language", normalize_column_name($test_ref->[1]));
	my $result_ref = match_column_name_to_field($test_ref->[0], $fieldid);
	is($result_ref, $test_ref->[2])
		or diag Dumper {test => $test_ref, fieldid => $fieldid, result => $result_ref};

}

# Guess the unit of columns per 100 ml that have only numbers
my $columns_fields_ref = init_columns_fields_match(["Fat per 100 ml", "Sodium per 100 ml"], [["3.5", "120.5"]]);
is($columns_fields_ref->{"Fat per 100 ml"}{value_unit}, "value_in_g", "fat per 100 ml: guessed in g");
is($columns_fields_ref->{"Sodium per 100 ml"}{value_unit}, "value_in_mg", "sodium per 100 ml: guessed in mg");

done_testing();
