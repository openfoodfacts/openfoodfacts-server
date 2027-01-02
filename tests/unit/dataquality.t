#!/usr/bin/perl -w

use ProductOpener::PerlStandards;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;

use ProductOpener::DataQuality qw/check_quality/;
use ProductOpener::ForbiddenWords qw/set_forbidden_words init_forbidden_words/;
use ProductOpener::Config qw(%options %server_options);
use ProductOpener::ProductsTags qw/has_tag/;

sub check_quality_and_test_product_has_quality_tag($product_ref, $tag, $reason, $yesno) {

	ProductOpener::DataQuality::check_quality($product_ref);
	if ($yesno) {
		ok(has_tag($product_ref, 'data_quality', $tag), $reason) or diag Dumper $product_ref;
	}
	else {
		ok(!has_tag($product_ref, 'data_quality', $tag), $reason) or diag Dumper $product_ref;
	}

	return;
}

sub product_with_type_and_code_has_quality_tag($product_type, $code, $tag, $reason, $yesno) {

	my $product_ref = {product_type => $product_type, code => $code};

	check_quality_and_test_product_has_quality_tag($product_ref, $tag, $reason, $yesno);

	return;
}

# gs1-issn-prefix
product_with_type_and_code_has_quality_tag('food', '977000000000', 'en:gs1-issn-prefix',
	'product with GTIN-12 has gs1-issn-prefix tag because of the barcode prefix 977', 1);
product_with_type_and_code_has_quality_tag('food', '9770000000000', 'en:gs1-issn-prefix',
	'product with GTIN-13 has gs1-issn-prefix tag because of the barcode prefix 977', 1);
product_with_type_and_code_has_quality_tag('food', '976000000000', 'en:gs1-issn-prefix',
	'product with GTIN-12 has no gs1-issn-prefix tag because of the barcode prefix 976', 0);
product_with_type_and_code_has_quality_tag('food', '9760000000000', 'en:gs1-issn-prefix',
	'product with GTIN-13 has no gs1-issn-prefix tag because of the barcode prefix 976', 0);

product_with_type_and_code_has_quality_tag('product', '977000000000', 'en:gs1-issn-prefix',
	'product with GTIN-12 has no gs1-issn-prefix tag because of the barcode prefix 977 because it is of type product',
	0);

# gs1-isbn-prefix
product_with_type_and_code_has_quality_tag('food', '978000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-12 has gs1-isbn-prefix tag because of the barcode prefix 978', 1);
product_with_type_and_code_has_quality_tag('food', '9780000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-13 has gs1-isbn-prefix tag because of the barcode prefix 978', 1);
product_with_type_and_code_has_quality_tag('food', '979000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-12 has gs1-isbn-prefix tag because of the barcode prefix 979', 1);
product_with_type_and_code_has_quality_tag('food', '9790000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-13 has gs1-isbn-prefix tag because of the barcode prefix 979', 1);
product_with_type_and_code_has_quality_tag('food', '976000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-12 has no gs1-isbn-prefix tag because of the barcode prefix 976', 0);
product_with_type_and_code_has_quality_tag('food', '9760000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-13 has no gs1-isbn-prefix tag because of the barcode prefix 976', 0);

product_with_type_and_code_has_quality_tag('product', '978000000000', 'en:gs1-isbn-prefix',
	'product with GTIN-12 has no gs1-isbn-prefix tag because of the barcode prefix 978 because it is of type product',
	0);

# gs1-refund-prefix
product_with_type_and_code_has_quality_tag('food', '980000000000', 'en:gs1-refund-prefix',
	'product with GTIN-12 has gs1-refund-prefix tag because of the barcode prefix 980', 1);
product_with_type_and_code_has_quality_tag('food', '9800000000000', 'en:gs1-refund-prefix',
	'product with GTIN-13 has gs1-refund-prefix tag because of the barcode prefix 980', 1);
product_with_type_and_code_has_quality_tag('food', '976000000000', 'en:gs1-refund-prefix',
	'product with GTIN-12 has no gs1-refund-prefix tag because of the barcode prefix 976', 0);
product_with_type_and_code_has_quality_tag('food', '9760000000000', 'en:gs1-refund-prefix',
	'product with GTIN-13 has no gs1-refund-prefix tag because of the barcode prefix 976', 0);

