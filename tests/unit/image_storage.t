#!/usr/bin/perl -w

# Unit tests for ProductOpener::ImageStorage file system abstraction.

use ProductOpener::PerlStandards;

use Test2::V0;
use File::Temp;
use IO::Compress::Gzip qw/gzip/;
use IO::Uncompress::Gunzip qw/gunzip/;
use JSON::MaybeXS qw/decode_json/;

use ProductOpener::Config qw/%server_options/;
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
local $server_options{private_products} = 0;

my $code = '3000000000001';
my $product_ref = {code => $code, id => $code};
my $expected_subpath = '300/000/000/0001';
my $expected_dir = "$images_root/$expected_subpath";

subtest 'image artifact type classification' => sub {
	is(get_image_type('1.jpg'), 'raw', 'numeric jpg classified as raw');
	is(get_image_type('42.jpg'), 'raw', 'multi-digit jpg classified as raw');
	is(get_image_type('1.png'), 'raw', 'legacy numeric non-jpg classified as raw');
	is(get_image_type('/some/path/3.jpg'), 'raw', 'full path strips directory before classification');

	is(get_image_type('1.jpg.orig'), 'original', 'numeric jpg.orig classified as original');
	is(get_image_type('2.png.orig'), 'original', 'numeric png.orig classified as original');

	is(get_image_type('1.100.jpg'), 'raw_thumbnail', 'raw 100 thumbnail classified as raw_thumbnail');
	is(get_image_type('1.400.jpg'), 'raw_thumbnail', 'raw 400 thumbnail classified as raw_thumbnail');
	is(get_image_type('front_en.4.100.jpg'), 'selected_thumbnail', 'selected 100 thumbnail classified');
	is(get_image_type('front_en.4.200.jpg'), 'selected_thumbnail', 'selected 200 thumbnail classified');
	is(get_image_type('nutrition_fr.12.400.jpg'), 'selected_thumbnail', 'selected 400 thumbnail classified');

	is(get_image_type('front_en.4.full.jpg'), 'selected', 'selected full image classified as selected');
	is(get_image_type('ingredients_fr.21.full.jpg'), 'selected', 'ingredients full image classified as selected');

	is(get_image_type('1.json'), 'ocr', 'uncompressed raw OCR JSON classified as ocr');
	is(get_image_type('1.json.gz'), 'ocr', 'compressed raw OCR JSON classified as ocr');
	is(get_image_type('ingredients_fr.7.json.gz'), 'ocr', 'selected OCR json.gz classified as ocr');
	is(get_image_type('front_en.4.full.json'), 'ocr', 'legacy selected full.json classified as ocr');

	is(get_image_type('1.400.background.jpg'), 'debug', 'background debug image not misclassified as thumbnail');
	is(get_image_type('1.lock'), 'lock', 'upload lock directory classified as lock');

	is(get_image_type('foo.txt'), 'unknown', 'unrecognized filename classified as unknown');
	is(get_image_type('.100.jpg'), 'unknown', 'leading-dot thumbnail without stem classified as unknown');
	is(get_image_type('front_en.4.999.jpg'), 'unknown', 'unsupported size classified as unknown');
	is(get_image_type(''), undef, 'empty string returns undef');
	is(get_image_type(undef), undef, 'undef returns undef');
	is(get_image_type('/dir/only/'), undef, 'trailing slash with empty basename returns undef');
};

subtest 'default per-type root resolution and product subpath mapping' => sub {
	foreach my $type (qw(raw original raw_thumbnail selected selected_thumbnail ocr debug lock)) {
		is(get_root_for_image_type($type), $images_root, "$type defaults to PRODUCTS_IMAGES");
	}
	is(get_root_for_image_type('unknown'), $images_root, 'unknown type falls back to PRODUCTS_IMAGES');
	is(get_root_for_image_type(undef), $images_root, 'undef type falls back to PRODUCTS_IMAGES');
	is([get_image_storage_roots()], [$images_root], 'get_image_storage_roots deduplicates identical roots');

	is(get_product_subpath($code), $expected_subpath, '13-digit code splits into 4 segments');
	is(get_product_subpath($product_ref), $expected_subpath, 'product hashref resolves to expected subpath');
	is(get_product_subpath({id => $code}), $expected_subpath, 'hashref with id only resolves to subpath');
	is(get_product_subpath('26153689'), '000/002/615/3689', '8-digit barcode padded to 13 digits');
	is(get_product_subpath('00001234'), '000/000/000/1234', 'leading zeros stripped then padded');
	is(get_product_subpath('123'), 'invalid', 'too-short barcode resolves to invalid');
	is(get_product_subpath(undef), 'invalid', 'undef barcode resolves to invalid');

	{
		local $server_options{private_products} = 1;
		my $pro_ref = {owner => 'org-test', code => $code};
		is(get_product_subpath($pro_ref), "org-test/$expected_subpath", 'private product ref prefixes owner');
		is(get_product_subpath("org-test/$code"), "org-test/$expected_subpath", 'private product ID prefixes owner');
	}
};

