#!/usr/bin/perl -w

# Timestamps (fields ending with _t) must be stored as integers in MongoDB, not as doubles
# see https://github.com/openfoodfacts/openfoodfacts-server/issues/15719

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use BSON;

use ProductOpener::Products qw/get_integer_timestamp make_sure_numbers_are_stored_as_numbers/;

my $bson = BSON->new;

# Returns the BSON type that MongoDB would use to store $value: int32, int64, double or string
sub get_bson_type ($value) {
	my $bytes = $bson->encode_one({value => $value});
	# BSON document: 4 bytes for the document size, then 1 byte for the type of the first element
	my $type = ord(substr($bytes, 4, 1));
	my %bson_types = (0x01 => 'double', 0x02 => 'string', 0x10 => 'int32', 0x12 => 'int64');
	return $bson_types{$type} // sprintf('unknown type 0x%02x', $type);
}

my $integer_bson_type = qr/^int(32|64)$/;

# get_integer_timestamp() - valid numbers

my @valid_values = (
	[1794920930, 1794920930, "integer"],
	[0, 0, "zero"],
	[1794920930.750838, 1794920930, "float: fractional seconds are dropped"],
	["1794920930", 1794920930, "integer string"],
	["1794920930.750838", 1794920930, "float string"],
	["1.794920930750838E+09", 1794920930, "scientific notation string"],
	[-0.5, 0, "negative fraction"],
	[4294967296.9, 4294967296, "value beyond the 32-bit range"],
);

foreach my $test_ref (@valid_values) {
	my ($value, $expected, $description) = @$test_ref;
	my $integer_value = get_integer_timestamp($value);
	is($integer_value, $expected, "get_integer_timestamp - $description");
	like(get_bson_type($integer_value), $integer_bson_type, "get_integer_timestamp - $description - BSON integer");
}

# get_integer_timestamp() - values that are not usable timestamps return undef

my @invalid_values = (
	[undef, "undef"],
	["", "empty string"],
	["   ", "whitespace"],
	["2025-06-01", "date string"],
	["abc", "text"],
	[{}, "reference"],
	["NaN", "NaN"],
	[9**9**9, "infinity"],
	[1e30, "number beyond the 64-bit integer range"],
);

foreach my $test_ref (@invalid_values) {
	my ($value, $description) = @$test_ref;
	is(get_integer_timestamp($value), undef, "get_integer_timestamp - $description returns undef");
}

# make_sure_numbers_are_stored_as_numbers() - top level and nested timestamps

my $product_ref = {
	_id => "2000000000550",
	code => "2000000000550",
	created_t => 1794920900.42,
	last_modified_t => "1794920910",
	last_updated_t => 1794920920,
	last_image_t => 1794920930.9,
	empty_t => undef,
	date_t => "2025-06-01",
	product_name => "1794920940.5",
	images => {uploaded => {1 => {uploaded_t => "1794920950.25", sizes => {full => {w => 100.5}}}}},
	sources => [{id => "test", import_t => 1794920960.75}],
	tags_sources => {labels => {packaging => {last_updated_t => 1794920970.1}}},
	nutriments => {fat_100g => 1.5},
};

# Before normalization, a float timestamp would be stored as a BSON double (the bug)
is(get_bson_type($product_ref->{created_t}), 'double', "float timestamp would be stored as a BSON double");

make_sure_numbers_are_stored_as_numbers($product_ref);

my @expected_timestamps = (
	[$product_ref->{created_t}, 1794920900, "created_t (float)"],
	[$product_ref->{last_modified_t}, 1794920910, "last_modified_t (string)"],
	[$product_ref->{last_updated_t}, 1794920920, "last_updated_t (integer)"],
	[$product_ref->{last_image_t}, 1794920930, "last_image_t (float)"],
	[$product_ref->{images}{uploaded}{1}{uploaded_t}, 1794920950, "images.uploaded.1.uploaded_t (nested hash)"],
	[$product_ref->{sources}[0]{import_t}, 1794920960, "sources.0.import_t (nested array)"],
	[
		$product_ref->{tags_sources}{labels}{packaging}{last_updated_t}, 1794920970,
		"tags_sources.labels.packaging.last_updated_t"
	],
);

foreach my $test_ref (@expected_timestamps) {
	my ($value, $expected, $description) = @$test_ref;
	is($value, $expected, "$description is an integer");
	like(get_bson_type($value), $integer_bson_type, "$description is stored as a BSON integer");
}

# Undefined, missing and non-numeric timestamps are left unchanged
ok((exists $product_ref->{empty_t}) && (not defined $product_ref->{empty_t}), "undefined timestamp stays undefined");
ok(!exists $product_ref->{completed_t}, "missing timestamp is not created");
is($product_ref->{date_t}, "2025-06-01", "non-numeric timestamp is left unchanged");

# Fields that do not end with _t are left unchanged
is($product_ref->{product_name}, "1794920940.5", "product_name is left unchanged");
is($product_ref->{images}{uploaded}{1}{sizes}{full}{w}, 100.5, "non-timestamp nested number is left unchanged");
is($product_ref->{nutriments}{fat_100g}, 1.5, "nutrient value is left unchanged");
is(get_bson_type($product_ref->{code}), 'string', "code is still stored as a string");

done_testing();
