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
		get_image_type
		get_root_for_image_type
		get_image_path
		get_thumbnail_filename
		get_product_thumbnail_path
		read_ocr_json_file
		write_ocr_json_file
	/;

=head1 DESCRIPTION

C<ProductOpener::ImageStorage> centralizes active file system path computation,
image artifact classification, logical per-type root resolution, and I/O
operations for product images, resized thumbnails, and compressed OCR JSON files.

Callers pass semantic inputs (product reference, product ID, or product code
together with an image name, image ID, or stem) rather than manually computing
product relative paths or concatenating storage roots.

All logical roots currently resolve to C<$BASE_DIRS{PRODUCTS_IMAGES}> to
preserve the existing storage layout while preparing for future storage
hierarchy separation.

=cut

package ProductOpener::ImageStorage;

use ProductOpener::PerlStandards;
use Exporter qw< import >;

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(
		%IMAGE_TYPE_ROOTS

		&get_image_type
		&get_root_for_image_type
		&get_image_storage_roots
		&get_product_subpath

		&ensure_image_storage_dirs_created
		&ensure_image_storage_dirs_created_or_die
		&get_product_images_dir
		&get_product_images_dirs
		&product_images_dir_exists
		&ensure_product_images_dir_created_or_die
		&ensure_product_images_parent_dir_created_or_die

		&get_raw_image_filename
		&get_original_image_filename
		&get_thumbnail_filename
		&get_selected_image_filename
		&get_ocr_json_filename
		&get_image_lock_filename
		&get_background_image_filename

		&get_image_path
		&product_image_file_exists
		&get_product_raw_image_path
		&get_product_original_image_path
		&get_product_thumbnail_path
		&get_product_selected_image_path
		&get_product_ocr_json_path
		&get_product_lock_path
		&get_product_background_image_path
		&get_ocr_json_path_for_image_path
		&get_new_image_processing_link_path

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

use ProductOpener::Config qw/%server_options/;
use ProductOpener::Paths qw/%BASE_DIRS ensure_dir_created_or_die/;

my @IMAGE_TYPE_ORDER = qw(raw original raw_thumbnail selected selected_thumbnail ocr debug lock);

# Logical root resolvers per image artifact type.
# Each entry may be a coderef returning a directory path or a plain path string.
# All entries currently resolve to $BASE_DIRS{PRODUCTS_IMAGES}.
%IMAGE_TYPE_ROOTS = (
	raw => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	original => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	raw_thumbnail => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	selected => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	selected_thumbnail => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	ocr => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	debug => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
	lock => sub {return $BASE_DIRS{PRODUCTS_IMAGES}},
);

# Load ProductOpener::Products lazily to avoid a compile-time circular dependency
# (Products.pm imports from ImageStorage.pm), while delegating to split_code()
# so product code splitting logic cannot drift.
sub _split_product_code ($code) {
	require ProductOpener::Products;
	return ProductOpener::Products::split_code($code);
}

sub _extract_product_code ($product) {
	if (ref($product) eq 'HASH') {
		if (defined $product->{code}) {
			return $product->{code};
		}
		my $id = $product->{id} // $product->{_id};
		return unless defined $id;
		$id =~ s{^.*/}{};
		return $id;
	}
	return unless defined $product;
	my $code = $product;
	$code =~ s{^.*/}{};
	return $code;
}

sub _ensure_subdir_under_root ($root, $subpath = undef) {
	return unless defined $root && -e $root;
	return 1 unless defined $subpath && $subpath ne '';

	my $current = $root;
	foreach my $component (split(m{/}, $subpath)) {
		next if $component eq '';
		$current .= "/$component";
		if (!-e $current) {
			mkdir($current);
		}
	}
	return (-e $current);
}

=head1 FUNCTIONS

=head2 get_image_type($image_name)

Classify an image artifact filename (or path) into its logical storage type:
C<ocr>, C<debug>, C<lock>, C<original>, C<raw_thumbnail>, C<selected_thumbnail>,
C<selected>, C<raw>, or C<unknown>.
Return C<undef> if C<$image_name> is undefined or empty.

=cut

sub get_image_type ($image_name) {
	return unless defined $image_name && $image_name ne '';

	my $name = $image_name;
	$name =~ s{^.*/}{};
	return unless $name ne '';

	return 'ocr' if $name =~ /\.json(?:\.gz)?$/;
	return 'debug' if $name =~ /\.background\.jpg$/;
	return 'lock' if $name =~ /\.lock$/;
	return 'original' if $name =~ /^\d+\.[^.\/]+\.orig$/;
	return 'raw_thumbnail' if $name =~ /^\d+\.(?:100|200|400)\.jpg$/;
	return 'selected_thumbnail' if $name =~ /^[^.\/].*\.(?:100|200|400)\.jpg$/;
	return 'selected' if $name =~ /\.full\.jpg$/;
	return 'raw' if $name =~ /^\d+\.[^.\/]+$/;
	return 'unknown';
}

=head2 get_root_for_image_type($image_type)

Return the configured storage root directory for the given logical C<$image_type>.
Falls back to C<$BASE_DIRS{PRODUCTS_IMAGES}> for unknown or undefined types.

=cut

sub get_root_for_image_type ($image_type) {
	if (defined $image_type && exists $IMAGE_TYPE_ROOTS{$image_type}) {
		my $resolver = $IMAGE_TYPE_ROOTS{$image_type};
		return ref($resolver) eq 'CODE' ? $resolver->() : $resolver;
	}
	return $BASE_DIRS{PRODUCTS_IMAGES};
}

=head2 get_image_storage_roots()

Return the unique list of root directories managed for product image storage.

=cut

sub get_image_storage_roots () {
	my %seen;
	my @roots;
	foreach my $image_type (@IMAGE_TYPE_ORDER) {
		my $root = get_root_for_image_type($image_type);
		next unless defined $root && $root ne '';
		if (!$seen{$root}++) {
			push @roots, $root;
		}
	}
	return @roots;
}

=head2 get_product_subpath($product)

Compute the relative product directory path from a product hashref, product ID, or product code.
Handles both public barcodes and private producers platform C<owner/code> identifiers.

=cut

sub get_product_subpath ($product) {
	if (ref($product) eq 'HASH') {
		my $code = _extract_product_code($product);
		if ($server_options{private_products}) {
			return $product->{owner} . '/' . _split_product_code($code);
		}
		return _split_product_code($code);
	}
	if ($server_options{private_products} && defined $product && $product =~ m{/}) {
		my ($owner, $code) = split(m{/}, $product, 2);
		return "$owner/" . _split_product_code($code);
	}
	return _split_product_code($product);
}

=head2 ensure_image_storage_dirs_created()

Ensure all configured product image storage root directories exist.
Return true on success, false if any root directory is missing.

=cut

sub ensure_image_storage_dirs_created () {
	foreach my $root (get_image_storage_roots()) {
		return unless _ensure_subdir_under_root($root);
	}
	return 1;
}

=head2 ensure_image_storage_dirs_created_or_die()

Ensure all configured product image storage root directories exist, or die on failure.

=cut

sub ensure_image_storage_dirs_created_or_die () {
	foreach my $root (get_image_storage_roots()) {
		if (!_ensure_subdir_under_root($root)) {
			die("Could not create target directory $root : $!\n");
		}
	}
	return 1;
}

=head2 get_product_images_dir($product, $image_type = 'raw')

Return the directory path for a product's image files under the root for C<$image_type>.

=cut

sub get_product_images_dir ($product, $image_type = 'raw') {
	my $root = get_root_for_image_type($image_type);
	my $subpath = get_product_subpath($product);
	return "$root/$subpath";
}

=head2 get_product_images_dirs($product)

Return the unique list of product image directories across all active storage roots.

=cut

sub get_product_images_dirs ($product) {
	my $subpath = get_product_subpath($product);
	return map {"$_/$subpath"} get_image_storage_roots();
}

=head2 product_images_dir_exists($product)

Return true if the product's image directory exists under any configured storage root.

=cut

sub product_images_dir_exists ($product) {
	foreach my $dir (get_product_images_dirs($product)) {
		return 1 if -e $dir;
	}
	return;
}

=head2 ensure_product_images_dir_created_or_die($product, $image_type = undef)

Ensure the product's image directory exists for C<$image_type> (or for all configured
storage roots when C<$image_type> is omitted), or die on failure.

