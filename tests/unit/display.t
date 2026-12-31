#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
use Log::Any::Adapter 'TAP';

use ProductOpener::APIAttributeGroups qw/display_preferences_api display_attribute_groups_api/;
use ProductOpener::Display qw/:all/;
use ProductOpener::Food qw/check_nutriscore_categories_exist_in_taxonomy/;
use ProductOpener::Web qw/display_field/;
use ProductOpener::Lang qw/$lc lang separator_before_colon/;
use ProductOpener::HTTP qw/request_param/;
use ProductOpener::Tags qw/build_tags_taxonomy build_all_taxonomies/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;
use ProductOpener::Text qw(get_decimal_formatter get_percent_formatter);
use ProductOpener::Texts qw(%texts);

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

# date tests - LTR and RTL with different formats/symbols
my $t = 1472292529;
$lc = 'en';
is(display_date($t), 'August 27, 2016, 12:08:49 PM CEST');
is(display_date_tag($t), '<time datetime="2016-08-27T12:08:49">August 27, 2016, 12:08:49 PM CEST</time>');
$lc = 'de';
is(display_date($t), '27. August 2016, 12:08:49 CEST');
is(display_date_tag($t), '<time datetime="2016-08-27T12:08:49">27. August 2016, 12:08:49 CEST</time>');
# LTR Asian (ja) - year-month-day order
$lc = 'ja';
is(display_date($t), '2016年8月27日 12:08:49 CEST');
is(display_date_tag($t), '<time datetime="2016-08-27T12:08:49">2016年8月27日 12:08:49 CEST</time>');
# LTR Cyrillic with NBSP group (ru) - day month genitive
$lc = 'ru';
is(display_date($t),
	"27 \x{0430}\x{0432}\x{0433}\x{0443}\x{0441}\x{0442}\x{0430} 2016\x{202f}\x{0433}., 12:08:49 CEST");
is(display_date_tag($t),
	"<time datetime=\"2016-08-27T12:08:49\">27 \x{0430}\x{0432}\x{0433}\x{0443}\x{0441}\x{0442}\x{0430} 2016\x{202f}\x{0433}., 12:08:49 CEST</time>"
);
# RTL Arabic
$lc = 'ar';
is(display_date($t), "27 \x{0623}\x{063A}\x{0633}\x{0637}\x{0633} 2016\x{060C} 12:08:49 \x{0645} CEST");
is(display_date_tag($t),
	"<time datetime=\"2016-08-27T12:08:49\">27 \x{0623}\x{063A}\x{0633}\x{0637}\x{0633} 2016\x{060C} 12:08:49 \x{0645} CEST</time>"
);
# RTL Hebrew
$lc = 'he';
is(display_date($t), "27 \x{05D1}\x{05D0}\x{05D5}\x{05D2}\x{05D5}\x{05E1}\x{05D8} 2016, 12:08:49 CEST");
is(display_date_tag($t),
	"<time datetime=\"2016-08-27T12:08:49\">27 \x{05D1}\x{05D0}\x{05D5}\x{05D2}\x{05D5}\x{05E1}\x{05D8} 2016, 12:08:49 CEST</time>"
);
# RTL Persian (fa) - different prefix/suffix
$lc = 'fa';
is(display_date($t), "27 \x{0627}\x{0648}\x{062A} 2016\x{060C} \x{0633}\x{0627}\x{0639}\x{062A} 12:08:49 (CEST)");
is(display_date_tag($t),
	"<time datetime=\"2016-08-27T12:08:49\">27 \x{0627}\x{0648}\x{062A} 2016\x{060C} \x{0633}\x{0627}\x{0639}\x{062A} 12:08:49 (CEST)</time>"
);
# Indian grouping locale (hi)
$lc = 'hi';
is(display_date($t), "27 \x{0905}\x{0917}\x{0938}\x{094D}\x{0924} 2016, 12:08:49 pm CEST");
is(display_date_tag($t),
	"<time datetime=\"2016-08-27T12:08:49\">27 \x{0905}\x{0917}\x{0938}\x{094D}\x{0924} 2016, 12:08:49 pm CEST</time>");

