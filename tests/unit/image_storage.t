#!/usr/bin/perl -w

# Unit tests for ProductOpener::ImageStorage filesystem abstraction.

use ProductOpener::PerlStandards;

use Test2::V0;
use File::Temp;
use IO::Compress::Gzip qw/gzip/;
use IO::Uncompress::Gunzip qw/gunzip/;
use JSON::MaybeXS qw/decode_json/;

use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::ImageStorage qw/:all/;

my $tmp_root = File::Temp->newdir();
my $images_root = "$tmp_root/images/products";
my $deleted_root = "$tmp_root/deleted.images";
my $new_images_root = "$tmp_root/new_images";

mkdir("$tmp_root/images", oct(755)) or die "Could not create temp images parent: $!\n";
mkdir($images_root, oct(755)) or die "Could not create temp images root: $!\n";
mkdir($deleted_root, oct(755)) or die "Could not create temp deleted root: $!\n";

local $BASE_DIRS{PRODUCTS_IMAGES} = $images_root;
local $BASE_DIRS{DELETED_IMAGES} = $deleted_root;
local $BASE_DIRS{CACHE_NEW_IMAGES} = $new_images_root;

my $product_path = '300/000/000/0001';

subtest 'storage roots and directory helpers' => sub {
	is(get_products_images_root(), $images_root, 'get_products_images_root returns PRODUCTS_IMAGES');
	is([get_image_storage_roots()], [$images_root], 'get_image_storage_roots returns configured root list');
	ok(ensure_image_storage_dirs_created(), 'ensure_image_storage_dirs_created succeeds for existing root');
	ok(ensure_image_storage_dirs_created_or_die(), 'ensure_image_storage_dirs_created_or_die succeeds');

	is(
		get_product_images_dir($product_path),
		"$images_root/$product_path",
		'get_product_images_dir joins root and product path'
	);
	ok(!product_images_dir_exists($product_path), 'product_images_dir_exists is false before creation');

	ok(
		ensure_product_images_dir_created_or_die($product_path),
		'ensure_product_images_dir_created_or_die creates nested product directory'
	);
	ok(product_images_dir_exists($product_path), 'product_images_dir_exists is true after creation');
	ok(-d "$images_root/$product_path", 'nested product directory exists on disk');

	{
		local $BASE_DIRS{PRODUCTS_IMAGES} = "$tmp_root/missing-images-root";
		ok(!ensure_image_storage_dirs_created(), 'ensure_image_storage_dirs_created returns false for missing root');
		like(
			dies {ensure_image_storage_dirs_created_or_die()},
			qr/Could not create target directory/,
			'ensure_image_storage_dirs_created_or_die dies when root is missing'
		);
	}
};

subtest 'artifact path resolution and file existence' => sub {
	is(
		get_product_image_file_path($product_path, '1.lock'),
		"$images_root/$product_path/1.lock",
		'get_product_image_file_path builds generic artifact path'
	);
	is(
		get_product_raw_image_path($product_path, 1),
		"$images_root/$product_path/1.jpg",
		'get_product_raw_image_path builds raw jpeg path'
	);
	is(
		get_product_original_image_path($product_path, 1, 'png'),
		"$images_root/$product_path/1.png.orig",
		'get_product_original_image_path builds original upload path'
	);
	is(
		get_product_thumbnail_path($product_path, 1, 400),
		"$images_root/$product_path/1.400.jpg",
		'get_product_thumbnail_path builds raw thumbnail path'
	);
	is(
		get_product_thumbnail_path($product_path, 'front_en.4', 200),
		"$images_root/$product_path/front_en.4.200.jpg",
		'get_product_thumbnail_path builds selected thumbnail path'
	);
	is(
		get_product_selected_image_path($product_path, 'front_en.4'),
		"$images_root/$product_path/front_en.4.full.jpg",
		'get_product_selected_image_path builds selected full image path'
	);
	is(
		get_product_ocr_json_path($product_path, 'ingredients_fr.7'),
		"$images_root/$product_path/ingredients_fr.7.json.gz",
		'get_product_ocr_json_path builds OCR json.gz path'
	);
	is(
		get_ocr_json_path_for_image_path("$images_root/$product_path/1.jpg"),
		"$images_root/$product_path/1.json.gz",
		'get_ocr_json_path_for_image_path replaces image extension with .json.gz'
	);
	is(
		get_ocr_json_path_for_image_path("$tmp_root/dir.with.dots/noext"),
		"$tmp_root/dir.with.dots/noext.json.gz",
		'get_ocr_json_path_for_image_path does not strip dots from parent directories'
	);
	is(
		get_ocr_json_path_for_image_path(undef),
		undef,
		'get_ocr_json_path_for_image_path returns undef for undef input'
	);

	ok(!product_image_file_exists($product_path, '1.jpg'), 'product_image_file_exists is false for missing file');

	my $lock_path = get_product_image_file_path($product_path, '1.lock');
	ok(mkdir($lock_path, oct(755)), 'lock directory can be created at resolved path');
	ok(product_image_file_exists($product_path, '1.lock'), 'lock directory detected via product_image_file_exists');
	ok(rmdir($lock_path), 'lock directory removed cleanly');
	ok(!product_image_file_exists($product_path, '1.lock'), 'lock directory absent after removal');
};