subtest 'filename and thumbnail helpers' => sub {
	is(get_raw_image_filename(1), '1.jpg', 'default raw filename');
	is(get_raw_image_filename(1, 'png'), '1.png', 'custom extension raw filename');
	is(get_original_image_filename(1, 'png'), '1.png.orig', 'original upload filename');
	is(get_thumbnail_filename(1, 100), '1.100.jpg', 'raw 100 thumbnail filename');
	is(get_thumbnail_filename(1, 400), '1.400.jpg', 'raw 400 thumbnail filename');
	is(get_thumbnail_filename('front_en.4', 100), 'front_en.4.100.jpg', 'selected 100 thumbnail filename');
	is(get_thumbnail_filename('front_en.4', 200), 'front_en.4.200.jpg', 'selected 200 thumbnail filename');
	is(get_thumbnail_filename('front_en.4', 400), 'front_en.4.400.jpg', 'selected 400 thumbnail filename');
	is(get_selected_image_filename('front_en.4'), 'front_en.4.full.jpg', 'default selected full filename');
	is(get_selected_image_filename('front_en.4', 200), 'front_en.4.200.jpg', 'selected resized filename');
	is(get_ocr_json_filename('ingredients_fr.7'), 'ingredients_fr.7.json.gz', 'compressed OCR filename');
	is(get_ocr_json_filename('front_en.4.full', 0), 'front_en.4.full.json', 'uncompressed OCR filename');
	is(get_image_lock_filename(1), '1.lock', 'upload lock filename');
	is(get_background_image_filename(1, 400), '1.400.background.jpg', 'background debug filename');
};

