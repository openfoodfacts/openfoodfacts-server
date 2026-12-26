# This file is part of Product Opener.
#
# Product Opener
# Copyright (C) 2011-2026 Association Open Food Facts
# Contact: contact@openfoodfacts.org
# Address: 21 rue des Iles, 94100 Saint-Maur des Fossés, France
#
# Product Opener is free software: you can redistribute it and/or modify
# it under the terms of the GNU Affero General Public License as
# published by the Free Software Foundation, either version 3 of the
# License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU Affero General Public License for more details.
#
# You should have received a copy of the GNU Affero General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

=head1 NAME

ProductOpener::OpenAPIValidator - validate HTTP responses against our OpenAPI 3.1 specification

=head1 DESCRIPTION

Test helper used by L<ProductOpener::APITest> to check that the responses actually returned by the API
match the specification in C<docs/api/ref/api-v3.yaml>. The validation itself is done by L<OpenAPI::Modern>.

The specification is split in many YAML files that reference each other with C<$ref>, and L<OpenAPI::Modern>
does not load files by itself. This module loads the files needed by the responses of the requested operation,
and only those: other parts of the specification can be large, or not valid yet.

=cut

package ProductOpener::OpenAPIValidator;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

BEGIN {
	use vars qw(@ISA @EXPORT_OK);
	@EXPORT_OK = qw(&validate_openapi_response);
}

use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Spec::Functions qw(abs2rel catfile rel2abs);
use JSON::Schema::Modern;
use JSON::Schema::Modern::Document;
use JSON::Schema::Modern::Document::OpenAPI;
use OpenAPI::Modern;
use YAML::PP;

my $default_spec_path = catfile(dirname(__FILE__), '..', '..', 'docs', 'api', 'ref', 'api-v3.yaml');

# Identifies the documents, so that relative $refs between them can be resolved. Nothing is downloaded from it.
my $base_uri = 'https://world.openfoodfacts.org/docs/api/ref';

# Loading the specification takes a few seconds: keep one validator per specification file
my %validators = ();

=head1 FUNCTIONS

=head2 _get_external_refs ($node)