=cut

sub ensure_product_images_dir_created_or_die ($product, $image_type = undef) {
	my $subpath = get_product_subpath($product);
	my @roots = defined $image_type ? (get_root_for_image_type($image_type)) : get_image_storage_roots();
	foreach my $root (@roots) {
		if (!_ensure_subdir_under_root($root, $subpath)) {
			die("Could not create target directory $root/$subpath : $!\n");
		}
	}
	return 1;
}

=head2 ensure_product_images_parent_dir_created_or_die($product)

Ensure the parent directory of the product's image directory exists across all configured
storage roots (used before moving a product directory on barcode change), or die on failure.

=cut

sub ensure_product_images_parent_dir_created_or_die ($product) {
	my $prefix_path = get_product_subpath($product);
	$prefix_path =~ s{/[^/]+$}{};
	foreach my $root (get_image_storage_roots()) {
		if (!_ensure_subdir_under_root($root, $prefix_path)) {
			die("Could not create target directory $root/$prefix_path : $!\n");
		}
	}
	return 1;
}

=head2 get_raw_image_filename($imgid, $extension = 'jpg')

Return the filename for a raw uploaded image (default C<E<lt>imgidE<gt>.jpg>).

=cut

sub get_raw_image_filename ($imgid, $extension = 'jpg') {
	return "$imgid.$extension";
}