# Number formatting for other locales (LTR/RTL, different symbols) - ensures I18N refactor works
# LTR: ja (standard), ru (NBSP group, comma decimal), hi (Indian)
is(get_decimal_formatter('ja')->format(1234567.89), "1,234,567.89");
is(get_decimal_formatter('ru')->format(1234567.89), "1\N{U+00A0}234\N{U+00A0}567,89");
is(get_decimal_formatter('hi')->format(1234567.89), "12,34,567.89");
is(get_percent_formatter('ru', 2)->format(0.025), "2,5\N{U+00A0}%");
# RTL: ar (LRM), ar-SA (Arabic percent), he (simple)
is(get_decimal_formatter('ar')->format(1234567.89), "1,234,567.89");
is(get_percent_formatter('ar', 0)->format(0.025), "2\N{U+200E}%\N{U+200E}");
is(get_percent_formatter('ar-SA', 0)->format(0.025), "2\N{U+066A}");
is(get_percent_formatter('he', 0)->format(0.025), "2%");

# is(
#	display_field({link => "https://www.brouwerijdebrabandere.be/fr/marques/bavik-super-pils"}, "link"),
#	'<p><span class="field">Link to the product page on the official site of the producer:</span> <a href="https://www.brouwerijdebrabandere.be/fr/marques/bavik-super-pils">https://www.brouwerijdebrabandere.be/fr/...</a></p>'
# );
#
#	is(
#	display_field({link => "producer.com"}, "link"),
#	'<p><span class="field">Link to the product page on the official site of the producer:</span> <a href="http://producer.com">http://producer.com</a></p>'
# );

$lc = 'en';

#test search query
my $request_ref = {
	lc => "en",
	current_link => '/cgi/search.pl?action=process&sort_by=unique_scans_n&page_size=24',
	cc => 'world',
};

my $count = 25;
my $limit = 24;
my $page = 1;
is(
	display_pagination($request_ref, $count, $limit, $page),
	'<ul id="pages" class="pagination"><li class="unavailable">Pages:</li><li class="current"><a href="">1</a></li><li><a href="/cgi/search.pl?action=process&sort_by=unique_scans_n&page_size=24&page=2">2</a></li><li><a href="/cgi/search.pl?action=process&sort_by=unique_scans_n&page_size=24&page=2" rel="next$nofollow">Next</a></li><li class="unavailable">(24 products per page)</li></ul>'
		. "\n"
);

#test label query
$request_ref->{current_link} = '/label/organic';
is(
	display_pagination($request_ref, $count, $limit, $page),
	'<ul id="pages" class="pagination"><li class="unavailable">Pages:</li><li class="current"><a href="">1</a></li><li><a href="/label/organic/2">2</a></li><li><a href="/label/organic/2" rel="next$nofollow">Next</a></li><li class="unavailable">(24 products per page)</li></ul>'
		. "\n"
);

# check integrity of display_preferences_api json structure
eval {display_preferences_api($request_ref, 'en');};
print("\n");
is($request_ref->{structured_response}[0]{name}, 'Not important');
is($request_ref->{structured_response}[0]{id}, 'not_important');
is($request_ref->{structured_response}[1]{name}, 'Important');
is($request_ref->{structured_response}[1]{id}, 'important');
is($request_ref->{structured_response}[1]{factor}, 1);
is($request_ref->{structured_response}[2]{name}, 'Very important');
is($request_ref->{structured_response}[2]{id}, 'very_important');
is($request_ref->{structured_response}[2]{factor}, 2);
is($request_ref->{structured_response}[3]{name}, 'Mandatory');
is($request_ref->{structured_response}[3]{id}, 'mandatory');
is($request_ref->{structured_response}[3]{factor}, 4);
is($request_ref->{structured_response}[3]{minimum_match}, 20);

# should not loose the second facet at the end of the url on redirection
my $facets_ref = {
	tags => [
		{
			'tagtype' => 'categories',
			'tagid' => 'en:bread'
		}
	],
	'tagtype' => 'categories',
	'groupby_tagtype' => 'data_quality',
	'tagid' => 'en:bread'
};

my $apache_util_module = mock 'Apache2::RequestUtil' => (
	add => [
		'request' => sub {
			# Return a mock Apache request object
			my $r = {};
			bless $r, 'Apache2::RequestRec';

			return $r;
		},
	]
);

my $request_rec_module = mock 'Apache2::RequestRec' => (
	add => [
		'rflush' => sub {
			# Do nothing, am just mocking the method
		},
		'status' => sub {
			# Do nothing, am just mocking the method
		},
		'headers_out' => sub {
			# Do nothing, am just mocking the method

		},
	]
);

my $display_module = mock 'ProductOpener::Display' => (
	override => [
		'redirect_to_url',
		sub {
			# Do nothing, am just mocking the method
		}
	]
);

