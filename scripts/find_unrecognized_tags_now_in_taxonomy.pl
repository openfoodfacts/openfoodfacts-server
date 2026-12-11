#!/usr/bin/perl -w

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

use ProductOpener::PerlStandards;
use utf8;

my $usage = <<TXT
find_unrecognized_tags_now_in_taxonomy.pl: list the tags of products that did not match any taxonomy entry
when the products were last updated, but that now match one. No writes.

e.g. brands_tags contains xx:Twix (the brand was entered before "xx: Twix" was added to the brands taxonomy),
while searches and facets for Twix now look for the canonical tag xx:twix.

Usage:

find_unrecognized_tags_now_in_taxonomy.pl --tagtype brands [--tagtype labels] [--codes-output codes.txt]

Output:
- one line per tag, tab separated: tag type, tag in the products, canonical taxonomy tag, number of products
- --codes-output: the codes of the products that have at least one of those tags, one per line.
  The products can then be reprocessed with:
  update_all_products.pl --query-codes-from-file codes.txt --fields brands

See docs/dev/how-to-reprocess-products-after-a-taxonomy-change.md
TXT
	;

use ProductOpener::Data qw/get_products_collection/;
use ProductOpener::Tags qw/%taxonomy_fields get_taxonomy_tag_for_unrecognized_tag/;

use Getopt::Long;

my @tagtypes = ();
my $codes_output;

GetOptions(
	"tagtype=s" => \@tagtypes,
	"codes-output=s" => \$codes_output,
) or die($usage);

@tagtypes = split(/,/, join(',', @tagtypes));
@tagtypes or die($usage);

foreach my $tagtype (@tagtypes) {
	defined $taxonomy_fields{$tagtype} or die("$tagtype is not a taxonomized field\n");
}

binmode(STDOUT, ":encoding(UTF-8)");

my $products_collection = get_products_collection({timeout => 3 * 60 * 60 * 1000});

my %codes = ();

foreach my $tagtype (@tagtypes) {

	my $field = $tagtype . "_tags";

	# List all the distinct tags of the field, with their number of products
	my $tags_cursor = $products_collection->aggregate(
		[
			{'$unwind' => '$' . $field}, {'$group' => {_id => '$' . $field, n => {'$sum' => 1}}},
			{'$sort' => {_id => 1}},
		],
		{allowDiskUse => 1}
	);

	my @tags_now_in_taxonomy = ();

	while (my $tag_ref = $tags_cursor->next) {
		my $tag = $tag_ref->{_id};
		next if ((not defined $tag) or (ref $tag));
		my $canon_tag = get_taxonomy_tag_for_unrecognized_tag($tagtype, $tag);
		next if not defined $canon_tag;
		print join("\t", $tagtype, $tag, $canon_tag, $tag_ref->{n}) . "\n";
		push @tags_now_in_taxonomy, $tag;
	}

	next if not defined $codes_output;

	# Find the products that have those tags, in batches to keep the queries small
	while (my @batch = splice(@tags_now_in_taxonomy, 0, 1000)) {
		my $products_cursor = $products_collection->query({$field => {'$in' => \@batch}})->fields({code => 1});
		while (my $product_ref = $products_cursor->next) {
			$codes{$product_ref->{code}} = 1;
		}
	}
}

if (defined $codes_output) {
	open(my $out, ">:encoding(UTF-8)", $codes_output) or die("Cannot write $codes_output: $!\n");
	print $out "$_\n" foreach sort keys %codes;
	close($out);
	print STDERR scalar(keys %codes) . " product codes written to $codes_output\n";
}
