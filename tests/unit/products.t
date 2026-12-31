#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
$Data::Dumper::Sortkeys = 1;
$Data::Dumper::Indent = 1;

use Log::Any::Adapter 'TAP';
use CGI qw/Delete param/;

use ProductOpener::Products qw/:all/;
use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

# code normalization
is(normalize_code('036000291452'), '0036000291452', 'should add leading 0 to valid UPC12');
is(normalize_code('036000291455'), '0036000291455', 'should add 0 to invalid UPC12');
is(normalize_code('4015533014963'), '4015533014963', 'should just return invalid EAN13');
ok(!(defined normalize_code(undef)), 'undef should stay undef');
is(normalize_code(' just a simple test 4015533014963 here we go '),
	'4015533014963', 'barcode should always be cleaned from anything but digits');
is(normalize_code(' just a simple test 036000291452 here we go '),
	'0036000291452', 'should add leading 0 to cleaned valid UPC12');
is(normalize_code(' just a simple test 036000291455 here we go '),
	'0036000291455', 'should add leading 0 to cleaned invalid UPC12');
is(normalize_code('0104044782317112'), '4044782317112', 'should reduce GS1 AI unbracketed string to GTIN');
is(normalize_code('(01)04044782317112(17)270101'), '4044782317112', 'should reduce GS1 AI bracketed string to GTIN');
is(normalize_code('^010404478231711217270101'),
	'4044782317112', 'should reduce GS1 AI unbracketed string with ^ as FNC1 to GTIN');
is(normalize_code("\x{001d}010404478231711217270101"),
	'4044782317112', 'should reduce GS1 AI unbracketed string with original FNC1 to GTIN');
is(normalize_code("\x{241d}010404478231711217270101"),
	'4044782317112', 'should reduce GS1 AI unbracketed string with GS as FNC1 to GTIN');
is(normalize_code('https://id.gs1.org/01/04044782317112/22/2A'),
	'4044782317112', 'should reduce GS1 Digital Link URI string with ^ as FNC1 to GTIN');
is(normalize_code('https://dalgiardino.com/01/09506000134376/10/ABC/21/123456?17=211200'),
	'9506000134376', 'should reduce GS1 Digital Link URI to GTIN');
is(normalize_code('https://example.com/01/00012345000058?17=271200'),
	'0012345000058', 'should reduce GS1 Digital Link URI to GTIN');
is(normalize_code('HTTPS://EXAMPLE.COM/01/12312312312333/10/ABC123?99=TESTING'),
	'12312312312333', 'should reduce upper case GS1 Digital Link URI to GTIN')
	;    # https://www.gs1.org/standards/gs1-barcodes/gs1-barcode-syntax-resource
is(normalize_code('https://world.openfoodfacts.org/'), '', 'non-GS1 URIs should return an empty string');
is(normalize_code('http://spam.zip/'), '', 'non-GS1 URIs should return an empty string');
is(normalize_code('0100360505082919'),
	'0360505082919', 'should reduce GS1 AI unbracketed string to GTIN (13 digits, padded with 0)');

# code normalization with GS1 AI
my $returned_code;
my $returned_ai_data_str;
($returned_code, undef) = normalize_code_with_gs1_ai('036000291452');
is($returned_code, '0036000291452', 'GS1: should add leading 0 to valid UPC12');

($returned_code, undef) = normalize_code_with_gs1_ai('036000291455');
is($returned_code, '036000291455', 'GS1: should not add 0 to invalid UPC12, just return as-is');

($returned_code, undef) = normalize_code_with_gs1_ai('4015533014963');
is($returned_code, '4015533014963', 'GS1: should just return invalid EAN13');

($returned_code, undef) = normalize_code_with_gs1_ai(undef);
ok(!$returned_code, 'GS1: undef should stay undef');

($returned_code, undef) = normalize_code_with_gs1_ai(' just a simple test 4015533014963 here we go ');
is($returned_code, '4015533014963', 'GS1: barcode should always be cleaned from anything but digits');

($returned_code, undef) = normalize_code_with_gs1_ai(' just a simple test 036000291452 here we go ');
is($returned_code, '0036000291452', 'GS1: should add leading 0 to cleaned valid UPC12');

