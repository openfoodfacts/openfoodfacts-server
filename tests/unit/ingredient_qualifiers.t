use ProductOpener::PerlStandards;
use Test2::V0;
use ProductOpener::Ingredients qw(parse_ingredients_text_service extract_ingredients_from_text);

sub parse ($text) {
	my $product = {lc => 'fr', ingredients_text => $text};
	parse_ingredients_text_service($product, {}, []);
	return $product->{ingredients};
}

for my $case (
	["sous-produits d'origine végétale", 'en:derivatives-of-vegetable-origin'],
	["sous produits d'origine végétale", 'en:derivatives-of-vegetable-origin'],
	['sous-produits d’origine végétale', 'en:derivatives-of-vegetable-origin'],
	['protéines végétales', 'en:plant-protein', undef, 'en:vegan'],
	['extraits de protéines végétales', 'en:plant-protein', 'en:extract', 'en:vegan'],
	['protéines végétales bio', 'en:plant-protein', undef, 'en:organic, en:vegan'],
	['extraits de protéines végétales bio', 'en:plant-protein', 'en:extract', 'en:organic, en:vegan'],
	['protéines végétales origine France', 'en:plant-protein', undef, 'en:vegan', 'en:france'],
	[
		"sous-produits d'origine végétale origine France", 'en:derivatives-of-vegetable-origin', undef, undef,
		'en:france'
	],
	[
		'extraits de protéines végétales bio origine France',
		'en:plant-protein', 'en:extract', 'en:organic, en:vegan', 'en:france'
	],
	["sous-produits d'origine végétale bio", 'en:derivatives-of-vegetable-origin', undef, 'en:organic'],
	[
		'protéines végétales*. (*) ingrédients issus de l’agriculture biologique.', 'en:plant-protein',
		undef, 'en:organic, en:vegan'
	],
	)
{
	my ($text, $id, $processing, $labels, $origin) = @$case;
	my $ingredients = parse($text);
	is(scalar @$ingredients, 1, "$text is one ingredient");
	is($ingredients->[0]{id}, $id, "$text retains its specific identity");
	is($ingredients->[0]{processing}, $processing, "$text retains its processing");
	is($ingredients->[0]{labels}, $labels, "$text retains its labels");
	is($ingredients->[0]{origins}, $origin, "$text retains its geographic origin") if defined $origin;
}

my $children = parse("sous-produits d'origine végétale bio (protéines végétales 4%)");
is($children->[0]{id}, 'en:derivatives-of-vegetable-origin', 'parent keeps its identity');
is($children->[0]{ingredients}[0]{id}, 'en:plant-protein', 'child keeps its identity');
is($children->[0]{ingredients}[0]{percent}, 4, 'child keeps its percentage');
is($children->[0]{ingredients}[0]{labels}, 'en:vegan', 'parent organic label does not leak into child');

for my $case (
	['huiles végétales (tournesol, colza, maïs)', 'en:vegetable-oil', qw(en:sunflower-oil en:colza-oil en:corn-oil)],
	[
		'huiles végétales (olive, noisette, sésame, argan)',
		'en:vegetable-oil',
		qw(en:olive-oil en:hazelnut-oil en:sesame-oil en:argan-oil)
	],
	['protéines végétales (blé, pois, maïs)', 'en:plant-protein', qw(en:wheat-protein en:pea-protein en:corn-protein)],
	['extraits végétaux (citron, carotte)', 'en:vegetable-extract', qw(en:lemon-extract en:carrot-extract)],
	)
{
	my ($text, $parent_id, @child_ids) = @$case;
	my $parent = parse($text)->[0];
	is($parent->{id}, $parent_id, "$text keeps its plant identity");
	is([map {$_->{id}} @{$parent->{ingredients}}], \@child_ids, "$text children compose with its generic name");
}

