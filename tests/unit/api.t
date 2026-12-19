#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
$Data::Dumper::Sortkeys = 1;
use Log::Any::Adapter 'TAP';

use ProductOpener::API qw/:all/;

is(
	ProductOpener::API::api_compatibility_for_product_response({environmental_score_grade => "a"}, "3"),
	{ecoscore_grade => "a", schema_version => 999},
	"ecoscore_grade 3"
);
is(
	ProductOpener::API::api_compatibility_for_product_response({environmental_score_grade => "b"}, "3.1"),
	{environmental_score_grade => "b", schema_version => 1000},
	"ecoscore_grade 3.1"
);

is(customize_response_for_product({api_version => 1}, {product_name => "test", schema_version => 1002}, "all"),
	{product_name => "test", schema_version => 997});

subtest 'decode_json_request_body' => sub {
	my $valid_req = {
		body => '{"name":"test"}',
		api_response => {},
	};
	decode_json_request_body($valid_req);
	is($valid_req->{body_json}, {name => "test"}, 'valid JSON object decoded into body_json');
	ok(!defined $valid_req->{api_response}{errors}, 'no errors for valid JSON object');

	my $array_req = {
		body => '[1, 2, 3]',
		api_response => {},
	};
	decode_json_request_body($array_req);
	ok(!defined $array_req->{body_json}, 'body_json is undef for JSON array');
	is(
		$array_req->{api_response}{errors},
		[
			{
				message => {id => "invalid_type_must_be_object"},
				field => {id => "body", value => '[1, 2, 3]'},
				impact => {id => "failure"},
			}
		],
		'returns invalid_type_must_be_object error for JSON array'
	);
	is($array_req->{api_response}{status_code}, 400, 'status code 400 for JSON array');

	my $broken_req = {
		body => 'not json',
		api_response => {},
	};
	decode_json_request_body($broken_req);
	ok(!defined $broken_req->{body_json}, 'body_json is undef for broken JSON');
	is(
		$broken_req->{api_response}{errors}[0]{message}{id},
		'invalid_json_in_request_body',
		'returns invalid_json_in_request_body for broken JSON'
	);
	is($broken_req->{api_response}{status_code}, 400, 'status code 400 for broken JSON');
};

done_testing();