subtest 'storage directory helpers and regression paths' => sub {
	ok(ensure_image_storage_dirs_created(), 'ensure_image_storage_dirs_created succeeds for existing root');
	ok(ensure_image_storage_dirs_created_or_die(), 'ensure_image_storage_dirs_created_or_die succeeds');

	is(get_product_images_dir($product_ref), $expected_dir, 'get_product_images_dir resolves from product ref');
	is(get_product_images_dir($code), $expected_dir, 'get_product_images_dir resolves from product code');
	is([get_product_images_dirs($product_ref)], [$expected_dir], 'get_product_images_dirs returns unique dirs');
	ok(!product_images_dir_exists($product_ref), 'product_images_dir_exists is false before creation');

	ok(ensure_product_images_dir_created_or_die($product_ref), 'creates nested product directory');
	ok(product_images_dir_exists($product_ref), 'product_images_dir_exists is true after creation');
	ok(-d $expected_dir, 'nested product directory exists on disk');

	is(get_image_path($code, '1.jpg'), "$expected_dir/1.jpg", 'get_image_path resolves raw path');
	is(get_product_raw_image_path($product_ref, 1), "$expected_dir/1.jpg", 'raw jpeg path matches legacy');
	is(get_product_raw_image_path($product_ref, 1, 'png'), "$expected_dir/1.png", 'legacy raw ext path');
	is(get_product_original_image_path($product_ref, 1, 'png'), "$expected_dir/1.png.orig", 'orig upload path');
	is(get_product_thumbnail_path($product_ref, 1, 400), "$expected_dir/1.400.jpg", 'raw thumb path');
	is(get_product_thumbnail_path($code, 'front_en.4', 200), "$expected_dir/front_en.4.200.jpg", 'sel thumb path');
	is(get_product_selected_image_path($code, 'front_en.4'), "$expected_dir/front_en.4.full.jpg", 'sel full path');
	is(get_product_ocr_json_path($code, 'ingredients_fr.7'), "$expected_dir/ingredients_fr.7.json.gz", 'OCR path');
	is(get_product_ocr_json_path($code, 'front_en.4.full', 0), "$expected_dir/front_en.4.full.json", 'raw OCR path');
	is(get_product_lock_path($product_ref, 1), "$expected_dir/1.lock", 'lock path');
	is(get_product_background_image_path($code, 1, 400), "$expected_dir/1.400.background.jpg", 'debug bg path');

	my $ocr_from_jpg = get_ocr_json_path_for_image_path("$expected_dir/1.jpg");
	is($ocr_from_jpg, "$expected_dir/1.json.gz", 'get_ocr_json_path_for_image_path replaces image extension');

	my $dotted_path = "$tmp_root/dir.with.dots/noext";
	my $ocr_from_dotted = get_ocr_json_path_for_image_path($dotted_path);
	is($ocr_from_dotted, "$dotted_path.json.gz", 'get_ocr_json_path_for_image_path preserves dotted parent dirs');
	is(get_ocr_json_path_for_image_path(undef), undef, 'get_ocr_json_path_for_image_path returns undef for undef');

	ok(!product_image_file_exists($product_ref, '1.jpg'), 'product_image_file_exists is false for missing file');

	my $lock_path = get_product_lock_path($product_ref, 1);
	ok(mkdir($lock_path, oct(755)), 'lock directory can be created at resolved path');
	ok(product_image_file_exists($product_ref, get_image_lock_filename(1)), 'lock detected via exists helper');
	ok(rmdir($lock_path), 'lock directory removed cleanly');
	ok(!product_image_file_exists($product_ref, get_image_lock_filename(1)), 'lock absent after removal');

	{
		my $old_umask = umask(oct(2));
		my $umask_code = '5000000000001';
		my $umask_dir = get_product_images_dir($umask_code);
		my $created = eval {ensure_product_images_dir_created_or_die($umask_code)};
		umask($old_umask);
		ok($created, 'ensure_product_images_dir_created_or_die succeeds with umask 0002');
		my $mode = (stat($umask_dir))[2] & oct(777);
		is($mode, oct(775), 'created product image directory preserves group-write permissions under umask 0002');
	}

	{
		local $BASE_DIRS{PRODUCTS_IMAGES} = "$tmp_root/missing-images-root";
		ok(!ensure_image_storage_dirs_created(), 'ensure_image_storage_dirs_created returns false for missing root');
		my $err = dies {ensure_image_storage_dirs_created_or_die()};
		like($err, qr/Could not create target directory/, 'ensure_image_storage_dirs_created_or_die dies');
	}
};

subtest 'upload streaming and binary image reads' => sub {
	my $payload = "\xFF\xD8\xFF\xE0binary-image-data\x00\x01\x02\nline2";
	my $orig_path = get_product_original_image_path($product_ref, 1, 'jpg');

	open(my $in_fh, '<:raw', \$payload) or die "Could not open scalar filehandle: $!\n";
	ok(write_uploaded_filehandle($in_fh, $orig_path), 'write_uploaded_filehandle writes uploaded bytes');
	close($in_fh);

	ok(product_image_file_exists($product_ref, '1.jpg.orig'), 'written file exists via product_image_file_exists');
	is(read_image_bytes($orig_path), $payload, 'read_image_bytes returns exact binary content');

	my $missing_path = "$tmp_root/no-such-dir/fail.jpg";
	open(my $in_fh2, '<:raw', \$payload) or die "Could not open scalar filehandle: $!\n";
	ok(!write_uploaded_filehandle($in_fh2, $missing_path), 'write_uploaded_filehandle returns falsy on bad path');
	ok($!, 'write_uploaded_filehandle preserves $! on failure');
	close($in_fh2);

	ok(!write_uploaded_filehandle(undef, $orig_path), 'write_uploaded_filehandle returns falsy for undef filehandle');
	ok(!write_uploaded_filehandle($in_fh2, undef), 'write_uploaded_filehandle returns falsy for undef path');

	my $read_err = dies {read_image_bytes($missing_path)};
	like($read_err, qr/Could not read \Q$missing_path\E:/, 'read_image_bytes dies when file does not exist');
};

