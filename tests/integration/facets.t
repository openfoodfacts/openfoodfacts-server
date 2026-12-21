#!/usr/bin/perl -w

use ProductOpener::PerlStandards;

use Test2::V0;
use ProductOpener::APITest qw/create_user edit_product execute_api_tests new_client wait_application_ready/;
use ProductOpener::Test qw/remove_all_products remove_all_users/;
use ProductOpener::TestDefaults qw/%default_user_form %empty_product_form/;
use ProductOpener::Orgs qw/create_org store_org/;

use File::Basename "dirname";

use Storable qw(dclone);

wait_application_ready(__FILE__);
remove_all_products();
remove_all_users();

# First user

my $ua = new_client();
my %create_user_args = (%default_user_form, (email => 'alice@gmail.com', userid => "alice"));
create_user($ua, \%create_user_args);

# Second user

my $ua2 = new_client();
my %create_user_args2 = (%default_user_form, (email => 'bob@gmail.com', userid => "bob"));
create_user($ua2, \%create_user_args2);

# Create some products to test facets

my @products = (
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000001',
			product_name => "Carrots - Organic - France - brand1, brand2",
			categories => "en:carrots",
			labels => "en:organic",
			origins => "en:france",
			brands => 'brand1, brand2',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000002',
			product_name => "Carrots - Fair trade, Organic - France - brand1",
			categories => "en:carrots",
			labels => "en:organic, en:fair-trade",
			origins => "en:france",
			brands => 'brand1',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000003',
			product_name => "Carrots - No label - Belgium - brand2",
			categories => "en:carrots",
			origins => "en:belgium",
			brands => 'brand2',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000004',
			product_name => "Carrots - Fair trade - Italy - brand1, brand2",
			categories => "en:carrots",
			labels => "en:fair-trade",
			origins => "en:italy",
			brands => 'brand1, brand2',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000005',
			product_name => "Bananas - Organic - France - brand2",
			categories => "en:bananas",
			labels => "en:organic",
			origins => "en:france",
			brands => 'brand2',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000006',
			product_name => "Bananas - Organic - Martinique - brand1",
			categories => "en:bananas",
			labels => "en:organic",
			origins => "en:martinique",
			brands => 'brand1',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000007',
			product_name => "Oranges - Organic - Spain - brand1, brand2, brand3",
			categories => "en:oranges",
			labels => "en:organic",
			origins => "en:spain",
			brands => 'brand1, brand2, brand3',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000008',
			product_name => "Oranges - Fair trade - Italy - brand3",
			categories => "en:oranges",
			labels => "en:fair-trade",
			origins => "en:italy",
			brands => 'brand3',
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000009',
			product_name => "Apples - Organic - France",
			categories => "en:apples",
			labels => "en:organic",
			origins => "en:france",
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000010',
			product_name => "Apples - Organic, Fair trade - France",
			categories => "en:apples",
			labels => "en:organic,en:fair-trade",
			origins => "en:france",
			emb_codes =>
				"FR 85.222.003 CE", # EU traceability code to check we normalize and query the code correctly (CE -> EC)
			countries => "France",
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000011',
			product_name => "Apples - Organic - France, Belgium, Canada",
			categories => "en:apples,en:vitamins",
			labels => "en:organic",
			origins => "en:france,en:belgium,en:canada",
		),
	},
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000012',
			product_name => "Chocolate - Organic, Fair trade - Martinique",
			categories => "en:chocolate",
			labels => "en:organic,en:fair-trade",
			origins => "en:martinique",
			lc => "en",
			ingredients_text_en => "Cocoa, sugar, vanilla, vitamiun C",
		),
	},
	# German product with accents in labels
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000013',
			product_name => "Chocolate - Organic, Café Label - Martinique",
			categories => "en:chocolate",
			labels => "en:organic,en:fair-trade,Café Label",
			lang => "de",
			lc => "de",
		),
	},
);

foreach my $product_ref (@products) {
	edit_product($ua, $product_ref);
}

# Create another product with a different contributor

edit_product(
	$ua2,
	{
		%{dclone(\%empty_product_form)},
		(
			code => '200000000101',
			product_name => "Yogurt - Organic, Fair trade - Martinique",
			categories => "en:yogurt",
			labels => "en:organic,en:fair-trade",
			origins => "en:france",
		),
	}
);

# Organizations for the org profile knowledge panel

