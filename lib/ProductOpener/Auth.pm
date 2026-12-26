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

ProductOpener::Auth - Perl module for OpenID Connect (OIDC) authentication

=head1 DESCRIPTION

This Perl module provides functions for user authentication, token verification, and access to protected resources using OpenID Connect (OIDC).

This module is not tied to a specific OIDC service. All Keycloak-specific functionality is handled in the Keycloak module.

=cut

package ProductOpener::Auth;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

use Log::Any qw($log);

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		&access_to_protected_resource
		&signin_callback
		&signout_callback
		&password_signin
		&verify_access_token
		&verify_id_token
		&verify_access_token_scopes
		&has_access_token_scope
		&get_token_scopes
		&require_scope
		&require_scope_if_token_present
		&enforce_scope_if_token_present
		&retrieve_user_using_token
		&get_token_using_client_credentials
		&get_token_using_password_credentials
		&get_azp
		&write_auth_deprecated_headers
		&start_signout
		&is_allowed_return_url
		&checked_return_url
		&get_oidc_implementation_level
		&get_oidc_configuration
		&refresh_access_token
		&revoke_token
	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::Config qw/:all/;
use ProductOpener::Cache qw/generate_cache_key safe_cache_get safe_cache_set/;
use ProductOpener::Display qw/display_error_and_exit/;
use ProductOpener::API qw/add_error/;
use ProductOpener::HTTP qw/single_param redirect_to_url/;
use ProductOpener::URL qw/get_cookie_domain format_subdomain should_use_secure_cookies/;
use ProductOpener::Users
	qw/$User_id retrieve_user store_user_preferences generate_token init_user open_user_session update_user_session_tokens/;
use ProductOpener::Lang qw/$lc lang/;

use OIDC::Lite;
use OIDC::Lite::Client::WebServer;
use OIDC::Lite::Model::IDToken;
use Crypt::JWT qw(decode_jwt);

use CGI qw/:cgi :form escapeHTML/;
use Apache2::RequestIO();
use Apache2::RequestRec();
use MIME::Base64 qw(decode_base64);
use JSON::PP;
use Data::DeepAccess qw(deep_get);
use Storable qw(dclone);
use Encode;
use LWP::UserAgent;
use LWP::UserAgent::Plugin 'Retry';
use HTTP::Request;
use URI::Escape::XS qw/uri_escape/;
use HTML::Entities;

# Initialize some constants

my $cookie_name = 'oidc';
my $cookie_domain = get_cookie_domain();

my $callback_uri = format_subdomain('world') . '/cgi/oidc_signin_callback.pl';
my $signout_callback_uri = format_subdomain('world') . '/cgi/oidc_signout_callback.pl';

my $client = undef;
my $oidc_configuration = undef;
my $jwks = undef;
my $oidc_metadata_cache_ttl = 2 * 60 * 60;

=head2 start_authorize($request_ref)

Initiates the authorization process by redirecting the user to the authorization page.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head3 Return Values

None

=cut

=head2 is_allowed_return_url ($url)

Returns 1 if $url is a url of the site we serve, and can therefore be redirected to after a sign in
or a sign out.

A return url comes from a request parameter, a cookie or a Referer header, so it has to be checked
before it is used as a redirect target: an open redirect on the sign in flow is enough to phish a
user, and to have the browser leak the tokens of the sign in to the site the attacker chose.

