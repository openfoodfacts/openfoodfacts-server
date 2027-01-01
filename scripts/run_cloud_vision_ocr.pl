#!/usr/bin/perl -w

# This file is part of Product Opener.
#
# Product Opener
# Copyright (C) 2011-2023 Association Open Food Facts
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
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

# This script is meant to be called through process_new_image_off.sh, itself run through an icrontab

use ProductOpener::PerlStandards

	binmode(STDOUT, ":encoding(UTF-8)");

use ProductOpener::Config qw/:all/;
use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Images qw/@CLOUD_VISION_FEATURES_FULL send_image_to_cloud_vision/;
use ProductOpener::Redis qw/push_ocr_ready_to_redis/;
use ProductOpener::OpenTelemetry qw/get_otel start_span finish_span/;

use AnyEvent::Inotify::Simple;
use Log::Any qw($log);
use Log::Any::Adapter 'TAP';
use EV;

open(my $LOG, ">>", "$BASE_DIRS{LOGS}/run_cloud_vision_ocr.log");

sub send_file_to_ocr ($file) {
	my $destination = readlink $file;

	if (not defined $destination) {
		$log->error("Error: destination is not a valid symlink to an image file", {file => $file})
			if $log->is_error();
		print $LOG "ERROR: file: $file is not a valid symlink to an image file\n";
		return;
	}

	# compute arguments

	my $code;
	my $imgid;

	if ($file =~ /^([^\.]*)\.(\d+)\.(\d+)/) {
		# the format of the image file is {timestamp}.{code}.{imgid}.jpg
		$code = $2;
		$imgid = $3;
	}

	my $path = $destination;
	$path =~ s/.*\/images/\/images/;

	my $auth = "";
	if ($server_domain =~ /^dev\./) {
		$auth = "off:off@";
	}

	my $image_url = "https://" . $auth . "static." . $server_domain . $path;
	my $json_url = $image_url;
	$json_url =~ s/\.([^\.]+)$//;
	$json_url .= ".json";

	my $json_file = $destination;
	$json_file =~ s/\.([^\.]+)$//;
	$json_file .= ".json.gz";

	print $LOG "file: $file destination: $destination code: $code image_url: $image_url json_file: $json_file\n";
	open(my $gv_logs, ">>:encoding(UTF-8)", "$BASE_DIRS{LOGS}/cloud_vision.log");

	my $cloudvision_ref = send_image_to_cloud_vision($file, $json_file, \@CLOUD_VISION_FEATURES_FULL, $gv_logs);

	if (defined $cloudvision_ref) {
		unlink($file);
	}

	# We notify that the OCR file is ready on Redis
	push_ocr_ready_to_redis($code, $imgid, $json_url);
	return;
}

sub robust_send_file_to_ocr ($file) {
	my %attributes = (file => $file);
	if ($file =~ /^[^\.]*\.(\d+)\.(\d+)/) {
		$attributes{code} = $1;
		$attributes{imgid} = $2;
	}
	my $span = start_span('incron cloud_vision_ocr', \%attributes, 1);
	local $ProductOpener::OpenTelemetry::current_span = $span;

	my $ok = eval {send_file_to_ocr($file); 1};
	my $error = $@;
	if (not $ok) {
		$log->error("send_file_to_ocr failed for $file: $error") if $log->is_error();
	}

	finish_span($span, $ok ? undef : $error);
	get_otel()->tick();
	return;
}

sub run ($images_dir) {
	my $inotify = AnyEvent::Inotify::Simple->new(
		directory => $images_dir,
		wanted_events => [qw(create move)],
		event_receiver => sub {
			my ($event, $file, $moved_to) = @_;
			if ($event eq 'create') {
				robust_send_file_to_ocr("$images_dir/$file");
			}
		},
	);

	# call event loop
	EV::run();
	return;
}

sub main() {
	# first argument is the directory to watch
	my $images_dir = $ARGV[0];

	$ENV{OTEL_SERVICE_NAME} = $ENV{OTEL_SERVICE_NAME_INCRON}
		if defined $ENV{OTEL_SERVICE_NAME_INCRON};

	# signal handler for TERM, KILL, QUIT
	foreach my $sig (qw/TERM KILL QUIT/) {
		EV::signal $sig, sub {
			print "Exiting after receiving $sig";
			eval {get_otel()->flush();};
			exit(0);
		};
	}

	run($images_dir);
	return;
}

main();