($returned_code, undef) = normalize_code_with_gs1_ai(' just a simple test 036000291455 here we go ');
is($returned_code, '036000291455', 'GS1: should not add leading 0 to cleaned invalid UPC12');

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('0104044782317112');
is($returned_code, '4044782317112', 'GS1: should reduce GS1 AI unbracketed string to GTIN - code');
is($returned_ai_data_str, '(01)04044782317112', 'GS1: should reduce GS1 AI unbracketed string to GTIN - ai');

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('(01)04044782317112(17)270101');
is($returned_code, '4044782317112', 'GS1: should reduce GS1 AI bracketed string to GTIN - code');
is($returned_ai_data_str, '(01)04044782317112(17)270101', 'GS1: should reduce GS1 AI bracketed string to GTIN - ai');

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('^010404478231711217270101');
is($returned_code, '4044782317112', 'GS1: should reduce GS1 AI unbracketed string with ^ as FNC1 to GTIN - code');
is(
	$returned_ai_data_str,
	'(01)04044782317112(17)270101',
	'GS1: should reduce GS1 AI unbracketed string with ^ as FNC1 to GTIN - ai'
);

# switch to double quote to interpret escape sequences
($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai("\x{001d}010404478231711217270101");
is($returned_code, '4044782317112', 'GS1: should reduce GS1 AI unbracketed string with original FNC1 to GTIN - code');
is(
	$returned_ai_data_str,
	'(01)04044782317112(17)270101',
	'GS1: should reduce GS1 AI unbracketed string with original FNC1 to GTIN - ai'
);

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai("\x{241d}010404478231711217270101");
is($returned_code, '4044782317112', 'GS1: should reduce GS1 AI unbracketed string with GS as FNC1 to GTIN - code');
is(
	$returned_ai_data_str,
	'(01)04044782317112(17)270101',
	'GS1: should reduce GS1 AI unbracketed string with GS as FNC1 to GTIN - ai'
);

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('https://id.gs1.org/01/04044782317112/22/2A');
is($returned_code, '4044782317112', 'GS1: should reduce GS1 Digital Link URI string with ^ as FNC1 to GTIN - code');
is($returned_ai_data_str, '(01)04044782317112(22)2A',
	'GS1: should reduce GS1 Digital Link URI string with ^ as FNC1 to GTIN - ai');

($returned_code, $returned_ai_data_str)
	= normalize_code_with_gs1_ai('https://dalgiardino.com/01/09506000134376/10/ABC/21/123456?17=211200');
is($returned_code, '9506000134376', 'GS1: should reduce GS1 Digital Link URI to GTIN 1 - code');
is(
	$returned_ai_data_str,
	'(01)09506000134376(10)ABC(21)123456(17)211200',
	'GS1: should reduce GS1 Digital Link URI to GTIN 1 - ai'
);

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('https://example.com/01/00012345000058?17=271200');
is($returned_code, '0012345000058', 'GS1: should reduce GS1 Digital Link URI to GTIN 2 - code');
is($returned_ai_data_str, '(01)00012345000058(17)271200', 'GS1: should reduce GS1 Digital Link URI to GTIN 2 - ai');

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('https://world.openfoodfacts.org/');
is($returned_code, '', 'GS1: non-GS1 URIs should return an empty string 1 - code');
ok(!$returned_ai_data_str, 'GS1: non-GS1 URIs should return an empty string 1 - ai');

($returned_code, $returned_ai_data_str) = normalize_code_with_gs1_ai('http://spam.zip/');
is($returned_code, '', 'GS1: should reduce GS1 Digital Link URI to GTIN 2 - code');
ok(!$returned_ai_data_str, 'GS1: non-GS1 URIs should return an empty string 2 - ai');

# product storage path
is(product_path_from_id('not a real code'), 'invalid', 'non digit code should return "invalid"');
is(
	product_path_from_id(
		'0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789'
	),
	'invalid',
	'long code should return "invalid"'
);
is(product_path_from_id('4015533014963'), '401/553/301/4963', 'code should be split in four parts');

# Test the function that recognizes the app and app uuid from changes and sets the app and userid

my @get_change_userid_or_uuid_tests = (

	{
		userid => undef,
		comment => "some random comment",
		expected_app => undef,
		expected_userid => "openfoodfacts-contributors",
	},
	{
		userid => "real-user",
		comment => "some random comment",
		expected_app => undef,
		expected_userid => "real-user",
	},
	{
		userid => "stephane",
		comment => "Updated via Power User Script",
		expected_app => undef,
		expected_userid => "stephane",
	},
	{
		userid => "stephane",
		comment => "Official Open Food Facts Android app 3.6.6 (Added by a99a030f-c836-4551-9ec7-3d387f293e73)",
		expected_app => "off",
		expected_userid => "stephane",
	},
	{
		userid => undef,
		comment => "Official Open Food Facts Android app 3.6.6 (Added by a99a030f-c836-4551-9ec7-3d387f293e73)",
		expected_app => "off",
		expected_userid => "off.a99a030f-c836-4551-9ec7-3d387f293e73",
	},
	{
		userid => "kiliweb",
		comment => "User : WjR3OExvb3M5dWNobU1Za29EUHJvdmtwN0p1SVh6MjNDZGdySVE9PQ",
		expected_app => "yuka",
		expected_userid => "yuka.WjR3OExvb3M5dWNobU1Za29EUHJvdmtwN0p1SVh6MjNDZGdySVE9PQ",
	},
	{
		userid => "prepperapp",
		comment => "Edited by a user of https://speisekammer-app.de",
		expected_app => "speisekammer",
		expected_userid => "prepperapp",
	},
	{
		userid => "scanfood",
		comment => "96ce87ae-2f2b-4fd6-90d2-7bfc4388d173-ScanFood",
		expected_app => "scanfood",
		expected_userid => "scanfood.96ce87ae-2f2b-4fd6-90d2-7bfc4388d173",
	},
	{
		userid => "someuser",
		comment => "some comment",
		app_name => "Some App",
		expected_app => "some-app",
		expected_userid => "someuser",
	},
	{
		userid => "someuser",
		comment => "some comment",
		app_name => "Some App",
		app_uuid => "423T42fFST423",
		expected_app => "some-app",
		# if someuser is not registered as an app user in Config_off.pm
		# we assume that it is the real userid (not the app's userid), and we ignore the app_uuid
		expected_userid => "someuser",
	},
	{
		userid => "waistline-app",
		comment => "some comment",
		app_name => "Waistline",
		app_uuid => "423T42fFST423",
		# waistline-app is registered as an app user for the app waistline
		# so we use the app_uuid provided
		expected_app => "waistline",
		expected_userid => "waistline.423T42fFST423",
	},
	{
		userid => "waistline-app",
		comment => "some comment",
		app_name => "Waistline",
		# waistline-app is registered as an app user for the app waistline
		# it did not provide an app_uuid, so we return the userid of the app
		expected_app => "waistline",
		expected_userid => "waistline-app",
	},
	{
		# App that does not send any userid, but sends an app uuid
		comment => "some comment",
		app_name => "Some App",
		app_uuid => "423T42fFST423",
		expected_app => "some-app",
		expected_userid => "some-app.423T42fFST423",
	},
	{
		# App that does not send any userid, and does not send an app uuid
		comment => "some comment",
		app_name => "Some App",
		expected_app => "some-app",
		expected_userid => "openfoodfacts-contributors",
	},
);

foreach my $change_ref (@get_change_userid_or_uuid_tests) {

	$change_ref->{resulting_userid} = get_change_userid_or_uuid($change_ref);

	is($change_ref->{app}, $change_ref->{expected_app}) or diag Dumper $change_ref;
	is($change_ref->{resulting_userid}, $change_ref->{expected_userid}) or diag Dumper $change_ref;

}

# Test remove_fields

my $product_ref
	= {"languages" => {}, "category_properties" => {}, "categories_properties" => {}, "name" => "test_prod"};
my $fields_to_remove = ["languages", "category_properties", "categories_properties"];

remove_fields($product_ref, $fields_to_remove);

foreach my $rem_field (@$fields_to_remove) {
	is($product_ref->{$rem_field}, undef);
}
is($product_ref->{name}, "test_prod");

# Test preprocess_product_field
is(preprocess_product_field('product_name', 'Test Product'), 'Test Product');
is(preprocess_product_field('customer_service', 'abc@gmail.com'), 'abc@gmail.com');
is(preprocess_product_field('categories', 'Beverages, email@example.com, Cola'), 'Beverages, , Cola');
is(preprocess_product_field('ingredients', 'Water, Salt, abc@gmail.com'), 'Water, Salt, ');
is(preprocess_product_field('origin', 'France'), 'France');
is(preprocess_product_field('packaging', 'Aluminium, Can, abc@gmail.com'), 'Aluminium, Can, ');
is(preprocess_product_field('labels', 'email@example.com, Green Dot'), ', Green Dot');
is(preprocess_product_field('stores', 'Carrefour, abc@gmail.com'), 'Carrefour, ');

# Test edit rules for product names
Delete('product_name');
param('product_name', 'Produit inconnu');
ok(process_product_edit_rules({code => '1234567890123'}), 'placeholder product name should not block the edit');
ok(!defined param('product_name'), 'placeholder product name should be ignored');

Delete('product_name_fr');
param('product_name_fr', '  produit inconnu  ');
ok(
	process_product_edit_rules({code => '1234567890123'}),
	'localized placeholder product name should not block the edit'
);
ok(!defined param('product_name_fr'), 'localized placeholder product name should be ignored');

param('product_name', 'Pate a tartiner noisette');
ok(process_product_edit_rules({code => '1234567890123'}), 'real product name should not block the edit');
is(param('product_name'), 'Pate a tartiner noisette', 'real product name should be kept');
Delete('product_name');

is(split_code("26153689"), "000/002/615/3689");

# test review_product_type, to migrate product in other flavor if category tag is provided
# food to pet food
$product_ref = {
	categories_tags => ['en:incorrect-product-type', 'en:non-food-products', 'en:open-pet-food-facts'],
	product_type => 'food'
};
review_product_type($product_ref);
is($product_ref->{product_type}, 'petfood') || diag Dumper $product_ref;
# beauty to product
$product_ref = {
	categories_tags => ['en:incorrect-product-type', 'en:non-beauty-products', 'en:open-products-facts'],
	product_type => 'beauty'
};
review_product_type($product_ref);
is($product_ref->{product_type}, 'product') || diag Dumper $product_ref;
# food to beauty AND product -> move to beauty (handled by alphabetical order)
$product_ref = {
	categories_tags =>
		['en:incorrect-product-type', 'en:non-food-products', 'en:open-beauty-facts', 'en:open-products-facts'],
	product_type => 'food'
};
review_product_type($product_ref);
is($product_ref->{product_type}, 'beauty') || diag Dumper $product_ref;
# rerun same test based on result of previous test,
# will remain beauty because has tag beauty is evaluated first
# and tag remains after migration
review_product_type($product_ref);
is($product_ref->{product_type}, 'beauty') || diag Dumper $product_ref;

is(
	product_name_brand(
		{
			brands => 'Carrefour',
			product_name => 'Test Product',
		}
	),
	'Test Product – Carrefour',
	'add brand to product name'
);

is(
	product_name_brand(
		{
			brands => 'Carrefour',
			product_name => 'Test Carrefour Product',
		}
	),
	'Test Carrefour Product',
	"don't add brand when already in product name"
);

is(
	product_name_brand(
		{
			brands => '',
			product_name => 'Test Product',
		}
	),
	'Test Product',
	"don't add dash when brands is empty"
);

is(
	product_name_brand(
		{
			brands => '   ',
			product_name => 'Test Product',
		}
	),
	'Test Product',
	"don't add dash when brands is whitespace only"
);

is(
	product_name_brand(
		{
			brands => ', Foo',
			product_name => 'Test Product',
		}
	),
	'Test Product',
	"don't add dash when first brand is empty"
);

is(
	product_name_brand_quantity(
		{
			brands => '',
			product_name => 'Light & Free SKYR A BOIRE',
			quantity => '',
		}
	),
	'Light & Free SKYR A BOIRE',
	"don't add trailing dash when brands and quantity are empty"
);

is(product_id_from_path("$BASE_DIRS{PRODUCTS}/123/456/789/product"), "123456789");

# Test is_valid_code()

is(is_valid_code('1234567890123'), 1, 'valid EAN13 code');
is(is_valid_code('1234567890123456789012345'), 1, 'valid 25 digit product code');
is(is_valid_code('1' x 40), 1, 'valid 40 digit product code');
is(is_valid_code('1' x 41), '', '41 digit code is too long');
is(is_valid_code('123'), '', '3 digit code');
is(is_valid_code('00000123'), '', '3 digit code with leading 0s');
is(is_valid_code('1234567890123456789012345678901234567890123456789012345678901234567890'), '', 'too long code');
is(is_valid_code(undef), '', 'undefined code');

my @tests = (
	[
		'compute_completeness_and_missing_tags',
		{
			brands => 'Carrefour',
			brands_tags => ['xx:carrefour'],
			product_name => 'Test Product',
			categories_tags => ['en:beverages', 'en:carbonated-drinks'],
		},
	],
	[
		# Product types for which the nutrition feature is disabled (e.g. beauty products) must not
		# have the en:nutrition-photo-to-be-selected and en:nutrition-facts-to-be-completed states,
		# otherwise they could never be complete.
		'compute_completeness_and_missing_tags_beauty',
		{
			product_type => 'beauty',
			brands => 'Test brand',
			brands_tags => ['xx:test-brand'],
			product_name => 'Test shampoo',
			quantity => '250 ml',
			packaging => 'Bottle',
			packaging_tags => ['en:bottle'],
			categories_tags => ['en:shampoos'],
			origins => 'France',
			origins_tags => ['en:france'],
			emb_codes => 'EMB 12345',
			expiration_date => '01/2030',
			ingredients_text => 'Aqua, Sodium Laureth Sulfate',
		},
		# The product has all the photos it needs: front, ingredients and packaging, but no nutrition photo
		{
			uploaded_images => {1 => 1},
			selected_images => {front_en => 1, ingredients_en => 1, packaging_en => 1},
		},
	],
);

foreach my $test_ref (@tests) {

	my $testid = $test_ref->[0];
	my $product_ref = $test_ref->[1];
	my $current_ref = $test_ref->[2] // {};

	# Run the test

	compute_completeness_and_missing_tags($product_ref, $current_ref, {});

	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json", $update_expected_results);
}

# Check explicitly the states of the beauty product, as they are the point of the test above
my $beauty_product_ref = $tests[1][1];
is([grep {/^en:nutrition/} @{$beauty_product_ref->{states_tags}}], [], 'beauty products do not have nutrition states');
is($beauty_product_ref->{complete}, 1, 'beauty products can be complete without nutrition facts and photo');

my @uploaded_images_misc_tags_tests = (
	[0, []],
	[1, ['en:number-of-uploaded-images-1-to-3']],
	[3, ['en:number-of-uploaded-images-1-to-3']],
	[4, ['en:number-of-uploaded-images-4-to-6']],
	[6, ['en:number-of-uploaded-images-4-to-6']],
	[7, ['en:number-of-uploaded-images-7-to-10']],
	[10, ['en:number-of-uploaded-images-7-to-10']],
	[11, ['en:number-of-uploaded-images-11-to-50']],
	[50, ['en:number-of-uploaded-images-11-to-50']],
	[51, ['en:number-of-uploaded-images-51-to-100']],
	[100, ['en:number-of-uploaded-images-51-to-100']],
	[101, ['en:number-of-uploaded-images-more-than-100']],
);

foreach my $test_ref (@uploaded_images_misc_tags_tests) {
	my ($uploaded_images_n, $expected_tags_ref) = @$test_ref;
	my %uploaded_images = ();
	foreach my $imgid (1 .. $uploaded_images_n) {
		$uploaded_images{$imgid} = 1;
	}
	my $product_ref = {misc_tags => ['en:unrelated-tag', 'en:number-of-uploaded-images-4-to-6'],};
	my $current_ref = {
		uploaded_images => \%uploaded_images,
		selected_images => {},
	};

	compute_completeness_and_missing_tags($product_ref, $current_ref, {});

	is(
		$product_ref->{misc_tags},
		['en:unrelated-tag', @$expected_tags_ref],
		"misc tags for $uploaded_images_n uploaded images preserve unrelated tag order"
	);
	is([grep {/^en:number-of-uploaded-images-/} @{$product_ref->{states_tags}}],
		[], 'uploaded image count tags are not exposed as product states');
}

# Test product_titleid and product_url length capping
is(product_titleid({code => '7290098414916'}), '', 'empty product name and brand yields empty titleid');
is(product_url({code => '7290098414916'}), '/product/7290098414916', 'product_url omits slug when titleid is empty');
is(product_titleid({code => '7290098414916', product_name => 'Nutella', brands => 'Ferrero'}),
	'nutella-ferrero', 'normal product name and brand are kept intact in titleid');
is(
	product_url({code => '7290098414916', product_name => 'Nutella', brands => 'Ferrero'}),
	'/product/7290098414916/nutella-ferrero',
	'normal product_url includes full titleid'
);
is(product_titleid({code => '7290098414916', product_name => 'z' x 5000, brands => 'b'}),
	'z' x 200, 'overlong product titleid is truncated to 200 characters');
is(
	product_url({code => '7290098414916', product_name => 'z' x 5000, brands => 'b'}),
	'/product/7290098414916/' . ('z' x 200),
	'product_url truncates overlong slug to 200 characters'
);
is(product_titleid({code => '7290098414916', product_name => 'a' x 199, brands => 'bb'}),
	'a' x 199, 'trailing hyphen after truncation is stripped from titleid');

# Test is_owner_field, skip_protected_field, and API v3 protected field handling
use ProductOpener::APIProductWrite qw/skip_protected_field/;

my $owner_product_ref = {
	code => '1234567890123',
	ingredients_text_fr => 'Eau, sucre',
	owner_fields => {
		'ingredients_text_fr' => 1620000000,
		'abbreviated_product_name' => 1620000000,
		'quantity' => 1620000000,
	},
};

is(is_owner_field($owner_product_ref, 'ingredients_text_fr'), 1, 'is_owner_field detects exact localized owner field');
is(is_owner_field($owner_product_ref, 'abbreviated_product_name'), 1, 'is_owner_field detects exact base owner field');
is(is_owner_field($owner_product_ref, 'abbreviated_product_name_de'),
	0, 'is_owner_field does not block other languages when only base field is owned');
is(is_owner_field($owner_product_ref, 'quantity'), 1, 'is_owner_field detects simple owner field');
is(is_owner_field($owner_product_ref, 'product_name'), 0, 'is_owner_field returns 0 for non-owner field');

is(skip_protected_field($owner_product_ref, 'ingredients_text_fr', 0),
	1, 'skip_protected_field skips owner field for regular user');
is(skip_protected_field($owner_product_ref, 'ingredients_text_fr', 1),
	0, 'skip_protected_field allows owner field for moderator');

my $skip_response_ref = {warnings => [], errors => []};
is(skip_protected_field($owner_product_ref, 'ingredients_text_fr', 0, $skip_response_ref),
	1, 'skip_protected_field skips owner field and records warning when response_ref is passed');
is(
	$skip_response_ref->{warnings},
	[
		{
			message => {id => 'field_protected_by_producer'},
			field => {id => 'ingredients_text_fr'},
			impact => {id => 'field_ignored'},
		}
	],
	'skip_protected_field adds field_protected_by_producer warning to response_ref'
);
is(skip_protected_field($owner_product_ref, 'ingredients_text_fr', 1, $skip_response_ref),
	0, 'skip_protected_field allows owner field for moderator without adding warning');
is(scalar(@{$skip_response_ref->{warnings}}), 1, 'skip_protected_field does not add warning for moderator');

my $v3_response_ref = {warnings => [], errors => []};
ProductOpener::APIProductWrite::update_product_fields(
	{
		moderator => 0,
		body_json => {
			product => {
				'ingredients_text_fr' => 'Modified',
				"ingredients_text_fr\n" => 'Bypassed',
			},
		},
	},
	$owner_product_ref,
	$v3_response_ref
);
is($owner_product_ref->{ingredients_text_fr},
	'Eau, sucre', 'API v3 skips protected field and rejects trailing-newline key');
is(
	[map {$_->{message}{id}} @{$v3_response_ref->{warnings}}],
	['field_protected_by_producer', 'unrecognized_field'],
	'API v3 emits field_protected_by_producer and unrecognized_field warnings'
);

my $v3_mod_response_ref = {warnings => [], errors => []};
ProductOpener::APIProductWrite::update_product_fields(
	{
		moderator => 1,
		body_json => {
			product => {
				'ingredients_text_fr' => 'Moderator update',
			},
		},
	},
	$owner_product_ref,
	$v3_mod_response_ref
);
is($owner_product_ref->{ingredients_text_fr}, 'Moderator update', 'API v3 allows moderator to update protected field');
is($v3_mod_response_ref->{warnings}, [], 'API v3 emits no warnings when moderator updates protected field');

done_testing();
