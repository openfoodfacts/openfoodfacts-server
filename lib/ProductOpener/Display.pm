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
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

=head1 NAME

ProductOpener::Display - list, create and save products

=head1 SYNOPSIS

C<ProductOpener::Display> generates the HTML code for the web site
and the JSON responses for the API.

=head1 DESCRIPTION



=cut

package ProductOpener::Display;

use ProductOpener::PerlStandards;
use Exporter qw(import);

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		%index_tag_types_set

		&init_request

		&display_date
		&display_date_tag
		&display_date_iso
		&display_pagination
		&get_packager_code_coordinates
		&display_icon

		&display_structured_response
		&display_too_many_requests_page_and_exit
		&display_no_index_page_and_exit
		&display_robots_txt_and_exit
		&display_page
		&display_text
		&display_stats
		&display_points
		&display_mission
		&display_tag_page
		&display_search_results
		&display_error
		&display_error_and_exit
		&is_api_request

		&compare_product_nutrition_facts_to_categories
		&data_to_display_nutrition_table
		&display_product
		&display_product_api
		&display_product_history
		&get_language_neutral_link
		&get_product_history_revisions

		&get_search_field_path_components
		&get_search_field_title_and_details
		&search_and_display_products
		&search_and_export_products
		&search_and_graph_products
		&search_and_map_products
		&search_permalink
		&display_recent_changes
		&display_taxonomy_api
		&map_of_products

		&display_ingredients_analysis_details
		&display_ingredients_analysis
		&display_possible_improvement_description
		&display_properties

		&data_to_display_nutriscore
		&data_to_display_nutrient_levels
		&data_to_display_ingredients_analysis
		&data_to_display_ingredients_analysis_details

		&count_products
		&add_params_to_query
		&add_params_and_filters_to_query
		&generate_query_cache_key

		&is_valid_search_graph_field
		&validate_graph_axes

		&process_template
		&donate_link

		@search_series

		$images_subdomain
		$static_subdomain

		$test
		@lcs
		$tt

		$nutrient_table

		%file_timestamps

		$show_environmental_score
		$attributes_options_ref
		$knowledge_panels_options_ref

		&display_nutriscore_calculation_details_2021

	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use Scalar::Util qw(looks_like_number);
use ProductOpener::HTTP
	qw(set_http_response_header write_http_response_headers get_http_request_header extension_and_query_parameters_to_redirect_url redirect_to_url single_param request_param create_user_agent);
use ProductOpener::Store qw(get_string_id_for_lang retrieve retrieve_object);
use ProductOpener::Config qw(:all);
use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Tags qw(:all);
use ProductOpener::ProductsTags qw/:all/;
use ProductOpener::Users qw(:all);
use ProductOpener::Texts qw(%texts);
use ProductOpener::Lang qw(:all);
use ProductOpener::Images qw(display_image data_to_display_image add_images_urls_to_product);
use ProductOpener::Food qw(:all);
use ProductOpener::Nutrition qw(get_unit_label_for_nutrient);
use ProductOpener::Ingredients qw(flatten_sub_ingredients);
use ProductOpener::Products qw(:all);
use ProductOpener::Missions qw(:all);
use ProductOpener::MissionsConfig qw(:all);
use ProductOpener::URL qw(format_subdomain get_owner_pretty_path get_producers_platform_url);
use ProductOpener::Data qw(:all);
use ProductOpener::Numbers qw/$number_regexp/;
use ProductOpener::Text qw(escape_char get_decimal_formatter get_percent_formatter remove_tags_and_quote);
use ProductOpener::Nutriscore qw(%points_thresholds compute_nutriscore_grade);
use ProductOpener::EnvironmentalScore qw(localize_environmental_score);
use ProductOpener::Attributes qw(compute_attributes list_attributes);
use ProductOpener::KnowledgePanels
	qw(create_panel_from_json_template create_knowledge_panels initialize_knowledge_panels_options);
use ProductOpener::KnowledgePanelsTags qw(create_tag_knowledge_panels);
use ProductOpener::Orgs qw(is_user_in_org_group retrieve_org);
use ProductOpener::Web
	qw(display_data_quality_issues_and_improvement_opportunities display_field display_knowledge_panel);
use ProductOpener::Recipes qw(add_product_recipe_to_set analyze_recipes compute_product_recipe);
use ProductOpener::PackagerCodes
	qw($ec_code_regexp %geocode_addresses %packager_codes init_geocode_addresses init_packager_codes);
use ProductOpener::Export qw(export_csv);
use ProductOpener::API qw(add_error customize_response_for_product process_api_request sanitize);
use ProductOpener::Units qw/g_to_unit/;
use ProductOpener::Cache qw/$max_memcached_object_size $memd generate_cache_key get_cache_results set_cache_results/;
use ProductOpener::Permissions qw/has_permission/;
use ProductOpener::ProductsFeatures qw(feature_enabled);
use ProductOpener::RequestStats qw(:all);
use ProductOpener::PackagingFoodContact qw/determine_food_contact_of_packaging_components_service/;
use ProductOpener::Auth qw/get_oidc_implementation_level/;
use ProductOpener::ConfigEnv qw/:all/;
use ProductOpener::Stats qw/:all/;

use Encode;
use URI::Escape::XS qw/uri_escape/;
use CGI::Carp qw(fatalsToBrowser);
use CGI qw(:cgi :cgi-lib :form escapeHTML charset);
use HTML::Entities;
use DateTime::Lite;
use MongoDB;
use Tie::IxHash;
use JSON::MaybeXS;
use Text::CSV;
use XML::Simple;
use Storable qw(dclone freeze);
use boolean;
use Excel::Writer::XLSX;
use Template;
use Devel::Size qw(size total_size);
use Data::DeepAccess qw(deep_get deep_set deep_exists);
use Log::Log4perl;
use Tie::IxHash;

use Log::Any '$log', default_adapter => 'Stderr';
use List::Util qw(any);

use Apache2::Request ();
use Apache2::RequestUtil ();
use Apache2::RequestRec ();
use Apache2::Const qw(:http :common);

use URI::Find;

my $uri_finder = URI::Find->new(
	sub ($uri, $orig_uri) {
		if ($uri =~ /\http/) {
			return qq|<a href="$uri">$orig_uri</a>|;
		}
		else {
			return $orig_uri;
		}
	}
);

# Make sure we include convert_blessed to cater for blessed objects, like booleans
# Sort keys of JSON output
# $json has utf8 disabled: it encodes to Perl Unicode strings
my $json = JSON::MaybeXS->new->convert_blessed->utf8(0)->allow_nonref->canonical;
my $json_indent = JSON::MaybeXS->new->convert_blessed->indent(1)->utf8(0)->allow_nonref->canonical;
# $json_utf8 has utf8 enabled: it encodes to UTF-8 bytes
my $json_utf8 = JSON::MaybeXS->new->convert_blessed->utf8(1)->allow_nonref->canonical;

=head1 VARIABLES

Exported variables that are available for other modules.

=head2 %file_timestamps

When the module is loaded (at the start of Apache with mod_perl), we record the modification date
of static files like CSS styles an JS code so that we can add a version parameter to the request
in order to make sure the browser will not serve an old cached version.

=head3 Synopsis

    $$request_ref->{scripts} .= <<HTML
        <script type="text/javascript" src="/js/dist/product-multilingual.js?v=$file_timestamps{"js/dist/product-multilingual.js"}"></script>
    HTML
    ;

=head3 Configuration

The files that need to be checked need to be specified in the code of Display.pm.

	e.g.

    %file_timestamps = (
    	"css/dist/app.css" => "CSS file generated by the 'npm run build' command",
    	"css/dist/product-multilingual.css" => "CSS file generated by the 'npm run build' command",
    	"js/dist/product-multilingual.js" => "JS file generated by the 'npm run build' command",
    );

=cut

%file_timestamps = (
	"css/dist/app-ltr.css" => "CSS file generated by the 'npm run build' command",
	"css/dist/app-rtl.css" => "CSS file generated by the 'npm run build' command",
	"css/dist/product-multilingual.css" => "CSS file generated by the 'npm run build' command",
	"js/dist/product-multilingual.js" => "JS file generated by the 'npm run build' command",
	"js/dist/search.js" => "JS file generated by the 'npm run build' command",
);

my $start_time = time();
foreach my $file (sort keys %file_timestamps) {

	if (-e "$www_root/$file") {
		$file_timestamps{$file} = (stat "$www_root/$file")[9];
	}
	else {
		#$log->trace("A timestamped file does not exist. Falling back to process start time, in case we are running in different Docker containers.", { path => "$www_root/$file", source => $file_timestamps{$file}, fallback => $start_time }) if $log->is_trace();
		$file_timestamps{$file} = $start_time;
	}
}

# On demand exports can be very big, limit the number of products
my $export_limit = 10000;

if (defined $options{export_limit}) {
	$export_limit = $options{export_limit};
}

# Save all tag types to index in a set to make checks easier
%index_tag_types_set = ();
@index_tag_types_set{@ProductOpener::Config::index_tag_types} = ();

# Initialize the Template module
$tt = Template->new(
	{
		INCLUDE_PATH => $data_root . '/templates',
		INTERPOLATE => 1,
		EVAL_PERL => 1,
		STAT_TTL => 60,    # cache templates in memory for 1 min before checking if the source changed
		COMPILE_EXT => '.ttc',    # compile templates to Perl code for much faster reload
		COMPILE_DIR => $data_root . "/tmp/templates",
		ENCODING => 'UTF-8',
		FILTERS => {
			# UTF-8-safe ucfirst filter to avoid "Wide character in ucfirst" warnings
			# Standard Perl ucfirst doesn't handle multi-byte UTF-8 characters properly
			ucfirst => sub {
				my $text = shift;
				return '' unless defined $text;
				# Use uc() on first character which works correctly with UTF-8
				# when utf8 flag is set (Template Toolkit handles this with ENCODING => 'UTF-8')
				return uc(substr($text, 0, 1)) . substr($text, 1);
			},
			js => sub {
				my $text = shift;
				return '' unless defined $text;
				# Encode the text as a JSON string for safe inclusion in JavaScript
				return $json_utf8->encode($text);
			},
		},
		# Global template functions (not filters): e.g. [% encode_json(pointers) %]
		# Filters stringify refs (ARRAY(0x...)), while a function preserves them,
		# so structures must go through a function. Uses $json (utf8(0))
		# to return character strings for TT with ENCODING => 'UTF-8'.
		# Only pure / static subs live here: no per-request state ($request_ref,
		# $target_lc, time()). Per-process stash values override these globals.
		VARIABLES => {
			encode_json => sub ($var) {
				return $json->encode($var);
			},
			# Note: use late-binding wrappers (not \&foo refs) so that mocks
			# and redefinitions (e.g. in unit tests) are honored at call time.
			feature_enabled => sub {
				return feature_enabled(@_);
			},
			# escaping quotes for use in javascript or json
			# using short names to favour readability
			esq => sub {escape_char(@_, "\'")},    # esq as escape_single_quote_and_newlines
			edq => sub {escape_char(@_, '"')},    # edq as escape_double_quote
			display_icon => sub {
				return display_icon(@_);
			},
			display_date_without_time => sub {
				return display_date_without_time(@_);
			},
			display_date_ymd => sub {
				return display_date_ymd(@_);
			},
			display_date_tag => sub {
				return display_date_tag(@_);
			},
			product_url => sub {
				return product_url(@_);
			},
			product_action_url => sub {
				return product_action_url(@_);
			},
			product_name_brand_quantity => sub {
				return product_name_brand_quantity(@_);
			},
			# These closures read the global $lc at call time, same as before.
			canonicalize_taxonomy_tag_link => sub ($tagtype, $tag) {
				return canonicalize_taxonomy_tag_link($lc, $tagtype, $tag);
			},
			display_taxonomy_tag => sub ($tagtype, $tag) {
				return display_taxonomy_tag($lc, $tagtype, $tag);
			},
			display_taxonomy_tag_name => sub ($tagtype, $tag) {
				return display_taxonomy_tag_name($lc, $tagtype, $tag);
			},
			display_taxonomy_tags_list => sub ($tagtype, $tags_ref) {
				if (defined $tags_ref) {
					return join(", ", map {display_taxonomy_tag($lc, $tagtype, $_)} @$tags_ref);
				}
				else {
					return "";
				}
			},
			round => sub ($var) {
				# Check if $var is defined and is numeric
				if (defined $var && $var =~ /^-?\d+(\.\d+)?$/) {
					return sprintf("%.0f", $var);
				}
				else {
					return;
				}
			},
			sprintf => sub ($var1, $var2) {
				return sprintf($var1, $var2);
			},
			uri_escape => sub ($var) {
				return uri_escape($var);
			},
		},
	}
);

# Initialize exported variables

my $default_request_ref = {page => 1,};

# Initialize internal variables
# - using my $variable; is causing problems with mod_perl, it looks
# like inside subroutines below, they retain the first value they were
# called with. (but no "$variable will not stay shared" warning).
# Converting them to global variables.
# - better solution: create a class?

use vars qw();

sub get_world_subdomain() {
	my $prefix = ($lc eq "en") ? "world" : "world-$lc";
	return format_subdomain($prefix);
}

$static_subdomain = format_subdomain('static');
$images_subdomain = format_subdomain('images');

=head1 FUNCTIONS

=head2 donate_link ( $request_ref )

Returns the donate page URL on the host of the request. On Android, a link to another host of the same domain
is opened in the app, which cannot show the donate page.

=cut

sub donate_link ($request_ref) {
	my $link = lang("donate_link");
	my $formatted_subdomain = $request_ref->{formatted_subdomain};
	$link =~ s{^https?://[^/]+\.\Q$server_domain\E(?=/)}{$formatted_subdomain} if $formatted_subdomain;
	return $link;
}

=head2 process_template ( $template_filename , $template_data_ref , $result_content_ref, $request_ref = {} )

Add some functions and variables needed by many templates and process the template with template toolkit.

=cut

sub process_template ($template_filename, $template_data_ref, $result_content_ref, $request_ref = {}) {

	# give priority to request_ref lc but eventually fallback to global $lc
	my $target_lc = $request_ref->{lc} // $lc;
	# Add functions and values that are passed to all templates

	$template_data_ref->{server_options_private_products} = $server_options{private_products};
	$template_data_ref->{server_options_producers_platform} = $server_options{producers_platform};
	$template_data_ref->{producers_platform_url} = $request_ref->{producers_platform_url};
	$template_data_ref->{public_platform_url} = $request_ref->{public_platform_url};
	$template_data_ref->{server_domain} = $server_domain;
	$template_data_ref->{static_subdomain} = $static_subdomain;
	$template_data_ref->{images_subdomain} = $images_subdomain;
	$template_data_ref->{formatted_subdomain} = $request_ref->{formatted_subdomain};
	$template_data_ref->{donate_link} = donate_link($request_ref);
	(not defined $template_data_ref->{user_id}) and $template_data_ref->{user_id} = $User_id;
	#12279 TODO: Rather than use %User we should add specific fields so that templates don't assume they can access every single user field
	(not defined $template_data_ref->{user}) and $template_data_ref->{user} = \%User;
	(not defined $template_data_ref->{org_id}) and $template_data_ref->{org_id} = $Org_id;
	$template_data_ref->{owner_pretty_path} = get_owner_pretty_path($Owner_id);
	# webcomponents configuration
	$template_data_ref->{robotoff_url} = $robotoff_url;
	$template_data_ref->{folksonomy_uri} = $folksonomy_url;

	my $oidc_implementation_level = get_oidc_implementation_level();
	$template_data_ref->{oidc_implementation_level} = $oidc_implementation_level;
	if (    $oidc_implementation_level > 4
		and defined $template_data_ref->{user_id}
		and defined $template_data_ref->{canon_url})
	{
		$template_data_ref->{keycloak_account_link}
			= ProductOpener::Keycloak->new()->get_account_link($template_data_ref->{canon_url});
	}

	$template_data_ref->{flavor} = $flavor;
	$template_data_ref->{options} = \%options;
	$template_data_ref->{product_type} = $options{product_type};
	$template_data_ref->{admin} = $request_ref->{admin};
	$template_data_ref->{moderator} = $User{moderator};
	$template_data_ref->{pro_moderator} = $User{pro_moderator};
	$template_data_ref->{sep} = separator_before_colon($lc);
	$template_data_ref->{lang} = sub ($stringid) {
		return lang_in_other_lc($target_lc, $stringid);
	};
	# also provide lang_flavor() and lang_product_type() to provide translations specific
	# to a flavor (e.g. off, obf) or product type (e.g. food, beauty)
	$template_data_ref->{lang_flavor} = sub ($stringid) {
		return lang_in_other_lc($target_lc, $stringid . "_" . $flavor);
	};
	$template_data_ref->{lang_product_type} = sub ($stringid) {
		return lang_in_other_lc($target_lc, $stringid . "_" . $options{product_type});
	};
	$template_data_ref->{f_lang} = sub ($stringid, $variables_ref) {
		return f_lang_in_lc($target_lc, $stringid, $variables_ref);
	};
	$template_data_ref->{lc} = $lc;
	$template_data_ref->{cc} //= $request_ref->{cc};
	$template_data_ref->{time_t} = time();
	$template_data_ref->{has_permission} = sub ($permission) {
		return has_permission($request_ref, $permission);
	};

	$template_data_ref->{scripts} = $request_ref->{scripts};
	$template_data_ref->{initjs} = $request_ref->{initjs};
	$template_data_ref->{header} = $request_ref->{header};
	$template_data_ref->{styles} = $request_ref->{styles};
	$template_data_ref->{bodyabout} = $request_ref->{bodyabout};

	return ($tt->process($template_filename, $template_data_ref, $result_content_ref));
}

=head2 init_request ()

C<init_request()> is called at the start of each new request (web page or API).
It initializes a number of variables, in particular:

$cc : country code

$lc : language code

$knowledge_panels_options_ref: Reference to a hashmap that collect options to display knowledge panels for current request
See also L<ProductOpener::KnowledgePanels/knowledge_panels_options_ref>
It also initializes a request object that is returned.

=head3 Parameters

=head4 (optional) Request object reference $request_ref

This function may be passed an existing request object reference
(e.g. pre-containing some fields of the request, like a JSON body).

If not passed, a new request object will be created.


=head3 Return value

Reference to request object.

=cut

sub init_request ($request_ref = {}) {

	$log->debug("init_request - start", {request_ref => sanitize($request_ref)}) if $log->is_debug();

	$request_ref->{stats} = init_request_stats();

	# Clear the context
	delete $log->context->{user_id};
	delete $log->context->{user_session};
	$log->context->{request} = generate_token(16);

	# Initialize the request object
	$request_ref->{referer} = referer();
	$request_ref->{original_query_string} = $ENV{QUERY_STRING};
	# Get the cgi script path if the URL was to a /cgi/ script
	# unset it if it is /cgi/display.pl (default route for non /cgi/ scripts)
	$request_ref->{script_name} = $ENV{SCRIPT_NAME};
	if ($request_ref->{script_name} eq "/cgi/display.pl") {
		delete $request_ref->{script_name};
	}

	# Depending on web server configuration, we may get or not get a / at the start of the QUERY_STRING environment variable
	# remove the / to normalize the query string, as we use it to build some redirect urls
	$request_ref->{original_query_string} =~ s/^\///;

	# Set $request_ref->{is_crawl_bot}
	set_user_agent_request_ref_attributes($request_ref);

	# `no_index` specifies whether we send an empty HTML page with a <meta name="robots" content="noindex">
	# in the HTML headers. This is only done for known web crawlers (Google, Bing, Yandex,...) on webpages that
	# trigger heavy DB aggregation queries and overload our server.
	$request_ref->{no_index} = 0;
	# If deny_all_robots_txt=1, serve a version of robots.txt where all agents are denied access (Disallow: /)
	$request_ref->{deny_all_robots_txt} = 0;

	# For denied crawl bots, also send Disallow: / in robots.txt
	if ($request_ref->{is_denied_crawl_bot}) {
		$log->debug("init_request - denied crawl bot", {user_agent => $request_ref->{user_agent}}) if $log->is_debug();
		$request_ref->{no_index} = 1;
		$request_ref->{deny_all_robots_txt} = 1;
	}

	# Rate-limiter specific settings
	# Also see set_rate_limit_attributes in Routing.pm

	# Each request is (possibly) associated with a rate limiter bucket
	$request_ref->{rate_limiter_bucket} = undef;
	# Number of requests the user did in the last minute
	$request_ref->{rate_limiter_user_requests} = undef;
	# Limit of requests for the specific bucket (and/or user)
	$request_ref->{rate_limiter_limit} = undef;
	# If the rate limiter is blocking the request
	$request_ref->{rate_limiter_blocking} = 0;

	# TODO: global variables should be moved to $request_ref
	$request_ref->{styles} = '';
	$request_ref->{scripts} = '';
	$request_ref->{initjs} = '';
	$request_ref->{header} = '';
	$request_ref->{bodyabout} = '';

	my $r = Apache2::RequestUtil->request();
	$request_ref->{method} = $r->method();

	my $cc = 'world';
	$lc = 'en';
	@lcs = ();
	my $country = 'en:world';

	$r->headers_out->set(Server => "Product Opener");
	# temporarily remove X-Frame-Options: DENY, needed for graphs - 2023/11/23
	#$r->headers_out->set("X-Frame-Options" => "DENY");
	$r->headers_out->set("X-Content-Type-Options" => "nosniff");
	$r->headers_out->set("X-Download-Options" => "noopen");
	$r->headers_out->set("X-XSS-Protection" => "1; mode=block");
	$r->headers_out->set("X-Request-ID" => $log->context->{request});

	# sub-domain format:
	#
	# [2 letters country code or "world"] -> set cc + default language for the country
	# [2 letters country code or "world"]-[2 letters language code] -> set cc + lc
	#
	# Note: cc and lc can be overridden by query parameters
	# (especially for the API so that we can use only one subdomain : api.openfoodfacts.org)

	my $hostname = $r->hostname;
	my $subdomain = lc($hostname);

	local $log->context->{hostname} = $hostname;
	local $log->context->{ip} = remote_addr();
	local $log->context->{query_string} = $request_ref->{original_query_string};

	$subdomain =~ s/\..*//;

	my $original_subdomain = $subdomain;    # $subdomain can be changed if there are cc and/or lc overrides

	$log->debug("initializing request", {subdomain => $subdomain}) if $log->is_debug();

	if ($subdomain eq 'world') {
		($cc, $country, $lc) = ('world', 'en:world', 'en');
	}
	elsif (defined $country_codes{$subdomain}) {
		# subdomain is the country code: fr.openfoodfacts.org, uk.openfoodfacts.org,...
		local $log->context->{subdomain_format} = 1;

		$cc = $subdomain;
		$country = $country_codes{$cc};
		$lc = $country_languages{$cc}[0];    # first official language

		$log->debug("subdomain matches known country code",
			{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country})
			if $log->is_debug();

		if (not exists $Langs{$lc}) {
			$log->debug("current lc does not exist, falling back to lc = en",
				{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country})
				if $log->is_debug();
			$lc = 'en';
		}

	}
	elsif ($subdomain =~ /(.*?)-(.*)/) {
		# subdomain contains the country code and the language code: world-fr.openfoodfacts.org, ch-it.openfoodfacts.org,...
		local $log->context->{subdomain_format} = 2;
		$log->debug("subdomain in cc-lc format - checking values",
			{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country})
			if $log->is_debug();

		if (defined $country_codes{$1}) {
			$cc = $1;
			$country = $country_codes{$cc};
			$lc = $country_languages{$cc}[0];    # first official language
			if (defined $language_codes{$2}) {
				$lc = $2;
				$lc =~ s/-/_/;    # pt-pt -> pt_pt
			}

			$log->debug("subdomain matches known country code",
				{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country})
				if $log->is_debug();
		}
	}
	elsif (defined $country_names{$subdomain}) {
		local $log->context->{subdomain_format} = 3;
		($cc, $country, $lc) = @{$country_names{$subdomain}};

		$log->debug("subdomain matches known country name",
			{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country})
			if $log->is_debug();
	}
	elsif ($request_ref->{original_query_string} !~ /^api\//) {
		# redirect
		my $redirect_url
			= get_world_subdomain()
			. ($request_ref->{script_name} ? $request_ref->{script_name} . "?" : '/')
			. $request_ref->{original_query_string};
		$log->debug("request could not be matched to a known country, redirecting to world",
			{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country, redirect => $redirect_url})
			if $log->is_debug();
		redirect_to_url($request_ref, 302, $redirect_url);
	}

	$lc =~ s/_.*//;    # PT_PT doest not work yet: categories

	if ((not defined $lc) or (($lc !~ /^\w\w(_|-)\w\w$/) and (length($lc) != 2))) {
		$log->debug("replacing unknown lc with en", {lc => $lc}) if $log->debug();
		$lc = 'en';
	}

	# If the language is equal to the first language of the country, but we are on a different subdomain, redirect to the main country subdomain. (fr-fr => fr)
	if (    (defined $lc)
		and (defined $cc)
		and (defined $country_languages{$cc}[0])
		and ($country_languages{$cc}[0] eq $lc)
		and ($subdomain ne $cc)
		and ($subdomain !~ /^(ssl-)?api/)
		and ($r->method() eq 'GET')
		and ($request_ref->{original_query_string} !~ /^api\//))
	{
		# redirect
		my $ccdom = format_subdomain($cc);
		my $redirect_url
			= $ccdom
			. ($request_ref->{script_name} ? $request_ref->{script_name} . "?" : '/')
			. $request_ref->{original_query_string};
		$log->debug(
			"lc is equal to first lc of the country, redirecting to countries main domain",
			{subdomain => $subdomain, lc => $lc, cc => $cc, country => $country, redirect => $redirect_url}
		) if $log->is_debug();
		redirect_to_url($request_ref, 302, $redirect_url);
	}

	# Allow cc and lc overrides as query parameters
	# do not redirect to the corresponding subdomain
	my $cc_lc_overrides = 0;
	my $param_cc = single_param('cc');
	if ((defined $param_cc) and ((defined $country_codes{lc($param_cc)}) or (lc($param_cc) eq 'world'))) {
		$cc = lc($param_cc);
		$country = $country_codes{$cc};
		$cc_lc_overrides = 1;
		$log->debug("cc override from request parameter", {cc => $cc}) if $log->is_debug();
	}
	my $param_lc = single_param('lc');
	if (defined $param_lc) {
		# allow multiple languages in an ordered list
		@lcs = split(/,/, lc($param_lc));
		if (defined $language_codes{$lcs[0]}) {
			$lc = $lcs[0];
			$cc_lc_overrides = 1;
			$log->debug("lc override from request parameter", {lc => $lc, lcs => \@lcs}) if $log->is_debug();
		}
		else {
			@lcs = ($lc);
		}
	}
	else {
		@lcs = ($lc);
	}
	# change the subdomain if we have overrides so that links to product pages are properly constructed
	if ($cc_lc_overrides) {
		$subdomain = $cc;
		if (not((defined $country_languages{$cc}[0]) and ($lc eq $country_languages{$cc}[0]))) {
			$subdomain .= "-" . $lc;
		}
	}

	# Set cc, lc and lcs in the request object
	# Ideally, we should rely on those fields in the request object
	# and remove the $lc, $cc and @lcs global variables
	$request_ref->{lc} = $lc;
	$request_ref->{cc} = $cc;
	$request_ref->{country} = $country;
	$request_ref->{lcs} = \@lcs;

	# If lc is not one of the official languages of the country and if the request comes from
	# a bot crawler, don't index the webpage (return an empty noindex HTML page)
	# We also disable indexing for all subdomains that don't have the format world, cc or cc-lc
	if ((!any {$_ eq $lc} @{$country_languages{$cc}}) or $subdomain =~ /^(ssl-)?api/) {
		# Use robots.txt with disallow: / for all agents
		$request_ref->{deny_all_robots_txt} = 1;

		if ($request_ref->{is_crawl_bot}) {
			$request_ref->{no_index} = 1;
		}
	}

	if ($options{product_type} eq "petfood") {
		$nutrient_table = $cc_nutrient_table{"opff_default"};
		if (exists $cc_nutrient_table{"opff_" . $cc}) {
			$nutrient_table = $cc_nutrient_table{"opff_" . $cc};
		}
	}
	# food
	else {
		$nutrient_table = $cc_nutrient_table{"off_default"};
		if (exists $cc_nutrient_table{"off_" . $cc}) {
			$nutrient_table = $cc_nutrient_table{"off_" . $cc};
		}
	}

	if ($test) {
		$subdomain =~ s/\.openfoodfacts/.test.openfoodfacts/;
	}

	# Note: the variables below are used in the templates to display web pages
	# They must be set before any call to display a page (including error pages when there is an authentication error)
	# call format_subdomain($subdomain) only once
	$request_ref->{original_subdomain} = $original_subdomain;
	$request_ref->{subdomain} = $subdomain;
	$request_ref->{formatted_subdomain} = format_subdomain($subdomain);
	my $public_platform_url = $request_ref->{formatted_subdomain} . '/';

	# If we are on the producers platform: remove .pro
	if ($public_platform_url =~ /\.pro\.open/) {
		$public_platform_url =~ s/\.pro\.open/\.open/;
	}

	$request_ref->{producers_platform_url} = get_producers_platform_url($subdomain);
	$request_ref->{public_platform_url} = $public_platform_url;

	$log->debug(
		"URI parsed for additional information",
		{
			subdomain => $subdomain,
			original_subdomain => $original_subdomain,
			lc => $lc,
			cc => $cc,
			country => $country
		}
	) if $log->is_debug();

	my $error = ProductOpener::Users::init_user($request_ref, $r);
	if ($error) {
		# We were sent bad user_id / password credentials

		# If it is an API v3 query, the error will be handled by API::process_api_request()
		if ((defined $request_ref->{api_version}) and ($request_ref->{api_version} >= 3)) {
			$log->debug("init_request - init_user error - API v3: continue", {init_user_error => $error})
				if $log->is_debug();
			if ($error eq "error_bad_login_password") {
				# Use a generic API error message without the link to the login page
				$error = "invalid_user_id_and_password";
			}
			add_error(
				$request_ref->{api_response},
				{
					message => {id => $error},
					impact => {id => "failure"},
				},
				403
			);
		}
		# /cgi/auth.pl returns a JSON body
		# for requests to /cgi/auth.pl, we will now return a JSON body, set in /cgi/auth.pl
		elsif ($r->uri() =~ /\/cgi\/auth\.pl/) {
			$log->debug("init_request - init_user error - /cgi/auth.pl: continue", {init_user_error => $error})
				if $log->is_debug();
		}
		# Otherwise we return an error (in JSON for v0 / v1 / v2 API queries, and in HTML for web pages)
		else {
			$log->debug("init_request - init_user error - display error page", {init_user_error => $error})
				if $log->is_debug();
			if ($error eq "invalid_token") {
				# Use the API message for invalid tokens
				$error = "api_message_invalid_token";
			}
			display_error_and_exit($request_ref, $Lang{$error}{$lc}, 403);
		}
	}

	$request_ref->{user_id} = $User_id;

	# %admin is defined in Config.pm
	# admins can change permissions for all users
	$request_ref->{admin} = is_admin_user($User_id);

	$request_ref->{moderator} = $User{moderator};
	$request_ref->{pro_moderator} = $User{pro_moderator};

	# Producers platform: not logged in users, or users with no permission to add products

	if (($server_options{producers_platform})
		and not((defined $Owner_id) and (($Owner_id =~ /^org-/) or ($User{moderator}) or $User{pro_moderator})))
	{
		$request_ref->{styles} .= <<CSS
.hide-when-no-access-to-producers-platform {display:none}
CSS
			;
	}
	else {
		$request_ref->{styles} .= <<CSS
.show-when-no-access-to-producers-platform {display:none}
CSS
			;
	}

	# Not logged in users

	if (defined $User_id) {
		$request_ref->{styles} .= <<CSS
.hide-when-logged-in {display:none}
CSS
			;
	}
	else {
		$request_ref->{styles} .= <<CSS
.show-when-logged-in {display:none}
CSS
			;
	}

	# Enable or disable user food preferences: used to compute attributes and to display
	# personalized product scores and search results
	if (feature_enabled("user_preferences")) {
		$request_ref->{user_preferences} = 1;
	}
	else {
		$request_ref->{user_preferences} = 0;
	}

	$attributes_options_ref = {};

	# Some attributes can have parameters sent in the request parameters (usually in cookies)
	my $attribute_unwanted_ingredients_tags = request_param($request_ref, "attribute_unwanted_ingredients_tags");
	if ($attribute_unwanted_ingredients_tags) {
		$attributes_options_ref->{attribute_unwanted_ingredients_tags} = $attribute_unwanted_ingredients_tags;
	}

	$knowledge_panels_options_ref = {};

	if (not feature_enabled("environmental_score")) {
		$knowledge_panels_options_ref->{skip_environmental_score} = 1;
	}
	if (not feature_enabled("forest_footprint")) {
		$knowledge_panels_options_ref->{skip_forest_footprint} = 1;
	}

	if ($request_ref->{admin}) {
		$knowledge_panels_options_ref->{admin} = 1;
	}
	if ($User{moderator}) {
		$knowledge_panels_options_ref->{moderator} = 1;
	}
	if ($server_options{producers_platform}) {
		$knowledge_panels_options_ref->{producers_platform} = 1;
	}

	$log->debug(
		"owner, org and user",
		{
			private_products => $server_options{private_products},
			owner_id => $Owner_id,
			user_id => $User_id,
			org_id => $Org_id
		}
	) if $log->is_debug();

	# Query parameters

	set_request_stats_value($request_ref->{stats}, "cc", $request_ref->{cc});
	set_request_stats_value($request_ref->{stats}, "lc", $request_ref->{lc});
	set_request_stats_value($request_ref->{stats}, "hostname", $hostname);
	set_request_stats_value($request_ref->{stats}, "original_query_string", $request_ref->{original_query_string});
	set_request_stats_value($request_ref->{stats}, "ip", remote_addr());

	return $request_ref;
}

=head2 set_user_agent_request_ref_attributes ($request_ref)

Set two attributes to `request_ref`:

- `user_agent`: the request User-Agent
- `is_crawl_bot`: a flag (0 or 1) that indicates whether the request comes
  from a known web crawler (Google, Bing,...). We only use User-Agent value
  to set this flag.
- `is_denied_crawl_bot`: a flag (0 or 1) that indicates whether the request
  comes from a web crawler we want to deny access to.

=cut

sub set_user_agent_request_ref_attributes ($request_ref) {
	my $user_agent_str = user_agent() // '';
	$request_ref->{user_agent} = $user_agent_str;

	my $is_crawl_bot = 0;
	my $is_denied_crawl_bot = 0;
	if ($user_agent_str
		=~ /\b(GoogleOther|Googlebot|Googlebot-Image|Google-InspectionTool|bingbot|Applebot|Yandex|DuckDuck|DotBot|Seekport|Ahrefs|DataForSeo|Seznam|ZoomBot|Mojeek|QRbot|Qwant|facebookexternalhit|Bytespider|GPTBot|ChatGPT-User|cohere-ai|anthropic-ai|PerplexityBot|ClaudeBot|Claude-Web|SEOkicks|Searchmetrics|MJ12|SurveyBot|SEOdiver|wotbox|Cliqz|Paracrawl|Scrapy|VelenPublicWebCrawler|Semrush|MegaIndex\.ru|Amazon|aiohttp|python-request|ImagesiftBot|Diffbot|Timpibot|meta-webindexer|meta-externalagent)/i
		)
	{
		$is_crawl_bot = 1;
		if ($user_agent_str
			=~ /\b(bingbot|Seekport|Ahrefs|DataForSeo|Seznam|ZoomBot|Mojeek|QRbot|Bytespider|SEOkicks|Searchmetrics|MJ12|SurveyBot|SEOdiver|wotbox|Cliqz|Paracrawl|Scrapy|VelenPublicWebCrawler|Semrush|MegaIndex\.ru|YandexMarket|Amazon|GPTBot|ChatGPT-User|PerplexityBot|ClaudeBot|Claude-Web|cohere-ai|anthropic-ai|ImagesiftBot|Diffbot|Timpibot|meta-webindexer|meta-externalagent|Applebot)/i
			)
		{
			$is_denied_crawl_bot = 1;
		}
	}
	$request_ref->{is_crawl_bot} = $is_crawl_bot;
	$request_ref->{is_denied_crawl_bot} = $is_denied_crawl_bot;
	$log->debug(
		"set_user_agent_request_ref_attributes",
		{
			user_agent => $user_agent_str,
			is_crawl_bot => $is_crawl_bot,
			is_denied_crawl_bot => $is_denied_crawl_bot
		}
	) if $log->is_debug();
	return;
}

sub _get_date ($t) {

	if (defined $t) {
		my $dt = DateTime::Lite->from_epoch(
			locale => $lc,
			time_zone => $reference_timezone,
			epoch => $t
		);
		return $dt;

	}
	else {
		return;
	}

}

sub display_date ($t) {

	my $dt = _get_date($t);

	if (defined $dt) {
		return $dt->format_cldr($dt->locale()->datetime_format_long);
	}
	else {
		return;
	}

}

sub display_date_without_time ($t) {

	my $dt = _get_date($t);

	if (defined $dt) {
		return $dt->format_cldr($dt->locale()->date_format_long);
	}
	else {
		return;
	}

}

sub display_date_ymd ($t) {

	my $dt = _get_date($t);
	if (defined $dt) {
		return $dt->ymd;
	}
	else {
		return;
	}
}

sub display_date_tag ($t) {

	my $dt = _get_date($t);
	if (defined $dt) {
		my $iso = $dt->iso8601;
		my $dts = $dt->format_cldr($dt->locale()->datetime_format_long);
		return "<time datetime=\"$iso\">$dts</time>";
	}
	else {
		return;
	}
}

sub display_date_iso ($t) {

	my $dt = _get_date($t);
	if (defined $dt) {
		my $iso = $dt->iso8601;
		return $iso;
	}
	else {
		return;
	}
}

=head2 display_error ( $request_ref, $error_message, $status_code )

Display an error message using the site template.

The request is not terminated by this function, it will continue to run.

=cut

=head2 is_api_request ( $request_ref )

Return 1 if the request is an API request (for which errors should be returned in JSON instead of HTML):

- API requests routed by Routing.pm (e.g. /api/v2/product/[code]) for which $request_ref->{api} is set
- API requests detected in display.pl before routing (e.g. authentication errors), for which $request_ref->{api_request} is set
- requests to the CGI scripts of the API (e.g. /cgi/product_jqm2.pl for the WRITE API)
- requests to /cgi/session.pl with jqm=1
- requests with a json, jsonp or xml parameter or extension (e.g. /product/[code].json)
- requests to display.pl with a fields parameter (e.g. /product/[code]?fields=product_name)

=cut

# CGI scripts that are part of the API (see docs/api/ref/api.yaml)
my %api_cgi_scripts = map {$_ => 1} qw(
	product_jqm2.pl
	product_jqm_multilingual.pl
	product_image_upload.pl
	product_image_crop.pl
	product_image_unselect.pl
	ingredients.pl
	nutrients.pl
	suggest.pl
);

sub is_api_request ($request_ref) {

	if ((defined $request_ref->{api}) or ($request_ref->{api_request})) {
		return 1;
	}

	my $script_name = $ENV{SCRIPT_NAME} // '';
	if (($script_name =~ /\/cgi\/([^\/]+)$/) and (exists $api_cgi_scripts{$1})) {
		return 1;
	}

	# session.pl is also the target of sign-in forms on the website: it is an API request only with jqm=1,
	# for which it returns JSON
	if (($script_name =~ /\/cgi\/session\.pl$/) and (single_param('jqm'))) {
		return 1;
	}

	foreach my $parameter ('json', 'jsonp', 'xml') {
		if (single_param($parameter)) {
			return 1;
		}
	}

	# /product/[code]?fields=... is handled as an API request by display.pl
	# (but the product edit form also has a fields parameter)
	if (($script_name =~ /\/cgi\/display\.pl$/) and (single_param('fields'))) {
		return 1;
	}

	# .json, .jsonp and .xml extensions are turned into parameters by Routing.pm, after the user is authenticated
	if (($request_ref->{original_query_string} // '') =~ /^[^?&=]*\.(?:json|jsonp|xml)\b/) {
		return 1;
	}

	return 0;
}

sub display_error ($request_ref, $error_message, $status_code) {

	$log->debug("display_error",
		{error_message => $error_message, status_code => $status_code, request_ref => sanitize($request_ref)})
		if $log->is_debug();

	# For API requests, return the error in JSON (or JSONP / XML if requested) instead of an HTML page
	# using the same format as other errors of the API v0 / v1 / v2 (e.g. product not found)
	if (is_api_request($request_ref)) {
		# Error messages can contain HTML (e.g. a link to reset a password): keep only the text
		my $message = $error_message // '';
		$message =~ s/<\/?[a-z][^>]*>//gi;
		$message = decode_entities($message);
		$message =~ s/\s+/ /g;
		$message =~ s/^\s+|\s+$//g;

		$request_ref->{status_code} = $status_code;
		$request_ref->{structured_response} = {
			status => 0,
			status_verbose => $message,
		};
		display_structured_response($request_ref);
		return;
	}

	# We need to remove the canonical URL from the request so that it does not get displayed in the error page
	# This is needed in particular for facet pages like /some-facet/some-spam-value-that-we-don-t-want-to-output-in-the-error-page
	delete $request_ref->{canon_url};
	delete $request_ref->{canon_rel_url};
	delete $request_ref->{url};
	delete $request_ref->{current_link};
	# the language selector of error pages links to the home page of the other languages
	delete $request_ref->{language_neutral_link};

	my $html = "<p>$error_message</p>";
	$request_ref->{status_code} = $status_code;
	$request_ref->{page_type} = "error";
	$request_ref->{title} = lang('error');
	$request_ref->{content_ref} = \$html;

	display_page($request_ref);
	return;
}

=head2 display_error_and_exit ( $request_ref, $error_message, $status_code )

Display an error message using the site template, and terminate the request immediately.

Any code after the call to display_error_and_exit() will not be executed.

=cut

sub display_error_and_exit ($request_ref, $error_message, $status_code) {

	display_error($request_ref, $error_message, $status_code);
	exit();
}

=head2 display_no_index_page_and_exit ()

Return an empty HTML page with a '<meta name="robots" content="noindex">' directive
in the HTML header.

This is useful to prevent web crawlers to overload our servers by querying webpages
that require a lot of resources (especially aggregation queries).

=cut

sub display_no_index_page_and_exit () {
	my $html
		= '<!DOCTYPE html><html><head><meta name="robots" content="noindex"></head><body><h1>NOINDEX</h1><p>We detected that your browser is a web crawling bot, and this page should not be indexed by web crawlers. If this is unexpected, contact us on Slack or write us an email at <a href="mailto:contact@openfoodfacts.org">contact@openfoodfacts.org</a>.</p></body></html>';
	my $http_headers_ref = {
		'-status' => 200,
		'-expires' => '-1d',
		'-charset' => 'UTF-8',
	};

	print header(%$http_headers_ref);

	my $r = Apache2::RequestUtil->request();
	$r->rflush;
	# Setting the status makes mod_perl append a default error to the body
	# Send 200 instead.
	$r->status(200);
	binmode(STDOUT, ":encoding(UTF-8)");
	print $html;
	exit();
}

=head2 display_too_many_requests_page_and_exit ()

Return a page with a 429 status code and a message explaining that the user is sending too many requests.

=cut

sub display_too_many_requests_page_and_exit() {
	my $http_headers_ref = {
		'-status' => 429,
		'-charset' => 'UTF-8',
	};
	print header(%$http_headers_ref);
	my $html
		= '<!DOCTYPE html><html><head><meta name="robots" content="noindex"></head><body><h1>TOO MANY REQUESTS</h1><p>You are sending too many requests to our servers.</p><p>To know more about the rate limits we enforce, please refer to the <a href="https://openfoodfacts.github.io/openfoodfacts-server/api/#rate-limits">rate-limit section in our documentation</a>.</p><p>If you need to download data about a large number of products, it\'s preferable to <a href="https://world.openfoodfacts.org/data">download a data dump</a>. If this is unexpected, contact us on Slack or write us an email at <a href="mailto:contact@openfoodfacts.org">contact@openfoodfacts.org</a>.</p></body></html>';

	my $r = Apache2::RequestUtil->request();
	$r->rflush;
	$r->custom_response(429, $html);
	exit();
}

=head2 display_robots_txt_and_exit ($request_ref)

Return robots.txt page and exit.

robots.txt is dynamically generated based on lc, it's content depends on $request_ref:
- if $request_ref->{deny_all_robots_txt} is 1: a robots.txt where we deny all traffic
  combinations.
- otherwise: the standard robots.txt. We disallow indexing of most facet pages, the
  exceptions can be found in ProductOpener::Config::index_tag_types

=cut

sub display_robots_txt_and_exit ($request_ref) {
	my $template_data_ref = {facets => []};
	my $vars = {deny_access => $request_ref->{deny_all_robots_txt}, disallow_paths_localized => []};
	my %disallow_paths_localized_set = ();

	foreach my $type (sort keys %tag_type_singular) {
		# Get facet name for both english and the request language
		foreach my $l ('en', $request_ref->{lc}) {
			my $tag_value_singular = $tag_type_singular{$type}{$l};
			my $tag_value_plural = $tag_type_plural{$type}{$l};
			if (
					(defined $tag_value_singular)
				and (length($tag_value_singular) != 0)
				and not(exists($disallow_paths_localized_set{$tag_value_singular}))
				# check that it's not one of the exception
				# we don't perform this check below for list of tags pages as all list of
				# tags pages are not indexable
				and not(exists($index_tag_types_set{$type}))
				)
			{
				$disallow_paths_localized_set{$tag_value_singular} = undef;
				push(@{$vars->{disallow_paths_localized}}, $tag_value_singular);
			}
			if (
					(defined $tag_value_plural)
				and (length($tag_value_plural) != 0)
				# environmental_score has the same value for singular and plural, and products should not be disabled
				and ($type !~ /^environmental_score|products$/)
				and not(exists($disallow_paths_localized_set{$tag_value_plural}))
				)
			{
				$disallow_paths_localized_set{$tag_value_plural} = undef;
				push(@{$vars->{disallow_paths_localized}}, $tag_value_plural);
			}
		}
	}

	my $text;
	$tt->process("web/pages/robots/robots.tt.txt", $vars, \$text);
	my $r = Apache2::RequestUtil->request();
	$r->content_type("text/plain");
	print $text;
	exit();
}

# Specific index for producer on the platform for producers
sub display_index_for_producer ($request_ref) {

	# Check if there are data quality issues or improvement opportunities

	my $template_data_ref = {facets => []};

	foreach my $tagtype ("data_quality_errors_producers", "data_quality_warnings_producers", "improvements") {

		my $count = count_products($request_ref, {$tagtype . "_tags" => {'$exists' => true, '$ne' => []}});

		if ($count > 0) {
			push @{$template_data_ref->{facets}},
				{
				url => "/facets/" . $tag_type_plural{$tagtype}{$lc},
				number_of_products => lang("number_of_products_with_" . $tagtype),
				count => $count,
				};
		}
	}

	# Count the products with a Nutri-Score computed
	my $count = count_products($request_ref, {misc_tags => "en:nutriscore-computed"});
	if ($count > 0) {
		push @{$template_data_ref->{facets}},
			{
			url => "/misc?filter=nutriscore",
			number_of_products => lang("discover_the_evolution_of_the_nutriscore_grades_of_your_products"),
			count => $count,
			};
	}
	else {
		$template_data_ref->{add_products_to_discover_the_evolution_of_their_nutriscore_grades} = 1;
	}

	# Display a message if some product updates have not been published yet
	# Updates can also be on obsolete products

	$template_data_ref->{count_to_be_exported} = count_products({}, {states_tags => "en:to-be-exported"});
	$template_data_ref->{count_obsolete_to_be_exported} = count_products({}, {states_tags => "en:to-be-exported"}, 1);

	my $html;

	process_template('web/common/includes/producers_platform_front_page.tt.html',
		$template_data_ref, \$html, $request_ref)
		|| return "template error: " . $tt->error();

	return $html;
}

sub display_text ($request_ref) {

	my $textid = $request_ref->{text};

	if (
		$textid =~ m{
        	^
        	(?:
            	open-(?:food|beauty|pet-food|products)-facts-mobile-app
            	|
            	application-mobile-open-(?:food|beauty|pet-food|products)-facts
        	)
        	$
    	}x
		)
	{
		# we want the mobile app landing page to be included in a <div class="row">
		# so we display it under the `banner` page format, which is the page format
		# used on product pages, with a colored banner on top
		$request_ref->{page_format} = "banner";
	}

	my $text_lc = $request_ref->{lc};

	# if a page does not exist in the local language, use the English version
	# e.g. Index, Discover, Contribute pages.
	if ((not defined $texts{$textid}{$text_lc}) and (defined $texts{$textid}{en})) {
		$text_lc = 'en';
	}

	my $file = "$BASE_DIRS{LANG}/$text_lc/texts/" . $texts{$textid}{$text_lc};
	# Check if we have a flavor specific version
	if (-e "$BASE_DIRS{LANG}/$flavor/$text_lc/texts/" . $texts{$textid}{$text_lc}) {
		$file = "$BASE_DIRS{LANG}/$flavor/$text_lc/texts/" . $texts{$textid}{$text_lc};
	}

	display_text_content($request_ref, $textid, $text_lc, $file);
	return;
}

sub display_stats ($request_ref) {
	my $textid = $request_ref->{text};
	my $stats_dir = "$BASE_DIRS{PUBLIC_DATA}/products_stats/" . $request_ref->{lc};
	my $file = "$stats_dir/products_stats_$request_ref->{cc}.html";
	display_text_content($request_ref, $textid, $request_ref->{lc}, $file);
	return;
}

sub display_text_content ($request_ref, $textid, $text_lc, $file) {

	$request_ref->{page_type} = "text";

	open(my $IN, "<:encoding(UTF-8)", $file);
	my $html = join('', (<$IN>));
	close($IN);

	my $country_name = display_taxonomy_tag($lc, "countries", $request_ref->{country});

	$html =~ s/<cc>/$request_ref->{cc}/g;
	$html =~ s/<country_name>/$country_name/g;

	my $title = undef;

	if ($textid eq 'index') {
		$html =~ s/<\/h1>/ - $country_name<\/h1>/;
	}

	# Add org name to index title on producers platform

	if ($textid eq 'index-pro') {
		if (defined $Owner_id) {
			my $owner_user_or_org = $Owner_id;
			if (defined $Org_id) {
				if ((defined $Org{name}) and ($Org{name} ne "")) {
					$owner_user_or_org = $Org{name};
				}
				else {
					$owner_user_or_org = $Org_id;
				}
			}
			$html =~ s/<\/h1>/ - $owner_user_or_org<\/h1>/;
		}
	}

	if (get_oidc_implementation_level() >= 3) {
		# Use the Keycloak login link once we have migrated the Login user interface
		#11867: Should be full URL
		my $login_link = 'href="/cgi/oidc_signin.pl?return_url='
			. uri_escape($request_ref->{formatted_subdomain} . '/' . $request_ref->{original_query_string}) . '"';
		$html =~ s/href="\/cgi\/user.pl"/$login_link/g;
	}

	$log->debug("displaying text from file",
		{cc => $request_ref->{cc}, lc => $lc, textid => $textid, text_lc => $text_lc, file => $file})
		if $log->is_debug();

	# if page number is higher than 1, then keep only the h1 header
	# e.g. index page
	if ((defined $request_ref->{page}) and ($request_ref->{page} > 1)) {
		$html =~ s/<\/h1>.*//is;
		$html .= '</h1>';
	}

	my $replace_file = sub ($fileid) {
		($fileid =~ /\.\./) and return '';
		$fileid =~ s/^texts\///;
		my $text_dir = "$BASE_DIRS{LANG}/$lc/texts/";
		if ($fileid =~ /products_stats_/) {
			# special location as this is generated
			$text_dir = "$BASE_DIRS{PUBLIC_DATA}/products_stats/$lc/";
		}
		my $file = "$text_dir/$fileid";
		my $html = '';
		if (-e $file) {
			open(my $IN, "<:encoding(UTF-8)", "$file");
			$html .= join('', (<$IN>));
			close($IN);
		}
		else {
			$html .= "<!-- file $file not found -->";
		}
		return $html;
	};

	if ($file =~ /\/index-pro/) {
		# On the producers platform, display products only if the owner is logged in
		# and has an associated org or is a moderator

		#11867: Show request to join button if user is logged in but not in an org
		if ((defined $Owner_id) and (($Owner_id =~ /^org-/) or ($User{moderator}) or $User{pro_moderator})) {
			$html .= display_index_for_producer($request_ref);
			$html .= search_and_display_products($request_ref, {}, "last_modified_t", undef, undef);
		}
	}
	elsif ($file =~ /\/index/) {
		# Display all products
		$html .= search_and_display_products($request_ref, {}, undef, undef, undef);
	}

	# Replace included texts
	$html =~ s/\[\[(.*?)\]\]/$replace_file->($1)/eg;

	while ($html =~ /<scripts>(.*?)<\/scripts>/s) {
		$html = $` . $';
		$request_ref->{scripts} .= $1;
	}

	while ($html =~ /<initjs>(.*?)<\/initjs>/s) {
		$html = $` . $';
		$request_ref->{initjs} .= $1;
	}

	# wikipedia style links [url text]
	$html =~ s/\[(http\S*?) ([^\]]+)\]/<a href="$1">$2<\/a>/g;

	# Remove the title from the content to put it in the title field
	if ($html =~ /<h1>(.*?)<\/h1>/) {
		$title = $1;
		$html = $` . $';
	}

	# The index page may not have a h1 title (e.g. on Open Food Facts),
	# in that case we still need a title for the <title> tag in the HTML head
	if (($textid eq 'index') and (not defined $title)) {
		$request_ref->{head_title} = $options{site_name} . ' - ' . $country_name;
	}

	# Generate a table of content

	if ($html =~ /<toc>/) {

		my $toc = '';
		my $text = $html;
		my $new_text = '';

		my $current_root_level = -1;
		my $current_level = -1;
		my $nb_headers = 0;

		while ($text
			=~ /^(?<before>.*?)<h(?<level>\d)(?<h_attributes>[^<]*)>(?<header>.*?)<\/h(?<end_level>\d)>(?<after>.*)$/si)
		{
			my $before = $+{before};
			my $level = $+{level};
			my $h_attributes = $+{h_attributes};
			my $header = $+{header};
			my $after = $+{after};

			$text = $after;
			$new_text .= $before;
			my $match = "<h$level$h_attributes>$header</h$level>";

			# Skip h1
			if ($level == 1) {
				$new_text .= $match;
				next;
			}

			$nb_headers++;

			my $header_id = $header;
			# Remove tags
			$header_id =~ s/<(([^>]|\n)*)>//g;
			$header_id = get_string_id_for_lang("no_language", $header_id);
			$header_id =~ s/-/_/g;

			my $header_id_html = " id=\"$header_id\"";

			if ($h_attributes =~ /id="([^<]+)"/) {
				$header_id = $1;
				$header_id_html = '';
			}

			$new_text .= "<h$level${header_id_html}${h_attributes}>$header</h$level>";

			if ($current_root_level == -1) {
				$current_root_level = $level;
				$current_level = $level;
			}

			for (my $i = $current_level; $i < $level; $i++) {
				$toc .= "<ul>\n";
			}

			for (my $i = $level; $i < $current_level; $i++) {
				$toc .= "</ul>\n";
			}

			for (; $current_level < $current_root_level; $current_root_level--) {
				$toc = "<ul>\n" . $toc;
			}

			$current_level = $level;

			$header =~ s/<br>//sig;

			$toc .= "<li><a href=\"#$header_id\">$header</a></li>\n";
		}

		for (my $i = $current_root_level; $i < $current_level; $i++) {
			$toc .= "</ul>\n";
		}

		$new_text .= $text;

		$new_text =~ s/<toc>/<ul>$toc<\/ul>/;

		$html = $new_text;

	}

	if ($html =~ /<styles>(.*)<\/styles>/s) {
		$html = $` . $';
		$request_ref->{styles} .= $1;
	}

	if ($html =~ /<header>(.*)<\/header>/s) {
		$html = $` . $';
		$request_ref->{header} .= $1;
	}

	if ((defined $request_ref->{page}) and ($request_ref->{page} > 1)) {
		$request_ref->{title}
			= ($title // '') . ' – ' . sprintf(lang("page_x"), $request_ref->{page});
	}
	else {
		$request_ref->{title} = $title;
	}

	$request_ref->{content_ref} = \$html;
	if ($textid ne 'index') {
		$request_ref->{canon_url} = "/$textid";
		# text ids are recognized on all language subdomains, and redirected to the translated route
		# (the home page of the pro platform needs to stay on / to have its product list)
		$request_ref->{language_neutral_link} = "/$textid" unless $textid eq 'index-pro';
	}

	display_page($request_ref);
	exit();
}

sub display_mission ($request_ref) {

	my $missionid = $request_ref->{missionid};

	my $html = '';
	if (
		open(
			my $IN, "<:encoding(UTF-8)", "$BASE_DIRS{PUBLIC_DATA}/missions/" . $request_ref->{lc} . "/$missionid.html"
		)
		)
	{
		$html = join('', (<$IN>));
		close($IN);
	}

	$request_ref->{content_ref} = \$html;
	$request_ref->{canon_url} = "/facets" . canonicalize_tag_link("missions", $missionid);

	display_page($request_ref);
	exit();
}

sub generate_query_cache_key ($name, $context_ref, $request_ref) {
	# Generates a cache key taking the obsolete parameter into account
	if (scalar request_param($request_ref, "obsolete")) {
		$name .= '_obsolete';
	}
	# Change the version number if we change the cached results format
	$name .= '_version20240522';
	return generate_cache_key($name, $context_ref);
}

sub query_list_of_tags ($request_ref, $query_ref) {

	add_params_and_filters_to_query($request_ref, $query_ref);

	my $groupby_tagtype = $request_ref->{groupby_tagtype};

	my $page = $request_ref->{page};
	# Flag that indicates whether we cache MongoDB results in Memcached
	# Caching is disabled for crawling bots, as they tend to explore
	# all pages (and make caching inefficient)
	my $cache_results_flag = scalar(not $request_ref->{is_crawl_bot});

	# Add a meta robot noindex for pages related to users
	if (    (defined $groupby_tagtype)
		and ($groupby_tagtype =~ /^(users|correctors|editors|informers|correctors|photographers|checkers)$/))
	{

		$request_ref->{header} .= '<meta name="robots" content="noindex">' . "\n";
	}

	# support for returning json / xml results

	$request_ref->{structured_response} = {tags => [],};

	$log->debug("MongoDB query built", {query => $query_ref}) if $log->is_debug();

	# define limit and skip values
	my $limit;

	#If ?stats=1 or ?filter=  then do not limit results size
	if (   (defined single_param("stats"))
		or (defined single_param("filter"))
		or (defined single_param("status"))
		or (defined single_param("translate")))
	{
		$limit = 999999999999;
	}
	elsif (defined $request_ref->{page_size}) {
		$limit = $request_ref->{page_size};
		if ($limit > $options{max_tags_page_size}) {
			$limit = $options{max_tags_page_size};
		}
	}
	else {
		$limit = $options{default_tags_page_size};
	}

	$request_ref->{page_size} = $limit;

	my $skip = 0;
	if (defined $page) {
		$skip = ($page - 1) * $limit;
	}
	elsif (defined $request_ref->{page}) {
		$page = $request_ref->{page};
		$skip = ($page - 1) * $limit;
	}
	else {
		$page = 1;
	}

	# by default sort tags by descending product count
	my $default_sort_by = "count";

	# except for scores where we sort alphabetically (A to E, and 1 to 4)
	if (($groupby_tagtype =~ /^nutriscore|nutrition_grades|environmental_score|nova_groups/)) {
		$default_sort_by = "tag";
	}

	# allow sorting by tagname
	my $sort_by = request_param($request_ref, "sort_by") // $default_sort_by;
	my %sort = ();

	# We need a tie hash so that the keys are ordered by insertion order when passed to MongoDB
	tie(%sort, 'Tie::IxHash');
	my $sort_ref = \%sort;

	if ($sort_by eq "tag") {
		$sort_ref->{"_id"} = 1;
	}
	else {
		$sort_ref->{"count"} = -1;
		$sort_ref->{"_id"} = 1;
	}

	# groupby_tagtype
	my $group_field_name = $groupby_tagtype . "_tags";
	my @unwind_req = ({"\$unwind" => ("\$" . $group_field_name)},);
	# specific case
	if ($groupby_tagtype eq 'users') {
		$group_field_name = "creator";
		@unwind_req = ();
	}

	my $aggregate_count_parameters = [
		{"\$match" => $query_ref},
		@unwind_req,
		{"\$group" => {"_id" => ("\$" . $group_field_name)}},
		{"\$count" => ($group_field_name)}
	];

	my $aggregate_parameters = [
		{"\$match" => $query_ref},
		@unwind_req,
		{"\$group" => {"_id" => ("\$" . $group_field_name), "count" => {"\$sum" => 1}}},
		{"\$sort" => $sort_ref},
		{"\$skip" => $skip},
		{"\$limit" => $limit}
	];

	#get cache results for aggregate query
	my $key = generate_query_cache_key("aggregate", $aggregate_parameters, $request_ref);
	$log->debug("MongoDB query key", {key => $key}) if $log->is_debug();

	$request_ref->{data_debug} = init_data_debug();
	my $results = get_cache_results($key, \$request_ref->{data_debug});

	if ((not defined $results) or (ref($results) ne "ARRAY") or (not defined $results->[0])) {
		$results = undef;
		# do not use off-query if we are on the producers platform
		if (can_use_off_query(\$request_ref->{data_debug})) {
			set_request_stats_time_start($request_ref->{stats}, "off_query_aggregate_tags_query");
			$results = execute_aggregate_tags_query($aggregate_parameters);
			set_request_stats_time_end($request_ref->{stats}, "off_query_aggregate_tags_query");
		}

		if (not defined $results) {
			set_request_stats_time_start($request_ref->{stats}, "mongodb_aggregate_query");
			eval {
				$log->debug("Executing MongoDB aggregate query on products collection",
					{query => $aggregate_parameters})
					if $log->is_debug();
				$results = execute_query(
					sub {
						return get_products_collection(get_products_collection_request_parameters($request_ref))
							->aggregate($aggregate_parameters, {allowDiskUse => 1});
					}
				);
				# the return value of aggregate has changed from version 0.702
				# and v1.4.5 of the perl MongoDB module
				$results = [$results->all] if defined $results;
			};
			set_request_stats_time_end($request_ref->{stats}, "mongodb_aggregate_query");
			my $err = $@;
			if ($err) {
				$log->warn("MongoDB error", {error => $err}) if $log->is_warn();
			}
			else {
				$log->debug("MongoDB query ok", {error => $err}) if $log->is_debug();
			}

			$log->debug("MongoDB query done", {error => $err}) if $log->is_debug();
		}

		$log->trace("aggregate query done") if $log->is_trace();

		if (defined $results) {
			if (defined $results->[0] and $cache_results_flag) {
				set_cache_results($key, $results, \$request_ref->{data_debug});
			}
		}
		else {
			$log->debug("No results for aggregate MongoDB query key", {key => $key}) if $log->is_debug();
		}
	}

	# If it is the first page and the number of results we got is inferior to the limit
	# we do not need to count the results

	my $number_of_results;

	if (defined $results) {
		$number_of_results = scalar @{$results};
		$log->debug("MongoDB query results count", {number_of_results => $number_of_results}) if $log->is_debug();
	}

	if (($skip == 0) and (defined $number_of_results) and ($number_of_results < $limit)) {
		$request_ref->{structured_response}{count} = $number_of_results;
		$log->debug("Directly setting structured_response count", {number_of_results => $number_of_results})
			if $log->is_debug();
	}
	else {

		#get total count for aggregate (without limit) and put result in cache
		my $key_count = generate_query_cache_key("aggregate_count", $aggregate_count_parameters, $request_ref);
		$log->debug("MongoDB aggregate count query key", {key => $key_count}) if $log->is_debug();
		my $results_count = get_cache_results($key_count, \$request_ref->{data_debug});

		if (not defined $results_count) {

			my $count_results;
			# do not use off-query if we are on the producers platform
			if (can_use_off_query(\$request_ref->{data_debug})) {
				set_request_stats_time_start($request_ref->{stats}, "off_query_aggregate_tags_query");
				$count_results = execute_aggregate_tags_query($aggregate_count_parameters);
				set_request_stats_time_end($request_ref->{stats}, "off_query_aggregate_tags_query");
			}

			if (not defined $count_results) {
				set_request_stats_time_start($request_ref->{stats}, "mongodb_aggregate_count");
				eval {
					$log->debug("Executing MongoDB aggregate count query on products collection",
						{query => $aggregate_count_parameters})
						if $log->is_debug();
					$count_results = execute_query(
						sub {
							return get_products_collection(get_products_collection_request_parameters($request_ref))
								->aggregate($aggregate_count_parameters, {allowDiskUse => 1});
						}
					);
					$count_results = [$count_results->all]->[0] if defined $count_results;
				};
				set_request_stats_time_end($request_ref->{stats}, "mongodb_aggregate_count");
			}

			if (defined $count_results) {
				$request_ref->{structured_response}{count} = $count_results->{$group_field_name};

				if ($cache_results_flag) {
					set_cache_results(
						$key_count,
						$request_ref->{structured_response}{count},
						\$request_ref->{data_debug}
					);
					$log->debug(
						"Set cached aggregate count for query key",
						{
							key => $key_count,
							results_count => $request_ref->{structured_response}{count},
							count_results => $count_results
						}
					) if $log->is_debug();
				}
			}
		}
		else {
			$request_ref->{structured_response}{count} = $results_count;
			$log->debug("Got cached aggregate count for query key",
				{key => $key_count, results_count => $results_count})
				if $log->is_debug();
		}
	}

	return ($results, $sort_by);
}

sub display_list_of_tags ($request_ref, $query_ref) {

	my ($results, $sort_by) = query_list_of_tags($request_ref, $query_ref);
	my $request_lc = $request_ref->{lc};

	# Column that will be sorted by using JS
	my $sort_order = '[[ 1, "desc" ]]';
	if ($sort_by eq "tag") {
		$sort_order = '[[ 0, "asc" ]]';
	}

	my $html = '';
	my $html_pages = '';

	my $countries_map_links = {};
	my $countries_map_names = {};
	my $countries_map_data = {};

	if ((not defined $results) or (ref($results) ne "ARRAY") or (not defined $results->[0])) {

		$log->debug("results for aggregate MongoDB query key", {"results" => $results}) if $log->is_debug();
		$html .= "<p>" . lang("no_products") . "</p>";
		$request_ref->{structured_response}{count} = 0;
	}
	else {

		my @tags = @{$results};
		my $tagtype = $request_ref->{groupby_tagtype};

		if (not defined $request_ref->{structured_response}{count}) {
			$request_ref->{structured_response}{count} = ($#tags + 1);
		}

		my $tagtype_p = lang_in_other_lc($request_lc, $tagtype . "_p");

		$request_ref->{title} = sprintf(lang_in_other_lc($request_lc, "list_of_x"), $tagtype_p);

		my $text_for_tagtype_file
			= "$BASE_DIRS{LANG}/$request_lc/texts/" . get_string_id_for_lang("no_language", $tagtype_p) . ".list.html";

		if (-e $text_for_tagtype_file) {
			open(my $IN, q{<}, $text_for_tagtype_file);
			$html .= join("\n", (<$IN>));
			close $IN;
		}

		foreach (my $line = 1; (defined $Lang{$tagtype . "_facet_description_" . $line}); $line++) {
			$html .= "<p>" . lang_in_other_lc($request_lc, $tagtype . "_facet_description_" . $line) . "</p>";
		}

		$html
			.= "<p>"
			. $request_ref->{structured_response}{count} . " "
			. $tagtype_p
			. separator_before_colon($lc) . ":</p>";

		my $th_nutriments = '';

		my $categories_stats_ref = $categories_stats_per_country{$request_ref->{cc}};
		my @cols = ();

		if ($tagtype eq 'categories') {
			if (defined $request_ref->{stats_nid}) {
				push @cols, '100g', 'std', 'min', '10', '50', '90', 'max';
				foreach my $col (@cols) {
					$th_nutriments .= "<th>" . lang("nutrition_data_per_$col") . "</th>";
				}
			}
			else {
				$th_nutriments .= "<th>*</th>";
			}
		}
		elsif (defined $taxonomy_fields{$tagtype}) {
			$th_nutriments .= "<th>*</th>";
		}

		if ($tagtype eq 'additives') {
			$th_nutriments .= "<th>" . lang("risk_level") . "</th>";
		}

		$html
			.= "<div style=\"max-width:600px;\"><table id=\"tagstable\">\n<thead><tr><th>"
			. ucfirst(lang_in_other_lc($request_lc, $tagtype . "_s"))
			. "</th><th>"
			. ucfirst(lang_in_other_lc($request_lc, "products")) . "</th>"
			. $th_nutriments
			. "</tr></thead>\n<tbody>\n";

		# To get the root link, we remove the facet name from the current link
		$log->info("**************** current_link: " . $request_ref->{current_link});
		my $main_link = $request_ref->{current_link};
		$main_link =~ s/\/[^\/]+$//;    # Remove the last / and everything after it
		my $nofollow = '';
		if (defined $request_ref->{tagid}) {
			$nofollow = ' rel="nofollow"';
		}

		my %products = ();    # number of products by tag, used for histogram of nutrition grades colors

		$log->debug("going through all tags", {}) if $log->is_debug();

		my $i = 0;
		my $j = 0;

		my $path = $tag_type_plural{$tagtype}{$lc};

		if (not defined $tag_type_plural{$tagtype}{$lc}) {
			$log->error("no path defined for tagtype", {tagtype => $tagtype, lc => $lc}) if $log->is_error();
			die();
		}

		my %stats = (
			all_tags => 0,
			all_tags_products => 0,
			known_tags => 0,
			known_tags_products => 0,
			unknown_tags => 0,
			unknown_tags_products => 0,
		);

		my $missing_property = single_param("missing_property");
		if ((defined $missing_property) and ($missing_property !~ /:/)) {
			$missing_property .= ":en";
			$log->debug("missing_property defined", {missing_property => $missing_property});
		}

		# display_percent parameter: display the percentage of products for each tag
		# This is useful only for tags that have unique values like Nutri-Score and Environmental-Score
		my $display_percent = single_param("display_percent");
		foreach my $tagcount_ref (@tags) {
			my $count = $tagcount_ref->{count};
			$stats{all_tags}++;
			$stats{all_tags_products} += $count;
		}

		# For the Environmental-Score, we want to display A+ before A even though A+ is after A in alphabetical order
		# If the tagid "a" is followed by tagid "a-plus", invert them
		if (($tagtype eq 'ecoscore') or ($tagtype eq 'environmental_score') and (defined $tags[1])) {

			if (($tags[0]{_id} eq 'a') and ($tags[1]{_id} eq 'a-plus')) {
				my $tags_tmp = $tags[0];
				$tags[0] = $tags[1];
				$tags[1] = $tags_tmp;
			}
		}

		foreach my $tagcount_ref (@tags) {

			$i++;

			if (($i % 10000 == 0) and ($log->is_debug())) {
				$log->debug("going through all tags", {i => $i});
			}

			my $tagid = $tagcount_ref->{_id};
			my $count = $tagcount_ref->{count};

			# allow filtering tags with a search pattern
			if (defined single_param("filter")) {
				my $tag_ref = get_taxonomy_tag_and_link_for_lang($lc, $tagtype, $tagid);
				my $display = $tag_ref->{display};
				my $regexp = quotemeta(decode("utf8", URI::Escape::XS::decodeURIComponent(single_param("filter"))));
				next if ($display !~ /$regexp/i);
			}

			$products{$tagid} = $count;

			my $link;
			my $products = $count;
			if ($products == 0) {
				$products = "";
			}

			my $td_nutriments = '';

			# known tag?

			my $known = 0;

			if ($tagtype eq 'categories') {

				if (defined $request_ref->{stats_nid}) {
					my $nid = $request_ref->{stats_nid};
					# remove possible lang prefix (en: or zz:)
					$nid =~ s/^(en|zz)://;

					foreach my $col (@cols) {
						my $value
							= deep_get($categories_stats_ref, $tagid, 'values', $request_ref->{stats_nid}, $col) || "-";
						$td_nutriments .= "<td>" . $value . "</td>";
					}
				}
				else {
					if (exists_taxonomy_tag('categories', $tagid)) {
						$td_nutriments .= "<td></td>";
						$stats{known_tags}++;
						$stats{known_tags_products} += $count;
						$known = 1;
					}
					else {
						$td_nutriments .= "<td style=\"text-align:center\">*</td>";
						$stats{unknown_tags}++;
						$stats{unknown_tags_products} += $count;
					}
				}
			}
			# show a * next to fields that do not exist in the taxonomy
			elsif (defined $taxonomy_fields{$tagtype}) {
				if (exists_taxonomy_tag($tagtype, $tagid)) {
					$td_nutriments .= "<td></td>";
					$stats{known_tags}++;
					$stats{known_tags_products} += $count;
					$known = 1;
					# ?missing_property=vegan
					# keep only known tags without a defined value for the property
					if ($missing_property) {
						next if (defined get_inherited_property($tagtype, $tagid, $missing_property));
					}
					if ((defined single_param("status")) and (single_param("status") eq "unknown")) {
						next;
					}
				}
				else {
					$td_nutriments .= "<td style=\"text-align:center\">*</td>";
					$stats{unknown_tags}++;
					$stats{unknown_tags_products} += $count;

					# ?missing_property=vegan
					# keep only known tags
					next if ($missing_property);
					if ((defined single_param("status")) and (single_param("status") eq "known")) {
						next;
					}
				}
			}

			$j++;

			# allow limiting the number of results returned
			if ((defined single_param("limit")) and ($j >= single_param("limit"))) {
				last;
			}

			# do not compute the tag display if we just need stats
			next if ((defined single_param("stats")) and (single_param("stats")));

			my $info = '';
			my $css_class = '';

			# For taxonomy tags
			my $tag_ref;

			if (defined $taxonomy_fields{$tagtype}) {
				$tag_ref = get_taxonomy_tag_and_link_for_lang($lc, $tagtype, $tagid);
				$link = "/$path/" . $tag_ref->{tagurl};
				$css_class = $tag_ref->{css_class};
			}
			else {
				$link = canonicalize_tag_link($tagtype, $tagid);

				if (
					not(   ($tagtype eq 'photographers')
						or ($tagtype eq 'editors')
						or ($tagtype eq 'informers')
						or ($tagtype eq 'correctors')
						or ($tagtype eq 'checkers'))
					)
				{
					$css_class = "tag";    # not sure if it's needed
				}
			}

			my $extra_td = '';

			my $icid = $tagid;
			my $canon_tagid = $tagid;
			$icid =~ s/^(.*)://;    # additives

			if ($tagtype eq 'additives') {

				if (    (defined $properties{$tagtype})
					and (defined $properties{$tagtype}{$canon_tagid})
					and (defined $properties{$tagtype}{$canon_tagid}{"efsa_evaluation_overexposure_risk:en"}))
				{

					my $tagtype_field = "additives_efsa_evaluation_overexposure_risk";
					my $valueid = $properties{$tagtype}{$canon_tagid}{"efsa_evaluation_overexposure_risk:en"};
					$valueid =~ s/^en://;
					my $alt = $Lang{$tagtype_field . "_icon_alt_" . $valueid}{$lc};
					$extra_td
						= '<td class="additives_efsa_evaluation_overexposure_risk_' . $valueid . '">' . $alt . '</td>';
				}
				else {
					$extra_td = '<td></td>';
				}
			}

			my $tag_link = $main_link . $link;

			$html .= "<tr>";

			my $display = '';
			# For Environmental-Score, we add a data-sort attribute to sort the A+ grade before the A grade in Datatables.js
			my $data_sort;

			my @sameAs = ();
			if (($tagtype eq 'nutrition_grades') or ($tagtype eq 'nutriscore')) {
				my $grade;
				if ($tagid =~ /^[abcde]$/) {
					$grade = uc($tagid);
				}
				elsif ($tagid eq "not-applicable") {
					$grade = lang("not_applicable");
				}
				else {
					$grade = lang("unknown");
				}
				$display
					= "<img src=\"/images/attributes/dist/nutriscore-$tagid.svg\" alt=\"Nutri-Score "
					. $grade
					. "\" title=\"Nutri-Score "
					. $grade
					. "\" style=\"max-height:80px;\"> "
					. $grade;
			}
			elsif (($tagtype eq 'ecoscore') or ($tagtype eq 'environmental_score')) {
				my $grade;

				if ($tagid eq "a-plus") {
					$grade = "A+";
					$data_sort = "A+";
				}
				elsif ($tagid =~ /^[abcdef]$/) {
					$grade = " " . uc($tagid);
					$data_sort = "X-" . $grade;
				}
				elsif ($tagid eq "not-applicable") {
					$grade = lang("not_applicable");
					$data_sort = "Z";
				}
				else {
					$grade = lang("unknown");
					$data_sort = "Y";
				}

				$display
					= "<img src=\"/images/attributes/dist/green-score-$tagid.svg\" alt=\"Green-Score "
					. $grade
					. "\" title=\"Green-Score "
					. $grade
					. "\" style=\"max-height:80px;\"> "
					. $grade;
			}
			elsif ($tagtype eq 'nova_groups') {
				if ($tagid =~ /^en:(1|2|3|4)/) {
					my $group = $1;
					$display = display_taxonomy_tag($lc, $tagtype, $tagid);
				}
				else {
					$display = lang("unknown");
				}
			}
			elsif (defined $taxonomy_fields{$tagtype}) {
				$display = $tag_ref->{display};
				if ((defined $properties{$tagtype}) and (defined $properties{$tagtype}{$tagid})) {
					foreach my $key (keys %weblink_templates) {
						next if not defined $properties{$tagtype}{$tagid}{$key};
						push @sameAs, sprintf($weblink_templates{$key}{href}, $properties{$tagtype}{$tagid}{$key});
					}
				}
			}
			else {
				$display = display_tag_name($tagtype, $tagid);
			}

			# Display the percent of products for each tag
			my $percent = '';
			if (($display_percent) and ($stats{all_tags})) {
				$percent = ' (' . sprintf("%2.2f", $products / $stats{all_tags_products} * 100) . '%)';
			}

			if (defined $data_sort) {
				$html .= "<td data-sort=\"$data_sort\">";
			}
			else {
				$html .= "<td>";
			}

			$css_class =~ s/^\s+|\s+$//g;
			$info .= ' class="' . $css_class . '"';
			$html .= "<a href=\"$tag_link\"$info$nofollow>" . $display . "</a>";
			$html
				.= "</td>\n<td style=\"text-align:right\"><a href=\"$tag_link\"$info$nofollow>${products}${percent}</a></td>"
				. $td_nutriments
				. $extra_td
				. "</tr>\n";

			my $tagentry = {
				id => $tagid,
				name => $display,
				url => $request_ref->{formatted_subdomain} . $tag_link,
				products => $products + 0,    # + 0 to make the value numeric
				known => $known,    # 1 if the ingredient exists in the taxonomy, 0 if not
			};

			if (($#sameAs >= 0)) {
				$tagentry->{sameAs} = \@sameAs;
			}

			if (defined $tags_images{$lc}{$tagtype}{get_string_id_for_lang("no_language", $icid)}) {
				my $img = $tags_images{$lc}{$tagtype}{get_string_id_for_lang("no_language", $icid)};
				$tagentry->{image} = $static_subdomain . "/images/lang/$lc/$tagtype/$img";
			}

			push @{$request_ref->{structured_response}{tags}}, $tagentry;

			# Maps for countries (and origins)

			if (($tagtype eq 'countries') or ($tagtype eq 'origins') or ($tagtype eq 'manufacturing_places')) {
				my $region = $tagid;

				if (($tagtype eq 'origins') or ($tagtype eq 'manufacturing_places')) {
					# try to find a matching country
					$region =~ s/.*://;
					$region = canonicalize_taxonomy_tag($lc, 'countries', $region);
					$display = display_taxonomy_tag($lc, $tagtype, $tagid);

				}

				if (exists($country_codes_reverse{$region})) {
					$region = uc($country_codes_reverse{$region});
					if ($region eq 'UK') {
						$region = 'GB';
					}

					# In case there are multiple country names and thus links that map to the region
					# only keep the first one, which has the biggest count (and is likely to be the correct name)
					if (not defined $countries_map_links->{$region}) {
						$countries_map_links->{$region} = $tag_link;
						my $name = $display;
						$name =~ s/<(.*?)>//g;
						$countries_map_names->{$region} = $name;
					}

					if (not defined $countries_map_data->{$region}) {
						$countries_map_data->{$region} = $products;
					}
					else {
						$countries_map_data->{$region} = $countries_map_data->{$region} + $products;
					}
				}
			}
		}

		$html .= "</tbody></table></div>";
		# if there are more lines than the limit, add pagination. Except for ?stats=1 and ?filter display
		$log->debug("PAGINATION: BEFORE\n");
		if (    $request_ref->{structured_response}{count} >= $request_ref->{page_size}
			and not(defined single_param("stats"))
			and not(defined single_param("filter")))
		{
			$log->debug("PAGINATION: CALLING\n");
			$html .= "\n<hr>"
				. display_pagination(
				$request_ref,
				$request_ref->{structured_response}{count},
				$request_ref->{page_size},
				$request_ref->{page}
				);
		}

		if ((defined single_param("stats")) and (single_param("stats"))) {
			#TODO: HERE WE ARE DOING A LOT OF EXTRA WORK BY FIRST CREATING THE TABLE AND THEN DESTROYING IT
			$html =~ s/<table(.*)<\/table>//is;

			if ($stats{all_tags} > 0) {

				$html .= <<"HTML"
<table>
<tr>
<th>Type</th>
<th>Unique tags</th>
<th>Occurrences</th>
</tr>
HTML
					;
				foreach my $type ("known", "unknown", "all") {
					$html
						.= "<tr><td><a href=\"?status=$type\">"
						. $type
						. "</a></td>" . "<td>"
						. $stats{$type . "_tags"} . " ("
						. sprintf("%2.2f", $stats{$type . "_tags"} / $stats{"all_tags"} * 100)
						. "%)</td>" . "<td>"
						. $stats{$type . "_tags_products"} . " ("
						. sprintf("%2.2f", $stats{$type . "_tags_products"} / $stats{"all_tags_products"} * 100)
						. "%)</td>";

				}
				$html =~ s/\?status=all//;

				$html .= <<"HTML"
</table>
HTML
					;
			}

			foreach my $tagid (sort keys %stats) {
				my $tagentry = {
					id => $tagid,
					name => $tagid,
					url => "",
					products => $stats{$tagid} + 0,    # + 0 to make the value numeric
				};

				if ($tagid =~ /_tags_products$/) {
					$tagentry->{percent} = $stats{$tagid} / $stats{"all_tags_products"} * 100;
				}
				else {
					$tagentry->{percent} = $stats{$tagid} / $stats{"all_tags"} * 100;
				}

				push @{$request_ref->{structured_response}{tags}}, $tagentry;
			}
		}

		$log->debug("going through all tags - done", {}) if $log->is_debug();

		# Nutri-Score nutrition grades colors histogram / Environmental-Score / NOVA groups histogram

		if (   ($request_ref->{groupby_tagtype} eq 'nutrition_grades')
			or ($request_ref->{groupby_tagtype} eq 'nutriscore')
			or ($request_ref->{groupby_tagtype} eq 'ecoscore')
			or ($request_ref->{groupby_tagtype} eq 'environmental_score')
			or ($request_ref->{groupby_tagtype} eq 'nova_groups'))
		{

			my @categories;
			my $series_data;
			my $colors;

			my $y_title = lang("number_of_products");
			my $x_title = lang($request_ref->{groupby_tagtype} . "_p");

			if (   ($request_ref->{groupby_tagtype} eq 'nutrition_grades')
				or ($request_ref->{groupby_tagtype} eq 'nutriscore'))
			{
				@categories = ('A', 'B', 'C', 'D', 'E', lang("not_applicable"), lang("unknown"));
				$colors = "'#1E8F4E','#60AC0E','#EEAE0E','#FF6F1E','#DF1F1F','#a0a0a0','#a0a0a0'";
				$series_data = '';
				foreach my $nutrition_grade ('a', 'b', 'c', 'd', 'e', 'not-applicable', 'unknown') {
					$series_data .= (($products{$nutrition_grade} || 0) + 0) . ',';
				}
			}
			elsif (($request_ref->{groupby_tagtype} eq 'ecoscore')
				or ($request_ref->{groupby_tagtype} eq 'environmental_score'))
			{
				@categories = ('A+', 'A', 'B', 'C', 'D', 'E', 'F', lang("not_applicable"), lang("unknown"));
				$colors = "'#1E8F4E','#1E8F4E','#60AC0E','#EEAE0E','#FF6F1E','#DF1F1F','#DF1F1F','#a0a0a0','#a0a0a0'";
				$series_data = '';
				foreach
					my $environmental_score_grade ('a-plus', 'a', 'b', 'c', 'd', 'e', 'f', 'not-applicable', 'unknown')
				{
					$series_data .= (($products{$environmental_score_grade} || 0) + 0) . ',';
				}
			}
			elsif ($request_ref->{groupby_tagtype} eq 'nova_groups') {
				@categories = ('NOVA 1', 'NOVA 2', 'NOVA 3', 'NOVA 4', lang("unknown"));
				$colors = "'#00ff00','#ffff00','#ff6600','#ff0000','#a0a0a0'";
				$series_data = '';
				foreach my $nova_group (
					"en:1-unprocessed-or-minimally-processed-foods", "en:2-processed-culinary-ingredients",
					"en:3-processed-foods", "en:4-ultra-processed-food-and-drink-products",
					)
				{
					$series_data .= (($products{$nova_group} || 0) + 0) . ',';
				}
			}

			$series_data =~ s/,$//;

			my $sep = separator_before_colon($lc);

			# Highcharts parses HTML markup in text options, and the chart is embedded in an
			# inline <script>: encode every dynamic text value for both contexts.
			my $title_js = _encode_for_highcharts_text($request_ref->{title});
			my $subtitle_js
				= _encode_for_highcharts_text(
				($Lang{data_source}{$lc} // '') . $sep . ': ' . $request_ref->{formatted_subdomain});
			my $x_title_js = _encode_for_highcharts_text($x_title);
			my $y_title_js = _encode_for_highcharts_text($y_title);
			my $categories_js = join(',', map {_encode_for_highcharts_text($_)} @categories);

			my $js = <<JS
			chart = new Highcharts.Chart({
				chart: {
					renderTo: 'container',
					type: 'column',
				},
				legend: {
					enabled: false
				},
				title: {
					text: $title_js
				},
				subtitle: {
					text: $subtitle_js
				},
				xAxis: {
					title: {
						enabled: true,
						text: $x_title_js
					},
					categories: [
						$categories_js
					]
				},
				colors: [
					$colors
				],
				yAxis: {

					min:0,
					title: {
						text: $y_title_js
					}
				},

				plotOptions: {
		column: {
		   colorByPoint: true,
			groupPadding: 0,
			shadow: false,
					stacking: 'normal',
					dataLabels: {
						enabled: false,
						color: (Highcharts.theme && Highcharts.theme.dataLabelsColor) || 'white',
						style: {
							textShadow: '0 0 3px black, 0 0 3px black'
						}
					}
		}
				},
				series: [
					{
						name: $y_title_js,
						data: [$series_data]
					}
				]
			});
JS
				;
			$request_ref->{initjs} .= $js;

			$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/dist/highcharts.js"></script>
SCRIPTS
				;

			$html = <<HTML
<div id="container" style="height: 400px"></div>
<p>&nbsp;</p>
HTML
				. $html;

		}

		# countries map?
		if (keys %{$countries_map_data} > 0) {
			my $mapData = {
				data => $countries_map_data,
				links => $countries_map_links,
				names => $countries_map_names,
			};

			my $map_template_data_ref = {mapData => $mapData,};

			my $map_html = '';
			process_template('web/pages/countries_map/map_of_countries.tt.html',
				$map_template_data_ref, \$map_html, $request_ref)
				|| ($map_html .= 'template error: ' . $tt->error());
			$html = $map_html . $html;
		}

		#if ($tagtype eq 'categories') {
		#	$html .= "<p>La colonne * indique que la catégorie ne fait pas partie de la hiérarchie de la catégorie. S'il y a une *, la catégorie n'est pas dans la hiérarchie.</p>";
		#}

		my $tagstable_search = lang_in_other_lc($request_lc, "tagstable_search");
		my $tagstable_filtered = lang_in_other_lc($request_lc, "tagstable_filtered");

		my $extra_column_searchable = "";
		if (defined $taxonomy_fields{$tagtype}) {
			$extra_column_searchable .= ', {"searchable": false}';
		}

		# additive table has an extra column for risks
		if ($tagtype eq 'additives') {
			$extra_column_searchable .= ', {"searchable": false}';
		}

		$request_ref->{initjs} .= <<JS
let oTable = \$('#tagstable').DataTable({
	language: {
		search: "$tagstable_search",
		info: "_TOTAL_ $tagtype_p",
		infoFiltered: " - $tagstable_filtered"
	},
	paging: false,
	order: $sort_order,
	columns: [
		null,
		{"searchable": false} $extra_column_searchable
	]
});
JS
			;

		$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/datatables.min.js"></script>
SCRIPTS
			;

		$request_ref->{header} .= <<HEADER
<link rel="stylesheet" href="$static_subdomain/js/datatables.min.css">
HEADER
			;

	}

	$log->debug("end", {}) if $log->is_debug();

	return $html;
}

sub display_list_of_tags_translate ($request_ref, $query_ref) {

	my ($results, $sort_by) = query_list_of_tags($request_ref, $query_ref);
	my $request_lc = $request_ref->{lc};
	my $tagtype = $request_ref->{groupby_tagtype};
	my $tagtype_p = lang_in_other_lc($request_lc, $tagtype . "_p");

	my $html = '';
	my $html_pages = '';

	my $template_data_ref_tags_translate = {};

	$template_data_ref_tags_translate->{results} = $results;
	$template_data_ref_tags_translate->{ref_results} = ref($results);
	$template_data_ref_tags_translate->{results_zero} = $results->[0];

	if ((not defined $results) or (ref($results) ne "ARRAY") or (not defined $results->[0])) {

		$log->debug("results for aggregate MongoDB query key", {"results" => $results}) if $log->is_debug();
		$request_ref->{structured_response}{count} = 0;

	}
	else {

		my @tags = @{$results};

		$request_ref->{structured_response}{count} = ($#tags + 1);

		$request_ref->{title} = sprintf(lang("list_of_x"), $tagtype_p);

		# Display the message in English until we have translated the translate_taxonomy_to message in many languages,
		# to avoid mixing local words with English words

		$template_data_ref_tags_translate->{tagtype_s} = ucfirst(lang_in_other_lc($request_lc, $tagtype . "_s"));
		$template_data_ref_tags_translate->{translate_taxonomy} = sprintf(
			lang_in_other_lc("en", "translate_taxonomy_to"),
			lang_in_other_lc("en", $tagtype . "_p"),
			$Languages{$lc}{en}
		);

		#var availableTags = [
		#      "ActionScript",
		#      "Scala",
		#      "Scheme"
		#    ];

		my $main_link = get_owner_pretty_path($Owner_id);
		my $nofollow = '';
		if (defined $request_ref->{tagid}) {
			local $log->context->{tagtype} = $request_ref->{tagtype};
			local $log->context->{tagid} = $request_ref->{tagid};

			$log->trace("determining main_link for the tag") if $log->is_trace();
			if (defined $taxonomy_fields{$request_ref->{tagtype}}) {
				$main_link
					.= "/facets" . canonicalize_taxonomy_tag_link($lc, $request_ref->{tagtype}, $request_ref->{tagid});
				$log->debug("main_link determined from the taxonomy tag", {main_link => $main_link})
					if $log->is_debug();
			}
			else {
				$main_link .= "/facets" . canonicalize_tag_link($request_ref->{tagtype}, $request_ref->{tagid});
				$log->debug("main_link determined from the canonical tag", {main_link => $main_link})
					if $log->is_debug();
			}
			$nofollow = ' rel="nofollow"';
		}

		my $users_translations_ref = {};

		load_users_translations_for_lc($users_translations_ref, $tagtype, $lc);

		my %products = ();    # number of products by tag, used for histogram of nutrition grades colors

		$log->debug("going through all tags") if $log->is_debug();

		my $i = 0;    # Number of tags
		my $j = 0;    # Number of tags displayed

		my $to_be_translated = 0;
		my $translated = 0;

		my $path = $tag_type_plural{$tagtype}{$lc};

		my @tagcounts;

		my $param_translate = single_param("translate");

		foreach my $tagcount_ref (@tags) {

			$i++;

			if (($i % 10000 == 0) and ($log->is_debug())) {
				$log->debug("going through all tags", {i => $i});
			}

			my $tagid = $tagcount_ref->{_id};
			my $count = $tagcount_ref->{count};

			$products{$tagid} = $count;

			my $link;
			my $products = $count;
			if ($products == 0) {
				$products = "";
			}

			my $info = '';
			my $css_class = '';

			my $tag_ref = get_taxonomy_tag_and_link_for_lang($lc, $tagtype, $tagid);

			$log->debug("display_list_of_tags_translate - tagf_ref", $tag_ref) if $log->is_debug();

			# Keep only known tags that do not have a translation in the current lc
			if (not $tag_ref->{known}) {
				$log->debug("display_list_of_tags_translate - entry $tagid is not known") if $log->is_debug();
				next;
			}

			if (
				(not($param_translate eq "all"))
				and (   (defined $tag_ref->{display_lc})
					and (($tag_ref->{display_lc} eq $lc) or ($tag_ref->{display_lc} ne "en")))
				)
			{

				$log->debug("display_list_of_tags_translate - entry $tagid already has a translation to $lc")
					if $log->is_debug();
				next;
			}

			my $new_translation = "";

			# Check to see if we already have a user translation
			if (defined $users_translations_ref->{$lc}{$tagid}) {

				$translated++;

				$log->debug("display_list_of_tags_translate - entry $tagid has existing user translation to $lc",
					$users_translations_ref->{$lc}{$tagid})
					if $log->is_debug();

				if ($param_translate eq "add") {
					# Add mode: show only entries without translations
					$log->debug("display_list_of_tags_translate - translate="
							. $param_translate
							. " - skip $tagid entry with existing user translation")
						if $log->is_debug();
					next;
				}
				# All, Edit or Review mode: show the new translation
				$new_translation
					= "<div>"
					. lang("current_translation") . " : "
					. $users_translations_ref->{$lc}{$tagid}{to} . " ("
					. $users_translations_ref->{$lc}{$tagid}{userid}
					. ")</div>";
			}
			else {
				$to_be_translated++;

				$log->debug("display_list_of_tags_translate - entry $tagid does not have user translation to $lc")
					if $log->is_debug();

				if ($param_translate eq "review") {
					# Review mode: show only entries with new translations
					$log->debug("display_list_of_tags_translate - translate="
							. $param_translate
							. " - skip $tagid entry without existing user translation")
						if $log->is_debug();
					next;
				}
			}

			$j++;

			$link = "/$path/" . $tag_ref->{tagurl};    # "en:yule-log"

			my $display = $tag_ref->{display};    # "en:Yule log"
			my $display_lc = $tag_ref->{display_lc};    # "en"

			# $synonyms_for keys don't have language codes, so we need to strip it off $display to get a valid lookup
			# E.g. 'yule-log' => ['Yule log','Christmas log cake']
			my $display_without_lc = $display =~ s/^..://r;    # strip lc off -> "Yule log"
			my $synonyms = "";
			my $lc_tagid = get_string_id_for_lang($display_lc, $display_without_lc);    # "yule-log"

			if (    (defined $synonyms_for{$tagtype}{$display_lc})
				and (defined $synonyms_for{$tagtype}{$display_lc}{$lc_tagid}))
			{
				$synonyms = join(", ", @{$synonyms_for{$tagtype}{$display_lc}{$lc_tagid}});
			}

			# Google Translate link

			# https://translate.google.com/#view=home&op=translate&sl=en&tl=de&text=
			my $escaped_synonyms = $synonyms;
			$escaped_synonyms =~ s/ /\%20/g;

			my $google_translate_link
				= "https://translate.google.com/#view=home&op=translate&sl=en&tl=$lc&text=$escaped_synonyms";

			push(
				@tagcounts,
				{
					link => $link,
					display => $display,
					nofollow => $nofollow,
					synonyms => $synonyms,
					j => $j,
					tagid => $tagid,
					google_translate_link => $google_translate_link,
					new_translation => $new_translation,
					products => $products
				}
			);

		}

		my $counts
			= ($#tags + 1) . " "
			. $tagtype_p . " ("
			. lang("translated")
			. " : $translated, "
			. lang("to_be_translated")
			. " : $to_be_translated)";

		$template_data_ref_tags_translate->{tagcounts} = \@tagcounts;
		$template_data_ref_tags_translate->{tagtype} = $tagtype;
		$template_data_ref_tags_translate->{counts} = $counts;

		$log->debug("going through all tags - done", {}) if $log->is_debug();

		my $tagstable_search = lang_in_other_lc($request_lc, "tagstable_search");
		my $tagstable_filtered = lang_in_other_lc($request_lc, "tagstable_filtered");

		$request_ref->{initjs} .= <<JS
let oTable = \$('#tagstable').DataTable({
	language: {
		search: "$tagstable_search",
		info: "_TOTAL_ $tagtype_p",
		infoFiltered: " - $tagstable_filtered"
	},
	paging: false,
	order: [[ 1, "desc" ]],
	columns: [
		null,
		{ "searchable": false },
		{ "searchable": false }
	]
});


var buttonId;

\$("button.save").click(function(event){

	event.stopPropagation();
	event.preventDefault();
	buttonId = this.id;
	console.log("buttonId " + buttonId);

	buttonIdArray = buttonId.split("_");
	console.log("Split in " + buttonIdArray[0] + " " + buttonIdArray[1])

	var tagtype = \$("#tagtype").val()
	var fromId = "from_" + buttonIdArray[1];
	var from = \$("#"+fromId).val();
	var toId = "to_" + buttonIdArray[1];
	var to = \$("#"+toId).val();
	var saveId = "save_" + buttonIdArray[1];
	console.log("tagtype = " + tagtype);
	console.log("from = " + from);
	console.log("to = " + to);

	\$("#"+saveId).hide();

var jqxhr = \$.post( "/cgi/translate_taxonomy.pl", { tagtype: tagtype, from: from, to: to },
	function(data) {
  \$("#"+toId+"_div").html(to);
  \$("#"+saveId+"_div").html("Saved");

})
  .fail(function() {
    \$("#"+saveId).show();
  });

});

JS
			;

		$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/datatables.min.js"></script>
SCRIPTS
			;

		$request_ref->{header} .= <<HEADER
<link rel="stylesheet" href="$static_subdomain/js/datatables.min.css">
HEADER
			;

	}

	$log->debug("end", {}) if $log->is_debug();

	process_template(
		'web/common/includes/display_list_of_tags_translate.tt.html',
		$template_data_ref_tags_translate,
		\$html, $request_ref
	) || return "template error: " . $tt->error();

	return $html;
}

sub display_points_ranking ($tagtype, $tagid, $request_ref) {

	local $log->context->{tagtype} = $tagtype;
	local $log->context->{tagid} = $tagid;

	$log->debug("displaying points ranking") if $log->is_debug();

	my $ranktype = "users";
	if ($tagtype eq "users") {
		$ranktype = "countries";
	}

	my $html = "";

	my $points_ref;
	my $ambassadors_points_ref;

	if ($tagtype eq 'users') {
		$points_ref = retrieve("$BASE_DIRS{PRIVATE_DATA}/index/users_points.sto");
		$ambassadors_points_ref = retrieve("$BASE_DIRS{PRIVATE_DATA}/index/ambassadors_users_points.sto");
	}
	else {
		$points_ref = retrieve("$BASE_DIRS{PRIVATE_DATA}/index/countries_points.sto");
		$ambassadors_points_ref = retrieve("$BASE_DIRS{PRIVATE_DATA}/index/ambassadors_countries_points.sto");
	}

	$html .= "\n\n<table id=\"${tagtype}table\">\n";

	$html
		.= "<tr><th>"
		. ucfirst(lang($ranktype . "_p"))
		. "</th><th>Explorer rank</th><th>Explorer points</th><th>Ambassador rank</th><th>Ambassador points</th></tr>\n";

	my %ambassadors_ranks = ();

	my $i = 1;
	my $j = 1;
	my $current = -1;
	foreach my $key (
		sort {$ambassadors_points_ref->{$tagid}{$b} <=> $ambassadors_points_ref->{$tagid}{$a}}
		keys %{$ambassadors_points_ref->{$tagid}}
		)
	{
		# ex-aequo: keep track of current high score
		if ($ambassadors_points_ref->{$tagid}{$key} != $current) {
			$j = $i;
			$current = $ambassadors_points_ref->{$tagid}{$key};
		}
		$ambassadors_ranks{$key} = $j;
		$i++;
	}

	my $n_ambassadors = --$i;

	$i = 1;
	$j = 1;
	$current = -1;

	foreach my $key (sort {$points_ref->{$tagid}{$b} <=> $points_ref->{$tagid}{$a}} keys %{$points_ref->{$tagid}}) {
		# ex-aequo: keep track of current high score
		if ($points_ref->{$tagid}{$key} != $current) {
			$j = $i;
			$current = $points_ref->{$tagid}{$key};
		}
		my $rank = $j;
		$i++;

		my $display_key = $key;
		my $link = '/facets' . canonicalize_taxonomy_tag_link($lc, $ranktype, $key) . "/points";

		if ($ranktype eq "countries") {
			$display_key = display_taxonomy_tag($lc, "countries", $key);
			$link = format_subdomain($country_codes_reverse{$key}) . "/points";
		}

		$html
			.= "<tr><td><a href=\"$link\">$display_key</a></td><td>$rank</td><td>"
			. ($points_ref->{$tagid}{$key} // '')
			. "</td><td>"
			. ($ambassadors_ranks{$key} // '')
			. "</td><td>"
			. ($ambassadors_points_ref->{$tagid}{$key} // '')
			. "</td></tr>\n";

	}

	my $n_explorers = --$i;

	$html .= "</table>\n";

	my $tagtype_p = lang_in_other_lc($lc, $ranktype . "_p");
	my $tagstable_search = lang_in_other_lc($lc, "tagstable_search");
	my $tagstable_filtered = lang_in_other_lc($lc, "tagstable_filtered");

	$request_ref->{initjs} .= <<JS
${tagtype}Table = \$('#${tagtype}table').DataTable({
	language: {
		search: "$tagstable_search",
		info: "_TOTAL_ $tagtype_p",
		infoFiltered: " - $tagstable_filtered"
	},
	paging: false,
	order: [[ 1, "desc" ]]
});
JS
		;

	my $title;

	if ($tagtype eq 'users') {
		if ($tagid ne '_all_') {
			$title = sprintf(lang("points_user"), $tagid, $n_explorers, $n_ambassadors);
		}
		else {
			$title = sprintf(lang("points_all_users"), $n_explorers, $n_ambassadors);
		}
		$title =~ s/ (0|1) countries/ $1 country/g;
	}
	elsif ($tagtype eq 'countries') {
		if ($tagid ne '_all_') {
			$title = sprintf(
				lang("points_country"),
				display_taxonomy_tag($lc, $tagtype, $tagid),
				$n_explorers, $n_ambassadors
			);
		}
		else {
			$title = sprintf(lang("points_all_countries"), $n_explorers, $n_ambassadors);
		}
		$title =~ s/ (0|1) (explorer|ambassador|explorateur|ambassadeur)s/ $1 $2/g;
	}

	return "<p>$title</p>\n" . $html;
}

# explorers and ambassadors points
# can be called without a tagtype or a tagid, or with a user or a country tag

sub display_points ($request_ref) {

	my $html = "<p>" . lang("openfoodhunt_points") . "</p>\n";

	my $title;

	my $tagtype = $request_ref->{tagtype};
	my $tagid = $request_ref->{tagid};
	my $display_tag;
	my $new_tagid;
	my $new_tagid_path;
	my $canon_tagid = undef;

	local $log->context->{tagtype} = $tagtype;
	local $log->context->{tagid} = $tagid;

	$log->debug("displaying points") if $log->is_debug();

	if (defined $tagid) {
		if (defined $taxonomy_fields{$tagtype}) {
			$canon_tagid = canonicalize_taxonomy_tag($lc, $tagtype, $tagid);
			$display_tag = display_taxonomy_tag($lc, $tagtype, $canon_tagid);
			$title = $display_tag;
			$new_tagid = get_taxonomyid($lc, $display_tag);
			$log->debug("displaying points for a taxonomy tag",
				{canon_tagid => $canon_tagid, new_tagid => $new_tagid, title => $title})
				if $log->is_debug();
			if ($new_tagid !~ /^(\w\w):/) {
				$new_tagid = $lc . ':' . $new_tagid;
			}
			$new_tagid_path = '/facets' . canonicalize_taxonomy_tag_link($lc, $tagtype, $new_tagid);
			$request_ref->{current_link} = $new_tagid_path;
			$request_ref->{world_current_link}
				= '/facets' . canonicalize_taxonomy_tag_link($lc, $tagtype, $canon_tagid);
		}
		else {
			$new_tagid = canonicalize_tag($tagtype, $tagid);
			$display_tag = display_tag_name($tagtype, $new_tagid);
			$title = $display_tag;
			$new_tagid_path = '/facets' . canonicalize_tag_link($tagtype, $new_tagid);
			$request_ref->{current_link} = $new_tagid_path;
			my $current_lc = $lc;
			$lc = 'en';
			$request_ref->{world_current_link} = '/facets' . canonicalize_tag_link($tagtype, $new_tagid);
			$lc = $current_lc;
			$log->debug("displaying points for a normal tag",
				{canon_tagid => $canon_tagid, new_tagid => $new_tagid, title => $title})
				if $log->is_debug();
		}
	}

	$request_ref->{current_link} .= "/points";

	if ((defined $tagid) and ($new_tagid ne $tagid)) {
		$request_ref->{redirect} = $request_ref->{formatted_subdomain} . $request_ref->{current_link};
		$log->debug(
			"new_tagid does not equal the original tagid, redirecting",
			{new_tagid => $new_tagid, redirect => $request_ref->{redirect}}
		) if $log->is_debug();
		redirect_to_url($request_ref, 302, $request_ref->{redirect});
	}

	my $description = '';

	if ((defined $tagtype) and ($tagtype eq 'users')) {
		my $user_ref = retrieve_user($tagid);
		if (defined $user_ref) {
			if ((defined $user_ref->{name}) and ($user_ref->{name} ne '')) {
				$title = $user_ref->{name} . " ($tagid)";
			}
		}
	}

	if ($request_ref->{cc} ne 'world') {
		$tagtype = 'countries';
		$tagid = $request_ref->{country};
		$title = display_taxonomy_tag($lc, $tagtype, $tagid);
	}

	if (not defined $tagid) {
		$tagid = '_all_';
	}

	if (defined $tagtype) {
		$html .= display_points_ranking($tagtype, $tagid, $request_ref);
		$request_ref->{title} = "Open Food Hunt" . ' – ' . lang("points_ranking") . ' – ' . $title;
	}
	else {
		$html .= display_points_ranking("users", "_all_", $request_ref);
		$html .= display_points_ranking("countries", "_all_", $request_ref);
		$request_ref->{title} = "Open Food Hunt" . ' – ' . lang("points_ranking_users_and_countries");
	}

	$request_ref->{content_ref} = \$html;

	$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/datatables.min.js"></script>
SCRIPTS
		;

	$request_ref->{header} .= <<HEADER
<link rel="stylesheet" href="$static_subdomain/js/datatables.min.css">
<meta property="og:image" content="https://world.openfoodfacts.org/images/misc/open-food-hunt-2015.1304x893.png">
HEADER
		;

	display_page($request_ref);

	return;
}

=head2 _language_neutral_tag_path ($tagtype, $tagid, $tag_prefix)

Return a path for a tag (e.g. /states/en:to-be-completed) that is recognized on all language subdomains:
the tag type is in English, and the tag id is the canonical tag id (prefixed with its language code for taxonomized tags).

=cut

sub _language_neutral_tag_path ($tagtype, $tagid, $tag_prefix = undef) {

	my $tag_lc = '';
	if ($tagid =~ /^(\w\w):/) {
		$tag_lc = "$1:";
		$tagid = $';
	}
	if ($tagid =~ /[^a-zA-Z0-9-]/) {
		$tagid = URI::Escape::XS::encodeURIComponent($tagid);
	}

	return "/" . $tag_type_plural{$tagtype}{en} . "/" . ($tag_prefix // '') . $tag_lc . $tagid;
}

=head2 get_language_neutral_link ($request_ref, $target_lc)

Return a link (path and query parameters, HTML escaped) to the current page that can be used on the subdomain of the $target_lc language,
so that the language selector can send users to the same page in another language.

The link is set by the functions that display the different types of pages (products, tags, texts..),
in $request_ref->{language_neutral_link}. The subdomain of the other language then redirects
to the canonical url of the page in its language.

If the page does not have such a link, or is a text that exists neither in $target_lc nor in English, the home page "/" is returned.

=cut

sub get_language_neutral_link ($request_ref, $target_lc) {

	if (not defined $request_ref->{language_neutral_link}) {
		return "/";
	}

	my $textid = $request_ref->{text};
	if (    (defined $textid)
		and (not defined $texts{$textid}{$target_lc})
		and (not defined $texts{$textid}{en}))
	{
		return "/";
	}

	# Do not copy credentials passed in the url to the links
	local $request_ref->{query_parameters} = join('&',
		grep {URI::Escape::XS::decodeURIComponent($_) !~ /^(?:user_id|user_session|password)=/}
			split(/[&;]/, $request_ref->{query_parameters} // ''));

	my $link = $request_ref->{language_neutral_link} . extension_and_query_parameters_to_redirect_url($request_ref);

	return encode_entities($link, '<>&"\'');
}

=head2 canonicalize_request_tags_and_redirect_to_canonical_url ($request_ref)

This function goes through the tags filters from the request and canonicalizes them.
If the requested tags are not canonical, we will redirect to the canonical URL.

=cut

sub canonicalize_request_tags_and_redirect_to_canonical_url ($request_ref) {

	$request_ref->{current_link} = '/facets';
	$request_ref->{world_current_link} = '/facets';
	# link to the same page that can be used on another language subdomain (see get_language_neutral_link())
	$request_ref->{language_neutral_link} = '/facets';

	my $header_meta_noindex = 0;    # Will be set if one of the tags is related to a user
	my $redirect_to_canonical_url = 0;    # Will be set if one of the tags is not canonical

	# Go through the tags filters from the request
	# request_ref->{tags} is set by extract_tagtype_and_tag_value_pairs_from_components
	foreach my $tag_ref (@{$request_ref->{tags}}) {

		# the tag name requested in url (in $lc language)
		my $tagid = $tag_ref->{tagid};
		my $tagtype = $tag_ref->{tagtype};
		# in URLs, tags can be prefixed with a - (e.g /label/-organic)
		# to indicate we want to match products without that tag
		my $tag_prefix = $tag_ref->{tag_prefix};
		# The tag name displayed in the page (in $lc language)
		my $display_tag;
		# canonical tag corresponding to tagid
		my $canon_tagid;
		# normalized tagid, in the $lc language
		my $new_tagid;
		my $new_tagid_path;

		if (defined $taxonomy_fields{$tagtype}) {
			$canon_tagid = canonicalize_taxonomy_tag($lc, $tagtype, $tagid);
			$display_tag = display_taxonomy_tag($lc, $tagtype, $canon_tagid);
			$new_tagid = get_taxonomyid($lc, $display_tag);

			if ($new_tagid !~ /^(\w\w):/) {
				$new_tagid = $lc . ':' . $new_tagid;
			}
			$new_tagid_path = canonicalize_taxonomy_tag_link($lc, $tagtype, $new_tagid, $tag_prefix);
			$request_ref->{current_link} .= $new_tagid_path;
			$request_ref->{world_current_link}
				.= canonicalize_taxonomy_tag_link($lc, $tagtype, $canon_tagid, $tag_prefix);

			$log->debug(
				"displaying taxonomy tag",
				{
					canon_tagid => $canon_tagid,
					display_tag => $display_tag,
					new_tagid => $new_tagid,
					new_tagid_path => $new_tagid_path
				}
			) if $log->is_debug();
		}
		else {
			$new_tagid = canonicalize_tag($tagtype, $tagid);
			$display_tag = display_tag_name($tagtype, $new_tagid);
			$new_tagid_path = canonicalize_tag_link($tagtype, $new_tagid, $tag_prefix);
			$request_ref->{current_link} .= $new_tagid_path;
			my $current_lc = $lc;
			$lc = 'en';
			$request_ref->{world_current_link} .= canonicalize_tag_link($tagtype, $new_tagid, $tag_prefix);
			$lc = $current_lc;
			$log->debug("displaying normal tag", {canon_tagid => $canon_tagid, new_tagid => $new_tagid})
				if $log->is_debug();
		}

		$request_ref->{language_neutral_link}
			.= _language_neutral_tag_path($tagtype, $canon_tagid // $new_tagid, $tag_prefix);

		$tag_ref->{canon_tagid} = $canon_tagid;
		$tag_ref->{new_tagid} = $new_tagid;
		$tag_ref->{new_tagid_path} = '/facets' . $new_tagid_path;
		$tag_ref->{display_tag} = $display_tag;
		$tag_ref->{tagtype_path} = '/facets/' . $tag_type_plural{$tagtype}{$lc};
		$tag_ref->{tagtype_name} = lang_in_other_lc($lc, $tagtype . '_s');

		# We will redirect if the tag is not canonical
		if ($new_tagid ne $tagid) {
			$redirect_to_canonical_url = 1;
		}
	}

	if (defined $request_ref->{groupby_tagtype}) {
		$request_ref->{current_link} .= "/" . $tag_type_plural{$request_ref->{groupby_tagtype}}{$lc};
		$request_ref->{world_current_link} .= "/" . $tag_type_plural{$request_ref->{groupby_tagtype}}{$lc};
		$request_ref->{language_neutral_link} .= "/" . $tag_type_plural{$request_ref->{groupby_tagtype}}{en};
	}

	# If the query contained tags in non-canonical form, redirect to the form with the canonical tags
	# The redirect is temporary (302), as the canonicalization could change if the corresponding taxonomies change
	if ($redirect_to_canonical_url && !defined $request_ref->{api}) {
		$request_ref->{redirect} = $request_ref->{formatted_subdomain} . $request_ref->{current_link};
		$request_ref->{redirect} .= extension_and_query_parameters_to_redirect_url($request_ref);

		$log->debug("one or more tagids mismatch, redirecting to correct url", {redirect => $request_ref->{redirect}})
			if $log->is_debug();
		redirect_to_url($request_ref, 302, $request_ref->{redirect});
	}

	# Ask search engines to not index the page if it is related to a user
	if ($header_meta_noindex) {
		$request_ref->{header} .= '<meta name="robots" content="noindex">' . "\n";
	}

	return $request_ref->{tags};
}

=head2 generate_title_from_request_tags ($tags_ref)

Generate a title from the tags in the request.

=head3 Parameters

=head4 $tags_ref Array of tag filter objects

=head3 Return value

Title string.

=cut

sub generate_title_from_request_tags ($tags_ref) {

	my $title = join(" / ", map {($_->{tag_prefix} // '') . $_->{display_tag}} @{$tags_ref});

	return $title;
}

=head2 generate_description_from_display_tag_options ($tagtype, $tagid, $display_tag, $canon_tagid, $request_ref)

Generate a description for some tag types, like additives, if there is a template set in the Config.pm file.

This feature was coded before the introduction of knowledge panels.
It is in maintenance mode, and should be reimplemented as facets knowledge panels
(server side, or with client side facets knowledge panels)

=cut

sub generate_description_from_display_tag_options ($tagtype, $tagid, $display_tag, $canon_tagid, $request_ref) {

	my $description = "";

	# Fields shown in the additive facts knowledge panel are not repeated here
	my %fields_in_panel = ();
	if ($tagtype eq "additives") {
		%fields_in_panel = (additives_classes => 1, efsa_evaluation => 1, wikipedia => 1);
	}

	foreach my $field_orig (@{$options{"display_tag_" . $tagtype}}) {

		my $field = $field_orig;

		$log->debug("display_tag - field", {field => $field}) if $log->is_debug();

		my $array = 0;
		if ($field =~ /^\@/) {
			$field = $';
			$array = 1;
		}

		next if $fields_in_panel{$field};

		# Section title?

		if ($field =~ /^title:/) {
			$field = $';
			my $title = lang($tagtype . "_" . $field);
			($title eq "") and $title = lang($field);
			$description .= "<h3>" . $title . "</h3>\n";
			$log->debug("display_tag - section title", {field => $field}) if $log->is_debug();
			next;
		}

		# Special processing

		if ($field eq 'efsa_evaluation_exposure_table') {

			$log->debug(
				"display_tag - efsa_evaluation_exposure_table",
				{
					efsa_evaluation_overexposure_risk =>
						$properties{$tagtype}{$canon_tagid}{"efsa_evaluation_overexposure_risk:en:"}
				}
			) if $log->is_debug();

			if (    (defined $properties{$tagtype})
				and (defined $properties{$tagtype}{$canon_tagid})
				and (defined $properties{$tagtype}{$canon_tagid}{"efsa_evaluation_overexposure_risk:en"})
				and ($properties{$tagtype}{$canon_tagid}{"efsa_evaluation_overexposure_risk:en"} ne 'en:no'))
			{

				$log->debug("display_tag - efsa_evaluation_exposure_table - yes", {}) if $log->is_debug();

				my @groups = qw(infants toddlers children adolescents adults elderly);
				my @percentiles = qw(mean 95th);
				my @doses = qw(noael adi);
				my %doses = ();

				my %exposure = (mean => {}, '95th' => {});

				# in taxonomy:
				# efsa_evaluation_exposure_95th_greater_than_adi:en: en:adults, en:elderly, en:adolescents, en:children, en:toddlers, en:infants

				foreach my $dose (@doses) {
					foreach my $percentile (@percentiles) {
						my $exposure_property
							= "efsa_evaluation_exposure_" . $percentile . "_greater_than_" . $dose . ":en";
						if (!defined $properties{$tagtype}{$canon_tagid}{$exposure_property}) {
							next;
						}
						foreach my $groupid (split(/,/, $properties{$tagtype}{$canon_tagid}{$exposure_property})) {
							my $group = $groupid;
							$group =~ s/^\s*en://;
							$group =~ s/\s+$//;

							# NOAEL has priority over ADI
							if (exists $exposure{$percentile}{$group}) {
								next;
							}
							$exposure{$percentile}{$group} = $dose;
							$doses{$dose} = 1;    # to display legend for the dose
							$log->debug("display_tag - exposure_table ",
								{group => $group, percentile => $percentile, dose => $dose})
								if $log->is_debug();
						}
					}
				}

				$request_ref->{styles} .= <<CSS
.exposure_table {

}

.exposure_table td,th {
	text-align: center;
	background-color:white;
	color:black;
}

CSS
					;

				my $table = <<HTML
<div style="overflow-x:auto;">
<table class="exposure_table">
<thead>
<tr>
<th>&nbsp;</th>
HTML
					;

				foreach my $group (@groups) {

					$table .= "<th>" . lang($group) . "</th>";
				}

				$table .= "</tr>\n</thead>\n<tbody>\n<tr>\n<td>&nbsp;</td>\n";

				foreach my $group (@groups) {

					$table .= '<td style="background-color:black;color:white;">' . lang($group . "_age") . "</td>";
				}

				$table .= "</tr>\n";

				my %icons = (
					adi => 'moderate',
					noael => 'high',
				);

				foreach my $percentile (@percentiles) {

					$table
						.= "<tr><th>"
						. lang("exposure_title_" . $percentile) . "<br>("
						. lang("exposure_description_" . $percentile)
						. ")</th>";

					foreach my $group (@groups) {

						$table .= "<td>";

						my $dose = $exposure{$percentile}{$group};

						if (not defined $dose) {
							$table .= "&nbsp;";
						}
						else {
							$table
								.= '<img src="/images/misc/'
								. $icons{$dose}
								. '.svg" alt="'
								. lang("additives_efsa_evaluation_exposure_" . $percentile . "_greater_than_" . $dose)
								. '">';
						}

						$table .= "</td>";
					}

					$table .= "</tr>\n";
				}

				$table .= "</tbody>\n</table>\n</div>";

				$description .= $table;

				foreach my $dose (@doses) {
					if (exists $doses{$dose}) {
						$description
							.= "<p>"
							. '<img src="/images/misc/'
							. $icons{$dose}
							. '.svg" width="30" height="30" style="vertical-align:middle" alt="'
							. lang("additives_efsa_evaluation_exposure_greater_than_" . $dose)
							. '"> <span>: '
							. lang("additives_efsa_evaluation_exposure_greater_than_" . $dose)
							. "</span></p>\n";
					}
				}
			}
			next;
		}

		my $fieldid = get_string_id_for_lang($lc, $field);
		$fieldid =~ s/-/_/g;

		my %propertyid = ();

		# Check if we have properties in the interface language, otherwise use English

		if ((defined $properties{$tagtype}) and (defined $properties{$tagtype}{$canon_tagid})) {

			$log->debug("display_tag - checking properties",
				{tagtype => $tagtype, canon_tagid => $canon_tagid, field => $field})
				if $log->is_debug();

			foreach my $key ('property', 'description', 'abstract', 'url', 'date') {

				my $suffix = "_" . $key;
				if ($key eq 'property') {
					$suffix = '';
				}

				if (defined $properties{$tagtype}{$canon_tagid}{$fieldid . $suffix . ":" . $lc}) {
					$propertyid{$key} = $fieldid . $suffix . ":" . $lc;
					$log->debug(
						"display_tag - property key is defined for lc $lc",
						{
							tagtype => $tagtype,
							canon_tagid => $canon_tagid,
							field => $field,
							key => $key,
							propertyid => $propertyid{$key}
						}
					) if $log->is_debug();
				}
				elsif (defined $properties{$tagtype}{$canon_tagid}{$fieldid . $suffix . ":" . "en"}) {
					$propertyid{$key} = $fieldid . $suffix . ":" . "en";
					$log->debug(
						"display_tag - property key is defined for en",
						{
							tagtype => $tagtype,
							canon_tagid => $canon_tagid,
							field => $field,
							key => $key,
							propertyid => $propertyid{$key}
						}
					) if $log->is_debug();
				}
				else {
					$log->debug(
						"display_tag - property key is not defined",
						{
							tagtype => $tagtype,
							canon_tagid => $canon_tagid,
							field => $field,
							key => $key,
							propertyid => $propertyid{$key}
						}
					) if $log->is_debug();
				}
			}
		}

		$log->debug(
			"display_tag",
			{
				tagtype => $tagtype,
				canon_tagid => $canon_tagid,
				field_orig => $field_orig,
				field => $field,
				propertyid => $propertyid{property},
				array => $array
			}
		) if $log->is_debug();

		if ((defined $propertyid{property}) or (defined $propertyid{abstract})) {

			# wikipedia abstract?

			if ((defined $propertyid{abstract}) and ($fieldid eq "wikipedia")) {

				my $site = $fieldid;

				$log->debug("display_tag - showing abstract", {site => $site}) if $log->is_debug();

				$description .= "<p>" . $properties{$tagtype}{$canon_tagid}{$propertyid{abstract}};

				if (defined $propertyid{url}) {

					my $lang_site = lang($site);
					if ((defined $lang_site) and ($lang_site ne "")) {
						$site = $lang_site;
					}
					$description
						.= ' - <a href="'
						. $properties{$tagtype}{$canon_tagid}{$propertyid{url}} . '">'
						. $site . '</a>';
				}

				$description .= "</p>";

				next;
			}

			my $title;
			my $tagtype_field = $tagtype . '_' . $fieldid;
			# $tagtype_field =~ s/_/-/g;
			if (exists $Lang{$tagtype_field}{$lc}) {
				$title = $Lang{$tagtype_field}{$lc};
			}
			elsif (exists $Lang{$fieldid}{$lc}) {
				$title = $Lang{$fieldid}{$lc};
			}

			$log->debug("display_tag - title", {tagtype => $tagtype, title => $title}) if $log->is_debug();

			$description .= "<p>";

			if (defined $title) {
				$description .= "<b>" . $title . "</b>" . separator_before_colon($lc) . ": ";
			}

			my @values = ($properties{$tagtype}{$canon_tagid}{$propertyid{property}});

			if ($array) {
				@values = split(/,/, $properties{$tagtype}{$canon_tagid}{$propertyid{property}});
			}

			my $values_display = "";

			foreach my $value_orig (@values) {

				my $value = $value_orig;    # make a copy so that we can modify it inside the foreach loop

				next if $value =~ /^\s*$/;

				$value =~ s/^\s+//;
				$value =~ s/\s+$//;

				my $property_tagtype = $fieldid;

				$property_tagtype =~ s/-/_/g;

				if (not exists $taxonomy_fields{$property_tagtype}) {
					# try with an additional s
					$property_tagtype .= "s";
				}

				$log->debug("display_tag", {property_tagtype => $property_tagtype, lc => $lc, value => $value})
					if $log->is_debug();

				my $display = $value;

				if (exists $taxonomy_fields{$property_tagtype}) {

					$display = display_taxonomy_tag($lc, $property_tagtype, $value);

					$log->debug("display_tag - $property_tagtype is a taxonomy", {display => $display})
						if $log->is_debug();

					if (    (defined $properties{$property_tagtype})
						and (defined $properties{$property_tagtype}{$value}))
					{

						# tooltip

						my $tooltip;

						if (defined $properties{$property_tagtype}{$value}{"description:$lc"}) {
							$tooltip = $properties{$property_tagtype}{$value}{"description:$lc"};
						}
						elsif (defined $properties{$property_tagtype}{$value}{"description:en"}) {
							$tooltip = $properties{$property_tagtype}{$value}{"description:en"};
						}

						if (defined $tooltip) {
							$display
								= '<span data-tooltip aria-haspopup="true" class="has-tip top" style="font-weight:normal" data-disable-hover="false" tabindex="2" title="'
								. $tooltip . '">'
								. $display
								. '</span>';
						}
						else {
							$log->debug("display_tag - no tooltip",
								{property_tagtype => $property_tagtype, value => $value})
								if $log->is_debug();
						}

					}
					else {
						$log->debug("display_tag - no property found",
							{property_tagtype => $property_tagtype, value => $value})
							if $log->is_debug();
					}
				}
				else {
					$log->debug("display_tag - not a taxonomy",
						{property_tagtype => $property_tagtype, value => $value})
						if $log->is_debug();

					# Do we have a translation for the field?

					my $valueid = $value;
					$valueid =~ s/^en://;

					# check if the value translate to a field specific value

					if (exists $Lang{$tagtype_field . "_" . $valueid}{$lc}) {
						$display = $Lang{$tagtype_field . "_" . $valueid}{$lc};
					}

					# check if we have an icon
					if (exists $Lang{$tagtype_field . "_icon_alt_" . $valueid}{$lc}) {
						my $alt = $Lang{$tagtype_field . "_icon_alt_" . $valueid}{$lc};
						my $iconid = $tagtype_field . "_icon_" . $valueid;
						$iconid =~ s/_/-/g;
						$display = <<HTML
<div class="row">
<div class="small-2 large-1 columns">
<img src="/images/misc/$iconid.svg" alt="$alt">
</div>
<div class="small-10 large-11 columns">
$display
</div>
</div>
HTML
							;
					}

					# otherwise check if we have a general value

					elsif (exists $Lang{$valueid}{$lc}) {
						$display = $Lang{$valueid}{$lc};
					}

					$log->debug("display_tag - display value", {display => $display}) if $log->is_debug();

					# tooltip

					if (exists $Lang{$valueid . "_description"}{$lc}) {

						my $tooltip = $Lang{$valueid . "_description"}{$lc};

						$display
							= '<span data-tooltip aria-haspopup="true" class="has-tip top" data-disable-hover="false" tabindex="2" title="'
							. $tooltip . '">'
							. $display
							. '</span>';

					}
					else {
						$log->debug("display_tag - no description", {valueid => $valueid}) if $log->is_debug();
					}

					# link

					if (exists $propertyid{url}) {
						$display
							= '<a href="'
							. $properties{$tagtype}{$canon_tagid}{$propertyid{url}} . '">'
							. $display . "</a>";
					}
					if (exists $Lang{$valueid . "_url"}{$lc}) {
						$display = '<a href="' . $Lang{$valueid . "_url"}{$lc} . '">' . $display . "</a>";
					}
					else {
						$log->debug("display_tag - no url", {valueid => $valueid}) if $log->is_debug();
					}

					# date

					if (exists $propertyid{date}) {
						$display .= " (" . $properties{$tagtype}{$canon_tagid}{$propertyid{date}} . ")";
					}
					if (exists $Lang{$valueid . "_date"}{$lc}) {
						$display .= " (" . $Lang{$valueid . "_date"}{$lc} . ")";
					}
					else {
						$log->debug("display_tag - no date", {valueid => $valueid}) if $log->is_debug();
					}

					# abstract
					if (exists $propertyid{abstract}) {
						$display
							.= "<blockquote>"
							. $properties{$tagtype}{$canon_tagid}{$propertyid{abstract}}
							. "</blockquote>";
					}

				}

				$values_display .= $display . ", ";
			}
			$values_display =~ s/, $//;

			$description .= $values_display . "</p>\n";

			# Display an optional description of the property

			if (exists $Lang{$tagtype_field . "_description"}{$lc}) {
				$description .= "<p>" . $Lang{$tagtype_field . "_description"}{$lc} . "</p>";
			}

		}
		else {
			$log->debug("display_tag - property not defined",
				{tagtype => $tagtype, property_id => $propertyid{property}, canon_tagid => $canon_tagid})
				if $log->is_debug();
		}
	}

	# Remove titles without content

	$description =~ s/<h3>([^<]+)<\/h3>\s*(<h3>)/<h3>/isg;
	$description =~ s/<h3>([^<]+)<\/h3>\s*$//isg;

	return $description;
}

=head2 display_tag_page ($request_ref)

This function is called to display either:

1. Products that have a specific tag:  /category/cakes
  or that don't have a specific tag /category/-cakes
  or that have 2 specific tags /category/cake/brand/oreo
2. List of tags of a given type:  /labels
  possibly for products that have a specific tag: /category/cakes/labels
  or more specific tags:  /category/cakes/label/organic/additives

When displaying products for a tag, the function generates tag type specific HTML
that is displayed at the top of the page:
- tag parents and children
- maps for tag types that have a location (e.g. packaging codes)
- special properties for some tag types (e.g. additives)

The function then calls search_and_display_products() to display the paginated list of products.

When displaying a list of tags, the function calls display_list_of_tags().

=cut

sub display_tag_page ($request_ref) {

	local $log->context->{tags} = $request_ref->{tags};

	my $request_lc = $request_ref->{lc};

	init_tags_texts() unless %tags_texts;

	canonicalize_request_tags_and_redirect_to_canonical_url($request_ref);

	my $title = generate_title_from_request_tags($request_ref->{tags});

	# Refactoring in progress
	# TODO: some of the following variables may be removed, and instead we could use the $request_ref->{tags} array
	my $tagtype = deep_get($request_ref, qw(tags 0 tagtype));
	my $tagid = deep_get($request_ref, qw(tags 0 tagid));
	my $display_tag = deep_get($request_ref, qw(tags 0 display_tag));
	my $new_tagid = deep_get($request_ref, qw(tags 0 new_tagid));
	my $new_tagid_path = deep_get($request_ref, qw(tags 0 new_tagid_path));
	my $canon_tagid = deep_get($request_ref, qw(tags 0 canon_tagid));

	my $tagtype2 = deep_get($request_ref, qw(tags 1 tagtype));
	my $tagid2 = deep_get($request_ref, qw(tags 1 tagid));
	my $display_tag2 = deep_get($request_ref, qw(tags 1 display_tag));
	my $new_tagid2 = deep_get($request_ref, qw(tags 1 new_tagid));
	my $new_tagid2path = deep_get($request_ref, qw(tags 1 new_tagid_path));
	my $canon_tagid2 = deep_get($request_ref, qw(tags 1 canon_tagid));

	# 2025-06-01 - due to heavy load from bots, disabling 2nd level facets unless the user is logged in
	if ((not defined $User_id) and ((defined $tagid2) or ($request_ref->{page} > 10))) {
		display_error_and_exit($request_ref, lang("robots_not_served_here"), 401);
		return;
	}

	my $weblinks_html = '';
	my @wikidata_objects = ();
	if (    (defined $tagtype && $tagtype ne 'additives')
		and (not defined $request_ref->{groupby_tagtype}))
	{
		my @weblinks = ();
		if ((defined $properties{$tagtype}) and (defined $properties{$tagtype}{$canon_tagid})) {
			foreach my $key (keys %weblink_templates) {
				next if not defined $properties{$tagtype}{$canon_tagid}{$key};
				my $weblink = {
					text => $weblink_templates{$key}{text},
					href => sprintf($weblink_templates{$key}{href}, $properties{$tagtype}{$canon_tagid}{$key}),
					hreflang => $weblink_templates{$key}{hreflang},
				};
				$weblink->{title} = sprintf($weblink_templates{$key}{title}, $properties{$tagtype}{$canon_tagid}{$key})
					if defined $weblink_templates{$key}{title};
				push @weblinks, $weblink;
			}

			if ((defined $properties{$tagtype}) and (defined $properties{$tagtype}{$canon_tagid}{'wikidata:en'})) {
				if (($options{product_type} eq 'food') and ($tagtype eq 'categories')) {
					push @wikidata_objects, $properties{$tagtype}{$canon_tagid}{'wikidata:en'};
				}
			}
		}

		if (($#weblinks >= 0)) {
			$weblinks_html
				.= '<div class="weblinks" style="float:right;width:300px;margin-left:20px;margin-bottom:20px;padding:10px;border:1px solid #cbe7ff;background-color:#f0f8ff;"><h3>'
				. lang('tag_weblinks')
				. '</h3><ul>';
			foreach my $weblink (@weblinks) {
				$weblinks_html .= '<li><a href="' . encode_entities($weblink->{href}) . '" itemprop="sameAs"';
				$weblinks_html .= ' hreflang="' . encode_entities($weblink->{hreflang}) . '"'
					if defined $weblink->{hreflang};
				$weblinks_html .= ' title="' . encode_entities($weblink->{title}) . '"' if defined $weblink->{title};
				$weblinks_html .= '>' . encode_entities($weblink->{text}) . '</a></li>';
			}

			$weblinks_html .= '</ul></div>';
		}
	}

	my $description = '';

	my $icid = $tagid;
	(defined $icid) and $icid =~ s/^.*://;

	# Gather data that will be passed to the tag template
	my $tag_template_data_ref = {};

	$tag_template_data_ref->{groupby_tagtype} = $request_ref->{groupby_tagtype};

	if (defined $tagtype) {

		# check if there is a template to display additional fields from the taxonomy
		# the template is set in the Config.pm file
		# This feature was coded before the introduction of knowledge panels
		# It is in maintenance mode, and should be reimplemented as facets knowledge panels
		# (server side, or with client side facets knowledge panels)

		if (exists $options{"display_tag_" . $tagtype}) {

			$description = generate_description_from_display_tag_options($tagtype, $tagid, $display_tag, $canon_tagid,
				$request_ref);
		}
		else {
			# Do we have a description for the tag in the taxonomy?
			if (    (defined $properties{$tagtype})
				and (defined $properties{$tagtype}{$canon_tagid})
				and (defined $properties{$tagtype}{$canon_tagid}{"description:$lc"}))
			{

				$description .= "<p>" . $properties{$tagtype}{$canon_tagid}{"description:$lc"} . "</p>";
			}
		}

		$description =~ s/<tag>/$title/g;

		# We may have a text corresponding to the tag

		if (defined $tags_texts{$lc}{$tagtype}{$icid}) {
			my $tag_text = $tags_texts{$lc}{$tagtype}{$icid};
			if ($tag_text =~ /<h1>(.*?)<\/h1>/) {
				$title = $1;
				$tag_text =~ s/<h1>(.*?)<\/h1>//;
			}
			if ($request_ref->{page} <= 1) {
				$description .= $tag_text;
			}
		}

		if ($tagtype eq 'emb_codes') {

			my $city_code = get_city_code($tagid);

			local $log->context->{city_code} = $city_code;
			$log->debug("city code for tag with emb_code type") if $log->debug();

			init_emb_codes() unless %emb_codes_cities;
			if (defined $emb_codes_cities{$city_code}) {
				$description
					.= "<p>"
					. lang("cities_s")
					. separator_before_colon($lc) . ": "
					. display_tag_link('cities', $emb_codes_cities{$city_code}) . "</p>";
			}
		}

		my $map_html;
		if ((scalar @wikidata_objects) > 0) {
			my $map_template_data_ref = {
				wikidata => \@wikidata_objects,
				pointers => []
			};
			process_template('web/pages/tags_map/map_of_tags.tt.html', $map_template_data_ref, \$map_html, $request_ref)
				|| ($map_html .= 'template error: ' . $tt->error());
		}

		if ($map_html) {
			$description = <<HTML
<div class="row">

	<div id="tag_description" class="large-12 columns">
		$description
	</div>
	<div id="tag_map" class="large-9 columns" style="display: none;">
		<div id="container" style="height: 300px"></div>
	</div>

</div>
$map_html
HTML
				;
		}

		if ($tagtype =~ /^(users|correctors|editors|informers|correctors|photographers|checkers)$/) {

			# Users starting with org- are organizations, not actual users

			my $user_or_org_ref;
			my $orgid;

			if ($tagid =~ /^org-/) {

				# Organization

				$orgid = $';
				$user_or_org_ref = retrieve_org($orgid);

				if (not defined $user_or_org_ref) {
					display_error_and_exit($request_ref, lang("error_unknown_org"), 404);
				}
			}
			elsif ($tagid =~ /\./) {
				# App user (format "[app id].[app uuid]")

				my $appid = $`;
				my $uuid = $';

				my $app_name = deep_get(\%options, "apps_names", $appid) || $appid;
				my $app_user = f_lang("f_app_user", {app_name => $app_name});

				$title = $app_user;
				$display_tag = $app_user;
			}
			else {

				# User

				$user_or_org_ref = retrieve_user($tagid);

				if (not defined $user_or_org_ref) {
					display_error_and_exit($request_ref, lang("error_unknown_user"), 404);
				}
			}

			if (defined $user_or_org_ref) {

				if ($user_or_org_ref->{name} ne '') {
					$title = $user_or_org_ref->{name};
					$display_tag = $user_or_org_ref->{name};
				}

				# Display the user or organization profile

				my $user_template_data_ref = dclone($user_or_org_ref);

				my $profile_html = "";

				if ($tagid =~ /^org-/) {

					# Display the organization profile

					if (is_user_in_org_group($user_or_org_ref, $User_id, "admins") or $request_ref->{admin}) {
						$user_template_data_ref->{edit_profile} = 1;
						$user_template_data_ref->{orgid} = $orgid;
					}

					process_template('web/pages/org_profile/org_profile.tt.html',
						$user_template_data_ref, \$profile_html, $request_ref)
						or $profile_html
						= "<p>web/pages/org_profile/org_profile.tt.html template error: " . $tt->error() . "</p>";
				}
				else {

					# Display the user profile

					if (((defined $User_id) and ($tagid eq $User_id)) or $request_ref->{admin}) {
						$user_template_data_ref->{edit_profile} = 1;
						$user_template_data_ref->{userid} = $tagid;
					}

					$user_template_data_ref->{links} = [
						{
							text => sprintf(lang('contributors_products'), $user_or_org_ref->{name}),
							url => "/facets"
								. canonicalize_tag_link("users", get_string_id_for_lang("no_language", $tagid)),
						},
						{
							text => sprintf(lang('editors_products'), $user_or_org_ref->{name}),
							url => "/facets"
								. canonicalize_tag_link("editors", get_string_id_for_lang("no_language", $tagid)),
						},
						{
							text => sprintf(lang('photographers_products'), $user_or_org_ref->{name}),
							url => "/facets"
								. canonicalize_tag_link("photographers", get_string_id_for_lang("no_language", $tagid)),
						},
					];

					if (defined $user_or_org_ref->{registered_t}) {
						$user_template_data_ref->{registered_t} = $user_or_org_ref->{registered_t};
					}

					process_template('web/pages/user_profile/user_profile.tt.html',
						$user_template_data_ref, \$profile_html)
						or $profile_html = "<p>user_profile.tt.html template error: " . $tt->error() . "</p>";
				}

				$description .= $profile_html;
			}
		}

		# Pass template data to generate navigation links
		# These are variables that ae used to inject data
		# Used in tag.tt.html

		$tag_template_data_ref->{tags} = $request_ref->{tags};

		if (not defined $request_ref->{groupby_tagtype}) {

			if (not defined $tagid2) {

				# We are on the main page of the tag (not a sub-page with another tag)
				# so we display more information related to the tag

				my $tag_logo_html;

				if (defined $taxonomy_fields{$tagtype}) {
					$tag_logo_html = display_tags_hierarchy_taxonomy($lc, $tagtype, [$canon_tagid]);
				}
				else {
					$tag_logo_html = display_tags_hierarchy($tagtype, [$canon_tagid]);
				}

				$tag_logo_html =~ s/.*<\/a>(<br \/>)?//;    # remove link, keep only tag logo

				$tag_template_data_ref->{tag_logo} = $tag_logo_html;

				$tag_template_data_ref->{canon_url} = $request_ref->{canon_url};
				$tag_template_data_ref->{title} = $title;

				$tag_template_data_ref->{parents_and_children}
					= display_parents_and_children($lc, $tagtype, $canon_tagid);

				if ($weblinks_html ne "") {
					$tag_template_data_ref->{weblinks} = $weblinks_html;
				}

				if ($description ne "") {
					$tag_template_data_ref->{description} = $description;
				}

				# Display knowledge panels for the tag, if any

				initialize_knowledge_panels_options($knowledge_panels_options_ref, $request_ref);
				my $tag_ref = {};    # Object to store the knowledge panels
				my $panels_created
					= create_tag_knowledge_panels($tag_ref, $lc, $request_ref->{cc}, $knowledge_panels_options_ref,
					$tagtype, $canon_tagid // $new_tagid, $request_ref);
				if ($panels_created) {
					$tag_template_data_ref->{tag_panels}
						= display_knowledge_panel($tag_ref, $tag_ref->{"knowledge_panels_" . $lc}, "root");
					# panel before the legacy risk block
					if ($tagtype eq "additives") {
						$tag_template_data_ref->{tag_panels_first} = 1;
					}
				}
			}
		}
	}    # end of if (defined $tagtype)

	$tag_template_data_ref->{country} = $request_ref->{country};
	$tag_template_data_ref->{country_code} = $request_ref->{cc};
	$tag_template_data_ref->{facets_kp_url} = $facets_kp_url;

	if ($request_ref->{cc} ne 'world') {

		my $world_link = "";
		if (defined $request_ref->{groupby_tagtype}) {
			$world_link = lang('view_list_for_products_from_the_entire_world');
		}
		else {
			$world_link = lang('view_products_from_the_entire_world');
		}

		$tag_template_data_ref->{world_link} = $world_link;
		$tag_template_data_ref->{world_link_url} = get_world_subdomain() . $request_ref->{world_current_link};
		if ($request_ref->{query_parameters}) {
			$tag_template_data_ref->{world_link_url} .= '?' . $request_ref->{query_parameters};
		}

	}

	# Add parameters corresponding to the tag filters so that they can be added to the query by add_params_to_query()

	foreach my $tag_ref (@{$request_ref->{tags}}) {
		if ($tag_ref->{tagtype} eq 'users') {
			deep_set($request_ref, "body_json", "creator", $tag_ref->{new_tagid} // $tag_ref->{tagid});
		}
		else {
			my $field_name = $tag_ref->{tagtype} . "_tags";
			my $current_value = deep_get($request_ref, "body_json", $field_name);
			my $new_value = ($tag_ref->{tag_prefix} // '')
				. ($tag_ref->{canon_tagid} // $tag_ref->{new_tagid} // $tag_ref->{tagid});
			if ($current_value) {
				$new_value = $current_value . ',' . $new_value;
			}
			deep_set($request_ref, "body_json", $field_name, $new_value);
		}
	}

	my $query_ref = {};
	my $sort_by;

	# Rendering Page tags
	my $tag_html;
	# TODO: is_crawl_bot should be added directly by process_template(),
	# but we would need to add a new $request_ref parameter to process_template(), will do later
	$tag_template_data_ref->{is_crawl_bot} = $request_ref->{is_crawl_bot};

	process_template('web/pages/tag/tag.tt.html', $tag_template_data_ref, \$tag_html)
		or $tag_html = "<p>tag.tt.html template error: " . $tt->error() . "</p>";

	if (defined $request_ref->{groupby_tagtype}) {
		if (defined single_param("translate")) {
			${$request_ref->{content_ref}} .= $tag_html . display_list_of_tags_translate($request_ref, $query_ref);
		}
		else {
			${$request_ref->{content_ref}} .= $tag_html . display_list_of_tags($request_ref, $query_ref);
		}
		$request_ref->{title} .= ' – ' . display_taxonomy_tag($lc, "countries", $request_ref->{country});
		$request_ref->{page_type} = "list_of_tags";
	}
	else {
		if ((defined $request_ref->{page}) and ($request_ref->{page} > 1)) {
			$request_ref->{title} = $title . ' – ' . sprintf(lang("page_x"), $request_ref->{page});
		}
		else {
			$request_ref->{title} = $title;
		}

		if ($tagtype eq "brands") {
			$request_ref->{schema_org_itemtype} = "https://schema.org/Brand";
		}
		else {
			$request_ref->{schema_org_itemtype} = "https://schema.org/Thing";
		}

		# TODO: Producer

		my $search_results_html = search_and_display_products($request_ref, $query_ref, $sort_by, undef, undef);

		${$request_ref->{content_ref}} .= $tag_html . $search_results_html;
	}

	# If we have no resultings products or aggregated tags, and the tag value does not exist in the taxonomy,
	# we do not output the tag value in the page title and content
	if (
		(($request_ref->{structured_response}{count} // 0) == 0)
		and (
			(
				(
					(defined $tagid)
					and (
						not(    (defined $taxonomy_fields{$tagtype})
							and (exists_taxonomy_tag($tagtype, $canon_tagid)))
					)
				)
			)
			or (
				(defined $tagid2)
				and (
					not(    (defined $taxonomy_fields{$tagtype2})
						and (exists_taxonomy_tag($tagtype2, $canon_tagid2)))
				)
			)
		)
		)
	{
		display_error_and_exit($request_ref, lang("no_products"), 404);
	}
	else {
		display_page($request_ref);
	}

	return;
}

=head2 get_all_request_params ( $request_ref )

Return a reference to a hash of all request parameters (CGI params and JSON body) name and values.

=cut

sub get_all_request_params ($request_ref) {

	# CGI params (query string and POST body)
	my %params = map {$_ => decode("utf8", single_param($_))} multi_param();

	# Add params from the JSON body if any (JSON body overwrites CGI params if there is a conflict)
	if (defined $request_ref->{body_json} && ref($request_ref->{body_json}) eq 'HASH') {
		@params{keys %{$request_ref->{body_json}}} = values %{$request_ref->{body_json}};
	}

	return \%params;
}

=head2 display_search_results ( $request_ref )

This function builds the HTML returned by the /search endpoint.

The results can be displayed in different ways:

1. a paginated list of products (default)
The function calls search_and_display_products() to display the paginated list of products.

2. results filtered and ranked on the client-side
2.1. according to user preferences that are locally saved on the client: &user_preferences=1
2.2. according to preferences passed in the url: &preferences=..

3. on a graph (histogram or scatter plot): &graph=1 -- TODO: not supported yet

4. on a map &map=1 -- TODO: not supported yet

=cut

sub display_search_results ($request_ref) {

	my $html = '';

	$request_ref->{title}
		= lang("search_results") . ' – ' . display_taxonomy_tag($lc, "countries", $request_ref->{country});

	my $current_link = '';

	my $params_ref = get_all_request_params($request_ref);

	$log->debug("display_search_results - params", {params => $params_ref})
		if $log->is_debug();

	foreach my $field (sort keys %$params_ref) {
		if (
			not(
				   ($field eq "page")
				or ($field eq "fields")
				or ($field eq "keywords")    # returned by CGI.pm when there are not params: keywords=search
			)
			)
		{
			$current_link .= "\&$field=" . URI::Escape::XS::encodeURIComponent($params_ref->{$field});
		}
	}

	$current_link =~ s/^\&/\?/;
	$current_link = "/search" . $current_link;

	# Experimental feature to display stats of specific parent ingredients for a set of product
	# activated by passing the parents_ingredients parameter to a search query
	if (defined single_param('parent_ingredients')) {
		my $query_ref = {};
		$html .= search_and_analyze_recipes($request_ref, $query_ref);
	}
	# For non API requests, we let the browser query the search API and display the results
	elsif (not($request_ref->{api})) {

		# The results will be filtered and ranked on the client side

		my $search_api_url = $request_ref->{formatted_subdomain} . "/api/v0" . $current_link;
		$search_api_url =~ s/(\&|\?)(page|page_size|limit)=(\d+)//;
		$search_api_url .= "&fields=code,product_display_name,url,image_front_small_url,attribute_groups";
		$search_api_url .= "&page_size=" . $options{default_web_products_page_size};
		if ($search_api_url !~ /\?/) {
			$search_api_url =~ s/\&/\?/;
		}

		my $contributor_prefs_json = $json->encode(
			{
				display_barcode => $User{display_barcode},
				edit_link => $User{edit_link},
			}
		);

		my $preferences_text = lang("classify_products_according_to_your_preferences");

		$request_ref->{scripts} .= <<JS
<script type="text/javascript">
var page_type = "products";
var default_preferences = $options{attribute_default_preferences_json};
var preferences_text = "$preferences_text";
var contributor_prefs = $contributor_prefs_json;
var products = [];
var product_type = "$options{product_type}";
</script>
JS
			;

		$request_ref->{scripts} .= <<JS
<script src="$static_subdomain/js/dist/product-preferences.js"></script>
<script src="$static_subdomain/js/dist/product-search.js"></script>
JS
			;

		$request_ref->{initjs} .= <<JS
display_user_product_preferences("#preferences_selected", "#preferences_selection_form", function () {
	rank_and_display_products("#search_results", products, contributor_prefs);
});
search_products("#search_results", products, "$search_api_url", contributor_prefs);
JS
			;

		my $template_data_ref = {
			lang => \&lang,
			display_pagination => \&display_pagination,
		};

		if (not process_template('web/pages/search_results/search_results.tt.html', $template_data_ref, \$html)) {
			$html = $tt->error();
		}
	}
	else {
		# The server generates the search results

		my $query_ref = {};
		$html .= search_and_display_products($request_ref, $query_ref, undef, undef, undef);
	}

	$request_ref->{content_ref} = \$html;
	$request_ref->{page_type} = "products";

	display_page($request_ref);

	return;
}

sub add_country_and_owner_filters_to_query ($request_ref, $query_ref) {

	delete $query_ref->{lc};

	# Country filter

	if (defined $request_ref->{country}) {

		# Do not add a country restriction if the query specifies a list of codes

		if (($request_ref->{cc} ne 'world') and (not defined $query_ref->{code})) {
			# we may already have a condition on countries (e.g. from the URL /country/germany )
			if (not defined $query_ref->{countries_tags}) {
				$query_ref->{countries_tags} = $request_ref->{country};
			}
			else {
				my $field = "countries_tags";
				my $value = $request_ref->{country};
				my $and;
				# we may also have a $and list of conditions (on countries_tags or other fields)
				if (defined $query_ref->{"\$and"}) {
					$and = $query_ref->{"\$and"};
				}
				else {
					$and = [];
				}
				push @{$and}, {$field => $query_ref->{$field}};
				push @{$and}, {$field => $value};
				delete $query_ref->{$field};
				$query_ref->{"\$and"} = $and;
			}
		}

	}

	# Owner filter

	# Restrict the products to the owner on databases with private products
	if (    (defined $server_options{private_products})
		and ($server_options{private_products}))
	{
		if ($Owner_id ne 'all') {    # Administrator mode to see all products
			$query_ref->{owner} = $Owner_id;
		}
	}

	$log->debug("result of add_country_and_owner_filters_to_query",
		{request => sanitize($request_ref), query => $query_ref})
		if $log->is_debug();

	return;
}

sub count_products ($request_ref, $query_ref, $obsolete = 0) {

	add_country_and_owner_filters_to_query($request_ref, $query_ref);

	my $count;

	set_request_stats_time_start($request_ref->{stats}, "mongodb_query_count");
	eval {
		$log->debug("Counting MongoDB documents for query", {query => $query_ref}) if $log->is_debug();
		$count = execute_query(
			sub {
				return get_products_collection({obsolete => $obsolete})->count_documents($query_ref);
			}
		);
	};
	set_request_stats_time_end($request_ref->{stats}, "mongodb_query_count");

	return $count;
}

=head2 get_products_collection_request_parameters ($request_ref, $additional_parameters_ref = {} )

This function looks at the request object to set parameters to pass to the get_products_collection() function.

=head3 Arguments

=head4 $request_ref request object

=head4 $additional_parameters_ref

An optional reference to a hash of parameters that should be added to the parameters extracted from the request object.

=head3 Return value

A reference to a parameters object that can be passed to get_products_collection()

=cut

sub get_products_collection_request_parameters ($request_ref, $additional_parameters_ref = {}) {

	my $parameters_ref = {};

	# If the request is for obsolete products, we will select a specific products collection
	# for obsolete products
	$parameters_ref->{obsolete} = request_param($request_ref, "obsolete");

	# Admin users can request a specific query_timeout for MongoDB queries
	if ($request_ref->{admin}) {
		$parameters_ref->{timeout} = request_param($request_ref, "timeout");
	}

	# Add / overwrite request parameters with additional parameters passed as arguments
	foreach my $parameter (keys %$additional_parameters_ref) {
		$parameters_ref->{$parameter} = $additional_parameters_ref->{$parameter};
	}

	return $parameters_ref;
}

=head2 add_params_and_filters_to_query ( $request_ref, $query_ref )

This function is used to parse search query parameters that are passed
to the API (/api/v?/search endpoint) or to the web site search (/search endpoint)
either as query string parameters (e.g. ?labels_tags=en:organic),
POST parameters, or POST JSON body parameters.

The function then adds the corresponding query filters in the MongoDB query.

It also adds the country and owner filters to the query.

=head3 Parameters

=head4 $request_ref (input)

Reference to the request object.

=head4 $query_ref (output)

Reference to the MongoDB query object.

=cut

# Parameters that are not query filters

my %ignore_params = (
	fields => 1,
	format => 1,
	json => 1,
	jsonp => 1,
	xml => 1,
	keywords => 1,    # added by CGI.pm
	api_version => 1,
	api_action => 1,
	api_method => 1,
	search_simple => 1,
	search_terms => 1,
	userid => 1,
	password => 1,
	action => 1,
	type => 1,
	nocache => 1,
	no_cache => 1,
	no_count => 1,
);

sub add_params_and_filters_to_query ($request_ref, $query_ref) {

	my $params_ref = get_all_request_params($request_ref);

	# Filter out parameters that are not query filters
	foreach my $field (keys %$params_ref) {

		if (defined $ignore_params{$field}) {
			delete $params_ref->{$field};
		}
		# Some parameters like page / page_size and sort_by are related to the query
		# but not query filters, we set them at the request object level
		elsif (($field eq "page") or ($field eq "page_size")) {
			my $numeric_param = $params_ref->{$field};
			$numeric_param =~ s/\D.*$//    # Strip anything from the first non-digit (e.g. "50?sort_by=...")
				if defined $numeric_param;
			$request_ref->{$field} = ($numeric_param // 0) + 0;    # Make sure we have a number
			delete $params_ref->{$field};
		}

		elsif ($field eq "sort_by") {
			$request_ref->{$field} = $params_ref->{$field};
			delete $params_ref->{$field};
		}
	}

	add_params_to_query($params_ref, $query_ref);

	add_country_and_owner_filters_to_query($request_ref, $query_ref);

	return;
}

=head2 add_params_to_query ( $params_ref, $query_ref )

This function is used to parse search query parameters that are passed
to the API (/api/v?/search endpoint) or to the web site search (/search endpoint)
either as query string parameters (e.g. ?labels_tags=en:organic),
POST parameters, or POST JSON body parameters.

The function then adds the corresponding query filters in the MongoDB query.

=head3 Parameters

=head4 $params_ref (input)

Reference to a hash of parameters (name and value).

=head4 $query_ref (output)

Reference to the MongoDB query object.

=cut

# Parameters that can be query filters passed as parameters
# (GET query parameters, POST JSON body or from url facets),
# in addition to tags fields.
# It is safer to use a positive list, instead of just the %ignore_params list

my %valid_params = (code => 1, creator => 1, schema_version => 1);

sub add_params_to_query ($params_ref, $query_ref) {

	$log->debug("add_params_to_query", {params => $params_ref}) if $log->is_debug();

	# nocache was renamed to no_cache
	if (defined $params_ref->{nocache}) {
		$params_ref->{no_cache} = $params_ref->{nocache};
		delete $params_ref->{nocache};
	}

	my $and = $query_ref->{"\$and"};

	foreach my $field (sort keys %$params_ref) {

		$log->debug("add_params_to_query - field", {field => $field}) if $log->is_debug();

		# Tags fields can be passed with taxonomy ids as values (e.g labels_tags=en:organic)
		# or with values in a given language (e.g. labels_tags_fr=bio)

		# Exception: attribute_unwanted_ingredients_tags=en:water is not a filter, it is a parameter to compute attributes

		if (($field !~ /^attribute_/) and ($field =~ /^(.*)_tags(_(\w\w))?/)) {
			my $tagtype = $1;
			my $tag_lc = $lc;
			if (defined $3) {
				$tag_lc = $3;
			}

			# Possible values:
			# xyz_tags=a
			# xyz_tags=a,b	products with tag a and b
			# xyz_tags=a|b	products with either tag a or tag b
			# xyz_tags=-c	products without the c tag
			# xyz_tags=a,b,-c,-d

			my $values = remove_tags_and_quote($params_ref->{$field});

			$log->debug("add_params_to_query - tags param",
				{field => $field, lc => $lc, tag_lc => $tag_lc, values => $values})
				if $log->is_debug();

			foreach my $tag (split(/,/, $values)) {

				my $suffix = "_tags";

				# If there is more than one criteria on the same field, we need to use a $and query
				my $remove = 0;
				if (defined $query_ref->{$tagtype . $suffix}) {
					$remove = 1;
					if (not defined $and) {
						$and = [];
					}
					push @$and, {$tagtype . $suffix => $query_ref->{$tagtype . $suffix}};
				}

				my $not;
				if ($tag =~ /^-/) {
					$not = 1;
					$tag = $';
				}

				# Multiple values separated by |
				if ($tag =~ /\|/) {
					my @tagids = ();
					foreach my $tag2 (split(/\|/, $tag)) {
						my $tagid2;
						if (defined $taxonomy_fields{$tagtype}) {
							# if the tagid ends with !, we want to search for products with this exact tag, without canonicalization
							# this is useful in particular when we change the main id of a tag entry in the taxonomy,
							# so that we can find products that have not been reprocessed yet and that still have the old tag
							if ($tag2 =~ /^([a-z]{2}:.*)!$/) {
								$tagid2 = $1;
							}
							else {
								$tagid2 = get_taxonomyid($tag_lc, canonicalize_taxonomy_tag($tag_lc, $tagtype, $tag2));
								if ($tagtype eq 'additives') {
									$tagid2 =~ s/-.*//;
								}
							}
						}
						else {
							$tagid2 = canonicalize_tag($tagtype, $tag2);
						}
						push @tagids, $tagid2;
					}

					$log->debug(
						"add_params_to_query - tags param - multiple values (OR) separated by | ",
						{field => $field, lc => $lc, tag_lc => $tag_lc, tag => $tag, tagids => \@tagids}
					) if $log->is_debug();

					if ($not) {
						$query_ref->{$tagtype . $suffix} = {'$nin' => \@tagids};
					}
					else {
						$query_ref->{$tagtype . $suffix} = {'$in' => \@tagids};
					}
				}
				# Single value
				else {
					my $tagid;
					if (defined $taxonomy_fields{$tagtype}) {
						# if the tagid ends with !, we want to search for products with this exact tag, without canonicalization
						# this is useful in particular when we change the main id of a tag entry in the taxonomy,
						# so that we can find products that have not been reprocessed yet and that still have the old tag
						if ($tag =~ /^([a-z]{2}:.*)!$/) {
							$tagid = $1;
							# Hack to be able to target untaxonomized tags when a field becomes taxonomized but products have not been updated
							$tagid =~ s/^zz://;
						}
						else {
							$tagid = get_taxonomyid($tag_lc, canonicalize_taxonomy_tag($tag_lc, $tagtype, $tag));
							if ($tagtype eq 'additives') {
								$tagid =~ s/-.*//;
							}
						}
					}
					else {
						$tagid = canonicalize_tag($tagtype, $tag);
					}
					$log->debug("add_params_to_query - tags param - single value",
						{field => $field, lc => $lc, tag_lc => $tag_lc, tag => $tag, tagid => $tagid})
						if $log->is_debug();

					# if the value is "unknown", we need to add a condition on the field being empty

					my @tagtype_allowing_unknown_as_value
						= qw(nutrition_grades nutriscore nova_groups ecoscore environmental_score pnns_groups_1 pnns_groups_2 food_groups);
					# warning: unknown is a value for pnns_groups_1 and 2
					if (
						(
							($tagid eq get_string_id_for_lang($tag_lc, lang("unknown")))
							or (
								$tagid eq (
									# brands are always taxonomized with the xx: prefix
									($tagtype eq "brands" ? "xx" : $tag_lc) . ":"
										. get_string_id_for_lang($tag_lc, lang_in_other_lc($tag_lc, "unknown"))
								)
							)
						)
						and not(grep {$_ eq $tagtype} @tagtype_allowing_unknown_as_value)
						)
					{
						if ($not) {
							$query_ref->{$tagtype . $suffix} = {'$nin' => [undef, []]};
						}
						else {
							$query_ref->{$tagtype . $suffix} = {'$in' => [undef, []]};
						}

					}
					# Normal single value (not unknown)
					else {
						if ($tagtype eq 'nova_groups' and ($tagid eq 'en:unknown' or $tagid eq 'en:not-applicable')) {
							# Remove language code. for unknown and not-applicable nova_groups
							$tagid =~ s/^[a-z]{2}://;
						}
						if ($not) {
							$query_ref->{$tagtype . $suffix} = {'$ne' => $tagid};
						}
						else {
							$query_ref->{$tagtype . $suffix} = $tagid;
						}
					}
				}

				if ($remove) {
					push @$and, {$tagtype . $suffix => $query_ref->{$tagtype . $suffix}};
					delete $query_ref->{$tagtype . $suffix};
					$query_ref->{"\$and"} = $and;
				}
			}
		}

		# Conditions on nutrients

		# e.g. sugars_100g=<=10 , or with the operator and the value in the parameter name: sugars_100g<10
		# 2025/12/1: with the new nutrition schema update, we removed support for searching nutrients per serving
		# and we search only on the aggregated nutrients set (which may be as sold or prepared, depending on product category)

		elsif ($field =~ /^(.*?)_100g([<>].*)?$/s) {

			# We can have multiple conditions, separated with a comma
			# e.g. sugars_100g=>10,<=20

			my $nutrient = $1;
			my $conditions = $2 // $params_ref->{$field} // '';
			$nutrient =~ s/_prepared$//
				;    # Matching against aggregated set, which will be prepared or as sold depending on category

			# sugars_100g>=10 is received as a parameter named "sugars_100g>" with the value 10
			if ($conditions =~ /[<>]$/) {
				$conditions .= '=' . ($params_ref->{$field} // '');
			}

			$log->debug("add_params_to_query - nutrient conditions", {field => $field, conditions => $conditions})
				if $log->is_debug();

			my %mongo_operators = (
				'<' => '$lt',
				'<=' => '$lte',
				'>' => '$gt',
				'>=' => '$gte',
			);
			my $mongo_field = "nutrition.aggregated_set.nutrients.$nutrient.value";

			foreach my $condition (split(/,/, $conditions)) {

				# the field value is a number, possibly preceded by <, >, <= or >=
				# conditions that are not on a number are ignored
				next if $condition !~ /^(<=|>=|<|>)?\s*(-?\.?\d.*)$/;
				my ($operator, $value) = ($1, $2 + 0.0);    # + 0.0 to force scalar to be treated as a number

				$log->debug("add_params_to_query - nutrient condition",
					{field => $field, condition => $condition, operator => $operator, value => $value})
					if $log->is_debug();

				my $mongo_condition = defined $operator ? {$mongo_operators{$operator} => $value} : $value;

				# If there is more than one condition on the same nutrient, we need to use a $and query:
				# off-query applies only one operator per field
				if (defined $query_ref->{$mongo_field}) {
					push @$and, {$mongo_field => $mongo_condition};
					$query_ref->{"\$and"} = $and;
				}
				else {
					$query_ref->{$mongo_field} = $mongo_condition;
				}
			}
		}

		# Exact match on a specific field (e.g. "code")
		elsif (defined $valid_params{$field}) {

			my $values = remove_tags_and_quote($params_ref->{$field});

			# Possible values:
			# xyz=a
			# xyz=a|b xyz=a,b xyz=a+b	products with either xyz a or xyz b

			if ($values =~ /\||\+|,/) {
				# Multiple values: construct a MongoDB $in query
				my @values = split(/\||\+|,/, $values);
				if ($field eq "code") {
					# normalize barcodes: add missing leading 0s
					$query_ref->{$field} = {'$in' => [map {normalize_code($_)} @values]};
				}
				else {
					$query_ref->{$field} = {'$in' => \@values};
				}
			}
			else {
				# Single value
				if ($field eq "code") {
					$query_ref->{$field} = normalize_code($values);
				}
				else {
					if ($values =~ /^-/) {
						# match products without a value
						my $value = $';
						if ($field eq 'schema_version') {
							$value += 0;
						}
						$query_ref->{$field} = {'$ne' => $value};
					}
					else {
						$query_ref->{$field} = $values;
					}
				}
			}
		}
	}
	return;
}

=head2 search_and_display_products ($request_ref, $query_ref, $sort_by, $limit, $page)

Search products and return an HTML snippet that should be included in the webpage.

=head3 Parameters

=head4 $request_ref

Reference to the internal request object.

=head4 $query_ref

Reference to the MongoDB query object.

=head4 $sort_by

A string indicating how to sort results (created_t, popularity,...), or a sorting subroutine.

=head4 $limit

Limit of the number of products to return.

=head4 $page

Requested page (first page starts at 1).

=cut

sub search_and_display_products ($request_ref, $query_ref, $sort_by, $limit, $page) {

	$request_ref->{page_type} = "products";

	# Flag that indicates whether we cache MongoDB results in Memcached
	# Caching is disabled for crawling bots, as they tend to explore
	# all pages (and make caching inefficient)
	my $cache_results_flag = scalar(not $request_ref->{is_crawl_bot});
	my $template_data_ref = {};

	$log->debug("search_and_display_products",
		{request_ref => sanitize($request_ref), query_ref => $query_ref, sort_by => $sort_by})
		if $log->is_debug();

	add_params_and_filters_to_query($request_ref, $query_ref);

	# 2026-03-04 - due to heavy load from bots, disabling 2nd level facets unless the user
	#  is logged in
	if ((not defined $User_id) and ($request_ref->{page} > 10)) {
		display_error_and_exit($request_ref, lang("robots_not_served_here"), 401);
		return;
	}

	if (defined $limit) {
	}
	elsif (defined $request_ref->{page_size}) {
		$limit = $request_ref->{page_size};
	}
	# If user preferences are turned on, return 50 products per page
	elsif (not defined $request_ref->{api}) {
		$limit = $options{default_web_products_page_size};
	}
	else {
		$limit = $options{default_api_products_page_size};
	}

	# Make sure we are not over the limit
	if (defined $request_ref->{user_id}) {
		if ($limit > $options{max_products_page_size_for_logged_in_users}) {
			$limit = $options{max_products_page_size_for_logged_in_users};
		}
	}
	elsif ($limit > $options{max_products_page_size}) {
		$limit = $options{max_products_page_size};
	}

	$request_ref->{page_size} = $limit;

	my $skip = 0;
	if (defined $page) {
		$skip = ($page - 1) * $limit;
	}
	elsif (defined $request_ref->{page}) {
		$page = $request_ref->{page};
		$skip = ($page - 1) * $limit;
	}
	else {
		$page = 1;
	}

	# support for returning structured results in json / xml etc.

	my $sort_ref = Tie::IxHash->new();

	# Use the sort order provided by the query if it is defined (overrides default sort order)
	# e.g. ?sort_by=popularity
	if (defined $request_ref->{sort_by}) {
		$sort_by = $request_ref->{sort_by};
		$log->debug("sort_by was passed through request_ref", {sort_by => $sort_by}) if $log->is_debug();
	}
	# otherwise use the sort order from the last_sort_by cookie
	elsif (defined cookie('last_sort_by')) {
		$sort_by = cookie('last_sort_by');
		$log->debug("sort_by was passed through last_sort_by cookie", {sort_by => $sort_by}) if $log->is_debug();
	}
	elsif (defined $sort_by) {
		$log->debug("sort_by was passed as a function parameter", {sort_by => $sort_by}) if $log->is_debug();
	}

	if (
		(not defined $sort_by)
		or (    ($sort_by ne 'created_t')
			and ($sort_by ne 'last_modified_t')
			and ($sort_by ne 'scans_n')
			and ($sort_by ne 'unique_scans_n')
			and ($sort_by ne 'product_name')
			and ($sort_by ne 'completeness')
			and ($sort_by ne 'popularity_key')
			and ($sort_by ne 'popularity')
			and ($sort_by ne 'nutriscore_score')
			and ($sort_by ne 'nova_score')
			and ($sort_by ne 'environmental_score_score')
			and ($sort_by ne 'nothing'))
		)
	{

		if (feature_enabled("popularity")) {
			$sort_by = 'popularity';
		}
		else {
			$sort_by = 'last_modified_t';
		}
	}

	if ((defined $sort_by) and ($sort_by ne "nothing")) {
		my $order = 1;
		my $sort_by_key = $sort_by;

		if ($sort_by eq "popularity" || $sort_by eq "popularity_key") {
			$sort_by_key = "popularity_key";
			$sort_by = "popularity";
			$order = -1;
		}
		elsif ($sort_by eq "environmental_score_score") {
			$order = -1;
		}
		elsif ($sort_by eq "nutriscore_score") {
			$sort_by_key = "nutriscore_score_opposite";
			$order = -1;
		}
		elsif ($sort_by eq "nova_score") {
			$sort_by_key = "nova_score_opposite";
			$order = -1;
		}
		elsif ($sort_by =~ /_t/) {
			$order = -1;
		}
		elsif ($sort_by =~ /scans_n/) {
			$order = -1;
		}

		$sort_ref->Push($sort_by_key => $order);
	}

	# Sort options

	$template_data_ref->{sort_options} = [];

	my $current_link = $request_ref->{current_link};
	if (index($current_link, "?") == -1) {
		$current_link .= "?";
	}
	else {
		$current_link .= "&";
	}
	# Nutri-Score and Environmental-Score are only for food products
	# and currently scan data is only loaded for Open Food Facts
	if (feature_enabled("popularity")) {

		push @{$template_data_ref->{sort_options}},
			{
			value => "popularity",
			link => $current_link . "sort_by=popularity",
			name => lang("sort_by_popularity")
			};
	}
	if (feature_enabled("nutriscore")) {
		push @{$template_data_ref->{sort_options}},
			{
			value => "nutriscore_score",
			link => $current_link . "sort_by=nutriscore_score",
			name => lang("sort_by_nutriscore_score")
			};
	}
	# Show Eco-score sort only for some countries, or for moderators
	if (feature_enabled("environmental_score")) {
		push @{$template_data_ref->{sort_options}},
			{
			value => "environmental_score_score",
			link => $current_link . "sort_by=environmental_score_score",
			name => lang("sort_by_environmental_score_score")
			};
	}

	push @{$template_data_ref->{sort_options}},
		{
		value => "created_t",
		link => $current_link . "sort_by=created_t",
		name => lang("sort_by_created_t")
		};
	push @{$template_data_ref->{sort_options}},
		{
		value => "last_modified_t",
		link => $current_link . "sort_by=last_modified_t",
		name => lang("sort_by_last_modified_t")
		};

	my $count;
	my $page_count = 0;

	my $fields_ref;
	my $api = 0;

	# - for API (json, xml, rss,...), display all fields
	if (   single_param("json")
		or single_param("jsonp")
		or single_param("xml")
		or single_param("fields")
		or $request_ref->{rss})
	{
		$fields_ref = {};
		$api = 1;
	}
	elsif ($request_ref->{user_preferences}) {
		# Personal search on the web (currently for food products only)
		# We restrict the fields that are queried to MongoDB, and use the basic ones and those necessary
		# by Attributes.pm to compute attributes.
		# This list should be updated if new attributes are added.
		$fields_ref = {
			# we need the schema version so that we can update (or not update) products to the latest schema version
			"schema_version" => 1,
			# we do not need the _id tag (it currently contains the barcode, same as "code" field)
			"_id" => 0,
			# generic fields
			"owner" => 1,    # needed on pro platform to generate the images urls
			"obsolete" => 1,    # obsolete products are displayed differently
			"lc" => 1,
			"code" => 1,
			# Fields that are necessary to compute the product name displayed and associated URL
			"product_name" => 1,
			"product_name_$lc" => 1,
			"generic_name" => 1,
			"generic_name_$lc" => 1,
			"abbreviated_product_name" => 1,
			"abbreviated_product_name_$lc" => 1,
			"brands" => 1,
			"quantity" => 1,
			# Note: the images structure is very long (especially for popular products with lots of images)
			# Ideally we should restructure how we store images and selected images,
			# so that we can retrieve the currently selected front image only (in a specific target language)
			# In the mean time, we could continue to compute the selected image on the fly, remove the images field,
			# and then cache the result (instead of caching the MongoDB result as is)
			"images" => 1,
			# fields necessary for personal search
			"additives_n" => 1,
			"allergens_tags" => 1,
			"categories_tags" => 1,
			# Get only the environmental_score_data needed to compute attributes
			# with the target country
			"environmental_score_data.status" => 1,
			("environmental_score_data.scores." . $request_ref->{cc}) => 1,
			("environmental_score_data.grades." . $request_ref->{cc}) => 1,
			"environmental_score_data.environmental_score_not_applicable_for_category" => 1,
			"environmental_score_grade" => 1,
			"environmental_score_score" => 1,
			# 2024-12: get also the ecoscore_data for products that have not been reprocessed yet
			# TODO: remove all products have the environmental_data score populated
			"ecoscore_data.status" => 1,
			("ecoscore_data.scores." . $request_ref->{cc}) => 1,
			("ecoscore_data.grades." . $request_ref->{cc}) => 1,
			"ecoscore_data.environmental_score_not_applicable_for_category" => 1,
			"ecoscore_grade" => 1,
			"ecoscore_score" => 1,
			"forest_footprint_2026.grade" => 1,
			"forest_footprint_2026.total_footprint_per_kg" => 1,
			"forest_footprint_2026.summary" => 1,
			"forest_footprint_2026.primary_ingredients" => 1,
			"ingredients_analysis_tags" => 1,
			"ingredients_n" => 1,
			"labels_tags" => 1,
			"nova_group" => 1,
			"nutrient_levels" => 1,
			# Only the nutrients needed for the nutrient levels
			"nutrition.aggregated_set.nutrients.salt.value" => 1,
			"nutrition.aggregated_set.nutrients.sugars.value" => 1,
			"nutrition.aggregated_set.nutrients.fat.value" => 1,
			"nutrition.aggregated_set.nutrients.saturated-fat.value" => 1,
			# Get only the Nutri-Score fields needed to compute attributes
			"nutriscore.2021.score" => 1,
			"nutriscore.2021.grade" => 1,
			"nutriscore.2021.data.is_beverage" => 1,
			"nutriscore.2021.data.is_water" => 1,
			"nutriscore.2023.score" => 1,
			"nutriscore.2023.grade" => 1,
			"nutriscore.2023.data.is_beverage" => 1,
			"nutriscore.2023.data.is_water" => 1,
			"nutriscore_grade" => 1,
			"nutrition_grades" => 1,
			"traces_tags" => 1,
			"unknown_ingredients_n" => 1
		};

		# If the user has selected some unwanted ingredients, we need the ingredients_tags field to compute the corresponding attribute
		if (defined $attributes_options_ref->{attribute_unwanted_ingredients_tags}) {
			$fields_ref->{"ingredients_tags"} = 1;
		}
	}
	else {
		# For HTML, limit the fields we retrieve from MongoDB
		$fields_ref = {
			"lc" => 1,
			"code" => 1,
			"product_name" => 1,
			"product_name_$lc" => 1,
			"generic_name" => 1,
			"generic_name_$lc" => 1,
			"abbreviated_product_name" => 1,
			"abbreviated_product_name_$lc" => 1,
			"brands" => 1,
			"images" => 1,
			"quantity" => 1
		};

		# For the producer platform, we also need the owner
		if ((defined $server_options{private_products}) and ($server_options{private_products})) {
			$fields_ref->{owner} = 1;
		}
	}

	# tied hashes can't be encoded directly by JSON::MaybeXS, freeze the sort tied hash
	my $mongodb_query_ref = [
		lc => $lc,
		query => $query_ref,
		fields => $fields_ref,
		sort => freeze($sort_ref),
		limit => $limit,
		skip => $skip
	];

	my $key = generate_query_cache_key("search_products", $mongodb_query_ref, $request_ref);

	$log->debug("MongoDB query key - search_products", {key => $key}) if $log->is_debug();

	my $request_parameters_ref = get_products_collection_request_parameters($request_ref);

	$request_ref->{data_debug} = init_data_debug();
	$request_ref->{structured_response} = get_cache_results($key, \$request_ref->{data_debug});

	if (not defined $request_ref->{structured_response}) {

		$request_ref->{structured_response} = {
			page => $page,
			page_size => 0 + $limit,
			skip => $skip,
			products => [],
		};

		my $cursor;

		eval {
			$count = estimate_result_count($request_ref, $query_ref, $cache_results_flag);

			$log->debug("Executing MongoDB query",
				{query => $query_ref, fields => $fields_ref, sort => $sort_ref, limit => $limit, skip => $skip})
				if $log->is_debug();

			set_request_stats_time_start($request_ref->{stats}, "mongodb_query");
			$cursor = execute_query(
				sub {
					return execute_product_query($request_parameters_ref, $query_ref, $fields_ref, $sort_ref, $limit,
						$skip, \$request_ref->{data_debug});
				}
			);
			$log->debug("MongoDB query ok", {error => $@}) if $log->is_debug();
		};
		set_request_stats_time_end($request_ref->{stats}, "mongodb_query");
		if ($@) {
			$log->warn("MongoDB error", {error => $@}) if $log->is_warn();
		}
		else {
			$log->debug("MongoDB query ok", {error => $@}) if $log->is_debug();

			while (my $product_ref = $cursor->next) {
				# Compute the selected images urls now, so that we can remove the huge "images" structure
				# before we cache the results
				# Note that the images urls depend on the target language, so the language must be included in the cache key
				add_images_urls_to_product($product_ref, $lc, "front");

				# Add a url field to the product, with the subdomain and path
				my $url_path = product_url($product_ref);
				$product_ref->{url} = $request_ref->{formatted_subdomain} . $url_path;
				# Compute HTML to display the small front image, currently embedded in the HTML of web queries
				if (not $api) {
					$product_ref->{image_front_small_html}
						= display_image($product_ref, "front", $request_ref->{lc}, $thumb_size);

					# For web queries with personal search, we can compute some generated fields we need
					# and then remove the source fields that are not needed anymore
					if ($request_ref->{user_preferences}) {
						# Compute the product_name and URL in the target language
						$product_ref->{product_display_name}
							= remove_tags_and_quote(product_name_brand_quantity($product_ref));
						$product_ref->{product_url_path} = $url_path;

						# Remove fields that were used to compute images and the product name / url, but are not needed anymore
						delete $product_ref->{"images"};
						delete $product_ref->{"product_name_$lc"};
						delete $product_ref->{"generic_name"};
						delete $product_ref->{"generic_name_$lc"};
						delete $product_ref->{"abbreviated_product_name"};
						delete $product_ref->{"abbreviated_product_name_$lc"};
						delete $product_ref->{"brands"};
						delete $product_ref->{"quantity"};
					}
				}

				push @{$request_ref->{structured_response}{products}}, $product_ref;
				$page_count++;
			}

			$request_ref->{structured_response}{page_count} = $page_count;

			# The page count may be higher than the count from the query service which is updated every night
			# in that case, set $count to $page_count
			# It's also possible that the count query had a timeout and that $count is 0 even though we have results
			if ($page_count > $count) {
				$count = $page_count;
			}

			$request_ref->{structured_response}{count} = $count;

			# Don't set the cache if no_count was set
			if (not single_param('no_count') and $cache_results_flag) {
				set_cache_results($key, $request_ref->{structured_response}, \$request_ref->{data_debug});
				# For debugging, it can be useful to examine the structured response
				#ProductOpener::Store::store($BASE_DIRS{CACHE_DEBUG} . "/structured_response.sto",
				#	$request_ref->{structured_response});
			}
		}
	}

	$count = $request_ref->{structured_response}{count};
	$page_count = $request_ref->{structured_response}{page_count};

	if (defined $request_ref->{description}) {
		$request_ref->{description} =~ s/<nb_products>/$count/g;
	}

	my $html = '';
	my $html_count = '';
	my $error = '';

	my $decf = get_decimal_formatter($lc);

	if ($count < 0) {
		$error = lang("error_database");
	}
	elsif ($count == 0) {
		$error = lang("no_products");
	}
	elsif ($count == 1) {
		$html_count .= lang("1_product");
	}
	elsif ($count > 1) {
		$html_count .= sprintf(lang("n_products"), $decf->format($count));
	}
	$template_data_ref->{error} = $error;
	$template_data_ref->{html_count} = $html_count;

	$template_data_ref->{country} = $request_ref->{country};
	$template_data_ref->{world_subdomain} = get_world_subdomain();
	$template_data_ref->{current_link} = $request_ref->{current_link};
	$template_data_ref->{sort_by} = $sort_by;

	# Query from search form: display a link back to the search form
	if (defined($request_ref->{current_link}) && $request_ref->{current_link} =~ /action=process/) {
		$template_data_ref->{current_link_query_edit} = $request_ref->{current_link};
		$template_data_ref->{current_link_query_edit} =~ s/action=process/action=display/;
	}

	$template_data_ref->{count} = $count;

	if ($count > 0) {

		# For API queries, if the request specified a value for the fields parameter, return only the fields listed
		# For non API queries with user preferences, we need to add attributes
		# For non API queries, we need to compute attributes for personal search
		my $fields;
		if (not defined $request_ref->{api}) {
			$fields = "code,product_display_name,url,image_front_small_url,attribute_groups";
		}
		else {
			$fields = single_param('fields') || 'all';
		}

		my $customized_products_ref = [];

		for my $product_ref (@{$request_ref->{structured_response}{products}}) {

			# remove some debug info
			delete $product_ref->{additives};
			delete $product_ref->{additives_prev};
			delete $product_ref->{additives_next};

			# For non API queries, we will display the products in a template (this is for SEO, before personal search products are displayed through Javascript)
			if (not defined $request_ref->{api}) {
				my $product_display_name = $product_ref->{product_display_name} // '';
				# Prevent the quantity "750 g" to be split on two lines
				$product_display_name =~ s/(.*) (.*?)/$1\&nbsp;$2/;

				push @{$template_data_ref->{structured_response_products}},
					{
					code => $product_ref->{code},
					product_name => $product_display_name,
					img => $product_ref->{image_front_small_html},
					url => $product_ref->{product_url_path},
					};
			}

			my $customized_product_ref = customize_response_for_product($request_ref, $product_ref, $fields);

			push @{$customized_products_ref}, $customized_product_ref;
		}

		$request_ref->{structured_response}{products} = $customized_products_ref;

		# Disable nested ingredients in ingredients field (bug #2883)

		# 2021-02-25: we now store only nested ingredients, flatten them if the API is <= 1

		if ((defined $request_ref->{api_version}) and ($request_ref->{api_version} <= 1)) {

			for my $product_ref (@{$request_ref->{structured_response}{products}}) {
				if (defined $product_ref->{ingredients}) {

					flatten_sub_ingredients($product_ref);

					foreach my $ingredient_ref (@{$product_ref->{ingredients}}) {
						# Delete sub-ingredients, keep only flattened ingredients
						exists $ingredient_ref->{ingredients} and delete $ingredient_ref->{ingredients};
					}
				}
			}
		}

		# Compute data needed for the template to display the search results
		if (not defined $request_ref->{api}) {

			# Show a download link only for search queries (and not for the home page of facets)

			if ($request_ref->{search}) {
				$request_ref->{current_link_query_download} = $request_ref->{current_link};
				if ($request_ref->{current_link} =~ /\?/) {
					$request_ref->{current_link_query_download} .= "&download=on";
				}
				else {
					$request_ref->{current_link_query_download} .= "?download=on";
				}
			}

			$template_data_ref->{current_link_query_download} = $request_ref->{current_link_query_download};
			$template_data_ref->{export_limit} = $export_limit;

			if ($log->is_debug()) {
				my $debug_log = "search - count: $count";
				defined $request_ref->{search} and $debug_log .= " - request_ref->{search}: " . $request_ref->{search};
				defined $request_ref->{tagid2} and $debug_log .= " - tagid2 " . $request_ref->{tagid2};
				$log->debug($debug_log);
			}

			if (    (not defined $request_ref->{search})
				and ($count >= 5)
				and (not defined $request_ref->{tagid2})
				and (not defined $request_ref->{product_changes_saved}))
			{
				$template_data_ref->{explore_products} = 'true';
				my $nofollow = '';
				if (defined $request_ref->{tagid}) {
					# Prevent crawlers from going too deep in facets #938:
					# Make the 2nd facet level "nofollow"
					$nofollow = ' rel="nofollow"';
				}

				my @current_drilldown_fields = @ProductOpener::Config::drilldown_fields;
				if ($request_ref->{country} eq 'en:world') {
					unshift(@current_drilldown_fields, "countries");
				}

				foreach my $newtagtype (@current_drilldown_fields) {

					# Eco-score: currently only for moderators

					if ($newtagtype eq 'environmental_score') {
						next if not(feature_enabled("environmental_score"));
					}

					push @{$template_data_ref->{current_drilldown_fields}},
						{
						current_link => get_owner_pretty_path($Owner_id) . $request_ref->{current_link},
						tag_type_plural => $tag_type_plural{$newtagtype}{$lc},
						nofollow => $nofollow,
						tagtype => $newtagtype,
						};
				}
			}

			$template_data_ref->{separator_before_colon} = separator_before_colon($lc);
			$template_data_ref->{request} = $request_ref;
			$template_data_ref->{page_count} = $page_count;
			$template_data_ref->{page_limit} = $limit;
			$template_data_ref->{page} = $page;
			$template_data_ref->{current_link} = $request_ref->{current_link};
			$template_data_ref->{pagination} = display_pagination($request_ref, $count, $limit, $page);
		}
	}

	# if cc and/or lc have been overridden, change the relative paths to absolute paths using the new subdomain

	if ($request_ref->{subdomain} ne $request_ref->{original_subdomain}) {
		$log->debug(
			"subdomain not equal to original_subdomain, converting relative paths to absolute paths",
			{subdomain => $request_ref->{subdomain}, original_subdomain => $request_ref->{original_subdomain}}
		) if $log->is_debug();
		my $formatted_subdomain = $request_ref->{formatted_subdomain};
		$html =~ s/(href|src)=("\/)/$1="$formatted_subdomain\//g;
	}

	my $preferences_text = sprintf(lang("classify_the_d_products_below_according_to_your_preferences"), $page_count);

	my $products_json = '[]';

	if (defined $request_ref->{structured_response}{products}) {
		# We indent the JSON in the generated HTML so that we can easily see diffs in integration tests outputs
		$products_json = $json_indent->encode($request_ref->{structured_response}{products});
	}

	my $contributor_prefs_json = $json->encode(
		{
			display_barcode => $User{display_barcode},
			edit_link => $User{edit_link},
		}
	);

	$request_ref->{scripts} .= <<JS
<script type="text/javascript">
var page_type = "products";
var default_preferences = $options{attribute_default_preferences_json};
var preferences_text = "$preferences_text";
var contributor_prefs = $contributor_prefs_json;
var products = $products_json;
var product_type = "$options{product_type}";
</script>
JS
		;

	$request_ref->{scripts} .= <<JS
<script src="$static_subdomain/js/dist/product-preferences.js"></script>
<script src="$static_subdomain/js/dist/product-search.js"></script>
JS
		;

	$request_ref->{initjs} .= <<JS
display_user_product_preferences("#preferences_selected", "#preferences_selection_form", function () {
	rank_and_display_products("#search_results", products, contributor_prefs);
});
rank_and_display_products("#search_results", products, contributor_prefs);
JS
		;

	my $search_terms = '';
	if (defined single_param('search_terms')) {
		$search_terms = remove_tags_and_quote(decode utf8 => single_param('search_terms'));
		# Normalize possible barcodes using GS1-aware normalizer so inputs like
		# GS1 element strings, GS1 Digital Link URIs, or UPC12 get converted
		# to canonical GTIN/EAN forms before validation.
		my ($normalized_code, undef) = normalize_code($search_terms);
		if (defined $normalized_code && is_valid_code($normalized_code)) {
			$template_data_ref->{code} = $search_terms;    # use original input to support additional AIs
			my $add_product_message = f_lang("f_add_product_to_our_database", {barcode => $normalized_code});
			$template_data_ref->{add_product_message} = $add_product_message;
		}
	}

	process_template('web/common/includes/list_of_products.tt.html', $template_data_ref, \$html)
		|| return "template error: " . $tt->error();
	return $html;
}

sub estimate_result_count ($request_ref, $query_ref, $cache_results_flag) {
	my $count;
	my $err;

	$log->debug("Counting MongoDB documents for query", {query => $query_ref}) if $log->is_debug();
	# test if query_ref is empty
	if (single_param('no_count')) {
		# Skip the count if it is not needed
		# e.g. for some API queries
		$log->debug("no_count is set, skipping count") if $log->is_debug();
	}
	elsif (keys %{$query_ref} > 0) {
		#check if count results is in cache
		my $key_count = generate_query_cache_key("search_products_count", $query_ref, $request_ref);
		$log->debug("MongoDB query key - search_products_count", {key => $key_count}) if $log->is_debug();
		defined $request_ref->{data_debug} or $request_ref->{data_debug} = init_data_debug();
		$count = get_cache_results($key_count, \$request_ref->{data_debug});
		if (not defined $count) {

			$log->debug("count not in cache for query", {key => $key_count}) if $log->is_debug();

			# Count queries are very expensive, if possible, execute them on the postgres cache
			if (can_use_off_query(\$request_ref->{data_debug})) {
				$request_ref->{data_debug} .= "count tags using off_query\n";
				set_request_stats_time_start($request_ref->{stats}, "off_query_count_tags_query");
				$count = execute_count_tags_query($query_ref);
				set_request_stats_time_end($request_ref->{stats}, "off_query_count_tags_query");
			}

			if (not defined $count) {
				set_request_stats_time_start($request_ref->{stats}, "mongodb_query_count");
				$count = execute_query(
					sub {
						$log->debug("count_documents on complete products collection", {key => $key_count})
							if $log->is_debug();
						$request_ref->{data_debug} .= "count_documents using MongoDB\n";
						return get_products_collection(get_products_collection_request_parameters($request_ref))
							->count_documents($query_ref);
					}
				);
				set_request_stats_time_end($request_ref->{stats}, "mongodb_query_count");
				$err = $@;
				if ($err) {
					$log->warn("MongoDB error during count", {error => $err}) if $log->is_warn();
				}
			}

			if ((defined $count) and $cache_results_flag) {
				$log->debug("count query complete, setting cache", {key => $key_count, count => $count})
					if $log->is_debug();
				set_cache_results($key_count, $count, \$request_ref->{data_debug});
			}
		}
		else {
			# Cached result
			$log->debug("count in cache for query", {key => $key_count, count => $count})
				if $log->is_debug();
		}
	}
	else {
		# if query_ref is empty (root URL world.openfoodfacts.org) use estimated_document_count for better performance
		set_request_stats_time_start($request_ref->{stats}, "mongodb_estimated_document_count");
		$count = execute_query(
			sub {
				$log->debug("empty query_ref, use estimated_document_count fot better performance", {})
					if $log->is_debug();
				$request_ref->{data_debug} .= "estimated_document_count using MongoDB\n";
				return get_products_collection(get_products_collection_request_parameters($request_ref))
					->estimated_document_count();
			}
		);
		set_request_stats_time_end($request_ref->{stats}, "mongodb_estimated_document_count");
		$err = $@;
	}
	$log->debug("Count query done", {error => $err, count => $count}) if $log->is_debug();

	return $count;
}

=head2 display_pagination( $request_ref , $count , $limit , $page )

This function is used for page navigation and gets called when there is more
than one page of products.  The URL can be different, either page=<number> , or
/<number> . page=<number> is used for search queries. /<number> is used for
facets.

=cut

sub display_pagination ($request_ref, $count, $limit, $page) {

	my $html_pages = '';

	$log->debug("PAGINATION: START\n", {count => $count, limit => $limit, page => $page}) if $log->is_debug();

	my $nb_pages = int(($count - 1) / $limit) + 1;

	my $current_link = $request_ref->{current_link};
	if (not defined $current_link) {
		$current_link = $request_ref->{world_current_link};
	}
	$log->debug("PAGINATION: READY\n") if $log->is_debug();
	my $canon_rel_url = $request_ref->{canon_rel_url} // "UNDEF";
	$log->debug("PAGINATION: current_link: $current_link - canon_rel_url: $canon_rel_url\n") if $log->is_debug();

	$log->debug("current link", {current_link => $current_link}) if $log->is_debug();

	my $next_page_url;

	# To avoid robots to query and index too many pages,
	# make links to subsequent pages nofollow for list of tags (not lists of products)
	my $nofollow = '';
	if (defined $request_ref->{groupby_tagtype}) {
		$nofollow = ' nofollow';
	}

	if ((($nb_pages > 1) and (defined $current_link)) and (not defined $request_ref->{product_changes_saved})) {

		my $prev = '';
		my $next = '';
		my $skip = 0;

		for (my $i = 1; $i <= $nb_pages; $i++) {
			if ($i == $page) {
				$html_pages .= '<li class="current"><a href="">' . $i . '</a></li>';
				$skip = 0;
			}
			else {

				# do not show 5425423 pages...

				if (($i > 3) and ($i <= $nb_pages - 3) and (($i > $page + 3) or ($i < $page - 3))) {
					$html_pages .= "<unavailable>";
				}
				else {

					my $link;

					if ($current_link !~ /\?/) {
						$link = $current_link;
						# check if groupby_tag is used
						if ($i > 1) {
							$link .= "/$i";
						}
						if ($link eq '') {
							$link = "/";
						}
						if (defined $request_ref->{sort_by}) {
							$link .= "?sort_by=" . $request_ref->{sort_by};
						}
					}
					else {
						$link = $current_link . "&page=$i";

						# issue 2010: the limit, aka page_size is not persisted through the navigation links from some workflows,
						# so it is lost on subsequent pages
						if (defined $limit && $link !~ /page_size/) {
							$log->debug("Using limit " . $limit) if $log->is_debug();
							$link .= "&page_size=" . $limit;
						}
						if (defined $request_ref->{sort_by}) {
							$link .= "&sort_by=" . $request_ref->{sort_by};
						}
					}

					$html_pages .= '<li><a href="' . $link . '">' . $i . '</a></li>';

					if ($i == $page - 1) {
						$prev = '<li><a href="' . $link . '" rel="prev$nofollow">' . lang("previous") . '</a></li>';
					}
					elsif ($i == $page + 1) {
						$next = '<li><a href="' . $link . '" rel="next$nofollow">' . lang("next") . '</a></li>';
						$next_page_url = $link;
					}
				}
			}
		}

		$html_pages =~ s/(<unavailable>)+/<li class="unavailable">&hellip;<\/li>/g;

		$html_pages
			= '<ul id="pages" class="pagination">'
			. "<li class=\"unavailable\">"
			. lang("pages") . "</li>"
			. $prev
			. $html_pages
			. $next
			. "<li class=\"unavailable\">("
			. sprintf(lang("d_products_per_page"), $limit)
			. ")</li>"
			. "</ul>\n";
	}

	return $html_pages;
}

sub search_and_export_products ($request_ref, $query_ref, $sort_by) {

	my $format = "csv";
	if ((defined $request_ref->{format}) and ($request_ref->{format} eq "xlsx")) {
		$format = $request_ref->{format};
	}

	add_params_and_filters_to_query($request_ref, $query_ref);

	$log->debug("search_and_export_products - MongoDB query", {format => $format, query => $query_ref})
		if $log->is_debug();

	my $max_count = $export_limit;

	# Allow admins to change the export limit
	if (($request_ref->{admin}) and (defined single_param("export_limit"))) {
		$max_count = single_param("export_limit");
	}

	my $args_ref = {
		cc => $request_ref->{cc},    # used to localize Environmental-Score fields
		format => $format,
		filehandle => \*STDOUT,
		filename => "openfoodfacts_export." . $format,
		send_http_headers => 1,
		query => $query_ref,
		max_count => $max_count,
		export_computed_fields => 1,
		export_canonicalized_tags_fields => 1,
	};

	# Extra parameters
	foreach my $parameter (qw(fields extra_fields separator)) {
		if (defined $request_ref->{$parameter}) {
			$args_ref->{$parameter} = $request_ref->{$parameter};
		}
	}

	my $count = export_csv($args_ref);

	my $html = '';

	if ((not defined $count) or ($count < 0)) {
		$html .= "<p>" . lang("error_database") . "</p>";
	}
	elsif ($count == 0) {
		# No products found: export_csv already sent headers,
		# so we must Not render an HTML page.
		return;
	}
	elsif ($count > $max_count) {
		$html .= "<p>" . sprintf(lang("error_too_many_products_to_export"), $count, $export_limit) . "</p>";
	}
	else {
		# export_csv has already output HTTP headers and the export file, we can return
		return;
	}

	# Display an error message

	$html .= search_permalink($request_ref);

	$request_ref->{title} = lang("search_results");
	$request_ref->{content_ref} = \$html;
	display_page($request_ref);
	return;
}

@search_series = (qw/organic fairtrade with_sweeteners default/);

my %search_series_colors = (
	default => {r => 0, g => 0, b => 255},
	organic => {r => 0, g => 212, b => 0},
	fairtrade => {r => 255, g => 102, b => 0},
	with_sweeteners => {r => 0, g => 204, b => 255},
);

my %nutrition_grades_colors = (
	a => {r => 0, g => 255, b => 0},
	b => {r => 255, g => 255, b => 0},
	c => {r => 255, g => 102, b => 0},
	d => {r => 255, g => 1, b => 128},
	e => {r => 255, g => 0, b => 0},
	unknown => {r => 128, g => 128, b => 128},
);

# Return the path (list of nodes) to the search field

# field name from the search form
# it can be:
# - a nutrient id like "saturated-fat"
# - a direct field like ingredients_n
# - an indirect field like packagings_materials.all.weight_100g

sub is_valid_search_graph_field ($field) {

	$field //= '';

	# Empty / missing axis is never valid
	if ($field eq '') {
		return builtin::false();
	}

	# Bare "folksonomy" without a property is not valid (form sends
	# axis_x=folksonomy + axis_x_folksonomy_property=...)
	if ($field eq 'folksonomy') {
		return builtin::false();
	}

	# Folksonomy Engine property, e.g. folksonomy.manufacturer_suggested_retail_price:eu:eur
	if ($field =~ /^folksonomy\.(.+)$/) {
		my $property = $1;
		# Require a non-empty property without whitespace or angle brackets (XSS / injection safety)
		if (($property ne '') and ($property !~ /[\s<>"']/) and (length($property) <= 300)) {
			return builtin::true();
		}
		return builtin::false();
	}

	# Allow-listed direct fields
	if (   ($field =~ /_n$/)
		or ($field eq "product_quantity")
		or ($field eq "nova_group")
		or ($field eq "environmental_score_score")
		or ($field eq "forest_footprint"))
	{
		# Restrict characters to avoid MongoDB dot-notation / operator injection
		if ($field =~ /^[A-Za-z0-9_-]+$/) {
			return builtin::true();
		}
		return builtin::false();
	}

	# Packaging fields: packagings_materials.<material>.<subfield>
	if ($field =~ /^packagings_materials\.([^.]+)\.([^.]+)$/) {
		my ($material, $subfield) = ($1, $2);
		if (    ($material =~ /^(all|[A-Za-z0-9_:+-]+)$/)
			and ($subfield =~ /^(weight|weight_100g|weight_percent)$/))
		{
			return builtin::true();
		}
		return builtin::false();
	}

	# Other fields are assumed to be nutrient ids (e.g. "sugars", "saturated-fat").
	# Nutrient ids only contain lowercase letters, digits and dashes.
	if ($field =~ /^[a-z0-9-]+$/) {
		return builtin::true();
	}

	return builtin::false();
}

=head2 validate_graph_axes ($graph_ref)

Validate the graph axis parameters before running any MongoDB query or rendering a graph.

Returns a plain-text error message (empty string if valid) so callers can display a
user-friendly message instead of dying on an empty / invalid field
(see https://github.com/openfoodfacts/openfoodfacts-server/issues/5607).

Note: the returned string is plain text and may contain translated content.
Callers must HTML-escape it (e.g. with encode_entities() / escapeHTML())
before interpolating it into HTML, and use the appropriate escaper for any
other output context.

=cut

sub validate_graph_axes ($graph_ref) {

	my $axis_x = $graph_ref->{"axis_x"} // '';
	my $axis_y = $graph_ref->{"axis_y"} // '';

	if (not is_valid_search_graph_field($axis_x)) {
		my $message = lang("search_graph_missing_axis_x");
		return $message;
	}

	# axis_y is optional (histogram when empty or 'products_n'), but must be valid if set
	if (($axis_y ne '') and ($axis_y ne 'products_n') and (not is_valid_search_graph_field($axis_y))) {
		my $message = lang("search_graph_invalid_axis_y");
		return $message;
	}

	return '';
}

sub get_search_field_path_components ($field) {
	$field //= '';
	# Missing / invalid axis: return an empty path so deep_get() safely returns undef
	# instead of building a bogus ("nutrition", ..., "", "value") path.
	if (not is_valid_search_graph_field($field)) {
		return ();
	}
	my @fields;
	# direct fields
	if (   ($field =~ /_n$/)
		or ($field eq "product_quantity")
		or ($field eq "nova_group")
		or ($field eq "environmental_score_score"))
	{
		@fields = ($field);
	}
	# indirect fields separated with the . character
	elsif ($field =~ /\./) {
		@fields = split(/\./, $field);
	}
	# forest footprint
	elsif ($field eq "forest_footprint") {
		@fields = ('forest_footprint_2026', 'total_footprint_per_kg');
	}
	# we assume other fields are nutrients ids
	else {
		@fields = ("nutrition", "aggregated_set", "nutrients", $field, "value");
	}
	return @fields;
}

=head2 get_search_field_title_and_details ($field)

Given a search field name, return the title, unit, unit2 and allow_decimals details

=head3 Arguments

=head4 $field

Search field name

=head3 Returns

=head4 $title

Title to display for the field

=head4 $unit Unit to display after the title

For nutrients, includes "per 100g" information

=head4 $unit2 Unit to display in the tooltip for each product

Does not include "per 100g" information (already displayed in the tooltip above all nutrients)

=head4 $allow_decimals Whether decimals are allowed for the field

=cut

sub get_search_field_title_and_details ($field) {

	$field //= '';

	my ($title, $unit, $unit2, $allow_decimals) = ('', '', '', '');

	# Missing / invalid axis: return empty details instead of querying taxonomies
	# with an empty id (see issue #5607).
	if (not is_valid_search_graph_field($field)) {
		return ($title, $unit, $unit2, $allow_decimals);
	}

	if ($field eq 'additives_n') {
		$allow_decimals = "allowDecimals:false,\n";
		$title = lang("number_of_additives");
	}
	elsif ($field eq "forest_footprint") {
		$allow_decimals = "allowDecimals:true,\n";
		$title = lang($field);
	}
	elsif ($field =~ /_n$/) {
		$allow_decimals = "allowDecimals:false,\n";
		$title = lang($field . "_s");
	}
	elsif ($field eq "product_quantity") {
		$allow_decimals = "allowDecimals:false,\n";
		$title = lang("quantity");
		$unit = ' (g)';
		$unit2 = 'g';
	}
	elsif ($field eq "nova_group") {
		$allow_decimals = "allowDecimals:false,\n";
		$title = lang("nova_groups_s");
	}
	elsif ($field eq "environmental_score_score") {
		$allow_decimals = "allowDecimals:false,\n";
		$title = lang("environmental_score_score");
	}
	elsif ($field =~ /^packagings_materials\.([^.]+)\.([^.]+)$/) {
		my $material = $1;
		my $subfield = $2;
		$title = lang("packaging") . ' – ';
		if ($material eq "all") {
			$title .= lang("packagings_materials_all");
		}
		else {
			$title .= display_taxonomy_tag($lc, "packaging_materials", $material);
		}
		$title .= ' – ' . lang($subfield);
		if ($subfield =~ /_percent$/) {
			$unit = ' %';
			$unit2 = '%';
		}
		elsif ($subfield =~ /_100g$/) {
			$unit = ' (g/100g)';
			$unit2 = 'g/100g';
		}
		else {
			$unit = ' (g)';
			$unit2 = 'g';
		}
	}
	elsif ($field =~ /^folksonomy\.(.+)$/) {
		$allow_decimals = "allowDecimals:true,\n";
		$title = $1;
	}
	else {
		$title = display_taxonomy_tag($lc, "nutrients", "zz:" . $field);
		$unit2 = get_property("nutrients", "zz:" . $field, "unit:en") // 'g';
		$unit = " (" . $unit2 . " " . lang("nutrition_data_per_100g") . ")";
		$unit =~ s/\&nbsp;/ /g;
	}

	return ($title, $unit, $unit2, $allow_decimals);
}

# Escape already encoded JSON/JS that will be embedded in an inline <script> element:
# "<" is escaped so that "</script>" cannot close the element early.
sub _escape_inline_js ($encoded) {
	$encoded =~ s/</\\u003c/g;
	return $encoded;
}

# Encode a value as a JavaScript string literal that is also safe to embed in an inline
# <script> element: JSON encoding escapes quotes, backslashes and control characters, and
# escaping "<" prevents "</script>" from closing the element early.
sub _encode_for_inline_js ($value) {
	return _escape_inline_js($json->encode($value // ''));
}

# Encode a plain-text label (graph title, axis title, category, series name) for a
# Highcharts text option that is embedded in an inline <script> element.
# Highcharts parses HTML markup in text options, so markup characters must be encoded as
# HTML entities first (otherwise e.g. "fat<salt" is rendered as "fat"). "&" is encoded as
# well so that a literal input like "&lt;b&gt;" is not turned into markup. JSON encoding
# then makes the value safe to embed in the inline <script> element.
sub _encode_for_highcharts_text ($value) {
	return _encode_for_inline_js(encode_entities($value // '', '<>&"'));
}

=head2 display_scatter_plot ($graph_ref, $products_ref)

Called by search_and_graph_products() to display a scatter plot of products on 2 axis

=head3 Arguments

=head4 $graph_ref

Options for the graph, set by /cgi/search.pl

=head4 $products_ref

List of search results from search_and_graph_products()

=cut

sub display_scatter_plot ($graph_ref, $products_ref, $request_ref) {

	my @products = @{$products_ref};
	my $count = scalar @products;

	my $html = '';

	my %axis_details = ();
	my %min = ();    # Minimum for the axis, 0 except -15 for Nutri-Score score
	my %fields = ();    # fields path components for each axis, to use with deep_get()

	foreach my $axis ("x", "y") {
		# Set the titles and details of each axis
		my $field = $graph_ref->{"axis_" . $axis} // '';
		my ($title, $unit, $unit2, $allow_decimals) = get_search_field_title_and_details($field);
		$axis_details{$axis} = {
			title => $title,
			unit => $unit,
			unit2 => $unit2,
			allow_decimals => $allow_decimals,
		};

		# Set the minimum value for the axis (0 in most cases, except for Nutri-Score)
		$min{$axis} = 0;

		if (($field // '') =~ /^nutrition-score/) {
			$min{$axis} = -15;
		}

		# Store the field path components
		$fields{$field} = [get_search_field_path_components($field)];
	}

	my %nutrients = ();

	my $i = 0;

	my %series = ();
	my %series_n = ();

	foreach my $axis ('x', 'y') {
		# Store the field path components so that we can use them with deep_get() when going through the products
		my $field = $graph_ref->{"axis_" . $axis} // '';
		$fields{$field} = [get_search_field_path_components($field)];
	}

	# Go through all products first so that we can get the min for each axis

	foreach my $product_ref (@products) {

		# Gather the data for the 2 axis

		my %data;

		foreach my $axis ('x', 'y') {

			my $field = $graph_ref->{"axis_" . $axis} // '';
			my $value = deep_get($product_ref, @{$fields{$field}});

			# For nutrients except energy-kcal, convert to the default nutrient unit
			if ((defined $value) and (($fields{$field}[0] // '') eq "nutrition") and (($field // '') !~ /energy-kcal/))
			{
				$value = g_to_unit($value, (get_property("nutrients", "zz:$field", "unit:en") // 'g'));
			}

			if (defined $value) {
				# If the value seems to use a , as decimal separator, convert it to a .
				$value =~ s/(\d),(\d)/$1.$2/;
				$value = $value + 0;    # Make sure the value is a number
			}

			$data{$axis} = $value;
		}

		# Keep only products that have known values for both x and y
		if ((not defined $data{x}) or (not defined $data{y})) {
			$log->debug("Skipping product with unknown values ", {data => \%data}) if $log->is_debug();
			next;
		}

		# Add values to stats, and set min axis
		foreach my $axis ('x', 'y') {
			my $field = $graph_ref->{"axis_" . $axis} // '';
			add_product_value_to_stats(\%nutrients, $field, $data{$axis});
		}

		# Identify the series id
		my $seriesid = 0;
		# series value, we start high for first series
		# and second series value will have s / 10, etc.
		my $s = 1000000;

		# default, organic, fairtrade, with_sweeteners
		# order: organic, organic+fairtrade, organic+fairtrade+sweeteners, organic+sweeteners, fairtrade, fairtrade + sweeteners
		#

		# Colors for nutrition grades
		if ($graph_ref->{"series_nutrition_grades"}) {
			if (defined $product_ref->{"nutrition_grade_fr"}) {
				$seriesid = $product_ref->{"nutrition_grade_fr"};
			}
			else {
				$seriesid = 'unknown';
			}
		}
		else {
			# Colors for labels and labels combinations
			foreach my $series (@search_series) {
				# Label?
				if ($graph_ref->{"series_$series"}) {
					if (defined lang("search_series_${series}_label")) {
						if (has_tag($product_ref, "labels", 'en:' . lc($Lang{"search_series_${series}_label"}{en}))) {
							$seriesid += $s;
						}
						else {
						}
					}

					if ($product_ref->{$series}) {
						$seriesid += $s;
					}
				}

				if (($series eq 'default') and ($seriesid == 0)) {
					$seriesid += $s;
				}
				$s = $s / 10;
			}
		}

		$series{$seriesid} = $series{$seriesid} // '';

		# product_name is inserted into the HTML tooltip (useHTML: true), so markup
		# characters must be escaped. img is intentional HTML and must stay untouched.
		$data{product_name}
			= defined $product_ref->{product_name}
			? encode_entities($product_ref->{product_name}, '<>&"')
			: undef;
		$data{url} = $request_ref->{formatted_subdomain} . product_url($product_ref->{code});
		$data{img} = display_image($product_ref, "front", $request_ref->{lc}, $thumb_size);

		# create data entry for series
		defined $series{$seriesid} or $series{$seriesid} = '';
		# the product data (including the product name) is embedded in an inline script:
		# escape "<" so that a name containing "</script>" cannot close the script element
		$series{$seriesid} .= _escape_inline_js($json_utf8->encode(\%data)) . ',';
		# count entries / series
		defined $series_n{$seriesid} or $series_n{$seriesid} = 0;
		$series_n{$seriesid}++;
		$i++;

	}

	foreach my $axis ("x", "y") {
		# Set the titles and details of each axis
		my $field = $graph_ref->{"axis_" . $axis} // '';
		my ($title, $unit, $unit2, $allow_decimals) = get_search_field_title_and_details($field);
		$axis_details{$axis} = {
			title => $title,
			unit => $unit,
			unit2 => $unit2,
			allow_decimals => $allow_decimals,
		};

		# Set the minimum value for the axis (0 in most cases, except for Nutri-Score)
		$min{$axis} = 0;

		if (($field // '') =~ /^nutrition-score/) {
			$min{$axis} = -15;
		}
		elsif (($field // '') =~ /^folksonomy\./) {
			$min{$axis} = $nutrients{$field}{min} // 0;
		}
	}

	my $series_data = '';
	my $legend_title = '';

	# Colors for nutrition grades
	if ($graph_ref->{"series_nutrition_grades"}) {

		my $title_text = lang("nutrition_grades_p");
		my $title_text_js = _encode_for_highcharts_text($title_text);
		$legend_title = <<JS
title: {
style: {"text-align" : "center"},
text: $title_text_js
},
JS
			;

		foreach my $nutrition_grade ('a', 'b', 'c', 'd', 'e', 'unknown') {
			my $title = uc($nutrition_grade);
			if ($nutrition_grade eq 'unknown') {
				$title = ucfirst(lang("unknown"));
			}
			my $r = $nutrition_grades_colors{$nutrition_grade}{r};
			my $g = $nutrition_grades_colors{$nutrition_grade}{g};
			my $b = $nutrition_grades_colors{$nutrition_grade}{b};
			my $seriesid = $nutrition_grade;
			$series_n{$seriesid} //= 0;
			my $series_name_js = _encode_for_highcharts_text(
				$title . ' : ' . $series_n{$seriesid} . ' ' . ($Lang{products}{$lc} // ''));
			$series_data .= <<JS
{
	name: $series_name_js,
	color: 'rgba($r, $g, $b, .9)',
	turboThreshold : 0,
	data: [ $series{$seriesid} ]
},
JS
				;
		}

	}
	else {
		# Colors for labels and labels combinations
		foreach my $seriesid (sort {$b <=> $a} keys %series) {
			$series{$seriesid} =~ s/,\n$//;

			# Compute the name and color

			my $remainingseriesid = $seriesid;
			my $matching_series = 0;
			my ($r, $g, $b) = (0, 0, 0);
			my $title = '';
			my $s = 1000000;
			foreach my $series (@search_series) {

				if ($remainingseriesid >= $s) {
					$title ne '' and $title .= ', ';
					$title .= lang("search_series_${series}");
					$r += $search_series_colors{$series}{r};
					$g += $search_series_colors{$series}{g};
					$b += $search_series_colors{$series}{b};
					$matching_series++;
					$remainingseriesid -= $s;
				}

				$s = $s / 10;
			}

			$log->debug(
				"rendering series colour as JavaScript",
				{
					seriesid => $seriesid,
					matching_series => $matching_series,
					s => $s,
					remainingseriesid => $remainingseriesid,
					title => $title
				}
			) if $log->is_debug();

			$r = int($r / $matching_series);
			$g = int($g / $matching_series);
			$b = int($b / $matching_series);    ## no critic (RequireLocalizedPunctuationVars)

			my $series_name_js = _encode_for_highcharts_text(
				$title . ' : ' . $series_n{$seriesid} . ' ' . ($Lang{products}{$lc} // ''));
			$series_data .= <<JS
{
	name: $series_name_js,
	color: 'rgba($r, $g, $b, .9)',
	turboThreshold : 0,
	data: [ $series{$seriesid} ]
},
JS
				;
		}
	}
	$series_data =~ s/,\n$//;

	my $legend_enabled = 'false';
	if (scalar keys %series > 1) {
		$legend_enabled = 'true';
	}

	my $sep = separator_before_colon($lc);

	# User supplied graph title and all other dynamic Highcharts text: Highcharts parses
	# HTML markup in text options and the chart is embedded in an inline <script>.
	my $graph_title_js = _encode_for_highcharts_text($graph_ref->{graph_title});
	my $subtitle_js
		= _encode_for_highcharts_text(
		($Lang{data_source}{$lc} // '') . $sep . ': ' . $request_ref->{formatted_subdomain});
	my $nutrition_data_per_100g_js = _encode_for_highcharts_text($Lang{nutrition_data_per_100g}{$lc});
	foreach my $axis ("x", "y") {
		$axis_details{$axis}{axis_title_js}
			= _encode_for_highcharts_text($axis_details{$axis}{title} . $axis_details{$axis}{unit});
		$axis_details{$axis}{tooltip_title_js}
			= _encode_for_highcharts_text($axis_details{$axis}{title} . $sep . ': ');
		$axis_details{$axis}{unit2_js} = _encode_for_highcharts_text(' ' . $axis_details{$axis}{unit2});
	}

	my $js = <<JS
        chart = new Highcharts.Chart({
            chart: {
                renderTo: 'container',
                type: 'scatter',
                zoomType: 'xy'
            },
			legend: {
				$legend_title
				enabled: $legend_enabled
			},
            title: {
                text: $graph_title_js
            },
            subtitle: {
                text: $subtitle_js
            },
            xAxis: {
				$axis_details{x}{allow_decimals}
				min:$min{x},
                title: {
                    enabled: true,
                    text: $axis_details{x}{axis_title_js}
                },
                startOnTick: true,
                endOnTick: true,
                showLastLabel: true
            },
            yAxis: {
				$axis_details{y}{allow_decimals}
				min:$min{y},
                title: {
                    text: $axis_details{y}{axis_title_js}
                }
            },
            tooltip: {
				useHTML: true,
				followPointer : false,
				stickOnContact: true,
				formatter: function() {
                    return '<a href="' + this.point.url + '">' + this.point.product_name + '<br>'
						+ this.point.img + '</a><br>'
						+ $nutrition_data_per_100g_js + ' :'
						+ '<br>' + $axis_details{x}{tooltip_title_js} + this.x + $axis_details{x}{unit2_js}
						+ '<br>' + $axis_details{y}{tooltip_title_js} + this.y + $axis_details{y}{unit2_js};
                }
			},

            plotOptions: {
                scatter: {
                    marker: {
                        radius: 5,
						symbol: 'circle',
                        states: {
                            hover: {
                                enabled: true,
                                lineColor: 'rgb(100,100,100)'
                            }
                        }
                    },
					tooltip : { followPointer : false, stickOnContact: true },
                    states: {
                        hover: {
                            marker: {
                                enabled: false
                            }
                        }
                    }
                }
            },
			series: [
				$series_data
			]
        });
JS
		;
	$request_ref->{initjs} .= $js;

	my $count_string = sprintf(lang("graph_count"), $count, $i);

	$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/dist/highcharts.js"></script>
SCRIPTS
		;

	$html .= <<HTML
<p>$count_string</p>
<div id="container" style="height: 400px"></div>

HTML
		;

	# Display stats

	# Currently displayed only as a nutrition table, so enabling only for OFF and OPFF
	# FIXME: should be converted to a simple table and not use display_nutrition_table

	if (($options{product_type} eq "food") or ($options{product_type} eq "pet_food")) {

		my $stats_ref = {};
		compute_stats_for_products($stats_ref, \%nutrients, $count, $i, 2, 'search');

		# We use knowledge panels to display nutrition facts for the result set

		my $panel_data_ref = data_to_display_nutrition_table($stats_ref, undef, $request_ref);

		$log->debug(
			"Computed stats for scatter plot",
			{stats_ref => $stats_ref, nutrients_ref => \%nutrients, data_to_display_nutrition_table => $panel_data_ref}
		) if $log->is_debug();

		create_panel_from_json_template("nutrition_facts_table",
			"api/knowledge-panels/health/nutrition/nutrition_facts_table.tt.json",
			$panel_data_ref, $stats_ref, $request_ref->{lc}, $request_ref->{cc}, $knowledge_panels_options_ref,
			$request_ref);

		$html .= display_knowledge_panel($stats_ref, $stats_ref->{"knowledge_panels_" . $request_ref->{lc}},
			"nutrition_facts_table");
	}

	return $html;
}

=head2 display_histogram ($graph_ref, $products_ref, $request_ref)

Called by search_and_graph_products() to display an histogram of products on 1 axis

=head3 Arguments

=head4 $graph_ref

Options for the graph, set by /cgi/search.pl

=head4 $products_ref

List of search results from search_and_graph_products()

=cut

sub display_histogram ($graph_ref, $products_ref, $request_ref) {

	my @products = @{$products_ref};
	my $count = @products;

	my $html = '';

	my %axis_details = ();
	my %min = ();    # Minimum for the axis, 0 except -15 for Nutri-Score score

	foreach my $axis ("x") {
		# Set the titles and details of each axis
		my $field = $graph_ref->{"axis_" . $axis} // '';
		my ($title, $unit, $unit2, $allow_decimals) = get_search_field_title_and_details($field);
		$axis_details{$axis} = {
			title => $title,
			unit => $unit,
			unit2 => $unit2,
			allow_decimals => $allow_decimals,
		};

		# Set the minimum value for the axis (0 in most cases, except for Nutri-Score)
		$min{$axis} = 0;

		if (($field // '') =~ /^nutrition-score/) {
			$min{$axis} = -15;
		}
	}

	$axis_details{"y"} = {
		title => lang("number_of_products"),
		allow_decimals => "allowDecimals:false,\n",
		unit => '',
		unit2 => '',
	};

	my $i = 0;

	my %series = ();
	my %series_n = ();
	my @all_values = ();

	my $min = 10000000000000;
	my $max = -10000000000000;

	my $field = $graph_ref->{"axis_x"} // '';
	my @fields = get_search_field_path_components($field);

	# Invalid / missing axis can happen with crafted URLs even if the form requires axis_x.
	# Bail out early with an empty string (caller shows the validation message).
	if (scalar @fields == 0) {
		return '';
	}

	foreach my $product_ref (@products) {

		my $value = deep_get($product_ref, @fields);

		# For nutrients except energy-kcal, convert to the default nutrient unit
		if ((defined $value) and (($fields[0] // '') eq "nutrition") and (($field // '') !~ /energy-kcal/)) {
			$value = g_to_unit($value, (get_property("nutrients", "zz:$field", "unit:en") // 'g'));
		}

		# Keep only products that have known values for both x and y
		if (not defined $value) {
			next;
		}

		$value = $value + 0;    # Make sure the value is a number

		if ($value < $min) {
			$min = $value;
		}
		if ($value > $max) {
			$max = $value;
		}

		# Identify the series id
		my $seriesid = 0;
		my $s = 1000000;

		# default, organic, fairtrade, with_sweeteners
		# order: organic, organic+fairtrade, organic+fairtrade+sweeteners, organic+sweeteners, fairtrade, fairtrade + sweeteners
		#

		foreach my $series (@search_series) {
			# Label?
			if ($graph_ref->{"series_$series"}) {
				if (defined lang("search_series_${series}_label")) {
					if (has_tag($product_ref, "labels", 'en:' . lc($Lang{"search_series_${series}_label"}{en}))) {
						$seriesid += $s;
					}
					else {
					}
				}

				if ($product_ref->{$series}) {
					$seriesid += $s;
				}
			}

			if (($series eq 'default') and ($seriesid == 0)) {
				$seriesid += $s;
			}
			$s = $s / 10;
		}

		push @all_values, $value;

		defined $series{$seriesid} or $series{$seriesid} = [];
		push @{$series{$seriesid}}, $value;

		defined $series_n{$seriesid} or $series_n{$seriesid} = 0;
		$series_n{$seriesid}++;
		$i++;

	}

	# define intervals

	$max += 0.0000000001;

	my @intervals = ();
	my $intervals = 10;
	my $interval = 1;
	if (defined single_param('intervals')) {
		$intervals = single_param('intervals');
		$intervals > 0 or $intervals = 10;
	}

	if ($i == 0) {
		return "";
	}
	elsif ($i == 1) {
		push @intervals, [$min, $max, "$min"];
	}
	else {
		if (($field =~ /_n$/) or ($field =~ /^nutrition-score/)) {
			$interval = 1;
			$intervals = 0;
			for (my $j = $min; $j <= $max; $j++) {
				push @intervals, [$j, $j, $j + 0.0];
				$intervals++;
			}
		}
		else {
			$interval = ($max - $min) / 10;
			for (my $k = 0; $k < $intervals; $k++) {
				my $mink = $min + $k * $interval;
				my $maxk = $mink + $interval;
				push @intervals,
					[$mink, $maxk, '>' . (sprintf("%.2e", $mink) + 0.0) . ' <' . (sprintf("%.2e", $maxk) + 0.0)];
			}
		}
	}

	$log->debug("hisogram for all 'i' values", {i => $i, min => $min, max => $max}) if $log->is_debug();

	my %series_intervals = ();
	my $categories = '';

	for (my $k = 0; $k < $intervals; $k++) {
		$categories .= _encode_for_highcharts_text($intervals[$k][2]) . ', ';
	}
	$categories =~ s/,\s*$//;

	foreach my $seriesid (keys %series) {
		$series_intervals{$seriesid} = [];
		for (my $k = 0; $k < $intervals; $k++) {
			$series_intervals{$seriesid}[$k] = 0;
			$log->debug("computing histogram", {k => $k, min => $intervals[$k][0], max => $intervals[$k][1]})
				if $log->is_debug();
		}
		foreach my $value (@{$series{$seriesid}}) {
			for (my $k = 0; $k < $intervals; $k++) {
				if (   ($value >= $intervals[$k][0]) and (($value < $intervals[$k][1]))
					or (($intervals[$k][1] == $intervals[$k][0])) and ($value == $intervals[$k][1]))
				{
					$series_intervals{$seriesid}[$k]++;
				}
			}
		}
	}

	my $series_data = '';

	foreach my $seriesid (sort {$b <=> $a} keys %series) {
		$series{$seriesid} =~ s/,\n$//;

		# Compute the name and color

		my $remainingseriesid = $seriesid;
		my $matching_series = 0;
		my ($r, $g, $b) = (0, 0, 0);
		my $title = '';
		my $s = 1000000;
		foreach my $series (@search_series) {

			if ($remainingseriesid >= $s) {
				$title ne '' and $title .= ', ';
				$title .= lang("search_series_${series}");
				$r += $search_series_colors{$series}{r};
				$g += $search_series_colors{$series}{g};
				$b += $search_series_colors{$series}{b};
				$matching_series++;
				$remainingseriesid -= $s;
			}

			$s = $s / 10;
		}

		$log->debug(
			"rendering series as JavaScript",
			{
				seriesid => $seriesid,
				matching_series => $matching_series,
				s => $s,
				remainingseriesid => $remainingseriesid,
				title => $title
			}
		) if $log->is_debug();

		$r = int($r / $matching_series);
		$g = int($g / $matching_series);
		$b = int($b / $matching_series);    ## no critic (RequireLocalizedPunctuationVars)

		my $series_name_js = _encode_for_highcharts_text($title);
		$series_data .= <<JS
			{
                name: $series_name_js,
				total: $series_n{$seriesid},
				shortname: $series_name_js,
                color: 'rgba($r, $g, $b, .9)',
				turboThreshold : 0,
                data: [
JS
			;
		$series_data .= join(',', @{$series_intervals{$seriesid}});

		$series_data .= <<JS
				]
            },
JS
			;
	}
	$series_data =~ s/,\n$//;

	my $legend_enabled = 'false';
	if (scalar keys %series > 1) {
		$legend_enabled = 'true';
	}

	my $sep = separator_before_colon($lc);

	# User supplied graph title and all other dynamic Highcharts text: Highcharts parses
	# HTML markup in text options and the chart is embedded in an inline <script>.
	my $graph_title_js = _encode_for_highcharts_text($graph_ref->{graph_title});
	my $subtitle_js
		= _encode_for_highcharts_text(
		($Lang{data_source}{$lc} // '') . $sep . ': ' . $request_ref->{formatted_subdomain});
	my $x_title_js = _encode_for_highcharts_text($axis_details{x}{title});
	my $x_unit_js = _encode_for_highcharts_text($axis_details{x}{unit});
	my $x_axis_title_js = _encode_for_highcharts_text($axis_details{x}{title} . $axis_details{x}{unit});
	my $y_title_js = _encode_for_highcharts_text($axis_details{y}{title});

	my $js = <<JS
        chart = new Highcharts.Chart({
            chart: {
                renderTo: 'container',
                type: 'column',
            },
			legend: {
				enabled: $legend_enabled,
				labelFormatter: function() {
              return this.name + ': ' + this.options.total;
			}
			},
            title: {
                text: $graph_title_js
            },
            subtitle: {
                text: $subtitle_js
            },
            xAxis: {
                title: {
                    enabled: true,
                    text: $x_axis_title_js
                },
				categories: [
					$categories
				]
            },
            yAxis: {

				$axis_details{y}{allow_decimals}
				min:0,
                title: {
                    text: $y_title_js
                },
				stackLabels: {
                enabled: true,
                style: {
                    fontWeight: 'bold',
                    color: (Highcharts.theme && Highcharts.theme.textColor) || 'gray'
                }
            }
            },
        tooltip: {
            headerFormat: '<b>' + $x_title_js + ' {point.key}</b><br>' + $x_unit_js + '<table>',
            pointFormat: '<tr><td style="color:{series.color};padding:0">{series.name}: </td>' +
                '<td style="padding:0"><b>{point.y}</b></td></tr>',
            footerFormat: '</table>Total: <b>{point.total}</b>',
            shared: true,
            useHTML: true,
			formatter: function() {
            var points='<table class="tip"><caption>' + $x_title_js + ' ' + this.x + '</b><br>' + $x_unit_js + '</caption><tbody>';
            //loop each point in this.points
            \$.each(this.points,function(i,point){
                points+='<tr><th style="color: '+point.series.color+'">'+point.series.name+': </th>'
                      + '<td style="text-align: right">'+point.y+'</td></tr>'
            });
            points+='<tr><th>Total: </th>'
            +'<td style="text-align:right"><b>'+this.points[0].total+'</b></td></tr>'
            +'</tbody></table>';
            return points;
			}

        },



            plotOptions: {
    column: {
        //pointPadding: 0,
        //borderWidth: 0,
        groupPadding: 0,
        shadow: false,
                stacking: 'normal',
                dataLabels: {
                    enabled: false,
                    color: (Highcharts.theme && Highcharts.theme.dataLabelsColor) || 'white',
                    style: {
                        textShadow: '0 0 3px black, 0 0 3px black'
                    }
                }
    }
            },
			series: [
				$series_data
			]
        });
JS
		;
	$request_ref->{initjs} .= $js;

	my $count_string = sprintf(lang("graph_count"), $count, $i);

	$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/dist/highcharts.js"></script>
SCRIPTS
		;

	$html .= <<HTML
<p>$count_string</p>
<div id="container" style="height: 400px"></div>
<p>&nbsp;</p>
HTML
		;

	return $html;

}

=head2 get_folksonomy_engine_properties_values_for_products ($properties_ref, $products_ref)

Given a list of Folksonomy Engine properties and a list of products, this function retrieves the property values for these products from Folksonomy Engine.
And filters out products that do not have values for all properties.

=head3 Arguments

=head4 $properties_ref

Reference to an array of Folksonomy Engine property ids

=head4 $products_ref

Reference to an array of product objects

=head3 Returns

Reference to an array of product objects that have values for all properties, with the property values added to the product objects.

=cut

sub get_folksonomy_engine_properties_values_for_products ($properties_ref, $products_ref) {

	# The Folksonomy Engine API currently cannot retrieve property values for specific products
	# so instead we retrieve all products with these properties, and then do the intersection

	# https://api.folksonomy.openfoodfacts.org/products?k=manufacturer_suggested_retail_price:eu:eur
	# [
	# {
	# product: "8806094724639",
	# k: "manufacturer_suggested_retail_price:eu:eur",
	# v: "862.05"
	# },
	# {
	# product: "8718819372134",
	# k: "manufacturer_suggested_retail_price:eu:eur",
	# v: "649"
	# }
	# ]

	my $ua = create_user_agent(timeout => 10);

	my %products_with_properties = ();
	foreach my $property (@{$properties_ref}) {

		my $url = $folksonomy_url . '/products?k=' . uri_escape($property);

		$log->debug("Retrieving Folksonomy Engine property values for products", {property => $property, url => $url})
			if $log->is_debug();

		my $response = $ua->get($url,);

		if (not $response->is_success) {

			$log->warn(
				"Could not retrieve Folksonomy Engine property values for products",
				{property => $property, status => $response->status_line}
			) if $log->is_warn();
			# If we can't retrieve the property values, return an empty products list
			return [];
		}

		# Decode the response body
		my $response_content = $response->decoded_content;

		my $decoded_json;
		my $json_decode_error;
		eval {
			$decoded_json = decode_json($response_content);
			1;
		} or do {
			$json_decode_error = $@;
			$log->error(
				"Could not decode Folksonomy Engine property values for products",
				{property => $property, error => $json_decode_error}
			) if $log->is_error();
			# If we can't decode the response, return an empty products list
			return [];
		};

		foreach my $entry (@{$decoded_json}) {
			my $product_code = $entry->{product};
			my $value = $entry->{v};

			$products_with_properties{$product_code} //= {};
			$products_with_properties{$product_code}->{$property} = $value;
		}
	}

	# Now filter products to keep only those that have values for all properties
	my @filtered_products = ();
	foreach my $product_ref (@{$products_ref}) {
		my $code = $product_ref->{code};
		my $has_all_properties = 1;
		foreach my $property (@{$properties_ref}) {
			if (   (not defined $products_with_properties{$code})
				or (not defined $products_with_properties{$code}->{$property}))
			{
				$has_all_properties = 0;
				last;
			}
		}
		if ($has_all_properties) {
			# Add the property values to the product object
			foreach my $property (@{$properties_ref}) {
				my $value = $products_with_properties{$code}->{$property};
				# We want a numeric value. Convert , to . if needed
				$value =~ s/,/./g;
				# If the value is not numeric, do not add the product
				$value =~ /^-?\d+(\.\d+)?$/ or next;
				deep_set($product_ref, "folksonomy", $property, $value);
			}
			push @filtered_products, $product_ref;
		}
	}

	return \@filtered_products;
}

=head2 search_and_graph_products ($request_ref, $query_ref, $graph_ref)

Called by /cgi/search.pl to search products and display them in a graph

This function prepares the search query and retrieves products from MongoDB.

If one or two axis are Folksonomy Engine properties, it will get the values from Folksonomy Engine.

It then calls display_histogram() or display_scatter_plot() to render the graph.

=head3 Arguments

=head4 $request_ref

Request parameters from /cgi/search.pl

=head4 $query_ref

Search query to retrieve products from MongoDB

=head4 $graph_ref

Options for the graph, set by /cgi/search.pl

=cut

sub search_and_graph_products ($request_ref, $query_ref, $graph_ref) {

	# Defense in depth for https://github.com/openfoodfacts/openfoodfacts-server/issues/5607 :
	# never run a graph query with a missing / invalid axis, return a user-friendly message instead.
	my $axes_error = validate_graph_axes($graph_ref);
	if ($axes_error ne '') {
		my $html = search_permalink($request_ref);
		# HTML context: escape the message (plain text, may contain translations).
		# See https://github.com/openfoodfacts/openfoodfacts-server/pull/14731
		$html .= '<div class="alert-box alert">' . encode_entities($axes_error) . '</div>';
		$log->warn("invalid graph axis", {graph => $graph_ref}) if $log->is_warn();
		return $html;
	}

	add_params_and_filters_to_query($request_ref, $query_ref);

	my $cursor;

	$log->debug("retrieving products from MongoDB to display them in a graph") if $log->is_debug();

	if ($request_ref->{admin}) {
		$log->debug("Executing MongoDB query", {query => $query_ref}) if $log->is_debug();
	}

	# Limit the fields we retrieve from MongoDB
	my $fields_ref = {};

	if (($graph_ref->{axis_y} // '') ne 'products_n') {

		$fields_ref = {
			lc => 1,
			code => 1,
			product_name => 1,
			"product_name_$lc" => 1,
			labels_tags => 1,
			images => 1,
		};

		# For the producer platform, we also need the owner
		if ((defined $server_options{private_products}) and ($server_options{private_products})) {
			$fields_ref->{owner} = 1;
		}
	}

	# Add fields for the axis
	foreach my $axis ('x', 'y') {
		my $field = $graph_ref->{"axis_$axis"} // '';
		# If the field starts with folksonomy. , we will get the values from Folksonomy Engine as they are not in MongoDB
		next if (($field // '') =~ /^folksonomy\.(.+)$/);
		# histogram has no axis_y value, or it is 'products_n'
		next
			if ($axis eq 'y')
			and ((not defined $graph_ref->{axis_y})
			or (($graph_ref->{axis_y} // '') eq '')
			or (($graph_ref->{axis_y} // '') eq 'products_n'));
		# Skip invalid fields (validated above, but be defensive against direct sub calls)
		next if (not is_valid_search_graph_field($field));
		# Get the field path components
		my @fields = get_search_field_path_components($field);
		next if (scalar @fields == 0);
		# Convert to dot notation to get the MongoDB field
		$fields_ref->{join(".", @fields)} = 1;
	}

	if ($graph_ref->{"series_nutrition_grades"}) {
		$fields_ref->{"nutrition_grade_fr"} = 1;
	}
	elsif ((scalar keys %{$graph_ref}) > 0) {
		$fields_ref->{"labels_tags"} = 1;
	}

	$request_ref->{data_debug} = init_data_debug();

	eval {
		$cursor = execute_query(
			sub {
				return execute_product_query(get_products_collection_request_parameters($request_ref),
					$query_ref, $fields_ref, undef, undef, undef, \$request_ref->{data_debug});
			}
		);
	};
	if ($@) {
		$log->warn("MongoDB error", {error => $@}) if $log->is_warn();
	}
	else {
		$log->debug("MongoDB query ok", {error => $@}) if $log->is_debug();
	}

	$log->debug("retrieved products from MongoDB to display them in a graph") if $log->is_debug();

	my @products = $cursor->all;

	# If one of the axis is a Folksonomy Engine property, get the property values for the products
	my @folksonomy_properties = ();
	foreach my $axis ('x', 'y') {
		my $field = $graph_ref->{"axis_$axis"} // '';
		if (($field // '') =~ /^folksonomy\.(.+)$/) {
			my $property = $1;
			push @folksonomy_properties, $property;
		}
	}
	if (scalar @folksonomy_properties > 0) {
		$log->debug(
			"Retrieving Folksonomy Engine property values for products",
			{properties => \@folksonomy_properties, product_count => scalar @products}
		) if $log->is_debug();
		my $filtered_products_ref
			= get_folksonomy_engine_properties_values_for_products(\@folksonomy_properties, \@products);
		@products = @{$filtered_products_ref};
		$log->debug("Retrieved Folksonomy Engine property values for products",
			{filtered_product_count => scalar @products})
			if $log->is_debug();
	}

	my $count = @products;

	my $html = '';

	if ($count < 0) {
		$html .= "<p>" . lang("error_database") . "</p>";
	}
	elsif ($count == 0) {
		$html .= "<p>" . lang("no_products") . "</p>";
	}

	$html .= search_permalink($request_ref);

	if ($count <= 0) {
		# $request_ref->{content_html} = $html;
		$log->warn("could not retrieve enough products for a graph", {count => $count}) if $log->is_warn();
		return $html;
	}

	if ($count > 0) {

		# 1 axis: histogram / bar chart -> axis_y == "product_n" or is empty
		# 2 axis: scatter plot

		if (   (not defined $graph_ref->{axis_y})
			or (($graph_ref->{axis_y} // '') eq "")
			or (($graph_ref->{axis_y} // '') eq 'products_n'))
		{
			$html .= display_histogram($graph_ref, \@products, $request_ref);
		}
		else {
			$html .= display_scatter_plot($graph_ref, \@products, $request_ref);
		}

		if (defined $request_ref->{current_link}) {
			$request_ref->{current_link_query_display} = $request_ref->{current_link};
			$request_ref->{current_link_query_display} =~ s/\?action=process/\?action=display/;
			$html .= "&rarr; <a href=\"$request_ref->{current_link}\">" . lang("search_graph_link") . "</a><br>";
		}

		$html .= "<p>" . lang("search_graph_warning") . "</p>";

		$html .= lang("search_graph_blog");
	}

	return $html;
}

=head2  get_packager_code_coordinates ($emb_code)

Transform a traceability code (emb code) into a latitude / longitude pair.

We try using packagers_codes taxonomy, or fsa_rating or geocode for uk,
or city.

=head3 parameters

=head4 $emb_code - string

The traceability code

=head3 returns - list of 2 elements

(latitude, longitude) if found, or (undef, undef) otherwise

=cut

sub _is_valid_coordinate ($coord, $min, $max) {
	return 0 unless defined $coord && looks_like_number($coord);
	return 0 if $coord =~ /^(?:[-+]?inf|nan)$/i;
	return $coord >= $min && $coord <= $max;
}

sub get_packager_code_coordinates ($emb_code) {

	my $lat;
	my $lng;

	if (exists $packager_codes{$emb_code}) {
		my %emb_code_data = %{$packager_codes{$emb_code}};
		if (exists $emb_code_data{lat}) {
			# some lat/lng have , for floating point numbers
			$lat = $emb_code_data{lat};
			$lng = $emb_code_data{lng};
			$lat =~ s/,/\./g if defined $lat;
			$lng =~ s/,/\./g if defined $lng;
		}
		elsif (exists $emb_code_data{fsa_rating_business_geo_lat}) {
			$lat = $emb_code_data{fsa_rating_business_geo_lat};
			$lng = $emb_code_data{fsa_rating_business_geo_lng};
		}
		elsif ($emb_code_data{cc} eq 'uk') {
			#my $address = 'uk' . '.' . $emb_code_data{local_authority};
			my $address = 'uk' . '.' . ($emb_code_data{canon_local_authority} // '');
			if (exists $geocode_addresses{$address}) {
				$lat = $geocode_addresses{$address}[0];
				$lng = $geocode_addresses{$address}[1];
			}
		}
	}

	# treat empty or invalid coordinates as missing so fallback to city coordinates can be used
	if (!_is_valid_coordinate($lat, -90, 90) || !_is_valid_coordinate($lng, -180, 180)) {
		$lat = undef;
		$lng = undef;
	}

	my $city_code = get_city_code($emb_code);

	init_emb_codes() unless %emb_codes_geo;
	if (((not defined $lat) or (not defined $lng)) and (defined $emb_codes_geo{$city_code})) {

		# some lat/lng have , for floating point numbers
		$lat = $emb_codes_geo{$city_code}[0];
		$lng = $emb_codes_geo{$city_code}[1];
		$lat =~ s/,/\./g if defined $lat;
		$lng =~ s/,/\./g if defined $lng;
	}

	# filter out empty or invalid coordinates
	if (!_is_valid_coordinate($lat, -90, 90) || !_is_valid_coordinate($lng, -180, 180)) {
		return (undef, undef);
	}

	return ($lat, $lng);
}

# an iterator over a cursor to unify cases between mongodb and external data (like filtered jsonl)
sub cursor_iter ($cursor) {
	return sub {
		return $cursor->next();
	};
}

=head2 map_of_products($products_iter, $request_ref, $graph_ref)

Build the HTML to display a map of products

=head3 parameters

=head4 $products_iter - iterator

Must return a reference to a function that on each call return a product, or undef to end iteration


=head4 $request_ref - hashmap ref

=head4 $graph_ref - hashmap ref

Specifications for the graph

=cut

sub map_of_products ($products_iter, $request_ref, $graph_ref) {

	my $html = '';

	# be sure to have packager codes loaded
	init_emb_codes();
	init_packager_codes();
	init_geocode_addresses();

	my $matching_products = 0;
	my $places = 0;
	my $emb_codes = 0;
	my $seen_products = 0;

	my %seen = ();
	my @pointers = ();

	while (my $product_ref = $products_iter->()) {
		my $url = $request_ref->{formatted_subdomain} . product_url($product_ref->{code});

		# Plain-text lines for the map popup. Values are JSON-encoded by the
		# template and rendered with textContent in display-map.js, so no
		# HTML building or escaping is needed here.
		my @origins_lines = ();

		my $manufacturing_places = $product_ref->{"manufacturing_places"} // '';
		$manufacturing_places =~ s/,( )?/, /g;
		if ($manufacturing_places ne '') {
			push @origins_lines,
				ucfirst(lang("manufacturing_places_p")) . separator_before_colon($lc) . ": " . $manufacturing_places;
		}

		my $origins = $product_ref->{origins} // '';
		$origins =~ s/,( )?/, /g;
		if ($origins ne '') {
			push @origins_lines, ucfirst(lang("origins_p")) . separator_before_colon($lc) . ": " . $origins;
		}

		my $pointer = {
			product_name => $product_ref->{product_name},
			brands => $product_ref->{brands},
			url => $url,
			origins => \@origins_lines,
			img => display_image($product_ref, "front", $request_ref->{lc}, $thumb_size)
		};

		# Loop on cities: multiple emb codes can be on one product

		my $field = 'emb_codes';
		if (defined $product_ref->{"emb_codes_tags"}) {

			my %current_seen = ();    # only one product when there are multiple city codes for the same city

			foreach my $emb_code (@{$product_ref->{"emb_codes_tags"}}) {

				my ($lat, $lng) = get_packager_code_coordinates($emb_code);

				if ((defined $lat) and ($lat ne '') and (defined $lng) and ($lng ne '')) {
					my $geo = "$lat,$lng";
					if (not defined $current_seen{$geo}) {

						$current_seen{$geo} = 1;
						my @geo = ($lat + 0.0, $lng + 0.0);
						$pointer->{geo} = \@geo;
						push @pointers, $pointer;
						$emb_codes++;
						if (not defined $seen{$geo}) {
							$seen{$geo} = 1;
							$places++;
						}
					}
				}
			}

			if (scalar keys %current_seen > 0) {
				$seen_products++;
			}
		}

		$matching_products++;
	}

	# no products --> no map
	if ($matching_products <= 0) {
		if ($matching_products == 0) {
			$html .= "<p>" . lang("no_products") . "</p>";
		}
		$log->warn("could not retrieve enough products for a map", {count => $matching_products}) if $log->is_warn();
		return $html;
	}

	$log->debug(
		"rendering map for matching products",
		{
			count => $matching_products,
			matching_products => $matching_products,
			products => $seen_products,
			emb_codes => $emb_codes
		}
	) if $log->is_debug();

	# Points to display?
	my $count_string = q{};
	if ($emb_codes > 0) {
		$count_string = sprintf(lang("map_count"), $matching_products, $seen_products);
	}

	if (defined $request_ref->{current_link}) {
		$request_ref->{current_link_query_display} = $request_ref->{current_link};
		$request_ref->{current_link_query_display} =~ s/\?action=process/\?action=display/;
	}

	my $map_template_data_ref = {
		title => $count_string,
		pointers => \@pointers,
		current_link => $request_ref->{current_link},
	};
	process_template('web/pages/products_map/map_of_products.tt.html', $map_template_data_ref, \$html, $request_ref)
		|| ($html .= 'template error: ' . $tt->error());

	return $html;
}

=head2 search_products_for_map($request_ref, $query_ref)

Build the MongoDB query corresponding to a search to display a map

=head3 parameters

=head4 $request_ref - hashmap

=head4 $query_ref - hashmap

Base query that will be modified to be able to build the map

=head3 returns - MongoDB::Cursor instance

=cut

sub search_products_for_map ($request_ref, $query_ref) {

	add_params_and_filters_to_query($request_ref, $query_ref);

	my $cursor;

	$log->debug("retrieving products from MongoDB to display them in a map") if $log->is_debug();

	$request_ref->{data_debug} = init_data_debug();

	eval {
		$cursor = execute_query(
			sub {
				return execute_product_query(
					get_products_collection_request_parameters($request_ref),
					$query_ref,
					{
						code => 1,
						lc => 1,
						product_name => 1,
						"product_name_$lc" => 1,
						brands => 1,
						images => 1,
						manufacturing_places => 1,
						origins => 1,
						emb_codes_tags => 1,
					},
					undef, undef, undef,
					\$request_ref->{data_debug}
				);
			}
		);
	};
	if ($@) {
		$log->warn("MongoDB error", {error => $@}) if $log->is_warn();
	}
	else {
		$log->debug("MongoDB query ok", {error => $@}) if $log->is_debug();
	}

	$log->debug("retrieved products from MongoDB to display them in a map") if $log->is_debug();
	$cursor->immortal(1);
	return $cursor;
}

=head2 search_and_map_products ($request_ref, $query_ref, $graph_ref)

Trigger a search and build a map

=head3 parameters

=head4 $request_ref - hashmap ref

=head4 $query_ref - hashmap ref

Base query for this search

=head4 $graph_ref

Specification of the graph

=cut

sub search_and_map_products ($request_ref, $query_ref, $graph_ref) {

	my $cursor = search_products_for_map($request_ref, $query_ref);

	# add search link
	my $html = '';

	$html .= search_permalink($request_ref);

	eval {$html .= map_of_products(cursor_iter($cursor), $request_ref, $graph_ref);} or do {
		$html .= "<p>" . lang("error_database") . "</p>";
	};
	return $html;
}

=head2 search_permalink($request_ref)

add a permalink to a search result page

=head3 return - string - generated HTML

=cut

sub search_permalink ($request_ref) {
	my $html = '';
	if (defined $request_ref->{current_link}) {
		$request_ref->{current_link_query_display} = $request_ref->{current_link};
		$request_ref->{current_link_query_display} =~ s/\?action=process/\?action=display/;
		$html
			.= "&rarr; <a href=\"$request_ref->{current_link_query_display}&action=display\">"
			. lang("search_edit")
			. "</a><br>";
	}
	return $html;
}

sub display_page ($request_ref) {

	$log->trace("Start of display_page") if $log->is_trace();

	my $request_lc = $request_ref->{lc};

	my $template_data_ref = {};

	# If the client is requesting json, jsonp, xml
	# and if we have a response in structure format,
	# do not generate an HTML response and serve the structured data

	if (
		(
			   single_param("json")
			or single_param("jsonp")
			or single_param("xml")
			or $request_ref->{rss}
		)
		and (exists $request_ref->{structured_response})
		)
	{

		display_structured_response($request_ref);
		return;
	}

	my $title = $request_ref->{title};
	my $description = $request_ref->{description};
	my $content_ref = $request_ref->{content_ref};

	my $meta_description = '';

	my $content_header = '';

	$log->debug("displaying page", {title => $title}) if $log->is_debug();

	my $type;
	my $id;

	my $site = "<a href=\"/\">" . $options{site_name} . "</a>";

	${$content_ref} =~ s/<SITE>/$site/g;

	my $textid = undef;
	if ((defined $description) and ($description =~ /^textid:/)) {
		$textid = $';
		$description = undef;
	}
	if (${$content_ref} =~ /\<p id="description"\>(.*?)\<\/p\>/s) {
		$description = $1;
	}

	if (defined $description) {
		$description =~ s/<([^>]*)>//g;
		$description =~ s/"/'/g;
		$meta_description = "<meta name=\"description\" content=\"$description\">";
	}

	my $canon_title = '';
	if (defined $title) {
		$title =~ s/<SITE>/$site/g;

		$title =~ s/<([^>]*)>//g;

		$title = remove_tags_and_quote($title);
		$canon_title = $title;
	}

	# Title for the <title> tag in the HTML head: it can be different from the h1 title displayed in the page
	# (e.g. the index page may not have a h1 title), and it should never be empty
	my $head_title = $canon_title;
	if ($head_title eq '') {
		$head_title = remove_tags_and_quote($request_ref->{head_title} // $options{site_name});
		$canon_title = $head_title;
	}

	my $canon_description = '';
	if (defined $description) {
		$canon_description = remove_tags_and_quote($description);
	}
	if ($canon_description eq '') {
		$canon_description = lang("site_description_$flavor");
	}

	my $canon_url = $request_ref->{formatted_subdomain};
	if (defined $request_ref->{canon_url}) {
		if ($request_ref->{canon_url} =~ /^(http|https):/) {
			$canon_url = $request_ref->{canon_url};
		}
		else {
			$canon_url .= $request_ref->{canon_url};
		}
	}
	elsif (defined $request_ref->{canon_rel_url}) {
		$canon_url .= $request_ref->{canon_rel_url};
	}
	elsif (defined $request_ref->{current_link}) {
		$canon_url .= $request_ref->{current_link};
	}
	elsif (defined $request_ref->{url}) {
		$canon_url = $request_ref->{url};
	}

	# More images?

	my $og_images = '';
	my $og_images2 = '<meta property="og:image" content="' . $options{og_image_url} . '">';
	my $more_images = 0;

	# <img id="og_image" src="https://recettes.de/images/misc/recettes-de-cuisine-logo.gif" width="150" height="200">
	if (${$content_ref} =~ /<img id="og_image" src="([^"]+)"/) {
		my $img_url = $1;
		$img_url =~ s/\.200\.jpg/\.400\.jpg/;
		if ($img_url !~ /^(http|https):/) {
			$img_url = $static_subdomain . $img_url;
		}
		$og_images .= '<meta property="og:image" content="' . $img_url . '">' . "\n";
		if ($img_url !~ /misc/) {
			$og_images2 = '';
		}
	}

	my $og_type = 'food';
	if (defined $request_ref->{og_type}) {
		$og_type = $request_ref->{og_type};
	}

	$template_data_ref->{server_domain} = $server_domain;
	$template_data_ref->{language} = $request_lc;
	$template_data_ref->{title} = $title;
	$template_data_ref->{og_type} = $og_type;
	$template_data_ref->{fb_config} = 219331381518041;
	$template_data_ref->{canon_url} = $canon_url;
	$template_data_ref->{meta_description} = $meta_description;
	$template_data_ref->{canon_title} = $canon_title;
	$template_data_ref->{head_title} = $head_title;
	$template_data_ref->{canon_description} = $canon_description;
	$template_data_ref->{og_images} = $og_images;
	$template_data_ref->{og_images2} = $og_images2;
	$template_data_ref->{options_favicons} = $options{favicons};
	$template_data_ref->{static_subdomain} = $static_subdomain;
	$template_data_ref->{images_subdomain} = $images_subdomain;
	$template_data_ref->{formatted_subdomain} = $request_ref->{formatted_subdomain};
	$template_data_ref->{css_timestamp}
		= $file_timestamps{'css/dist/app-' . lang_in_other_lc($request_lc, 'text_direction') . '.css'};
	$template_data_ref->{header} = $request_ref->{header};
	$template_data_ref->{page_type} = $request_ref->{page_type} // "other";
	$template_data_ref->{page_format} = $request_ref->{page_format} // "normal";

	if ($request_ref->{schema_org_itemtype}) {
		$template_data_ref->{schema_org_itemtype} = $request_ref->{schema_org_itemtype};
	}

	my $site_name = $options{site_name};
	if ($server_options{producers_platform}) {
		$site_name .= ' – ' . lang_in_other_lc($request_lc, "producers_platform");
	}

	$template_data_ref->{styles} = $request_ref->{styles};
	$template_data_ref->{analytics} = $analytics;
	$template_data_ref->{bodyabout} = $request_ref->{bodyabout};
	$template_data_ref->{site_name} = $site_name;

	my $en = 0;
	my $langs = '';
	my $selected_lang = '';

	foreach my $olc (@{$country_languages{$request_ref->{cc}}}, 'en') {
		if ($olc eq 'en') {
			if ($en) {
				next;
			}
			else {
				$en = 1;
			}
		}
		if (exists $Langs{$olc}) {
			my $osubdomain = "$request_ref->{cc}-$olc";
			my $language_neutral_link = get_language_neutral_link($request_ref, $olc);
			if ($olc eq $country_languages{$request_ref->{cc}}[0]) {
				$osubdomain = $request_ref->{cc};
			}
			if (($olc eq $lc)) {
				$selected_lang
					= "<a href=\""
					. format_subdomain($osubdomain)
					. $language_neutral_link . "\">"
					. ($Langs{$olc} // $olc)
					. "</a>\n";
			}
			else {
				$langs
					.= "<li><a href=\""
					. format_subdomain($osubdomain)
					. $language_neutral_link . "\">"
					. ($Langs{$olc} // $olc)
					. "</a></li>";
			}
		}
	}

	$template_data_ref->{langs} = $langs;
	$template_data_ref->{selected_lang} = $selected_lang;

	# Join us on Slack <a href="http://slack.openfoodfacts.org">Slack</a>:
	my $join_us_on_slack
		= sprintf($Lang{footer_join_us_on}{$lc}, '<a href="https://slack.openfoodfacts.org">Slack</a>');

	# x account and Facebook page url from Config.pm
	# Allow to have language specific x accounts and Facebook page url, suffixed by the language code
	my $x_account = $options{"x_account_$lc"} || $options{x_account};
	$template_data_ref->{x_account} = $x_account;
	my $facebook_page = $options{"facebook_page_url_$lc"} || $options{facebook_page_url};
	$template_data_ref->{facebook_page_url} = $facebook_page;

	my $torso_class = "anonymous";
	if (defined $User_id) {
		$torso_class = "loggedin";
	}

	my $search_terms = '';
	if (defined single_param('search_terms')) {
		$search_terms = remove_tags_and_quote(decode utf8 => single_param('search_terms'));
	}

	my $image_banner = "";
	my $link = donate_link($request_ref);
	my $image;
	my @banners = qw(independent personal research);
	my $banner = $banners[time() % @banners];
	$image = "/images/banners/donate/donate-banner.$banner.$lc.800x150.svg";
	my $image_en = "/images/banners/donate/donate-banner.$banner.en.800x150.svg";

	$template_data_ref->{lc} = $lc;
	$template_data_ref->{image} = $image;
	$template_data_ref->{image_en} = $image_en;
	$template_data_ref->{link} = $link;
	$template_data_ref->{lc} = $lc;

	my $tagline = lang("tagline_$flavor");

	if ($server_options{producers_platform}) {
		$tagline = "";
	}

	# Display a banner from users on Android or iOS

	my $user_agent = $ENV{HTTP_USER_AGENT} // '';

	# add a user_agent parameter so that we can test from desktop easily
	if (defined single_param('user_agent')) {
		$user_agent = single_param('user_agent');
	}

	my $device;
	my $system;

	# windows phone must be first as its user agent includes the string android
	if ($user_agent =~ /windows phone/i) {

		$device = "windows";
	}
	elsif ($user_agent =~ /android/i) {

		$device = "android";
		$system = "android";
	}
	elsif ($user_agent =~ /iphone/i) {

		$device = "iphone";
		$system = "ios";
	}
	elsif ($user_agent =~ /ipad/i) {

		$device = "ipad";
		$system = "ios";
	}

	if ((defined $device) and (defined $Lang{"get_the_app_$device"}) and (not $server_options{producers_platform})) {

		$template_data_ref->{mobile} = {
			device => $device,
			system => $system,
			link => $options{$system . "_app_link"},
			text => lang("app_banner_text"),
		};
	}

	# Extract initjs code from content

	while ($$content_ref =~ /<initjs>(.*?)<\/initjs>/s) {
		$$content_ref = $` . $';
		$request_ref->{initjs} .= $1;
	}
	while ($$content_ref =~ /<scripts>(.*?)<\/scripts>/s) {
		$$content_ref = $` . $';
		$request_ref->{scripts} .= $1;
	}

	$template_data_ref->{search_terms} = ${search_terms};
	$template_data_ref->{torso_class} = $torso_class;
	$template_data_ref->{tagline} = $tagline;
	$template_data_ref->{title} = $title;
	$template_data_ref->{content} = $$content_ref;
	$template_data_ref->{join_us_on_slack} = $join_us_on_slack;

	# init javascript code

	$template_data_ref->{scripts} = $request_ref->{scripts};
	$template_data_ref->{initjs} = $request_ref->{initjs};
	$template_data_ref->{request} = $request_ref;

	my $html;
	# ?content_only=1 -> only the content, no header, footer, etc.
	if (($user_agent =~ /smoothie/i) or (single_param('content_only'))) {
		$template_data_ref->{content_only} = 1;
	}
	process_template('web/common/site_layout.tt.html', $template_data_ref, \$html, $request_ref)
		|| ($html = "template error: " . $tt->error());

	# disable equalizer
	# e.g. for product edit form, pages that load iframes (x embeds etc.)
	if ($html =~ /<!-- disable_equalizer -->/) {

		$html =~ s/data-equalizer(-watch)?//g;
	}

	# x account
	$html =~ s/<x_account>/$x_account/g;

	my $status_code = $request_ref->{status_code} // 200;

	my $http_headers_ref = {
		'-status' => $status_code,
		'-expires' => '-1d',
		'-charset' => 'UTF-8',
	};

	# init_user() may set or unset the session cookie
	if (defined $request_ref->{cookie}) {
		$http_headers_ref->{'-cookie'} = [$request_ref->{cookie}];
	}

	# Horrible hack to remove everything but the graph from the page
	# need to build a temporary report (2023/12) (Stéphane)
	# TODO: remove when not needed
	if (request_param($request_ref, 'graph_only')) {
		$html
			=~ s/(<body[^>]*>).*?(<script src="http(s?):\/\/static.openfoodfacts.(localhost|org)\/js\/dist\/modernizr.js")/$1\n\n<div id="container" style="height: 400px"><\/div>\n\n$2/s;
	}

	print header(%$http_headers_ref);

	my $r = Apache2::RequestUtil->request();
	$r->rflush;
	# Setting the status makes mod_perl append a default error to the body
	# Send 200 instead.
	$r->status(200);

	binmode(STDOUT, ":encoding(UTF-8)");

	$log->debug("display done", {lc => $lc, mongodb => $mongodb, data_root => $data_root})
		if $log->is_debug();

	print $html;

	log_request_stats($request_ref->{stats});

	return;
}

sub display_image_box ($product_ref, $id, $minheight_ref, $request_ref) {

	my $img = display_image($product_ref, $id, $request_ref->{lc}, $small_size);
	if ($img ne '') {
		my $code = $product_ref->{code};
		my $linkid = $id;
		if ($img =~ /<meta itemprop="imgid" content="([^"]+)"/) {
			$linkid = $1;
		}

		if ($id eq 'front') {

			$img =~ s/<img/<img id="og_image"/;

		}

		my $alt = lang('image_attribution_link_title');
		$img = <<"HTML"
<figure id="image_box_$id" class="image_box" itemprop="image" itemscope itemtype="https://schema.org/ImageObject">
$img
<figcaption><a href="/cgi/product_image.pl?code=$code&amp;id=$linkid" title="$alt">@{[ display_icon('cc') ]}</a></figcaption>
</figure>
HTML
			;

		if ($img =~ /height="(\d+)"/) {
			${$minheight_ref} = $1 + 22;
		}

		# Unselect button for moderators
		if ($User{moderator}) {

			my $idlc = $id;

			# <img src="$static/images/products/$path/$id.$rev.$thumb_size.jpg"
			if ($img =~ /src="([^"]*)\/([^\.]+)\./) {
				$idlc = $2;
			}

			my $unselect_image = lang('unselect_image');

			my $html = <<HTML
<div class="button_div unselectbuttondiv_$idlc"><button class="unselectbutton_$idlc tiny button" type="button">$unselect_image</button></div>
HTML
				;

			my $filename = '';
			my $size = 'full';
			if (    (defined $product_ref->{images})
				and (defined $product_ref->{images}{$idlc})
				and (defined $product_ref->{images}{$idlc}{sizes})
				and (defined $product_ref->{images}{$idlc}{sizes}{$size}))
			{
				$filename = $idlc . '.' . $product_ref->{images}{$idlc}{rev};
			}

			my $path = product_path($product_ref);

			if (-e "$BASE_DIRS{PRODUCTS_IMAGES}/$path/$filename.full.json") {
				$html .= <<HTML
<a href="$images_subdomain/images/products/$path/$filename.full.json">OCR result</a>
HTML
					;
			}

			$img .= $html;

			$request_ref->{initjs} .= <<JS
	\$(".unselectbutton_$idlc").click({imagefield:"$idlc"},function(event) {
		event.stopPropagation();
		event.preventDefault();
		// alert(event.data.imagefield);
		\$('div.unselectbuttondiv_$idlc').html('<img src="/images/misc/loading2.gif"> Unselecting image');
		\$.post('/cgi/product_image_unselect.pl',
				{code: "$code", id: "$idlc" }, function(data) {

			if (data.status_code === 0) {
				\$('div.unselectbuttondiv_$idlc').html("Unselected image");
				\$('div[id="image_box_$id"]').html("");
			}
			else {
				\$('div.unselectbuttondiv_$idlc').html("Could not unselect image");
			}
			\$(document).foundation('equalizer', 'reflow');
		}, 'json');

		\$(document).foundation('equalizer', 'reflow');

	});
JS
				;

		}

	}
	return $img;
}

=head2 display_possible_improvement_description( PRODUCT_REF, TAGID )

Display an explanation of the possible improvement, using the improvement
data stored in $product_ref->{improvements_data}

=cut

sub display_possible_improvement_description ($product_ref, $tagid) {

	my $html = "";

	if ((defined $product_ref->{improvements_data}) and (defined $product_ref->{improvements_data}{$tagid})) {

		my $template_data_ref_improvement = {};

		$template_data_ref_improvement->{tagid} = $tagid;

		# Comparison of product nutrition facts to other products of the same category

		if ($tagid =~ /^en:nutrition-(very-)?high/) {
			$template_data_ref_improvement->{product_ref_improvements_data} = $product_ref->{improvements_data};
			$template_data_ref_improvement->{product_ref_improvements_data_tagid}
				= $product_ref->{improvements_data}{$tagid};
			$template_data_ref_improvement->{product_ref_improvements_data_tagid_product_100g}
				= $product_ref->{improvements_data}{$tagid}{product_100g};
			$template_data_ref_improvement->{product_ref_improvements_data_tagid_category_100g}
				= $product_ref->{improvements_data}{$tagid}{category_100g};
			$template_data_ref_improvement->{display_taxonomy_tag_improvements_data_category} = sprintf(
				lang("value_for_the_category"),
				display_taxonomy_tag($lc, "categories", $product_ref->{improvements_data}{$tagid}{category})
			);
		}

		# Opportunities to improve the Nutri-Score by slightly changing the nutrients

		if ($tagid =~ /^en:better-nutri-score/) {
			# msgid "The Nutri-Score can be changed from %s to %s by changing the %s value from %s to %s (%s percent difference)."
			$template_data_ref_improvement->{nutriscore_sprintf_data} = sprintf(
				lang("better_nutriscore"),
				uc($product_ref->{improvements_data}{$tagid}{current_nutriscore_grade}),
				uc($product_ref->{improvements_data}{$tagid}{new_nutriscore_grade}),
				lc(lang("nutriscore_points_for_" . $product_ref->{improvements_data}{$tagid}{nutrient})),
				$product_ref->{improvements_data}{$tagid}{current_value},
				$product_ref->{improvements_data}{$tagid}{new_value},
				sprintf("%d", $product_ref->{improvements_data}{$tagid}{difference_percent})
			);
		}

		process_template('web/common/includes/display_possible_improvement_description.tt.html',
			$template_data_ref_improvement, \$html)
			|| return "template error: " . $tt->error();

	}

	return $html;
}

sub display_product ($request_ref) {

	my $request_lc = $request_ref->{lc};
	my $request_code = $request_ref->{code};
	my $code = normalize_code($request_code);
	local $log->context->{code} = $code;

	if (not is_valid_code($code)) {
		display_error_and_exit($request_ref, lang_in_other_lc($request_lc, "invalid_barcode"), 403);
	}

	my $product_id = product_id_for_owner($Owner_id, $code);

	my $html = '';
	my $title = undef;
	my $description = "";

	my $template_data_ref = {request_ref => $request_ref,};

	$request_ref->{scripts} .= <<SCRIPTS
<script src="$static_subdomain/js/dist/webcomponentsjs/webcomponents-loader.js"></script>
<script src="$static_subdomain/js/dist/product-history.js"></script>
SCRIPTS
		;

	# call equalizer when dropdown content is shown
	$request_ref->{initjs} .= <<JS
\$('.f-dropdown').on('opened.fndtn.dropdown', function() {
   \$(document).foundation('equalizer', 'reflow');
});
\$('.f-dropdown').on('closed.fndtn.dropdown', function() {
   \$(document).foundation('equalizer', 'reflow');
});
JS
		;

	# Check that the product exist, is published, is not deleted, and has not moved to a new url

	$log->debug("displaying product", {request_code => $request_code, product_id => $product_id}) if $log->is_debug();

	$title = $code;

	my $product_ref;

	my $rev = single_param("rev");
	local $log->context->{rev} = $rev;
	if (defined $rev) {
		$log->debug("displaying product revision") if $log->is_debug();
		$product_ref = retrieve_product($product_id, 0, $rev);
		$request_ref->{header} .= '<meta name="robots" content="noindex,follow">';
	}
	else {
		$product_ref = retrieve_product($product_id);
	}

	if (not defined $product_ref) {
		display_error_and_exit($request_ref, sprintf(lang("no_product_for_barcode"), $code), 404);
	}

	# If the product has a product_type and it is not the product_type of the server, redirect to the correct server
	# unless we are in the pro platform (or we have parameter ?product_type=all which helps for debugging in dev environment)

	if (
			(not $server_options{private_products})
		and (defined $product_ref->{product_type})
		and ($product_ref->{product_type} ne $options{product_type})
		and not((defined request_param($request_ref, "product_type"))
			and (request_param($request_ref, "product_type") eq "all"))
		)
	{
		redirect_to_url($request_ref, 302,
			format_subdomain($request_ref->{subdomain}, $product_ref->{product_type}) . product_url($product_ref));
	}

	$title = product_name_brand_quantity($product_ref);
	my $titleid = product_titleid($product_ref);

	if (not $title) {
		$title = $code;
	}

	if (defined $rev) {
		$title .= " version $rev";
	}

	$description = sprintf(lang("product_description_$flavor"), $title);

	$request_ref->{canon_url} = product_url($product_ref);

	# A product url without the product name is redirected to the canonical url in the language of the subdomain
	$request_ref->{language_neutral_link} = "/" . $tag_type_singular{products}{en} . "/" . $code;

	if ($lc eq 'en') {
		$request_ref->{canon_url} = get_world_subdomain() . product_url($product_ref);
	}

	# Old UPC-12 in url? Redirect to EAN-13 url
	# TODO - 2024/10/02 - Temporarily disabled so that we can migrate short barcodes with digits not equal to 8 or greater or equal to 13
	# Reenable after all products are migrated.
	if (0 and ($request_code ne $code)) {
		$request_ref->{redirect} = $request_ref->{canon_url};
		$log->debug("302 redirecting user because request_code does not match code",
			{redirect => $request_ref->{redirect}, lc => $lc, code => $code, request_code => $request_code})
			if $log->is_debug();
		redirect_to_url($request_ref, 302, $request_ref->{redirect});
	}

	# Check that the titleid is the right one

	if (
		(not defined $rev)
		and (  (($titleid ne '') and ((not defined $request_ref->{titleid}) or ($request_ref->{titleid} ne $titleid)))
			or (($titleid eq '') and ((defined $request_ref->{titleid}) and ($request_ref->{titleid} ne ''))))
		)
	{
		# Stay on the current subdomain: in English, canon_url is on the world subdomain
		$request_ref->{redirect} = product_url($product_ref);
		$log->debug(
			"302 redirecting user because titleid is incorrect",
			{
				redirect => $request_ref->{redirect},
				lc => $lc,
				product_lc => $product_ref->{lc},
				titleid => $titleid,
				request_titleid => $request_ref->{titleid}
			}
		) if $log->is_debug();
		redirect_to_url($request_ref, 302, $request_ref->{redirect});
	}

	# Note: the product_url function is automatically added to all templates
	# so we need to use a different field name for the displayed product url

	my $product_url = product_url($product_ref);
	$template_data_ref->{this_product_url} = $product_url;
	# Environmental impact and Environmental-Score
	# Limit to the countries for which we have computed the Environmental-Score
	# for alpha test to moderators, display eco-score for all countries

	# Note: the Environmental-Score data needs to be localized before we create the knowledge panels.

	if ((feature_enabled("environmental_score")) and (defined $product_ref->{environmental_score_data})) {

		localize_environmental_score($request_ref->{cc}, $product_ref);
	}

	# 2025/02 - Determine which packaging components are in contact with food, so that we can display them
	# This is for initial development of the feature, once finalized, we could compute and store this data in the product

	ProductOpener::PackagingFoodContact::determine_food_contact_of_packaging_components_service($product_ref);

	# Knowledge panels

	initialize_knowledge_panels_options($knowledge_panels_options_ref, $request_ref);

	# Option to show on the website product page the simplified panels used in the mobile app (for debugging)
	# If activated, we replace the environment_card and health_card panels shown on the website with their simplified versions
	# &simplified_panels=1
	my $simplified_suffix = '';
	if (request_param($request_ref, "simplified_panels")) {
		$simplified_suffix = '_simplified';
		# We enable the option to activate the simplified panels
		$knowledge_panels_options_ref->{activate_knowledge_panels_simplified} = true;
	}

	create_knowledge_panels($product_ref, $lc, $request_ref->{cc}, $knowledge_panels_options_ref, $request_ref);

	$template_data_ref->{environment_card_panel} = display_knowledge_panel(
		$product_ref,
		$product_ref->{"knowledge_panels_" . $lc},
		"environment_card" . $simplified_suffix
	);
	$template_data_ref->{health_card_panel} = display_knowledge_panel(
		$product_ref,
		$product_ref->{"knowledge_panels_" . $lc},
		"health_card" . $simplified_suffix
	);
	if ($product_ref->{"knowledge_panels_" . $lc}{"secondhand_card"}) {
		$template_data_ref->{secondhand_card_panel}
			= display_knowledge_panel($product_ref, $product_ref->{"knowledge_panels_" . $lc}, "secondhand_card");
	}
	$template_data_ref->{report_problem_card_panel}
		= display_knowledge_panel($product_ref, $product_ref->{"knowledge_panels_" . $lc}, "report_problem_card");
	if ($product_ref->{"knowledge_panels_" . $lc}{"contribution_card"}) {
		$template_data_ref->{contribution_card_panel}
			= display_knowledge_panel($product_ref, $product_ref->{"knowledge_panels_" . $lc}, "contribution_card");
	}
	if (request_param($request_ref, 'raw_panel')) {
		$template_data_ref->{product_card_panel}
			= display_knowledge_panel($product_ref, $product_ref->{"knowledge_panels_" . $lc}, "product_card");
	}

	# User preferences
	$template_data_ref->{user_preferences} = $request_ref->{user_preferences};

	# The front product image is rendered with the same template as the ingredients, nutrition and packaging images
	# that are displayed directly through the knowledge panels
	$template_data_ref->{front_image} = data_to_display_image($product_ref, "front", $lc);

	# Take the imgid from the front image, from website language or the product language if it doesn't exist
	# we must take extra care of not provoking autovivification
	my $imgtype = deep_get($template_data_ref, "front_image", "type");
	my $front_image_type = deep_get($template_data_ref, "front_image", "type");
	my $front_image_id = deep_get($product_ref, 'images', 'selected', $imgtype, $lc, 'imgid')
		// deep_get($product_ref, 'images', 'selected', $front_image_type, $product_ref->{lc}, 'imgid');
	$template_data_ref->{imgid} = $front_image_id if defined $front_image_id;
	# On the producers platform, show a link to the public platform

	if ($server_options{producers_platform}) {
		my $public_product_url = $request_ref->{formatted_subdomain} . $product_url;
		$public_product_url =~ s/\.pro\./\./;
		# Also remove the /org/[org-id]
		$public_product_url =~ s/\/org\/[^\/]+//;
		$template_data_ref->{public_product_url} = $public_product_url;
	}

	$template_data_ref->{product_changes_saved} = $request_ref->{product_changes_saved};
	$template_data_ref->{structured_response_count} = $request_ref->{structured_response}{count};

	if ($request_ref->{product_changes_saved}) {
		my $query_ref = {};
		$query_ref->{("states_tags")} = "en:to-be-completed";

		my $search_result = search_and_display_products($request_ref, $query_ref, undef, undef, undef);
		$template_data_ref->{search_result} = $search_result;
	}

	$template_data_ref->{title} = $title;
	$template_data_ref->{code} = $code;
	$template_data_ref->{can_delete} = can_delete_product($product_ref);
	$template_data_ref->{can_delete_image} = can_delete_image($product_ref);

	# my @fields = qw(generic_name quantity packaging br brands br categories br labels origins br manufacturing_places br emb_codes link purchase_places stores countries);
	my @fields = @ProductOpener::Config::display_fields;

	$request_ref->{bodyabout} = " about=\"" . product_url($product_ref) . "\" typeof=\"food:foodProduct\"";

	my $itemtype = 'https://schema.org/Product';
	if (has_tag($product_ref, 'categories', 'en:dietary-supplements')) {
		$itemtype = 'https://schema.org/DietarySupplement';
	}

	$template_data_ref->{itemtype} = $itemtype;

	if ($code =~ /^2000/) {    # internal code
	}
	else {
		$template_data_ref->{upc_code} = 'defined';
		# Also display UPC code if the EAN starts with 0
		my $upc = "";
		if (length($code) == 13) {
			$upc .= "(EAN / EAN-13)";
			if ($code =~ /^0/) {
				$upc .= " " . $' . " (UPC / UPC-A)";
			}
		}
		$template_data_ref->{upc} = $upc;
	}

	# obsolete product

	if ((defined $product_ref->{obsolete}) and ($product_ref->{obsolete})) {
		$template_data_ref->{product_is_obsolete} = $product_ref->{obsolete};
		my $warning = $Lang{obsolete_warning}{$lc};
		if ((defined $product_ref->{obsolete_since_date}) and ($product_ref->{obsolete_since_date} ne '')) {
			$warning
				.= " ("
				. $Lang{obsolete_since_date}{$lc}
				. $Lang{sep}{$lc} . ": "
				. $product_ref->{obsolete_since_date} . ")";
		}
		$template_data_ref->{warning} = $warning;
	}

	# GS1-Prefixes for restricted circulation numbers within a company - warn for possible conflicts
	if ($code =~ /^(?:(?:0{7}[0-9]{5,6})|(?:04[0-9]{10,11})|(?:[02][0-9]{2}[0-9]{5}))$/) {
		$template_data_ref->{gs1_prefixes} = 'defined';
	}

	$template_data_ref->{rev} = $rev;
	if (defined $rev) {
		$template_data_ref->{display_rev_info} = display_rev_info($product_ref, $rev);
	}
	elsif (not has_tag($product_ref, "states", "en:complete")) {
		$template_data_ref->{not_has_tag} = "states-en:complete";
	}

	# photos and data sources

	if (defined $product_ref->{sources}) {

		$template_data_ref->{unique_sources} = [];

		my %unique_sources = ();

		foreach my $source_ref (@{$product_ref->{sources}}) {
			$unique_sources{$source_ref->{id}} = $source_ref;
		}
		foreach my $source_id (sort keys %unique_sources) {
			my $source_ref = $unique_sources{$source_id};

			if (not defined $source_ref->{name}) {
				$source_ref->{name} = $source_id;
			}

			push @{$template_data_ref->{unique_sources}}, $source_ref;
		}
	}

	# If the product has an owner, identify it as the source
	if (    (not $server_options{producers_platform})
		and (defined $product_ref->{owner})
		and ($product_ref->{owner} =~ /^org-/))
	{

		# Organization
		my $orgid = $';
		my $org_ref = retrieve_org($orgid);
		if (defined $org_ref) {
			$template_data_ref->{owner} = $product_ref->{owner};
			$template_data_ref->{owner_org} = $org_ref;
		}

		# Indicate data sources

		if (defined $product_ref->{data_sources_tags}) {
			foreach my $data_source_tagid (@{$product_ref->{data_sources_tags}}) {
				if ($data_source_tagid =~ /^database-/) {
					my $database_id = $';
					my $database_name = deep_get(\%options, "import_sources", $database_id);

					# Data sources like Agena3000, CodeOnline, Equadis
					if (defined $database_name) {
						$template_data_ref->{"data_source_database_provider"} = f_lang(
							"f_data_source_database_provider",
							{
								manufacturer => '<a href="/facets/editors/'
									. $product_ref->{owner} . '">'
									. $org_ref->{name} . '</a>',
								provider => '<a href="/facets/data-sources/'
									. $data_source_tagid . '">'
									. $database_name . '</a>',
							}
						);
					}

					# For CodeOnline, display an extra note about the producers platform
					if ($database_id eq "codeonline") {
						$template_data_ref->{"data_source_database_note_about_the_producers_platform"}
							= lang("data_source_database_note_about_the_producers_platform");
						my $producers_platform_url = $request_ref->{producers_platform_url};
						$template_data_ref->{"data_source_database_note_about_the_producers_platform"}
							=~ s/<producers_platform_url>/$producers_platform_url/g;
					}
				}
			}
		}
	}

	my $minheight = 0;
	my $front_image = display_image_box($product_ref, 'front', \$minheight, $request_ref);
	$front_image =~ s/ width="/ itemprop="image" width="/;

	# Take the last (biggest) image
	my $product_image_url;
	if ($front_image =~ /.*src="([^"]*\/products\/[^"]+)"/is) {
		$product_image_url = $1;
	}

	my $product_fields = '';
	foreach my $field (@fields) {
		# print STDERR "display_product() - field: $field - value: $product_ref->{$field}\n";
		$product_fields .= display_field($product_ref, $field);
	}

	$template_data_ref->{front_image_html} = $front_image;
	$template_data_ref->{product_fields} = $product_fields;

	# special ingredients tags - were used for Open Beauty Facts
	# currently not working - should be migrated to knowledge panels

	# if ((defined $ingredients_text) and ($ingredients_text !~ /^\s*$/s) and (defined $special_tags{ingredients})) {
	# 	$template_data_ref->{special_ingredients_tags} = 'defined';

	# 	my $special_html = "";

	# 	foreach my $special_tag_ref (@{$special_tags{ingredients}}) {

	# 		my $tagid = $special_tag_ref->{tagid};
	# 		my $type = $special_tag_ref->{type};

	# 		if (   (($type eq 'without') and (not has_tag($product_ref, "ingredients", $tagid)))
	# 			or (($type eq 'with') and (has_tag($product_ref, "ingredients", $tagid))))
	# 		{

	# 			$special_html
	# 				.= "<li class=\"${type}_${tagid}_$lc\">"
	# 				. lang("search_" . $type) . " "
	# 				. display_taxonomy_tag_link($lc, "ingredients", $tagid)
	# 				. "</li>\n";
	# 		}

	# 	}

	# 	$template_data_ref->{special_html} = $special_html;
	# }

	# Packaging

	$template_data_ref->{packaging_image} = display_image_box($product_ref, 'packaging', \$minheight, $request_ref);

	# try to display packaging in the local language if available

	my $packaging_text = $product_ref->{packaging_text};

	my $packaging_text_lang = $product_ref->{lc};

	if ((defined $product_ref->{"packaging_text" . "_" . $lc}) and ($product_ref->{"packaging_text" . "_" . $lc} ne ''))
	{
		$packaging_text = $product_ref->{"packaging_text" . "_" . $lc};
		$packaging_text_lang = $lc;
	}

	if (not defined $packaging_text) {
		$packaging_text = "";
	}

	$packaging_text =~ s/\n/<br>/g;

	$template_data_ref->{packaging_text} = $packaging_text;
	$template_data_ref->{packaging_text_lang} = $packaging_text_lang;

	# packagings data structure
	$template_data_ref->{packagings} = $product_ref->{packagings};

	# other fields

	my $other_fields = "";
	foreach my $field (@ProductOpener::Config::display_other_fields) {
		# print STDERR "display_product() - field: $field - value: $product_ref->{$field}\n";
		$other_fields .= display_field($product_ref, $field);
	}

	if ($other_fields ne "") {
		$template_data_ref->{other_fields} = $other_fields;
	}

	$template_data_ref->{admin} = $request_ref->{admin};

	# Platform for producers: data quality issues and improvements opportunities

	if ($server_options{producers_platform}) {

		$template_data_ref->{display_data_quality_issues_and_improvement_opportunities}
			= display_data_quality_issues_and_improvement_opportunities($product_ref);

	}

	# photos and data sources

	my @other_editors = ();

	foreach my $editor (@{$product_ref->{editors_tags}}) {
		next if ((defined $product_ref->{creator}) and ($editor eq $product_ref->{creator}));
		next if ((defined $product_ref->{last_editor}) and ($editor eq $product_ref->{last_editor}));
		push @other_editors, $editor;
	}

	my $other_editors = "";

	foreach my $editor (sort @other_editors) {
		$other_editors
			.= "<a href=\"/facets"
			. canonicalize_tag_link("editors", get_string_id_for_lang("no_language", $editor)) . "\">"
			. $editor
			. "</a>, ";
	}
	$other_editors =~ s/, $//;

	my $creator_value = $product_ref->{creator} // "";
	my $creator
		= "<a href=\"/facets"
		. canonicalize_tag_link("editors", get_string_id_for_lang("no_language", $creator_value)) . "\">"
		. $creator_value . "</a>";
	my $last_editor_value = $product_ref->{last_editor} // "";
	my $last_editor
		= "<a href=\"/facets"
		. canonicalize_tag_link("editors", get_string_id_for_lang("no_language", $last_editor_value)) . "\">"
		. $last_editor_value . "</a>";

	if ($other_editors ne "") {
		$other_editors = "<br>\n" . lang_in_other_lc($request_lc, "also_edited_by") . " ${other_editors}.";
	}

	my $checked = "";
	if ((defined $product_ref->{checked}) and ($product_ref->{checked} eq 'on')) {
		my $last_checked_date = display_date_tag($product_ref->{last_checked_t});
		my $last_checker
			= "<a href=\"/facets"
			. canonicalize_tag_link("editors", get_string_id_for_lang("no_language", $product_ref->{last_checker}))
			. "\">"
			. $product_ref->{last_checker} . "</a>";
		$checked
			= "<br/>\n"
			. lang_in_other_lc($request_lc, "product_last_checked")
			. " $last_checked_date "
			. lang_in_other_lc($request_lc, "by")
			. " $last_checker.";
	}

	$template_data_ref->{created_date} = display_date_tag($product_ref->{created_t});
	$template_data_ref->{creator} = $creator;
	$template_data_ref->{last_modified_date} = display_date_tag($product_ref->{last_modified_t});
	$template_data_ref->{last_editor} = $last_editor;
	$template_data_ref->{other_editors} = $other_editors;
	$template_data_ref->{checked} = $checked;

	if (defined $User_id) {
		$template_data_ref->{display_field_states} = display_field($product_ref, 'states');
	}

	$template_data_ref->{display_product_history} = display_product_history($request_ref, $code, $product_ref)
		if $User{moderator};

	# x card

	# example:

	#<meta name="x:card" content="product">
	#<meta name="x:site" content="@iHeartRadio">
	#<meta name="x:creator" content="@iHeartRadio">
	#<meta name="x:title" content="24/7 Beatles — Celebrating 50 years of Beatlemania">
	#<meta name="x:image" content="http://radioedit.iheart.com/service/img/nop()/assets/images/05fbb21d-e5c6-4dfc-af2b-b1056e82a745.png">
	#<meta name="x:label1" content="Genre">
	#<meta name="x:data1" content="Classic Rock">
	#<meta name="x:label2" content="Location">
	#<meta name="x:data2" content="National">

	my $meta_product_image_url = "";
	if (defined $product_image_url) {
		$meta_product_image_url = <<HTML
<meta name="x:image" content="$product_image_url">
<meta property="og:image" content="$product_image_url">
HTML
			;
	}

	$request_ref->{header} .= <<HTML
<meta name="x:card" content="product">
<meta name="x:site" content="@<x_account>">
<meta name="x:creator" content="@<x_account>">
<meta name="x:title" content="$title">
<meta name="x:description" content="$description">
HTML
		;

	if (defined $product_ref->{brands}) {
		# print only first brand if multiple exist.
		my @brands = split(',', $product_ref->{brands});
		$request_ref->{header} .= <<HTML
<meta name="x:label1" content="$Lang{brands_s}{$lc}">
<meta name="x:data1" content="$brands[0]">
HTML
			;
	}

	# get most specific category (the last one)
	my $data2 = display_taxonomy_tag($lc, "categories", $product_ref->{categories_tags}[-1]);
	if ($data2) {
		$request_ref->{header} .= <<HTML
<meta name="x:label2" content="$Lang{categories_s}{$lc}">
<meta name="x:data2" content="$data2">
HTML
			;
	}

	$request_ref->{header} .= <<HTML
$meta_product_image_url

HTML
		;

	# Compute attributes and embed them as JSON
	# enable feature for moderators

	if ($request_ref->{user_preferences}) {

		# A result summary will be computed according to user preferences on the client side

		compute_attributes($product_ref, $lc, $request_ref->{cc}, $attributes_options_ref);

		my $product_attribute_groups_json
			= $json->encode({"attribute_groups" => $product_ref->{"attribute_groups_" . $lc}});
		my $preferences_text = lang("classify_products_according_to_your_preferences");

		$request_ref->{scripts} .= <<JS
<script type="text/javascript">
var page_type = "product";
var default_preferences = $options{attribute_default_preferences_json};
var preferences_text = "$preferences_text";
var product = $product_attribute_groups_json;
var product_type = "$options{product_type}";
</script>

<script src="$static_subdomain/js/dist/product-preferences.js"></script>
<script src="$static_subdomain/js/dist/product-search.js"></script>
JS
			;

		$request_ref->{initjs} .= <<JS
display_user_product_preferences("#preferences_selected", "#preferences_selection_form", function () { display_product_summary("#product_summary", product); });
display_product_summary("#product_summary", product);
JS
			;
	}
	$template_data_ref->{nutripatrol_url} = $nutripatrol_url;

	my $html_display_product;

	$template_data_ref->{categories} = $product_ref->{categories_tags} || [];
	$template_data_ref->{product_type_tag} = $product_ref->{product_type} // "";

	my $is_moderator = (is_admin_user($User_id) || $User{moderator}) ? 1 : 0;
	$template_data_ref->{is_moderator} = $is_moderator;
	$template_data_ref->{is_user} = defined($User_id) ? 1 : 0;

	process_template('web/pages/product/product_page.tt.html', $template_data_ref, \$html_display_product, $request_ref)
		|| ($html_display_product = "template error: " . $tt->error());
	$html .= $html_display_product;

	$request_ref->{content_ref} = \$html;
	$request_ref->{title} = $title;
	$request_ref->{description} = $description;
	$request_ref->{page_type} = "product";
	$request_ref->{page_format} = "banner";

	$log->trace("displayed product") if $log->is_trace();

	display_page($request_ref);

	return;
}

=head2 display_nutriscore_calculation_details_2021 ( $product_ref )

Warning: This function only works with Nutri-Score 2021.

Generates HTML code with information on how the Nutri-Score was computed for a particular product.

For each component of the Nutri-Score (energy, sugars etc.) it shows the input value,
the rounded value according to the Nutri-Score rules, and the corresponding points.

=cut

sub display_nutriscore_calculation_details_2021 ($product_ref) {

	my $version = "2021";
	my $nutriscore_grade = deep_get($product_ref, "nutriscore", $version, "grade");
	my $nutriscore_score = deep_get($product_ref, "nutriscore", $version, "score");
	my $nutriscore_data_ref = deep_get($product_ref, "nutriscore", $version, "data");

	my $beverage_view;

	if ($nutriscore_data_ref->{is_beverage}) {
		$beverage_view = lang("nutriscore_is_beverage");
	}
	else {
		$beverage_view = lang("nutriscore_is_not_beverage");
	}

	# Select message that explains the reason why the proteins points have been counted or not

	my $nutriscore_protein_info;
	if ($nutriscore_data_ref->{negative_points} < 11) {
		$nutriscore_protein_info = lang("nutriscore_proteins_negative_points_less_than_11");
	}
	elsif ((defined $nutriscore_data_ref->{is_cheese}) and ($nutriscore_data_ref->{is_cheese})) {
		$nutriscore_protein_info = lang("nutriscore_proteins_is_cheese");
	}
	elsif (
		(
				((defined $nutriscore_data_ref->{is_beverage}) and ($nutriscore_data_ref->{is_beverage}))
			and ($nutriscore_data_ref->{fruits_vegetables_nuts_colza_walnut_olive_oils_points} == 10)
		)
		or (    ((not defined $nutriscore_data_ref->{is_beverage}) or (not $nutriscore_data_ref->{is_beverage}))
			and ($nutriscore_data_ref->{fruits_vegetables_nuts_colza_walnut_olive_oils_points} == 5))
		)
	{

		$nutriscore_protein_info = lang("nutriscore_proteins_maximum_fruits_points");
	}
	else {
		$nutriscore_protein_info = lang("nutriscore_proteins_negative_points_greater_or_equal_to_11");
	}

	# Generate a data structure that we will pass to the template engine

	my $template_data_ref = {

		beverage_view => $beverage_view,
		is_fat => $nutriscore_data_ref->{is_fat},

		nutriscore_protein_info => $nutriscore_protein_info,

		score => $nutriscore_score,
		grade => uc($nutriscore_grade),
		positive_points => $nutriscore_data_ref->{positive_points},
		negative_points => $nutriscore_data_ref->{negative_points},

		# Details of positive and negative points, filled dynamically below
		# as the nutrients and thresholds are different for some products (beverages and fats)
		points_groups => []
	};

	my %points_groups = (
		"positive" => ["proteins", "fiber", "fruits_vegetables_nuts_colza_walnut_olive_oils"],
		"negative" => ["energy", "sugars", "saturated_fat", "sodium"],
	);

	foreach my $type ("positive", "negative") {

		# Initiate a data structure for the points of the group

		my $points_group_ref = {
			type => $type,
			points => $nutriscore_data_ref->{$type . "_points"},
			nutrients => [],
		};

		# Add the nutrients for the group
		foreach my $nutrient (@{$points_groups{$type}}) {

			my $nutrient_threshold_id = $nutrient;

			if (    (defined $nutriscore_data_ref->{is_beverage})
				and ($nutriscore_data_ref->{is_beverage})
				and (defined $points_thresholds{$nutrient_threshold_id . "_beverages"}))
			{
				$nutrient_threshold_id .= "_beverages";
			}
			if (($nutriscore_data_ref->{is_fat}) and ($nutrient eq "saturated_fat")) {
				$nutrient = "saturated_fat_ratio";
				$nutrient_threshold_id = "saturated_fat_ratio";
			}
			push @{$points_group_ref->{nutrients}},
				{
				id => $nutrient,
				points => $nutriscore_data_ref->{$nutrient . "_points"},
				maximum => scalar(@{$points_thresholds{$nutrient_threshold_id}}),
				value => $nutriscore_data_ref->{$nutrient},
				rounded => $nutriscore_data_ref->{$nutrient . "_value"},
				};
		}

		push @{$template_data_ref->{points_groups}}, $points_group_ref;
	}

	# Nutrition Score Calculation Template

	my $html;
	process_template('web/pages/product/includes/nutriscore_details.tt.html', $template_data_ref, \$html)
		|| return "template error: " . $tt->error();

	return $html;
}

=head2 data_to_display_nutrient_levels ( $product_ref )

Generates a data structure to display the nutrient levels (food traffic lights).

The resulting data structure can be passed to a template to generate HTML or the JSON data for a knowledge panel.

=head3 Arguments

=head4 Product reference $product_ref

=head3 Return values

Reference to a data structure with needed data to display.

=cut

sub data_to_display_nutrient_levels ($product_ref) {

	return if not defined $product_ref->{nutrient_levels};

	my $result_data_ref = {};

	$result_data_ref->{nutrient_levels} = [];

	foreach my $nutrient_level_ref (@nutrient_levels) {
		my ($nid, $low, $high) = @{$nutrient_level_ref};

		if (    (defined $product_ref->{nutrient_levels})
			and (defined $product_ref->{nutrient_levels}{$nid}))
		{
			my $nutrient_value = deep_get($product_ref, "nutrition", "aggregated_set", "nutrients", $nid, "value");

			push @{$result_data_ref->{nutrient_levels}},
				{
				nid => $nid,
				nutrient_level => $product_ref->{nutrient_levels}{$nid},
				evaluation => evaluate_nutrient_level($nid, $product_ref->{nutrient_levels}{$nid}),
				nutrient_name => display_taxonomy_tag($lc, "nutrients", "zz:$nid"),
				nutrient_quantity_in_grams => sprintf("%.2e", $nutrient_value) + 0.0,
				nutrient_in_quantity => sprintf(
					lang("nutrient_in_quantity"),
					display_taxonomy_tag($lc, "nutrients", "zz:$nid"),
					lang($product_ref->{nutrient_levels}{$nid} . "_quantity")
				),
				};
		}
	}

	return $result_data_ref;
}

=head2 data_to_display_nutriscore ($product_ref, $version = "2021", $target_lc = undef)

Generates a data structure to display the Nutri-Score.

The resulting data structure can be passed to a template to generate HTML or the JSON data for a knowledge panel.

=head3 Arguments

=head4 Product reference $product_ref

=head4 Nutri-Score version $version (optional, defaults to "2021")

=head4 Target language code $target_lc (optional, defaults to $lc)

=head3 Return values

Reference to a data structure with needed data to display.

=cut

sub data_to_display_nutriscore ($product_ref, $version = "2021", $target_lc = undef) {

	my $use_lc = $target_lc // $lc // "en";
	my $result_data_ref = {};

	# Nutri-Score data

	my @nutriscore_warnings = ();

	my $nutriscore_grade = deep_get($product_ref, "nutriscore", $version, "grade");
	my $nutriscore_data_ref = deep_get($product_ref, "nutriscore", $version, "data");
	# On old product revisions, nutriscore grade was in nutrition_grade_fr
	if ((not defined $nutriscore_grade) and ($version eq "2021")) {
		$nutriscore_grade = $product_ref->{"nutrition_grade_fr"};
		$nutriscore_data_ref = $product_ref->{nutriscore_data};
	}

	if ((defined $nutriscore_grade) and ($nutriscore_grade =~ /^[abcde]$/)) {

		$result_data_ref->{nutriscore_grade} = $nutriscore_grade;

		# Do not display a warning for water
		if (not(has_tag($product_ref, "categories", "en:spring-waters"))) {

			# Warning for nutrients estimated from ingredients
			if ($product_ref->{nutrition_score_warning_nutriments_estimated}) {
				push @nutriscore_warnings, lang("nutrition_grade_fr_nutriments_estimated_warning");
			}

			# Warning for tea and herbal tea in bags: state that the Nutri-Score applies
			# only when reconstituted with water only (no milk, no sugar)
			if (
				   (has_tag($product_ref, "categories", "en:tea-bags"))
				or (has_tag($product_ref, "categories", "en:herbal-teas-in-tea-bags"))
				# many tea bags are only under "en:teas", but there are also many tea beverages under "en:teas"
				or ((has_tag($product_ref, "categories", "en:teas"))
					and not(has_tag($product_ref, "categories", "en:tea-based-beverages")))
				)
			{
				push @nutriscore_warnings, lang("nutrition_grade_fr_tea_bags_note");
			}

			# Combined message when we miss both fruits and fiber
			if (    ($product_ref->{nutrition_score_warning_no_fiber})
				and (defined $product_ref->{nutrition_score_warning_no_fruits_vegetables_nuts})
				and ($product_ref->{nutrition_score_warning_no_fruits_vegetables_nuts} == 1))
			{
				push @nutriscore_warnings, lang("nutrition_grade_fr_fiber_and_fruits_vegetables_nuts_warning");
			}
			elsif ($product_ref->{nutrition_score_warning_no_fiber}) {
				push @nutriscore_warnings, lang("nutrition_grade_fr_fiber_warning");
			}
			elsif ($product_ref->{nutrition_score_warning_no_fruits_vegetables_nuts}) {
				push @nutriscore_warnings, lang("nutrition_grade_fr_no_fruits_vegetables_nuts_warning");
			}

			if ($product_ref->{nutrition_score_warning_fruits_vegetables_nuts_estimate}) {
				my $estimate_value = $product_ref->{nutriments}{"fruits-vegetables-nuts-estimate_100g"} // 0;
				push @nutriscore_warnings,
					sprintf(lang("nutrition_grade_fr_fruits_vegetables_nuts_estimate_warning"), $estimate_value);
			}
			if ($product_ref->{nutrition_score_warning_fruits_vegetables_nuts_from_category}) {
				push @nutriscore_warnings,
					sprintf(
					lang("nutrition_grade_fr_fruits_vegetables_nuts_from_category_warning"),
					display_taxonomy_tag(
						$lc, 'categories', $product_ref->{nutrition_score_warning_fruits_vegetables_nuts_from_category}
					),
					$product_ref->{nutrition_score_warning_fruits_vegetables_nuts_from_category_value}
					);
			}
			if ($product_ref->{nutrition_score_warning_fruits_vegetables_nuts_estimate_from_ingredients}) {
				push @nutriscore_warnings,
					sprintf(
					lang("nutrition_grade_fr_fruits_vegetables_nuts_estimate_from_ingredients_warning"),
					$product_ref->{nutrition_score_warning_fruits_vegetables_nuts_estimate_from_ingredients_value}
					);
			}
		}
	}
	# The Nutri-Score is unknown
	else {

		# Category without Nutri-Score: baby food, alcoholic beverages etc.
		if (has_tag($product_ref, "misc", "en:nutriscore-not-applicable")) {
			my $not_applicable_category = deep_get($product_ref, "nutriscore", $version, "not_applicable_category")
				// deep_get($product_ref, qw/nutriscore_data nutriscore_not_applicable_for_category/)
				// deep_get($product_ref, "nutriscore", ($version eq "2023" ? "2021" : "2023"),
				"not_applicable_category");

			my $category_name
				= (defined $not_applicable_category && $not_applicable_category ne "")
				? display_taxonomy_tag_name($use_lc, "categories", $not_applicable_category)
				: "";

			if (defined $category_name && $category_name =~ /\S/) {
				my $warning
					= f_lang_in_lc($use_lc, "f_nutriscore_not_applicable_for_category", {category => $category_name});
				$warning = f_lang_in_lc("en", "f_nutriscore_not_applicable_for_category", {category => $category_name})
					if $warning eq "";
				push @nutriscore_warnings, $warning;

				my $short_desc = f_lang_in_lc(
					$use_lc,
					"f_attribute_nutriscore_not_applicable_description",
					{category => $category_name}
				);
				$short_desc = f_lang_in_lc(
					"en",
					"f_attribute_nutriscore_not_applicable_description",
					{category => $category_name}
				) if $short_desc eq "";
				$result_data_ref->{nutriscore_unknown_reason_short} = $short_desc;
			}
			else {
				my $warning = lang_in_other_lc($use_lc, "nutriscore_not_applicable");
				$warning = lang_in_other_lc("en", "nutriscore_not_applicable") if $warning eq "";
				push @nutriscore_warnings, $warning;

				my $short_desc = lang_in_other_lc($use_lc, "attribute_nutriscore_not_applicable_description_short");
				$short_desc = lang_in_other_lc("en", "attribute_nutriscore_not_applicable_description_short")
					if $short_desc eq "";
				$result_data_ref->{nutriscore_unknown_reason_short} = $short_desc;
			}

			$result_data_ref->{nutriscore_grade} = "not-applicable";
			$result_data_ref->{nutriscore_unknown_reason} = "not_applicable";
		}
		else {

			$result_data_ref->{nutriscore_grade} = "unknown";

			# Missing category?
			if (has_tag($product_ref, "misc", "en:nutriscore-missing-category")) {
				push @nutriscore_warnings, lang("nutriscore_missing_category");
				$result_data_ref->{nutriscore_unknown_reason} = "missing_category";
				$result_data_ref->{nutriscore_unknown_reason_short} = lang("nutriscore_missing_category_short");
			}

			# Missing nutrition facts?
			if (has_tag($product_ref, "misc", "en:nutriscore-missing-nutrition-data")) {

				my $missing_nutrients = "";
				if (
					has_tag(
						$product_ref, "data_quality_warnings",
						"en:nutrition-data-per-serving-serving-quantity-is-not-recognized"
					)
					)
				{
					$missing_nutrients .= lang("missing_serving_size_value_and_or_unit");
				}
				else {
					foreach my $misc_tag (@{$product_ref->{misc_tags}}) {
						if ($misc_tag =~ /^en:nutriscore-missing-nutrition-data-(.*)$/) {
							$missing_nutrients .= display_taxonomy_tag_name($lc, "nutrients", $1) . ", ";
						}
					}
				}
				$missing_nutrients =~ s/, $//;

				my $missing_nutrition_mgs_details
					= has_tag($product_ref, "misc", "en:nutriscore-missing-prepared-nutrition-data")
					? "nutriscore_missing_prepared_nutrition_data_details"
					: "nutriscore_missing_nutrition_data_details";
				push @nutriscore_warnings,
					  lang("nutriscore_missing_nutrition_data") . "<p>"
					. lang($missing_nutrition_mgs_details) . " <b>"
					. $missing_nutrients . "</b>" . "</p>";

				if (not has_tag($product_ref, "misc", "en:nutriscore-missing-category")) {
					$result_data_ref->{nutriscore_unknown_reason} = "missing_nutrition_data";
					my $msg
						= has_tag($product_ref, "misc", "en:nutriscore-missing-prepared-nutrition-data")
						? "nutriscore_missing_prepared_nutrition_data_short"
						: "nutriscore_missing_nutrition_data_short";
					$result_data_ref->{nutriscore_unknown_reason_short} = lang($msg);
				}
				else {
					$result_data_ref->{nutriscore_unknown_reason} = "missing_category_and_nutrition_data";
					$result_data_ref->{nutriscore_unknown_reason_short}
						= lang("nutriscore_missing_category_and_nutrition_data_short");
				}
			}
		}
	}

	if (@nutriscore_warnings > 0) {
		$result_data_ref->{nutriscore_warnings} = \@nutriscore_warnings;
	}

	# Generate HTML for the details of the computation of the Nutri-Score if we computed one
	# only for version 2021
	if (    ($version eq "2021")
		and (defined $product_ref->{nutriscore_grade})
		and ($product_ref->{nutriscore_grade} =~ /^[a-e]$/))
	{
		$result_data_ref->{nutriscore_details} = display_nutriscore_calculation_details_2021($product_ref);
	}

	return $result_data_ref;
}

=head2 compare_product_nutrition_facts_to_categories ($product_ref, $target_cc, $max_number_of_categories)

Compares a product nutrition facts to average nutrition facts of each of its categories.

=head3 Arguments

=head4 Product reference $product_ref

=head4 Target country code $target_cc

=head4 Max number of categories $max_number_of_categories

If defined, we will limit the number of categories returned, and keep the most specific categories.

=head3 Return values

Reference to a comparisons data structure that can be passed to the data_to_display_nutrition_table() function.

=cut

sub compare_product_nutrition_facts_to_categories ($product_ref, $target_lc, $target_cc, $max_number_of_categories) {

	my @comparisons = ();

	if (    (defined $product_ref->{categories_tags})
		and (scalar @{$product_ref->{categories_tags}} > 0))
	{

		my $categories_stats_ref = $categories_stats_per_country{$target_cc};

		if (defined $categories_stats_ref) {

			foreach my $cid (@{$product_ref->{categories_tags}}) {

				next unless exists_taxonomy_tag('categories', $cid);

				if (    (defined $categories_stats_ref->{$cid})
					and (defined $categories_stats_ref->{$cid}{stats}))
				{
					push @comparisons,
						{
						id => $cid,
						name => display_taxonomy_tag($target_lc, 'categories', $cid),
						link => "/facets" . canonicalize_taxonomy_tag_link($target_lc, 'categories', $cid),
						nutrients => compare_nutrients($product_ref, $categories_stats_ref->{$cid}),
						count => $categories_stats_ref->{$cid}{count},
						n => $categories_stats_ref->{$cid}{n},
						};
				}
			}

			if ($#comparisons > -1) {
				@comparisons = sort {$a->{count} <=> $b->{count}} @comparisons;
				$comparisons[0]{show} = 1;
			}

			# Limit the number of categories returned
			if (defined $max_number_of_categories) {
				while (@comparisons > $max_number_of_categories) {
					pop @comparisons;
				}
			}
		}
	}

	return \@comparisons;
}

=head2 data_to_display_nutrition_table ( $product_ref, $comparisons_ref )

Generates a data structure to display a nutrition table.

The nutrition table can be the nutrition table of a product, or of a category (stats for the categories).

In the case of a product, extra columns can be added to compare the product nutrition facts to the average for its categories.

The resulting data structure can be passed to a template to generate HTML or the JSON data for a knowledge panel.

=head3 Arguments

=head4 Product reference $product_ref

=head4 Comparisons reference $product_ref

Reference to an array with nutrition facts for 1 or more categories.

=head4 Include input sets in the table $include_input_sets (default: 0)

If set to 1, we will include in the table the nutrition facts for each of the nutrition input sets of the product (if any), without comparisons.
If set to 0, we will only include the nutrition facts for the aggregated set + the comparisons.

=head3 Return values

Reference to a data structure with needed data to display.

=cut

sub data_to_display_nutrition_table ($product_ref, $comparisons_ref, $request_ref, $include_input_sets = 0) {

	my $template_data_ref = {};
	# This function populates a data structure that is used by the template to display the nutrition facts table
	if ((defined $product_ref->{product_type}) && ($product_ref->{product_type} eq "petfood")) {
		$template_data_ref = {

			nutrition_table => {
				id => "analytical_constituents",
				header => {
					name => lang('analytical_constituents'),
					columns => [],
				},
				rows => [],
			},
		};
	}

	# food
	else {
		$template_data_ref = {

			nutrition_table => {
				id => "nutrition",
				header => {
					name => lang('nutrition_data_table'),
					columns => [],
				},
				rows => [],
			},
		};
	}

	# List of columns
	my @cols = ();

	# Data for each column
	my %columns = ();

	# We can have data for the product as sold, and/or prepared
	# We display only one column for the product, the one that is in the aggregated set

	my $preparation = deep_get($product_ref, "nutrition", "aggregated_set", "preparation");

	if (defined $preparation) {

		my $col_name = lang("preparation_" . $preparation);
		my $per = deep_get($product_ref, "nutrition", "aggregated_set", "per");

		# per is always either 100g or 100ml for food and per 1kg for petfood
		my $name_per_xxg;
		if ((defined $product_ref->{product_type}) && ($product_ref->{product_type} eq "petfood")) {
			$name_per_xxg = $col_name . "<br>" . lang("analytical_constituents_per_1kg");
		}
		else {
			$name_per_xxg = $col_name . "<br>" . lang("nutrition_data_per_100g");
		}

		$columns{$preparation . "_" . $per} = {
			scope => "product",
			preparation => $preparation,
			per => $per,
			name => $name_per_xxg,
			short_name => $per,
			class => "product",
		};

		push @cols, $preparation . "_" . $per;
	}

	# Comparisons with other products, categories, recommended daily values etc.
	if ((not $include_input_sets) and (defined $comparisons_ref) and (scalar @{$comparisons_ref} > 0)) {

		# Add a comparisons array to the template data structure

		$template_data_ref->{comparisons} = [];

		my $i = 0;

		foreach my $comparison_ref (@{$comparisons_ref}) {

			my $col_id = "compare_" . $i;

			push @cols, $col_id;

			$columns{$col_id} = {
				"scope" => "comparisons",
				"name" => lang("compared_to") . lang("sep") . ": " . $comparison_ref->{name},
				"class" => $col_id,
			};

			$log->debug("displaying nutrition table comparison column",
				{colid => $col_id, id => $comparison_ref->{id}, name => $comparison_ref->{name}})
				if $log->is_debug();

			my $checked = 0;
			if (defined $comparison_ref->{show}) {
				$checked = 1;
			}
			else {
				$request_ref->{styles} .= <<CSS
.$col_id { display:none }
CSS
					;
			}

			my $checked_html = "";
			if ($checked) {
				$checked_html = ' checked="checked"';
			}

			push @{$template_data_ref->{comparisons}},
				{
				col_id => $col_id,
				checked => $checked,
				name => $comparison_ref->{name},
				link => $comparison_ref->{link},
				count => $comparison_ref->{count},
				};

			$i++;
		}
	}

	# Display a column for each of the nutrition input sets
	my $input_sets = deep_get($product_ref, "nutrition", "input_sets");
	if (($include_input_sets) and (defined $input_sets)) {

		my $i = 0;

		foreach my $input_set_ref (@$input_sets) {

			my $col_id = "input_set_" . $i;

			push @cols, $col_id;

			my $preparation = deep_get($input_set_ref, "preparation");
			my $per = deep_get($input_set_ref, "per");
			my $per_quantity = deep_get($input_set_ref, "per_quantity");
			my $per_unit = deep_get($input_set_ref, "per_unit");

			my $per_lang = lang("per_" . $per);
			if (($per eq 'serving') and (defined $per_quantity) and (defined $per_unit)) {
				$per_lang .= " (" . $per_quantity . " " . $per_unit . ")";
			}

			my $source = deep_get($input_set_ref, "source");

			my $col_name = lang("preparation_" . $preparation) . " " . $per_lang . " (" . $source . ")";

			$columns{$col_id} = {
				scope => "product",
				preparation => $preparation,
				per => $per,
				name => $col_name,
				short_name => $per,
				class => "product",
			};

			$i++;
		}
	}

	# Stats for categories

	if (defined $product_ref->{stats}) {

		foreach my $col_id ('mean', 'std', 'min', '10', '50', '90', 'max') {
			push @cols, $col_id;
			$columns{$col_id} = {
				"scope" => "categories",
				"name" => lang("nutrition_data_per_" . $col_id),
				"class" => "stats",
			};
		}

		if ($product_ref->{id} ne 'search') {

			# Show checkbox to display/hide stats for the category

			$template_data_ref->{category_stats} = 1;
		}
	}

	# Data for the nutrition table header

	foreach my $col_id (@cols) {

		$columns{$col_id}{col_id} = $col_id;
		push(@{$template_data_ref->{nutrition_table}{header}{columns}}, $columns{$col_id});

	}

	# Data for the nutrition table body

	# Display estimate of fruits, vegetables, nuts from the analysis of the ingredients list
	$log->debug("displaying nutrition table, nutrient table", {nutrient_table => $nutrient_table}) if $log->is_debug();
	my @nutrients = @{$nutrients_tables{$nutrient_table || "off_europe"}}
		;    # Note: some tests may not have $nutrient_table initialized

	my $decf = get_decimal_formatter($lc);
	my $perf = get_percent_formatter($lc, 0);

	# Nutrition values are stored in a language independent format (e.g. 1.1 and 1300.366),
	# so they have to be formatted to use the decimal and thousand separators of the current language.
	# Values that are not numbers (e.g. "?") are returned unchanged.
	# Long decimal values (3+ decimal places or scientific notation) are rounded to 1 decimal
	# when >= 1 (Issue #14035), or to 2 significant fractional digits when < 1.
	my $format_value = sub ($value) {
		# accept numbers in the e notation, e.g. 7.18e-05, and reject other values like "?"
		if (defined($value) and ($value =~ /^[+-]?($number_regexp)(?:[eE][+-]?\d+)?$/)) {
			my $num_str = "$value";
			my $abs_val = abs($value);
			if (($abs_val > 0) and (($num_str =~ /\.\d{3,}/) or ($num_str =~ /e/i))) {
				my $max_decimals = 1;
				if ($abs_val < 1) {
					if (sprintf('%e', $abs_val) =~ /e-0*(\d+)$/) {
						$max_decimals = $1 + 1;
						$max_decimals = 15 if $max_decimals > 15;
					}
				}
				return get_decimal_formatter($lc, $max_decimals)->format($value);
			}
			return $decf->format($value);
		}
		return $value;
	};

	foreach my $nutrient (@nutrients) {

		next if $nutrient =~ /^\#/;
		my $nid = $nutrient;
		$nid =~ s/^(-|!)+//g;
		$nid =~ s/-$//g;

		# Skip "energy-kcal" and "energy-kj" as we will display "energy" which has both
		next if (($nid eq "energy-kcal") or ($nid eq "energy-kj"));

		# Determine if the nutrient should be shown
		my $shown = 0;

		# Check if we have a value for the nutrient (product) that is not estimated,
		# or for the category (stats)
		my $nutrient_value = deep_get($product_ref, "nutrition", "aggregated_set", "nutrients", $nid, "value");
		my $nutrient_source = deep_get($product_ref, "nutrition", "aggregated_set", "nutrients", $nid, "source");

		if (   ((defined $nutrient_value) and (defined $nutrient_source) and ($nutrient_source ne 'estimate'))
			or (deep_exists($product_ref, "values", $nid, "mean")))
		{
			$shown = 1;
			$log->debug("showing nutrient in nutrition table", {nid => $nid}) if $log->is_debug();
		}
		# Show rows that are important (id with a starting !) or the id is search
		# as we have only 1 or 2 nutrients for search graphs
		elsif (($nutrient =~ /^!/) or ((defined $product_ref->{id}) and ($product_ref->{id} eq 'search'))) {
			$shown = 1;
			$log->debug("showing nutrient in nutrition table even if no value", {nid => $nid})
				if $log->is_debug();
		}

		if ($shown) {

			# Level of the nutrient: 0 for main nutrients, 1 for sub-nutrients, 2 for sub-sub-nutrients
			my $level = 0;

			if ($nutrient =~ /^!?-/) {
				$level = 1;
				if ($nutrient =~ /^!?--/) {
					$level = 2;
				}
			}

			# Name of the nutrient

			my $name;
			my $unit = "g";

			if (exists_taxonomy_tag("nutrients", "zz:$nid")) {
				$name = display_taxonomy_tag($lc, "nutrients", "zz:$nid");
				$unit = get_property("nutrients", "zz:$nid", "unit:en") // 'g';
				# The taxonomy stores kj in lowercase (used by the API), the SI symbol for kilojoule is kJ
				$unit eq 'kj' and $unit = 'kJ';
			}

			my @columns;

			foreach my $col_id (@cols) {

				my $values;    # Value for row
				my $col_class = $columns{$col_id}{class};
				my $percent;

				my $rdfa = '';    # RDFA property for row

				my $col_type;

				# Stats for categories
				if ((defined $col_class) and ($col_class eq 'stats')) {
					$col_type = "category_stats";
					my $stat_value = deep_get($product_ref, "values", $nid, $col_id);
					if (defined $stat_value) {

						# energy-kcal is already in kcal
						if ($nid eq 'energy-kcal') {
							$stat_value = $format_value->($stat_value);
						}
						else {
							$stat_value = $format_value->(g_to_unit($stat_value, $unit));
						}

						$values = "$stat_value " . get_unit_label_for_nutrient($nid, $unit);
					}
					else {
						$values = '?';
					}
				}
				# comparisons
				elsif ($col_id =~ /compare_(.*)/) {    #comparisons
					$col_type = "comparison";

					my $comparison_ref = $comparisons_ref->[$1];
					my $value = deep_get($comparison_ref, "nutrients", $nid, "mean");
					my $value_percent = deep_get($comparison_ref, "nutrients", $nid, "mean_percent");
					# Keep the unformatted value, as $value is replaced by its formatted version below
					my $unformatted_value = $value;

					if (defined $comparison_ref->{nutrients}{$nid}) {
						# energy-kcal is already in kcal
						if ($nid eq 'energy-kcal') {
							$value = $format_value->($value);
						}
						else {
							$value = $format_value->(g_to_unit($value, $unit));
						}
					}

					if (defined $value) {
						$values = "$value " . get_unit_label_for_nutrient($nid, $unit);
					}

					if (   (not defined $value)
						or ($comparison_ref->{nutrients}{$nid} eq ''))
					{
						$values = '?';
					}
					elsif (($nid eq "energy") or ($nid eq "energy-from-fat")) {
						# Use the actual value in kcal if we have it
						my $value_in_kcal = deep_get($comparison_ref, "nutrients", $nid . "-kcal", "mean");
						# Otherwise convert the value in kj
						if (not defined $value_in_kcal) {
							$value_in_kcal = g_to_unit($unformatted_value, 'kcal');
						}
						# kcal values are displayed as integers
						$values .= " (" . $format_value->(sprintf("%.0f", $value_in_kcal)) . ' kcal)';
					}

					$percent = deep_get($comparison_ref, "nutrients", $nid, "mean_percent");
					if ((defined $percent) and ($percent ne '')) {

						my $percent_numeric_value = $percent;
						$percent = $perf->format($percent / 100.0);
						# issue 2273 -  minus signs are rendered with different characters in different locales, e.g. Finnish
						# so just test positivity of numeric value
						if ($percent_numeric_value > 0) {
							# the plus sign can include directionality marks in RTL locales
							$percent = $perf->plus_sign . $percent;
						}
						# If percent is close to 0, just display an approximate 0 %
						if (sprintf("%.0f", $percent_numeric_value) eq "0") {
							$values .= " (~" . $perf->format(0) . ")";
						}
						else {
							$values .= " (" . $percent . ")";
						}
					}
				}
				else {
					# We will determine the path prefix to get nutrient data for the column based on its id:
					# id = input_set_[index] : nutrition, input_sets, [index], nutrients
					# otherwise: nutrition, aggregated_set, nutrients

					my @nutrients_path = ("nutrition", "aggregated_set", "nutrients");
					if ($col_id =~ /^input_set_(\d+)$/) {
						my $input_set_index = $1;
						@nutrients_path = ("nutrition", "input_sets", $input_set_index, "nutrients");
					}

					$col_type = "normal";
					my $value_unit = "";
					my $value = deep_get($product_ref, @nutrients_path, $nid, "value");
					my $nutrient_set_unit = deep_get($product_ref, @nutrients_path, $nid, "unit");
					# If the nid and we don't have a value, check if we have a value for energy-kj (energy is not present on input sets)
					if (($nid eq "energy") and (not defined $value)) {
						$value = deep_get($product_ref, @nutrients_path, "energy-kj", "value");
						$nutrient_set_unit = deep_get($product_ref, @nutrients_path, "energy-kj", "unit");
					}
					# If we don't have a value for energy-kj, check if we have a value for energy-kcal
					if (($nid eq "energy") and (not defined $value)) {
						$value = deep_get($product_ref, @nutrients_path, "energy-kcal", "value");
						$nutrient_set_unit = deep_get($product_ref, @nutrients_path, "energy-kcal", "unit");
						if (defined $value) {
							# We will display ? for the energy in kj, but we will display the kcal value
							$value = '?';
						}
					}

					# Keep a version of the value formatted for the current language,
					# so that it can also be used for the % DV value added below
					my $formatted_value = $value;

					# FIXME: if the packaging / manufacturer input set has the nutrient in the unspecified_nutrients array,
					# we used to display a "-" sign."
					if (0) {
						# The nutrient is not indicated on the package, display a minus sign
						$value_unit = '-';
					}
					elsif (not defined $value) {
						$value_unit = '?';
					}
					else {

						$formatted_value = $format_value->($value);

						if (defined $nutrient_set_unit) {
							$value_unit = "$formatted_value " . get_unit_label_for_nutrient($nid, $nutrient_set_unit);
						}
						else {
							$value_unit = $formatted_value;
						}

						my $modifier = deep_get($product_ref, @nutrients_path, $nid, "modifier");

						if (defined $modifier) {
							$value_unit = $modifier . " " . $value_unit;
						}

						if (($nid eq "energy") or ($nid eq "energy-from-fat")) {
							# Use the actual value in kcal if we have it
							my $value_in_kcal = deep_get($product_ref, @nutrients_path, $nid . "-kcal", "value");
							# Otherwise convert the value in kj
							if (not defined $value_in_kcal) {
								if ($value ne '?') {
									$value_in_kcal = g_to_unit($value, 'kcal');
								}
								else {
									$value_in_kcal = '?';
								}
							}
							# kcal values are displayed as integers
							($value_in_kcal ne '?') and $value_in_kcal = sprintf("%.0f", $value_in_kcal);
							$value_unit .= "<br>(" . $format_value->($value_in_kcal) . ' kcal)';
						}
					}

					# Add % DV if applicable
					if ($col_id eq $product_ref->{nutrition}{aggregated_set}{per}) {
						if (    (defined $value)
							and (defined $unit)
							and ($nutrient_set_unit eq '% DV'))
						{
							$value_unit .= ' (' . $formatted_value . ' ' . $nutrient_set_unit . ')';
						}
					}

					if (defined $value) {
						my $property = $nid;
						$property =~ s/-([a-z])/ucfirst($1)/eg;
						$property .= "Per100g";
						$rdfa = " property=\"food:$property\" content=\"" . $value . "\"";
					}

					$values = $value_unit;
				}

				my $cell_data_ref = {
					value => $values,
					rdfa => $rdfa,
					class => $col_class,
					percent => $percent,
					type => $col_type,
				};

				push(@columns, $cell_data_ref);
			}

			# Add the row data to the template
			push @{$template_data_ref->{nutrition_table}{rows}},
				{
				nid => $nid,
				level => $level,
				name => $name,
				columns => \@columns,
				};
		}
	}
	return $template_data_ref;
}

=head2 display_taxonomy_api ( $request_ref )

Generate an extract of a taxonomy for specific tags, fields and languages,
and return it as a JSON object.

Accessed through the /api/v2/taxonomy API

e.g. https://world.openfoodfacts.org/api/v2/taxonomy?tagtype=labels&tags=en:organic,en:fair-trade&fields=name,description,children&include_children=1&lc=en,fr

=head3 Arguments

=head4 request object reference $request_ref

=cut

sub display_taxonomy_api ($request_ref) {

	my $tagtype = single_param('tagtype');
	my $tags = single_param('tags');
	my @tags = split(/,/, $tags);

	my $options_ref = {};

	foreach my $field (qw(fields include_children include_parents include_root_entries)) {
		if (defined single_param($field)) {
			$options_ref->{$field} = single_param($field);
		}
	}

	my $taxonomy_ref = generate_tags_taxonomy_extract($tagtype, \@tags, $options_ref, \@lcs);

	$request_ref->{structured_response} = $taxonomy_ref;

	display_structured_response($request_ref);

	return;
}

=head2 display_product_api ( $request_ref )

Return product data in JSON format.

This function is used only for api v0, v1 and v2. API v3 + uses APIProductRead.pm

=cut

sub display_product_api ($request_ref) {

	my $cc = $request_ref->{cc};

	# Is a sample product requested?
	if ((defined $request_ref->{code}) and ($request_ref->{code} eq "example")) {

		$request_ref->{code}
			= $options{"sample_product_code_country_${cc}_language_${lc}"}
			|| $options{"sample_product_code_country_${cc}"}
			|| $options{"sample_product_code_language_${lc}"}
			|| $options{"sample_product_code"}
			|| "";
	}

	my $code = normalize_code($request_ref->{code});
	my $product_id = product_id_for_owner($Owner_id, $code);

	# Check that the product exist, is published, is not deleted, and has not moved to a new url

	$log->debug("display_product_api", {code => $code, params => {CGI::Vars()}}) if $log->is_debug();

	my %response = ();

	$response{code} = $code;

	my $product_ref;

	my @app_fields = qw(product_name brands quantity);

	my $request_lc = $request_ref->{lc};

	my $rev = single_param("rev");
	local $log->context->{rev} = $rev;
	if (defined $rev) {
		$log->debug("displaying product revision") if $log->is_debug();
		$product_ref = retrieve_product($product_id, 0, $rev);
	}
	else {
		$product_ref = retrieve_product($product_id);
	}

	if (not is_valid_code($code)) {

		$log->debug("invalid code", {code => $code, original_code => $request_ref->{code}}) if $log->is_debug();
		$response{status} = 0;
		$response{status_verbose} = 'no code or invalid code';
	}
	elsif ((not defined $product_ref) or (not defined $product_ref->{code})) {
		if (($request_ref->{api_version} // 0) >= 1) {
			$request_ref->{status_code} = 404;
		}
		$response{status} = 0;
		$response{status_verbose} = 'product not found';
	}
	elsif ( (not $server_options{private_products})
		and (defined $product_ref->{product_type})
		and ($product_ref->{product_type} ne $options{product_type}))
	{

		# If the product has a product_type and it is not the product_type of the server,
		# redirect to the correct server if the request includes a matching product_type parameter (or the "all" product type)
		# If we are on the producers platform, don't redirect as we have only one server for all flavors

		my $requested_product_type = single_param("product_type");
		if (    (defined $requested_product_type)
			and (($requested_product_type eq "all") or ($requested_product_type eq $product_ref->{product_type})))
		{
			my $status_code = 302;
			# If the method is POST, PUT, PATCH or DELETE, return a 307 status code
			if ($request_ref->{api_method} =~ /^(POST|PUT|PATCH|DELETE)$/) {
				$status_code = 307;
			}
			redirect_to_url($request_ref, $status_code,
				format_subdomain($request_ref->{subdomain}, $product_ref->{product_type}) . "/"
					. $request_ref->{original_query_string});
		}
		else {
			$request_ref->{status_code} = 404;
			$response{status} = 0;
			$response{status_verbose} = 'product found with a different product type: ' . $product_ref->{product_type};
		}
	}
	else {
		$response{status} = 1;
		$response{status_verbose} = 'product found';

		add_images_urls_to_product($product_ref, $lc);

		$response{product} = $product_ref;

		# If the request specified a value for the fields parameter, return only the fields listed

		my $customized_product_ref
			= customize_response_for_product($request_ref, $product_ref, single_param('fields') || 'all');

		$response{product} = $customized_product_ref;

		# Disable nested ingredients in ingredients field (bug #2883)

		# 2021-02-25: we now store only nested ingredients, flatten them if the API is <= 1

		if (not defined $request_ref->{api_version} or $request_ref->{api_version} <= 1) {

			if (defined $product_ref->{ingredients}) {

				flatten_sub_ingredients($product_ref);

				foreach my $ingredient_ref (@{$product_ref->{ingredients}}) {
					# Delete sub-ingredients, keep only flattened ingredients
					exists $ingredient_ref->{ingredients} and delete $ingredient_ref->{ingredients};
				}
			}
		}

		# Return blame information
		if (single_param("blame")) {
			my $path = product_path_from_id($product_id);
			my $changes_ref = retrieve_object("$BASE_DIRS{PRODUCTS}/$path/changes");
			if (not defined $changes_ref) {
				$changes_ref = [];
			}
			$response{blame} = {};
			compute_product_history_and_completeness($product_ref, $changes_ref, $response{blame});
		}
	}

	$request_ref->{structured_response} = \%response;

	display_structured_response($request_ref);

	return;
}

sub display_rev_info ($product_ref, $rev) {

	my $code = $product_ref->{code};

	my $path = product_path($product_ref);
	my $changes_ref = retrieve_object("$BASE_DIRS{PRODUCTS}/$path/changes");
	if (not defined $changes_ref) {
		return '';
	}

	my $change_ref = $changes_ref->[$rev - 1];

	my $date = display_date_tag($change_ref->{t});
	my $userid = get_change_userid_or_uuid($change_ref);
	my $user = display_tag_link('editors', $userid);
	my $previous_link = qw{};
	my $product_url = product_url($product_ref);
	if ($rev > 1) {
		$previous_link = $product_url . '?rev=' . ($rev - 1);
	}

	my $next_link = qw{};
	if ($rev < scalar @{$changes_ref}) {
		$next_link = $product_url . '?rev=' . ($rev + 1);
	}

	my $comment = _format_comment($change_ref->{comment});

	my $template_data_ref = {
		lang => \&lang,
		rev_number => $rev,
		date => $date,
		user => $user,
		comment => $comment,
		previous_link => $previous_link,
		current_link => $product_url,
		next_link => $next_link,
	};

	my $html;
	process_template('web/pages/product/includes/display_rev_info.tt.html', $template_data_ref, \$html)
		|| return 'template error: ' . $tt->error();
	return $html;

}

=head2 get_product_history_revisions ( $product_ref, $max_revisions = undef )

Load the changes history of a product, and return the list of revisions, most recent first.

It is used both to display the history on the website, and to create the product history knowledge panel.

=head3 Arguments

=head4 product reference $product_ref

=head4 maximum number of revisions $max_revisions (optional)

If specified, only the $max_revisions most recent revisions are returned.

=head3 Return value

Reference to an array of revisions. Each revision is a hash with the following keys:
number, t (timestamp), userid, uuid, app_version, clientid, diffs (text describing the changes) and comment.

=cut

sub get_product_history_revisions ($product_ref, $max_revisions = undef) {

	my @revisions = ();

	if ((not defined $product_ref->{rev}) or ($product_ref->{rev} <= 0)) {
		return \@revisions;
	}

	my $path = product_path($product_ref);
	my $changes_ref = retrieve_object("$BASE_DIRS{PRODUCTS}/$path/changes");
	if (not defined $changes_ref) {
		$changes_ref = [];
	}

	my $current_rev = $product_ref->{rev};

	foreach my $change_ref (reverse @{$changes_ref}) {

		last if ((defined $max_revisions) and (scalar @revisions >= $max_revisions));

		my $change_rev = $change_ref->{rev};

		if (not defined $change_rev) {
			$change_rev = $current_rev;
		}

		$current_rev--;

		push @revisions,
			{
			number => $change_rev,
			t => $change_ref->{t},
			userid => get_change_userid_or_uuid($change_ref),
			uuid => $change_ref->{app_uuid},
			app_version => $change_ref->{app_version},
			clientid => $change_ref->{clientid},
			diffs => compute_changes_diff_text($change_ref),
			comment => _format_comment($change_ref->{comment}),
			};
	}

	return \@revisions;
}

sub display_product_history ($request_ref, $code, $product_ref) {

	if ($product_ref->{rev} <= 0) {
		return;
	}

	my $revisions_ref = get_product_history_revisions($product_ref);

	foreach my $revision_ref (@{$revisions_ref}) {
		$revision_ref->{date} = display_date_tag($revision_ref->{t});
	}

	my $template_data_ref = {
		lang => \&lang,
		display_editor_link => sub ($uid) {
			return display_tag_link('editors', $uid);
		},
		this_product_url => product_url($product_ref),
		revisions => $revisions_ref,
		product => $product_ref,
	};

	my $html;
	process_template('web/pages/product/includes/edit_history.tt.html', $template_data_ref, \$html, $request_ref)
		|| return 'template error: ' . $tt->error();
	return $html;

}

sub display_structured_response ($request_ref) {
	# directly serve structured data from $request_ref->{structured_response}

	write_http_response_headers($request_ref);

	$log->debug(
		"Displaying structured response",
		{
			json => single_param("json"),
			jsonp => single_param("jsonp"),
			xml => single_param("xml"),
			rss => scalar $request_ref->{rss}
		}
	) if $log->is_debug();

	if (single_param("xml")) {

		# my $xs = XML::Simple->new(NoAttr => 1, NumericEscape => 2);
		my $xs = XML::Simple->new(NumericEscape => 2);

		# without NumericEscape => 2, the output should be UTF-8, but is in fact completely garbled
		# e.g. <categories>Frais,Produits laitiers,Desserts,Yaourts,Yaourts aux fruits,Yaourts sucrurl>http://static.openfoodfacts.net/images/products/317/657/216/8015/front.15.400.jpg</image_url>

		# https://github.com/openfoodfacts/openfoodfacts-server/issues/463
		# remove the languages field which has keys like "en:english"
		# keys with the : character break the XML export

		# Remove some select fields from products before rendering them.
		# Note: use "state" to avoid re-initializing the array. This can be seen as a premature optimisation
		# here but this new perl feature can be used at other places to encapsulate large lists while avoiding
		# inefficiencies from reinitialization.
		my @product_fields_to_delete = ("languages", "category_properties", "categories_properties");

		remove_fields($request_ref->{structured_response}{product}, \@product_fields_to_delete);

		if (defined $request_ref->{structured_response}{products}) {
			foreach my $product_ref (@{$request_ref->{structured_response}{products}}) {
				remove_fields($product_ref, \@product_fields_to_delete);
			}
		}

		my $xml
			= "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
			. $xs->XMLout($request_ref->{structured_response});  # noattr -> force nested elements instead of attributes

		my $status_code = $request_ref->{status_code} // "200";
		print header(
			-status => $status_code,
			-type => 'text/xml',
			-charset => 'utf-8',
		) . $xml;

	}
	elsif ($request_ref->{rss}) {
		display_structured_response_opensearch_rss($request_ref);
	}
	else {
		# We need to output binary UTF8 encoded JSON
		my $data = $json_utf8->encode($request_ref->{structured_response});

		my $jsonp = undef;

		if (defined single_param('jsonp')) {
			$jsonp = single_param('jsonp');
		}
		elsif (defined single_param('callback')) {
			$jsonp = single_param('callback');
		}

		my $status_code = $request_ref->{status_code} // 200;

		if (defined $jsonp) {
			$jsonp =~ s/[^a-zA-Z0-9_]//g;
			print header(
				-status => $status_code,
				-type => 'text/javascript',
				-charset => 'utf-8',
				)
				. $jsonp . "("
				. $data . ");";
		}
		else {
			print header(
				-status => $status_code,
				-type => 'application/json',
				-charset => 'utf-8',
			) . $data;
		}
	}

	my $r = Apache2::RequestUtil->request();
	$r->rflush;
	$r->status(200);

	log_request_stats($request_ref->{stats});
	exit();
}

sub display_structured_response_opensearch_rss ($request_ref) {

	my $xs = XML::Simple->new(NumericEscape => 2);

	my $short_name = $options{site_name};
	my $long_name = $short_name;
	if ($request_ref->{cc} eq 'world') {
		$long_name .= " " . uc($lc);
	}
	else {
		$long_name .= " " . uc($request_ref->{cc}) . "/" . uc($lc);
	}

	$long_name = $xs->escape_value(encode_utf8($long_name));
	$short_name = $xs->escape_value(encode_utf8($short_name));
	my $query_link
		= $xs->escape_value(encode_utf8($request_ref->{formatted_subdomain} . $request_ref->{current_link} . "&rss=1"));
	my $description
		= $xs->escape_value(encode_utf8($options{site_name} . ' – ' . lang("search_description_opensearch")));

	my $search_terms = $xs->escape_value(encode_utf8(decode utf8 => single_param('search_terms')));
	my $count = $xs->escape_value($request_ref->{structured_response}{count});
	my $skip = $xs->escape_value($request_ref->{structured_response}{skip});
	my $page_size = $xs->escape_value($request_ref->{structured_response}{page_size});
	my $page = $xs->escape_value($request_ref->{structured_response}{page});

	my $xml = <<XML
<?xml version="1.0" encoding="UTF-8"?>
 <rss version="2.0"
      xmlns:opensearch="https://a9.com/-/spec/opensearch/1.1/"
      xmlns:atom="https://www.w3.org/2005/Atom">
   <channel>
     <title>$long_name</title>
     <link>$query_link</link>
     <description>$description</description>
     <opensearch:totalResults>$count</opensearch:totalResults>
     <opensearch:startIndex>$skip</opensearch:startIndex>
     <opensearch:itemsPerPage>${page_size}</opensearch:itemsPerPage>
     <atom:link rel="search" type="application/opensearchdescription+xml" href="$request_ref->{formatted_subdomain}/cgi/opensearch.pl"/>
     <opensearch:Query role="request" searchTerms="${search_terms}" startPage="$page" />
XML
		;

	if (defined $request_ref->{structured_response}{products}) {
		foreach my $product_ref (@{$request_ref->{structured_response}{products}}) {
			my $item_title = product_name_brand_quantity($product_ref);
			$item_title = $product_ref->{code} unless $item_title;
			my $item_description = $xs->escape_value(encode_utf8(sprintf(lang("product_description"), $item_title)));
			$item_title = $xs->escape_value(encode_utf8($item_title));
			my $item_link
				= $xs->escape_value(encode_utf8($request_ref->{formatted_subdomain} . product_url($product_ref)));

			$xml .= <<XML
     <item>
       <title>$item_title</title>
       <link>$item_link</link>
       <description>$item_description</description>
     </item>
XML
				;
		}
	}

	$xml .= <<XML
   </channel>
 </rss>
XML
		;

	print header(-type => 'application/rss+xml', -charset => 'utf-8') . $xml;

	return;
}

sub display_recent_changes ($request_ref, $query_ref, $limit, $page) {

	# Deep offsets are expensive to serve and cheap to ask for, so the number of changes that can
	# be skipped before the first one is bounded
	my $max_skip = $options{max_recent_changes_skip} // 10_000;

	add_params_and_filters_to_query($request_ref, $query_ref);

	if (defined $limit) {
	}
	elsif (defined $request_ref->{page_size}) {
		$limit = $request_ref->{page_size};
	}
	else {
		$limit = $options{default_recent_changes_page_size};
	}

	if ($limit > $options{max_recent_changes_page_size}) {
		$limit = $options{max_recent_changes_page_size};
	}

	# A page size of 0 (page_size=0, or a value that is not a number) would make the pagination
	# divide by zero, and MongoDB would read a limit of 0 as "no limit"
	$limit = 1 if $limit < 1;

	$request_ref->{page_size} = $limit;

	my $skip = 0;
	if (defined $page) {
		$skip = ($page - 1) * $limit;
	}
	elsif (defined $request_ref->{page}) {
		$page = $request_ref->{page};
		$skip = ($page - 1) * $limit;
	}
	else {
		$page = 1;
	}

	# The page and the page size are bounded separately, so their product can be much larger than
	# either of them (1000 pages of 1000 changes = a skip of 999,000). MongoDB has to walk over
	# every skipped document on a $natural sort, so bound the offset itself and keep the last page
	# that is served below it.
	if ($skip > $max_skip) {
		$skip = $max_skip - ($limit - 1);
		$page = int($skip / $limit) + 1;
	}

	# support for returning structured results in json / xml etc.

	$request_ref->{structured_response} = {
		page => $page,
		page_size => $limit,
		skip => $skip,
		changes => [],
	};

	my $sort_ref = Tie::IxHash->new();
	$sort_ref->Push('$natural' => -1);

	# The count is only used to render the pagination, and the pages we can serve end at $max_skip,
	# so stop counting there instead of counting the whole collection on every request
	$log->debug("Counting MongoDB documents for query", {query => $query_ref, limit => $max_skip + $limit})
		if $log->is_debug();
	my $count = execute_query(
		sub {
			return get_recent_changes_collection()->count_documents($query_ref, {limit => $max_skip + $limit});
		}
	);
	$log->debug("MongoDB count query ok", {error => $@, count => $count}) if $log->is_debug();

	$log->debug("Executing MongoDB query", {query => $query_ref}) if $log->is_debug();
	my $cursor = execute_query(
		sub {
			return get_recent_changes_collection()->query($query_ref)->sort($sort_ref)->limit($limit)->skip($skip);
		}
	);
	$log->debug("MongoDB query ok", {error => $@}) if $log->is_debug();

	my $html = '';
	my $last_change_ref = undef;
	my @cumulate_changes = ();
	my $template_data_ref_changes = {};
	my @changes;

	while (my $change_ref = $cursor->next) {
		# Conversion for JSON, because the $change_ref cannot be passed to encode_json.
		my $change_hash = {
			code => $change_ref->{code},
			countries_tags => $change_ref->{countries_tags},
			userid => $change_ref->{userid},
			ip => $change_ref->{ip},
			t => $change_ref->{t},
			comment => $change_ref->{comment},
			rev => $change_ref->{rev},
			diffs => $change_ref->{diffs}
		};

		my $changes_ref = {};

		# security: Do not expose IP addresses to non-admin or anonymous users.
		delete $change_hash->{ip} unless $request_ref->{admin};

		push @{$request_ref->{structured_response}{changes}}, $change_hash;
		my $diffs = compute_changes_diff_text($change_ref);
		$change_hash->{diffs_text} = $diffs;

		$changes_ref->{cumulate_changes} = @cumulate_changes;
		if (    defined $last_change_ref
			and $last_change_ref->{code} == $change_ref->{code}
			and $change_ref->{userid} == $last_change_ref->{userid}
			and $change_ref->{userid} ne 'kiliweb')
		{

			push @cumulate_changes, $change_ref;
			next;

		}
		elsif (@cumulate_changes > 0) {

			my @cumulate_changes_display;

			foreach (@cumulate_changes) {
				push(
					@cumulate_changes_display,
					{
						display_change => display_change($_, compute_changes_diff_text($_)),
					}
				);
			}

			$changes_ref->{cumulate_changes_display} = \@cumulate_changes_display;
			@cumulate_changes = ();

		}

		$changes_ref->{display_change} = display_change($change_ref, $diffs);
		push(@changes, $changes_ref);

		$last_change_ref = $change_ref;
	}

	$template_data_ref_changes->{changes} = \@changes;
	$template_data_ref_changes->{display_pagination} = display_pagination($request_ref, $count, $limit, $page);
	process_template('web/common/includes/display_recent_changes.tt.html',
		$template_data_ref_changes, \$html, $request_ref)
		|| ($html .= 'template error: ' . $tt->error());

	${$request_ref->{content_ref}} .= $html;
	$request_ref->{title} = lang("recent_changes");
	$request_ref->{page_type} = "recent_changes";
	display_page($request_ref);

	return;
}

sub display_change ($change_ref, $diffs) {

	my $date = display_date_tag($change_ref->{t});
	my $user = "";
	if (defined $change_ref->{userid}) {
		$user
			= "<a href=\"/facets"
			. canonicalize_tag_link("users", get_string_id_for_lang("no_language", $change_ref->{userid})) . "\">"
			. $change_ref->{userid} . "</a>";
	}

	my $comment = _format_comment($change_ref->{comment});

	my $change_rev = $change_ref->{rev};

	# Display diffs
	# [Image upload - add: 1, 2 - delete 2], [Image selection - add: front], [Nutriments... ]

	my $product_url = product_url($change_ref->{code});

	return
		  "<li><a href=\"$product_url\">"
		. $change_ref->{code}
		. "</a>; $date - $user ($comment) [$diffs] - <a href=\""
		. $product_url
		. "?rev=$change_rev\">"
		. lang("view")
		. "</a></li>\n";
}

=head2 display_icon ( $icon )

Displays icons (e.g., the camera icon "Picture with barcode", the graph and maps button, etc)

=cut

our %icons_cache = ();

sub display_icon ($icon) {

	my $svg = $icons_cache{$icon};

	if (not(defined $svg)) {
		my $file = "$www_root/images/icons/dist/$icon.svg";
		$svg = do {
			local $/ = undef;
			open my $fh, "<", $file
				or die "could not open $file: $!";
			<$fh>;
		};

		$icons_cache{$icon} = $svg;
	}

	return $svg;

}

=head2 display_nested_list_of_ingredients ( $ingredients_ref, $ingredients_text_ref, $ingredients_list_ref )

Recursive function to display how the ingredients were analyzed.
This function calls itself to display sub-ingredients of ingredients.

=head3 Parameters

=head4 $ingredients_ref (input)

Reference to the product's ingredients array or the ingredients array of an ingredient.

=head4 $ingredients_text_ref (output)

Reference to a list of ingredients in text format that we will reconstruct from the ingredients array.

=head4 $ingredients_list_ref (output)

Reference to an HTML list of ingredients in ordered nested list format that corresponds to the ingredients array.

=cut

sub display_nested_list_of_ingredients ($ingredients_ref, $ingredients_text_ref, $ingredients_list_ref, $depth = 0) {

	# Add table header on the outermost call only
	if ($depth == 0) {
		${$ingredients_list_ref}
			.= '<table id="ordered_ingredients_list" style="border-collapse:collapse;width:100%;font-size:0.85rem">'
			. "\n<thead><tr>"
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">ingredient</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">taxonomy_id</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">vegan</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">vegetarian</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">palm_oil</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">ciqual</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">ciqual_proxy</th>'
			. '<th style="text-align:right;border-bottom:2px solid #ccc;padding:2px 6px">percent</th>'
			. '<th style="text-align:right;border-bottom:2px solid #ccc;padding:2px 6px">min</th>'
			. '<th style="text-align:right;border-bottom:2px solid #ccc;padding:2px 6px">max</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">origin</th>'
			. '<th style="text-align:left;border-bottom:2px solid #ccc;padding:2px 6px">labels</th>'
			. "</tr></thead>\n<tbody>\n";
	}

	my $i = 0;
	my $padding_style = $depth > 0 ? ' style="padding-left:' . ($depth * 1.5) . 'em"' : '';

	foreach my $ingredient_ref (@{$ingredients_ref}) {

		$i++;

		($i > 1) and ${$ingredients_text_ref} .= ", ";

		my $ingredients_exists = exists_taxonomy_tag("ingredients", $ingredient_ref->{id});
		my $class = '';
		if (not $ingredients_exists) {
			$class = ' class="text_info unknown_ingredient"';
		}

		${$ingredients_text_ref} .= "<span$class>" . $ingredient_ref->{text} . "</span>";

		if (defined $ingredient_ref->{percent}) {
			${$ingredients_text_ref} .= " " . $ingredient_ref->{percent} . "%";
		}

		my $r1 = sub {defined $_[0] ? sprintf("%.1f", $_[0]) : ''};
		my $percent_display = $r1->($ingredient_ref->{percent} // $ingredient_ref->{percent_estimate});

		${$ingredients_list_ref} .= "<tr>";
		${$ingredients_list_ref}
			.= "<td$padding_style style=\"padding:2px 6px\"><span$class>" . $ingredient_ref->{text} . "</span></td>";
		${$ingredients_list_ref} .= '<td style="padding:2px 6px">' . $ingredient_ref->{id} . "</td>";

		foreach my $property (qw(vegan vegetarian from_palm_oil ciqual_food_code ciqual_proxy_food_code)) {
			${$ingredients_list_ref}
				.= '<td style="padding:2px 6px">' . ($ingredient_ref->{$property} // '') . "</td>";
		}

		${$ingredients_list_ref} .= '<td style="text-align:right;padding:2px 6px">' . $percent_display . "</td>";
		${$ingredients_list_ref}
			.= '<td style="text-align:right;padding:2px 6px">' . $r1->($ingredient_ref->{percent_min}) . "</td>";
		${$ingredients_list_ref}
			.= '<td style="text-align:right;padding:2px 6px">' . $r1->($ingredient_ref->{percent_max}) . "</td>";

		foreach my $property (qw(origin labels)) {
			${$ingredients_list_ref}
				.= '<td style="padding:2px 6px">' . ($ingredient_ref->{$property} // '') . "</td>";
		}

		${$ingredients_list_ref} .= "</tr>\n";

		if (defined $ingredient_ref->{ingredients}) {
			${$ingredients_text_ref} .= " (";
			display_nested_list_of_ingredients($ingredient_ref->{ingredients},
				$ingredients_text_ref, $ingredients_list_ref, $depth + 1);
			${$ingredients_text_ref} .= ")";
		}
	}

	if ($depth == 0) {
		${$ingredients_list_ref} .= "</tbody></table>\n";
	}

	return;
}

=head2 display_list_of_specific_ingredients ( $product_ref )

Generate HTML to display how the specific ingredients (e.g. mentions like "Total milk content: 90%")
were analyzed.

=head3 Parameters

=head4 $product_ref

=head3 Return value

Empty string if no specific ingredients were detected, or HTML describing the specific ingredients.

=cut

sub display_list_of_specific_ingredients ($product_ref) {

	if (not defined $product_ref->{specific_ingredients}) {
		return "";
	}

	my $html = "<ul id=\"specific_ingredients_list\">\n";

	foreach my $ingredient_ref (@{$product_ref->{specific_ingredients}}) {

		my $ingredients_exists = exists_taxonomy_tag("ingredients", $ingredient_ref->{id});
		my $class = '';
		if (not $ingredients_exists) {
			$class = ' class="unknown_ingredient"';
		}

		$html
			.= "<li>"
			. $ingredient_ref->{text} . "<br>"
			. "<span$class>"
			. $ingredient_ref->{ingredient}
			. "</span>" . " -> "
			. $ingredient_ref->{id};

		foreach my $property (qw(origin labels vegan vegetarian from_palm_oil percent_min percent percent_max)) {
			if (defined $ingredient_ref->{$property}) {
				$html .= ' – ' . $property . ":&nbsp;" . $ingredient_ref->{$property};
			}
		}

		$html .= "</li>\n";
	}

	$html .= "</ul>\n";

	return $html;
}

=head2 data_to_display_ingredients_analysis_details ( $product_ref )

Generates a data structure to display the details of ingredients analysis.

The resulting data structure can be passed to a template to generate HTML or the JSON data for a knowledge panel.

=head3 Arguments

=head4 Product reference $product_ref

=head3 Return values

Reference to a data structure with needed data to display.

=cut

sub data_to_display_ingredients_analysis_details ($product_ref) {

	# Do not display ingredients analysis details when we don't have ingredients

	if (   (not defined $product_ref->{ingredients})
		or (scalar @{$product_ref->{ingredients}} == 0))
	{
		return;
	}

	my $result_data_ref = {};

	my $ingredients_text_lc = $product_ref->{ingredients_lc} // "";
	my $ingredients_text = "$ingredients_text_lc: ";
	my $ingredients_list = "";

	display_nested_list_of_ingredients($product_ref->{ingredients}, \$ingredients_text, \$ingredients_list);

	my $specific_ingredients = display_list_of_specific_ingredients($product_ref);

	if (($ingredients_text . $specific_ingredients) =~ /unknown_ingredient/) {
		$result_data_ref->{unknown_ingredients} = 1;
	}

	$result_data_ref->{ingredients_text} = $ingredients_text;
	$result_data_ref->{ingredients_list} = $ingredients_list;
	$result_data_ref->{specific_ingredients} = $specific_ingredients;

	return $result_data_ref;
}

=head2 display_ingredients_analysis_details ( $product_ref )

Generates HTML code with information on how the ingredient list was parsed and mapped to the ingredients taxonomy.

=cut

sub display_ingredients_analysis_details ($product_ref) {

	my $html = "";

	my $template_data_ref = data_to_display_ingredients_analysis_details($product_ref);

	if (defined $template_data_ref) {
		process_template('web/pages/product/includes/ingredients_analysis_details.tt.html', $template_data_ref, \$html)
			|| return "template error: " . $tt->error();
	}

	return $html;
}

=head2 data_to_display_ingredients_analysis ( $product_ref )

Generates a data structure to display the results of ingredients analysis.

The resulting data structure can be passed to a template to generate HTML or the JSON data for a knowledge panel.

Not used for product page any more, but used in knowledge panels and cgi/test_ingredients_analysis.pl

=head3 Arguments

=head4 Product reference $product_ref

=head3 Return values

Reference to a data structure with needed data to display.

=cut

sub data_to_display_ingredients_analysis ($product_ref) {

	my $result_data_ref;

	# Populate the data templates needed to display the Nutri-Score and nutrient levels

	if (defined $product_ref->{ingredients_analysis_tags}) {

		$result_data_ref = {ingredients_analysis_tags => [],};

		foreach my $ingredients_analysis_tag (@{$product_ref->{ingredients_analysis_tags}}) {

			my $evaluation;
			my $icon = "";
			# $ingredients_analysis_tag is a tag like "en:palm-oil-free", "en:vegan-status-unknown", or "en:non-vegetarian"
			# we will derive from it the associated property e.g. "palm_oil", "vegan", "vegetarian"
			# and the tag corresponding to unknown status for the property e.g. "en:palm-oil-content-unknown", "en:vegan-status-unknown"
			# so that we can display unknown ingredients for the property even if the status is different than unknown
			my $property;
			my $property_unknown_tag;

			if ($ingredients_analysis_tag =~ /palm/) {

				# Set property and icon
				$property = "palm_oil_free";
				$property_unknown_tag = "en:palm-oil-content-unknown";
				$icon = "palm-oil";

				# Evaluation
				if ($ingredients_analysis_tag =~ /-free$/) {
					$evaluation = 'good';
				}
				elsif ($ingredients_analysis_tag =~ /unknown/) {
					$evaluation = 'unknown';
				}
				elsif ($ingredients_analysis_tag =~ /^en:may-/) {
					$evaluation = 'average';
				}
				else {
					$evaluation = 'bad';
				}
			}
			else {

				# Set property (e.g. vegan for the tag vegan or non-vegan) and icon
				if ($ingredients_analysis_tag =~ /vegan/) {
					$property = "vegan";
					$icon = "leaf";
				}
				elsif ($ingredients_analysis_tag =~ /vegetarian/) {
					$property = "vegetarian";
					$icon = "vegetarian";
				}
				$property_unknown_tag = "en:" . $property . "-status-unknown";

				# Evaluation
				if ($ingredients_analysis_tag =~ /^en:non-/) {
					$evaluation = 'bad';
				}
				elsif ($ingredients_analysis_tag =~ /^en:maybe-/) {
					$evaluation = 'average';
				}
				elsif ($ingredients_analysis_tag =~ /unknown/) {
					$evaluation = 'unknown';
				}
				else {
					$evaluation = 'good';
				}
			}

			# Generate the translation string id for the list of ingredients we will display
			my $ingredients_title_id;
			if ($evaluation eq "unknown") {
				$ingredients_title_id = "unrecognized_ingredients";
			}
			else {
				# convert analysis tag to a translation string id
				# eg. en:non-vegetarian property to non_vegetarian_ingredients translation string id
				$ingredients_title_id = lc($ingredients_analysis_tag) . "_ingredients";
				$ingredients_title_id =~ s/^en://;
				$ingredients_title_id =~ s/-/_/g;
			}

			push @{$result_data_ref->{ingredients_analysis_tags}},
				{
				tag => $ingredients_analysis_tag,
				property => $property,
				property_unknown_tag => $property_unknown_tag,
				evaluation => $evaluation,
				icon => $icon,
				title => display_taxonomy_tag($lc, "ingredients_analysis", $ingredients_analysis_tag),
				ingredients_title_id => $ingredients_title_id,
				};
		}
	}

	return $result_data_ref;
}

=head2 display_ingredients_analysis ( $product_ref )

Generates HTML code with icons that show if the product is vegetarian, vegan and without palm oil.

Not used for product page any more, but used in knowledge panels and cgi/test_ingredients_analysis.pl

=cut

sub display_ingredients_analysis ($product_ref) {

	# Ingredient analysis

	my $html = "";

	my $template_data_ref = data_to_display_ingredients_analysis($product_ref);

	if (defined $template_data_ref) {
		process_template('web/pages/product/includes/ingredients_analysis.tt.html', $template_data_ref, \$html)
			|| return "template error: " . $tt->error();
	}

	return $html;
}

sub _format_comment ($comment) {

	$comment = lang($comment) if $comment eq 'product_created';

	$comment =~ s/^Modification :\s+//;
	if ($comment eq 'Modification :') {
		$comment = q{};
	}

	$comment =~ s/new image \d+( -)?//;

	return $comment;
}

=head2 search_and_analyze_recipes ($request_ref, $query_ref)

Analyze the distribution of selected parent ingredients in the searched products

=cut

sub search_and_analyze_recipes ($request_ref, $query_ref) {

	add_params_and_filters_to_query($request_ref, $query_ref);

	my $cursor;

	$log->debug("retrieving products from MongoDB to analyze their recipes") if $log->is_debug();

	if ($request_ref->{admin}) {
		$log->debug("Executing MongoDB query", {query => $query_ref}) if $log->is_debug();
	}

	# Limit the fields we retrieve from MongoDB
	my $fields_ref = {
		lc => 1,
		code => 1,
		product_name => 1,
		brands => 1,
		quantity => 1,
		"product_name_$lc" => 1,
		ingredients => 1,
		ingredients_percent_analysis => 1,
		ingredients_text => 1,
	};

	# For the producer platform, we also need the owner
	if ((defined $server_options{private_products}) and ($server_options{private_products})) {
		$fields_ref->{owner} = 1;
	}

	$request_ref->{data_debug} = init_data_debug();

	eval {
		$cursor = execute_query(
			sub {
				return execute_product_query(get_products_collection_request_parameters($request_ref),
					$query_ref, $fields_ref, undef, undef, undef, \$request_ref->{data_debug});
			}
		);
	};
	if ($@) {
		$log->warn("MongoDB error", {error => $@}) if $log->is_warn();
	}
	else {
		$log->debug("MongoDB query ok", {error => $@}) if $log->is_debug();
	}

	$log->debug("retrieved products from MongoDB to analyze their recipes") if $log->is_debug();

	my @products = $cursor->all;
	my $count = @products;

	my $html = '';

	if ($count < 0) {
		$html .= "<p>" . lang("error_database") . "</p>";
	}
	elsif ($count == 0) {
		$html .= "<p>" . lang("no_products") . "</p>";
	}

	$html .= search_permalink($request_ref);

	if ($count <= 0) {
		return $html;
	}

	if ($count > 0) {

		my $uncanonicalized_parent_ingredients = single_param('parent_ingredients');

		# Canonicalize the parent ingredients
		my $parent_ingredients_ref = [];
		foreach my $parent (split(/,/, $uncanonicalized_parent_ingredients)) {
			push @{$parent_ingredients_ref}, canonicalize_taxonomy_tag($lc, "ingredients", $parent);
		}

		my $recipes_ref = [];

		my $debug = "";

		foreach my $product_ref (@products) {
			my $recipe_ref = compute_product_recipe($product_ref, $parent_ingredients_ref);

			add_product_recipe_to_set($recipes_ref, $product_ref, $recipe_ref);

			if (single_param("debug")) {
				$debug
					.= "product: "
					. $json_utf8->encode($product_ref)
					. "<br><br>\n\n"
					. "recipe: "
					. $json_utf8->encode($recipe_ref)
					. "<br><br><br>\n\n\n";
			}
		}

		my $analysis_ref = analyze_recipes($recipes_ref, $parent_ingredients_ref);

		my $template_data_ref = {
			analysis => $analysis_ref,
			recipes => $recipes_ref,
			debug => $debug,
		};

		process_template('web/pages/recipes/recipes.tt.html', $template_data_ref, \$html, $request_ref)
			or $html = "template error: " . $tt->error();

	}

	return $html;
}

=head2 display_properties ($request_ref)

Load the Folksonomy Engine properties script

=cut

sub display_properties ($request_ref) {

	my $html;
	process_template('web/common/includes/folksonomy_script.tt.html', {}, \$html, $request_ref)
		|| return "template error: " . ($tt->error() // 'unknown error');

	$request_ref->{content_ref} = \$html;
	$request_ref->{page_type} = "properties";

	display_page($request_ref);
	return;
}

1;