# An allergen after a "from", "of" or "contains" word is an allergen indication, not a sub-ingredient
for my $case (
	['en', 'whey powder (from milk)', 'en:whey-powder', 'en:milk'],
	['en', 'lactose (from milk)', 'en:lactose', 'en:milk'],
	['pl', 'serwatka w proszku (z mleka)', 'en:whey-powder', 'en:milk'],
	['da', 'vallepulver (af MÆLK)', 'en:whey-powder', 'en:milk'],
	['sv', 'vasslepulver (från mjölk)', 'en:whey-powder', 'en:milk'],
	['de', 'Molkenpulver (aus Milch)', 'en:whey-powder', 'en:milk'],
	# a "from" word that ends with an apostrophe is directly followed by the allergen
	['it', "tuorlo (dall'uovo)", 'en:egg-yolk', 'en:eggs'],
	)
{
	my ($lc, $text, $parent_id, $allergen_id) = @$case;
	my $product = {lc => $lc, ingredients_text => $text};
	parse_ingredients_text_service($product, {}, []);
	my $parent = $product->{ingredients}[0];
	is($parent->{id}, $parent_id, "$text keeps its parent");
	is($parent->{ingredients}, undef, "$text has no sub-ingredient");
	like($product->{allergens_from_ingredients}, qr/$allergen_id/, "$text: $allergen_id is an allergen");
}

# A sub-ingredient after a "from" word that tells the ingredients analysis more than the parent is kept
for my $case (
	# lecithin is maybe vegetarian, soy lecithin is vegetarian
	['pl', 'cukier, lecytyna (z soi)', 'en:soya', 'en:vegetarian'],
	# vegetable oil may contain palm oil, soy oil does not
	['en', 'sugar, vegetable oil (from soya)', 'en:soya', 'en:palm-oil-free'],
	# lecithin is maybe vegan, egg lecithin is not vegan
	['en', 'sugar, lecithin (from egg)', 'en:egg', 'en:non-vegan'],
	)
{
	my ($lc, $text, $child_id, $analysis_tag) = @$case;
	my $product = {lc => $lc, ingredients_text => $text};
	extract_ingredients_from_text($product);
	my $parent = $product->{ingredients}[1];
	is($parent->{ingredients}[0]{id}, $child_id, "$text: child is $child_id");
	ok((grep {$_ eq $analysis_tag} @{$product->{ingredients_analysis_tags}}), "$text is $analysis_tag")
		or diag("ingredients_analysis_tags: @{$product->{ingredients_analysis_tags}}");
}

# Parents still compose with their children
for my $case (
	# a "from" word before a non-allergen still lets the parent compose with its child
	['en', 'starch (from wheat)', 'en:starch', 'en:wheat-starch'],
	# a more specific parent can still refine a broader child
	['nl', 'E500i (e500)', 'en:e500i', 'en:e500i'],
	# category parents still compose with their children
	['en', 'vegetable oil (palm, rapeseed)', 'en:vegetable-oil', 'en:palm-oil'],
	['fr', 'jus (pomme)', 'en:juice', 'en:apple-juice'],
	)
{
	my ($lc, $text, $parent_id, $child_id) = @$case;
	my $product = {lc => $lc, ingredients_text => $text};
	parse_ingredients_text_service($product, {}, []);
	my $parent = $product->{ingredients}[0];
	is($parent->{id}, $parent_id, "$text keeps its parent");
	is($parent->{ingredients}[0]{id}, $child_id, "$text: child is $child_id");
}

for my $case (
	['lait origine France', 'en:milk', 'en:france'],
	['lait entier origine France', 'en:whole-milk', 'en:france'],
	['viande bovine origine France', 'en:beef-meat', 'en:france'],
	['miel origine Espagne', 'en:honey', 'en:spain'],
	)
{
	my ($text, $id, $origin) = @$case;
	my $ingredients = parse($text);
	is($ingredients->[0]{id}, $id, "$text is not turned into an origin-specific name");
	is($ingredients->[0]{origins}, $origin, "$text keeps its geographic origin");
}