display_tag_page($facets_ref);

is($facets_ref->{'current_link'}, '/facets/categories/Breads/data-quality');
is($facets_ref->{'redirect'}, '/facets/categories/Breads/data-quality');

$request_ref->{body_json}{labels_tags} = 'en:organic';
is(request_param($request_ref, 'unexisting_field'), undef);
is(request_param($request_ref, 'labels_tags'), 'en:organic') or diag Dumper request_param($request_ref, 'labels_tags');

# tests of the display of products with the new nutrition schema (version 1003)
my @display_tests = (
	[
		"nutrition-facts-table",
		{
			nutrition_data => "on",
			serving_size => "100g",
			serving_quantity => 100,
			nutrition_data_per => "100g",
			product_type => "food",
			code => "0000109165808",
			id => "0000109165808",
			categories => "",
			categories_tags => [],
			nutrition => {
				aggregated_set => {
					nutrients => {
						caffeine => {
							unit => "g",
							value => 2
						},
						calcium => {
							unit => "g",
							value => 0.3
						},
						carbohydrates => {
							unit => "g",
							value => 0
						},
						energy => {
							unit => "kJ",
							value => 0
						},
						"energy-kcal" => {
							unit => "kcal",
							value => 0
						},
						fat => {
							unit => "g",
							value => 0
						},
						proteins => {
							unit => "g",
							value => 0
						},
						salt => {
							unit => "g",
							value => 3.75
						},
						sodium => {
							unit => "g",
							value => 1.5
						}
					},
					preparation => "as_sold",
					per => "100g"
				}
			}
		}
	],
	[
		"nutrition-facts-table-liquid",
		{
			nutrition_data => "on",
			serving_size => "100ml",
			serving_quantity => 100,
			nutrition_data_per => "100ml",
			product_type => "food",
			code => "0000109165808",
			id => "0000109165808",
			categories => "",
			categories_tags => [],
			nutrition => {
				aggregated_set => {
					nutrients => {
						caffeine => {
							unit => "g",
							value => 2
						},
						calcium => {
							unit => "g",
							value => 0.3
						},
						carbohydrates => {
							unit => "g",
							value => 0
						},
						energy => {
							unit => "kJ",
							value => 0
						},
						"energy-kcal" => {
							unit => "kcal",
							value => 0
						},
						fat => {
							unit => "g",
							value => 0
						},
						proteins => {
							unit => "g",
							value => 0
						},
						salt => {
							unit => "g",
							value => 3.75
						},
						sodium => {
							unit => "g",
							value => 1.5
						}
					},
					preparation => "as_sold",
					per => "100ml"
				}
			}
		}
	],
	[
		"nutrition-facts-table-no-nutrition-data",
		{
			nutrition_data => "on",
			serving_size => "100g",
			serving_quantity => 100,
			nutrition_data_per => "100g",
			product_type => "food",
			code => "0000109165808",
			id => "0000109165808",
			categories => "",
			categories_tags => [],
			nutrition => {
				aggregated_set => {
					nutrients => {},
					preparation => "as_sold"
				}
			}
		}
	],
	[
		"nutrition-facts-table-pet-food",
		{
			nutrition_data => "on",
			serving_size => "100g",
			serving_quantity => 100,
			nutrition_data_per => "100g",
			product_type => "petfood",
			code => "0000109165808",
			id => "0000109165808",
			categories => "",
			categories_tags => [],
			nutrition => {
				aggregated_set => {
					nutrients => {
						carbohydrates => {
							unit => "g",
							value => 0
						},
						energy => {
							unit => "kJ",
							value => 0
						},
						"energy-kcal" => {
							unit => "kcal",
							value => 0
						},
						fat => {
							unit => "g",
							value => 2
						},
						fiber => {
							unit => "g",
							value => 0.25
						}
					},
					preparation => "as_sold",
					per => "100g"
				}
			}
		}
	],
	[
		"nutrition-facts-table-with-comparisons",
		{
			nutrition_data => "on",
			serving_size => "100g",
			serving_quantity => 100,
			nutrition_data_per => "100g",
			product_type => "food",
			code => "0000109165808",
			id => "0000109165808",
			categories => "",
			categories_tags => [],
			nutrition => {
				aggregated_set => {
					nutrients => {
						carbohydrates => {
							unit => "g",
							value => 0
						},
						energy => {
							unit => "kJ",
							value => 0
						},
						fat => {
							unit => "g",
							value => 0
						},
						salt => {
							unit => "g",
							value => 3.75
						}
					},
					preparation => "as_sold",
					per => "100g"
				}
			}
		},
		[
			{
				name => "Spreads",
				n => 1,
				count => 100,
				values => {
					energy => {mean => 10},
					fat => {mean => 20},
					"saturated-fat" => {mean => 30},
					sugars => {mean => 40},
					salt => {mean => 50}
				},
				id => "en:spreads",
				show => 1,
				link => "/facets/categories/en:spreads"
			}
		]
	],
	[
		"nutrition-facts-table-many-decimals",
		{
			nutrition_data => "on",
			serving_size => "100g",
			serving_quantity => 100,
			nutrition_data_per => "100g",
			product_type => "food",
			code => "0000109165809",
			id => "0000109165809",
			categories => "",
			categories_tags => [],
			nutrition => {
				aggregated_set => {
					nutrients => {
						carbohydrates => {
							unit => "g",
							value => 16.66666666667
						},
						energy => {
							unit => "kJ",
							value => 102.3456
						},
						"energy-kcal" => {
							unit => "kcal",
							value => 24.46309751434
						},
						fat => {
							unit => "g",
							value => 0.04333333333
						},
						proteins => {
							unit => "g",
							value => 1.333333
						},
						salt => {
							unit => "g",
							value => 0.133333333333333
						},
						calcium => {
							unit => "g",
							value => 0.0000123,
							source => "packaging"
						},
					},
					preparation => "as_sold",
					per => "100g"
				}
			}
		}
	]
);

