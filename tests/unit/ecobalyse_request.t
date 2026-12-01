#!/usr/bin/perl -w

# Tests for the request sent to the Ecobalyse food2 API

use Test2::V0;
use JSON;

use ProductOpener::PerlStandards;
use ProductOpener::Config qw/%options/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::EnvironmentalImpact
	qw/estimate_environmental_impact_service get_ecobalyse_country_code get_ecobalyse_assembly_country/;

ProductOpener::Tags::init_taxonomies(0);

my $mock_calls = 0;
my $ecobalyse_mock = mock 'ProductOpener::EnvironmentalImpact' => (
	override => [
		'call_ecobalyse' => sub {
			++$mock_calls;
			return (encode_json({score => {ecs => 330, complements => -30}}), 1, 200);
		}
	]
);

my $rice_id = "cce078cf-3d3e-4153-a0a1-35555b2da639";    # kg
my $water_id = "36b3ffec-51e7-4e26-b1b5-7d52554e0aa6";    # kg
my $wine_id = "6621c18e-85de-4683-82be-7b236e68bc48";    # L (ecobalyse_unit property in the ingredients taxonomy)
my $cooking_id = "e297d2a0-1945-4f48-838f-fbbb4a6cde72";

# Refrigerated cooked meal of 300 g, with ingredients quantities estimated by the recipe estimator:
# 110 g of ingredients for 100 g of product, as some water evaporates during cooking
my $product_ref = {
	categories_tags => ["en:meals"],
	storage_conditions => "en:refrigerated",
	product_quantity => 300,
	product_quantity_unit => "g",
	ingredients => [
		{id => "en:rice", text => "riz", quantity_estimate => 50, percent_estimate => 45, ecobalyse_id => $rice_id},
		{
			id => "en:red-beans",
			text => "haricots rouges",
			ingredients => [
				{
					id => "en:water",
					text => "eau",
					quantity_estimate => 20,
					percent_estimate => 20,
					ecobalyse_id => $water_id
				}
			]
		},
		{id => "en:water", text => "eau", quantity_estimate => 30, percent_estimate => 27, ecobalyse_id => $water_id},
		{
			id => "en:red-wine",
			text => "vin rouge",
			quantity_estimate => 10,
			percent_estimate => 8,
			ecobalyse_id => $wine_id,
			ecobalyse_unit => "L"
		},
	],
};

estimate_environmental_impact_service($product_ref, {}, []);
is($mock_calls, 1, "API called");

my $data_ref = $product_ref->{environmental_impact}{ecobalyse_request}{data};
my $input_ref = $product_ref->{environmental_impact}{ecobalyse_input};

is(
	$data_ref->{components},
	[
		{
			quantity => 1,
			name => "riz",
			elements => [{amount => 0.15, material => {id => $rice_id}, transforms => [$cooking_id]}]
		},
		# water from the main recipe and from the beans sub-recipe is merged
		{
			quantity => 1,
			name => "eau",
			elements => [{amount => 0.15, material => {id => $water_id}, transforms => [$cooking_id]}]
		},
		# red wine is in L in Ecobalyse: no transformation (they are in kg)
		{
			quantity => 1,
			name => "vin rouge",
			elements => [{amount => 0.03, material => {id => $wine_id}, transforms => []}]
		},
	],
	"one component per ingredient, with quantities before cooking"
);
is($input_ref->{ingredients_total_mass}, 330, "total mass of ingredients before cooking");

# Refrigerated product: fresh product distribution, refrigeration by the consumer, cooled transport
is($data_ref->{distribution}, "be66b80b-1500-4e3b-bfd2-87a89ff54031", "fresh product distribution");
is($data_ref->{consumptions}, ["b4642cec-b72e-4116-81c5-5dbfccb46055"], "refrigeration");
ok($data_ref->{transportOptions}{cooling}, "cooled transport");
is($input_ref->{distribution}, "fresh", "distribution in the input");
is($input_ref->{preparation}, ["refrigeration"], "preparation in the input");

is($product_ref->{environmental_impact}{ecs_per_product}, 330, "environmental cost for the product");
is($product_ref->{environmental_impact}{ecs_per_100g_or_100ml}, 110, "environmental cost for 100 g");

# Ambient product: dry product distribution, no consumption, no cooled transport
$product_ref->{storage_conditions} = "en:ambient";
estimate_environmental_impact_service($product_ref, {}, []);
$data_ref = $product_ref->{environmental_impact}{ecobalyse_request}{data};
is($data_ref->{distribution}, "29118025-efa0-47bb-94e2-f5ccba31a903", "dry product distribution");
is($data_ref->{consumptions}, [], "no consumption");
ok(!$data_ref->{transportOptions}{cooling}, "no cooled transport");