=head2 get_original_image_filename($imgid, $extension)

Return the filename for an unmodified original upload (C<E<lt>imgidE<gt>.E<lt>extensionE<gt>.orig>).

=cut

sub get_original_image_filename ($imgid, $extension) {
	return "$imgid.$extension.orig";
}

=head2 get_thumbnail_filename($stem, $size)

Return the filename for a resized thumbnail (C<E<lt>stemE<gt>.E<lt>sizeE<gt>.jpg>),
where C<$stem> is either an uploaded C<imgid> or a selected image stem such as C<front_en.4>.

=cut

sub get_thumbnail_filename ($stem, $size) {
	return "$stem.$size.jpg";
}

=head2 get_selected_image_filename($stem, $size = 'full')

Return the filename for a selected image (default C<E<lt>stemE<gt>.full.jpg>, or
C<E<lt>stemE<gt>.E<lt>sizeE<gt>.jpg> when a thumbnail size is passed).

=cut

sub get_selected_image_filename ($stem, $size = 'full') {
	return "$stem.$size.jpg";
}

=head2 get_ocr_json_filename($stem, $compressed = 1)

Return the filename for an OCR JSON artifact (C<E<lt>stemE<gt>.json.gz> by default,
or C<E<lt>stemE<gt>.json> when C<$compressed> is false).

=cut

sub get_ocr_json_filename ($stem, $compressed = 1) {
	return $compressed ? "$stem.json.gz" : "$stem.json";
}

=head2 get_image_lock_filename($imgid)

Return the filename for an image upload lock directory (C<E<lt>imgidE<gt>.lock>).

=cut

sub get_image_lock_filename ($imgid) {
	return "$imgid.lock";
}

=head2 get_background_image_filename($imgid, $size)

Return the filename for a white-magic background debug image
(C<E<lt>imgidE<gt>.E<lt>sizeE<gt>.background.jpg>).

=cut

sub get_background_image_filename ($imgid, $size) {
	return "$imgid.$size.background.jpg";
}

=head2 get_image_path($product, $image_name)

Compute the full file system path for C<$image_name> belonging to C<$product>,
deducing the logical image type from C<$image_name> and selecting the corresponding root.

=cut

sub get_image_path ($product, $image_name) {
	my $image_type = get_image_type($image_name);
	my $root = get_root_for_image_type($image_type);
	my $subpath = get_product_subpath($product);
	return "$root/$subpath/$image_name";
}

=head2 product_image_file_exists($product, $image_name)

Return true if C<$image_name> exists on disk for C<$product>.

=cut

sub product_image_file_exists ($product, $image_name) {
	return -e get_image_path($product, $image_name);
}

=head2 get_product_raw_image_path($product, $imgid, $extension = 'jpg')

Return the file system path for a raw uploaded image (default C<E<lt>imgidE<gt>.jpg>).

