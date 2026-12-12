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

=encoding UTF-8

=head1 NAME

ProductOpener::ImageStorage - file system storage abstraction for product images, thumbnails, and OCR files

=head1 SYNOPSIS

	use ProductOpener::ImageStorage qw/
		get_product_raw_image_path
		get_product_thumbnail_path
		get_product_ocr_json_path
		read_ocr_json_file
		write_ocr_json_file
	/;

=head1 DESCRIPTION

C<ProductOpener::ImageStorage> centralizes active file system path resolution and I/O
operations for product images, resized thumbnails, and compressed OCR JSON files.

All paths currently resolve under C<$BASE_DIRS{PRODUCTS_IMAGES}> to preserve existing
storage layout while preparing for future storage hierarchy separation.

=cut

package ProductOpener::ImageStorage;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		&get_products_images_root
		&get_image_storage_roots
		&ensure_image_storage_dirs_created
		&ensure_image_storage_dirs_created_or_die
		&get_product_images_dir
		&product_images_dir_exists
		&ensure_product_images_dir_created_or_die

		&get_product_image_file_path
		&product_image_file_exists
		&get_product_raw_image_path
		&get_product_original_image_path
		&get_product_thumbnail_path
		&get_product_selected_image_path
		&get_product_ocr_json_path
		&get_ocr_json_path_for_image_path

		&write_uploaded_filehandle
		&read_image_bytes
		&get_ocr_json_age
		&read_ocr_json_file
		&write_ocr_json_file
		&link_new_image_for_processing
		&move_product_images_by_prefix_to_deleted
		&move_product_images_dir
		&move_owner_images_dir
		&rename_selected_image_files
	);
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use File::Copy qw/move/;
use File::Copy::Recursive qw/dirmove/;
use File::Glob qw/bsd_glob/;
use IO::Compress::Gzip qw/$GzipError/;
use IO::Uncompress::Gunzip qw/$GunzipError/;
use JSON::MaybeXS qw/decode_json encode_json/;
use Log::Any qw($log);

use ProductOpener::Paths qw/%BASE_DIRS ensure_dir_created ensure_dir_created_or_die/;

=head1 FUNCTIONS

=head2 get_products_images_root()

Return the root directory used to store product images.

=cut

sub get_products_images_root () {
	return $BASE_DIRS{PRODUCTS_IMAGES};
}

=head2 get_image_storage_roots()

Return the list of root directories managed for product image storage.

=cut

sub get_image_storage_roots () {
	return ($BASE_DIRS{PRODUCTS_IMAGES});
}

=head2 ensure_image_storage_dirs_created()

Ensure the root product image storage directories exist.
Return true on success, false otherwise.

=cut

sub ensure_image_storage_dirs_created () {
	return ensure_dir_created($BASE_DIRS{PRODUCTS_IMAGES});
}

=head2 ensure_image_storage_dirs_created_or_die()

Ensure the root product image storage directories exist, or die on failure.

=cut

sub ensure_image_storage_dirs_created_or_die () {
	return ensure_dir_created_or_die($BASE_DIRS{PRODUCTS_IMAGES});
}

=head2 get_product_images_dir($product_path)

Return the directory path for a product's image files given its relative C<$product_path>.

=cut

sub get_product_images_dir ($product_path) {
	return "$BASE_DIRS{PRODUCTS_IMAGES}/$product_path";
}

=head2 product_images_dir_exists($product_path)

Return true if the product's image directory exists on disk.

=cut

sub product_images_dir_exists ($product_path) {
	return -e get_product_images_dir($product_path);
}

=head2 ensure_product_images_dir_created_or_die($product_path)

Ensure the product's image directory exists, or die on failure.

=cut

sub ensure_product_images_dir_created_or_die ($product_path) {
	return ensure_dir_created_or_die(get_product_images_dir($product_path));
}

=head2 get_product_image_file_path($product_path, $filename)

Return the file system path for a named file inside a product's image directory.

=cut

sub get_product_image_file_path ($product_path, $filename) {
	return get_product_images_dir($product_path) . "/$filename";
}

=head2 product_image_file_exists($product_path, $filename)

Return true if C<$filename> exists in the product's image directory.