is($product_ref->{environmental_impact}{ecobalyse_input}{assumptions},
	undef, "no assumption when the storage conditions are known");

# Unknown storage conditions: we assume ambient storage, and we record this assumption
delete $product_ref->{storage_conditions};
estimate_environmental_impact_service($product_ref, {}, []);
is($product_ref->{environmental_impact}{ecobalyse_input}{distribution}, "ambient", "ambient storage by default");
is($product_ref->{environmental_impact}{ecobalyse_input}{assumptions},
	["ambient-storage"], "assumption recorded for the ambient storage");
ok((grep {$_ eq "en:ecobalyse-assumption-ambient-storage"} @{$product_ref->{misc_tags}}),
	"misc tag for the ambient storage assumption");
$product_ref->{storage_conditions} = "en:ambient";

# Ingredients of less than 0.5 mg would be sent with an amount of 0, which Ecobalyse rejects: they are skipped
push @{$product_ref->{ingredients}},
	{
	id => "en:basmati-rice",
	text => "riz basmati",
	quantity_estimate => 0.0001,
	percent_estimate => 0.0001,
	ecobalyse_id => $rice_id
	};
estimate_environmental_impact_service($product_ref, {}, []);
$data_ref = $product_ref->{environmental_impact}{ecobalyse_request}{data};
$input_ref = $product_ref->{environmental_impact}{ecobalyse_input};
is([map {$_->{name}} @{$data_ref->{components}}], ["riz", "eau", "vin rouge"], "tiny ingredient not sent");
is([map {$_->{name}} @{$input_ref->{ingredients}}], ["riz", "eau", "vin rouge"], "tiny ingredient not in the input");
is($input_ref->{ingredients_total_mass}, 330, "total mass of the ingredients sent");

# Countries (assembly, transformations and ingredients origins)

# OFF countries are mapped to the countries and regions of the Ecobalyse food2 API (ecobalyse_country:en property)
is(get_ecobalyse_country_code("en:france"), "FR", "France");
is(get_ecobalyse_country_code("en:italy"), "IT", "Italy");
is(get_ecobalyse_country_code("en:germany"), "REO", "Germany is in Western Europe");
is(get_ecobalyse_country_code("en:poland"), "REE", "Poland is in Eastern Europe");
is(get_ecobalyse_country_code("en:tunisia"), "RMA", "Tunisia is in the Maghreb");
is(get_ecobalyse_country_code("en:reunion"), "ROF", "Réunion is in French overseas");
is(get_ecobalyse_country_code("en:world"), undef, "no Ecobalyse code for the world");

# Sources of the assembly country, in order: packager codes, manufacturing places, "made in" labels
my @assembly_country_tests = (
	[
		"EC packager code",
		{emb_codes_tags => ["fr-56-081-ec"], manufacturing_places_tags => ["italie"], lc => "fr"},
		{ecobalyse_country => "FR", countries => ["en:france"], source => "emb_codes"}
	],
	[
		"French EMB code",
		{emb_codes_tags => ["emb-62863c"]},
		{ecobalyse_country => "FR", countries => ["en:france"], source => "emb_codes"}
	],
	[
		"German packager code: Western Europe",
		{emb_codes_tags => ["de-rp-25-ec"]},
		{ecobalyse_country => "REO", countries => ["en:germany"], source => "emb_codes"}
	],
	[
		"packager codes of 2 countries: next source",
		{
			emb_codes_tags => ["fr-56-081-ec", "es-26-00128-ss-ec"],
			manufacturing_places_tags => ["bretagne", "france"],
			lc => "fr"
		},
		{ecobalyse_country => "FR", countries => ["en:france"], source => "manufacturing_places"}
	],
	[
		"manufacturing places, cities and regions are ignored",
		{manufacturing_places_tags => ["lorient", "bretagne", "france"], lc => "fr"},
		{ecobalyse_country => "FR", countries => ["en:france"], source => "manufacturing_places"}
	],
	[
		"manufacturing places in 2 countries of the same region",
		{manufacturing_places_tags => ["allemagne", "belgique"], lc => "fr"},
		{ecobalyse_country => "REO", countries => ["en:germany", "en:belgium"], source => "manufacturing_places"}
	],
	[
		"made in label",
		{labels_tags => ["en:organic", "en:made-in-italy"]},
		{ecobalyse_country => "IT", countries => ["en:italy"], source => "labels"}
	],
	[
		"made in label with the manufacturing place in the taxonomy",
		{labels_tags => ["en:made-in-sweden"]},
		{ecobalyse_country => "REO", countries => ["en:sweden"], source => "labels"}
	],
	["no data", {labels_tags => ["en:organic"]}, undef],
	[
		"manufacturing places in 2 countries of different regions",
		{manufacturing_places_tags => ["france", "chine"], lc => "fr"},
		undef
	],
);
foreach my $test_ref (@assembly_country_tests) {
	my ($name, $test_product_ref, $expected) = @$test_ref;
	is(get_ecobalyse_assembly_country($test_product_ref), $expected, "assembly country: $name");
}