The check is an exact match of the host against the expected one but excluding the language subdomain.
A prefix match is not enough:
without an end anchor, a url like https://world.openfoodfacts.org.evil.example/ passes a test for
the https://world.openfoodfacts.org prefix, and the userinfo part of a url
(https://world.openfoodfacts.org@evil.example/) makes the prefix match while the host is another
one. Comparing the parsed host also takes care of both, and of a port.

=head3 Arguments

=head4 String $url - the url to check

=head3 Return value

1 if the url is one of ours, 0 otherwise

=cut

sub is_allowed_return_url ($url) {

	if (not defined $url) {
		return !!0;
	}

	my $uri = URI->new($url);

	if (not defined $uri->scheme) {
		return !!0;
	}

	if ($uri->scheme !~ /^https?$/i) {
		return !!0;
	}

	my $host = $uri->host;

	if ((not defined $host) or ($host eq "")) {
		return !!0;
	}

	# Strip language subdomain from the host
	$host =~ s/^[^.]*\.//;
	my $expected_host = lc($server_domain);

	if (lc($host) ne $expected_host) {
		$log->info("not redirecting to a url that is not ours",
			{url => $url, host => $host, expected_host => $expected_host})
			if $log->is_info();
		return !!0;
	}

	return !!1;
}

=head2 checked_return_url ($url, $request_ref)

Returns $url if it is one of ours (see is_allowed_return_url()), or the home page of the subdomain
otherwise.

=cut

sub checked_return_url ($url, $request_ref) {
	if (is_allowed_return_url($url)) {
		return $url;
	}

	return $request_ref->{formatted_subdomain};
}

sub start_authorize ($request_ref) {
	# random private token to identify the sign-in process
	my $nonce = generate_token(64);
	my $return_url = $request_ref->{return_url};
	if (not is_allowed_return_url($return_url)) {
		$return_url = $request_ref->{formatted_subdomain};
	}

	# get main OIDC client (keycloak)
	my $current_client = _get_client();
	my $redirect_url = $current_client->uri_to_redirect(
		redirect_uri => $callback_uri,
		scope => q{openid profile offline_access products:read products:write},
		state => $nonce,
		)
		. '&ui_locales='
		. uri_escape($lc) . '&lc='
		. uri_escape($lc) . '&cc='
		. uri_escape($request_ref->{cc});

	$request_ref->{cookie} = generate_oidc_cookie($nonce, $return_url);
	redirect_to_url($request_ref, 302, $redirect_url);
	return;
}

=head2 signin_callback($request_ref)

Handles the callback after successful authentication, verifies the ID token, and creates or retrieves the user's information.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head3 Return values

The return URL after successful authentication.

=cut

sub signin_callback ($request_ref) {
	if (not(defined cookie($cookie_name))) {
		display_error_and_exit($request_ref, lang('oidc_signin_no_cookie'), 400);
		return;
	}

	my $code = single_param('code');
	if (not defined $code) {
		my $error = single_param('error');
		if ($error eq 'temporarily_unavailable') {
			# Start the login process again if we get a temporarily_unavailable error
			# This can happen when the user has validate their email on another tab
			start_authorize($request_ref);
		}
		else {
			display_error_and_exit($request_ref, encode_entities($error), 500);
		}

		return;
	}
	my $state = single_param('state');
	my $time = time;
	my $current_client = _get_client();
	# access token shall have been set by OIDC service, get it
	my $access_token = $current_client->get_access_token(
		code => $code,
		redirect_uri => $callback_uri,
	) or display_error_and_exit($request_ref, $current_client->errstr, 500);

	my %cookie_ref = cookie($cookie_name);
	# verify we are in the right sign-in process, thanks to the randomly generated token
	my $nonce = $cookie_ref{'nonce'};
	my ($state_is_valid, $error_message, $error_status) = _validate_oidc_state_and_nonce($state, $nonce, 'login');
	if (not $state_is_valid) {
		$log->info('invalid OIDC callback state', {nonce => $nonce, expected_nonce => $state, context => 'login'})
			if $log->is_info();
		display_error_and_exit($request_ref, $error_message, $error_status);
	}

	# validation against JWKS
	my $id_token = verify_id_token($access_token->id_token);
	unless ($id_token) {
		$log->info('id token did not verify') if $log->is_info();
		display_error_and_exit($request_ref, 'Authentication error', 401);
	}

	my $user_ref = retrieve_user_using_token($id_token, $request_ref);
	unless (defined $user_ref) {
		$log->info('User not found and not created') if $log->is_info();
		display_error_and_exit($request_ref, 'Authentication error', 401);
	}
	my $user_id = $user_ref->{userid};

	$log->debug('user found', {user_ref => $user_ref}) if $log->is_debug();
	my $user_session = open_user_session(
		$user_ref,
		$access_token->{refresh_token},
		$time + $access_token->{refresh_expires_in},
		$access_token->{access_token},
		$time + $access_token->{expires_in},
		$access_token->{id_token}, $request_ref
	);
	# add as apache parameter for now (should better be in request_ref)
	param('user_id', $user_id);
	param('user_session', $user_session);
	init_user($request_ref);

	# The cookie is written from a request parameter: check it again here, so that a cookie that
	# was stored before the url was validated cannot redirect to another site either
	return checked_return_url($cookie_ref{'return_url'}, $request_ref);
}

=head2 _validate_oidc_state_and_nonce($state, $nonce, $context)

Validate OIDC state and nonce values before comparing them.

=cut

sub _validate_oidc_state_and_nonce ($state, $nonce, $context = 'login') {
	if ((not defined $state) or ($state eq '')) {
		return (0, "Missing OIDC state during $context", 400);
	}

	if ((not defined $nonce) or ($nonce eq '')) {
		return (0, "Missing OIDC nonce during $context", 400);
	}

	if ($state ne $nonce) {
		return (0, "Invalid Nonce during OIDC $context", 500);
	}

	return (1, undef, undef);
}

=head2 password_signin($username, $password, $request_ref, $persistent = 1)

Signs in the user with a username and password, and returns the user's ID, refresh token, refresh token expiration time, access token, and access token expiration time.

We support this to enable passing user and password in the request json. This is a legacy way of doing.

=head3 Arguments

=head4 The username for password-based authentication. $username

=head4 The password for password-based authentication. $password

=head4 Request object $request_ref

=head4 Boolean $persistent

If true (default), request offline_access so the session can be refreshed. Set to false for
per-request API password authentication that must not leave a lasting Device Activity session.

=head3 Return Values

A list containing the user ref, refresh token, refresh token expiration time, access token, access token expiration time, and the ID token

=cut

sub password_signin ($username, $password, $request_ref, $persistent = 1) {
	unless ($username and $password) {
		return;
	}

	my $time = time;
	my $access_token = get_token_using_password_credentials($username, $password, $persistent);
	unless ($access_token) {
		return;
	}

	my $id_token = verify_id_token($access_token->{id_token});
	unless ($id_token) {
		$log->info('id token did not verify') if $log->is_info();
		return;
	}

	my $user_ref = retrieve_user_using_token($id_token, $request_ref);
	unless (defined $user_ref) {
		return;
	}
	my $user_id = $user_ref->{userid};

	$log->debug('user_id found', {user_id => $user_id}) if $log->is_debug();
	return (
		$user_ref,
		$access_token->{refresh_token},
		# use absolute time instead of relative time
		$time + $access_token->{refresh_expires_in},
		$access_token->{access_token},
		# use absolute time instead of relative time
		$time + $access_token->{expires_in},
		# return the raw JWT string (not the decoded token), as it is needed as id_token_hint at sign-out
		$access_token->{id_token}
	);
}

=head2 retrieve_user_using_token ($id_token, , $request_ref, $require_verified_email)

Extract the user id from the OIDC identification token (which contains an email).

It verifies that the email is a verified email before proceeding.

If the user properties file does not yet exists, it create it.

=head3 Arguments

=head4 hash ref $id_token

The OIDC identification token information

=head4 boolean $require_verified_email

If true, the email must be verified before proceeding.

=head3 Return Value

The user hash

=cut

sub retrieve_user_using_token ($id_token, $request_ref, $require_verified_email = 0) {
	if ($require_verified_email and (not($id_token->{'email_verified'} eq $JSON::PP::true))) {
		$log->info('User email is not verified.', {email => $id_token->{'email'}}) if $log->is_info();
		return;
	}

	my $user_id = $id_token->{'preferred_username'};
	my $user_ref = retrieve_user($user_id);
	unless ($user_ref) {
		$log->info('User not found', {user_id => $user_id}) if $log->is_info();
		return;
	}

	# Make sure initial information is set (user may have been created by Redis)
	defined $user_ref->{registered_t} or $user_ref->{registered_t} = time();
	defined $user_ref->{last_login_t} or $user_ref->{last_login_t} = time();
	defined $user_ref->{ip} or $user_ref->{ip} = remote_addr();
	defined $user_ref->{initial_user_agent} or $user_ref->{initial_user_agent} = user_agent();

	# Don't use store_user here as will sync the user back to keycloak
	store_user_preferences($user_ref);

	return $user_ref;
}

=head2 refresh_access_token ($id_token)

Refreshes the access token using the OIDC client.

Access token have a limited life span but can be refreshed

=head3 Arguments

=head4 hash ref $refresh_token

OIDC refresh token

=head3 Return Value

A list containing the user's ID, new refresh token, refresh token expiration time, new access token, and access token expiration time.

=cut

sub refresh_access_token ($refresh_token) {
	unless ($refresh_token) {
		return;
	}

	my $time = time;
	my $current_client = _get_client();
	my $access_token = $current_client->refresh_access_token(refresh_token => $refresh_token);
	unless ($access_token) {
		# Expected when the Keycloak session was signed out (e.g. Device Activity)
		$log->info('Could not refresh access token', {error => $current_client->errstr}) if $log->is_info();
		return;
	}

	return (
		$access_token->{refresh_token}, $time + $access_token->{refresh_expires_in},
		$access_token->{access_token}, $time + $access_token->{expires_in}
	);
}

=head2 access_to_protected_resource ($request_ref)

This method insure a user is authenticated before proceeding to a specific page.

If user is not authenticated, or his access token can't be refreshed,
it will be redirected to signin process.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head3 Return Values

None

=cut

sub access_to_protected_resource ($request_ref) {
	unless ($User_id) {
		start_authorize($request_ref);
		return;
	}

	my $access_token = $request_ref->{access_token};
	my $refresh_expires_at = $request_ref->{refresh_expires_at};
	my $refresh_token = $request_ref->{refresh_token};
	my $access_expires_at = $request_ref->{access_expires_at};

	unless ($access_token) {
		start_authorize($request_ref);
		return;
	}

	# refresh access token if it has already expired
	if ((defined $access_expires_at) and ($access_expires_at < time)) {
		($refresh_token, $refresh_expires_at, $access_token, $access_expires_at) = refresh_access_token($refresh_token);
		unless ($access_token) {
			start_authorize($request_ref);
			return;
		}

		# Persist rotated tokens; Keycloak refresh tokens are single-use when rotated
		$request_ref->{refresh_token} = $refresh_token;
		$request_ref->{refresh_expires_at} = $refresh_expires_at;
		$request_ref->{access_token} = $access_token;
		$request_ref->{access_expires_at} = $access_expires_at;
		if (defined cookie('session')) {
			my %session = cookie('session');
			if ($User_id and $session{'user_session'}) {
				my $user_ref = retrieve_user($User_id);
				if (defined $user_ref) {
					update_user_session_tokens(
						$user_ref, $session{'user_session'}, $refresh_token,
						$refresh_expires_at, $access_token, $access_expires_at
					);
				}
			}
		}
	}

	# ID Token validation
	#my $id_token = OIDC::Lite::Model::IDToken->load($token->id_token);

	$log->info('request is ok', $request_ref) if $log->is_info();

	# Already logged in. Redirect to the requested url, if it is one of ours
	if (is_allowed_return_url($request_ref->{return_url})) {
		redirect_to_url($request_ref, 302, $request_ref->{return_url});
	}
	return;
}

=head2 revoke_token ($token, $token_type_hint)

Best-effort revocation of an OIDC token (typically the refresh token) at the IdP.
Used on Product Opener sign-out so Keycloak Device Activity no longer lists the session.

=cut

sub revoke_token ($token, $token_type_hint = 'refresh_token') {
	unless ($token) {
		return;
	}

	my $oidc_configuration_ref = get_oidc_configuration();
	my $revocation_endpoint = $oidc_configuration_ref ? $oidc_configuration_ref->{revocation_endpoint} : undef;
	unless ($revocation_endpoint) {
		$log->info('OIDC revocation_endpoint not available') if $log->is_info();
		return;
	}

	my $token_request = HTTP::Request->new(POST => $revocation_endpoint);
	$token_request->header('Content-Type' => 'application/x-www-form-urlencoded');
	$token_request->content('client_id='
			. uri_escape($oidc_options{client_id})
			. '&client_secret='
			. uri_escape($oidc_options{client_secret})
			. '&token='
			. uri_escape($token)
			. '&token_type_hint='
			. uri_escape($token_type_hint));
	my $token_response = LWP::UserAgent::Plugin->new->request($token_request);
	unless ($token_response->is_success) {
		$log->info('token revocation failed', {status => $token_response->code, content => $token_response->content})
			if $log->is_info();
		return;
	}

	return 1;
}

=head2 start_signout($request_ref)

Initiates the sign-out process by redirecting the user to the authorization page.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head3 Return Values

None

=cut

sub start_signout ($request_ref) {
	# compute return_url, so that after sign out, user will be redirected to the home page
	my $return_url = single_param('return_url');
	if (not is_allowed_return_url($return_url)) {
		$return_url = $request_ref->{formatted_subdomain};
	}

	my $id_token = $request_ref->{id_token};
	unless ($User_id) {
		# user is not authenticated, nothing to do; sign-out is already done, redirect to home page
		param('length', 'logout');
		init_user($request_ref);
		redirect_to_url($request_ref, 302, $return_url);
		return;
	}

	get_oidc_configuration();

	# Revoke the refresh/offline token so Device Activity drops this client session.
	# end_session alone can clear the browser SSO session while leaving offline sessions listed.
	if ($request_ref->{refresh_token}) {
		revoke_token($request_ref->{refresh_token}, 'refresh_token');
	}

	# random private token to identify the sign-out process
	my $nonce = generate_token(64);
	my $end_session_endpoint = $oidc_configuration->{end_session_endpoint};
	my $redirect_url = $end_session_endpoint . '?post_logout_redirect_uri=' . uri_escape($signout_callback_uri) . (
		# sessions opened through password_signin used to store the decoded id token (a hash ref)
		# instead of the JWT string: in that case, identify the client with client_id instead
		not $id_token
			or ref($id_token)
		? '&client_id=' . uri_escape($oidc_options{client_id})
		: '&id_token_hint=' . uri_escape($id_token)
		)
		. '&state='
		. uri_escape($nonce);

	# start OIDC signout process by storing nonce and return_url in a cookie
	$request_ref->{cookie} = generate_oidc_cookie($nonce, $return_url);
	# then, redirect to OIDC end_session_endpoint
	redirect_to_url($request_ref, 302, $redirect_url);
	return;
}

=head2 signout_callback($request_ref)

Handles the callback after successful sign-out, clears session cookie.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head3 Return values

The return URL after successful sign-out.

=cut

sub signout_callback ($request_ref) {
	# no cookie, nothing to do
	unless (defined cookie($cookie_name)) {
		return $request_ref->{formatted_subdomain};
	}

	# ensure we are in the right process thanks to private random token
	my $state = single_param('state');
	my %cookie_ref = cookie($cookie_name);
	my $nonce = $cookie_ref{'nonce'};
	my ($state_is_valid, $error_message, $error_status) = _validate_oidc_state_and_nonce($state, $nonce, 'logout');
	if (not $state_is_valid) {
		$log->info('invalid OIDC callback state', {nonce => $nonce, expected_nonce => $state, context => 'logout'})
			if $log->is_info();
		display_error_and_exit($request_ref, $error_message, $error_status);
	}

	param('length', 'logout');
	init_user($request_ref);

	# The cookie is written from a request parameter: check it again here, so that a cookie that
	# was stored before the url was validated cannot redirect to another site either
	return checked_return_url($cookie_ref{'return_url'}, $request_ref);
}

=head2 get_token_using_password_credentials($username, $password, $persistent = 1)

Gets a token for the user.

Method uses the Resource Owner Password Credentials Grant to
with the given credentials, and pre-configured Client ID,
and Client Secret.

=head3 Arguments

=head4 Name of the user $usersname

=head4 Password given at sign-in $password

=head4 Boolean $persistent

If true (default), include the offline_access scope. Set to false for one-shot API
authentication that should not create a lasting offline session.

=head3 Return values

Open ID Access token, or undefined if sign-in wasn't successful.

=cut

sub get_token_using_password_credentials ($username, $password, $persistent = 1) {
	get_oidc_configuration();

	# Default to offline_access for interactive / explicit login callers. Per-request API
	# password auth opts out so Keycloak Device Activity is not filled with offline sessions.
	my $scope
		= $persistent
		? 'openid%20profile%20offline_access%20products:read%20products:write'
		: 'openid%20profile%20products:read%20products:write';

	# Build a request and emit it using our app specific key
	# to authenticate user
	my $token_request = HTTP::Request->new(POST => $oidc_configuration->{token_endpoint});
	$token_request->header('Content-Type' => 'application/x-www-form-urlencoded');
	$token_request->content('grant_type=password&client_id='
			. uri_escape($oidc_options{client_id})
			. '&client_secret='
			. uri_escape($oidc_options{client_secret})
			. '&username='
			. uri_escape($username)
			. '&password='
			. uri_escape($password)
			. '&scope='
			. $scope);

	my $token_response = LWP::UserAgent::Plugin->new->request($token_request);
	unless ($token_response->is_success) {
		$log->info('bad password - no token returned from IdP', {content => $token_response->content})
			if $log->is_info();
		return;
	}

	my $access_token = decode_json($token_response->content);
	return $access_token;
}

=head2 get_token_using_client_credentials()

Gets a token for the user.

Method uses the Client Credentials Grant to
pre-configured Client ID, and Client Secret.

=head3 Arguments

None

=head3 Return values

Open ID Access token, or undefined if sign-in wasn't successful.

=cut

sub get_token_using_client_credentials () {
	get_oidc_configuration();

	my $token_request = HTTP::Request->new(POST => $oidc_configuration->{token_endpoint});
	$token_request->header('Content-Type' => 'application/x-www-form-urlencoded');
	$token_request->content('grant_type=client_credentials&client_id='
			. uri_escape($oidc_options{client_id})
			. '&client_secret='
			. uri_escape($oidc_options{client_secret}));
	my $token_response = LWP::UserAgent::Plugin->new->request($token_request);
	unless ($token_response->is_success) {
		$log->info('bad client credentials - no token returned from IdP', {content => $token_response->content})
			if $log->is_info();
		return;
	}

	my $access_token = decode_json($token_response->content);
	return $access_token;
}

=head2 generate_oidc_cookie($nonce, $user_session)

Generate a sign-in/sign-out cookie.

The cookie is used to store information related to the current sign-in/sign-out
for validation, and to redirect the user to the correct URL.

=head3 Arguments

=head4 Nonce $nonce

=head4 Return URL after sign-in/-out $return_url

=head3 Return values

Sign-in/sign-out cookie.

=cut

sub generate_oidc_cookie ($nonce, $return_url) {
	my $signin_ref = {'nonce' => $nonce, 'return_url' => $return_url};

	my $cookie_ref = {
		'-name' => $cookie_name,
		'-value' => $signin_ref,
		'-path' => '/',
		'-domain' => $cookie_domain,
		'-samesite' => 'Lax',
		# The nonce binds the OIDC callback to this browser: script must not be able to read or
		# forge it, and it must not travel over plaintext HTTP.
		'-httponly' => 1,
	};
	$cookie_ref->{'-secure'} = 1 if should_use_secure_cookies();

	return cookie(%$cookie_ref);
}

=head2 verify_access_token($access_token_string)

Verifies the access token by decoding and validating it using the JSON Web Key Set (JWKS).
(see https://auth0.com/docs/secure/tokens/json-web-tokens/json-web-key-sets)

Parameters:
- $access_token_string: The access token to be verified.

Returns: The verified access token or undefined if verification fails.

=cut

sub verify_access_token ($access_token_string) {
	get_oidc_configuration();

	# Bind the token to this resource server: signature alone is not sufficient, because every client
	# in the realm is signed by the same JWKS keys.
	# The audience check (aud claim must contain the configured oidc_audience) ensures the token was
	# issued for the ProductOpener API and prevents token replay across service boundaries.
	# A CODE ref is used for verify_aud so that both string and array aud claims are supported
	# (compatible with Crypt::JWT 0.035 and later).
	# Note: decode_jwt throws on signature / iss / aud / alg failure, so trap it
	# to honor the documented undef-on-failure contract.
	my $expected_audience = $oidc_options{oidc_audience};
	my $access_token_verified = eval {
		decode_jwt(
			token => $access_token_string,
			kid_keys => $jwks,
			verify_iss => $oidc_configuration->{issuer},
			accepted_alg => ['RS256'],
			$expected_audience
			? (
				verify_aud => sub {
					my ($aud) = @_;
					my @audiences = ref $aud eq 'ARRAY' ? @$aud : ($aud);
					return scalar(grep {$_ eq $expected_audience} @audiences) > 0;
				},
				)
			: (),
		);
	};
	if (my $error = $@) {
		chomp $error;
		$log->info('Access token verification failed', {error => $error}) if $log->is_info();
		return;
	}
	unless ($access_token_verified) {
		return;
	}

	# Verify the token type header as defence-in-depth against JWT confusion
	# (e.g. an ID token presented as an access token). Keycloak issues typ=JWT,
	# RFC 9068 access tokens use typ=at+jwt.
	my $type_error = _verify_access_token_type_header($access_token_string);
	if ($type_error) {
		$log->info('Access token type header invalid', {error => $type_error}) if $log->is_info();
		return;
	}

	return $access_token_verified;
}

=head2 _verify_access_token_type_header($access_token_string)

Verifies the typ header of a JWT.

Returns undef if the typ header is acceptable (JWT or at+jwt, case-insensitive),
otherwise returns an error message.

=head3 Arguments

=head4 The access token string. $access_token_string

=head3 Return values

Undef if valid, an error message otherwise.

=cut

sub _verify_access_token_type_header ($access_token_string) {
	my ($header_segment) = split(/\./, $access_token_string, 2);
	if ((not defined $header_segment) or ($header_segment eq '')) {
		return 'malformed token';
	}

	# Decode the base64url-encoded header segment
	my $base64 = $header_segment;
	$base64 =~ tr/-_/+\//;
	my $remainder = length($base64) % 4;
	if ($remainder == 1) {
		return 'malformed token';
	}
	$base64 .= '=' x (4 - $remainder) if $remainder;
	# Note: decode_base64 does not die on invalid input, it returns undef.
	my $header_json = decode_base64($base64);
	unless (defined $header_json) {
		return 'cannot decode token header';
	}

	my $header = eval {decode_json($header_json)};
	if (my $error = $@) {
		chomp $error;
		return "invalid token header JSON: $error";
	}
	unless (defined $header and ref $header eq 'HASH') {
		return 'invalid token header';
	}

	my $typ = $header->{typ} // '';
	if ($typ !~ /^(at\+jwt|jwt)$/i) {
		return "unexpected token type '$typ'";
	}

	return;
}

=head2 verify_id_token($id_token_string)

Verifies the ID token by decoding and validating it using the JWKS.

Parameters:
- $id_token_string: The ID token to be verified.

Returns: The verified ID token or undefined if verification fails.

=cut

sub verify_id_token ($id_token_string) {
	get_oidc_configuration();

	my ($id_token, $id_token_verified) = eval {
		my $loaded = OIDC::Lite::Model::IDToken->load($id_token_string);
		my $verified = decode_jwt(
			token => $id_token_string,
			kid_keys => $jwks,
			verify_iss => $oidc_configuration->{issuer},
			accepted_alg => ['RS256'],
		);
		($loaded, $verified);
	};
	if (my $error = $@) {
		chomp $error;
		$log->info('ID token verification failed', {error => $error}) if $log->is_info();
		return;
	}
	$log->debug('id_token found', {id_token => $id_token, id_token_verified => $id_token_verified}) if $log->is_debug();
	unless ($id_token_verified) {
		return;
	}

	return $id_token_verified;
}

=head2 get_token_scopes($access_token_verified)

Extracts the scopes from a verified access token.

The scopes are stored in the space-separated scope claim.

=head3 Arguments

=head4 A verified access token (hash ref). $access_token_verified

=head3 Return values

An array reference containing the scopes.

=cut

sub get_token_scopes ($access_token_verified) {
	return [] unless defined $access_token_verified;
	my $scope_string = $access_token_verified->{scope} // '';
	# split(' ', ...) strips leading whitespace, unlike split(/\s+/, ...)
	return [split(' ', $scope_string)];
}

=head2 has_access_token_scope($access_token_verified, $required_scope)

Checks whether a verified access token has a specific scope.

=head3 Arguments

=head4 A verified access token (hash ref). $access_token_verified

=head4 The scope to check for. $required_scope

=head3 Return values

1 if the token has the scope, 0 otherwise.

=cut

sub has_access_token_scope ($access_token_verified, $required_scope) {
	my $scopes = get_token_scopes($access_token_verified);
	return scalar(grep {$_ eq $required_scope} @$scopes) > 0 ? !!1 : !!0;
}

=head2 verify_access_token_scopes($access_token_verified, @required_scopes)

Checks whether a verified access token has all of the required scopes.

This is the authorization step after authentication (verify_access_token):
a token may be valid for the API (correct audience) but still lack the
permission (scope) for a specific operation, e.g. products:write for edits.

=head3 Arguments

=head4 A verified access token (hash ref). $access_token_verified

=head4 The scopes that must be present. @required_scopes

=head3 Return values

A list of the missing scopes. An empty list means all required scopes are present.

=cut

sub verify_access_token_scopes ($access_token_verified, @required_scopes) {
	my %present = map {$_ => 1} @{get_token_scopes($access_token_verified)};
	return grep {not $present{$_}} @required_scopes;
}

=head2 require_scope($request_ref, $scope)

Checks whether the authenticated user's access token carries the required scope.

This is the authorization step after authentication (verify_access_token in
process_auth_header): a token may be valid for the API (correct audience) but still
lack the permission (scope) for a specific operation, e.g. products:write for edit
endpoints.

If the scope is missing, the request is rejected with an RFC 6750 compliant error:
HTTP 403 Forbidden, a WWW-Authenticate header with error="insufficient_scope", and a
JSON error body. This allows OAuth2 clients to detect that they need to obtain a new
token with the required scope (e.g. by re-running the authorization code flow with an
extended scope parameter).

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head4 The scope that must be present in the token. $scope

=head3 Return values

1 if the token has the scope, 0 otherwise (in which case an error has been added to
$request_ref->{api_response} and the request should not proceed).

=cut

sub require_scope ($request_ref, $scope) {
	my $access_token_string = $request_ref->{access_token};

	unless (defined $access_token_string) {
		$log->info('require_scope - no access token in request', {scope => $scope}) if $log->is_info();
		_add_insufficient_scope_error($request_ref, $scope);
		return 0;
	}

	my $access_token = _verified_token_for_request($request_ref);

	unless (defined $access_token) {
		$log->info('require_scope - token invalid', {scope => $scope}) if $log->is_info();
		_add_insufficient_scope_error($request_ref, $scope);
		return 0;
	}

	if (has_access_token_scope($access_token, $scope)) {
		return !!1;
	}

	$log->info('require_scope - token missing required scope', {scope => $scope})
		if $log->is_info();
	_add_insufficient_scope_error($request_ref, $scope);
	return !!0;
}

=head2 _verified_token_for_request($request_ref)

Returns the verified access token for the request, reusing the token already
verified in process_auth_header() during init_request() to avoid a second JWKS
decode per request. Falls back to verifying here for callers that did not go
through init_request().

Only defined tokens are cached on the request; an invalid token is re-verified
on the next call so that key rotation is picked up.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head3 Return values

The verified access token hash ref, or undef if there is no token or it is invalid.

=cut

sub _verified_token_for_request ($request_ref) {
	my $access_token_string = $request_ref->{access_token};
	unless (defined $access_token_string) {
		return;
	}
	my $access_token = $request_ref->{access_token_verified};
	if ((not defined $access_token) or (($request_ref->{access_token_verified_string} // '') ne $access_token_string)) {
		$access_token = verify_access_token($access_token_string);
		if (defined $access_token) {
			$request_ref->{access_token_verified} = $access_token;
			$request_ref->{access_token_verified_string} = $access_token_string;
		}
	}
	return $access_token;
}

=head2 require_scope_if_token_present($request_ref, $scope)

Checks the required scope only when an OIDC Bearer token was presented.

This is the common case for endpoints that still accept legacy authentication
(session cookie, user_id + password) alongside OIDC: unauthenticated requests
(without a Bearer token) pass through so that legacy auth can be evaluated
downstream, while Bearer requests must carry the required scope.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head4 The scope that must be present in the token. $scope

=head3 Return values

1 if no token was presented or the token has the scope, 0 otherwise (in which
case an error has been added to $request_ref->{api_response} and the request
should not proceed).

=cut

sub require_scope_if_token_present ($request_ref, $scope) {
	if (not defined $request_ref->{access_token}) {
		return !!1;
	}
	return require_scope($request_ref, $scope) ? !!1 : !!0;
}

=head2 enforce_scope_if_token_present($request_ref, $scope)

CGI helper for the "If an OIDC Bearer token is presented, it must carry the
scope" guard shared by the image CGI scripts.

If no Bearer token was presented, returns 1 immediately so legacy session auth
applies. If a token was presented but lacks the scope, sends an RFC 6750
compliant 403 JSON response with a WWW-Authenticate header and exits.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head4 The scope that must be present in the token. $scope

=head3 Return values

1 if the request may proceed. Does not return otherwise (exits with 403).

=cut

sub enforce_scope_if_token_present ($request_ref, $scope) {
	if (not defined $request_ref->{access_token}) {
		return !!1;
	}
	# Intentionally bypasses require_scope() so that no api_response error is
	# recorded: CGI scripts print their own JSON body and exit, and api_response
	# is an API-only field that is undef here.
	my $access_token = _verified_token_for_request($request_ref);
	if (defined $access_token and has_access_token_scope($access_token, $scope)) {
		return !!1;
	}
	$log->info('enforce_scope_if_token_present - token missing required scope or invalid', {scope => $scope})
		if $log->is_info();
	my $r = eval {Apache2::RequestUtil->request();};
	my $data = encode_json({status => 'status not ok', error => 'insufficient_scope'});
	if (defined $r) {
		$r->err_headers_out->set('WWW-Authenticate' =>
				"Bearer error=\"insufficient_scope\", error_description=\"The request requires higher privileges than provided by the access token (missing scope: $scope)\""
		);
		print header(-status => 403, -type => 'application/json', -charset => 'utf-8') . $data;
		eval {$r->rflush();};
		eval {$r->status(200);};
		# rflush + status(200) sends the 403 body while preventing mod_perl
		# from appending its default error page (see cgi/auth.pl and API::send_api_response).
	}
	else {
		print header(-status => 403, -type => 'application/json', -charset => 'utf-8') . $data;
	}
	exit(0);
}

=head2 _add_insufficient_scope_error($request_ref, $scope)

Adds an RFC 6750 compliant insufficient_scope error to the API response and sets the
WWW-Authenticate header so that OAuth2 clients can detect that they need a token with
additional scopes.

=head3 Arguments

=head4 A reference to a hash containing request information. $request_ref

=head4 The missing scope. $scope

=head3 Return values

None.

=cut

sub _add_insufficient_scope_error ($request_ref, $scope) {
	my $response_ref = $request_ref->{api_response};

	add_error(
		$response_ref,
		{
			message => {id => "insufficient_scope"},
			field => {id => "scope", value => $scope},
			impact => {id => "failure"},
		},
		403
	);

	# RFC 6750 section 3.1: the WWW-Authenticate header tells the client
	# that it needs a new token with the required scope
	my $r = eval {Apache2::RequestUtil->request();};
	if (defined $r) {
		$r->err_headers_out->set('WWW-Authenticate' =>
				"Bearer error=\"insufficient_scope\", error_description=\"The request requires higher privileges than provided by the access token (missing scope: $scope)\""
		);
	}

	return;
}

=head2 get_azp($access_token)

Retrieves the authorized party (client ID) from the access token.

It is different for example between the website and the mobile app.

This is useful for example for products change log.

=head3 Arguments

=head4 The access token string. $access_token_string

=head3 Return values

The authorized party (client ID) or undefined if the token is not issued by the correct issuer.

=cut

sub get_azp ($access_token_string) {
	if (not(defined $access_token_string)) {
		return;
	}

	get_oidc_configuration();

	my $access_token;
	# verify token using JWKS (see Auth.pm)
	eval {$access_token = verify_access_token($access_token_string);};
	my $error = $@;
	if ($error) {
		$log->info('Access token invalid', {token => $access_token_string}) if $log->is_info();
		return;
	}

	if (    (defined $oidc_configuration->{issuer})
		and (not($oidc_configuration->{issuer} eq $access_token->{iss})))
	{
		$log->warn(
			'Given token was not issued by the correct issuer',
			{
				actual_iss => $access_token->{iss},
				expected_iss => $oidc_configuration->{issuer},
				azp => $access_token->{azp},
				sub => $access_token->{sub}
			}
		) if $log->is_warn();
		return;
	}

	return $access_token->{azp};
}

=head2 _get_client()

Get the OIDC client that is used to interact with the OIDC server.

This subroutine creates and returns an instance of the OIDC::Lite::Client::WebServer class, which represents the client profile for OpenID Connect (OIDC) authentication. The client profile is used to interact with the OIDC server for authentication and authorization purposes.

The client profile is created with the following parameters:
- id: The client ID provided by the OIDC server.
- secret: The client secret provided by the OIDC server.
- authorize_uri: The authorization endpoint URL provided by the OIDC server.
- access_token_uri: The token endpoint URL provided by the OIDC server.

If the client profile has already been created, it is returned directly without re-creating it.

See L<https://metacpan.org/pod/OIDC::Lite::Client::WebServer> for more information on the OIDC::Lite::Client::WebServer module.

=head3 Arguments

None.

=head3 Return values

A workable instance of OIDC::Lite::Client::WebServer.

=cut

sub _get_client () {
	if ($client) {
		return $client;
	}

	get_oidc_configuration();
	$client = OIDC::Lite::Client::WebServer->new(
		id => $oidc_options{client_id},
		secret => $oidc_options{client_secret},
		authorize_uri => $oidc_configuration->{authorization_endpoint},
		access_token_uri => $oidc_configuration->{token_endpoint},
	);
	return $client;
}

=head2 get_oidc_configuration( )

Ensures that OIDC (OpenID Connect) is discovered and configured.

If OIDC is already discovered, the function returns without doing anything.

Otherwise, it sends a discovery request to the OIDC endpoint and loads the discovery document.
If successful, it updates the OIDC options with the JWKS (JSON Web Key Set) configuration.

=head3 Arguments

None.

=head3 Return values

None.

=cut

sub get_oidc_configuration () {
	if ($oidc_configuration and $jwks) {
		return $oidc_configuration;
	}

	my $discovery_endpoint = $oidc_options{oidc_discovery_url};

	$log->info('Original OIDC configuration', {discovery_endpoint => $discovery_endpoint}) if $log->is_info();

	my $oidc_cache_key = generate_cache_key("oidc_configuration", {discovery_endpoint => $discovery_endpoint});

	if (!$oidc_configuration) {
		$oidc_configuration = safe_cache_get($oidc_cache_key);
	}

	if (!$oidc_configuration) {
		my $discovery_request = HTTP::Request->new(GET => $discovery_endpoint);
		my $discovery_response = LWP::UserAgent::Plugin->new->request($discovery_request);
		if ($discovery_response->is_success) {
			$oidc_configuration = decode_json($discovery_response->content);
			safe_cache_set($oidc_cache_key, $oidc_configuration, $oidc_metadata_cache_ttl);
		}
		else {
			$log->error('Unable to load OIDC data from IdP',
				{discovery_endpoint => $discovery_endpoint, response => $discovery_response->content})
				if $log->is_error();
			return;
		}
	}

	if (!$jwks) {
		_load_jwks_configuration_to_oidc_options($oidc_configuration->{jwks_uri});
	}

	return $oidc_configuration;
}

=head2 _load_jwks_configuration_to_oidc_options( $jwks_uri )

Loads the JWKS from $jwks_uri, and stores it in the $jkw variable.

JWKS aka JSON Web Key Sets are essential to validate access tokens
https://auth0.com/docs/secure/tokens/json-web-tokens/json-web-key-sets

=head3 Arguments

=head4 URI to the JWKS. $jwks_uri

=head3 Return values

None.

=cut

sub _load_jwks_configuration_to_oidc_options ($jwks_uri) {
	my $jwks_cache_key = generate_cache_key("oidc_jwks", {jwks_uri => $jwks_uri});

	$jwks = safe_cache_get($jwks_cache_key);
	if ($jwks) {
		return;
	}

	my $jwks_request = HTTP::Request->new(GET => $jwks_uri);
	my $jwks_response = LWP::UserAgent::Plugin->new->request($jwks_request);
	unless ($jwks_response->is_success) {
		$log->error('Unable to load JWKS from IdP', {response => $jwks_response->content}) if $log->is_error();
		return;
	}

	$jwks = decode_json($jwks_response->content);
	safe_cache_set($jwks_cache_key, $jwks, $oidc_metadata_cache_ttl);

	return;
}

=head2 write_auth_deprecated_headers()

Writes the deprecation notice for old authentication sites as HTTP headers.

=head3 Arguments

None.

=head3 Return values

None.

=cut

sub write_auth_deprecated_headers() {
	if (get_oidc_implementation_level() >= 5) {
		# Add the deprecation warning once we have fully migrated to Keycloak
		#10558: We still need to implement the mechanism for creating client_id / secrets for API users
		my $r = Apache2::RequestUtil->request();
		$r->err_headers_out->set('Deprecation', 'Mon, 01 Jan 2026 00:00:00 GMT');
		$r->err_headers_out->set('Sunset', 'Tue, 01 Jan 2027 18:00:00 GMT');
	}
	return;
}

=head2 get_oidc_implementation_level()

Returns the current Keycloak implementation level

0 = Not available
1 = Use legacy Authentication and Registration but keep users in sync
2 = Users are fully synced. Use Keycloak as the primary source of truth for user data and authentication but use legacy login and Registration forms. Respond to Keycloak events for user registration / deletion tasks (welcome email, etc.)
3 = Use Keycloak backend and front end for all authentication. Use new Keycloak registration forms but legacy account management forms
4 = [MOVED TO STEP 2] 
5 = Fully implemented, including Keycloak account management forms

=cut

sub get_oidc_implementation_level() {
	return $oidc_options{oidc_implementation_level};
}

1;
