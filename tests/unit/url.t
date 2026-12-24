#!/usr/bin/perl -w

use ProductOpener::PerlStandards;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use ProductOpener::Config qw/:all/;
use ProductOpener::URL qw/get_producers_platform_url/;

# Assign (do not local) the config variables, so that ProductOpener::URL sees the new values
@ssl_subdomains = ('*');

# Open Food Facts has its own producers platform
$server_domain = "openfoodfacts.org";
$options{product_type} = "food";
delete $options{producers_platform_product_type};
is(get_producers_platform_url("world"), "https://world.pro.openfoodfacts.org/");

# On the producers platform itself, .pro is not added twice
$server_domain = "pro.openfoodfacts.org";
is(get_producers_platform_url("world"), "https://world.pro.openfoodfacts.org/");

# Flavors without a producers platform link to the Open Food Facts one
$server_domain = "openproductsfacts.org";
$options{product_type} = "product";
$options{producers_platform_product_type} = "food";
is(get_producers_platform_url("world"), "https://world.pro.openfoodfacts.org/");
is(get_producers_platform_url("fr"), "https://fr.pro.openfoodfacts.org/");

done_testing();
