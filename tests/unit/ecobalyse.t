#!/usr/bin/perl -w

use Test2::V0;
use JSON;

use ProductOpener::PerlStandards;
use ProductOpener::Test qw/init_expected_results compare_to_expected_results/;
use ProductOpener::EnvironmentalImpact qw/estimate_environmental_impact_service get_ecobalyse_reference_quantity/;
use ProductOpener::Paths qw/ensure_dir_created_or_die/;
use ProductOpener::ProductsTags qw/compute_field_tags/;
use ProductOpener::Ingredients qw/extract_ingredients_from_text/;
use ProductOpener::Units qw/normalize_product_quantity_and_serving_size/;
use ProductOpener::LoadData qw/load_data/;

load_data();

my $json = JSON->new->allow_nonref->canonical;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

# Ecobalyse tests

# Note: when updating the expected tests results, the real Ecobalyse API is used to update the expected results
# and to store the mocked Ecobalyse responses in the expected results directory.
# The env variable ECOBALYSE_API_TOKEN needs to be set to a valid Ecobalyse API token for the real API call to work.

# If the env variable is not set, we override the usual --update-tests-results parameter
# so that the /update_tests_results comment triggered GitHub action does not actually trigger an update of the expected results.
# Test results should only be updated manually by running the tests with the appropriate environment variable and API token.
# You can create an Ecobalyse token on the Ecobalyse website and set it as the ECOBALYSE_API_TOKEN environment variable.
# Then to update tests results, run:
#    ECOBALYSE_API_TOKEN=your_token_here prove -v tests/unit/ecobalyse.t --update-tests-results

# Without the token, the expected results of the products are updated with the stored Ecobalyse mock responses,
# which are not updated (e.g. to update the expected Ecobalyse requests after a change of the masses sent to Ecobalyse).
# The stored responses then correspond to the previous requests.
my $update_ecobalyse_responses = $update_expected_results;
if (($update_expected_results) and (!$ENV{ECOBALYSE_API_TOKEN})) {
	warn "ECOBALYSE_API_TOKEN is not set. Updating expected results with the stored Ecobalyse mock responses.\n";
	$update_ecobalyse_responses = 0;
}

# If the 3rd argument of a test case is set to 1, it indicates that the Ecobalyse API call is skipped (for example, when there are no ingredients to send to Ecobalyse, or when the product quantity is unknown),
# the request is only prepared.

