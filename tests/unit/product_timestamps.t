#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';
use Storable qw(dclone);

use ProductOpener::Config qw/:all/;
use ProductOpener::Data qw/get_database/;
use ProductOpener::Import qw/normalize_imported_timestamp/;
use ProductOpener::ProductSchemaChanges qw/$current_schema_version/;
use ProductOpener::Products qw(
	coerce_integer_timestamp
	make_sure_numbers_are_stored_as_numbers
	normalize_product_timestamps
	product_path
	store_product
);
use ProductOpener::Store qw/$json_for_objects/;

# Helper to assert MongoDB BSON type is an integer (int32 or int64) and not double/string.
sub assert_bson_integer ($coll, $doc_id, $field_path, $expected_value, $label) {
	my $int_matches = $coll->count_documents(
		{
			_id => $doc_id,
			$field_path => {'$type' => ['int', 'long']},
		}
	);
	is($int_matches, 1, "$label: stored as BSON integer (int/long)");

	my $double_matches = $coll->count_documents(
		{
			_id => $doc_id,
			$field_path => {'$type' => 'double'},
		}
	);
	is($double_matches, 0, "$label: not stored as BSON double");

	my $string_matches = $coll->count_documents(
		{
			_id => $doc_id,
			$field_path => {'$type' => 'string'},
		}
	);
	is($string_matches, 0, "$label: not stored as BSON string");

	my $exact_matches = $coll->count_documents(
		{
			_id => $doc_id,
			$field_path => $expected_value,
		}
	);
	is($exact_matches, 1, "$label: stored with exact expected integer value");

	return;
}

# A. Basic and boundary coerce_integer_timestamp cases
is(coerce_integer_timestamp(1794920930), 1794920930, "existing integer stays integer");
is(coerce_integer_timestamp(0), 0, "zero stays zero");
is(coerce_integer_timestamp(1794920930.750838), 1794920930, "fractional float truncates to whole seconds");
is(coerce_integer_timestamp("1794920930"), 1794920930, "integer string becomes integer");
is(coerce_integer_timestamp("  1794920930.750838  "),
	1794920930, "trimmed fractional string truncates to whole seconds");
is(coerce_integer_timestamp(1.794920930750838e+09), 1794920930, "scientific notation float truncates to whole seconds");
is(coerce_integer_timestamp("1.794920930750838E+09"),
	1794920930, "scientific notation string truncates to whole seconds");
is(coerce_integer_timestamp(-5.7), -5, "negative float truncates toward zero");
is(coerce_integer_timestamp(-0.5), 0, "negative fraction near zero normalizes to 0");
is(coerce_integer_timestamp(4294967296.9), 4294967296, "timestamp beyond 32-bit range truncates to 64-bit integer");
is(coerce_integer_timestamp(1794920930750.9),
	1794920930750, "large finite numeric value within 64-bit range stays integer");

# B. Invalid, non-finite, and out-of-range values must not become 0
is(coerce_integer_timestamp(undef), undef, "undef stays undef");
is(coerce_integer_timestamp(""), "", "empty string stays empty string");
is(coerce_integer_timestamp("   "), "   ", "whitespace string stays untouched");
is(coerce_integer_timestamp("not-a-timestamp"), "not-a-timestamp", "non-numeric string stays untouched");
is(coerce_integer_timestamp("2026-02-22T10:00:00Z"),
	"2026-02-22T10:00:00Z", "ISO-8601 datetime string stays untouched");
is(coerce_integer_timestamp("NaN"), "NaN", "NaN string stays untouched");
is(coerce_integer_timestamp("Inf"), "Inf", "Inf string stays untouched");
is(coerce_integer_timestamp("-Infinity"), "-Infinity", "-Infinity string stays untouched");
is(coerce_integer_timestamp(1e30), 1e30, "value exceeding signed 64-bit integer range stays untouched");
my $hash_val = {t => 1};
is(coerce_integer_timestamp($hash_val), $hash_val, "hash reference stays untouched");

# Ensure JSON encoding emits integer tokens (not strings or floats)
my $json_sample = $json_for_objects->encode(
	{
		from_float => coerce_integer_timestamp(1794920930.750838),
		from_str => coerce_integer_timestamp("1794920930"),
		from_sci => coerce_integer_timestamp("1.794920930750838E+09"),
		from_big => coerce_integer_timestamp(4294967296.9),
	}
);
like($json_sample, qr/"from_float":1794920930\b/, "JSON encodes coerced float as integer");
like($json_sample, qr/"from_str":1794920930\b/, "JSON encodes coerced string as integer");
like($json_sample, qr/"from_sci":1794920930\b/, "JSON encodes coerced scientific string as integer");
like($json_sample, qr/"from_big":4294967296\b/, "JSON encodes coerced 64-bit timestamp as integer");

