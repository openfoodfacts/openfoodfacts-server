#!/usr/bin/perl -w

# The preferences file of a user is named after a normalized form of the user id, so that several user ids
# ("a--b", "a.b", "a-b") share one file. The preferences (sessions, roles) must only be used by the user id
# that owns the file, otherwise a user can sign in as another one with a session cookie.

use ProductOpener::PerlStandards;

use Test2::V0;

use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Users qw/store_user_preferences retrieve_user_preferences is_user_preferences_owner/;
use ProductOpener::Redis;
use ProductOpener::Store;

my $owner_id = 'prefs-owner-test';
my $owner_file = "$BASE_DIRS{USERS}/$owner_id.sto";
my $empty_id_file = "$BASE_DIRS{USERS}/.sto";
# An app user id: get_string_id_for_lang() keeps its case, and its dot
my $app_id = 'yuka.VFpGWk5hQVQrOEVU';
my $app_file = "$BASE_DIRS{USERS}/$app_id.sto";

sub remove_test_data {
	unlink($owner_file);
	unlink($app_file);
	return;
}

remove_test_data();

subtest 'is_user_preferences_owner' => sub {
	my $stored_ref = {userid => $owner_id};
	is(is_user_preferences_owner($owner_id, $stored_ref), 1, 'the stored user id owns the file');
	is(is_user_preferences_owner('Prefs-Owner-Test', $stored_ref), 1, 'the case is ignored');
	is(is_user_preferences_owner('prefs--owner-test', $stored_ref), 0, 'two hyphens: other user');
	is(is_user_preferences_owner('prefs.owner-test', $stored_ref), 0, 'a dot: other user');

	is(is_user_preferences_owner('prefs.owner-test', {userid => 'prefs.owner-test'}),
		1, 'a legacy user id that is not normalized owns its own file');

	is(is_user_preferences_owner($owner_id, undef), 1, 'no file: the normalized user id can create it');
	is(is_user_preferences_owner('prefs--owner-test', undef), 0, 'no file: another user id cannot create it');
	is(is_user_preferences_owner($owner_id, {}), 1, 'no stored user id: the normalized user id can use it');
	is(is_user_preferences_owner('prefs--owner-test', {}), 0, 'no stored user id: another user id cannot');

	is(is_user_preferences_owner($app_id, undef), 1, 'no file: an app user id whose case is kept can create it');
	is(is_user_preferences_owner($app_id, {}), 1, 'no stored user id: an app user id whose case is kept can use it');

	is(is_user_preferences_owner('', undef), 0, 'empty user id');
	is(is_user_preferences_owner(undef, undef), 0, 'undefined user id');
	is(is_user_preferences_owner('--', {userid => ''}), 0, 'user id that normalizes to empty');
};

subtest 'store_user_preferences' => sub {
	ok(lives {store_user_preferences({userid => $owner_id, user_sessions => {'owner-session' => {time => time()}}})},
		'the owner can store its preferences');

	like(
		dies {store_user_preferences({userid => 'prefs--owner-test', user_sessions => {'other-session' => {}}})},
		qr/refusing to store/,
		'another user id with the same normalized form cannot overwrite them'
	);
	my $stored_ref = retrieve_user_preferences($owner_id);
	is($stored_ref->{userid}, $owner_id, 'the file still belongs to the owner');
	is([keys %{$stored_ref->{user_sessions}}], ['owner-session'], 'no session was added to the file');

	my $empty_id_file_existed = -e $empty_id_file;
	like(dies {store_user_preferences({userid => ''})}, qr/refusing to store/, 'an empty user id is refused');
	like(dies {store_user_preferences({})}, qr/refusing to store/, 'a missing user id is refused');
	ok(((-e $empty_id_file) ? 1 : 0) == ($empty_id_file_existed ? 1 : 0), 'the file .sto was not created');
};