subtest 'upload streaming and binary image reads' => sub {
	my $payload = "\xFF\xD8\xFF\xE0binary-image-data\x00\x01\x02\nline2";
	my $orig_path = get_product_original_image_path($product_path, 1, 'jpg');

	open(my $in_fh, '<:raw', \$payload) or die "Could not open scalar filehandle: $!\n";
	ok(write_uploaded_filehandle($in_fh, $orig_path), 'write_uploaded_filehandle writes uploaded bytes');
	close($in_fh);

	ok(product_image_file_exists($product_path, '1.jpg.orig'), 'written file exists via product_image_file_exists');
	is(read_image_bytes($orig_path), $payload, 'read_image_bytes returns exact binary content');

	my $missing_path = "$tmp_root/no-such-dir/fail.jpg";
	open(my $in_fh2, '<:raw', \$payload) or die "Could not open scalar filehandle: $!\n";
	ok(!write_uploaded_filehandle($in_fh2, $missing_path), 'write_uploaded_filehandle returns falsy on bad path');
	ok($!, 'write_uploaded_filehandle preserves $! on failure');
	close($in_fh2);

	ok(!write_uploaded_filehandle(undef, $orig_path), 'write_uploaded_filehandle returns falsy for undef filehandle');
	ok(!write_uploaded_filehandle($in_fh2, undef), 'write_uploaded_filehandle returns falsy for undef path');

	like(
		dies {read_image_bytes($missing_path)},
		qr/Could not read \Q$missing_path\E:/,
		'read_image_bytes dies when file does not exist'
	);
};

subtest 'OCR JSON gzipped read, write, and age checks' => sub {
	my $ocr_path = get_product_ocr_json_path($product_path, '1');
	is(get_ocr_json_age($ocr_path), undef, 'get_ocr_json_age returns undef for missing file');
	is(get_ocr_json_age(undef), undef, 'get_ocr_json_age returns undef for undef path');
	is(read_ocr_json_file($ocr_path), undef, 'read_ocr_json_file returns undef for missing file');
	is(read_ocr_json_file(undef), undef, 'read_ocr_json_file returns undef for undef path');

	my $sample_ocr = {
		created_at => 1700000000,
		responses => [{fullTextAnnotation => {text => 'Ingredients: water'}}],
	};
	ok(write_ocr_json_file($ocr_path, $sample_ocr), 'write_ocr_json_file writes gzipped JSON');
	ok(-e $ocr_path, 'OCR .json.gz file exists on disk');

	my $raw_uncompressed;
	ok(gunzip($ocr_path => \$raw_uncompressed), 'written OCR file is valid gzip');
	is(decode_json($raw_uncompressed), $sample_ocr, 'gzipped payload decodes to expected JSON');

	my $age = get_ocr_json_age($ocr_path);
	ok(defined $age && $age >= 0 && $age < 60, 'get_ocr_json_age returns recent age in seconds');
	is(read_ocr_json_file($ocr_path), $sample_ocr, 'read_ocr_json_file returns decoded structure');

	my $corrupt_path = get_product_ocr_json_path($product_path, 'corrupt');
	open(my $fh, '>:raw', $corrupt_path) or die "Could not write corrupt fixture: $!\n";
	print {$fh} 'not-valid-gzip-or-json';
	close($fh);
	$@ = '';
	is(read_ocr_json_file($corrupt_path), undef, 'read_ocr_json_file returns undef for invalid gzip without dying');
	is($@, '', 'read_ocr_json_file does not leak $@ on gzip corruption');

	my $bad_json_gz_path = get_product_ocr_json_path($product_path, 'bad_json');
	my $invalid_json = '{not valid json';
	ok(gzip(\$invalid_json => $bad_json_gz_path), 'created valid gzip containing invalid JSON');
	$@ = '';
	is(read_ocr_json_file($bad_json_gz_path), undef, 'read_ocr_json_file returns undef for invalid JSON inside gzip');
	is($@, '', 'read_ocr_json_file does not leak $@ on JSON decode failure');

	if ($> != 0) {
		my $unreadable_path = get_product_ocr_json_path($product_path, 'unreadable');
		ok(write_ocr_json_file($unreadable_path, $sample_ocr), 'created OCR file for permission test');
		chmod(oct(0), $unreadable_path) or die "Could not chmod $unreadable_path: $!\n";
		like(
			dies {read_ocr_json_file($unreadable_path)},
			qr/Could not read \Q$unreadable_path\E:/,
			'read_ocr_json_file dies when existing OCR file is unreadable'
		);
		chmod(oct(600), $unreadable_path);
	}

	my $bad_ocr_path = "$tmp_root/no-such-dir/not-writable.json.gz";
	ok(!write_ocr_json_file($bad_ocr_path, $sample_ocr), 'write_ocr_json_file returns falsy on unwritable path');
	ok($!, 'write_ocr_json_file preserves $! on failure');
	ok(!write_ocr_json_file(undef, $sample_ocr), 'write_ocr_json_file returns falsy for undef path');
};

