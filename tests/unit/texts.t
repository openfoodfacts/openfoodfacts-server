#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use ProductOpener::Lang qw/%Lang/;
use ProductOpener::Texts
	qw/%texts_translated_route_to_text_id %texts_text_id_to_translated_route %texts init_translated_text_routes_for_all_languages load_texts_from_lang_directory/;

init_translated_text_routes_for_all_languages();
load_texts_from_lang_directory();

# The translated routes are initialized when the module is loaded
# Check that the French route 'decouvrir' maps to 'discover'
is($texts_translated_route_to_text_id{'decouvrir'}, 'discover', 'French route decouvrir maps to discover');

# The texts are loaded when the module is loaded
# Check that the 'discover' text is available in English and French
ok(exists $texts{'discover'}{'en'}, 'Discover text available in English');
ok(exists $texts{'discover'}{'fr'}, 'Discover text available in French');

my $saved_app_link_fr = $Lang{get_the_app_link_off}{fr};
my $saved_press_link_de = $Lang{footer_press_link}{de};
$Lang{get_the_app_link_off}{fr} = '/сұлулық';
$Lang{footer_press_link}{de} = '/faq';
%texts_translated_route_to_text_id = ();
%texts_text_id_to_translated_route = ();

ok(lives {init_translated_text_routes_for_all_languages()}, 'Bad route translations do not stop the server');
is($texts_text_id_to_translated_route{'open-food-facts-mobile-app'}{fr}, undef, 'Route that is not a slug is skipped');
is($texts_translated_route_to_text_id{'сұлулық'}, undef, 'Route that is not a slug is not routed');
is($texts_text_id_to_translated_route{'press'}{de}, undef, 'Route already used by another text is skipped');
is($texts_translated_route_to_text_id{'faq'}, 'faq', 'Route keeps its first text');
is($texts_translated_route_to_text_id{'presse'}, 'press', 'Other routes still load');

$Lang{get_the_app_link_off}{fr} = $saved_app_link_fr;
$Lang{footer_press_link}{de} = $saved_press_link_de;

done_testing();
