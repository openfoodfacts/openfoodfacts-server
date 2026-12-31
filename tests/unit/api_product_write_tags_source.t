#!/usr/bin/perl -w

use ProductOpener::PerlStandards;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use ProductOpener::Config qw/:all/;
use ProductOpener::APIProductWrite;

local $options{users_tags_sources} = {"some-bot" => "some-bot-source"};

my $product_ref = {lc => "en"};

sub write_categories ($user_id, $categories_ref) {
	my $request_ref = {user_id => $user_id, api_response => {}};
	ProductOpener::APIProductWrite::update_tags_fields($request_ref, $product_ref, "categories", 0, "en",
		$categories_ref);
	return;
}

write_categories("some-bot", ["en:coffees"]);
write_categories("some-user", ["en:teas"]);

is([sort keys %{$product_ref->{tags_sources}{categories}}], ["packaging", "some-bot-source"]);
is($product_ref->{tags_sources}{categories}{"some-bot-source"}{tags}, ["en:coffees"]);
is($product_ref->{tags_sources}{categories}{packaging}{tags}, ["en:teas"]);
ok((grep {$_ eq "en:coffees"} @{$product_ref->{categories_tags}}), "bot category in categories_tags");
ok((grep {$_ eq "en:teas"} @{$product_ref->{categories_tags}}), "user category in categories_tags");

# no user id (anonymous write): default source
$product_ref = {lc => "en"};
write_categories(undef, ["en:teas"]);
is([keys %{$product_ref->{tags_sources}{categories}}], ["packaging"]);

done_testing();