# load the necessary taxonomy for the tests
build_all_taxonomies(0);
$ProductOpener::Display::nutriment_table = 'off_europe';

# populate the hash for the comparison column tests
%ProductOpener::Stats::categories_stats_per_country = (
	'fr' => {
		'fr:pates-a-tartiner' => {
			stats => 1,
			id => 'fr:pates-a-tartiner',
			count => 100,
			n => 1,
			values => {
				energy => {mean => 10},
				fat => {mean => 20},
				"saturated-fats" => {mean => 30},
				sugars => {mean => 40},
				salt => {mean => 50}
			},
		},
		'fr:boissons' => {
			stats => 1,
			id => 'fr:boissons',
			count => 50,
			n => 1,
			values => {
				energy => {mean => 50},
				fat => {mean => 0},
				'saturated-fat' => {mean => 0},
				sugars => {mean => 12},
				salt => {mean => 0},
			},
		},
	},
	'en' => {
		'en:snacks' => {
			stats => 1,
			id => 'en:snacks',
			count => 25,
			n => 1,
			values => {
				energy => {mean => 500},
				fat => {mean => 25},
				'saturated-fat' => {mean => 6},
				sugars => {mean => 35},
				salt => {mean => 1.5},
			},
		},
	},
);

foreach my $test_ref (@display_tests) {
	my $testid = $test_ref->[0];
	my $product_test_ref = $test_ref->[1];
	my $comparisons_ref = $test_ref->[2];
	my $request_ref = $test_ref->[3];

	my $nutrition_facts_panel = data_to_display_nutrition_table($product_test_ref, $comparisons_ref, $request_ref);

	compare_to_expected_results($nutrition_facts_panel, "$expected_result_dir/$testid.json",
		$update_expected_results, {id => $testid});

}

# Test that the nutrition values are localized: they are stored in a language independent format
# (e.g. 1.1 and 1300.366), so they must be displayed with the decimal and thousand separators of the
# current language, and comparison percentages must use the percent and plus signs of the language.
# Values are also rounded for display (as in the rest of the website), and values that are not 0
# must not be displayed as a 0.
# Also test the category stats column, and the energy value in kcal in the comparison column.

my $product_localized_ref = {
	nutrition_data => "on",
	serving_size => "100g",
	serving_quantity => 100,
	nutrition_data_per => "100g",
	product_type => "food",
	code => "0000109165808",
	id => "0000109165808",
	categories => "",
	categories_tags => [],
	# category stats, displayed in a column
	stats => 1,
	values => {
		energy => {mean => 1234.5678},
		fat => {mean => 0.0502},
	},
	nutrition => {
		aggregated_set => {
			nutrients => {
				energy => {unit => "kJ", value => 1890.5},
				fat => {unit => "g", value => 12.34},
				carbohydrates => {unit => "g", value => 14.0666666666667},
				salt => {unit => "g", value => 0.0502},
				sugars => {unit => "g", value => 0.0000718},
			},
			preparation => "as_sold",
			per => "100g",
		}
	}
};

