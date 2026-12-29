#!/usr/bin/perl -w

# A product remembers the file size of every image uploaded to it, and refuses an upload whose size it has seen.
# That memory was not cleared when an image was deleted, so a deleted photo could not be uploaded again.
# A: upload, trash, upload again. B: E->D, trash on D, F->D. C: the same photo twice is still refused.

use ProductOpener::PerlStandards;

use Test2::V0;
use ProductOpener::APITest qw/:all/;
use ProductOpener::Products qw/retrieve_product/;
use ProductOpener::Test qw/remove_all_products remove_all_users/;
use ProductOpener::TestDefaults qw/%default_product_form %default_user_form %admin_user_form %moderator_user_form/;

use File::Basename "dirname";
use Storable qw(dclone);
use JSON::MaybeXS qw/decode_json/;

wait_application_ready(__FILE__);
remove_all_products();
remove_all_users();

my $sample_products_images_path = dirname(__FILE__) . "/inputs/upload_images";
my $photo_path = "$sample_products_images_path/1.jpg";

# Create an admin, to be able to grant moderator status
my $admin_ua = new_client();
create_user($admin_ua, \%admin_user_form);

# Create a normal user, who uploads the photos
my $ua = new_client();
my %create_user_args = (%default_user_form, (email => 'bob@example.com'));
create_user($ua, \%create_user_args);

# Create a moderator user, who is the only one allowed to delete or move images
my $moderator_ua = new_client();
create_user($moderator_ua, \%moderator_user_form);

# Admin gives moderator status to the moderator user
my %moderator_edit_form = (
	%moderator_user_form,
	user_group_moderator => "1",
	type => "edit",
);
my $resp = edit_user($admin_ua, \%moderator_edit_form);
ok(!html_displays_error($resp));

# Create a product (the upload and move endpoints would also create it, but this gives it a name)
sub create_product ($code) {
	my %product_form = (%{dclone(\%default_product_form)}, (code => $code), product_name => "Product $code",);
	edit_product($ua, \%product_form);
	return;
}

# Number of uploaded images the product really has (ground truth, read from the product itself)
sub uploaded_images_count ($code) {
	my $product_ref = retrieve_product($code);
	return 0 if not defined $product_ref;
	return scalar keys %{$product_ref->{images}{uploaded} // {}};
}

# Upload the photo through the legacy endpoint. We do not use API v3, because the in-memory
# filehandle it uses has no size, so it never reaches the "already received" check.
# The endpoint answers 200 even for a refused image: the outcome is in the JSON status.
sub upload_photo ($code) {
	my $response = $ua->post(
		construct_test_url('/cgi/product_image_upload.pl'),
		Content_Type => 'form-data',
		Content => {
			code => $code,
			imagefield => 'front_en',
			imgupload_front_en => [$photo_path, '1.jpg'],
		}
	);
	is($response->code, 200, "$code - upload request answered");
	my $json_ref = eval {decode_json($response->decoded_content)};
	return $json_ref // {};
}

# Moderator moves the image(s) to another product, or to the trash
sub moderator_moves_image ($code, $imgid, $move_to) {
	my $response = $moderator_ua->post(
		construct_test_url('/cgi/product_image_move.pl'),
		Content => {
			code => $code,
			imgids => $imgid,
			move_to_override => $move_to,
		}
	);
	is($response->code, 200, "$code - moderator moved image $imgid to $move_to");
	return;
}

# The id of the (only) uploaded image of a product
sub only_imgid ($code) {
	my @imgids = keys %{retrieve_product($code)->{images}{uploaded} // {}};
	return $imgids[0];
}

# ---- Test A: upload, trash, upload again ----
{
	my $code = '0900000000139';
	create_product($code);

	my $json_ref = upload_photo($code);
	is($json_ref->{status}, 'status ok', 'A - first upload is accepted');
	is(uploaded_images_count($code), 1, 'A - the product has the photo');

	moderator_moves_image($code, only_imgid($code), 'trash');
	is(uploaded_images_count($code), 0, 'A - after trashing, the product has no photo');

	$json_ref = upload_photo($code);
	is($json_ref->{status}, 'status ok', 'A - uploading the deleted photo again is accepted')
		or diag("response: " . ($json_ref->{error} // 'no error field'));
	is(uploaded_images_count($code), 1, 'A - the photo is on the product again');

	# Duplicates must still be caught after the fix
	$json_ref = upload_photo($code);
	is($json_ref->{status}, 'status not ok', 'A - a third upload of the same photo is refused');
	is(uploaded_images_count($code), 1, 'A - the product still has exactly one photo');
}

# ---- Test B: E -> D, trash on D, then F -> D ----
{
	my ($e, $d, $f) = ('0900000000146', '0900000000153', '0900000000160');
	create_product($_) for ($e, $d, $f);

	upload_photo($e);
	is(uploaded_images_count($e), 1, 'B - E has the photo');

	moderator_moves_image($e, only_imgid($e), $d);
	is(uploaded_images_count($d), 1, 'B - the photo moved from E to D');
	is(uploaded_images_count($e), 0, 'B - E no longer has the photo');

	moderator_moves_image($d, only_imgid($d), 'trash');
	is(uploaded_images_count($d), 0, 'B - the photo was trashed on D');

	upload_photo($f);
	is(uploaded_images_count($f), 1, 'B - F has the photo');

	moderator_moves_image($f, only_imgid($f), $d);
	is(uploaded_images_count($d), 1, 'B - the photo moved from F to D, and is on D')
		or diag("D has " . uploaded_images_count($d) . " photo(s), F has " . uploaded_images_count($f));
	is(uploaded_images_count($f), 0, 'B - the photo is gone from F');
}

# ---- Test C: same photo twice, nothing deleted: still refused ----
{
	my $code = '0900000000177';
	create_product($code);

	my $json_ref = upload_photo($code);
	is($json_ref->{status}, 'status ok', 'C - first upload is accepted');

	$json_ref = upload_photo($code);
	is($json_ref->{status}, 'status not ok', 'C - the same photo uploaded again is refused');
	is(uploaded_images_count($code), 1, 'C - the product still has exactly one photo');
}

done_testing();
