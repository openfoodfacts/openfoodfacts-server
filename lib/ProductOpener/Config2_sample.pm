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

## no critic (RequireFilenameMatchesPackage);

package ProductOpener::Config2;

use utf8;
use ProductOpener::PerlStandards;
use Exporter qw< import >;

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		$server_domain
		@ssl_subdomains
		$data_root
		$conf_root
		$www_root
		$sftp_root
		$geolite2_path
		$mongodb
		$mongodb_host
		$mongodb_timeout_ms
		$memd_servers
		$crowdin_project_identifier
		$crowdin_project_key
		$robotoff_url
		$query_url
		$events_url
		$events_username
		$events_password
		$redis_url
		$folksonomy_url
		$google_drive_api_key
		%server_options
		$serialize_to_json
		$oidc_implementation_level
		$oidc_discovery_url
		$oidc_client_id
		$oidc_client_secret
		$oidc_audience
		%slack_hook_urls
		$rate_limiter_blocking_enabled
		$rate_limiter_disabled
	);
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}
use vars @EXPORT_OK;    # no 'my' keyword for these

# server constants
$server_domain = "openfoodfacts.org";

@ssl_subdomains = qw(
	*
);

# server paths
$www_root = "/home/off/html";
$conf_root = "/home/off";
$data_root = "/home/off";
$sftp_root = "/home/sftp";

$geolite2_path = '/usr/local/share/GeoLite2-Country/GeoLite2-Country.mmdb';

$mongodb = "off";    # MongoDB database name
$mongodb_host = "localhost";
$mongodb_timeout_ms = 50000;    # config option max_time_ms/maxTimeMS

$memd_servers = ["127.0.0.1:11211"];

$crowdin_project_identifier = '';
$crowdin_project_key = '';

# Set this to your instance of https://github.com/openfoodfacts/robotoff/ to
# enable an in-site robotoff-asker in the product page
$robotoff_url = '';
$query_url = '';

# Set this to your instance of https://github.com/openfoodfacts/openfoodfacts-events
# enable creating events for some actions (e.g. when a product is edited)
$events_url = '';
$events_username = '';
$events_password = '';

$redis_url = '';

# Set this to your instance of https://github.com/openfoodfacts/folksonomy_api/ to
# enable folksonomy features
$folksonomy_url = 'https://api.folksonomy.openfoodfacts.org';

# API key restricted to the Google Drive API, used on the producers platform to list the images
# of public Google Drive folders that producers import photos from. Leave empty to disable the feature.
$google_drive_api_key = '';

%server_options = (

	cookie_domain => "openfoodfacts.dev",    # if not set, default to $server _domain

	# The session and OIDC cookies carry the authentication credential, so they must not be sent over
	# plaintext HTTP. Keep this to 1 on any deployment served over HTTPS: a Secure cookie is never
	# sent back over plain HTTP, so flagging it on a HTTP-only instance makes sign-in fail silently.
	# Only turn it off for an instance that is deliberately served over plain HTTP.
	secure_cookies => 1,

	private_products => 1,    # Make products visible only to the owner
							  # Tells that session_cookie (which is normally limitted by ip)
							  # can be trusted also for those ip addresses
	minion_backend => {'Pg' => 'postgresql://off:******@10.1.0.120/minion'},
	minion_local_queue => "openfoodfacts.org",

	# Only for producers platform
	# private_products => 0, # 1 to make products visible only to the owner (producer platform)
	# minion_export_queue => $ENV{PRODUCT_OPENER_DOMAIN},
	# export_servers => {public => "off", experiment => "off-exp"},
	# export_data_root => "/mnt/podata/export",
	# minion_daemon_server_and_port => "http://0.0.0.0:3001",
	# this one does not seems to be used
	# minion_admin_server_and_port => "http://0.0.0.0:3003",

	# Hosts that the import feature is allowed to download images from, even if they do not
	# resolve to a globally routable address (e.g. a supplier serving images from a private
	# network). By default, an image url is only fetched if it resolves to a globally routable
	# address, so that the import cannot be used to reach our internal services.
	# allowed_image_download_hosts => ["images.example.com"],
);

#11901: Remove once production is migrated
$serialize_to_json = 2;

$oidc_implementation_level = 1;
$oidc_client_id = 'OFF';
$oidc_client_secret = 'A secret';
$oidc_discovery_url = 'http://10.1.0.104:5600/realms/openfoodfacts/.well-known/openid-configuration';
# Audience (aud claim) that access tokens must carry to be accepted by the ProductOpener API.
# Must match the off-api client scope configured in Keycloak. Leave empty to skip the check
# (e.g. during migration, before the Keycloak realm has been updated).
$oidc_audience = 'off-api';

# associate each channel (by name) with its url (containing auth)
%slack_hook_urls = ();

# Rate limiter disabled flag - set to 1 to disable application-level rate limiting
# Default is 0/undefined (rate limiting ENABLED) for production safety
$rate_limiter_disabled = 0;

1;
