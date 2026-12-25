#!/usr/bin/perl -w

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
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

use ProductOpener::PerlStandards;

use ProductOpener::Config qw/:all/;
use ProductOpener::Paths qw/:all/;
use ProductOpener::Store qw/:all/;
use ProductOpener::Texts qw/:all/;
use ProductOpener::Display qw/:all/;
use ProductOpener::HTTP qw/single_param is_post_request require_same_origin_post/;
use ProductOpener::Web qw/get_countries_options_list get_languages_options_list/;
use ProductOpener::Users qw/:all/;
use ProductOpener::Lang qw/$lc  %Lang lang/;
use ProductOpener::Orgs qw/org_name retrieve_org/;
use ProductOpener::Text qw/remove_tags_and_quote/;
use ProductOpener::CRM qw/get_contact_url/;
use ProductOpener::Keycloak;
use ProductOpener::Auth qw/get_oidc_implementation_level/;

use CGI qw/:cgi :form escapeHTML charset/;
use URI::Escape::XS;
use Storable qw/dclone/;
use Log::Any qw($log);

my @user_groups = qw(producer database app bot moderator pro_moderator);

my $type = single_param('type') || 'add';
my $action = single_param('action') || 'display';

# Passing values to the template
my $template_data_ref = {};

# If the "Create user" form was submitted from the product edit page
# save the password parameter and unset it so that the ProductOpener::Display::init()
# function does not try to authenticate the user (which does not exist yet) with that password

my $new_user_password;
if (($type eq "add") and (defined single_param('prdct_mult'))) {

	$new_user_password = single_param('password');
	param("password", "");
}

my $request_ref = ProductOpener::Display::init_request();

# $userid will contain the user to be edited, possibly different than $User_id
# if an administrator edits another user

my $userid = $User_id;

if (defined single_param('userid')) {

	$userid = single_param('userid');

	# The userid looks like an e-mail
	if ($request_ref->{admin} and ($userid =~ /\@/)) {
		my $user_by_email = retrieve_user_by_email($userid);
		if (defined $user_by_email) {
			$userid = $user_by_email->{userid};
		}
	}
}

$log->debug("user form - start", {type => $type, action => $action, userid => $userid, User_id => $User_id})
	if $log->is_debug();

my $html = '';
my $js = '';

my $user_ref = {};

if ($type =~ /^edit/) {
	$user_ref = retrieve_user($userid);
	if (not defined $user_ref) {
		display_error_and_exit($request_ref, $Lang{error_invalid_user}{$lc}, 404);
	}
}
else {
	$type = 'add';
}

if (($type =~ /^edit/) and ($User_id ne $userid) and not $request_ref->{admin}) {
	display_error_and_exit($request_ref, $Lang{error_no_permission}{$lc}, 403);
}

my $debug = 0;
my @errors = ();

if ($action eq 'process') {

	# Reject state changes that are not origin-bound POST requests
	is_post_request($request_ref)
		or display_error_and_exit($request_ref, $Lang{error_invalid_method}{$lc}, 405);
	require_same_origin_post($request_ref)
		or display_error_and_exit($request_ref, $Lang{error_no_permission}{$lc}, 403);

	if (get_oidc_implementation_level() < 5) {
		# Keep legacy method until we have moved account management to Keycloak
		if ($type eq 'edit') {
			if (single_param('delete') eq 'on') {
				$type = 'delete';
			}
		}
	}

	# change organization
	if ($type eq 'edit_owner') {
		# only admin and pro moderators can change organization freely
		if ($request_ref->{admin} or $User{pro_moderator}) {
			ProductOpener::Users::check_edit_owner($user_ref, \@errors);
		}
		else {
			display_error_and_exit($request_ref, $Lang{error_no_permission}{$lc}, 403);
		}
	}
	elsif ($type ne 'delete') {    #11866: Can remove delete check once Keycloak fully implemented
		ProductOpener::Users::check_user_form($request_ref, $type, $user_ref, \@errors);
	}

	if ($#errors >= 0) {
		if ($type eq 'edit_owner') {
			$action = 'none';
		}
		else {
			$action = 'display';
		}
	}
}

