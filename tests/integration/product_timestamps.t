#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use File::Basename qw/dirname/;
use File::Temp qw/tempdir/;
use HTTP::Request;
use JSON::MaybeXS;

use ProductOpener::APITest qw/construct_test_url create_user new_client wait_application_ready/;
use ProductOpener::Data qw/get_products_collection/;
use ProductOpener::Import qw/import_csv_file/;
use ProductOpener::Products qw/retrieve_product store_product/;
use ProductOpener::Test qw/get_base64_image_data_from_file remove_all_products remove_all_users/;
use ProductOpener::TestDefaults qw/%default_user_form/;

wait_application_ready(__FILE__);
remove_all_products();
remove_all_users();

my $ua = new_client();
create_user($ua, {%default_user_form, (email => 'bob@example.com')});

my $read_ua = new_client();
my $json = JSON::MaybeXS->new->utf8->canonical;
my $products_collection = get_products_collection();

sub assert_mongo_integer_field ($code, $field_path, $label) {
	my $int_count = $products_collection->count_documents(
		{
			_id => $code,
			$field_path => {'$type' => ['int', 'long']},
		}
	);
	is($int_count, 1, "$label ($field_path): MongoDB BSON type is int/long");

	my $double_count = $products_collection->count_documents(
		{
			_id => $code,
			$field_path => {'$type' => 'double'},
		}
	);
	is($double_count, 0, "$label ($field_path): MongoDB BSON type is not double");

	my $string_count = $products_collection->count_documents(
		{
			_id => $code,
			$field_path => {'$type' => 'string'},
		}
	);
	is($string_count, 0, "$label ($field_path): MongoDB BSON type is not string");

	return;
}

# 1. Create and edit a product via API v3.6 (including tags rules source)
my $code = "2000000000550";
my $patch_req = HTTP::Request->new(PATCH => construct_test_url("/api/v3.6/product/$code"));
$patch_req->header('Content-Type' => 'application/json');
$patch_req->content(
	$json->encode(
		{
			product => {
				lang => "en",
				product_name_en => "Test cola",
				categories_tags => ["en:colas"],
			}
		}
	)
);
my $patch_resp = $ua->request($patch_req);
is($patch_resp->code, 200, "API v3.6 product create/edit succeeds") or diag($patch_resp->decoded_content);

assert_mongo_integer_field($code, "created_t", "API v3 create");
assert_mongo_integer_field($code, "last_modified_t", "API v3 create");
assert_mongo_integer_field($code, "last_updated_t", "API v3 create");
assert_mongo_integer_field($code, "tags_sources.categories.packaging.last_updated_t", "API v3 create");
assert_mongo_integer_field($code, "tags_sources.categories.rules.last_updated_t", "API v3 create");

# 2. Upload an image via API v3 and verify image timestamps in MongoDB
my $sample_image_path = dirname(__FILE__) . "/inputs/upload_images/1.jpg";
my $img_req = HTTP::Request->new(POST => construct_test_url("/api/v3/product/$code/images"));
$img_req->header('Content-Type' => 'application/json');
$img_req->content($json->encode({image_data_base64 => get_base64_image_data_from_file($sample_image_path)}));
my $img_resp = $ua->request($img_req);
is($img_resp->code, 200, "API v3 image upload succeeds") or diag($img_resp->decoded_content);

assert_mongo_integer_field($code, "last_image_t", "API v3 image upload");
assert_mongo_integer_field($code, "images.uploaded.1.uploaded_t", "API v3 image upload");

# Verify API read output contains whole-second integer timestamps
my $get_resp = $read_ua->get(
	construct_test_url("/api/v3.6/product/$code?fields=created_t,last_modified_t,last_updated_t,last_image_t,images"));
is($get_resp->code, 200, "API v3.6 product read succeeds") or diag($get_resp->decoded_content);
my $api_product = $json->decode($get_resp->decoded_content)->{product};
like($api_product->{created_t}, qr/\A\d+\z/, "API output created_t is integer");
like($api_product->{last_modified_t}, qr/\A\d+\z/, "API output last_modified_t is integer");
like($api_product->{last_updated_t}, qr/\A\d+\z/, "API output last_updated_t is integer");
like($api_product->{last_image_t}, qr/\A\d+\z/, "API output last_image_t is integer");

