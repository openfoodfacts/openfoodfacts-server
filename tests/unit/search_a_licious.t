#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use HTTP::Response;
use JSON::MaybeXS qw/decode_json encode_json/;

use ProductOpener::Config qw/$search_a_licious_url %server_options/;
use ProductOpener::SearchALicious qw/
	can_use_search_a_licious
	translate_query_to_search_a_licious
	translate_sort_by_to_search_a_licious
	build_search_a_licious_request
	execute_search_a_licious_query
	/;

{

	package MockUA;

	sub new ($class, $handler) {
		return bless {handler => $handler, requests => []}, $class;
	}

	sub request ($self, $req) {
		push @{$self->{requests}}, $req;
		return $self->{handler}->($req);
	}
}

subtest 'can_use_search_a_licious gating' => sub {
	local $ProductOpener::Config::search_a_licious_url = '';
	local $ProductOpener::Config::server_options{product_type} = 'food';
	local $ProductOpener::Config::server_options{producers_platform} = 0;

	is(can_use_search_a_licious({}, {}), 0, 'disabled when search_a_licious_url is empty');

	$ProductOpener::Config::search_a_licious_url = 'https://search.openfoodfacts.org';
	is(can_use_search_a_licious({}, {}), 1, 'enabled when URL is set on public food platform');
	is(can_use_search_a_licious({search_a_licious => 0}, {}), 0, 'disabled by search_a_licious=0');
	is(can_use_search_a_licious({obsolete => 1}, {}), 0, 'disabled for obsolete requests');
	is(can_use_search_a_licious({}, {obsolete => 1}), 0, 'disabled when query targets obsolete');

	local $ProductOpener::Config::server_options{producers_platform} = 1;
	is(can_use_search_a_licious({}, {}), 0, 'disabled on producers platform');

	local $ProductOpener::Config::server_options{producers_platform} = 0;
	local $ProductOpener::Config::server_options{product_type} = 'beauty';
	is(can_use_search_a_licious({}, {}), 0, 'disabled on non-food product_type');
};

subtest 'translate_query_to_search_a_licious' => sub {
	is(
		translate_query_to_search_a_licious(
			{_keywords => {'$all' => ['coca', 'cola']}},
			{search_terms => 'coca-cola (zero) 50%'}
		),
		'coca\\-cola \\(zero\\) 50%',
		'uses escaped raw search_terms and ignores _keywords'
	);

	is(
		translate_query_to_search_a_licious({_keywords => {'$all' => ['nutella', 'hazelnut']}}, {}),
		'nutella hazelnut',
		'translates _keywords $all when search_terms is absent'
	);

	is(
		translate_query_to_search_a_licious(
			{
				categories_tags => 'en:chocolates',
				brands_tags => {'$ne' => 'en:ferrero'},
				countries_tags => {'$in' => ['en:france', 'en:belgium']},
				labels_tags => {'$nin' => ['en:organic']},
			},
			{}
		),
		'-brands:"en:ferrero" AND categories:"en:chocolates" AND countries:("en:france" OR "en:belgium") AND -labels:("en:organic")',
		'translates scalar, $ne, $in, $nin tag filters'
	);

	# Note: $ne on brands_tags produces -brands:"en:ferrero", verify exact string
	is(translate_query_to_search_a_licious({brands_tags => {'$ne' => 'en:ferrero'}}, {}),
		'-brands:"en:ferrero"', 'translates $ne with leading minus before field name');

	is(
		translate_query_to_search_a_licious(
			{
				'nutriments.sugars_100g' => {'$gte' => 1.5, '$lt' => 15},
				additives_n => {'$lt' => 1},
			},
			{}
		),
		'additives_n:<1 AND nutriments.sugars_100g:>=1.5 AND nutriments.sugars_100g:<15',
		'translates numeric range comparisons'
	);

	is(translate_query_to_search_a_licious({nova_groups_tags => 'en:4-ultra-processed-food-and-drink-products'}, {}),
		'nova_group:"4"', 'translates nova_groups_tags to nova_group');

	is(
		translate_query_to_search_a_licious(
			{'$and' => [{categories_tags => 'en:snacks'}, {categories_tags => {'$ne' => 'en:chips'}}]}, {}
		),
		'((categories:"en:snacks") AND (-categories:"en:chips"))',
		'translates $and array'
	);

	is(translate_query_to_search_a_licious({packaging_tags => 'en:glass'}, {}),
		undef, 'returns undef for unsupported field packaging_tags');

	is(translate_query_to_search_a_licious({categories_tags => {'$exists' => 1}}, {}),
		undef, 'returns undef for unsupported operator $exists');
};

