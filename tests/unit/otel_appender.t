#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';
use Log::Log4perl::MDC;
use ProductOpener::Log::OTelAppender;
use ProductOpener::OpenTelemetry qw/get_otel start_span finish_span/;

$ENV{OTEL_SERVICE_NAME} //= 'test';
$ENV{OTEL_SDK_DISABLED} = 'false';

my $appender = ProductOpener::Log::OTelAppender->new(name => 'OTEL');
isa_ok($appender, ['ProductOpener::Log::OTelAppender'], 'appender can be constructed');

is($appender->current_span(), undef, 'there is no request span outside mod_perl');

my $logs = get_otel()->{logs};
ok($logs, 'the OpenTelemetry logs signal is available');

Log::Log4perl::MDC->put(product_code => '123');
$appender->log(
	message => 'something failed',
	log4p_category => 'ProductOpener::Test',
	log4p_level => 'ERROR',
);
Log::Log4perl::MDC->remove;

my $payload = $logs->drain;
ok($payload, 'the appender emits a log record');

my $record_ref = $payload->{resource_logs}[0]{scope_logs}[0]{log_records}[0];
is($record_ref->{body}, 'something failed', 'the log message is exported');
is($record_ref->{severity_text}, 'error', 'the Log4perl level is exported in lowercase');
is($record_ref->{severity_number}, 17, 'ERROR maps to OTLP severity 17');
is($record_ref->{attributes}{'log4perl.category'}, 'ProductOpener::Test', 'the Log4perl category is an attribute');
is($record_ref->{attributes}{product_code}, '123', 'Log4perl MDC context becomes attributes');

# Background processes set the current span themselves, without mod_perl.
{
	my $span = start_span('background test', {test => 'span'}, 1);
	ok($span, 'a background span can be started');
	local $ProductOpener::OpenTelemetry::current_span = $span;
	is($appender->current_span(), $span, 'the appender uses the background span');

	$appender->log(message => 'background message', log4p_category => 'background', log4p_level => 'INFO');
	my $background_payload = $logs->drain;
	my $background_ref = $background_payload->{resource_logs}[0]{scope_logs}[0]{log_records}[0];
	is($background_ref->{trace_id}, $span->trace_id, 'background log carries the trace id');
	is($background_ref->{span_id}, $span->span_id, 'background log carries the span id');

	finish_span($span);
}

foreach my $test_ref (['TRACE', 1], ['DEBUG', 5], ['INFO', 9], ['WARN', 13], ['ERROR', 17], ['FATAL', 21]) {
	my ($level, $severity) = @{$test_ref};
	$appender->log(message => "level $level", log4p_category => 'test', log4p_level => $level);
	my $level_payload = $logs->drain;
	is($level_payload->{resource_logs}[0]{scope_logs}[0]{log_records}[0]{severity_number},
		$severity, "$level maps to OTLP severity $severity");
}

done_testing();
