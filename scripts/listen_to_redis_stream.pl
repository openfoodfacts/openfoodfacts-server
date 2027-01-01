#!/usr/bin/perl -w

# This file is part of Product Opener.
#
# Product Opener
# Copyright (C) 2011-2024 Association Open Food Facts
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

use ProductOpener::PerlStandards;

use ProductOpener::Redis qw/subscribe_to_redis_streams/;
use ProductOpener::OpenTelemetry qw/get_otel/;

use Log::Any qw($log);
use Log::Any::Adapter ('Stderr', log_level => 'debug');
use IO::Handle;

# Set to autoflush so that docker logs are sent immediately
STDERR->autoflush(1);

sub main() {
	$ENV{OTEL_SERVICE_NAME} = $ENV{OTEL_SERVICE_NAME_REDIS_LISTENER}
		if defined $ENV{OTEL_SERVICE_NAME_REDIS_LISTENER};

	$log->info("Starting listen_to_redis_stream.pl") if $log->is_info();

	# The following will block until there is an error
	subscribe_to_redis_streams();

	get_otel()->flush();
	return;
}

main();