subtest 'translate_sort_by_to_search_a_licious' => sub {
	is(
		[translate_sort_by_to_search_a_licious('popularity', {}, 0)],
		[1, '-popularity_key'],
		'popularity -> -popularity_key'
	);
	is(
		[translate_sort_by_to_search_a_licious('unique_scans_n', {}, 0)],
		[1, '-unique_scans_n'],
		'unique_scans_n -> -unique_scans_n'
	);
	is(
		[translate_sort_by_to_search_a_licious('nutriscore_score', {}, 0)],
		[1, 'nutriscore_score'],
		'nutriscore_score -> nutriscore_score'
	);
	is([translate_sort_by_to_search_a_licious('created_t', {}, 0)], [1, '-created_t'], 'created_t -> -created_t');
	is(
		[translate_sort_by_to_search_a_licious('unique_scans_n', {}, 1)],
		[1, undef],
		'uses relevance (undef sort_by) when search_terms present without explicit sort'
	);
	is(
		[translate_sort_by_to_search_a_licious('unique_scans_n', {sort_by_explicit => 1}, 1)],
		[1, '-unique_scans_n'],
		'honors explicit sort_by even when search_terms is present'
	);
	is([translate_sort_by_to_search_a_licious('product_name', {}, 0)], [0, undef], 'product_name triggers fallback');
};

subtest 'build_search_a_licious_request' => sub {
	my $req = build_search_a_licious_request(
		{lc => 'fr', search_terms => 'chocolat', sort_by_explicit => 1},
		{_keywords => {'$all' => ['chocolat']}, countries_tags => 'en:france'},
		'popularity', 24, 2
	);
	is(
		$req,
		{
			q => 'chocolat AND countries:"en:france"',
			page => 2,
			page_size => 24,
			fields => ['code'],
			langs => ['fr'],
			sort_by => '-popularity_key',
		},
		'builds expected POST /search payload'
	);

	is(build_search_a_licious_request({lc => 'en'}, {}, 'popularity', 100, 101),
		undef, 'returns undef when page * page_size > 10000');
};

subtest 'execute_search_a_licious_query with mock HTTP client' => sub {
	local $ProductOpener::Config::search_a_licious_url = 'https://search.example.org/';

	my $ua_ok = MockUA->new(
		sub ($http_req) {
			my $res = HTTP::Response->new(200, 'OK');
			$res->content(
				encode_json(
					{
						count => 42,
						took => 12,
						hits => [{code => '3017620422003'}, {code => '3017620425035'}],
					}
				)
			);
			return $res;
		}
	);

	my $debug = '';
	my $result = execute_search_a_licious_query(
		{lc => 'fr', search_terms => 'nutella'},
		{_keywords => {'$all' => ['nutella']}},
		'unique_scans_n', 20, 1, \$debug, $ua_ok
	);

	is(
		$result,
		{count => 42, codes => ['3017620422003', '3017620425035'], took => 12},
		'parses count and preserves hit code order'
	);
	is($ua_ok->{requests}[0]->uri->as_string, 'https://search.example.org/search', 'strips trailing slash on endpoint');
	like($debug, qr/fulfilled by search_a_licious/, 'records fulfillment in data_debug');

	my $ua_err = MockUA->new(
		sub ($http_req) {
			return HTTP::Response->new(503, 'Service Unavailable');
		}
	);
	$debug = '';
	my $err_result = execute_search_a_licious_query(
		{lc => 'en', search_terms => 'nutella'},
		{_keywords => {'$all' => ['nutella']}},
		'unique_scans_n', 20, 1, \$debug, $ua_err
	);
	is($err_result, undef, 'returns undef on HTTP 503 for MongoDB fallback');
	like($debug, qr/falling back to MongoDB/, 'records fallback in data_debug');

	my $ua_unused = MockUA->new(sub {fail('HTTP should not be called for untranslatable query');});
	my $untranslatable = execute_search_a_licious_query(
		{lc => 'en'},
		{packaging_tags => 'en:glass'},
		'unique_scans_n', 20, 1, \$debug, $ua_unused
	);
	is($untranslatable, undef, 'returns undef without HTTP call for untranslatable query');
};

done_testing();