subtest 'new image symlink creation for asynchronous processing' => sub {
	my $raw_path = get_product_raw_image_path($product_path, 1);
	open(my $fh, '>:raw', $raw_path) or die "Could not create raw image fixture: $!\n";
	print {$fh} 'jpeg-bytes';
	close($fh);

	ok(!-d $new_images_root, 'CACHE_NEW_IMAGES does not exist yet');
	ok(
		link_new_image_for_processing($raw_path, '3000000000001', 1, 1700000123),
		'link_new_image_for_processing creates symlink'
	);
	my $expected_link = "$new_images_root/1700000123.3000000000001.1.jpg";
	ok(-l $expected_link, 'symlink exists with expected filename');
	is(readlink($expected_link), $raw_path, 'symlink targets the raw image path');

	ok(
		link_new_image_for_processing($raw_path, '3000000000001', 2),
		'link_new_image_for_processing succeeds when CACHE_NEW_IMAGES exists and timestamp defaults'
	);
	my @default_links = glob("$new_images_root/*.3000000000001.2.jpg");
	is(scalar @default_links, 1, 'default timestamp symlink created in CACHE_NEW_IMAGES');
	is(readlink($default_links[0]), $raw_path, 'default timestamp symlink targets raw image path');
};

subtest 'prefix-based deletion moves matching files to DELETED_IMAGES' => sub {
	my $del_path = '300/000/000/0002';
	ensure_product_images_dir_created_or_die($del_path);

	my @to_create = ('1.jpg', '1.jpg.orig', '1.100.jpg', '1.400.jpg', '1.json.gz', '2.jpg', '10.jpg');
	foreach my $name (@to_create) {
		my $p = get_product_image_file_path($del_path, $name);
		open(my $fh, '>:raw', $p) or die "Could not create $p: $!\n";
		print {$fh} $name;
		close($fh);
	}

	my $moved = move_product_images_by_prefix_to_deleted($del_path, '3000000000002', '1');
	is($moved, 5, 'moved exactly the 5 files matching prefix 1.*');

	foreach my $name ('1.jpg', '1.jpg.orig', '1.100.jpg', '1.400.jpg', '1.json.gz') {
		ok(!product_image_file_exists($del_path, $name), "$name removed from product image directory");
		ok(-e "$deleted_root/3000000000002/$name", "$name moved to DELETED_IMAGES");
	}
	ok(product_image_file_exists($del_path, '2.jpg'), 'unrelated image 2.jpg preserved');
	ok(product_image_file_exists($del_path, '10.jpg'), 'image 10.jpg not matched by prefix 1.*');

	is(
		move_product_images_by_prefix_to_deleted($del_path, '3000000000002', '99'),
		0,
		'deleting non-matching prefix moves 0 files cleanly'
	);

	if ($> != 0) {
		my $ro_code = '3000000000009';
		my $ro_dest = "$deleted_root/$ro_code";
		mkdir($ro_dest, oct(500)) or die "Could not create read-only deleted dir: $!\n";
		is(
			move_product_images_by_prefix_to_deleted($del_path, $ro_code, '2'),
			0,
			'returns 0 moved when destination directory is read-only'
		);
		ok(product_image_file_exists($del_path, '2.jpg'), 'source file remains intact when move fails');
		chmod(oct(700), $ro_dest);
	}
};

