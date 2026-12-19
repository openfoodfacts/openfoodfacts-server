#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Path qw(make_path);
use File::Temp qw(tempdir);
use Storable qw(dclone);

use ProductOpener::Config qw/:all/;
use ProductOpener::Data qw/get_products_collection/;
use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Products qw/product_path_from_id retrieve_product/;
use ProductOpener::Redis qw/push_product_update_to_redis/;
use ProductOpener::Store qw/retrieve_object store_object write_json/;

require(abs_path(dirname(__FILE__) . "/../../scripts/scanbot.pl"));

# A. Target database lookup across flavors and invalid config entries
is(get_scanbot_target_database({_id => '001', product_type => 'food'}), 'off', 'food product resolves to off database');
is(get_scanbot_target_database({_id => '002', product_type => 'beauty'}),
	'obf', 'beauty product resolves to obf database');
is(get_scanbot_target_database({_id => '003', product_type => 'petfood'}),
	'opff', 'petfood product resolves to opff database');
is(get_scanbot_target_database({_id => '004', product_type => 'product'}),
	'opf', 'generic product resolves to opf database');
is(get_scanbot_target_database({_id => '005', product_type => 'unknown_type'}),
	undef, 'unknown product_type returns undef without autovivifying other_servers');
ok(
	!exists $ProductOpener::Config::options{other_servers}{''},
	'unknown product_type did not autovivify empty key in other_servers'
);

{
	local $ProductOpener::Config::options{other_servers} = {
		off => {mongodb => 'off'},
		obf => {mongodb => ''},
		opff => {},
	};
	is(get_scanbot_target_database({_id => '006', product_type => 'beauty'}),
		undef, 'empty mongodb database config returns undef');
	is(get_scanbot_target_database({_id => '007', product_type => 'petfood'}),
		undef, 'missing mongodb key in other_servers entry returns undef');
	is(get_scanbot_target_database({_id => '008', product_type => 'product'}),
		undef, 'missing server entry in other_servers returns undef');
}

# B. Persistence flow, routing, obsolete collections, and Redis failure guards
my @store_calls;
my @collection_calls;
my @replace_calls;
my @redis_calls;
my $replace_behavior = 'succeed';

my $fake_collection = bless({}, 'FakeScanbotCollection');
{

	package FakeScanbotCollection;

	sub replace_one ($self, $filter, $doc, $opts) {
		push @replace_calls,
			{
			filter => $filter,
			doc => ::dclone($doc),
			opts => $opts,
			};
		if ($replace_behavior eq 'die') {
			die("simulated MongoDB write failure\n");
		}
		if ($replace_behavior eq 'falsy') {
			return 0;
		}
		return 1;
	}
}

local *main::get_products_collection = sub ($params_ref = {}) {
	push @collection_calls, dclone($params_ref);
	return $fake_collection;
};
local *main::push_product_update_to_redis = sub ($product_ref, $change_ref, $action) {
	push @redis_calls,
		{
		code => $product_ref->{code},
		change => dclone($change_ref),
		action => $action,
		};
	return;
};

sub reset_tracking () {
	@store_calls = ();
	@collection_calls = ();
	@replace_calls = ();
	@redis_calls = ();
	$replace_behavior = 'succeed';
	return;
}