# gs1-coupon-common-currency-area-prefix
product_with_type_and_code_has_quality_tag(
	'food', '981000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-12 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 981', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '9810000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-13 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 981', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '982000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-12 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 982', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '9820000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-13 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 982', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '983000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-12 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 983', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '9830000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-13 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 983', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '984000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-12 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 984', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '9840000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-13 has gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 984', 1
);
product_with_type_and_code_has_quality_tag(
	'food', '976000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-12 has no gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 976', 0
);
product_with_type_and_code_has_quality_tag(
	'food', '9760000000000',
	'en:gs1-coupon-common-currency-area-prefix',
	'product with GTIN-13 has no gs1-coupon-common-currency-area-prefix tag because of the barcode prefix 976', 0
);

# gs1-future-coupon-prefix
product_with_type_and_code_has_quality_tag('food', '985000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-12 has gs1-future-coupon-prefix tag because of the barcode prefix 985', 1);
product_with_type_and_code_has_quality_tag('food', '9850000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-13 has gs1-future-coupon-prefix tag because of the barcode prefix 985', 1);
product_with_type_and_code_has_quality_tag('food', '986000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-12 has gs1-future-coupon-prefix tag because of the barcode prefix 986', 1);
product_with_type_and_code_has_quality_tag('food', '9860000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-13 has gs1-future-coupon-prefix tag because of the barcode prefix 986', 1);
product_with_type_and_code_has_quality_tag('food', '987000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-12 has gs1-future-coupon-prefix tag because of the barcode prefix 987', 1);
product_with_type_and_code_has_quality_tag('food', '9870000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-13 has gs1-future-coupon-prefix tag because of the barcode prefix 987', 1);
product_with_type_and_code_has_quality_tag('food', '988000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-12 has gs1-future-coupon-prefix tag because of the barcode prefix 988', 1);
product_with_type_and_code_has_quality_tag('food', '9880000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-13 has gs1-future-coupon-prefix tag because of the barcode prefix 988', 1);
product_with_type_and_code_has_quality_tag('food', '989000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-12 has gs1-future-coupon-prefix tag because of the barcode prefix 989', 1);
product_with_type_and_code_has_quality_tag('food', '9890000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-13 has gs1-future-coupon-prefix tag because of the barcode prefix 989', 1);
product_with_type_and_code_has_quality_tag('food', '976000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-12 has no gs1-future-coupon-prefix tag because of the barcode prefix 976', 0);
product_with_type_and_code_has_quality_tag('food', '9760000000000', 'en:gs1-future-coupon-prefix',
	'product with GTIN-13 has no gs1-future-coupon-prefix tag because of the barcode prefix 976', 0);

# gs1-coupon-prefix
product_with_type_and_code_has_quality_tag('food', '990000000000', 'en:gs1-coupon-prefix',
	'product with GTIN-12 has gs1-coupon-prefix tag because of the barcode prefix 99', 1);
product_with_type_and_code_has_quality_tag('food', '9900000000000', 'en:gs1-coupon-prefix',
	'product with GTIN-13 has gs1-coupon-prefix tag because of the barcode prefix 99', 1);
product_with_type_and_code_has_quality_tag('food', '976000000000', 'en:gs1-coupon-prefix',
	'product with GTIN-12 has no gs1-coupon-prefix tag because of the barcode prefix 976', 0);
product_with_type_and_code_has_quality_tag('food', '9760000000000', 'en:gs1-coupon-prefix',
	'product with GTIN-13 has no gs1-coupon-prefix tag because of the barcode prefix 976', 0);

foreach my $test_ref (
	['merguez😉', 1],
	['Grany Fraise 🍓 & Framboise', 1],
	['Café ☕', 1],
	['Cœur ❤️ fondant', 1],
	['Sauce 🌶', 1],
	['🇫🇷 Saucisson', 1],
	['Pack 1️⃣', 1],
	['All☆Star', 0],
	['Nutella®', 0],
	['Coca-Cola™', 0],
	['I ♥ NY', 0],
	['Pâte à tartiner ★★★', 0],
	['Lait demi-écrémé', 0],
	)
{
	my ($product_name, $expected) = @$test_ref;
	check_quality_and_test_product_has_quality_tag(
		{product_type => 'food', code => '3000000000000', product_name => $product_name},
		'en:product-name-contains-emoji',
		"product name '$product_name' " . ($expected ? 'contains' : 'does not contain') . ' emoji', $expected
	);
}