=cut

sub get_product_raw_image_path ($product, $imgid, $extension = 'jpg') {
	return get_image_path($product, get_raw_image_filename($imgid, $extension));
}

=head2 get_product_original_image_path($product, $imgid, $extension)

Return the file system path for the original unmodified uploaded image.

=cut

sub get_product_original_image_path ($product, $imgid, $extension) {
	return get_image_path($product, get_original_image_filename($imgid, $extension));
}

=head2 get_product_thumbnail_path($product, $stem, $size)

Return the file system path for a resized thumbnail image.

=cut

sub get_product_thumbnail_path ($product, $stem, $size) {
	return get_image_path($product, get_thumbnail_filename($stem, $size));
}

=head2 get_product_selected_image_path($product, $stem)

Return the file system path for a full-size selected and cropped image.

=cut

sub get_product_selected_image_path ($product, $stem) {
	return get_image_path($product, get_selected_image_filename($stem, 'full'));
}

=head2 get_product_ocr_json_path($product, $stem, $compressed = 1)

Return the file system path for an OCR JSON artifact (compressed C<.json.gz> by default).

=cut

sub get_product_ocr_json_path ($product, $stem, $compressed = 1) {
	return get_image_path($product, get_ocr_json_filename($stem, $compressed));
}

=head2 get_product_lock_path($product, $imgid)

Return the file system path for an image upload lock directory.

=cut

sub get_product_lock_path ($product, $imgid) {
	return get_image_path($product, get_image_lock_filename($imgid));
}

=head2 get_product_background_image_path($product, $imgid, $size)

Return the file system path for a white-magic background debug image.

=cut

sub get_product_background_image_path ($product, $imgid, $size) {
	return get_image_path($product, get_background_image_filename($imgid, $size));
}

=head2 get_ocr_json_path_for_image_path($image_path)

Derive the compressed OCR JSON path (C<.json.gz>) corresponding to an existing image path.
If C<$image_path> resides under a configured image storage root, the path is mapped onto
the configured C<ocr> storage root.

=cut

sub get_ocr_json_path_for_image_path ($image_path) {
	return unless defined $image_path;

	my $json_file = $image_path;
	my $ocr_root = get_root_for_image_type('ocr');
	my @roots = sort {length($b) <=> length($a)} get_image_storage_roots();
	foreach my $root (@roots) {
		my $prefix = "$root/";
		if (index($json_file, $prefix) == 0) {
			substr($json_file, 0, length($root), $ocr_root);
			last;
		}
	}

	$json_file =~ s/\.[^.\/]+$//;
	$json_file .= '.json.gz';
	return $json_file;
}

=head2 get_new_image_processing_link_path($code, $imgid, $timestamp = time())

Return the symbolic link path in C<$BASE_DIRS{CACHE_NEW_IMAGES}> used to queue
a newly uploaded image for asynchronous processing (such as OCR).

=cut

sub get_new_image_processing_link_path ($code, $imgid, $timestamp = time()) {
	return "$BASE_DIRS{CACHE_NEW_IMAGES}/$timestamp.$code.$imgid.jpg";
}

=head2 write_uploaded_filehandle($filehandle, $target_path)

Stream the contents of C<$filehandle> to C<$target_path>.
Return 1 on success, or C<undef> if opening or closing C<$target_path> fails (preserving C<$!>).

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
Return 1 on success, or C<undef> if opening or closing C<$json_file> fails (preserving C<$!>).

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

=head2 link_new_image_for_processing($product, $imgid, $timestamp = time())

Create a symbolic link in C<$BASE_DIRS{CACHE_NEW_IMAGES}> pointing to the product's
raw image so asynchronous workers (such as OCR) can process the newly uploaded image.

=cut

sub link_new_image_for_processing ($product, $imgid, $timestamp = time()) {
	if (!-e $BASE_DIRS{CACHE_NEW_IMAGES}) {
		mkdir($BASE_DIRS{CACHE_NEW_IMAGES}, oct(755));
	}
	my $code = _extract_product_code($product);
	my $image_path = get_product_raw_image_path($product, $imgid);
	my $link_path = get_new_image_processing_link_path($code, $imgid, $timestamp);
	return symlink($image_path, $link_path);
}