my @tests = (
	[
		'fr-pate-aux-noisettes',
		{
			lc => "fr",
			categories => "pâte aux noisettes",
			ingredients_text => "Sucre, huile de palme, NOISETTES 13%, LAIT écrémé en poudre, cacao maigre 7,4%",
			quantity => "400g",
		}
	],
	# currently returns "null" without ingredients
	[
		'fr-olive-oil-category-no-ingredients-no-packaging',
		{
			lc => "fr",
			categories => "huile d'olive",
			quantity => "0.75l",
		},
		1    # Ecobalyse API call is skipped (no ingredients) so the mock is not called and no mocked response is saved
	],
	[
		'fr-olive-oil-category-with-ingredients-no-packaging',
		{
			lc => "fr",
			ingredients_text => "Huile d'olive vierge extra",
			categories => "huile d'olive",
			quantity => "0.75l",
		}
	],
	# Canned vegetables: matches canning transformation
	# No product quantity: the request is prepared (without the packaging), but the API is not called
	[
		'fr-canned-green-beans',
		{
			lc => "fr",
			ingredients_text => "haricots verts, eau, sel",
			categories => "légumes en conserve",
		},
		1
	],
	# Frozen green beans: matches freezing transformation
	# No product quantity: the request is prepared (without the packaging), but the API is not called
	[
		'fr-frozen-green-beans',
		{
			lc => "fr",
			ingredients_text => "haricots verts",
			categories => "haricots verts surgelés",
		},
		1
	],
	# Same with a product quantity
	[
		'fr-frozen-green-beans-1kg',
		{
			lc => "fr",
			ingredients_text => "haricots verts",
			categories => "haricots verts surgelés",
			quantity => "1 kg",
		}
	],
	# No product quantity and no packaging: the API is not called
	[
		'fr-apricots-no-quantity-no-packaging',
		{
			lc => "fr",
			ingredients_text => "abricots",
		},
		1
	],
	# Cooked meal with many ingredients: cooking is applied to each ingredient,
	# except red wine (Ecobalyse ingredient in L, transformations are in kg),
	# implausible product quantity (1 ml for a ginger shot): the Ecobalyse API is not called
	[
		'fr-ginger-shot-implausible-quantity',
		{
			lc => "fr",
			categories => "jus de fruits",
			ingredients_text => "Jus de pomme 70%, jus de citron 20%, gingembre 10%",
			quantity => "1 ml",
		},
		1    # Ecobalyse API call is skipped
	],
	# ingredients listed twice (beef, water, salt) are merged
	[
		'fr-chili-con-carne',
		{
			lc => "fr",
			categories => "chili con carne",
			ingredients_text =>
				"Riz long cuit 31%, haricots rouges 22% (haricots, eau, sel), eau, viande de boeuf 12%, concentré de tomates 4,2%, poivrons rouges 3,8%, oignons 3,5%, vin rouge, tomates 1,9% (tomates, jus de tomates, jus de citron concentré), huile de colza, amidon de riz, épices 0,7%, sel, ail",
			quantity => "300 g",
		}
	],
	# Countries sent to Ecobalyse:
	# assembly country from the "made in France" label, transformation (canning) in the assembly country,
	# and material country from the origin of the green beans
	[
		'fr-canned-green-beans-made-in-france',
		{
			lc => "fr",
			ingredients_text => "haricots verts origine France, eau, sel",
			categories => "légumes en conserve",
			labels => "Fabriqué en France",
			quantity => "400 g",
		},
	],
	# Ingredients without an Ecobalyse id (unknown ingredient, 15%): coverage of 85%,
	# the masses of the other ingredients are scaled so that their total is the product quantity (200 g)
	[
		'fr-unknown-ingredient-masses-scaled',
		{
			lc => "fr",
			ingredients_text => "farine de blé 60%, sucre 25%, ingrédient inconnu xyz 15%",
			quantity => "200 g",
		},
		1
	],
	# Same with an unknown product quantity: masses for 100 g (the request is only prepared,
	# the API is not called when the product quantity is unknown)
	[
		'fr-unknown-ingredient-masses-scaled-no-quantity',
		{
			lc => "fr",
			ingredients_text => "farine de blé 60%, sucre 25%, ingrédient inconnu xyz 15%",
		},
		1
	],
	# Coverage below the threshold (60%): the API is not called and the masses are not scaled
	[
		'fr-unknown-ingredient-coverage-below-threshold',
		{
			lc => "fr",
			ingredients_text => "farine de blé 35%, sucre 25%, ingrédient inconnu xyz 40%",
			quantity => "200 g",
		},
		1
	],
);

# Reference quantity of product for which we send the ingredients to Ecobalyse
is([get_ecobalyse_reference_quantity({product_quantity => 500, product_quantity_unit => "g"})],
	[500, "g", "product_quantity"]);
is([get_ecobalyse_reference_quantity({product_quantity => 750, product_quantity_unit => "ml"})],
	[750, "ml", "product_quantity"]);
# Unknown or unlikely product quantities: 100 g or 100 ml depending on the nutrition data
is([get_ecobalyse_reference_quantity({})], [100, "g", "default"]);
is([get_ecobalyse_reference_quantity({product_quantity => 2, product_quantity_unit => "unit"})], [100, "g", "default"]);
is([get_ecobalyse_reference_quantity({nutrition => {aggregated_set => {per => "100ml"}}})], [100, "ml", "default"]);
# Implausible product quantities (less than 10 g or ml, or more than 50 kg)
is([get_ecobalyse_reference_quantity({product_quantity => 0.5, product_quantity_unit => "g"})],
	[100, "g", "implausible_product_quantity"]);
