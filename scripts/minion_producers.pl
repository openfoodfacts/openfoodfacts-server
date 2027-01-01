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

use ProductOpener::PerlStandards;
use utf8;

use ProductOpener::Config qw/:all/;
use ProductOpener::Producers qw/import_products_categories_from_public_database_task/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::Food qw/:all/;
use ProductOpener::Nutriscore qw/:all/;
use ProductOpener::EnvironmentalScore qw/:all/;
use ProductOpener::Packaging qw/:all/;
use ProductOpener::ForestFootprint qw/:all/;
use ProductOpener::MainCountries qw/:all/;
use ProductOpener::PackagerCodes qw/:all/;
use ProductOpener::LoadData qw/load_data/;
use ProductOpener::OpenTelemetry qw/get_otel start_span finish_span/;

use Log::Any qw($log);
use Log::Log4perl;

$ENV{OTEL_SERVICE_NAME} = $ENV{OTEL_SERVICE_NAME_MINION}
	if defined $ENV{OTEL_SERVICE_NAME_MINION};
Log::Log4perl->init("$conf_root/minion_log.conf");    # Init log4perl from a config file.
use Log::Any::Adapter;
Log::Any::Adapter->set('Log4perl');    # Send all logs to Log::Log4perl

use Mojolicious::Lite;

use Minion;

# Minion backend

$log->info("starting minion producers workers", {minion_backend => $server_options{minion_backend}}) if $log->is_info();

if (not defined $server_options{minion_backend}) {
	die("No Minion backend configured in lib/ProductOpener/Config2.pm\n");
}

# for worker, if we don't have a -q argument, deduce it from configuration
if ((grep {/^worker$/} @ARGV) and (!grep {/^-q$/} @ARGV)) {
	push @ARGV, "-q";
	push @ARGV, $server_domain;
}

load_data();

plugin Minion => $server_options{minion_backend};

# Wrap Minion tasks in an OpenTelemetry span and flush once the job is done.
sub add_task_with_otel ($name, $task_ref) {
	app->minion->add_task(
		$name => sub {
			my ($job, @args) = @_;

			my %attributes = ('minion.task' => $name);
			if (defined $job) {
				my $job_id = eval {$job->id};
				$attributes{'minion.job.id'} = $job_id if defined $job_id;
			}

			my $span = start_span("minion $name", \%attributes, 1);
			local $ProductOpener::OpenTelemetry::current_span = $span;

			my $ok = eval {$task_ref->($job, @args); 1};
			my $error = $@;

			finish_span($span, $ok ? undef : $error);
			get_otel()->tick();

			die $error if not $ok;
			return;
		}
	);
	return;
}

add_task_with_otel(import_csv_file => \&ProductOpener::Producers::import_csv_file_task);

add_task_with_otel(export_csv_file => \&ProductOpener::Producers::export_csv_file_task);

add_task_with_otel(
	import_photos_from_google_drive_folder => \&ProductOpener::Producers::import_photos_from_google_drive_folder_task);

add_task_with_otel(
	update_export_status_for_csv_file => \&ProductOpener::Producers::update_export_status_for_csv_file_task);

add_task_with_otel(
	import_products_categories_from_public_database => \&import_products_categories_from_public_database_task);

add_task_with_otel(welcome_user => \&ProductOpener::Users::welcome_user_task);
add_task_with_otel(subscribe_user_newsletter => \&ProductOpener::Users::subscribe_user_newsletter_task);
add_task_with_otel(process_user_requested_org => \&ProductOpener::Users::process_user_requested_org_task);
add_task_with_otel(delete_user => \&ProductOpener::Users::delete_user_task);

app->config(
	hypnotoad => {
		listen => [$server_options{minion_daemon_server_and_port}],
		proxy => 1,
	},
);

app->start;

$log->info("minion producers workers stopped", {minion_backend => $server_options{minion_backend}}) if $log->is_info();