=cut

sub product_image_file_exists ($product_path, $filename) {
	return -e get_product_image_file_path($product_path, $filename);
}

=head2 get_product_raw_image_path($product_path, $imgid)

Return the file system path for a processed raw uploaded JPEG image (C<E<lt>imgidE<gt>.jpg>).

=cut

sub get_product_raw_image_path ($product_path, $imgid) {
	return get_product_image_file_path($product_path, "$imgid.jpg");
}

=head2 get_product_original_image_path($product_path, $imgid, $extension)

Return the file system path for the original unmodified uploaded image (C<E<lt>imgidE<gt>.E<lt>extensionE<gt>.orig>).

=cut

sub get_product_original_image_path ($product_path, $imgid, $extension) {
	return get_product_image_file_path($product_path, "$imgid.$extension.orig");
}

=head2 get_product_thumbnail_path($product_path, $stem, $size)

Return the file system path for a resized thumbnail image (C<E<lt>stemE<gt>.E<lt>sizeE<gt>.jpg>),
where C<$stem> is either an uploaded C<imgid> or a selected image stem such as C<front_en.4>.

=cut

sub get_product_thumbnail_path ($product_path, $stem, $size) {
	return get_product_image_file_path($product_path, "$stem.$size.jpg");
}

=head2 get_product_selected_image_path($product_path, $stem)

Return the file system path for a full-size selected and cropped image (C<E<lt>stemE<gt>.full.jpg>).

=cut

sub get_product_selected_image_path ($product_path, $stem) {
	return get_product_image_file_path($product_path, "$stem.full.jpg");
}

=head2 get_product_ocr_json_path($product_path, $stem)

Return the file system path for a compressed OCR JSON file (C<E<lt>stemE<gt>.json.gz>).

=cut

sub get_product_ocr_json_path ($product_path, $stem) {
	return get_product_image_file_path($product_path, "$stem.json.gz");
}

=head2 get_ocr_json_path_for_image_path($image_path)

Derive the compressed OCR JSON path (C<.json.gz>) corresponding to an existing image file path.

=cut

sub get_ocr_json_path_for_image_path ($image_path) {
	return unless defined $image_path;
	my $json_file = $image_path;
	$json_file =~ s/\.[^.\/]+$//;
	$json_file .= '.json.gz';
	return $json_file;
}

=head2 write_uploaded_filehandle($filehandle, $target_path)

Stream the contents of C<$filehandle> to C<$target_path>.
Return 1 on success, or C<undef> if opening C<$target_path> fails (preserving C<$!>).

=cut

sub write_uploaded_filehandle ($filehandle, $target_path) {
	return unless defined $filehandle && defined $target_path;
	open(my $out, '>:raw', $target_path) or return;
	while (my $chunk = <$filehandle>) {
		print {$out} $chunk;
	}
	close($out) or return;
	return 1;
}

=head2 read_image_bytes($image_path)

Read and return the raw binary contents of an image file, or die if it cannot be read.

=cut

sub read_image_bytes ($image_path) {
	open(my $fh, '<:raw', $image_path) or die "Could not read $image_path: $!\n";
	my $image_data = do {local $/; <$fh>};
	close($fh);
	return $image_data;
}

=head2 get_ocr_json_age($json_file)

Return the age in seconds of an OCR JSON file based on its modification time, or C<undef> if absent.

=cut

sub get_ocr_json_age ($json_file) {
	return unless defined $json_file && -e $json_file;
	my $mtime = (stat($json_file))[9];
	return unless defined $mtime;
	return time() - $mtime;
}

=head2 read_ocr_json_file($json_file)

Read and decode a gzipped OCR JSON file.
Return the decoded Perl data structure, or C<undef> if the file does not exist or cannot be decoded.
Die if the existing file cannot be opened for reading.

=cut

sub read_ocr_json_file ($json_file) {
	return unless defined $json_file && -e $json_file;
	open(my $in, '<:raw', $json_file) or die "Could not read $json_file: $!\n";
	my $response;
	local $@;
	eval {
		my $gzip_handle = IO::Uncompress::Gunzip->new($in)
			or die "Cannot create gzip filehandle: $GunzipError\n";
		my $json_response = do {local $/; <$gzip_handle>};
		$gzip_handle->close;
		close($in);
		$response = decode_json($json_response);
	};
	return $response;
}