subtest 'retrieve_user_preferences' => sub {
	store_user_preferences({userid => $owner_id, moderator => 1});
	is(retrieve_user_preferences($owner_id)->{moderator}, 1, 'the owner can read its preferences');
	is(retrieve_user_preferences('prefs--owner-test'), undef, 'two hyphens: the preferences are not returned');
	is(retrieve_user_preferences('prefs.owner-test'), undef, 'a dot: the preferences are not returned');
	is(ProductOpener::Users::retrieve_user('prefs--owner-test'), undef, 'retrieve_user refuses the other user id');

	ok(
		lives {store_user_preferences({userid => $app_id, moderator => 0})},
		'an app user id whose case is kept can create its file'
	);
	is(retrieve_user_preferences($app_id)->{userid}, $app_id, 'and read it');
};

subtest 'cache_user at OIDC level 2 does not change the preferences of another user' => sub {
	# At level 2, cache_user() copies the Keycloak data of a user event into the preferences file
	# (the e-mail and name are only kept in the preferences file up to level 2)
	my $redis_mock = mock 'ProductOpener::Redis' => (override => [get_oidc_implementation_level => sub {return 2;}]);
	my $users_level_mock
		= mock 'ProductOpener::Users' => (override => [get_oidc_implementation_level => sub {return 2;}]);
	store_user_preferences({userid => $owner_id, email => 'owner@example.com', name => 'Owner'});

	ProductOpener::Redis::cache_user(
		userName => 'prefs--owner-test',
		email => 'attacker@example.com',
		name => 'Attacker',
		locale => 'en',
		country => 'world'
	);
	my $stored_ref = retrieve_user_preferences($owner_id);
	is($stored_ref->{email}, 'owner@example.com', 'the e-mail of the owner was not changed');
	is($stored_ref->{name}, 'Owner', 'the name of the owner was not changed');

	ProductOpener::Redis::cache_user(
		userName => $owner_id,
		email => 'owner-new@example.com',
		name => 'Owner',
		locale => 'en',
		country => 'world'
	);
	is(retrieve_user_preferences($owner_id)->{email}, 'owner-new@example.com', 'the owner own event is still applied');
};

subtest 'legacy delete_user removes the preferences of a user id that is not normalized' => sub {
	# A legacy user id with two hyphens that owns the file "prefs-owner-test.sto"
	my $legacy_id = 'prefs--owner-test';
	unlink($owner_file);
	# Written directly: the fix no longer lets such a user id create a new file
	ProductOpener::Store::store($owner_file, {userid => $legacy_id});
	ok(-e $owner_file, 'the legacy user has its preferences file');

	my @queued_args;
	my $users_mock = mock 'ProductOpener::Users' => (
		override => [
			# Level 0: no Keycloak at all
			get_oidc_implementation_level => sub {return 0;},
			queue_job => sub ($task, $args_ref, $options_ref = undef) {push @queued_args, @$args_ref; return;},
			find_and_replace_user_id_in_products => sub {return;},
			write_minion_log => sub {return;},
		]
	);
	ProductOpener::Users::delete_user({userid => $legacy_id, email => 'legacy@example.com'});
	is($queued_args[0]{userid}, $legacy_id, 'the deletion job gets the user id as it is');

	my $job = mock {id => 1} => (add => [finish => sub {return;}]);
	ProductOpener::Users::delete_user_task($job, $queued_args[0]);
	ok(!-e $owner_file, 'the deletion job removed the preferences file');
};

subtest 'remove_user_preferences' => sub {
	store_user_preferences({userid => $owner_id});
	ProductOpener::Users::remove_user_preferences({userid => 'prefs--owner-test'});
	ok(-e $owner_file, 'another user id cannot remove the file');
	ProductOpener::Users::remove_user_preferences({userid => $owner_id});
	ok(!-e $owner_file, 'the owner can remove the file');
};

subtest 'retrieve_user_preference_ids skips users/.sto' => sub {
	store_user_preferences({userid => $owner_id});
	# On a server where users/.sto existed, it is replaced by a directory so that it cannot be written
	my $made_empty_id_dir = 0;
	if (not -e $empty_id_file) {
		mkdir($empty_id_file) and $made_empty_id_dir = 1;
	}
	my %user_ids = map {$_ => 1} ProductOpener::Users::retrieve_user_preference_ids();
	ok($user_ids{$owner_id}, 'the user id of a preferences file is listed');
	ok(!exists $user_ids{''}, 'the empty user id is not listed');
	rmdir($empty_id_file) if $made_empty_id_dir;
};

remove_test_data();

done_testing();
