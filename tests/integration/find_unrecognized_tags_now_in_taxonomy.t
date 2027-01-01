#!/usr/bin/perl -w

# Products keep the brands tags computed when they were last updated:
# check that scripts/find_unrecognized_tags_now_in_taxonomy.pl finds the tags that now match a taxonomy entry,
# and that update_all_products.pl then updates them to the canonical tag (issue #14198)

use ProductOpener::PerlStandards;

use Test2::V0;
use File::Temp qw/tempdir/;

use ProductOpener::APITest qw/wait_application_ready/;
use ProductOpener::Test qw/remove_all_products/;
use ProductOpener::Data qw/get_products_collection/;
use ProductOpener::Products qw/init_product store_product/;

wait_application_ready(__FILE__);
remove_all_products();

# brands field, and brands tag the product has if it was last updated before "xx: Twix" was added to the
# brands taxonomy (or before brands were taxonomized, for the tag without the xx: prefix)
my %products = (
	"2000000141981" => ["Twix", "xx:Twix"],
	"2000000141982" => ["TWIX", "xx:TWIX"],
	"2000000141983" => ["twix", "twix"],
	# already up to date
	"2000000141984" => ["Twix", "xx:twix"],
	# still not in the taxonomy
	"2000000141985" => ["Some unknown brand", "xx:Some unknown brand"],
);

foreach my $code (sort keys %products) {
	my ($brands, $brand_tag) = @{$products{$code}};
	my $product_ref = init_product("tests", undef, $code, "en:france");
	$product_ref->{lc} = "en";
	$product_ref->{lang} = "en";
	$product_ref->{product_name} = "Product $code";
	$product_ref->{brands} = $brands;
	$product_ref->{brands_hierarchy} = [$brand_tag];
	$product_ref->{brands_tags} = [$brand_tag];
	store_product("tests", $product_ref, "test product with an outdated brands tag");
}

my $tmp_dir = tempdir(CLEANUP => 1);
my $codes_file = "$tmp_dir/codes.txt";

my $output = `perl scripts/find_unrecognized_tags_now_in_taxonomy.pl --tagtype brands --codes-output $codes_file`;
is(
	[split(/\n/, $output)],
	["brands\ttwix\txx:twix\t1", "brands\txx:TWIX\txx:twix\t1", "brands\txx:Twix\txx:twix\t1",],
	"tags that now match a taxonomy entry"
);

open(my $in, "<", $codes_file) or die("Cannot read $codes_file: $!\n");
chomp(my @codes = <$in>);
close($in);
is(\@codes, ["2000000141981", "2000000141982", "2000000141983"], "codes of the products to reprocess");

# reprocess the products, as described in docs/dev/how-to-reprocess-products-after-a-taxonomy-change.md
`perl scripts/update_all_products.pl --query-codes-from-file $codes_file --fields brands 2>&1`;

my %brands_tags = map {$_->{code} => $_->{brands_tags}}
	get_products_collection()->query({code => {'$in' => [keys %products]}})->fields({code => 1, brands_tags => 1})->all;
is(
	\%brands_tags,
	{
		"2000000141981" => ["xx:twix"],
		"2000000141982" => ["xx:twix"],
		"2000000141983" => ["xx:twix"],
		"2000000141984" => ["xx:twix"],
		"2000000141985" => ["xx:Some unknown brand"],
	},
	"brands tags after reprocessing"
);

is(`perl scripts/find_unrecognized_tags_now_in_taxonomy.pl --tagtype brands`, "", "no outdated tags left");

done_testing();