{
	local *main::store_object = sub ($path, $ref) {
		push @store_calls, {path => $path, doc => dclone($ref)};
		return 1;
	};

	# 1. Configured default flavor + timestamp normalization
	reset_tracking();
	my $food_product = {
		_id => '3017620422003',
		code => '3017620422003',
		product_type => 'food',
		created_t => 1765000000.9,
		last_updated_t => 1700000000.5,
	};
	ok(persist_scanbot_product_update($food_product, '301/762/042/2003', '2026'),
		'configured food product update persisted');
	is(scalar @store_calls, 1, 'store_object called once for food product');
	is(scalar @collection_calls, 1, 'get_products_collection called once for food product');
	is($collection_calls[0], {database => 'off', obsolete => undef}, 'food product routed to off.products');
	is(scalar @replace_calls, 1, 'replace_one called once for food product');
	is($replace_calls[0]{doc}{created_t}, 1765000000, 'created_t normalized to integer before MongoDB write');
	like($replace_calls[0]{doc}{last_updated_t}, qr/\A\d+\z/, 'last_updated_t set to integer CORE::time()');
	is(scalar @redis_calls, 1, 'Redis notified after successful MongoDB persistence');

	# 2. Other product flavor + obsolete collection routing
	reset_tracking();
	my $obsolete_beauty_product = {
		_id => '3600541234567',
		code => '3600541234567',
		product_type => 'beauty',
		obsolete => 'on',
		created_t => 1765000100.25,
	};
	ok(persist_scanbot_product_update($obsolete_beauty_product, '360/054/123/4567', '2026'),
		'obsolete beauty product update persisted');
	is(
		$collection_calls[0],
		{database => 'obf', obsolete => 'on'},
		'obsolete beauty product routed to obf.products_obsolete'
	);
	is(scalar @redis_calls, 1, 'Redis notified for obsolete beauty product');

	# 3. Missing target database: must not write .sto, MongoDB, or Redis
	reset_tracking();
	my $unknown_product = {
		_id => '9999999999991',
		code => '9999999999991',
		product_type => 'unknown_type',
		last_updated_t => 1700000000,
	};
	my $missing_warnings = warnings {
		is(persist_scanbot_product_update($unknown_product, '999/999/999/9991', '2026'),
			0, 'missing database config returns 0 and skips product persistence');
	};
	like(
		$missing_warnings->[0],
		qr/Skipping product persistence for 9999999999991/,
		'warning emitted for missing database'
	);
	is(scalar @store_calls, 0, 'store_object skipped when target database is missing');
	is(scalar @collection_calls, 0, 'get_products_collection skipped when target database is missing');
	is(scalar @replace_calls, 0, 'MongoDB replace_one skipped when target database is missing');
	is(scalar @redis_calls, 0, 'Redis notification prevented when target database is missing');
	is($unknown_product->{last_updated_t}, 1700000000, 'product last_updated_t left unchanged when skipped');

	# 4. Empty database name in config: must not fall back to default server or notify Redis
	reset_tracking();
	{
		local $ProductOpener::Config::options{other_servers} = {opff => {mongodb => ''},};
		my $empty_db_product = {
			_id => '9999999999992',
			code => '9999999999992',
			product_type => 'petfood',
		};
		my $empty_warnings = warnings {
			is(persist_scanbot_product_update($empty_db_product, '999/999/999/9992', '2026'),
				0, 'empty database config returns 0 and skips product persistence');
		};
		like(
			$empty_warnings->[0],
			qr/Skipping product persistence for 9999999999992/,
			'warning emitted for empty database name'
		);
		is(scalar @store_calls, 0, 'store_object skipped for empty database name');
		is(scalar @collection_calls, 0, 'no fallback to default MongoDB database for empty database name');
		is(scalar @replace_calls, 0, 'MongoDB replace_one skipped for empty database name');
		is(scalar @redis_calls, 0, 'Redis notification prevented for empty database name');
	}

	# 5. Failed MongoDB persistence (falsy return and exception): must not notify Redis
	reset_tracking();
	$replace_behavior = 'falsy';
	my $failed_mongo_product = {
		_id => '9999999999993',
		code => '9999999999993',
		product_type => 'product',
	};
	my $falsy_warnings = warnings {
		is(persist_scanbot_product_update($failed_mongo_product, '999/999/999/9993', '2026'),
			0, 'falsy replace_one result returns 0');
	};
	like(
		$falsy_warnings->[0],
		qr/MongoDB persistence failed for 9999999999993/,
		'warning emitted when replace_one fails'
	);
	is(scalar @replace_calls, 1, 'replace_one attempted for valid target database');
	is(scalar @redis_calls, 0, 'Redis notification prevented after falsy MongoDB replace_one');

	reset_tracking();
	$replace_behavior = 'die';
	ok(dies {persist_scanbot_product_update($failed_mongo_product, '999/999/999/9993', '2026')},
		'exception from MongoDB replace_one propagates');
	is(scalar @redis_calls, 0, 'Redis notification prevented when MongoDB replace_one throws');

	# 6. Deleted product preserves scanbot behavior (no MongoDB upsert, still updates .sto and Redis)
	reset_tracking();
	my $deleted_product = {
		_id => '9999999999994',
		code => '9999999999994',
		product_type => 'food',
		deleted => 1,
	};
	ok(persist_scanbot_product_update($deleted_product, '999/999/999/9994', '2026'), 'deleted product handled cleanly');
	is(scalar @store_calls, 1, 'store_object runs for deleted product');
	is(scalar @collection_calls, 0, 'deleted product does not call get_products_collection');
	is(scalar @replace_calls, 0, 'deleted product does not upsert into MongoDB');
	is(scalar @redis_calls, 1, 'Redis notified for deleted product');
}