my $comparisons_localized_ref = [
	{
		name => "Aufstriche",
		n => 1,
		count => 100,
		show => 1,
		link => "/facets/categories/de:aufstriche",
		id => "de:aufstriche",
		nutrients => {
			energy => {mean => 1500, mean_percent => 25.5},
			fat => {mean => 10, mean_percent => -19},
			carbohydrates => {mean => 14, mean_percent => 0.2},
			salt => {mean => 0.6, mean_percent => 11},
		},
	}
];

$lc = 'de';

my $nutrition_facts_panel_localized
	= data_to_display_nutrition_table($product_localized_ref, $comparisons_localized_ref, {styles => ''});

compare_to_expected_results(
	$nutrition_facts_panel_localized, "$expected_result_dir/nutrition-facts-table-localized.json",
	$update_expected_results, {id => 'nutrition-facts-table-localized'}
);

$lc = 'en';

# verify nutrition value rounding across additional locales (ar, fr)
{
	my $rounding_product_ref = {
		nutrition_data => "on",
		nutrition_data_per => "100g",
		product_type => "food",
		code => "0000109165809",
		id => "0000109165809",
		nutrition => {
			aggregated_set => {
				nutrients => {
					energy => {unit => "kJ", value => 1234.5678},
					"energy-kcal" => {unit => "kcal", value => 295},
					fat => {unit => "g", value => 0.04333333333},
					"saturated-fat" => {unit => "g", value => 0.0012},
					carbohydrates => {unit => "g", value => 16.66666666667},
					sugars => {unit => "g", value => 0.293362222222222},
					fiber => {unit => "g", value => 12.34},
					proteins => {unit => "g", value => 0.104672555555556},
					salt => {unit => "g", value => 0.0502},
					calcium => {unit => "g", value => 0.0000123, source => "packaging"},
				},
				preparation => "as_sold",
				per => "100g",
			}
		}
	};

	$lc = 'ar';
	my $ar_table = data_to_display_nutrition_table($rounding_product_ref, undef, {styles => ''});
	my %ar_rows = map {$_->{nid} => $_->{columns}[0]{value}} @{$ar_table->{nutrition_table}{rows}};
	is($ar_rows{energy}, "1,234.6 kJ<br>(295 kcal)", "ar: energy rounds to 1 decimal");
	is($ar_rows{fat}, "0.043 g", "ar: small value < 1 preserves 2 significant digits");
	is($ar_rows{"saturated-fat"}, "0.0012 g", "ar: exact 2-sig-fig small value is kept");
	is($ar_rows{carbohydrates}, "16.7 g", "ar: calculated value >= 1 rounds to 1 decimal");
	is($ar_rows{sugars}, "0.29 g", "ar: tenths value < 1 rounds to 2 significant digits");
	is($ar_rows{fiber}, "12.34 g", "ar: existing 2-decimal value is preserved");
	is($ar_rows{proteins}, "0.1 g", "ar: trailing zero after rounding is stripped");
	is($ar_rows{salt}, "0.05 g", "ar: 0.0502 rounds to 0.05");
	is($ar_rows{calcium}, "0.000012 g", "ar: scientific notation formats to 2 sig figs");

	$lc = 'fr';
	my $fr_table = data_to_display_nutrition_table($rounding_product_ref, undef, {styles => ''});
	my %fr_rows = map {$_->{nid} => $_->{columns}[0]{value}} @{$fr_table->{nutrition_table}{rows}};
	is($fr_rows{carbohydrates}, "16,7 g", "fr: uses comma decimal with 1 decimal place");
	is($fr_rows{fat}, "0,043 g", "fr: uses comma decimal with 2 significant digits");
	is($fr_rows{fiber}, "12,34 g", "fr: preserves 2 decimals with comma separator");
	is($fr_rows{calcium}, "0,000012 g", "fr: formats scientific notation with comma decimal");

	$lc = 'en';
}

