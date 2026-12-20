#!/usr/bin/perl -w

use Test2::V0;
use JSON;

use ProductOpener::PerlStandards;
use ProductOpener::Test qw/init_expected_results compare_to_expected_results/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::Config qw/:all/;
use ProductOpener::EnvironmentalImpact qw/get_ecobalyse_packaging_entry/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

# Load taxonomies so that is_a() and get_taxonomy_tag_depth() work
ProductOpener::Tags::init_taxonomies(0);

# Each test case: [ $testid, $product_json ]
# The product JSON contains categories_tags, packagings (with material/shape), and product_quantity.
# After matching, the result is stored in $product_ref->{environmental_impact}{ecobalyse_input}{packaging}
# and the whole product_ref is compared against the expected JSON file.

my @tests = (

	# Glass bottle for olive oil: must select the glass bottle entry (exact category match)
	[
		'pkg_olive_oil_glass',
		'{
			"categories_tags": ["en:olive-oils", "en:plant-based-foods"],
			"packagings": [
				{"material": "en:glass", "shape": "en:bottle", "quantity_per_unit": 750}
			],
			"product_quantity": 750
		}'
	],

	# Plastic bottle for olive oil: material match (100) beats glass, so the plastic bottle entry is selected
	[
		'pkg_olive_oil_plastic',
		'{
			"categories_tags": ["en:olive-oils"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bottle", "quantity_per_unit": 1000}
			],
			"product_quantity": 1000
		}'
	],

	# Olive oil with no packaging data
	[
		'pkg_olive_oil_no_packaging',
		'{
			"categories_tags": ["en:olive-oils"],
			"product_quantity": 750
		}'
	],

	# Sardines in a glass jar: Ecobalyse only has sardines in metal box for the exact category,
	# so the category-less glass jar proxy must be selected (material+shape match beats exact-category metal box).
	[
		'pkg_sardines_glass_jar',
		'{
			"categories_tags": ["en:sardines"],
			"packagings": [
				{"material": "en:glass", "shape": "en:jar", "quantity_per_unit": 115}
			],
			"product_quantity": 115
		}'
	],

	# Biscuits in a plastic bag: exact category match for the plastic bag entry
	[
		'pkg_biscuits_bag',
		'{
			"categories_tags": ["en:biscuits"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bag", "quantity_per_unit": 250}
			],
			"product_quantity": 250
		}'
	],

	# Material is_a (child): green glass is a child of glass, so it matches the glass entry (score 80)
	[
		'pkg_material_is_a_glass',
		'{
			"categories_tags": ["en:olive-oils"],
			"packagings": [
				{"material": "en:green-glass", "shape": "en:bottle", "quantity_per_unit": 750}
			],
			"product_quantity": 750
		}'
	],

	# Material is_a (parent): PP 5 is a child of plastic, so it matches the plastic entry (score 80)
	[
		'pkg_material_is_a_pp',
		'{
			"categories_tags": ["en:olive-oils"],
			"packagings": [
				{"material": "en:pp-5-polypropylene", "shape": "en:bottle", "quantity_per_unit": 1000}
			],
			"product_quantity": 1000
		}'
	],

	# Two packaging components (plastic bag + glass bottle): the component with the higher ECS wins on the tiebreaker
	[
		'pkg_two_components',
		'{
			"categories_tags": ["en:biscuits", "en:olive-oils"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bag", "quantity_per_unit": 250},
				{"material": "en:glass", "shape": "en:bottle", "quantity_per_unit": 750}
			],
			"product_quantity": 750
		}'
	],

	# 1 L soy drink in a brick with a plastic cap (real categories_tags of a product):
	# must not select a large plastic bottle entry because of the plastic cap
	[
		'pkg_soy_drink_brick_with_cap',
		'{
			"categories_tags": ["en:beverages-and-beverages-preparations", "en:plant-based-foods-and-beverages",
				"en:beverages", "en:plant-based-foods", "en:legumes-and-their-products", "en:dairy-substitutes",
				"en:milk-substitutes", "en:plant-based-beverages", "en:plant-based-milk-alternatives",
				"en:legume-based-drinks", "en:soy-based-drinks"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bottle-cap"},
				{"material": "en:tetra-pak", "shape": "en:brick"}
			],
			"product_quantity": 1000
		}'
	],

	# Sliced chicken in a plastic film: the film shape must match a plastic film entry
	[
		'pkg_chicken_slices_film',
		'{
			"categories_tags": ["en:meats-and-their-products", "en:prepared-meats", "en:cooked-charcuterie",
				"en:chicken-and-its-products", "en:prepared-poultry-meats", "en:poultry-hams",
				"en:prepared-chicken-meats", "en:cooked-chicken-breast-slices"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:film"}
			],
			"product_quantity": 130
		}'
	],

	# Muesli in a plastic bag (real categories_tags of a product):
	# must not select the Ecobalyse entry for baby biscuits and cereals
	[
		'pkg_muesli_bag',
		'{
			"categories_tags": ["en:plant-based-foods-and-beverages", "en:plant-based-foods", "en:breakfasts",
				"en:cereals-and-potatoes", "en:cereals-and-their-products", "en:breakfast-cereals",
				"en:cereals-with-fruits", "en:mueslis", "en:mueslis-with-fruits"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bag"}
			],
			"product_quantity": 375
		}'
	],

	# Only a plastic cap is known: minor parts (caps, lids...) are not used to match materials,
	# so no plastic entry is selected through the cap
	[
		'pkg_only_cap',
		'{
			"categories_tags": ["en:beverages", "en:plant-based-beverages"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bottle-cap"}
			],
			"product_quantity": 1000
		}'
	],

	# Fruit compote in a 90 g plastic pouch with a cap (real categories_tags of a product):
	# the pouch shape has no Ecobalyse entry, so all plastic entries match on the material,
	# and the one with the closest quantity is selected (not the one with the highest ECS)
	[
		'pkg_compote_pouch_with_cap',
		'{
			"categories_tags": ["en:plant-based-foods-and-beverages", "en:plant-based-foods",
				"en:fruits-and-vegetables-based-foods", "en:desserts", "en:fruits-based-foods",
				"en:compotes", "en:apple-compotes", "en:compotes-in-pouches"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:pouch-flask"},
				{"material": "en:plastic", "shape": "en:bottle-cap"}
			],
			"product_quantity": 90
		}'
	],

	# Olive oil with no packaging data, 1 L: the olive oil entry with the closest quantity is selected
	[
		'pkg_olive_oil_no_packaging_1l',
		'{
			"categories_tags": ["en:olive-oils"],
			"product_quantity": 1000
		}'
	],

	# Product with no packaging components and no categories
	[
		'pkg_no_packaging',
		'{
			"packagings": [],
			"product_quantity": 250
		}'
	],
	# Product with no packaging components but with a category: can select the category entry for biscuits
	[
		'pkg_no_packaging_with_category_biscuits',
		'{
			"categories_tags": ["en:biscuits"],
			"packagings": [],
			"product_quantity": 250
		}'
	],

	# Muesli in a plastic bag, with the real categories_tags (including all parents):
	# Ecobalyse has a plastic bag entry for en:mueslis and another one for the broader en:cereals-and-their-products,
	# the most specific category (en:mueslis) must win
	[
		'pkg_mueslis_bag_real_categories',
		'{
			"categories_tags": ["en:plant-based-foods-and-beverages", "en:plant-based-foods", "en:breakfasts",
				"en:cereals-and-potatoes", "en:cereals-and-their-products", "en:breakfast-cereals", "en:mueslis"],
			"packagings": [
				{"material": "en:plastic", "shape": "en:bag", "quantity_per_unit": 500}
			],
			"product_quantity": 500
		}'
	],

	# Same muesli without packaging data: only the category specificity decides, en:mueslis must win
	[
		'pkg_mueslis_no_packaging_real_categories',
		'{
			"categories_tags": ["en:plant-based-foods-and-beverages", "en:plant-based-foods", "en:breakfasts",
				"en:cereals-and-potatoes", "en:cereals-and-their-products", "en:breakfast-cereals", "en:mueslis"],
			"packagings": [],
			"product_quantity": 500
		}'
	],
);

my $json = JSON->new->allow_nonref->canonical;

for my $test_ref (@tests) {
	my ($testid, $product_json) = @$test_ref;
	my $product_ref = $json->decode($product_json);

	my $entry = get_ecobalyse_packaging_entry($product_ref);

	if (defined $entry) {
		$product_ref->{environmental_impact}{ecobalyse_input}{packaging} = {
			id => $entry->{id},
			name => $entry->{activityName},
			name_fr => $entry->{displayName},
			ecs => $entry->{ecs},
			category => $entry->{categories_tagid},
		};
	}

	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json", $update_expected_results);
}

done_testing();
