# This file is part of Product Opener.
#
# Product Opener
# Copyright (C) 2026 Association Open Food Facts
# Contact: contact@openfoodfacts.org
# Address: 21 rue des Iles, 94100 Saint-Maur des Fossés
#
# This program is free software: you can redistribute it and/or modify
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

=head1 NAME

ProductOpener::Log::OTelAppender - Log4perl appender that sends log records to OpenTelemetry

=head1 SYNOPSIS

    log4perl.rootLogger = ERROR, LOGFILE, OTEL

    log4perl.appender.OTEL = ProductOpener::Log::OTelAppender
    log4perl.appender.OTEL.layout = PatternLayout
    log4perl.appender.OTEL.layout.ConversionPattern = %m{chomp}

=head1 DESCRIPTION

This Log4perl appender emits a copy of each log record through
C<Punk::OpenTelemetry::Logs>, so it reaches the OpenTelemetry collector in
addition to the existing Log4perl appenders. The configured Log4perl appenders
remain the sink: a missing collector never removes the normal log output.

Log levels are mapped from Log4perl's levels (lowercased) to the OTel severity
names. Log4perl's MDC context, which C<Log::Any::Adapter::Log4perl> populates with
structured Log::Any context, becomes the log record attributes. When running
under mod_perl, the current request span is attached so the record carries its
trace and span ids.

=cut

package ProductOpener::Log::OTelAppender;

use ProductOpener::PerlStandards;

use Log::Log4perl::MDC;
use ProductOpener::Constants qw(OTEL_SPAN_PNOTES_KEY);
use ProductOpener::OpenTelemetry qw/get_otel/;

# Guard against re-entering this appender while OpenTelemetry itself is being
# initialized or emitting a record. OTel's own diagnostics still reach the other
# Log4perl appenders, but never come back into the logs queue.
our $IN_LOG = 0;

sub new {
	my ($class, %params) = @_;
	return bless {}, $class;
}

=head2 current_span()

Return the span of the current Apache request, or undef when not in a request
or when the OpenTelemetry SDK is disabled.

=cut

sub current_span {
	my ($self) = @_;
	my $span;
	eval {
		require Apache2::RequestUtil;
		my $r = Apache2::RequestUtil->request();
		if (defined $r and $r->can('pnotes')) {
			# the getter form; $r->pnotes->{KEY} reads undef in mod_perl
			$span = $r->pnotes(OTEL_SPAN_PNOTES_KEY);
		}
		1;
	};
	return $span;
}

=head2 log(%params)

Log4perl appender entry point. Emits the record to the OpenTelemetry logs
signal and returns without throwing if telemetry is unavailable.

=cut

sub log {
	my ($self, %params) = @_;

	return if $IN_LOG;
	local $IN_LOG = 1;

	my $logs;
	eval {
		my $otel = get_otel();
		$logs = $otel->{logs};
		1;
	};
	$logs or return;

	my $level = lc($params{log4p_level} // 'info');
	my $mdc = Log::Log4perl::MDC->get_context;

	my %attributes = ref($mdc) eq 'HASH' ? %{$mdc} : ();
	if (defined $params{log4p_category}) {
		$attributes{'log4perl.category'} = $params{log4p_category};
	}

	my $message = $params{message} // '';

	eval {
		$logs->emit($level, $message, \%attributes, $self->current_span());
		1;
	};

	return;
}

1;
