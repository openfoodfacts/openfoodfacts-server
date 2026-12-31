#!/usr/bin/perl -w

# Check that every AGRIBALYSE code set in the categories, ingredients and additives taxonomies
# exists in the AGRIBALYSE data loaded by Product Opener.
#
# AGRIBALYSE codes are not always CIQUAL codes: AGRIBALYSE 3.2 splits some CIQUAL foods into
# variants with a suffix (e.g. CIQUAL 20047 tomato is AGRIBALYSE 20047_1, 20047_2 and 20047_3),
# and CIQUAL 2025 renumbered many foods. A code that is not in the AGRIBALYSE data gives
# no environmental score for the products in that category.

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use ProductOpener::Tags qw/%properties/;
use ProductOpener::EnvironmentalScore qw/load_agribalyse_data %agribalyse/;

load_agribalyse_data();

ok(scalar keys %agribalyse > 0, "AGRIBALYSE data is loaded");

foreach my $tagtype ("categories", "ingredients", "additives") {

	# List the tags whose AGRIBALYSE code is not in the AGRIBALYSE data, as "tag property: code"
	my @unknown_codes = ();

	foreach my $tagid (sort keys %{$properties{$tagtype}}) {
		foreach my $property ("agribalyse_food_code:en", "agribalyse_proxy_food_code:en") {
			my $code = $properties{$tagtype}{$tagid}{$property};
			next if not defined $code;
			if (not defined $agribalyse{$code}) {
				push @unknown_codes, "$tagid $property: $code";
			}
		}
	}

	is(\@unknown_codes, [], "all AGRIBALYSE codes in the $tagtype taxonomy exist in the AGRIBALYSE data")
		or diag(join("\n", @unknown_codes));
}

done_testing();
