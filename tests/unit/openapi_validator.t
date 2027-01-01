#!/usr/bin/perl -w

# Tests for the validation of API responses against our OpenAPI specification,
# and for its opt-in integration in the API tests.

use ProductOpener::PerlStandards;

use Clone qw/clone/;
use File::Temp qw/tempdir/;
use FindBin qw/$Bin/;
use HTTP::Response;
use JSON::MaybeXS qw/decode_json encode_json/;
use Test2::V0;
use Test2::API qw/intercept/;

use ProductOpener::APITest;
use ProductOpener::OpenAPIValidator qw/validate_openapi_response/;

my $expected_results_dir = "$Bin/../integration/expected_test_results/facets";
my $test_case = 'api-v3-tag-additive-e100-additive-facts-panel-fr';

my $operation_ref = {path_template => '/api/v3/tag/{tagtype}/{tag_or_tagid}'};

# Read a file as bytes
sub read_file ($path) {
	open(my $fh, '<:raw', $path) or die("Could not read $path: $!");
	local $/ = undef;
	my $content = <$fh>;
	close($fh);
	return $content;
}

# Write a text file
sub write_file ($path, $content) {
	open(my $fh, '>:encoding(UTF-8)', $path) or die("Could not write $path: $!");
	print $fh $content;
	close($fh);
	return;
}

# Create a response similar to the ones of the API
sub create_response ($data_ref, $code = 200, $content_type = 'application/json; charset=utf-8') {
	my $body = encode_json($data_ref);
	return HTTP::Response->new($code, undef, ['Content-Type' => $content_type, 'Content-Length' => length($body)],
		$body);
}

my $valid_data_ref = decode_json(read_file("$expected_results_dir/$test_case.json"));

# Valid response

is([validate_openapi_response(create_response($valid_data_ref), $operation_ref)], [], 'valid response');

# The API sends chunked responses: LWP decodes them, and there is no Content-Length
my $chunked_response = create_response($valid_data_ref);
$chunked_response->remove_header('Content-Length');
$chunked_response->header('Client-Transfer-Encoding' => 'chunked');
is([validate_openapi_response($chunked_response, $operation_ref)], [], 'valid chunked response');
is($chunked_response->header('Content-Length'), undef, 'the validated response is not modified');

# Invalid bodies: each test changes one thing in the valid response

my @invalid_body_tests = (
	{
		desc => 'missing required field',
		change => sub ($data_ref) {
			delete $data_ref->{tag}{knowledge_panels}{additive_facts}{elements}[0]{element_type};
		},
		expected_error => qr{additive_facts/elements/0': object is missing property: element_type},
	},
	{
		desc => 'string instead of array',
		change => sub ($data_ref) {
			$data_ref->{tag}{knowledge_panels}{additive_facts}{elements} = 'not an array';
		},
		expected_error => qr{additive_facts/elements': got string, not array},
	},
	{
		desc => 'value not in enum',
		change => sub ($data_ref) {
			$data_ref->{tag}{knowledge_panels}{additive_facts}{elements}[0]{element_type} = 'not_a_type';
		},
		expected_error => qr{additive_facts/elements/0/element_type': value does not match},
	},
);

foreach my $test_ref (@invalid_body_tests) {
	my $data_ref = clone($valid_data_ref);
	$test_ref->{change}->($data_ref);
	my @errors = validate_openapi_response(create_response($data_ref), $operation_ref);
	like($errors[0], $test_ref->{expected_error}, $test_ref->{desc});
}

# Other invalid responses

my @errors = validate_openapi_response(create_response([$valid_data_ref]), $operation_ref);
like($errors[0], qr{got array, not object}, 'array instead of object at the top level');

@errors = validate_openapi_response(create_response($valid_data_ref, 200, 'text/html'), $operation_ref);
like($errors[0], qr{incorrect Content-Type "text/html"}, 'undocumented Content-Type');

@errors = validate_openapi_response(create_response($valid_data_ref, 418), $operation_ref);
like($errors[0], qr{no response object found for code 418}, 'undocumented status code');

# Operations that are not in the specification must not pass silently

@errors = validate_openapi_response(create_response($valid_data_ref), {path_template => '/api/v3/unknown'});
like($errors[0], qr{missing path "/api/v3/unknown"}, 'unknown path');

@errors = validate_openapi_response(create_response($valid_data_ref), {%$operation_ref, method => 'DELETE'});
like($errors[0], qr{missing operation for HTTP method "DELETE"}, 'unknown method');

# $refs to files that do not exist: spec.yaml -> parent.yaml -> missing.yaml

my $spec_dir = tempdir(CLEANUP => 1);
write_file("$spec_dir/parent.yaml", <<'YAML');
type: object
properties:
  child:
    $ref: ./missing.yaml
YAML
write_file("$spec_dir/spec.yaml", <<'YAML');
openapi: 3.1.0
info:
  title: Test
  version: '1'
paths:
  /test:
    get:
      responses:
        '200':
          description: OK
          content:
            application/json:
              schema:
                $ref: ./parent.yaml
YAML

# Validate twice, to check that the error is not hidden by the cache
foreach my $attempt (1, 2) {
	@errors = validate_openapi_response(create_response({}),
		{path_template => '/test', spec_path => "$spec_dir/spec.yaml"});
	is(scalar(@errors), 1, "unresolved \$ref - attempt $attempt - one error");
	like(
		$errors[0],
		qr{Cannot resolve \$ref "./missing.yaml" in \S+/parent.yaml: file \S+/missing.yaml not found},
		"unresolved \$ref - attempt $attempt - error names the \$ref and the file"
	);
}

# Integration in APITest.pm

# Run the checks made on the response of an API test, and return the names of the checks that passed and failed.
# The response is also the expected result, so that the comparison with the expected result always passes.
sub get_api_test_checks ($data_ref, $test_options_ref) {
	my $results_dir = tempdir(CLEANUP => 1);
	write_file("$results_dir/test.json", JSON::MaybeXS->new->encode($data_ref));
	my $test_ref = {test_case => 'test', method => 'GET', path => '/', %$test_options_ref};

	my $events_ref = intercept {
		ProductOpener::APITest::check_request_response($test_ref, create_response($data_ref),
			'test', $results_dir, $results_dir, 0);
	};

	my %checks = (passed => [], failed => []);
	foreach my $event (@$events_ref) {
		# Diagnostic messages are events without an assertion
		my $assert_ref = $event->facet_data->{assert};
		next if not defined $assert_ref;
		my $outcome = $assert_ref->{pass} ? 'passed' : 'failed';
		push @{$checks{$outcome}}, $assert_ref->{details};
	}
	return \%checks;
}

my $invalid_data_ref = clone($valid_data_ref);
delete $invalid_data_ref->{tag}{knowledge_panels}{additive_facts}{elements}[0]{element_type};

my $openapi_check = 'test - response matches the OpenAPI specification';
# The comparison with the expected result makes 2 checks
my @comparison_checks = ('test', 'test - result');

is(
	get_api_test_checks($invalid_data_ref, {}),
	{passed => ['test - Test status', @comparison_checks], failed => []},
	'test without validate_openapi: only the usual checks'
);

is(
	get_api_test_checks($invalid_data_ref, {validate_openapi => $operation_ref}),
	{passed => ['test - Test status', @comparison_checks], failed => [$openapi_check]},
	'test with validate_openapi: invalid response fails, even if it is the expected result'
);

is(
	get_api_test_checks($valid_data_ref, {validate_openapi => $operation_ref}),
	{passed => ['test - Test status', $openapi_check, @comparison_checks], failed => []},
	'test with validate_openapi: valid response passes'
);

done_testing();