# Cooked meal made in France, with Italian rice
my $countries_product_ref = {
	categories_tags => ["en:meals"],
	storage_conditions => "en:ambient",
	product_quantity => 100,
	product_quantity_unit => "g",
	emb_codes_tags => ["fr-56-081-ec"],
	ingredients => [
		{
			id => "en:rice",
			text => "riz",
			quantity_estimate => 60,
			percent_estimate => 60,
			ecobalyse_id => $rice_id,
			origins => "en:italy"
		},
		# Several origins: unknown origin
		{
			id => "en:water",
			text => "eau",
			quantity_estimate => 40,
			percent_estimate => 40,
			ecobalyse_id => $water_id,
			origins => "en:france,en:spain"
		},
	],
};

# Countries are not sent by default
{
	local $options{ecobalyse_send_countries} = 0;
	estimate_environmental_impact_service($countries_product_ref, {}, []);
	$data_ref = $countries_product_ref->{environmental_impact}{ecobalyse_request}{data};
	$input_ref = $countries_product_ref->{environmental_impact}{ecobalyse_input};
	ok(!exists $data_ref->{assembly}, "option off: no assembly country");
	is(
		[map {$_->{elements}[0]} @{$data_ref->{components}}],
		[
			{amount => 0.06, material => {id => $rice_id}, transforms => [$cooking_id]},
			{amount => 0.04, material => {id => $water_id}, transforms => [$cooking_id]},
		],
		"option off: no material and transform countries"
	);
	ok(!exists $input_ref->{assembly_country}, "option off: no assembly country in the input");
	ok(!exists $input_ref->{assumptions}, "option off: no assumption");
}

{
	local $options{ecobalyse_send_countries} = 1;
	estimate_environmental_impact_service($countries_product_ref, {}, []);
	$data_ref = $countries_product_ref->{environmental_impact}{ecobalyse_request}{data};
	$input_ref = $countries_product_ref->{environmental_impact}{ecobalyse_input};
	is($data_ref->{assembly}, {country => "FR"}, "option on: assembly country");
	ok(!exists $input_ref->{assumptions}, "option on: no assumption when the assembly country is known");
	is(
		[map {$_->{elements}[0]} @{$data_ref->{components}}],
		[
			{
				amount => 0.06,
				material => {id => $rice_id, country => "IT"},
				transforms => [{id => $cooking_id, country => "FR"}]
			},
			{amount => 0.04, material => {id => $water_id}, transforms => [{id => $cooking_id, country => "FR"}]},
		],
		"option on: material country from the ingredient origin, transform in the assembly country"
	);
	is(
		$input_ref->{assembly_country},
		{ecobalyse_country => "FR", countries => ["en:france"], source => "emb_codes"},
		"option on: assembly country in the input"
	);
	is($input_ref->{ingredients}[0]{origin_country}, "IT", "option on: origin country in the input");
	is($input_ref->{transformations}[0]{country}, "FR", "option on: transformation country in the input");

	# Made in Italy: transformations are in the assembly country
	delete $countries_product_ref->{emb_codes_tags};
	$countries_product_ref->{labels_tags} = ["en:made-in-italy"];
	estimate_environmental_impact_service($countries_product_ref, {}, []);
	$data_ref = $countries_product_ref->{environmental_impact}{ecobalyse_request}{data};
	is($data_ref->{assembly}, {country => "IT"}, "option on: assembly country from the label");
	is(
		$data_ref->{components}[0]{elements}[0]{transforms},
		[{id => $cooking_id, country => "IT"}],
		"option on: transform in the assembly country"
	);

	# Unknown assembly country: no assembly country, transformations in France
	delete $countries_product_ref->{labels_tags};
	estimate_environmental_impact_service($countries_product_ref, {}, []);
	$data_ref = $countries_product_ref->{environmental_impact}{ecobalyse_request}{data};
	ok(!exists $data_ref->{assembly}, "option on: unknown assembly country");
	is(
		$data_ref->{components}[0]{elements}[0]{transforms},
		[{id => $cooking_id, country => "FR"}],
		"option on: transform in France by default"
	);
	is(
		$countries_product_ref->{environmental_impact}{ecobalyse_input}{assumptions},
		["unknown-manufacturing-country", "transformations-in-france"],
		"option on: assumptions recorded for the unknown manufacturing country and the transform in France"
	);
	ok((grep {$_ eq "en:ecobalyse-assumption-transformations-in-france"} @{$countries_product_ref->{misc_tags}}),
		"option on: misc tag for the assumption");
}

done_testing();