$template_data_ref->{action} = $action;
$template_data_ref->{errors} = \@errors;

$log->debug("user form - before display / process", {type => $type, action => $action, userid => $userid})
	if $log->is_debug();

if (($type eq 'edit_owner') and ($action eq 'display')) {

	# Display a form to set the producers platform moderation organization.
	# The form is submitted with action=process, which requires a POST request.

	# only admin and pro moderators can change organization freely
	if (not($request_ref->{admin} or $User{pro_moderator})) {
		display_error_and_exit($request_ref, $Lang{error_no_permission}{$lc}, 403);
	}

	my $template_data_ref_edit_owner = {
		stored_pro_moderator_owner => $user_ref->{pro_moderator_owner},
		pro_moderator_owner => defined single_param('pro_moderator_owner')
		? remove_tags_and_quote(single_param('pro_moderator_owner'))
		: ($user_ref->{pro_moderator_owner} // ''),
		userid => $userid,
	};

	process_template('web/pages/user_form/user_edit_owner_form.tt.html',
		$template_data_ref_edit_owner, \$html, $request_ref)
		or $html = "<p>" . $tt->error() . "</p>";

	$request_ref->{title} = lang('producers_platform_moderation_title');
	$request_ref->{content_ref} = \$html;
	display_page($request_ref);
	exit(0);
}
elsif ($action eq 'display') {

	# We can pre-fill the form to create an account using the username and password
	# passed in a form to open a session.
	# e.g. when a non-logged user clicks on the "Edit product" button

	if (($type eq "add") and (defined single_param("user_id"))) {
		my $user_info = remove_tags_and_quote(single_param('user_id'));
		$user_info =~ /^(.+?)@/;
		if (defined($1)) {
			$user_ref->{email} = $user_info;
			$user_ref->{userid} = $1;
			$user_ref->{name} = $1;
		}
		else {
			$user_ref->{userid} = $user_info;
			$user_ref->{name} = $user_info;
		}
		if (get_oidc_implementation_level() < 5) {
			# Keep legacy method until we have moved account management to Keycloak
			$user_ref->{password} = $new_user_password;
		}
	}

	$template_data_ref->{user_ref} = $user_ref;

	# Create the list of sections and fields

	$template_data_ref->{sections} = [];

	if ($user_ref) {
		if (get_oidc_implementation_level() < 5) {
			# Keep legacy display fields until we have moved account management to Keycloak
			my $selected_language = $user_ref->{preferred_language}
				// (remove_tags_and_quote(single_param('preferred_language')) || "$lc");
			my $selected_country = $user_ref->{country}
				// (remove_tags_and_quote(single_param('country')) || $request_ref->{country});
			if ($selected_country eq "en:world") {
				$selected_country = "";
			}
			push @{$template_data_ref->{sections}}, {
				id => "user",
				fields => [
					{
						field => "name"
					},
					{
						field => "email",
						type => "email",
					},
					{
						field => "userid",
						label => "username"
					},
					{
						field => "password",
						type => "password",
						label => "password"
					},
					{
						field => "confirm_password",
						type => "password",
						label => "password_confirm"
					},
					{
						field => "preferred_language",
						type => "select",
						label => "preferred_language",
						selected => $selected_language,
						options => get_languages_options_list($lc),
					},
					{
						field => "country",
						type => "select",
						label => "select_country",
						selected => $selected_country,
						options => get_countries_options_list($lc),
					},
					{
						# this is a honeypot to detect scripts, that fills every fields
						# this one is hidden in a div and user won't see it
						field => "faxnumber",
						type => "honeypot",
						label => "Do not enter your fax number",
					},
				]
			};
		}
		else {
			push @{$template_data_ref->{sections}}, {
				id => "user",
				fields => [
					{
						field => "userid",
						label => "username"
					},
					{
						# this is a honeypot to detect scripts, that fills every fields
						# this one is hidden in a div and user won't see it
						field => "faxnumber",
						type => "honeypot",
						label => "Do not enter your fax number",
					},
				]
			};
		}

		# news letter subscription value
		my $newsletter = $user_ref->{newsletter} // (remove_tags_and_quote(single_param('newsletter')) || "on");
		push @{$template_data_ref->{newsletter}}, $newsletter;

		# Professional account
		push @{$template_data_ref->{sections}},
			{
			id => "professional",
			name => lang("pro_account"),
			description => "if_you_work_for_a_producer",
			note => "producers_platform_description_long",
			fields => [
				{
					field => "pro",
					type => "checkbox",
					label => lang("this_is_a_pro_account"),
					value => "off",
				},
				{
					field => "pro_checkbox",
					type => "hidden",
					value => 1,
				},
				{
					field => "requested_org",
					label => lang("producer_or_brand") . ":",
				}
			]
			};

		# Teams section
		# Do not display teams if it is a professional account
		# Do not display teams on pro platform
		if (
			not(   (defined $server_options{producers_platform})
				or (defined $user_ref->{org})
				or (defined $user_ref->{requested_org}))
			)
		{
			my $team_section_ref = {
				id => "teams",
				name => lang("teams") . " (" . lang("optional") . ")",
				description => "teams_description",
				note => "teams_names_warning",
				fields => []
			};
			for (my $i = 1; $i <= 3; $i++) {
				push @{$team_section_ref->{fields}},
					{
					field => "team_" . $i,
					label => sprintf(lang("team_s"), $i),
					};
			}

			push @{$template_data_ref->{sections}}, {%$team_section_ref};
		}

		# Contributor section
		my $display_barcode = $user_ref->{display_barcode} || remove_tags_and_quote(single_param('display_barcode'));
		my $edit_link = $user_ref->{edit_link} || remove_tags_and_quote(single_param('edit_link'));
		my $contributor_section_ref = {
			id => "contributor_settings",
			name => lang("contributor_settings") . " (" . lang("optional") . ")",
			description => "contributor_settings_description",
			fields => [
				{
					field => "display_barcode",
					type => "checkbox",
					label => display_icon("barcode") . lang("display_barcode_in_search"),
					value => $display_barcode && "on",
				},
				{
					field => "edit_link",
					type => "checkbox",
					label => display_icon("edit") . lang("edit_link_in_search"),
					value => $edit_link && "on",
				},
			]
		};

		push @{$template_data_ref->{sections}}, {%$contributor_section_ref};

		# Admin section
		if ($request_ref->{admin}) {
			my $administrator_section_ref = {
				id => "administrator",
				name => "Administrator fields",
				fields => []
			};
			push @{$administrator_section_ref->{fields}},
				{
				field => "org",
				label => lang("organization"),
				};
			push @{$administrator_section_ref->{fields}},
				{
				field => "crm_user_id",
				label => lang("crm_user_id"),
				};
			foreach my $group (@user_groups) {
				push @{$administrator_section_ref->{fields}},
					{
					field => "user_group_" . $group,
					label => lang("user_group_" . $group) . " " . lang("user_group_" . ${group} . "_description"),
					type => "checkbox",
					value => $user_ref->{$group},
					};
			}
			push @{$template_data_ref->{sections}}, {%$administrator_section_ref};
		}
	}

	if ((defined $user_ref->{org}) and ($user_ref->{org} ne "")) {

		$template_data_ref->{accepted_organization} = $user_ref->{org};
	}
	elsif ( (defined $options{product_type})
		and ($options{product_type} eq "food")
		and (defined $user_ref->{requested_org})
		and ($user_ref->{requested_org} ne ""))
	{
		my $requested_org_ref = retrieve_org($user_ref->{requested_org});
		$template_data_ref->{requested_org_ref} = $requested_org_ref;
		$template_data_ref->{org_name} = sprintf(lang("add_user_existing_org"), org_name($requested_org_ref) // '');
		$template_data_ref->{teams_flag}
			= not((defined $server_options{private_products}) and ($server_options{private_products}));
	}

	# Add labels, types, descriptions, notes and existing values for all fields
	foreach my $section_ref (@{$template_data_ref->{sections}}) {

		# Descriptions and notes for sections
		if (defined $section_ref->{id}) {
			if ($section_ref->{description}) {
				$section_ref->{description} = lang($section_ref->{description});
			}
			if ($section_ref->{note}) {
				$section_ref->{note} = lang($section_ref->{note});
			}
		}

		foreach my $field_ref (@{$section_ref->{fields}}) {

			my $field = $field_ref->{field};

			# Default to text field
			if (not defined $field_ref->{type}) {
				$field_ref->{type} = "text";
			}

			# id to use for lang() strings
			my $field_lang_id = $field;

			if (not defined $field_ref->{value}) {
				$field_ref->{value} = $user_ref->{$field};
			}

			# Label
			if (not defined $field_ref->{label}) {
				$field_ref->{label} = lang($field_lang_id);
			}

			if (   ((defined $user_ref->{pro}) and ($user_ref->{pro}))
				or (($server_options{producers_platform}) and ($type eq "add")))
			{
				if (($section_ref->{id} eq "professional") and $field_ref->{type} eq "checkbox") {
					$field_ref->{value} = "on";
				}
			}
		}
	}

}

elsif ($action eq 'process') {

	if ($request_ref->{is_spam}) {
		# spam: do not create or update the user, but display the same page as if we did
		$log->info("user form - spam, user not created or updated", {userid => $user_ref->{userid}})
			if $log->is_info();
	}
	elsif (($type eq 'add') or ($type =~ /^edit/)) {
		ProductOpener::Users::process_user_form($type, $user_ref, $request_ref);
	}
	elsif (get_oidc_implementation_level() < 5 and $type eq 'delete') {
		# Keep legacy method until we have moved account management to Keycloak
		ProductOpener::Users::delete_user($user_ref);
	}

	if ($type eq 'add') {

		$template_data_ref->{user_requested_org} = $user_ref->{requested_org};

		# At OIDC level 2 and above, requested org processing happens later via Redis/Minion,
		# so the org may not exist yet when we render the signup result page.
		if (get_oidc_implementation_level() < 2) {
			my $requested_org_ref = retrieve_org($user_ref->{requested_org});
			$template_data_ref->{add_user_existing_org}
				= sprintf(lang("add_user_existing_org"), org_name($requested_org_ref) // '');
		}

		$template_data_ref->{user_org} = $user_ref->{org};

		my $pro_url = $request_ref->{producers_platform_url};
		$template_data_ref->{add_user_pro_url} = sprintf(lang("add_user_you_can_edit_pro_promo"), $pro_url);

		$template_data_ref->{add_user_you_can_edit} = sprintf(lang("add_user_you_can_edit"), lang("get_the_app_link"));
		$template_data_ref->{add_user_join_the_project}
			= sprintf(lang("add_user_join_the_project"), $options{site_name});
	}

}

$template_data_ref->{debug} = $debug;
$template_data_ref->{userid} = $userid;
$template_data_ref->{type} = $type;
$template_data_ref->{crm_contact_url} = get_contact_url($user_ref);
$template_data_ref->{org_url} = ($user_ref->{org} ? "/cgi/org.pl?type=edit&orgid=$user_ref->{org}" : '');

if (($type eq "edit_owner") and ($action eq "process")) {
	$log->info("redirecting to / after changing owner", {}) if $log->is_info();

	my $r = shift;
	# The owner can have been cleared: fall back on the site root instead of redirecting to /org/
	my $location
		= (defined $User{pro_moderator_owner} and $User{pro_moderator_owner} ne "")
		? "/org/$User{pro_moderator_owner}"
		: "/";
	$r->headers_out->set(Location => $location);
	$r->status(302);
	return 302;
}
else {
	$log->debug("user form - template data", {template_data_ref => $template_data_ref}) if $log->is_debug();

	process_template('web/pages/user_form/user_form_page.tt.html', $template_data_ref, \$html, $request_ref)
		or $html = "<p>" . $tt->error() . "</p>";
	process_template('web/pages/user_form/user_form.tt.js', $template_data_ref, \$js, $request_ref);

	$request_ref->{initjs} .= $js;

	$request_ref->{title} = lang($type . '_user_' . $action);
	$request_ref->{content_ref} = \$html;
	display_page($request_ref);
}