# C. normalize_product_timestamps + make_sure_numbers_are_stored_as_numbers (nested & protection)
my $product_ref = {
	_id => "0012345678905",
	code => "0012345678905",
	product_name => "Test Product",
	quantity => "500 g",
	completeness => 0.75,
	created_t => 1794920900.25,
	last_modified_t => "1794920930.750838",
	last_updated_t => "1.794920930750838E+09",
	last_image_t => 4294967296.9,
	last_checked_t => "1794920910",
	completed_t => 1794920920.99,
	last_exported_t => 1794920925.5,
	nutriments => {
		salt_100g => "1.25",
		sugars_serving => 3.5,
	},
	images => {
		uploaded => {
			1 => {
				uploader => "test-user",
				uploaded_t => 1794920911.888,
			},
		},
		2 => {
			uploader => "legacy-user",
			uploaded_t => "1794920912.44",
		},
	},
	tags_sources => {
		categories => {
			packaging => {
				tags => ["en:snacks"],
				last_updated_t => 1794920913.66,
			},
			rules => {
				tags => ["en:salty-snacks"],
				last_updated_t => "1794920914",
			},
		},
	},
	nutrition => {
		input_sets => [
			{
				source => "packaging",
				last_updated_t => 1794920915.9,
			},
		],
	},
	sources => [
		{
			id => "org-database-usda",
			import_t => "1.7949209165E+09",
		},
	],
	environmental_impact => {
		ecs_per_100g_or_100ml => 0.42,
		ecobalyse_results_t => 1794920917.3,
		ecobalyse_stale_t => "1794920918.7",
	},
	future_timestamp_t => 1765000001.9,
	optional_future_t => undef,
	t_prefix_keep => 1.5,
	score_t_middle => 2.5,
	nested_section => {
		inner_array => [
			{
				deep => {
					custom_future_t => "1765000002.8",
					keep_ratio => 0.125,
				},
			},
		],
	},
};

make_sure_numbers_are_stored_as_numbers($product_ref);
my $snapshot_after_first = dclone($product_ref);
normalize_product_timestamps($product_ref);
is($product_ref, $snapshot_after_first, "normalize_product_timestamps is idempotent");

my $encoded_product = $json_for_objects->encode($product_ref);
like($encoded_product, qr/"_id":"0012345678905"/, "_id stays string with leading zeros");
like($encoded_product, qr/"code":"0012345678905"/, "code stays string with leading zeros");
like($encoded_product, qr/"salt_100g":1\.25\b/, "nutriment float remains float");
like($encoded_product, qr/"sugars_serving":3\.5\b/, "serving nutriment float remains float");
like($encoded_product, qr/"completeness":0\.75\b/, "completeness float remains float");
like($encoded_product, qr/"ecs_per_100g_or_100ml":0\.42\b/, "ecobalyse score float remains float");
like($encoded_product, qr/"t_prefix_keep":1\.5\b/, "key starting with t_ remains untouched");
like($encoded_product, qr/"score_t_middle":2\.5\b/, "key with _t not at end remains untouched");
is($product_ref->{future_timestamp_t}, 1765000001, "arbitrary top-level _t field normalized recursively");
is($product_ref->{optional_future_t}, undef, "undef _t field stays undef");
is($product_ref->{nested_section}{inner_array}[0]{deep}{custom_future_t},
	1765000002, "deeply nested array-of-hashes _t field normalized recursively");
is($product_ref->{nested_section}{inner_array}[0]{deep}{keep_ratio},
	0.125, "deeply nested unrelated numeric field untouched");
is($product_ref->{product_name}, "Test Product", "product_name untouched");
is($product_ref->{quantity}, "500 g", "quantity untouched");

# Ensure cyclic/shared references do not trigger infinite recursion
my $shared_node = {shared_t => "1765000003.4", keep_float => 4.25};
my $cyclic_ref = {
	first => $shared_node,
	second => $shared_node,
};
$shared_node->{self} = $cyclic_ref;
normalize_product_timestamps($cyclic_ref);
is($shared_node->{shared_t}, 1765000003, "cyclic/shared ref _t field coerced once safely");
is($shared_node->{keep_float}, 4.25, "cyclic/shared ref non-_t float untouched");
delete $shared_node->{self};

# Ensure missing optional keys are not created
my $minimal_ref = {created_t => 1794920900.5};
normalize_product_timestamps($minimal_ref);
is($minimal_ref->{created_t}, 1794920900, "minimal product created_t coerced");
ok(!exists $minimal_ref->{completed_t}, "missing completed_t is not auto-vivified");
ok(!exists $minimal_ref->{last_checked_t}, "missing last_checked_t is not auto-vivified");
ok(!exists $minimal_ref->{images}, "missing images is not auto-vivified");