my $ordinary = parse("tomates bio (origine Italie), huile d'olive (origine Espagne)");
is([map {$_->{origins}} @$ordinary], ['en:italy', 'en:spain'], 'geographic origins still attach to ingredients');
is($ordinary->[0]{labels}, 'en:organic', 'ordinary organic labels are retained');

my $product = {lc => 'fr', ingredients_text => 'extraits de protéines végétales', nutrition => {}};
extract_ingredients_from_text($product);
is($product->{ingredients}[0]{vegan}, 'yes', 'plant protein retains its vegan property');
is($product->{ingredients}[0]{vegetarian}, 'yes', 'plant protein retains its vegetarian property');

my $emulsifier = {
	lc => 'fr',
	ingredients_text => "mono- et diglycérides d'acides gras d'origine végétale",
	nutrition => {},
};
extract_ingredients_from_text($emulsifier);
is($emulsifier->{ingredients}[0]{vegan}, 'yes', 'explicit vegetable origin survives a specific taxonomy identity');
is($emulsifier->{ingredients}[0]{vegetarian}, 'yes', 'explicit vegetable origin retains vegetarian information');

my $mixed = {
	lc => 'fr',
	ingredients_text => "sucre, mono- et diglycérides d'acides gras d'origine végétale ou animale, sel",
	nutrition => {},
};
extract_ingredients_from_text($mixed);
is([map {$_->{id}} @{$mixed->{ingredients}}], ['en:sugar', 'en:e471', 'en:salt'], 'a mixed origin keeps the name');
is($mixed->{ingredients}[1]{labels}, undef, 'a mixed plant and animal origin is not a vegan label');
isnt($mixed->{ingredients}[1]{vegan}, 'yes', 'a mixed plant and animal origin is not a vegan claim');
is($mixed->{ingredients}[1]{origins}, undef, 'a mixed plant and animal origin is not a geographic origin');

my $animal = parse("riz, sous-produits d'origine animale 4%, gélatine d'origine animale");
is([map {$_->{id}} @$animal], ['en:rice', 'en:animal-derivatives', 'en:e428'],
	'an animal origin stays in a known name');
is($animal->[1]{origins}, undef, 'an animal origin kept in the name is not repeated as an origin');
is($animal->[2]{origins}, 'fr:animale', 'an animal origin outside a known name is kept as an origin');
is(parse("riz, gélatine d'origine animale origine France, sel")->[1]{origins},
	'en:france', 'an animal origin does not replace a geographic origin');

my $inline = {lc => 'fr', ingredients_text => 'huile végétale origine France et gélatine', nutrition => {}};
extract_ingredients_from_text($inline);
is($inline->{ingredients}[0]{vegan}, 'yes', 'a plant name keeps its claim');
is($inline->{ingredients}[1]{vegan}, 'no', 'a plant claim does not reach the next ingredient');
is($inline->{ingredients}[1]{origins}, undef, 'an inline origin does not reach the next ingredient');

is(scalar @{parse(join(' et ', ('huile végétale') x 40))},
	40, 'a long coordinated list of plant names keeps every name');

for my $text ("huile d'origine végétale ou animale", "lécithine d'origine végétale ou animale, sel") {
	is(parse($text)->[0]{labels}, undef, "$text states an origin, not a diet");
}

for my $text ('colorant végétal', 'extraits végétaux', 'bouillon végétal') {
	my $kept = {lc => 'fr', ingredients_text => $text, nutrition => {}};
	extract_ingredients_from_text($kept);
	is($kept->{ingredients}[0]{vegan}, 'yes', "$text keeps what its dietary word claims");
}

my $broth = parse('bouillon de légumes bio (sel, farine de riz, légumes, huile de tournesol)')->[0];
is($broth->{id}, 'en:vegetable-broth', 'the broth keeps its identity');
is(
	[map {$_->{id}} @{$broth->{ingredients}}],
	[qw(en:salt en:rice-flour en:vegetable en:sunflower-oil)],
	'a child that only gives the generic name back is not turned into its parent'
);

done_testing;
