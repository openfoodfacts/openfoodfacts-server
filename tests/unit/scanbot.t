#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use Storable qw(dclone);

use ProductOpener::Config qw/:all/;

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

local *main::store_object = sub ($path, $ref) {
	push @store_calls, {path => $path, doc => dclone($ref)};
	return 1;
};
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
like($missing_warnings->[0], qr/Skipping product persistence for 9999999999991/,
	'warning emitted for missing database');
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
like($falsy_warnings->[0], qr/MongoDB persistence failed for 9999999999993/, 'warning emitted when replace_one fails');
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

done_testing();
