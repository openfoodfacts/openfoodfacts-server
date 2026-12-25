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

package ProductOpener::SearchALicious;

use ProductOpener::PerlStandards;

use Exporter qw< import >;
use HTTP::Request;
use JSON::MaybeXS qw/encode_json decode_json/;
use Log::Any qw($log);

use ProductOpener::Config qw/$search_a_licious_url %server_options/;
use ProductOpener::HTTP qw/create_user_agent single_param/;

BEGIN {
	use vars qw(@ISA @EXPORT @EXPORT_OK %EXPORT_TAGS);
	require Exporter;
	@ISA = qw(Exporter);
	@EXPORT = qw();
	@EXPORT_OK = qw(
		&can_use_search_a_licious
		&translate_query_to_search_a_licious
		&translate_sort_by_to_search_a_licious
		&build_search_a_licious_request
		&execute_search_a_licious_query
	);
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

=head1 NAME

ProductOpener::SearchALicious - Fulfill Classic search queries via Search-a-licious

=head1 DESCRIPTION

Translates Classic search queries (MongoDB query hashes and search parameters)
into Search-a-licious REST API requests (C<POST /search>), returning matching
product barcodes and total match counts for hydration from MongoDB.
Any unsupported query or backend error returns C<undef> so the caller can
seamlessly fall back to MongoDB.

=cut

# Maximum number of results (page * page_size) supported by Search-a-licious / Elasticsearch.
my $MAX_SEARCH_A_LICIOUS_RESULTS = 10_000;

# Default HTTP timeout in seconds when calling Search-a-licious.
my $DEFAULT_TIMEOUT_SECONDS = 5;

# Mapping from MongoDB product fields to Search-a-licious index fields (openfoodfacts.yml).
my %MONGO_TO_SAL_FIELD = (
	categories_tags => 'categories',
	labels_tags => 'labels',
	brands_tags => 'brands',
	countries_tags => 'countries',
	states_tags => 'states',
	origins_tags => 'origins',
	allergens_tags => 'allergens',
	traces_tags => 'traces',
	additives_tags => 'additives',
	vitamins_tags => 'vitamins',
	minerals_tags => 'minerals',
	amino_acids_tags => 'amino_acids',
	nucleotides_tags => 'nucleotides',
	stores_tags => 'stores',
	languages_tags => 'languages',
	manufacturing_places_tags => 'manufacturing_places',
	emb_codes_tags => 'emb_codes',
	ingredients_tags => 'ingredients_tags',
	ingredients_analysis_tags => 'ingredients_analysis_tags',
	nutrition_grades_tags => 'nutrition_grades_tags',
	environmental_score_tags => 'environmental_score',
	editors_tags => 'editors_tags',
	checkers_tags => 'checkers_tags',
	correctors_tags => 'correctors_tags',
	photographers_tags => 'photographers',
	teams_tags => 'teams',
	misc_tags => 'misc_tags',
	popularity_tags => 'popularity_tags',
	data_quality_bugs_tags => 'data_quality_bugs_tags',
	data_quality_errors_tags => 'data_quality_errors_tags',
	data_quality_info_tags => 'data_quality_info_tags',
	code => 'code',
	creator => 'creator',
	owner => 'owner',
	lang => 'lang',
	lc => 'lc',
	last_editor => 'last_editor',
	last_modified_by => 'last_modified_by',
	last_checker => 'last_checker',
	nutrition_grades => 'nutrition_grades',
	nutriscore_grade => 'nutriscore_grade',
	nutriscore_score => 'nutriscore_score',
	environmental_score_grade => 'environmental_score_grade',
	environmental_score_score => 'environmental_score_score',
	nova_group => 'nova_group',
	ingredients_n => 'ingredients_n',
	known_ingredients_n => 'known_ingredients_n',
	unknown_ingredients_n => 'unknown_ingredients_n',
	additives_n => 'additives_n',
	product_quantity => 'product_quantity',
	completeness => 'completeness',
	scans_n => 'scans_n',
	unique_scans_n => 'unique_scans_n',
	created_t => 'created_t',
	last_modified_t => 'last_modified_t',
	'nutriments.energy-kcal_100g' => 'nutriments.energy-kcal_100g',
	'nutriments.energy-kj_100g' => 'nutriments.energy-kj_100g',
	'nutriments.fat_100g' => 'nutriments.fat_100g',
	'nutriments.saturated-fat_100g' => 'nutriments.saturated-fat_100g',
	'nutriments.carbohydrates_100g' => 'nutriments.carbohydrates_100g',
	'nutriments.sugars_100g' => 'nutriments.sugars_100g',
	'nutriments.proteins_100g' => 'nutriments.proteins_100g',
	'nutriments.fiber_100g' => 'nutriments.fiber_100g',
	'nutriments.salt_100g' => 'nutriments.salt_100g',
	'nutriments.sodium_100g' => 'nutriments.sodium_100g',
	'nutriments.alcohol_100g' => 'nutriments.alcohol_100g',
);

# Mapping from Product Opener sort_by values to Search-a-licious sort_by strings.
my %SORT_BY_MAP = (
	popularity => '-popularity_key',
	popularity_key => '-popularity_key',
	unique_scans_n => '-unique_scans_n',
	scans_n => '-scans_n',
	created_t => '-created_t',
	last_modified_t => '-last_modified_t',
	environmental_score_score => '-environmental_score_score',
	nutriscore_score => 'nutriscore_score',
	completeness => 'completeness',
);

# Mapping from MongoDB comparison operators to Lucene range operators.
my %RANGE_OP_MAP = (
	'$gt' => '>',
	'$gte' => '>=',
	'$lt' => '<',
	'$lte' => '<=',
);

sub _append_debug ($data_debug_ref, $line) {
	if (defined $data_debug_ref) {
		${$data_debug_ref} .= $line . "\n";
	}
	return;
}

=head2 can_use_search_a_licious ($request_ref, $query_ref, $data_debug_ref)

Determines whether Search-a-licious can be used to fulfill the given search request:
- C<$search_a_licious_url> must be configured
- Product type must be C<food> and not on the producers platform
- Obsolete products must not be requested
- C<search_a_licious=0> must not be passed in the request

Returns 1 if enabled, 0 otherwise.

=cut

sub can_use_search_a_licious ($request_ref, $query_ref, $data_debug_ref = undef) {
	if ((not defined $search_a_licious_url) or ($search_a_licious_url eq '')) {
		return 0;
	}

	my $param_sal = $request_ref->{search_a_licious} // single_param('search_a_licious') // 1;
	if ($param_sal eq '0' or not $param_sal) {
		_append_debug($data_debug_ref, 'search_a_licious: disabled by parameter');
		return 0;
	}

	my $product_type = $server_options{product_type} // '';
	if ($product_type ne 'food') {
		_append_debug($data_debug_ref, "search_a_licious: unsupported product_type ($product_type)");
		return 0;
	}

	if ($server_options{producers_platform}) {
		_append_debug($data_debug_ref, 'search_a_licious: disabled on producers platform');
		return 0;
	}

	my $obsolete = $request_ref->{obsolete} // single_param('obsolete');
	if ($obsolete or (defined $query_ref and exists $query_ref->{obsolete})) {
		_append_debug($data_debug_ref, 'search_a_licious: disabled for obsolete products');
		return 0;
	}

	return 1;
}

# Quote a literal string value for Lucene field:"value" queries.
sub _quote_lucene_value ($value) {
	my $escaped = "$value";
	$escaped =~ s/\\/\\\\/g;
	$escaped =~ s/"/\\"/g;
	return '"' . $escaped . '"';
}

# Escape Lucene special characters in free-text search terms so arbitrary user input
# does not trigger Lucene query parse errors.
sub _escape_lucene_free_text ($text) {
	my @tokens = ();
	foreach my $token (split(/\s+/, $text)) {
		next if $token eq '';
		$token =~ s{([+\-&|!(){}\[\]^"~*?:\\/])}{\\$1}g;
		push @tokens, $token;
	}
	return join(' ', @tokens);
}

# Translate a single MongoDB field condition into a Lucene clause.
# Returns undef if any operator or value type is unsupported.
sub _translate_field_condition ($sal_field, $value) {
	if (not defined $value) {
		return undef;
	}

	if (ref $value eq '') {
		return $sal_field . ':' . _quote_lucene_value($value);
	}

	if (ref $value ne 'HASH') {
		return undef;
	}

	my @clauses = ();
	foreach my $op (sort keys %{$value}) {
		my $operand = $value->{$op};

		if ($op eq '$ne') {
			return undef if ref $operand ne '';
			push @clauses, '-' . $sal_field . ':' . _quote_lucene_value($operand);
		}
		elsif ($op eq '$in' or $op eq '$nin') {
			return undef if ref $operand ne 'ARRAY' or scalar @{$operand} == 0;
			my @quoted = ();
			foreach my $item (@{$operand}) {
				return undef if ref $item ne '';
				push @quoted, _quote_lucene_value($item);
			}
			my $prefix = ($op eq '$nin') ? '-' : '';
			push @clauses, $prefix . $sal_field . ':(' . join(' OR ', @quoted) . ')';
		}
		elsif (exists $RANGE_OP_MAP{$op}) {
			return undef if ref $operand ne '';
			# Validate numeric operand to avoid invalid Lucene range syntax.
			return undef if $operand !~ /^-?\d+(?:\.\d+)?$/;
			push @clauses, $sal_field . ':' . $RANGE_OP_MAP{$op} . $operand;
		}
		else {
			return undef;
		}
	}

	return undef if scalar @clauses == 0;
	return join(' AND ', @clauses);
}

# Translate a nova_groups_tags condition (e.g. "en:4-ultra-processed-...") to nova_group.
sub _translate_nova_groups_tags ($value) {
	if (ref $value eq '') {
		return undef unless $value =~ /^en:([1-4])\b/;
		return 'nova_group:' . _quote_lucene_value($1);
	}

	if (ref $value eq 'HASH') {
		my $translated = {};
		foreach my $op (keys %{$value}) {
			my $operand = $value->{$op};
			if (ref $operand eq 'ARRAY') {
				my @mapped = ();
				foreach my $item (@{$operand}) {
					return undef unless defined $item and $item =~ /^en:([1-4])\b/;
					push @mapped, $1;
				}
				$translated->{$op} = \@mapped;
			}
			elsif (defined $operand and $operand =~ /^en:([1-4])\b/) {
				$translated->{$op} = $1;
			}
			else {
				return undef;
			}
		}
		return _translate_field_condition('nova_group', $translated);
	}

	return undef;
}

# Recursively translate a MongoDB query hashref into a Lucene query string.
sub _translate_query_node ($query_ref, $search_terms, $ignore_keywords) {
	return undef if ref $query_ref ne 'HASH';

	my @parts = ();

	foreach my $key (sort keys %{$query_ref}) {
		my $val = $query_ref->{$key};

		if ($key eq '_keywords') {
			next if $ignore_keywords;
			if (ref $val eq 'HASH' and ref $val->{'$all'} eq 'ARRAY') {
				my $free_text = _escape_lucene_free_text(join(' ', @{$val->{'$all'}}));
				push @parts, $free_text if $free_text ne '';
			}
			elsif (ref $val eq '') {
				my $free_text = _escape_lucene_free_text($val);
				push @parts, $free_text if $free_text ne '';
			}
			else {
				return undef;
			}
			next;
		}

		if ($key eq '$and' or $key eq '$or') {
			return undef if ref $val ne 'ARRAY' or scalar @{$val} == 0;
			my $joiner = ($key eq '$and') ? ' AND ' : ' OR ';
			my @sub_clauses = ();
			foreach my $sub_query (@{$val}) {
				my $sub_str = _translate_query_node($sub_query, undef, 0);
				return undef unless defined $sub_str;
				push @sub_clauses, "($sub_str)" if $sub_str ne '';
			}
			push @parts, '(' . join($joiner, @sub_clauses) . ')' if scalar @sub_clauses > 0;
			next;
		}

		if ($key eq 'nova_groups_tags') {
			my $clause = _translate_nova_groups_tags($val);
			return undef unless defined $clause;
			push @parts, $clause;
			next;
		}

		if (exists $MONGO_TO_SAL_FIELD{$key}) {
			my $clause = _translate_field_condition($MONGO_TO_SAL_FIELD{$key}, $val);
			return undef unless defined $clause;
			push @parts, $clause;
			next;
		}

		# Unsupported MongoDB field: signal fallback to MongoDB.
		return undef;
	}

	if (defined $search_terms and $search_terms ne '') {
		my $free_text = _escape_lucene_free_text($search_terms);
		unshift @parts, $free_text if $free_text ne '';
	}

	return join(' AND ', @parts);
}

=head2 translate_query_to_search_a_licious ($query_ref, $request_ref)

Translates a MongoDB C<$query_ref> (and optional C<$request_ref->{search_terms}>)
into a Search-a-licious Lucene query string.

Returns the Lucene query string (which may be empty C<''> for an unfiltered query),
or C<undef> if the query contains unsupported fields or operators.

=cut

sub translate_query_to_search_a_licious ($query_ref, $request_ref = {}) {
	$query_ref //= {};
	my $search_terms = $request_ref->{search_terms};
	my $has_search_terms = (defined $search_terms and $search_terms ne '');
	return _translate_query_node($query_ref, $search_terms, $has_search_terms);
}

=head2 translate_sort_by_to_search_a_licious ($sort_by, $request_ref, $has_search_terms)

Maps a Product Opener C<$sort_by> value to a Search-a-licious C<sort_by> value.

Returns C<($supported, $sal_sort_by)>. If C<$supported> is 0, the caller should
fall back to MongoDB. When C<$has_search_terms> is true and no explicit sort was
requested, returns C<(1, undef)> so Search-a-licious ranks by relevance.

=cut

sub translate_sort_by_to_search_a_licious ($sort_by, $request_ref = {}, $has_search_terms = 0) {
	if ($has_search_terms and not $request_ref->{sort_by_explicit} and not defined $request_ref->{sort_by}) {
		return (1, undef);
	}

	if (not defined $sort_by or $sort_by eq '' or $sort_by eq 'nothing') {
		return (1, undef);
	}

	if (exists $SORT_BY_MAP{$sort_by}) {
		return (1, $SORT_BY_MAP{$sort_by});
	}

	return (0, undef);
}

=head2 build_search_a_licious_request ($request_ref, $query_ref, $sort_by, $limit, $page)

Builds the JSON payload hashref for Search-a-licious C<POST /search>, or returns
C<undef> if the query, sort order, or pagination is not supported by Search-a-licious.

=cut

sub build_search_a_licious_request ($request_ref, $query_ref, $sort_by, $limit, $page) {
	$page //= 1;
	$limit //= 24;

	if ($page < 1 or $limit < 1 or ($page * $limit) > $MAX_SEARCH_A_LICIOUS_RESULTS) {
		return undef;
	}

	my $q = translate_query_to_search_a_licious($query_ref, $request_ref);
	return undef unless defined $q;

	my $has_search_terms = (defined $request_ref->{search_terms} and $request_ref->{search_terms} ne '');
	my ($sort_supported, $sal_sort_by)
		= translate_sort_by_to_search_a_licious($sort_by, $request_ref, $has_search_terms);
	return undef unless $sort_supported;

	my $lc = $request_ref->{lc} || 'en';

	my $payload_ref = {
		page => 0 + $page,
		page_size => 0 + $limit,
		fields => ['code'],
		langs => [$lc],
	};

	if ($q ne '') {
		$payload_ref->{q} = $q;
	}

	if (defined $sal_sort_by) {
		$payload_ref->{sort_by} = $sal_sort_by;
	}

	return $payload_ref;
}

=head2 execute_search_a_licious_query ($request_ref, $query_ref, $sort_by, $limit, $page, $data_debug_ref, $ua)

Executes a search against Search-a-licious C<POST /search> requesting only C<code>
fields for hydration.

Returns C<{ count => $total_count, codes => \@codes, took => $ms }> on success,
or C<undef> on unsupported query, HTTP failure, timeout, or invalid response.

=cut

sub execute_search_a_licious_query (
	$request_ref, $query_ref, $sort_by, $limit, $page,
	$data_debug_ref = undef,
	$ua = undef
	)
{
	my $payload_ref = build_search_a_licious_request($request_ref, $query_ref, $sort_by, $limit, $page);
	if (not defined $payload_ref) {
		_append_debug($data_debug_ref, 'search_a_licious: query not translatable, falling back to MongoDB');
		return undef;
	}

	my $base_url = $search_a_licious_url;
	$base_url =~ s/^\s+|\s+$//g;
	$base_url =~ s{/+$}{};

	my $endpoint = "$base_url/search";
	my $timeout = $ENV{SEARCH_A_LICIOUS_TIMEOUT} || $DEFAULT_TIMEOUT_SECONDS;
	$ua //= create_user_agent(timeout => $timeout);

	my $http_req = HTTP::Request->new(POST => $endpoint);
	$http_req->header('Content-Type' => 'application/json');
	$http_req->content(encode_json($payload_ref));

	$log->debug('Querying Search-a-licious', {endpoint => $endpoint, payload => $payload_ref}) if $log->is_debug();

	my $res = $ua->request($http_req);
	if (not $res->is_success) {
		$log->warn('Search-a-licious HTTP error', {endpoint => $endpoint, status => $res->status_line});
		_append_debug($data_debug_ref, 'search_a_licious failed (' . $res->status_line . '), falling back to MongoDB');
		return undef;
	}

	my $decoded;
	eval {$decoded = decode_json($res->decoded_content);};
	if ($@ or ref $decoded ne 'HASH' or ref $decoded->{hits} ne 'ARRAY' or not defined $decoded->{count}) {
		$log->warn('Search-a-licious invalid JSON response', {endpoint => $endpoint, error => $@});
		_append_debug($data_debug_ref, 'search_a_licious returned invalid response, falling back to MongoDB');
		return undef;
	}

	my @codes = ();
	foreach my $hit (@{$decoded->{hits}}) {
		next unless ref $hit eq 'HASH' and defined $hit->{code};
		push @codes, $hit->{code};
	}

	_append_debug($data_debug_ref,
		'fulfilled by search_a_licious (count=' . $decoded->{count} . ', hits=' . scalar(@codes) . ')');

	return {
		count => 0 + $decoded->{count},
		codes => \@codes,
		took => $decoded->{took},
	};
}

1;
