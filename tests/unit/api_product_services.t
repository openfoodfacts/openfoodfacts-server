#!/usr/bin/perl -w

use ProductOpener::PerlStandards;

use Test2::V0;
use Cpanel::JSON::XS;
use ProductOpener::APIProductServices;

sub Test::WithToJson::TO_JSON {
	return {from_to_json => 1};
}

my $scalar_value = "1";
my $blessed_value = bless(\$scalar_value, "Test::BlessedScalar");
my $blessed_array = bless([$blessed_value], "Test::BlessedArray");
my $blessed_hash = bless({nested => $blessed_value}, "Test::BlessedHash");
my $with_to_json = bless({}, "Test::WithToJson");
my $payload = {
	product => {
		packaging_recycling => $blessed_value,
		ingredients => [{is_in_taxonomy => $blessed_value}],
		blessed_array => $blessed_array,
		blessed_hash => $blessed_hash,
		with_to_json => $with_to_json,
	},
};

my $json = Cpanel::JSON::XS->new->decode(
	Cpanel::JSON::XS->new->encode(ProductOpener::APIProductServices::_plain_data_for_json($payload)));

is(
	$json,
	{
		product => {
			packaging_recycling => "1",
			ingredients => [{is_in_taxonomy => "1"}],
			blessed_array => ["1"],
			blessed_hash => {nested => "1"},
			with_to_json => {from_to_json => 1},
		}
	},
	"blessed values are normalized before JSON encoding while preserving TO_JSON",
);

done_testing();