# 3. Verify that saving a product that already has fractional timestamps repairs them in MongoDB
my $dirty_code = "2000000000551";
my $dirty_patch = HTTP::Request->new(PATCH => construct_test_url("/api/v3.6/product/$dirty_code"));
$dirty_patch->header('Content-Type' => 'application/json');
$dirty_patch->content(
	$json->encode(
		{
			product => {
				lang => "en",
				product_name_en => "Dirty timestamp product",
			}
		}
	)
);
is($ua->request($dirty_patch)->code, 200, "seed product created");

my $retrieved_ref = retrieve_product($dirty_code);
ok(defined $retrieved_ref, "seeded product retrieved");
$retrieved_ref->{created_t} = 1794920900.42;
$retrieved_ref->{last_checked_t} = 1794920910.89;
$retrieved_ref->{completed_t} = 1794920920.77;
$retrieved_ref->{future_timestamp_t} = 1765000123.45;
$retrieved_ref->{custom_events} = [{event_t => 1765000456.78}];
$retrieved_ref->{product_name_en} = "Cleaned timestamp product";
store_product("bob", $retrieved_ref, "normalize fractional timestamps");

assert_mongo_integer_field($dirty_code, "created_t", "repaired product");
assert_mongo_integer_field($dirty_code, "last_modified_t", "repaired product");
assert_mongo_integer_field($dirty_code, "last_updated_t", "repaired product");
assert_mongo_integer_field($dirty_code, "last_checked_t", "repaired product");
assert_mongo_integer_field($dirty_code, "future_timestamp_t", "repaired product arbitrary _t");
assert_mongo_integer_field($dirty_code, "custom_events.0.event_t", "repaired product nested array _t");

# 4. CSV import with valid fractional and invalid/empty tags_sources.*.last_updated_t values
my $before_import_t = time();
my $tmp_dir = tempdir(CLEANUP => 1);
my $csv_path = "$tmp_dir/import_timestamps.tsv";
open(my $fh, '>:encoding(UTF-8)', $csv_path) or die("Cannot write $csv_path: $!");
print {$fh} join("\t",
	"code", "lc", "product_name",
	"tags_sources.labels.packaging.tags",
	"tags_sources.labels.packaging.last_updated_t") . "\n";
print {$fh} join("\t", "2000000000552", "en", "Imported Timestamp Product", "en:organic", "1794920930.750838") . "\n";
print {$fh} join("\t", "2000000000553", "en", "Imported ISO Date Product", "en:organic", "2025-06-01") . "\n";
print {$fh} join("\t", "2000000000554", "en", "Imported Text Date Product", "en:organic", "abc") . "\n";
print {$fh} join("\t", "2000000000555", "en", "Imported Blank Date Product", "en:organic", "") . "\n";
close($fh);

my $import_stats = import_csv_file(
	{
		user_id => "bob",
		csv_file => $csv_path,
		comment => "timestamp import test",
	}
);
is($import_stats->{error}, undef, "CSV import succeeds without errors");
assert_mongo_integer_field("2000000000552", "created_t", "CSV import");
assert_mongo_integer_field("2000000000552", "last_modified_t", "CSV import");
assert_mongo_integer_field("2000000000552", "last_updated_t", "CSV import");
assert_mongo_integer_field("2000000000552", "tags_sources.labels.packaging.last_updated_t", "CSV import");
assert_mongo_integer_field("2000000000552", "sources.0.import_t", "CSV import");

my $imported_doc = $products_collection->find_one({_id => "2000000000552"});
is($imported_doc->{tags_sources}{labels}{packaging}{last_updated_t},
	1794920930, "CSV imported fractional tags_sources last_updated_t truncated to whole seconds");

foreach my $fallback_case (
	["2000000000553", "ISO date string"],
	["2000000000554", "alphabetic text"],
	["2000000000555", "empty string"],
	)
{
	my ($fallback_code, $label) = @{$fallback_case};
	assert_mongo_integer_field(
		$fallback_code,
		"tags_sources.labels.packaging.last_updated_t",
		"CSV import fallback ($label)"
	);
	my $fallback_doc = $products_collection->find_one({_id => $fallback_code});
	my $fallback_t = $fallback_doc->{tags_sources}{labels}{packaging}{last_updated_t};
	like($fallback_t, qr/\A\d+\z/, "CSV import ($label) fell back to integer timestamp");
	ok($fallback_t >= $before_import_t, "CSV import ($label) fell back to current time()");
}

done_testing();