# D. Actual MongoDB BSON persistence check in an isolated test collection
my $coll_name = "test_product_timestamps_$$";
my $probe_coll = get_database()->get_collection($coll_name);
$probe_coll->drop();
my $cleanup_ok = eval {
	$probe_coll->replace_one({_id => $product_ref->{_id}}, $product_ref, {upsert => 1});

	assert_bson_integer($probe_coll, "0012345678905", "created_t", 1794920900, "top-level created_t");
	assert_bson_integer($probe_coll, "0012345678905", "last_modified_t", 1794920930, "top-level last_modified_t");
	assert_bson_integer($probe_coll, "0012345678905", "last_updated_t", 1794920930, "top-level last_updated_t");
	assert_bson_integer($probe_coll, "0012345678905", "last_image_t", 4294967296,
		"top-level last_image_t (>32-bit int64)");
	assert_bson_integer($probe_coll, "0012345678905", "last_checked_t", 1794920910, "top-level last_checked_t");
	assert_bson_integer($probe_coll, "0012345678905", "completed_t", 1794920920, "top-level completed_t");
	assert_bson_integer($probe_coll, "0012345678905", "last_exported_t", 1794920925, "top-level last_exported_t");
	assert_bson_integer($probe_coll, "0012345678905", "images.uploaded.1.uploaded_t",
		1794920911, "nested images.uploaded.1.uploaded_t");
	assert_bson_integer($probe_coll, "0012345678905", "images.2.uploaded_t", 1794920912, "legacy images.2.uploaded_t");
	assert_bson_integer($probe_coll, "0012345678905", "tags_sources.categories.packaging.last_updated_t",
		1794920913, "nested tags_sources.categories.packaging.last_updated_t");
	assert_bson_integer($probe_coll, "0012345678905", "tags_sources.categories.rules.last_updated_t",
		1794920914, "nested tags_sources.categories.rules.last_updated_t");
	assert_bson_integer($probe_coll, "0012345678905", "nutrition.input_sets.0.last_updated_t",
		1794920915, "nested nutrition.input_sets.0.last_updated_t");
	assert_bson_integer($probe_coll, "0012345678905", "sources.0.import_t", 1794920916, "nested sources.0.import_t");
	assert_bson_integer($probe_coll, "0012345678905", "environmental_impact.ecobalyse_results_t",
		1794920917, "nested environmental_impact.ecobalyse_results_t");
	assert_bson_integer($probe_coll, "0012345678905", "environmental_impact.ecobalyse_stale_t",
		1794920918, "nested environmental_impact.ecobalyse_stale_t");
	assert_bson_integer($probe_coll, "0012345678905", "future_timestamp_t",
		1765000001, "arbitrary top-level future_timestamp_t");
	assert_bson_integer($probe_coll, "0012345678905", "nested_section.inner_array.0.deep.custom_future_t",
		1765000002, "arbitrary nested array/hash custom_future_t");

	# Negative control: verify an unnormalized fractional timestamp is persisted as BSON double
	$probe_coll->replace_one(
		{_id => "raw_double_control"},
		{_id => "raw_double_control", last_updated_t => 1794920930.750838},
		{upsert => 1}
	);
	is($probe_coll->count_documents({_id => "raw_double_control", last_updated_t => {'$type' => 'double'}}),
		1, "negative control: unnormalized float persists as BSON double");
	is($probe_coll->count_documents({_id => "raw_double_control", last_updated_t => {'$type' => ['int', 'long']}}),
		0, "negative control: unnormalized float does not match integer BSON type query");

	# Unrelated floats and strings keep their expected BSON types
	is($probe_coll->count_documents({_id => "0012345678905", "nutriments.salt_100g" => {'$type' => 'double'}}),
		1, "unrelated nutriment float remains BSON double");
	is($probe_coll->count_documents({_id => "0012345678905", "code" => {'$type' => 'string'}}),
		1, "product code remains BSON string");
	1;
};
my $err = $@;
$probe_coll->drop();
die $err unless $cleanup_ok;