subtest 'OCR JSON gzipped read, write, and age checks' => sub {
	my $ocr_path = get_product_ocr_json_path($product_ref, '1');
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

	my $corrupt_path = get_product_ocr_json_path($product_ref, 'corrupt');
	open(my $fh, '>:raw', $corrupt_path) or die "Could not write corrupt fixture: $!\n";
	print {$fh} 'not-valid-gzip-or-json';
	close($fh);
	$@ = '';
	is(read_ocr_json_file($corrupt_path), undef, 'read_ocr_json_file returns undef for invalid gzip without dying');
	is($@, '', 'read_ocr_json_file does not leak $@ on gzip corruption');

	my $bad_json_gz_path = get_product_ocr_json_path($product_ref, 'bad_json');
	my $invalid_json = '{not valid json';
	ok(gzip(\$invalid_json => $bad_json_gz_path), 'created valid gzip containing invalid JSON');
	$@ = '';
	is(read_ocr_json_file($bad_json_gz_path), undef, 'read_ocr_json_file returns undef for invalid JSON inside gzip');
	is($@, '', 'read_ocr_json_file does not leak $@ on JSON decode failure');

	if ($> != 0) {
		my $unreadable_path = get_product_ocr_json_path($product_ref, 'unreadable');
		ok(write_ocr_json_file($unreadable_path, $sample_ocr), 'created OCR file for permission test');
		chmod(oct(0), $unreadable_path) or die "Could not chmod $unreadable_path: $!\n";
		my $unreadable_err = dies {read_ocr_json_file($unreadable_path)};
		like($unreadable_err, qr/Could not read \Q$unreadable_path\E:/, 'read_ocr_json_file dies when unreadable');
		chmod(oct(600), $unreadable_path);
	}

	my $bad_ocr_path = "$tmp_root/no-such-dir/not-writable.json.gz";
	ok(!write_ocr_json_file($bad_ocr_path, $sample_ocr), 'write_ocr_json_file returns falsy on unwritable path');
	ok($!, 'write_ocr_json_file preserves $! on failure');
	ok(!write_ocr_json_file(undef, $sample_ocr), 'write_ocr_json_file returns falsy for undef path');
};

subtest 'new image symlink creation for asynchronous OCR processing' => sub {
	my $raw_path = get_product_raw_image_path($product_ref, 1);
	open(my $fh, '>:raw', $raw_path) or die "Could not create raw image fixture: $!\n";
	print {$fh} 'jpeg-bytes';
	close($fh);

	ok(!-d $new_images_root, 'CACHE_NEW_IMAGES does not exist yet');
	my $expected_link = get_new_image_processing_link_path($code, 1, 1700000123);
	is($expected_link, "$new_images_root/1700000123.$code.1.jpg", 'link path format matches convention');

	my $linked = link_new_image_for_processing($product_ref, 1, 1700000123);
	ok($linked, 'link_new_image_for_processing creates symlink from product ref');
	ok(-l $expected_link, 'symlink exists with expected filename');
	is(readlink($expected_link), $raw_path, 'symlink targets the raw image path');

	my $linked_default = link_new_image_for_processing($code, 2);
	ok($linked_default, 'link_new_image_for_processing succeeds with default timestamp');
	my @default_links = glob("$new_images_root/*.$code.2.jpg");
	is(scalar @default_links, 1, 'default timestamp symlink created in CACHE_NEW_IMAGES');
	is(readlink($default_links[0]), get_product_raw_image_path($code, 2), 'symlink targets raw image path');
};

subtest 'prefix-based deletion moves matching files to DELETED_IMAGES' => sub {
	my $del_code = '3000000000002';
	my $del_ref = {code => $del_code};
	ensure_product_images_dir_created_or_die($del_ref);

	my @to_create = ('1.jpg', '1.jpg.orig', '1.100.jpg', '1.400.jpg', '1.json.gz', '2.jpg', '10.jpg');
	foreach my $name (@to_create) {
		my $p = get_image_path($del_ref, $name);
		open(my $fh, '>:raw', $p) or die "Could not create $p: $!\n";
		print {$fh} $name;
		close($fh);
	}

	my $moved = move_product_images_by_prefix_to_deleted($del_ref, '1');
	is($moved, 5, 'moved exactly the 5 files matching prefix 1.*');

	foreach my $name ('1.jpg', '1.jpg.orig', '1.100.jpg', '1.400.jpg', '1.json.gz') {
		ok(!product_image_file_exists($del_ref, $name), "$name removed from product image directory");
		ok(-e "$deleted_root/$del_code/$name", "$name moved to DELETED_IMAGES");
	}
	ok(product_image_file_exists($del_ref, '2.jpg'), 'unrelated image 2.jpg preserved');
	ok(product_image_file_exists($del_ref, '10.jpg'), 'image 10.jpg not matched by prefix 1.*');

	my $moved_none = move_product_images_by_prefix_to_deleted($del_ref, '99');
	is($moved_none, 0, 'deleting non-matching prefix moves 0 files cleanly');

	if ($> != 0) {
		my $ro_code = '3000000000009';
		my $ro_ref = {code => $ro_code};
		ensure_product_images_dir_created_or_die($ro_ref);
		my $ro_src = get_product_raw_image_path($ro_ref, 2);
		open(my $sfh, '>:raw', $ro_src) or die "Could not create $ro_src: $!\n";
		print {$sfh} 'src';
		close($sfh);

		my $ro_dest = "$deleted_root/$ro_code";
		mkdir($ro_dest, oct(500)) or die "Could not create read-only deleted dir: $!\n";
		my $moved_ro = move_product_images_by_prefix_to_deleted($ro_ref, '2');
		is($moved_ro, 0, 'returns 0 moved when destination directory is read-only');
		ok(product_image_file_exists($ro_ref, '2.jpg'), 'source file remains intact when move fails');
		chmod(oct(700), $ro_dest);
	}
};