subtest 'product and owner directory moves' => sub {
	my $old_path = '300/000/000/0003';
	my $new_prefix = '300/000/000';
	my $new_path = '300/000/000/0004';
	ensure_product_images_dir_created_or_die($old_path);
	ensure_product_images_dir_created_or_die($new_prefix);

	my $file = get_product_raw_image_path($old_path, 1);
	open(my $fh, '>:raw', $file) or die "Could not create $file: $!\n";
	print {$fh} 'moved-image';
	close($fh);

	ok(move_product_images_dir($old_path, $new_path), 'move_product_images_dir succeeds');
	ok(!product_images_dir_exists($old_path), 'old product image directory no longer exists');
	ok(product_image_file_exists($new_path, '1.jpg'), 'image exists under new barcode path');
	ok(
		!move_product_images_dir('300/000/000/9999', '300/000/000/9998'),
		'move_product_images_dir returns falsy when source directory is missing'
	);

	my $owner_id = 'org-test';
	ensure_product_images_dir_created_or_die("$owner_id/001");
	my $owner_file = get_product_raw_image_path("$owner_id/001", 1);
	open(my $ofh, '>:raw', $owner_file) or die "Could not create $owner_file: $!\n";
	print {$ofh} 'owner-image';
	close($ofh);

	my $deleted_owner_dest = "$tmp_root/deleted_owner_images";
	ok(move_owner_images_dir($owner_id, $deleted_owner_dest), 'move_owner_images_dir succeeds');
	ok(!product_images_dir_exists($owner_id), 'owner image directory moved out of storage');
	ok(-e "$deleted_owner_dest/001/1.jpg", 'owner image preserved at destination');
};

subtest 'renaming selected image files across sizes' => sub {
	my $ren_path = '300/000/000/0005';
	ensure_product_images_dir_created_or_die($ren_path);

	my @sizes = (100, 200, 400, 'full');
	foreach my $size (@sizes) {
		my $p = ($size eq 'full')
			? get_product_selected_image_path($ren_path, 'front_fr.5')
			: get_product_thumbnail_path($ren_path, 'front_fr.5', $size);
		open(my $fh, '>:raw', $p) or die "Could not create $p: $!\n";
		print {$fh} "size-$size";
		close($fh);
	}

	rename_selected_image_files($ren_path, 'front_fr', 'front_en', 5, \@sizes);

	foreach my $size (@sizes) {
		ok(!product_image_file_exists($ren_path, "front_fr.5.$size.jpg"), "old front_fr.5.$size.jpg moved away");
		ok(product_image_file_exists($ren_path, "front_en.5.$size.jpg"), "new front_en.5.$size.jpg created");
	}

	# Verify replace/collision overwrite and partial missing sizes
	my $collision_src = get_product_thumbnail_path($ren_path, 'front_de.5', 100);
	open(my $cfh, '>:raw', $collision_src) or die "Could not create $collision_src: $!\n";
	print {$cfh} 'new-german-thumb';
	close($cfh);

	rename_selected_image_files($ren_path, 'front_de', 'front_en', 5, \@sizes);

	ok(!product_image_file_exists($ren_path, 'front_de.5.100.jpg'), 'colliding source thumbnail moved away');
	is(
		read_image_bytes(get_product_thumbnail_path($ren_path, 'front_en.5', 100)),
		'new-german-thumb',
		'colliding target thumbnail overwritten in replace mode'
	);
	is(
		read_image_bytes(get_product_selected_image_path($ren_path, 'front_en.5')),
		'size-full',
		'existing target for missing source size remains intact on partial rename'
	);
};

done_testing();
