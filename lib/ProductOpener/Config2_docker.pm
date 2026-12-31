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
	use vars qw(@ISA @EXPORT @EXPORT_OK %EXPORT_TAGS);
	require Exporter;
	@ISA = qw(Exporter);
	@EXPORT = qw();
	@EXPORT_OK = qw(
		$server_domain
		@ssl_subdomains
		$producers_platform
		$data_root
		$conf_root
		$sftp_root
		$www_root
		$geolite2_path
		$log_emails
		$mongodb
		$mongodb_host
		$mongodb_timeout_ms
		$memd_servers
		$tesseract_ocr_available
		$google_cloud_vision_api_key
		$google_cloud_vision_api_url
		$google_cloud_vision_timeout
		$google_drive_api_key
		$crowdin_project_identifier
		$crowdin_project_key
		$brevo_api_key
		$list_id
		$ecobalyse_api_token
		$robotoff_url
		$query_url
		$events_url
		$facets_kp_url
		$events_username
		$events_password
		$redis_url
		$folksonomy_url
		$recipe_estimator_url
		$recipe_estimator_service
		%server_options
		$build_cache_repo
		$rate_limiter_blocking_enabled
		$rate_limiter_disabled
		$crm_url
		$crm_api_url
		$crm_username
		$crm_db
		$crm_pwd
		$serialize_to_json
		$oidc_implementation_level
		$oidc_discovery_url
		$oidc_client_id
		$oidc_client_secret
		%slack_hook_urls
		$health_check_api_key

	);
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}
use vars @EXPORT_OK;    # no 'my' keyword for these
use utf8;

# Set PRODUCERS_PLATFORM to a non empty and non 0 value to enable the producers platform
# by default, the producers platform is not activated
$producers_platform = $ENV{PRODUCERS_PLATFORM} ? 1 : 0;

# server constants
# $po_domain and $server_domain are prefixed by pro. on the producers platform
my $po_domain = $producers_platform ? "pro." . $ENV{PRODUCT_OPENER_DOMAIN} : $ENV{PRODUCT_OPENER_DOMAIN};
my $po_port = $ENV{PRODUCT_OPENER_PORT};
my $is_localhost = index($po_domain, 'localhost') != -1;

$server_domain = $is_localhost && $po_port != '80' ? "$po_domain:$po_port" : $po_domain;
@ssl_subdomains = $is_localhost ? qw() : qw(*);

# server paths
$data_root = "/mnt/podata";
$www_root = "/opt/product-opener/html";
$conf_root = "/opt/product-opener/conf";
$sftp_root = "/mnt/podata/sftp";
$geolite2_path = $ENV{GEOLITE2_PATH};

$mongodb_host = $ENV{MONGODB_HOST} || "mongodb";
my $flavor_short = $ENV{PRODUCT_OPENER_FLAVOR_SHORT} || "off";
# Note: In production we currently only have one producer platform, for off-pro.
$mongodb = $ENV{MONGODB_DATABASE} || ($producers_platform ? "${flavor_short}-pro" : $flavor_short);
$mongodb_timeout_ms = 50000;    # config option max_time_ms/maxTimeMS

$memd_servers = ["memcached:11211"];

$tesseract_ocr_available = $ENV{TESSERACT_OCR_AVAILABLE} // 1;    # Set to 0 to disable Tesseract OCR
$google_cloud_vision_api_key = $ENV{GOOGLE_CLOUD_VISION_API_KEY};
$google_cloud_vision_api_url = $ENV{GOOGLE_CLOUD_VISION_API_URL} || "https://vision.googleapis.com/v1/images:annotate";
# Timeout in seconds for a call to the Google Cloud Vision API. Without one, a stalled call keeps
# the Apache worker or the Minion worker busy for the default timeout of the user agent.
$google_cloud_vision_timeout = $ENV{GOOGLE_CLOUD_VISION_TIMEOUT} // 30;
# API key restricted to the Google Drive API, to list the images of public Google Drive folders (producers platform)
$google_drive_api_key = $ENV{GOOGLE_DRIVE_API_KEY};

$crowdin_project_identifier = $ENV{CROWDIN_PROJECT_IDENTIFIER};
$crowdin_project_key = $ENV{CROWDIN_PROJECT_KEY};

$brevo_api_key = $ENV{BREVO_API_KEY};
$list_id = $ENV{BREVO_LIST_ID};

$ecobalyse_api_token = $ENV{ECOBALYSE_API_TOKEN};

my $postgres_host = $ENV{POSTGRES_HOST} || "postgres";
my $postgres_user = $ENV{POSTGRES_USER};
my $postgres_password = $ENV{POSTGRES_PASSWORD};
my $postgres_db = $ENV{POSTGRES_DB} || "minion";
my $postgres_url = "postgresql://${postgres_user}:${postgres_password}\@${postgres_host}/${postgres_db}";

# do we want to log emails instead of sending them (dev environments)
$log_emails = $ENV{OFF_LOG_EMAILS} // 0;

# Set this to your instance of https://github.com/openfoodfacts/robotoff/ to
# enable an in-site robotoff-asker in the product page
$robotoff_url = $ENV{ROBOTOFF_URL};