subtest 'product and owner directory moves' => sub {
	my $old_code = '3000000000003';
	my $new_code = '3000000000004';
	ensure_product_images_dir_created_or_die($old_code);
	ensure_product_images_parent_dir_created_or_die($new_code);

	my $file = get_product_raw_image_path($old_code, 1);
	open(my $fh, '>:raw', $file) or die "Could not create $file: $!\n";
	print {$fh} 'moved-image';
	close($fh);

	ok(move_product_images_dir($old_code, $new_code), 'move_product_images_dir succeeds');
	ok(!product_images_dir_exists($old_code), 'old product image directory no longer exists');
	ok(product_image_file_exists($new_code, '1.jpg'), 'image exists under new barcode path');

	my $missing_moved = move_product_images_dir('3000000009999', '3000000009998');
	ok(!$missing_moved, 'move_product_images_dir returns falsy when source directory is missing');

	my $owner_id = 'org-test';
	my $owner_dir = "$images_root/$owner_id/001";
	mkdir("$images_root/$owner_id", oct(755)) or die "Could not create owner root: $!\n";
	mkdir($owner_dir, oct(755)) or die "Could not create owner subdir: $!\n";
	open(my $ofh, '>:raw', "$owner_dir/1.jpg") or die "Could not create owner image: $!\n";
	print {$ofh} 'owner-image';
	close($ofh);

	my $deleted_owner_dest = "$tmp_root/deleted_owner_images";
	ok(move_owner_images_dir($owner_id, $deleted_owner_dest), 'move_owner_images_dir succeeds');
	ok(!-e "$images_root/$owner_id", 'owner image directory moved out of storage');
	ok(-e "$deleted_owner_dest/001/1.jpg", 'owner image preserved at destination');
};

subtest 'renaming selected image files across sizes' => sub {
	my $ren_code = '3000000000005';
	my $ren_ref = {code => $ren_code};
	ensure_product_images_dir_created_or_die($ren_ref);

	my @sizes = (100, 200, 400, 'full');
	foreach my $size (@sizes) {
		my $p = get_image_path($ren_ref, get_selected_image_filename('front_fr.5', $size));
		open(my $fh, '>:raw', $p) or die "Could not create $p: $!\n";
		print {$fh} "size-$size";
		close($fh);
	}

	ok(rename_selected_image_files($ren_ref, 'front_fr', 'front_en', 5, \@sizes), 'rename succeeds');

	foreach my $size (@sizes) {
		ok(!product_image_file_exists($ren_ref, "front_fr.5.$size.jpg"), "old front_fr.5.$size.jpg moved away");
		ok(product_image_file_exists($ren_ref, "front_en.5.$size.jpg"), "new front_en.5.$size.jpg created");
	}

	# Verify replace/collision overwrite and partial missing sizes
	my $collision_src = get_product_thumbnail_path($ren_ref, 'front_de.5', 100);
	open(my $cfh, '>:raw', $collision_src) or die "Could not create $collision_src: $!\n";
	print {$cfh} 'new-german-thumb';
	close($cfh);

	ok(rename_selected_image_files($ren_ref, 'front_de', 'front_en', 5, \@sizes), 'partial rename succeeds');

	ok(!product_image_file_exists($ren_ref, 'front_de.5.100.jpg'), 'colliding source thumbnail moved away');
	my $thumb_bytes = read_image_bytes(get_product_thumbnail_path($ren_ref, 'front_en.5', 100));
	is($thumb_bytes, 'new-german-thumb', 'colliding target thumbnail overwritten in replace mode');
	my $full_bytes = read_image_bytes(get_product_selected_image_path($ren_ref, 'front_en.5'));
	is($full_bytes, 'size-full', 'existing target for missing source size remains intact on partial rename');
};

