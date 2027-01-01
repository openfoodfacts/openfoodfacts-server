#!/usr/bin/perl -w

# sync_org_with_crm() must not create a CRM contact for an org main contact or member that has no
# user preferences (deleted or renamed user): it used to create a contact for nobody, and store it
# in the preferences file of an empty user id, "users/.sto".

use ProductOpener::PerlStandards;

use Test2::V0;

use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Users qw/store_user_preferences retrieve_user_preferences/;
use ProductOpener::CRM qw/sync_org_with_crm add_user_to_company/;

my $missing_user_id = 'crm-sync-missing-user';
my $member_user_id = 'crm-sync-member-user';
my $empty_id_file = "$BASE_DIRS{USERS}/.sto";

sub remove_test_data {
	unlink("$BASE_DIRS{USERS}/$missing_user_id.sto");
	unlink("$BASE_DIRS{USERS}/$member_user_id.sto");
	return;
}

remove_test_data();
store_user_preferences({userid => $member_user_id});

# The CRM is not configured in the test environment: replace the calls to Odoo
my @contacts_created_for = ();
my $crm_mock = mock 'ProductOpener::CRM' => (
	override => [
		find_or_create_contact => sub ($user_ref) {
			push @contacts_created_for, $user_ref->{userid} // '';
			return 101;
		},
		find_contact => sub ($user_ref) {
			push @contacts_created_for, $user_ref->{userid} // '';
			return;
		},
		create_contact => sub ($user_ref) {
			return 102;
		},
		find_or_create_company => sub ($org_ref, $contact_id = undef) {
			return 201;
		},
		add_contact_to_company => sub ($contact_id, $company_id) {
			return 1;
		},
		# The admin who validates the org is read from Keycloak, which the unit tests do not have
		retrieve_user => sub ($user_id) {
			return {userid => $user_id, email => "$user_id\@example.com"};
		},
		create_onboarding_opportunity => sub ($name, $company_id, $partner_id, $salesperson_email = undef) {
			return 301;
		},
	]
);

my $empty_id_file_existed = (-e $empty_id_file) ? 1 : 0;

subtest 'main contact without user preferences' => sub {
	my $org_ref = {
		org_id => 'crm-sync-missing-user-org',
		name => 'CRM sync missing user org',
		main_contact => $missing_user_id,
		members => {$missing_user_id => 1, $member_user_id => 1},
	};

	is(sync_org_with_crm($org_ref, 'crm-sync-admin'), 1, 'the org is synced');
	is($org_ref->{crm_org_id}, 201, 'the company is created');
	is($org_ref->{crm_opportunity_id}, 301, 'the opportunity is created');
	is(\@contacts_created_for, [$member_user_id], 'a contact is only looked up for the member that exists');
	ok(!-e "$BASE_DIRS{USERS}/$missing_user_id.sto", 'no preferences file is created for the missing user');
	is(retrieve_user_preferences($member_user_id)->{crm_user_id}, 102, 'the existing member gets its contact');
};

subtest 'add_user_to_company with a missing user' => sub {
	@contacts_created_for = ();
	is(add_user_to_company($missing_user_id, 201), undef, 'nothing is added');
	is(\@contacts_created_for, [], 'no contact is looked up or created');
};

subtest 'main contact whose id collides with the id of another user' => sub {
	@contacts_created_for = ();
	# "crm-sync--member-user" has the same preferences file name as "crm-sync-member-user"
	my $colliding_user_id = 'crm-sync--member-user';
	my $org_ref = {
		org_id => 'crm-sync-colliding-user-org',
		name => 'CRM sync colliding user org',
		main_contact => $colliding_user_id,
		members => {$colliding_user_id => 1},
	};

	is(sync_org_with_crm($org_ref, 'crm-sync-admin'), 1, 'the org is synced');
	is(\@contacts_created_for, [], 'no contact is looked up or created for the colliding user id');
	is(retrieve_user_preferences($member_user_id)->{crm_user_id},
		102, 'the CRM contact of the other user is not changed');
};

subtest 'company created or linked without a main contact' => sub {
	my @odoo_requests = ();
	my $odoo_mock = mock 'ProductOpener::CRM' => (
		override => [
			make_odoo_request => sub (@args) {
				push @odoo_requests, \@args;
				return 401;
			},
		]
	);
	my $org_ref = {
		org_id => 'crm-sync-no-contact-org',
		name => 'CRM sync no contact org',
		main_contact => $missing_user_id,
	};

	is(ProductOpener::CRM::create_company($org_ref), 401, 'the company is created');
	is(scalar @odoo_requests, 1, 'one request is sent to create the company');
	ok(!exists $odoo_requests[0][2][0]{x_off_main_contact}, 'the company is created without a main contact');

	@odoo_requests = ();
	is(ProductOpener::CRM::link_org_with_company($org_ref, 201), 401, 'the org is linked to the company');
	ok(!exists $odoo_requests[0][2][1]{x_off_main_contact}, 'the company is linked without a main contact');
};

is((-e $empty_id_file) ? 1 : 0, $empty_id_file_existed, 'the file .sto was not created');

remove_test_data();

done_testing();