# test the generation of the comparison column of products with the new nutrition schema (version 1003)
my @comparison_tests = (
	[
		"comparisons",
		{
			product => {
				nutrition_data => "on",
				serving_size => "100g",
				serving_quantity => 100,
				nutrition_data_per => "100g",
				product_type => "food",
				code => "0000109165808",
				id => "0000109165808",
				categories => "",
				categories_tags => [],
				nutrition => {
					aggregated_set => {
						nutrients => {
							"fat" => {
								value => 30.9
							},
							"salt" => {
								value => undef
							},
							"energy" => {
								value => 2252
							},
						},
						preparation => "as_sold",
						per => "100g",
					}
				},
				categories_tags => [
					"en:breakfasts", "en:spreads",
					"en:sweet-spreads", "fr:pates-a-tartiner",
					"en:hazelnut-spreads", "en:chocolate-spreads",
					"en:cocoa-and-hazelnuts-spreads"
				]
			},
			target_lc => "fr",
			target_cc => "fr",
			max_number_of_categories => 3
		},
	]
);

foreach my $test_ref (@comparison_tests) {
	my $testid = $test_ref->[0];
	my $product_test_ref = $test_ref->[1]{product};
	my $target_cc = $test_ref->[1]{target_cc};
	my $target_lc = $test_ref->[1]{target_lc};
	my $max_number_of_categories = $test_ref->[1]{max_number_of_categories};

	my $comparisons
		= compare_product_nutrition_facts_to_categories($product_test_ref, $target_lc, $target_cc,
		$max_number_of_categories);

	compare_to_expected_results($comparisons, "$expected_result_dir/$testid.json",
		$update_expected_results, {id => $testid});

}

# compare_product_nutrition_facts_to_categories ignores categories that are not taxonomized (#6853)
my $comparisons_with_untaxonomized = compare_product_nutrition_facts_to_categories(
	{
		nutrition_data_per => "100g",
		nutrition => {
			aggregated_set => {
				nutrients => {"fat" => {value => 10}},
				preparation => "as_sold",
				per => "100g",
			}
		},
		categories_tags => ["en:vegan", "en:non-existent-category-12345"]
	},
	"en", "fr", 3
);
is(scalar @$comparisons_with_untaxonomized, 0, "untaxonomized categories are ignored for comparisons");

is([ProductOpener::Display::get_search_field_title_and_details("additives_n")],
	["Number of additives", "", "", "allowDecimals:false,\n"]);
is([ProductOpener::Display::get_search_field_title_and_details("nova_group")],
	["NOVA group", "", "", "allowDecimals:false,\n"]);
is([ProductOpener::Display::get_search_field_title_and_details("fat")], ["Fat", " (g for 100 g / 100 ml)", "g", ""]);

# canonicalize_request_tags_and_redirect_to_canonical_url
my $tags_ref = ProductOpener::Display::canonicalize_request_tags_and_redirect_to_canonical_url(
	{tags => [{tagtype => "stores", tagid => "Super Marché"}]});
is(
	$tags_ref,
	[
		{
			'canon_tagid' => undef,
			'display_tag' => "Super March\x{e9}",
			'new_tagid' => "Super March\x{e9}",
			'new_tagid_path' => '/facets/stores/Super%20March%C3%A9',
			'tagid' => "Super March\x{e9}",
			'tagtype' => 'stores',
			'tagtype_name' => 'store',
			'tagtype_path' => '/facets/stores'
		}
	]
) or diag Dumper $tags_ref;