subtest 'simulated separate storage roots by image type' => sub {
	my $raw_root = "$tmp_root/split_raw";
	my $raw_thumb_root = "$tmp_root/split_raw_thumbs";
	my $selected_root = "$tmp_root/split_selected";
	my $sel_thumb_root = "$tmp_root/split_selected_thumbs";
	my $ocr_root = "$tmp_root/split_ocr";
	foreach my $d ($raw_root, $raw_thumb_root, $selected_root, $sel_thumb_root, $ocr_root) {
		mkdir($d, oct(755)) or die "Could not create $d: $!\n";
	}

	local $IMAGE_TYPE_ROOTS{raw} = sub {return $raw_root};
	local $IMAGE_TYPE_ROOTS{original} = $raw_root;
	local $IMAGE_TYPE_ROOTS{raw_thumbnail} = $raw_thumb_root;
	local $IMAGE_TYPE_ROOTS{selected} = $selected_root;
	local $IMAGE_TYPE_ROOTS{selected_thumbnail} = $sel_thumb_root;
	local $IMAGE_TYPE_ROOTS{ocr} = $ocr_root;
	local $IMAGE_TYPE_ROOTS{debug} = $raw_root;
	local $IMAGE_TYPE_ROOTS{lock} = $raw_root;

	is(get_root_for_image_type('raw'), $raw_root, 'raw resolves to simulated raw root');
	is(get_root_for_image_type('raw_thumbnail'), $raw_thumb_root, 'raw_thumbnail resolves to raw thumb root');
	is(get_root_for_image_type('selected'), $selected_root, 'selected resolves to simulated selected root');
	is(get_root_for_image_type('selected_thumbnail'), $sel_thumb_root, 'selected_thumbnail resolves to sel thumb root');
	is(get_root_for_image_type('ocr'), $ocr_root, 'ocr resolves to simulated ocr root');
	my @roots = get_image_storage_roots();
	my @expected_roots = ($raw_root, $raw_thumb_root, $selected_root, $sel_thumb_root, $ocr_root);
	is(\@roots, \@expected_roots, 'storage roots returns all unique split roots');

	my $split_code = '4000000000001';
	my $split_sub = '400/000/000/0001';
	is(get_product_raw_image_path($split_code, 1), "$raw_root/$split_sub/1.jpg", 'raw path uses raw root');
	is(get_product_original_image_path($split_code, 1, 'jpg'), "$raw_root/$split_sub/1.jpg.orig", 'orig uses raw');
	my $raw_thumb = get_product_thumbnail_path($split_code, 1, 100);
	is($raw_thumb, "$raw_thumb_root/$split_sub/1.100.jpg", 'raw thumb uses raw_thumbnail root');
	my $sel_thumb = get_product_thumbnail_path($split_code, 'front_en.2', 400);
	is($sel_thumb, "$sel_thumb_root/$split_sub/front_en.2.400.jpg", 'selected thumb uses selected_thumbnail root');
	my $sel_full = get_product_selected_image_path($split_code, 'front_en.2');
	is($sel_full, "$selected_root/$split_sub/front_en.2.full.jpg", 'selected full uses selected root');
	is(get_product_ocr_json_path($split_code, '1'), "$ocr_root/$split_sub/1.json.gz", 'OCR path uses ocr root');

	my $rebased_ocr = get_ocr_json_path_for_image_path("$raw_root/$split_sub/1.jpg");
	is($rebased_ocr, "$ocr_root/$split_sub/1.json.gz", 'get_ocr_json_path_for_image_path rebases raw to ocr root');

	ok(ensure_product_images_dir_created_or_die($split_code), 'creates product dir across all split roots');
	foreach my $r (@expected_roots) {
		ok(-d "$r/$split_sub", "product subdir created under $r");
	}

	# Populate files across all 5 split roots
	my @split_files = (
		get_product_raw_image_path($split_code, 1),
		get_product_thumbnail_path($split_code, 1, 100),
		get_product_thumbnail_path($split_code, 1, 400),
		get_product_ocr_json_path($split_code, '1'),
		get_product_selected_image_path($split_code, 'front_fr.2'),
		get_product_thumbnail_path($split_code, 'front_fr.2', 200),
	);
	foreach my $f (@split_files) {
		open(my $fh, '>:raw', $f) or die "Could not create $f: $!\n";
		print {$fh} 'data';
		close($fh);
	}

	# OCR submission symlink targets raw root
	ok(link_new_image_for_processing($split_code, 1, 1700000999), 'symlink works with split roots');
	my $split_link = get_new_image_processing_link_path($split_code, 1, 1700000999);
	is(readlink($split_link), "$raw_root/$split_sub/1.jpg", 'symlink targets simulated raw root');

	# Selected rename updates both selected root (full) and selected_thumbnail root (200)
	ok(rename_selected_image_files($split_code, 'front_fr', 'front_en', 2, [200, 'full']), 'split rename ok');
	ok(-e "$selected_root/$split_sub/front_en.2.full.jpg", 'renamed full image in selected root');
	ok(-e "$sel_thumb_root/$split_sub/front_en.2.200.jpg", 'renamed thumbnail in selected_thumbnail root');

	# Prefix deletion sweeps across raw, raw_thumbnail, and OCR roots
	my $split_deleted = move_product_images_by_prefix_to_deleted($split_code, '1');
	is($split_deleted, 4, 'prefix deletion sweeps across raw, raw_thumbnail, and ocr roots');
	foreach my $name ('1.jpg', '1.100.jpg', '1.400.jpg', '1.json.gz') {
		ok(-e "$deleted_root/$split_code/$name", "$name moved to DELETED_IMAGES from split roots");
	}

	# Barcode move relocates product directories across all split roots
	my $moved_code = '4000000000002';
	my $moved_sub = '400/000/000/0002';
	ensure_product_images_parent_dir_created_or_die($moved_code);
	ok(move_product_images_dir($split_code, $moved_code), 'barcode move succeeds across all split roots');
	ok(!product_images_dir_exists($split_code), 'old product dirs removed across all split roots');
	ok(-e "$selected_root/$moved_sub/front_en.2.full.jpg", 'selected image moved to new barcode under selected root');
	ok(-e "$sel_thumb_root/$moved_sub/front_en.2.200.jpg", 'selected thumbnail moved to new barcode');

	# Owner move keeps split roots separated under per-type destination directories
	my $split_owner = 'org-split';
	mkdir("$raw_root/$split_owner", oct(755)) or die $!;
	mkdir("$raw_thumb_root/$split_owner", oct(755)) or die $!;
	mkdir("$sel_thumb_root/$split_owner", oct(755)) or die $!;
	open(my $rfh, '>:raw', "$raw_root/$split_owner/1.jpg") or die $!;
	print {$rfh} 'r';
	close($rfh);
	open(my $rtfh, '>:raw', "$raw_thumb_root/$split_owner/1.100.jpg") or die $!;
	print {$rtfh} 'rt';
	close($rtfh);
	open(my $stfh, '>:raw', "$sel_thumb_root/$split_owner/front_en.1.200.jpg") or die $!;
	print {$stfh} 'st';
	close($stfh);

	my $split_owner_dest = "$tmp_root/deleted_split_owner";
	ok(move_owner_images_dir($split_owner, $split_owner_dest), 'owner move succeeds across split roots');
	ok(!-e "$raw_root/$split_owner", 'raw owner directory moved out of raw root');
	ok(!-e "$raw_thumb_root/$split_owner", 'raw_thumbnail owner directory moved out of raw_thumbnail root');
	ok(!-e "$sel_thumb_root/$split_owner", 'selected_thumbnail owner directory moved out of selected_thumbnail root');
	ok(-e "$split_owner_dest/raw/1.jpg", 'raw file moved into per-type raw destination');
	ok(-e "$split_owner_dest/raw_thumbnail/1.100.jpg", 'raw thumb moved into raw_thumbnail destination');
	ok(-e "$split_owner_dest/selected_thumbnail/front_en.1.200.jpg", 'selected thumb moved into selected_thumbnail');
	ok(!-e "$split_owner_dest/1.jpg", 'split roots are not merged directly into destination root');
};

done_testing();