# C. Coordinated scans.json persistence and incremental retry without $state_file
{
	my $tmp_products = tempdir(CLEANUP => 1);
	local $BASE_DIRS{PRODUCTS} = $tmp_products;

	my $code = '3017620422003';
	my $path = product_path_from_id($code);
	my $product_dir = "$tmp_products/$path";
	make_path($product_dir);

	my $seed_product = {
		_id => $code,
		code => $code,
		product_type => 'food',
		created_t => 1765000000,
		last_updated_t => 1765000000,
	};
	store_object("$product_dir/product", $seed_product);

	my $old_counts = {
		scans_n => 5,
		unique_scans_n => 4,
		by_country => {fr => 4},
		ranks => {fr => 200},
	};
	write_json(
		"$product_dir/scans.json",
		{
			'2026' => {
				scans_n => $old_counts->{scans_n},
				unique_scans_n => $old_counts->{unique_scans_n},
				unique_scans_n_by_country => $old_counts->{by_country},
				unique_scans_rank_by_country => $old_counts->{ranks},
			},
		}
	);

	my $new_by_country = {fr => 10};
	my $new_ranks = {fr => 50};
	my $new_state_ref = {n => 12, u => 10, c => $new_by_country, t => ['top-100-fr-scans-2026']};

	my $run_coordinated = sub ($override_ref = {}) {
		my $product_ref = retrieve_product($code);
		$product_ref->{scans_n} = 12;
		$product_ref->{unique_scans_n} = 10;
		$product_ref->{popularity_tags} = ['top-100-fr-scans-2026'];
		if (exists $override_ref->{product_type}) {
			$product_ref->{product_type} = $override_ref->{product_type};
		}
		return persist_scanbot_scans_and_product(
			{
				code => $code,
				product_ref => $product_ref,
				path => $path,
				year => '2026',
				scans_n => 12,
				unique_scans_n => 10,
				by_country_ref => $new_by_country,
				ranks_ref => $new_ranks,
				update_scans => ($override_ref->{update_scans} // 1),
				update_popularity => ($override_ref->{update_popularity} // 1),
				dry_run => ($override_ref->{dry_run} // 0),
				comment => ($override_ref->{comment} // ''),
			}
		);
	};

	# 1. Missing database config does not update scans.json
	reset_tracking();
	my $missing_db_warnings = warnings {
		is($run_coordinated->({product_type => 'unknown_type'}), 0, 'missing DB returns 0');
	};
	like($missing_db_warnings->[0], qr/Skipping product persistence/, 'warning emitted for missing DB in scans flow');
	my $scans_after_missing = retrieve_object("$product_dir/scans");
	is($scans_after_missing->{'2026'}{scans_n}, 5, 'scans.json preserved when target database is missing');
	is(scalar @redis_calls, 0, 'Redis not called when target database is missing');

	# 2. Empty database config does not update scans.json
	reset_tracking();
	{
		local $ProductOpener::Config::options{other_servers} = {off => {mongodb => ''}};
		my $empty_db_warnings = warnings {
			is($run_coordinated->(), 0, 'empty DB returns 0');
		};
		like($empty_db_warnings->[0], qr/Skipping product persistence/, 'warning emitted for empty DB in scans flow');
		my $scans_after_empty = retrieve_object("$product_dir/scans");
		is($scans_after_empty->{'2026'}{scans_n}, 5, 'scans.json preserved when target database is empty');
		is(scalar @redis_calls, 0, 'Redis not called when target database is empty');
	}

	# 3. Falsy replace_one result does not update scans.json
	reset_tracking();
	$replace_behavior = 'falsy';
	my $falsy_scans_warnings = warnings {
		is($run_coordinated->(), 0, 'falsy replace_one returns 0');
	};
	like($falsy_scans_warnings->[0], qr/MongoDB persistence failed/, 'warning emitted on falsy replace_one');
	my $scans_after_falsy = retrieve_object("$product_dir/scans");
	is($scans_after_falsy->{'2026'}{scans_n}, 5, 'scans.json remains stale after falsy replace_one');
	is(scalar @redis_calls, 0, 'Redis not called after falsy replace_one');

	# 4. MongoDB exception does not update scans.json and leaves fallback scans.json stale for retry
	reset_tracking();
	$replace_behavior = 'die';
	ok(dies {$run_coordinated->()}, 'MongoDB exception propagates during coordinated persistence');
	my $scans_after_die = retrieve_object("$product_dir/scans");
	is($scans_after_die->{'2026'}{scans_n}, 5, 'scans.json remains stale after MongoDB exception');
	is(scalar @redis_calls, 0, 'Redis not called after MongoDB exception');

	# Note: .sto on disk now has scans_n=12 (partial write before replace_one threw),
	# while MongoDB and scans.json did not persist it. Fallback incremental mode must retry.
	my $fallback_prev = previous_state_from_scans_json($code, '2026');
	ok(defined $fallback_prev, 'fallback incremental state loaded from scans.json without $state_file');
	is($fallback_prev->{n}, 5, 'fallback scans.json still shows old scan count before retry');
	is(same_scan_data($fallback_prev, $new_state_ref),
		0, 'next incremental run without $state_file detects product as needing retry');

	# 5. Successful retry reconciles .sto, MongoDB, scans.json, and Redis
	reset_tracking();
	ok($run_coordinated->(), 'retry succeeds after MongoDB recovers');
	my $sto_after_retry = retrieve_product($code);
	is($sto_after_retry->{scans_n}, 12, '.sto reconciled after retry');
	is(scalar @replace_calls, 1, 'MongoDB replace_one executed on retry');
	is($replace_calls[0]{doc}{scans_n}, 12, 'MongoDB document reconciled with scans_n=12');
	my $scans_after_retry = retrieve_object("$product_dir/scans");
	is($scans_after_retry->{'2026'}{scans_n}, 12, 'scans.json updated to scans_n=12 after retry');
	is($scans_after_retry->{'2026'}{unique_scans_n}, 10, 'scans.json updated to unique_scans_n=10 after retry');
	is(scalar @redis_calls, 1, 'Redis notified after successful retry');

	my $fallback_after_retry = previous_state_from_scans_json($code, '2026');
	is(same_scan_data($fallback_after_retry, $new_state_ref),
		1, 'incremental mode without $state_file considers product up to date only after retry succeeds');

	# 6. --dry-run does not update scans.json, .sto, MongoDB, or Redis
	reset_tracking();
	my $dry_product_ref = retrieve_product($code);
	$dry_product_ref->{scans_n} = 99;
	is(
		persist_scanbot_scans_and_product(
			{
				code => $code,
				product_ref => $dry_product_ref,
				path => $path,
				year => '2026',
				scans_n => 99,
				unique_scans_n => 88,
				by_country_ref => {fr => 88},
				ranks_ref => {fr => 1},
				update_scans => 1,
				update_popularity => 1,
				dry_run => 1,
				comment => '',
			}
		),
		0,
		'dry-run returns 0'
	);
	is(retrieve_object("$product_dir/scans")->{'2026'}{scans_n}, 12, 'dry-run leaves scans.json unchanged');
	is(retrieve_product($code)->{scans_n}, 12, 'dry-run leaves .sto unchanged');
	is(scalar @replace_calls, 0, 'dry-run does not call MongoDB');
	is(scalar @redis_calls, 0, 'dry-run does not call Redis');

	# 7. --update-scans without --update-popularity still updates scans.json directly
	reset_tracking();
	ok(
		persist_scanbot_scans_and_product(
			{
				code => $code,
				product_ref => retrieve_product($code),
				path => $path,
				year => '2026',
				scans_n => 25,
				unique_scans_n => 20,
				by_country_ref => {fr => 20},
				ranks_ref => {fr => 10},
				update_scans => 1,
				update_popularity => 0,
				dry_run => 0,
				comment => '',
			}
		),
		'--update-scans without --update-popularity succeeds'
	);
	is(retrieve_object("$product_dir/scans")->{'2026'}{scans_n},
		25, 'scans.json updated when --update-scans is used without --update-popularity');
	is(scalar @replace_calls, 0, 'MongoDB not written when --update-popularity is disabled');
	is(scalar @redis_calls, 0, 'Redis not notified when --update-popularity is disabled');
}

done_testing();