# Test that input set columns have distinct short names (fixes #14778)
$lc = 'en';
my $input_sets_table_ref = data_to_display_nutrition_table(
	{
		nutrition => {
			input_sets => [
				{source => "packaging", preparation => "as_sold", per => "100g", nutrients => {sugars => {value => 1}}},
				{
					source => "packaging",
					preparation => "prepared",
					per => "100g",
					nutrients => {sugars => {value => 2}}
				},
				{source => "estimate", preparation => "as_sold", per => "100g", nutrients => {sugars => {value => 3}}},
			],
		},
	},
	undef,
	{},
	1
);
is(
	[map {$_->{short_name} // ()} @{$input_sets_table_ref->{nutrition_table}{header}{columns}}],
	["100g", "prepared 100g", "100g (estimate)"],
	'input set columns have distinct short names'
) or diag Dumper $input_sets_table_ref->{nutrition_table}{header};

# Test that aggregated set column short names are formatted correctly (fixes #14778)
for my $case (
	{preparation => "as_sold", expected => "100g"},
	{preparation => "unprepared", expected => "100g"},
	{preparation => "prepared", expected => "prepared 100g"},
	)
{
	my $table_ref = data_to_display_nutrition_table(
		{
			nutrition => {
				aggregated_set => {
					preparation => $case->{preparation},
					per => "100g",
				},
			},
		},
		undef,
		{},
		0
	);
	is(
		[map {$_->{short_name} // ()} @{$table_ref->{nutrition_table}{header}{columns}}],
		[$case->{expected}],
		"aggregated set ($case->{preparation}) short name is $case->{expected}"
	) or diag Dumper $table_ref->{nutrition_table}{header};
}

# JSON facet requests must keep their requested taxonomy id. Canonical redirects
# to display-name URLs can fail on staging and break API clients.
my $json_facet_request_ref = {
	tags => [{tagtype => "categories", tagid => "breakfast-cereals"}],
	extension => "json",
	api => "v0",
};
ProductOpener::Display::canonicalize_request_tags_and_redirect_to_canonical_url($json_facet_request_ref);
is($json_facet_request_ref->{redirect}, undef, "API facet requests are not redirected");

my $html_facet_request_ref = {tags => [{tagtype => "categories", tagid => "breakfast-cereals"}]};
ProductOpener::Display::canonicalize_request_tags_and_redirect_to_canonical_url($html_facet_request_ref);
isnt($html_facet_request_ref->{redirect}, undef, "HTML facet requests retain canonical redirects");

# get_all_request_params handles defined body_json whether hash or non-hash
is(ProductOpener::Display::get_all_request_params({body_json => [1, 2, 3]}),
	{}, 'get_all_request_params safely ignores array body_json');
is(
	ProductOpener::Display::get_all_request_params({body_json => {tag => 'val'}}),
	{tag => 'val'},
	'get_all_request_params extracts hash body_json'
);

# a link to another host of the same domain would open the app on Android
{
	# assigned, not localized: local would only swap this file's imported aliases
	my ($saved_domain, $saved_lc) = ($ProductOpener::Config::server_domain, $lc);
	($ProductOpener::Config::server_domain, $lc) = ('openfoodfacts.org', 'de');
	is(
		donate_link({formatted_subdomain => 'https://de.openfoodfacts.org'}),
		'https://de.openfoodfacts.org/spenden',
		'donate_link uses the host of the request'
	);
	is(donate_link({}), 'https://world-de.openfoodfacts.org/spenden', 'donate_link without a request host');
	$ProductOpener::Config::server_domain = 'openbeautyfacts.org';
	is(
		donate_link({formatted_subdomain => 'https://de.openbeautyfacts.org'}),
		'https://world-de.openfoodfacts.org/spenden',
		'donate_link to another domain is kept'
	);
	($ProductOpener::Config::server_domain, $lc) = ($saved_domain, $saved_lc);
}

# cgi/search.pl imports :all from Display.pm and calls search_permalink() when the graph
# axis is invalid, so it must stay in @EXPORT_OK
is(
	search_permalink({current_link => '/cgi/search.pl?action=process&graph=1'}),
	'&rarr; <a href="/cgi/search.pl?action=display&graph=1&action=display">Change search criteria</a><br>',
	'search_permalink is exported and adds a permalink to the search page'
);

# graph titles are embedded in inline JavaScript: they must be encoded so that quotes
# cannot break the string literal, and "</script>" cannot close the script element
is(ProductOpener::Display::_encode_for_inline_js(q{</script>}),
	qq{"\\u003c/script>"}, 'inline JS encoding neutralizes </script>');
is(
	ProductOpener::Display::_encode_for_inline_js(q{it's "quoted"}),
	qq{"it's \\"quoted\\""},
	'inline JS encoding escapes double quotes'
);

# Highcharts parses HTML markup in text options: markup characters must be encoded as
# HTML entities before being embedded in the inline script, otherwise "fat<salt" renders
# as "fat" and "&lt;b&gt;" could become markup after Highcharts parses it.
is(ProductOpener::Display::_encode_for_highcharts_text(q{fat<salt}),
	qq{"fat&lt;salt"}, 'Highcharts text encoding displays "<" literally');
is(
	ProductOpener::Display::_encode_for_highcharts_text(q{</script><script>alert(1)</script>}),
	qq{"&lt;/script&gt;&lt;script&gt;alert(1)&lt;/script&gt;"},
	'Highcharts text encoding neutralizes script tags and does not leave "<" in the inline script'
);
is(
	ProductOpener::Display::_encode_for_highcharts_text(q{A & B "quoted" it's}),
	qq{"A &amp; B &quot;quoted&quot; it's"},
	'Highcharts text encoding escapes "&" and double quotes, JSON handles the rest'
);

# add_params_to_query: conditions on nutrients
{
	my $sugars = 'nutrition.aggregated_set.nutrients.sugars.value';
	my $salt = 'nutrition.aggregated_set.nutrients.salt.value';

	my @tests = (
		# one condition
		[{'sugars_100g' => '>10'}, {$sugars => {'$gt' => 10}}],
		[{'sugars_100g' => '<=10g'}, {$sugars => {'$lte' => 10}}],
		[{'sugars_100g' => '5'}, {$sugars => 5}],
		[{'sugars_prepared_100g' => '<5'}, {$sugars => {'$lt' => 5}}],
		# several conditions on the same nutrient: one operator per clause, as off-query applies only one
		[{'sugars_100g' => '>=10,<20'}, {$sugars => {'$gte' => 10}, '$and' => [{$sugars => {'$lt' => 20}}]}],
		[{'sugars_100g' => '5,>3'}, {$sugars => 5, '$and' => [{$sugars => {'$gt' => 3}}]}],
		# operator in the parameter name
		[{'sugars_100g>10g' => ''}, {$sugars => {'$gt' => 10}}],
		[{'sugars_100g>10' => undef}, {$sugars => {'$gt' => 10}}],
		[{'salt_100g<2' => 1}, {$salt => {'$lt' => 2}}],
		[{'sugars_100g>' => '10'}, {$sugars => {'$gte' => 10}}],
		[
			{'sugars_100g>10' => '', 'sugars_100g<20' => '', 'salt_100g<0.2' => ''},
			{$salt => {'$lt' => 0.2}, $sugars => {'$lt' => 20}, '$and' => [{$sugars => {'$gt' => 10}}]}
		],
		# with several conditions on tags
		[
			{'labels_tags' => 'en:organic,en:fair-trade', 'sugars_100g' => '>10,<20'},
			{
				$sugars => {'$gt' => 10},
				'$and' => [{labels_tags => 'en:organic'}, {labels_tags => 'en:fair-trade'}, {$sugars => {'$lt' => 20}}]
			}
		],
		[
			{'sugars_100g' => '>10,<20', 'traces_tags' => 'en:milk,en:nuts'},
			{
				$sugars => {'$gt' => 10},
				'$and' => [{$sugars => {'$lt' => 20}}, {traces_tags => 'en:milk'}, {traces_tags => 'en:nuts'}]
			}
		],
		# values that are not numbers
		[{'sugars_100g' => '>abc'}, {}],
		[{'sugars_100g' => '{"$gt":0}'}, {}],
		[{'sugars_100g' => {'$gt' => 0}}, {}],
		[{'sugars_100g' => 'nan,inf,>10'}, {$sugars => {'$gt' => 10}}],
		[{'sugars_100g' => ''}, {}],
	);

	foreach my $test_ref (@tests) {
		my ($params_ref, $expected_query_ref) = @$test_ref;
		my $name = join('&', map {$_ . '=' . ($params_ref->{$_} // '')} sort keys %$params_ref);
		my $query_ref = {};
		add_params_to_query($params_ref, $query_ref);
		is($query_ref, $expected_query_ref, "add_params_to_query: $name");
	}
}

# links of the language selector
{
	$texts{'test-french-only'} = {fr => 'test-french-only.html'};
	$texts{'test-english'} = {en => 'test-english.html'};
	my $french_only_ref = {text => 'test-french-only', language_neutral_link => '/test-french-only'};
	is(get_language_neutral_link($french_only_ref, 'de'), '/', 'text missing in the language and in English');
	is(get_language_neutral_link($french_only_ref, 'fr'), '/test-french-only', 'text that exists in the language');
	is(get_language_neutral_link({text => 'test-english', language_neutral_link => '/test-english'}, 'de'),
		'/test-english', 'text shown in English when missing in the language');
	delete @texts{'test-french-only', 'test-english'};

	my $search_ref = {
		language_neutral_link => '/search',
		query_parameters => 'user_id=a&search_terms="><b>&user_session=b&passwor%64=c&page=2'
	};
	is(
		get_language_neutral_link($search_ref, 'fr'),
		'/search?search_terms=&quot;&gt;&lt;b&gt;&amp;page=2',
		'query parameters are escaped, without credentials'
	);
	like($search_ref->{query_parameters}, qr/user_session=b/, 'the request is not modified');
	is(get_language_neutral_link({query_parameters => 'a=b'}, 'fr'), '/', 'page without a language neutral link');
}

done_testing();