my $org_ref = create_org("alice", "acme");
$org_ref->{name} = "ACME `Foods`";
$org_ref->{link} = "https://acme.example.com";
$org_ref->{customer_service} = {
	name => "ACME consumer service",
	address => "1 rue de la Paix\n75000 Paris",
	email => 'consumers@acme.example.com',
	phone => "+33 1 23 45 67 89",
};
$org_ref->{commercial_service} = {
	name => "ACME sales",
	link => " www.acme.example.com/sales ",
	info => "Open Monday to Friday",
};
store_org($org_ref);
my $empty_org_ref = create_org("alice", "empty-org");
$empty_org_ref->{link} = "javascript:alert(1)";
store_org($empty_org_ref);

# Note: expected results are stored in json files, see execute_api_tests
# We use the API with .json to test facets, in order to easily get the products that are returned
my $tests_ref = [
	{
		test_case => 'brand_brand1',
		method => 'GET',
		path => 'facets/brands/brand1.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'brand_-brand1',
		method => 'GET',
		path => 'facets/brands/-brand1.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'brand_brand2_brand_-brand1',
		method => 'GET',
		path => 'facets/brands/brand2/brands/-brand1.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'category_apples',
		method => 'GET',
		path => 'facets/categories/Apples.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'category_-apples',
		method => 'GET',
		path => 'facets/categories/-Apples.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'category_apples_label_organic',
		method => 'GET',
		path => 'facets/categories/Apples/labels/Organic.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'category_-apples_label_organic',
		method => 'GET',
		path => 'facets/categories/-Apples/labels/Organic.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'category_-apples_label_-organic',
		method => 'GET',
		path => 'facets/categories/-Apples/labels/-Organic.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'label_fair-trade_label_-organic',
		method => 'GET',
		path => 'facets/labels/Fair%20trade/labels/-Organic.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# test with 3 facets
	{
		test_case => 'category_bananas_label_organic_brand_brand1',
		method => 'GET',
		path => 'facets/categories/Bananas/labels/Organic/brands/Brand1.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'category_bananas_label_organic_brand_-brand1',
		method => 'GET',
		path => 'facets/categories/Bananas/labels/Organic/brands/-Brand1.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# Special unknown value, should match unexisting or empty tags array
	{
		test_case => 'brand_unknown',
		method => 'GET',
		path => 'facets/brands/unknown.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'brand_-unknown',
		method => 'GET',
		path => 'facets/brands/-unknown.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# For score tag types, unknown is a tag value, not a missing field.
	# nutri-score resolves to the nutriscore tag type.
	{
		test_case => 'nutrition-grades_unknown',
		method => 'GET',
		path => 'facets/nutrition-grades/unknown.json?fields=product_name,nutrition_grades_tags',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'nutri-score_unknown',
		method => 'GET',
		path => 'facets/nutri-score/unknown.json?fields=product_name,nutriscore_tags',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# EU packager code
	{
		test_case => 'packager-code_fr-85-222-003-ce',
		method => 'GET',
		path => 'facets/packager-codes/fr-85-222-003-ec.json?fields=product_name,emb_codes_tags',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'packager-code_fr-85-222-003-ec',    # not normalized code (ec instead of ce)
		method => 'GET',
		path => 'facets/packager-codes/fr-85-222-003-ec.json?fields=product_name,emb_codes_tags',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# contributor facet
	{
		test_case => 'contributor-alice',
		method => 'GET',
		path => 'facets/contributors/alice.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	{
		test_case => 'contributor-alice-case-normalization',
		method => 'GET',
		path => 'facets/contributors/ALICE.json?fields=product_name',
		expected_status_code => 200,
		expected_type => 'none',
		response_content_must_match => '"count"\s*:\s*13',
	},
	{
		test_case => 'contributor-bob',
		method => 'GET',
		path => 'facets/contributors/bob.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# contributor + another facet
	{
		test_case => 'contributor-alice-label_organic',
		method => 'GET',
		path => 'facets/contributors/alice/labels/Organic.json?fields=product_name',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# accented facet value in German
	{
		test_case => 'de-accented-cafe-label',
		method => 'GET',
		subdomain => 'world-de',
		path => 'facets/labels/Caf%C3%A9%20Label.json?fields=product_name,labels_tags',
		expected_status_code => 200,
		sort_products_by => 'product_name',
	},
	# facet alias that is the same as a facet type
	# https://github.com/openfoodfacts/openfoodfacts-server/issues/9708
	{
		test_case => 'category-vitamins',
		method => 'GET',
		path => 'facets/categories/Vitamins.json?fields=product_name,labels_tags',
		expected_status_code => 200,
	},
	# NOVA unknown knowledge panel, on request only
	{
		test_case => 'api-v3-tag-nova-groups-unknown-panel',
		method => 'GET',
		path => '/api/v3/tag/nova_groups/unknown?activate_knowledge_panel_nova_unknown=1',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-nova-groups-unknown-no-panel-by-default',
		method => 'GET',
		path => '/api/v3/tag/nova_groups/unknown',
		expected_status_code => 200,
	},
	# related categories knowledge panel, on request only (leaf category: no Query call)
	{
		test_case => 'api-v3-tag-category-canned-carrots-related-categories',
		method => 'GET',
		path => '/api/v3/tag/categories/en:canned-carrots?activate_knowledge_panel_related_categories=1',
		expected_status_code => 200,
		validate_openapi => {path_template => '/api/v3/tag/{tagtype}/{tag_or_tagid}'},
	},
	# packager code knowledge panel: name, address and link to the location
	{
		test_case => 'api-v3-tag-packager-code-fr',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/fr-85-222-003-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-packager-code-fi',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/fi-006-2-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-packager-code-uk',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/uk-1000-ec',
		expected_status_code => 200,
	},
	# names with a backtick, a line break or a backslash, and a code with empty coordinates
	{
		test_case => 'api-v3-tag-packager-code-backtick',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/de-by-10357-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-packager-code-line-break',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/ie-1888-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-packager-code-backslash',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/se-6668-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-packager-code-empty-coordinates',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/fr-42-205-007-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-packager-code-unknown',
		method => 'GET',
		path => '/api/v3/tag/emb_codes/fr-00-000-000-ec',
		expected_status_code => 200,
	},
	{
		test_case => 'packager-code-page-shows-panel',
		method => 'GET',
		path => '/facets/packager-codes/fr-85-222-003-ec',
		expected_status_code => 200,
		expected_type => 'html',
		response_content_must_match => '84 RTE DES SABLES, 85800 SAINT-GILLES-CROIX-DE-VIE',
	},
	# org profile knowledge panel: official site and contacts
	{
		test_case => 'api-v3-tag-org-profile',
		method => 'GET',
		path => '/api/v3/tag/editors/org-acme',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-org-profile-empty',
		method => 'GET',
		path => '/api/v3/tag/editors/org-empty-org',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-org-profile-excluded',
		method => 'GET',
		path => '/api/v3/tag/editors/org-acme?knowledge_panels_excluded=org_profile',
		expected_status_code => 200,
	},
	# test some redirects
	{
		test_case => 'redirect-facets-singulars',
		method => 'GET',
		path => '/category/vitamins',
		expected_status_code => 301,
		headers => {
			Location => '/facets/categories/vitamins',
		},
		expected_type => 'html',
	},
	{
		test_case => 'redirect-facets-search-with-json',
		method => 'GET',
		path => '/categories/vitamins.json',
		expected_status_code => 301,
		headers => {
			Location => '/facets/categories/vitamins.json',
		},
		expected_type => 'html',    # the redirect itself is html
	},
	{
		test_case => 'redirect-facets-search-with-json-and-query-parameter',
		method => 'GET',
		path => '/categories/vitamins.json?no_cache=1',
		expected_status_code => 301,
		headers => {
			Location => '/facets/categories/vitamins.json?no_cache=1',
		},
		expected_type => 'html',    # the redirect itself is html
	},
	{
		test_case => 'redirect-facets-search-with-json-query-parameter',
		method => 'GET',
		path => '/categories/vitamins?json=1',
		expected_status_code => 301,
		headers => {
			Location => '/facets/categories/vitamins?json=1',
		},
		expected_type => 'html',    # the redirect itself is html
	},
	{
		test_case => 'redirect-facets-with-multiple-query-parameters',
		method => 'GET',
		path => '/ingredients?filter=bon&status=unknown',
		expected_status_code => 301,
		headers => {
			Location => '/facets/ingredients?filter=bon&status=unknown',
		},
		expected_type => 'html',    # the redirect itself is html
	},
	{
		test_case => 'filtered-facets-world-link-keeps-filter',
		method => 'GET',
		subdomain => 'uk',
		path => '/facets/ingredients?filter=bon&status=unknown',
		expected_status_code => 200,
		expected_type => 'none',
		response_content_must_match =>
			'http:\/\/world\.openfoodfacts\.localhost\/facets\/ingredients\?filter=bon&amp;status=unknown',
	},
	{
		test_case => 'redirect-facets-agg-with-json',
		method => 'GET',
		path => '/categories.json',
		expected_status_code => 301,
		headers => {
			Location => '/facets/categories.json',
		},
		expected_type => 'html',    # the redirect itself is html
	},
	# additive facts knowledge panel
	{
		test_case => 'api-v3-tag-additive-e322-additive-facts-panel',
		method => 'GET',
		path => '/api/v3/tag/additives/e322',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-additive-e250-additive-facts-panel',
		method => 'GET',
		path => '/api/v3/tag/additives/e250',
		expected_status_code => 200,
		validate_openapi => {path_template => '/api/v3/tag/{tagtype}/{tag_or_tagid}'},
	},
	{
		test_case => 'api-v3-tag-additive-e330-additive-facts-panel',
		method => 'GET',
		path => '/api/v3/tag/additives/e330',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-additive-e100-additive-facts-panel-fr',
		method => 'GET',
		path => '/api/v3/tag/additives/e100?lc=fr',
		expected_status_code => 200,
		validate_openapi => {path_template => '/api/v3/tag/{tagtype}/{tag_or_tagid}'},
	},
	{
		test_case => 'api-v3-tag-additive-e120-additive-facts-panel',
		method => 'GET',
		path => '/api/v3/tag/additives/e120',
		expected_status_code => 200,
	},
	# a client that excludes the panel does not get it
	{
		test_case => 'api-v3-tag-additive-e250-additive-facts-panel-excluded',
		method => 'GET',
		path => '/api/v3/tag/additives/e250?knowledge_panels_excluded=additive_facts',
		expected_status_code => 200,
	},
	# a Wikipedia link alone is enough for the panel
	{
		test_case => 'api-v3-tag-additive-wikipedia-link-only-additive-facts-panel',
		method => 'GET',
		path => '/api/v3/tag/additives/methylsulfonylmethane',
		expected_status_code => 200,
	},
	{
		test_case => 'api-v3-tag-additive-unknown-no-additive-facts-panel',
		method => 'GET',
		path => '/api/v3/tag/additives/e99999',
		expected_status_code => 200,
	},
	# the panel (what the additive is) comes before the legacy risk block
	{
		test_case => 'additive-e250-page-additive-facts-panel-shown-once',
		method => 'GET',
		path => '/facets/additives/E250%20-%20Sodium%20nitrite',
		expected_status_code => 200,
		expected_type => 'none',
		response_content_must_match =>
			'(?s)^(?=.*panel_additive_facts.*high risk of consuming too much)(?=.*Preservatives are substances which prolong)(?=.*Sodium nitrite is the inorganic compound)(?=.*Re-evaluation of potassium nitrite)(?=.*class="exposure_table")',
		response_content_must_not_match =>
			'(?s)(Preservatives are substances which prolong.*){2}|(Sodium nitrite is the inorganic compound.*){2}|(Re-evaluation of potassium nitrite.*){2}',
	},
	# E100 has a Wikipedia link but no abstract: the panel shows the link, once on the page
	{
		test_case => 'additive-e100-page-additive-facts-panel-wikipedia-link-without-abstract',
		method => 'GET',
		path => '/facets/additives/E100%20-%20Curcumin',
		expected_status_code => 200,
		expected_type => 'none',
		response_content_must_match =>
			'(?s)^(?=.*panel_additive_facts.*Colours are substances which add)(?=.*en\.wikipedia\.org/wiki/Curcumin)',
		response_content_must_not_match =>
			'(?s)(Colours are substances which add.*){2}|(en\.wikipedia\.org/wiki/Curcumin.*){2}',
	},
	# E100 has a curated fr description and a Wikipedia link but no abstract:
	# the panel shows the curated text and the link, each once on the page
	{
		test_case => 'additive-e100-page-additive-facts-panel-curated-description-fr',
		method => 'GET',
		subdomain => 'fr',
		path => '/facets/additifs/E100%20-%20Curcumine',
		expected_status_code => 200,
		expected_type => 'none',
		response_content_must_match =>
			'(?s)^(?=.*panel_additive_facts.*curcumine ne pr.sente pas de risques connus)(?=.*Les colorants sont des substances)(?=.*re-evaluation of curcumin)(?=.*en\.wikipedia\.org/wiki/Curcumin)',
		response_content_must_not_match =>
			'(?s)(curcumine ne pr.sente pas de risques connus.*){2}|(Les colorants sont des substances.*){2}|(re-evaluation of curcumin.*){2}|(en\.wikipedia\.org/wiki/Curcumin.*){2}',
	},
];

# note: we need to execute the tests with bob, because we need authentication
# to see data quality panels
execute_api_tests(__FILE__, $tests_ref, $ua);

done_testing();