=head2 write_ocr_json_file($json_file, $data_ref)

Encode C<$data_ref> as JSON and write it gzipped to C<$json_file>.
Return 1 on success, or C<undef> if opening C<$json_file> fails (preserving C<$!>).

=cut

sub write_ocr_json_file ($json_file, $data_ref) {
	return unless defined $json_file;
	open(my $out, '>:raw', $json_file) or return;
	my $gzip_handle = IO::Compress::Gzip->new($out)
		or die "Cannot create gzip filehandle: $GzipError\n";
	my $encoded_json = encode_json($data_ref);
	$gzip_handle->print($encoded_json);
	$gzip_handle->close or return;
	return 1;
}

=head2 link_new_image_for_processing($image_path, $code, $imgid, $timestamp = time())

Create a symbolic link in C<$BASE_DIRS{CACHE_NEW_IMAGES}> pointing to C<$image_path>
so asynchronous workers (such as OCR) can process the newly uploaded image.

=cut

sub link_new_image_for_processing ($image_path, $code, $imgid, $timestamp = time()) {
	if (!-e $BASE_DIRS{CACHE_NEW_IMAGES}) {
		mkdir($BASE_DIRS{CACHE_NEW_IMAGES}, oct(755));
	}
	my $link_path = "$BASE_DIRS{CACHE_NEW_IMAGES}/$timestamp.$code.$imgid.jpg";
	return symlink($image_path, $link_path);
}

=head2 move_product_images_by_prefix_to_deleted($product_path, $code, $prefix)

Move all image and OCR files matching C<$prefix.*> in a product's image directory
into C<$BASE_DIRS{DELETED_IMAGES}/$code>. Return the number of files moved.

=cut

sub move_product_images_by_prefix_to_deleted ($product_path, $code, $prefix) {
	my $images_glob = get_product_image_file_path($product_path, "$prefix.*");
	my $deleted_images_dir = "$BASE_DIRS{DELETED_IMAGES}/$code";
	ensure_dir_created_or_die($deleted_images_dir);

	$log->debug(
		"moving images to deleted images directory",
		{
			images_glob => $images_glob,
			destination_dir => $deleted_images_dir
		}
	) if $log->is_debug();

	my @files = bsd_glob($images_glob);
	my $moved = 0;
	foreach my $file (@files) {
		if (move($file, $deleted_images_dir)) {
			$moved++;
		}
	}

	return $moved;
}

=head2 move_product_images_dir($old_product_path, $new_product_path)

Move a product's image directory when its barcode path changes.
Return the result of C<dirmove>.

=cut

sub move_product_images_dir ($old_product_path, $new_product_path) {
	return dirmove(get_product_images_dir($old_product_path), get_product_images_dir($new_product_path));
}

=head2 move_owner_images_dir($owner_id, $destination_dir)

Move all image directories for a producers platform owner to C<$destination_dir>.
Return the result of C<dirmove>.

=cut

sub move_owner_images_dir ($owner_id, $destination_dir) {
	return dirmove(get_product_images_dir($owner_id), $destination_dir);
}

=head2 rename_selected_image_files($product_path, $from_imageid, $to_imageid, $rev, $sizes_ref)

Rename selected image files across all requested sizes (including C<full> and resized thumbnails)
when a selected image is reassigned to a different language.

=cut

sub rename_selected_image_files ($product_path, $from_imageid, $to_imageid, $rev, $sizes_ref) {
	foreach my $size (@{$sizes_ref}) {
		my ($from_file, $to_file);
		if ($size eq 'full') {
			$from_file = get_product_selected_image_path($product_path, "$from_imageid.$rev");
			$to_file = get_product_selected_image_path($product_path, "$to_imageid.$rev");
		}
		else {
			$from_file = get_product_thumbnail_path($product_path, "$from_imageid.$rev", $size);
			$to_file = get_product_thumbnail_path($product_path, "$to_imageid.$rev", $size);
		}
		move($from_file, $to_file);
	}
	return;
}

1;
