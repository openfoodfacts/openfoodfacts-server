#!/usr/bin/perl -w

# Errors for API requests should be returned in JSON, not in an HTML page
# https://github.com/openfoodfacts/openfoodfacts-server/issues/7365

use ProductOpener::PerlStandards;

use Test2::V0;
use ProductOpener::APITest qw/execute_api_tests new_client wait_application_ready/;

wait_application_ready(__FILE__);

my $tests_ref = [
	{
		test_case => 'api-v2-invalid-address',
		desc => 'An invalid API v2 address returns the error in JSON',
		method => 'GET',
		path => '/api/v2',
		expected_status_code => 404,
		headers => {
			'Content-Type' => '/application\/json/',
		},
	},
	{
		test_case => 'web-invalid-address-with-json-parameter',
		desc => 'An error on a web url requested with json=1 is returned in JSON',
		method => 'GET',
		path => '/product/not-a-barcode',
		query_string => '?json=1',
		expected_status_code => 404,
		headers => {
			'Content-Type' => '/application\/json/',
		},
	},
	{
		test_case => 'web-invalid-address',
		desc => 'An error on a web page is still returned in an HTML page',
		method => 'GET',
		path => '/product/not-a-barcode',
		expected_status_code => 404,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/text\/html/',
		},
		response_content_must_match => '<html',
	},
	{
		test_case => 'api-unknown-version',
		desc => 'An API address without a valid version returns the error in JSON',
		method => 'GET',
		path => '/api/not-a-version',
		expected_status_code => 404,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/application\/json/',
		},
		response_content_must_match => '"status_verbose"',
	},
	{
		test_case => 'json-extension-bad-user-password',
		desc => 'Authentication errors are returned in JSON for .json urls',
		method => 'GET',
		path => '/product/200000000034.json',
		query_string => '?user_id=tests&password=bad_password',
		expected_status_code => 403,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/application\/json/',
		},
		response_content_must_match => '"status_verbose"',
	},
	{
		test_case => 'fields-parameter-bad-user-password',
		desc => 'Authentication errors are returned in JSON for product urls with fields',
		method => 'GET',
		path => '/product/200000000034',
		query_string => '?fields=code&user_id=tests&password=bad_password',
		expected_status_code => 403,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/application\/json/',
		},
		response_content_must_match => '"status_verbose"',
	},
	{
		test_case => 'session-jqm-bad-user-password',
		desc => 'session.pl with jqm=1 returns authentication errors in JSON',
		method => 'POST',
		path => '/cgi/session.pl',
		form => {
			user_id => 'tests',
			password => 'bad_password',
			jqm => '1',
		},
		expected_status_code => 403,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/application\/json/',
		},
		response_content_must_match => '"status_verbose"',
	},
	{
		test_case => 'session-web-form-bad-user-password',
		desc => 'The sign-in form on the website still gets an HTML page',
		method => 'POST',
		path => '/cgi/session.pl',
		form => {
			user_id => 'tests',
			password => 'bad_password',
		},
		expected_status_code => 403,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/text\/html/',
		},
		response_content_must_match => '<html',
	},
	{
		test_case => 'product-edit-form-bad-user-password',
		desc => 'The product edit form has a fields parameter, but still gets an HTML page',
		method => 'GET',
		path => '/cgi/product.pl',
		query_string => '?type=edit&code=200000000034&fields=ingredients&user_id=tests&password=bad_password',
		expected_status_code => 403,
		expected_type => 'none',
		headers => {
			'Content-Type' => '/text\/html/',
		},
		response_content_must_match => '<html',
	},
];

execute_api_tests(__FILE__, $tests_ref);

done_testing();