=head2 move_product_images_by_prefix_to_deleted($product, $prefix)

Move all image and OCR files matching C<$prefix.*> across all active storage roots
for C<$product> into C<$BASE_DIRS{DELETED_IMAGES}/E<lt>codeE<gt>>.
Return the number of files moved.

=cut

sub move_product_images_by_prefix_to_deleted ($product, $prefix) {
	my $code = _extract_product_code($product);
	my $deleted_images_dir = "$BASE_DIRS{DELETED_IMAGES}/$code";
	ensure_dir_created_or_die($deleted_images_dir);

	my $moved = 0;
	foreach my $dir (get_product_images_dirs($product)) {
		my $images_glob = "$dir/$prefix.*";
		$log->debug(
			"moving images to deleted images directory",
			{
				images_glob => $images_glob,
				destination_dir => $deleted_images_dir
			}
		) if $log->is_debug();

		my @files = bsd_glob($images_glob);
		foreach my $file (@files) {
			if (move($file, $deleted_images_dir)) {
				$moved++;
			}
		}
	}

	return $moved;
}

=head2 move_product_images_dir($old_product, $new_product)

Move a product's image directories across all active storage roots when its barcode changes.
Return true if at least one source directory existed and all moves succeeded, false otherwise.

=cut

sub move_product_images_dir ($old_product, $new_product) {
	my $old_subpath = get_product_subpath($old_product);
	my $new_subpath = get_product_subpath($new_product);

	my $found_any = 0;
	my $all_ok = 1;
	foreach my $root (get_image_storage_roots()) {
		my $src = "$root/$old_subpath";
		my $dst = "$root/$new_subpath";
		next unless -e $src;
		$found_any = 1;
		if (!dirmove($src, $dst)) {
			$all_ok = 0;
		}
	}

	return ($found_any && $all_ok) ? 1 : 0;
}

=head2 move_owner_images_dir($owner_id, $destination_dir)

Move all image directories for a producers platform owner across all active storage roots
into C<$destination_dir>.
When multiple distinct storage roots are configured, each root is moved into a separate
per-type directory under C<$destination_dir> (for example C<$destination_dir/raw> and
C<$destination_dir/selected_thumbnail>) so separated roots do not collide.
Return true if at least one source directory existed and all moves succeeded, false otherwise.

=cut

sub move_owner_images_dir ($owner_id, $destination_dir) {
	my %seen;
	my @root_entries;
	foreach my $image_type (@IMAGE_TYPE_ORDER) {
		my $root = get_root_for_image_type($image_type);
		next unless defined $root && $root ne '';
		if (!$seen{$root}++) {
			push @root_entries, [$image_type, $root];
		}
	}

	my $multi_root = scalar(@root_entries) > 1;
	my $found_any = 0;
	my $all_ok = 1;
	foreach my $entry (@root_entries) {
		my ($image_type, $root) = @{$entry};
		my $src = "$root/$owner_id";
		next unless -e $src;
		$found_any = 1;
		my $dst = $multi_root ? "$destination_dir/$image_type" : $destination_dir;
		if (!dirmove($src, $dst)) {
			$all_ok = 0;
		}
	}

	return ($found_any && $all_ok) ? 1 : 0;
}

=head2 rename_selected_image_files($product, $from_imageid, $to_imageid, $rev, $sizes_ref)

Rename selected image files across all requested sizes (including C<full> and resized thumbnails)
when a selected image is reassigned to a different language.
Return true if all existing source files were renamed cleanly, false if any move failed.

=cut

sub rename_selected_image_files ($product, $from_imageid, $to_imageid, $rev, $sizes_ref) {
	my $all_ok = 1;
	foreach my $size (@{$sizes_ref}) {
		my $from_file = get_image_path($product, get_selected_image_filename("$from_imageid.$rev", $size));
		my $to_file = get_image_path($product, get_selected_image_filename("$to_imageid.$rev", $size));
		next unless -e $from_file;
		if (!move($from_file, $to_file)) {
			$log->warn("could not rename selected image file", {from => $from_file, to => $to_file, error => $!})
				if $log->is_warn();
			$all_ok = 0;
		}
	}
	return $all_ok;
}

1;