# E. store_product() with historical fractional change records and nested floats
{
	my $stored_doc;
	my $stored_json;
	my $fake_collection = bless({}, 'Local::TimestampCaptureCollection');
	my $collection_mock = mock 'Local::TimestampCaptureCollection' => (
		add => [
			replace_one => sub {
				my ($self, $filter, $doc, $opts) = @_;
				$stored_doc = dclone($doc);
				return 1;
			},
			delete_one => sub {return 1;},
		]
	);

	my $existing_product_ref = {
		_id => "2999999999201",
		code => "2999999999201",
		complete => 1,
		completed_t => 1794920000.42,
		created_t => 1794920000.42,
		creator => "test-user",
		last_modified_t => 1794920000.42,
		last_updated_t => 1794920000.42,
		last_image_t => 1794920000.42,
		last_checked_t => 1794920001.88,
		popularity_key => 0,
		product_name => "Original product",
		product_type => "food",
		rev => 1,
		schema_version => $current_schema_version,
		images => {
			uploaded => {
				1 => {
					uploader => "test-user",
					uploaded_t => 1794920000.42,
				},
			},
		},
		tags_sources => {
			categories => {
				packaging => {
					tags => ["en:snacks"],
					last_updated_t => 1794920000.42,
				},
			},
		},
	};
	my $product_path = product_path($existing_product_ref);
	my $stored_product_path = "$ProductOpener::Products::BASE_DIRS{PRODUCTS}/$product_path/product";
	my $changes_path = "$ProductOpener::Products::BASE_DIRS{PRODUCTS}/$product_path/changes";
	my $changes_ref = [
		{
			comment => "initial",
			rev => 1,
			t => 1794920000.42,
			userid => "test-user",
		}
	];
	my $noop = sub {return;};
	my $empty = sub {return '';};

	my $products_module = mock 'ProductOpener::Products' => (
		override => [
			add_user_teams => $noop,
			compute_codes => $noop,
			compute_data_sources => $noop,
			compute_keywords => $noop,
			compute_languages => $noop,
			compute_main_countries => $noop,
			compute_product_history_and_completeness => sub {
				my ($p_ref, $c_ref, $blame_ref) = @_;
				$c_ref->[-1]{diffs} = {};
				return;
			},
			compute_sort_keys => $noop,
			get_products_collection => sub {return $fake_collection;},
			get_server_for_product => sub {return 'off';},
			link_object => $noop,
			log_change => $noop,
			push_product_update_to_redis => $noop,
			remote_addr => $empty,
			remove_object => $noop,
			retrieve_object => sub {
				my ($path) = @_;
				return dclone($changes_ref) if $path eq $changes_path;
				return dclone($existing_product_ref) if $path eq $stored_product_path;
				return;
			},
			single_param => $empty,
			store_object => sub {
				my ($path, $ref) = @_;
				if ($path =~ m{/2$}) {
					$stored_json = $json_for_objects->encode($ref);
				}
				return;
			},
			user_agent => $empty,
		]
	);

	my $updated_ref = dclone($existing_product_ref);
	$updated_ref->{product_name} = "Updated product";
	ok(store_product("test-user", $updated_ref, "update"), "store_product succeeds");
	ok(defined $stored_doc, "replace_one received product document");
	ok(defined $stored_json, "store_object received revision JSON");

	is($stored_doc->{created_t}, 1794920000, "store_product coerces created_t to integer");
	is($stored_doc->{completed_t}, 1794920000, "store_product coerces completed_t to integer");
	is($stored_doc->{last_image_t}, 1794920000, "store_product coerces last_image_t to integer");
	is($stored_doc->{last_checked_t}, 1794920001, "store_product coerces last_checked_t to integer");
	is($stored_doc->{images}{uploaded}{1}{uploaded_t}, 1794920000, "store_product coerces uploaded_t to integer");
	is($stored_doc->{tags_sources}{categories}{packaging}{last_updated_t},
		1794920000, "store_product coerces tags_sources last_updated_t to integer");

	like($stored_json, qr/"created_t":1794920000\b/, "revision JSON encodes created_t as integer");
	like($stored_json, qr/"last_modified_t":\d+\b/, "revision JSON encodes last_modified_t as integer");
	like($stored_json, qr/"last_updated_t":\d+\b/, "revision JSON encodes last_updated_t as integer");
	unlike($stored_json, qr/"last_updated_t":\d+\.\d+/, "revision JSON last_updated_t has no fractional part");
}

# F. Import timestamp pre-validation (Import::normalize_imported_timestamp)
is(normalize_imported_timestamp(1765000000), 1765000000, "imported integer timestamp preserved");
is(normalize_imported_timestamp(1765000000.75), 1765000000, "imported float timestamp truncated to integer");
is(normalize_imported_timestamp("1765000000"), 1765000000, "imported integer string coerced to integer");
is(normalize_imported_timestamp("1765000000.75"), 1765000000, "imported float string coerced to integer");
is(normalize_imported_timestamp("2025-06-01"), undef, "imported ISO date string maps to undef");
is(normalize_imported_timestamp("abc"), undef, "imported alphabetic text maps to undef");
is(normalize_imported_timestamp(""), undef, "imported empty string maps to undef");
is(normalize_imported_timestamp("   "), undef, "imported whitespace string maps to undef");
is(normalize_imported_timestamp(undef), undef, "imported undef stays undef");
is(normalize_imported_timestamp("NaN"), undef, "imported NaN maps to undef");
is(normalize_imported_timestamp("Inf"), undef, "imported Inf maps to undef");
is(normalize_imported_timestamp(1e30), undef, "imported out-of-range numeric value maps to undef");

done_testing();