Find the C<$ref>s to other files in a part of a YAML document. References inside the same document (C<#/...>)
and URLs are not returned: L<OpenAPI::Modern> resolves the former, and reports an error for the latter.

=head3 Arguments

=head4 $node

Hash, array or scalar from a parsed YAML document.

=head3 Return value

List of relative file paths, without the C<#/...> fragment. It may contain duplicates.

=cut

sub _get_external_refs ($node) {

	my @children = ();
	my @refs = ();

	if (ref($node) eq 'HASH') {
		@children = values %$node;
		my $ref = $node->{'$ref'};
		if ((defined $ref) and (not ref($ref)) and ($ref !~ /^(#|https?:)/)) {
			push @refs, $ref =~ s/#.*//r;
		}
	}
	elsif (ref($node) eq 'ARRAY') {
		@children = @$node;
	}

	foreach my $child (@children) {
		push @refs, _get_external_refs($child);
	}

	return @refs;
}

=head2 _load_external_refs ($validator_ref, $node, $file)

Load the files referenced by a part of a YAML document, recursively, and register them in the validator.
Dies if a file does not exist.

=head3 Arguments

=head4 $validator_ref

Validator created by C<_get_validator>.

=head4 $node

Hash, array or scalar from the parsed YAML document.

=head4 $file

Absolute path of the YAML document that contains $node.

=cut

sub _load_external_refs ($validator_ref, $node, $file) {

	foreach my $ref (_get_external_refs($node)) {

		my $ref_file = rel2abs($ref, dirname($file));
		if (not -f $ref_file) {
			die "Cannot resolve \$ref \"$ref\" in $file: file $ref_file not found\n";
		}
		$ref_file = abs_path($ref_file);

		next if $validator_ref->{loaded_files}{$ref_file};
		# Needs to be set before the recursive call, as schemas can reference each other
		$validator_ref->{loaded_files}{$ref_file} = 1;

		my $schema_ref = $validator_ref->{yaml_parser}->load_file($ref_file);
		_load_external_refs($validator_ref, $schema_ref, $ref_file);
		_add_document($validator_ref, $schema_ref, $ref_file);
	}

	return;
}

=head2 _add_document ($validator_ref, $schema_ref, $file)

Register a parsed YAML document in the validator.

=head3 Arguments

=head4 $validator_ref

Validator created by C<_get_validator>.

=head4 $schema_ref

Content of the YAML document.

=head4 $file

Absolute path of the YAML document. Its path relative to the specification gives its URI.

=head3 Return value

The registered document object.

=cut

sub _add_document ($validator_ref, $schema_ref, $file) {

	# Some schemas reference components of a complete OpenAPI specification (e.g. api.yaml)
	my $class = 'JSON::Schema::Modern::Document';
	if ((ref($schema_ref) eq 'HASH') and (defined $schema_ref->{openapi})) {
		$class = 'JSON::Schema::Modern::Document::OpenAPI';
	}

	my $document = $class->new(
		canonical_uri => $base_uri . '/' . abs2rel($file, dirname($validator_ref->{spec_file})),
		schema => $schema_ref,
		evaluator => $validator_ref->{evaluator},
	);
	$validator_ref->{evaluator}->add_document($document);

	return $document;
}

=head2 _get_validator ($spec_path)

Load a specification file, or return the validator already created for it.

=head3 Arguments

=head4 $spec_path

Path of the OpenAPI specification.

=head3 Return value

Hash with the parsed specification, the L<OpenAPI::Modern> object, and what is needed to load more files.

=cut

sub _get_validator ($spec_path) {

	if (not defined $validators{$spec_path}) {

		(-f $spec_path) or die "OpenAPI specification $spec_path not found\n";

		my $yaml_parser = YAML::PP->new(boolean => 'JSON::PP');
		my $spec_file = abs_path($spec_path);
		my $validator_ref = {
			spec_file => $spec_file,
			spec => $yaml_parser->load_file($spec_file),
			yaml_parser => $yaml_parser,
			evaluator => JSON::Schema::Modern->new(validate_formats => 1),
			loaded_files => {$spec_file => 1},
		};
		$validator_ref->{openapi} = OpenAPI::Modern->new(
			openapi_document => _add_document($validator_ref, $validator_ref->{spec}, $spec_file),
			evaluator => $validator_ref->{evaluator},
		);
		$validators{$spec_path} = $validator_ref;
	}

	return $validators{$spec_path};
}

=head2 validate_openapi_response ($response, $options_ref)

Validate the status code, the Content-Type and the body of a response against the OpenAPI specification.

=head3 Arguments

=head4 $response

L<HTTP::Response> object, as received from the server.

=head4 $options_ref

Hash that identifies the operation in the specification:

- path_template: path as written in the specification, e.g. '/api/v3/tag/{tagtype}/{tag_or_tagid}'. Required.

- method: HTTP method, 'GET' by default.

- spec_path: path of the specification, docs/api/ref/api-v3.yaml by default.

=head3 Return value

List of errors, as strings. It is empty if the response is valid.
A problem in the specification itself (e.g. a $ref to a file that does not exist) is also returned as an error.

=cut

sub validate_openapi_response ($response, $options_ref) {

	my $path_template = $options_ref->{path_template} // die "validate_openapi_response: path_template is required\n";
	my $method = $options_ref->{method} // 'GET';
	my $spec_path = $options_ref->{spec_path} // $default_spec_path;

	my $validator_ref;
	eval {
		$validator_ref = _get_validator($spec_path);
		my $path_item_ref = $validator_ref->{spec}{paths}{$path_template} // {};
		my $operation_ref = $path_item_ref->{lc($method)} // {};
		_load_external_refs($validator_ref, $operation_ref->{responses}, $validator_ref->{spec_file});
		1;
	} or do {
		my $error = $@;
		# Forget the partially loaded files, so that the next validation reports the error too
		delete $validators{$spec_path};
		chomp($error);
		return ($error);
	};

	# When the server sends a chunked response, LWP decodes the body and renames the Transfer-Encoding header.
	# OpenAPI::Modern then reports a missing Content-Length: set it, on a copy to keep the original response as is.
	if ((defined $response->header('Client-Transfer-Encoding')) and (not defined $response->content_length)) {
		$response = $response->clone;
		$response->content_length(length($response->content));
	}

	my $result = $validator_ref->{openapi}
		->validate_response($response, {path_template => $path_template, method => uc($method)});

	my @errors = ();
	foreach my $error ($result->errors) {
		push @errors, "$error";
	}
	# Never let an invalid response pass only because there are no details
	if ((not $result->valid) and (not @errors)) {
		push @errors, 'invalid response, without details';
	}

	return @errors;
}

1;