check_quality_and_test_product_has_quality_tag(
	{
		product_type => 'food',
		code => '3000000000000',
		languages_codes => {en => 1, fr => 1},
		product_name_en => 'Sausages',
		product_name_fr => 'merguez😉',
	},
	'en:product-name-contains-emoji',
	'emoji in the product name of a language other than the main language',
	1
);

check_quality_and_test_product_has_quality_tag(
	{product_type => 'food', code => '3000000000000'},
	'en:product-name-contains-emoji',
	'product without a product name', 0
);

# forbidden-words checks
set_forbidden_words({fr => ['sexe', 'amour', 'pipi', 'caca', 'bite', 'cul', 'gazi', 'merde', 'connard']});
check_quality_and_test_product_has_quality_tag(
	{
		product_type => 'food',
		code => '3000000000000',
		product_name => 'sexe amour pipi caca bite cul gazi',
		lang => 'fr'
	},
	'en:product-name-contains-forbidden-words',
	'product name with forbidden words has product-name-contains-forbidden-words tag',
	1
);
check_quality_and_test_product_has_quality_tag(
	{
		product_type => 'food',
		code => '3000000000000',
		product_name => 'sexe amour pipi caca bite cul gazi',
		lang => 'fr'
	},
	'en:forbidden-words-warnings',
	'product with forbidden words in name has parent forbidden-words-warnings tag',
	1
);
check_quality_and_test_product_has_quality_tag(
	{product_type => 'food', code => '3000000000000', ingredients_text => 'Farine, sucre, merde, sel', lang => 'fr'},
	'en:ingredients-contain-forbidden-words',
	'product ingredients with forbidden words has ingredients-contain-forbidden-words tag',
	1
);
check_quality_and_test_product_has_quality_tag(
	{product_type => 'food', code => '3000000000000', brands => 'Connard', lang => 'fr'},
	'en:brands-contain-forbidden-words',
	'product brand with forbidden words has brands-contain-forbidden-words tag', 1
);
check_quality_and_test_product_has_quality_tag(
	{product_type => 'food', code => '3000000000000', product_name => 'Chocolate Bites', lang => 'en'},
	'en:product-name-contains-forbidden-words',
	'legitimate product name Chocolate Bites does not have forbidden words tag', 0
);
init_forbidden_words();

# Products can be reclassified before being moved to the destination server.
# Food checks require a food product and food server; common checks remain enabled.
foreach my $private_products (0, 1) {
	local $server_options{private_products} = $private_products;
	foreach my $server_type (qw(food beauty)) {
		local $options{product_type} = $server_type;
		foreach my $product_type (qw(food beauty petfood product), undef) {
			my $effective_type = $product_type // $server_type;
			my $expect_food = (($server_type eq "food") and ($effective_type eq "food"));
			my $description
				= ($product_type // 'legacy') . " product on $server_type server (private: $private_products)";
			my $product_ref = {
				code => '9900000000000',
				lc => 'en',
				lang => 'en',
				created_t => 1,
				# Seed a stale food-only tag to verify that quality is recomputed.
				data_quality_info_tags => ['en:no-nutrition-data'],
				data_quality_tags => ['en:no-nutrition-data'],
			};
			$product_ref->{product_type} = $product_type if defined $product_type;
			check_quality($product_ref);
			is(
				exists $product_ref->{data_quality_dimensions} ? 1 : 0,
				$expect_food ? 1 : 0,
				"$description: food dimensions"
			);
			is(
				exists $product_ref->{improvements_tags} ? 1 : 0,
				($expect_food and $private_products) ? 1 : 0,
				"$description: food producer improvements"
			);
			is(
				has_tag($product_ref, 'data_quality', 'en:no-nutrition-data') ? 1 : 0,
				$expect_food ? 1 : 0,
				"$description: food-only nutrition check"
			);
			ok(
				has_tag($product_ref, 'data_quality', 'en:gs1-coupon-prefix'),
				"$description: common barcode check remains enabled"
			);
			ok(
				has_tag($product_ref, 'data_quality', 'en:no-packaging-data'),
				"$description: common packaging check remains enabled"
			);
		}
	}

}

done_testing();