# Set this to your instance of https://github.com/openfoodfacts/openfoodfacts-query/ to
# enable product counts and aggregations / facets
$query_url = $ENV{QUERY_URL};

# Set this to your instance of https://github.com/openfoodfacts/openfoodfacts-events
# enable creating events for some actions (e.g. when a product is edited)
$events_url = $ENV{EVENTS_URL};
$events_username = $ENV{EVENTS_USERNAME};
$events_password = $ENV{EVENTS_PASSWORD};

# Set this to your instance of https://github.com/openfoodfacts/facets-knowledge-panels
# Inject facet knowledge panels
$facets_kp_url = $ENV{FACETS_KP_URL};

# Set this to your instance of the search service to enable writes to it
$redis_url = $ENV{REDIS_URL};

# Set this to your instance of https://github.com/openfoodfacts/folksonomy_api/ to
# enable folksonomy features
$folksonomy_url = $ENV{FOLKSONOMY_URL};

# Set this to your instance of https://recipe-estimator.openfoodfacts.org/api/v3/estimate_recipe
# to enable recipe estimation features in Product Opener
$recipe_estimator_url = $ENV{RECIPE_ESTIMATOR_URL};
# To test a locally running recipe-estimator with Product Opener in a docker dev environment:
# run recipe-estimator with `uvicorn recipe_estimator.main:app --reload --host 0.0.0.0`

# Set recipe_estimator_service to "estimate_recipe" to get default algorithm,
# or "estimate_recipe_[glop|scipy|cvxpy] to use a specific algorithm
# or "product_opener" to use the legacy Product Opener algorithm
$recipe_estimator_service = $ENV{RECIPE_ESTIMATOR_SERVICE} || "product_opener";

%server_options = (
	producers_platform => $producers_platform,
	minion_backend => {Pg => $postgres_url},
	minion_local_queue => $server_domain,
	cookie_domain => $ENV{PRODUCT_OPENER_DOMAIN},
	# The session and OIDC cookies carry the authentication credential, so they must not be sent over
	# plaintext HTTP. A Secure cookie is however never sent back over plain HTTP, so flagging it on
	# a HTTP-only instance makes sign-in fail silently.
	# Local development serves port 80 only, and Safari refuses to store Secure cookies even on the
	# trustworthy *.localhost origin, so it is disabled there, like @ssl_subdomains above.
	# Set PRODUCT_OPENER_SECURE_COOKIES=1 to check production behaviour from a local dev instance.
	secure_cookies => $ENV{PRODUCT_OPENER_SECURE_COOKIES} // ($is_localhost ? 0 : 1),
);

if ($producers_platform) {
	# this is for producer platform only
	%server_options = (
		%server_options,
		private_products => $producers_platform,    # 1 to make products visible only to the owner (producer platform)
		minion_export_queue => $ENV{PRODUCT_OPENER_DOMAIN},
		export_servers => {public => "off", experiment => "off-exp"},
		export_data_root => "/mnt/podata/export",
		minion_daemon_server_and_port => "http://0.0.0.0:3001",
		# this one does not seems to be used
		minion_admin_server_and_port => "http://0.0.0.0:3003",
	);
}

$build_cache_repo = $ENV{BUILD_CACHE_REPO};

$rate_limiter_blocking_enabled = $ENV{RATE_LIMITER_BLOCKING_ENABLED} // "0";

# Rate limiter disabled flag - set to 1 to disable application-level rate limiting
# Default is 0/undefined (rate limiting ENABLED) for production safety
$rate_limiter_disabled = $ENV{RATE_LIMITER_DISABLED} // "0";

# Odoo CRM
$crm_url = $ENV{ODOO_CRM_URL};
$crm_api_url = $crm_url . '//xmlrpc/2/' if $crm_url;
$crm_username = $ENV{ODOO_CRM_USER};
$crm_db = $ENV{ODOO_CRM_DB};
$crm_pwd = $ENV{ODOO_CRM_PASSWORD};

#11901: Remove once production is migrated
$serialize_to_json = $ENV{SERIALIZE_TO_JSON};

$oidc_implementation_level = $ENV{OIDC_IMPLEMENTATION_LEVEL};
$oidc_client_id = $ENV{OIDC_CLIENT_ID};
$oidc_discovery_url = $ENV{OIDC_DISCOVERY_URL};
$oidc_client_secret = $ENV{OIDC_CLIENT_SECRET};

# Slack URLs
%slack_hook_urls = ();
if ((defined $ENV{SLACK_HOOK_URLS}) and ($ENV{SLACK_HOOK_URLS} ne '')) {
	foreach my $kvp (split(',', $ENV{SLACK_HOOK_URLS})) {
		$kvp =~ s/^\s+|\s+$//g;    # Trim leading and trailing whitespace
		if (not($kvp =~ m/^(?<channel>.+)=(?<url>https?.+)$/)) {
			next;
		}

		$slack_hook_urls{$+{channel}} = $+{url};
	}
}

# Health check API key
$health_check_api_key = $ENV{HEALTH_CHECK_API_KEY};

1;