is(
	[
		get_ecobalyse_reference_quantity(
			{product_quantity => 1, product_quantity_unit => "ml", nutrition => {aggregated_set => {per => "100ml"}}}
		)
	],
	[100, "ml", "implausible_product_quantity"]
);
is([get_ecobalyse_reference_quantity({product_quantity => 60000, product_quantity_unit => "g"})],
	[100, "g", "implausible_product_quantity"]);
is([get_ecobalyse_reference_quantity({product_quantity => 10, product_quantity_unit => "g"})],
	[10, "g", "product_quantity"]);

# For each test, when the expected results are updated, the Ecobalyse mock response is saved to a file name [testid].json

my $mock_calls = 0;
my $ecobalyse_mock;

if (!$update_ecobalyse_responses) {

	$ecobalyse_mock = mock 'ProductOpener::EnvironmentalImpact' => (
		override => [
			'call_ecobalyse' => sub {
				++$mock_calls;
				my ($url_recipe, $payload_ref, $testid) = @_;
				my $mock_response_file = "$expected_result_dir/$testid.ecobalyse.json";
				my $response_data = '';
				if (open(my $mock_response, "<:raw", $mock_response_file)) {
					local $/;    #Enable 'slurp' mode
					$response_data = <$mock_response>;
					print STDERR "Ecobalyse mock response loaded from $mock_response_file\n";
				}
				else {
					fail("could not load $mock_response_file");
				}
				return ($response_data, 1);
			}
		]
	);
}

foreach my $test_ref (@tests) {

	my $testid = $test_ref->[0];
	my $product_ref = $test_ref->[1];
	my $skip_ecobalyse_call = $test_ref->[2] // 0;

	# We add the testid to the product_ref so that the call_ecobalyse() mock can use it to return a mock response instead of calling the real Ecobalyse API.
	$product_ref->{testid} = $testid;

	# Run the test

	# Prepare test input: tags and ingredients
	if (defined $product_ref->{labels}) {
		compute_field_tags($product_ref, $product_ref->{lc}, "labels");
	}
	if (defined $product_ref->{categories}) {
		compute_field_tags($product_ref, $product_ref->{lc}, "categories");
	}

	normalize_product_quantity_and_serving_size($product_ref);
	extract_ingredients_from_text($product_ref);

	# Run the environmental impact estimation service, which will prepare the Ecobalyse request payload
	# and call Ecobalyse API (or the mock if $update_expected_results is false) to get the Ecobalyse response.
	my $updated_product_fields_ref = {};
	my $errors_ref = [];
	$mock_calls = 0;
	estimate_environmental_impact_service($product_ref, $updated_product_fields_ref, $errors_ref, $skip_ecobalyse_call);

	# Note: extract_ingredients_from_text will create fields allergens/traces_from_ingredients
	# Those are kept in the unit tests, but in real processing, they are then removed by detect_allergens_from_text

	# The time of the results changes at each run
	delete $product_ref->{environmental_impact}{ecobalyse_results_t} if defined $product_ref->{environmental_impact};

	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json", $update_expected_results);

	# Save the ecobalyse mocked response
	if ($update_ecobalyse_responses) {
		is($mock_calls, 0, "Ecobalyse mock not called");
		my $mock_response_file = "$expected_result_dir/$testid.ecobalyse.json";
		open(my $response, ">:encoding(UTF-8)", $mock_response_file)
			or die("Could not create $mock_response_file: $!\n");
		print $response $json->pretty->encode($product_ref->{environmental_impact}->{ecobalyse_response});
		close($response);
	}
	elsif ($skip_ecobalyse_call) {
		is($mock_calls, 0, "Ecobalyse mock not called");
	}
	else {
		is($mock_calls, 1, "Ecobalyse mock called");
	}
}

done_testing();
