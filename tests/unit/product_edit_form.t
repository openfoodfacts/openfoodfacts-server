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
# Product Opener is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU Affero General Public License for more details.
#
# You should have received a copy of the GNU Affero General Public License
# along with Product Opener. If not, see <https://www.gnu.org/licenses/>.

use ProductOpener::PerlStandards;

use Test2::V0;

use ProductOpener::Display qw/process_template/;
use ProductOpener::Nutrition qw/apply_default_nutrition_input_sets/;

# The nutrition section of the product edit form is displayed only for products for which
# the nutrition feature is enabled (e.g. food products), or for products that already have
# nutrition data, so that contributors can delete it.
# Both flags are computed for the product (and not for the site) in cgi/product_multilingual.pl,
# as the producers platform can host products of different types.

sub render_product_edit_form ($nutrition_feature_enabled, $product_has_nutrition_data = 0, $legacy_packaging = undef) {

	my $html = '';
	my $template_data_ref = {
		errors_index => -1,
		input_sets => {},
		pers => [],
		nutrition_feature_enabled => $nutrition_feature_enabled,
		product_has_nutrition_data => $product_has_nutrition_data,
		display_field_packaging_legacy => $legacy_packaging,
	};
	my $request_ref = {lc => 'en'};

	ok(
		process_template(
			'web/pages/product_edit/product_edit_form_display.tt.html',
			$template_data_ref, \$html, $request_ref
		),
		"render the product edit form (nutrition feature: $nutrition_feature_enabled, "
			. "product has nutrition data: $product_has_nutrition_data)"
	);

	return $html;
}

# Products with the nutrition feature (e.g. food products)
my $food_form = render_product_edit_form(1);
like($food_form, qr{href="#nutrition"}, 'food edit form includes the nutrition navigation link');
like($food_form, qr{<section class="card fieldset" id="nutrition">}, 'food edit form includes the nutrition section');

# Products without the nutrition feature (e.g. beauty products)
my $beauty_form = render_product_edit_form(0);
unlike($beauty_form, qr{href="#nutrition"}, 'beauty edit form excludes the nutrition navigation link');
unlike($beauty_form, qr{id="nutrition"}, 'beauty edit form excludes the nutrition section');

my $beauty_form_with_nutrition_data = render_product_edit_form(0, 1);
like($beauty_form_with_nutrition_data,
	qr{href="#nutrition"},
	'beauty edit form includes the nutrition navigation link when the product has nutrition data');
like(
	$beauty_form_with_nutrition_data,
	qr{<section class="card fieldset" id="nutrition">},
	'beauty edit form includes the nutrition section when the product has nutrition data'
);
# The "no nutrition data" checkbox is the only way to delete the data of those products
like($beauty_form_with_nutrition_data,
	qr{name="no_nutrition_data"},
	'beauty edit form includes the no nutrition data checkbox when the product has nutrition data');

# Products without legacy packaging field do not render the packaging input
my $form_without_legacy_packaging = render_product_edit_form(1, 0, undef);
unlike($form_without_legacy_packaging,
	qr{name="packaging"}, 'edit form excludes legacy packaging input when display_field_packaging_legacy is not set');

# Products with legacy packaging field render the packaging input
my $legacy_packaging_html = '<input type="text" name="packaging" id="packaging" value="legacy-box" />';
my $form_with_legacy_packaging = render_product_edit_form(1, 0, $legacy_packaging_html);
like($form_with_legacy_packaging, qr{name="packaging"},
	'edit form includes legacy packaging input when display_field_packaging_legacy is provided');
like($form_with_legacy_packaging, qr{legacy-box}, 'edit form includes legacy packaging value');

subtest 'apply_default_nutrition_input_sets' => sub {
	my $needs_prepared = 0;
	my $mock_nutrition = mock 'ProductOpener::Nutrition' => (
		override => [
			get_default_per_for_product => sub {
				return '100g';
			},
			has_category_that_should_have_prepared_nutrition_data => sub {
				return $needs_prepared;
			},
		]
	);

	my $product_ref = {code => '123456'};

	# Issue #14427: serving-only as_sold data must not re-enable 100g
	my %serving_only = (as_sold => {serving => {shown => 1}});
	apply_default_nutrition_input_sets(\%serving_only, $product_ref);
	is(
		\%serving_only,
		{as_sold => {serving => {shown => 1}}},
		'as_sold serving-only input set does not force-enable default 100g'
	);

	# Empty input_sets gets default as_sold 100g column
	my %empty_sets = ();
	apply_default_nutrition_input_sets(\%empty_sets, $product_ref);
	is(\%empty_sets, {as_sold => {'100g' => {shown => 1}}}, 'empty input_sets enables default as_sold 100g');

	# Prepared category with serving-only as_sold keeps serving-only and adds default prepared
	$needs_prepared = 1;
	my %prepared_cat_serving = (as_sold => {serving => {shown => 1}});
	apply_default_nutrition_input_sets(\%prepared_cat_serving, $product_ref);
	is(
		\%prepared_cat_serving,
		{
			as_sold => {serving => {shown => 1}},
			prepared => {'100g' => {shown => 1}},
		},
		'prepared category adds default prepared column without re-enabling as_sold 100g'
	);

	# Existing prepared data with missing as_sold adds default as_sold
	$needs_prepared = 0;
	my %prepared_only = (prepared => {'100g' => {shown => 1}});
	apply_default_nutrition_input_sets(\%prepared_only, $product_ref);
	is(
		\%prepared_only,
		{
			as_sold => {'100g' => {shown => 1}},
			prepared => {'100g' => {shown => 1}},
		},
		'prepared-only input_sets enables default as_sold 100g'
	);
};

done_testing();
