#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
use Log::Any::Adapter 'TAP';
#use Log::Any::Adapter 'TAP', filter => "none";

use ProductOpener::Tags qw/canonicalize_taxonomy_tag exists_taxonomy_tag init_emb_codes is_a/;
use ProductOpener::Ingredients qw/extract_ingredients_from_text/;

init_emb_codes();

# dummy product for testing

my @tests = (
	[{lc => "en", ingredients_text => "guajillo chili"}, ["en:guajillo-chili"]],
	[{lc => "en", ingredients_text => "guajillo chilli pepper"}, ["en:guajillo-chili"]],
	[{lc => "en", ingredients_text => "guajillo pepper"}, ["en:guajillo-chili"]],
	[{lc => "en", ingredients_text => "guajillo chile"}, ["en:guajillo-chili"]],
	[{lc => "en", ingredients_text => "guajillo chili pepper"}, ["en:guajillo-chili"]],
	[{lc => "en", ingredients_text => "sugar and water"}, ["en:sugar", "en:water"],],
	[{lc => "en", ingredients_text => "something and something else"}, ["en:something and something else",],],
	[
		{lc => "en", ingredients_text => "apple juice, water and sugar. May contain celery, mustard and gluten."},
		["en:apple-juice", "en:water", "en:sugar"],
	],

	[{lc => "fr", ingredients_text => "lait demi-écrémé 67%"}, ["en:semi-skimmed-milk"]],
	[
		{lc => "fr", ingredients_text => "Saveur vanille : lait demi-écrémé 77%, sucre"},
		["fr:Saveur vanille", "en:sugar", "en:semi-skimmed-milk"],
	],
	[{lc => "fr", ingredients_text => "lécithine de soja"}, ["en:soya-lecithin",],],
	[{lc => "fr", ingredients_text => "sel et épices"}, ["en:salt", "en:spice"],],
	[{lc => "fr", ingredients_text => "cire d'abeille blanche et jaune"}, ["en:e901",],],
	[{lc => "fr", ingredients_text => "viande de porc 50% du poids total"}, ["en:pork-meat"],],
	[{lc => "fr", ingredients_text => "arôme naturel"}, ["en:natural-flavouring"],],
	[
		{lc => "fr", ingredients_text => "arôme naturel de pomme avec d'autres arômes naturels"},
		["fr:arome-naturel-de-pomme-avec-autres-aromes-naturels"],
	],
	[
		{
			lc => "fr",
			ingredients_text =>
				"Eau minérale naturelle Volvic (96%), sucre (3,7%), acidifiant : acide citrique, arôme naturel​, extraits de thé (0,02%)"
		},
		["en:volvic-natural-mineral-water", "en:sugar", "en:e330", "en:natural-flavouring", "en:tea-extract",],
	],
	[
		{
			lc => "fr",
			ingredients_text => "jus de pomme, eau, sucre. Traces possibles de céleri, moutarde et gluten."
		},
		["en:apple-juice", "en:water", "en:sugar"],
	],
	[
		{lc => "fr", ingredients_text => "100 % semoule de BLE dur de qualité supérieure, Traces de moutarde"},
		["en:superior-quality-durum-wheat-semolina"],
	],
	[
		{
			lc => "fr",
			ingredients_text => "100 % semoule de BLE dur de qualité supérieure Traces éventuelles d'oeufs"
		},
		["en:superior-quality-durum-wheat-semolina",],
	],
	[{lc => "fr", ingredients_text => "Eau. Traces possibles d'oeuf et de moutarde"}, ["en:water"],],
	[
		{
			lc => "fr",
			ingredients_text => "jus de pomme, eau, sucre, Traces possibles d'oeuf, de moutarde et gluten."
		},
		["en:apple-juice", "en:water", "en:sugar"],
	],
	[{lc => "fr", ingredients_text => "Traces de moutarde"}, [],],

	[{lc => "es", ingredients_text => "Quinoa"}, ["en:quinoa",],],
	[{lc => "es", ingredients_text => "aromas y antioxidante: ácido cítrico"}, ["en:flavouring", "en:e330",],],
	[{lc => "es", ingredients_text => "aromas y antioxidante"}, ["en:flavouring", "en:antioxidant",],],
	[{lc => "es", ingredients_text => "manzanas 10% y naranjas 5%"}, ["en:apple", "en:orange",],],
	[
		{
			lc => "es",
			ingredients_text =>
				"sal y acidulante (ácido cítrico). Puede contener trazas de cacahuete, huevo y frutos de cáscara."
		},
		["en:salt", "en:e330"],
	],

	[{lc => "fi", ingredients_text => "valkosipuli ja suola"}, ["en:garlic", "en:salt",],],
	[
		{
			lc => "fi",
			ingredients_text =>
				"Sokeri, Mausteet, Hapettumisenestoaine (Askorbiinihappo), Säilöntäaine (Natriumnitriitti). Saattaa sisältää pieniä määriä sinappi ja selleri"
		},
		["en:sugar", "en:spice", "en:e300", "en:e250"],
	],
	[{lc => "fi", ingredients_text => "Aspartaami ja Asesulfaami K"}, ["en:e951", "en:e950"],],
	[
		{lc => "fi", ingredients_text => "Värit (Punajuuriväri, Paprikauute, Kurkumiini)"},
		["en:e162", "en:e160c", "en:e100"],
	],
	[
		{lc => "fi", ingredients_text => "Vitamiinit (A, B2, B12, C, D2)"},
		["en:vitamins", "en:vitamin-a", "en:e101i", "en:vitamin-b12", "en:vitamin-c", "en:ergocalciferol"],
	],

	[{lc => "it", ingredients_text => "sale e spezie"}, ["en:salt", "en:spice"],],
	[{lc => "it", ingredients_text => "Puo contenere tracce di frutta a guscio, sesamo, soia e uova"}, [],],

	[
		{
			lc => "de",
			ingredients_text =>
				"Zucker, Gewürze, Antioxidations-mittel: Ascorbinsäure, Konservierungsstoff: Natriumnitrit. Kann Spuren von Senf und Sellerie enthalten."
		},
		["en:sugar", "en:spice", "en:e300", "en:e250"],
	],

	[
		{
			lc => "fr",
			ingredients_text =>
				"Lait de vache pasteurisé (origine: France), crème pasteurisée (origine France), sel (origine UE), ferments."
		},
		['en:cow-s-milk', 'en:cream', 'en:salt', 'en:ferment'],
	],
	[{lc => "en", ingredients_text => "Organically grown green tea"}, ["en:green-tea"],],
	[
		{lc => "fr", ingredients_text => "Céleri - rave, choux - fleurs, béta - carotène"},
		["en:celeriac", "en:cauliflower", "en:e160ai"],
	],
	[{lc => "fr", ingredients_text => "Pâte de cacao de Madagascar, café"}, ["en:cocoa-paste", "en:coffee"]],
	[{lc => "es", ingredients_text => "Vinagre, chile rojo y sal."}, ["en:vinegar", "en:red-chili-pepper", "en:salt"]],
	[
		{
			lc => "fr",
			ingredients_text =>
				"Farine de blé 56 g* ; beurre concentré 25 g* (soit 30 g* en beurre reconstitué); sucre 22 g* ; œufs frais 2 g"
		},
		["en:wheat-flour", "en:butterfat", "en:sugar", "en:fresh-egg"],
	],
	[
		{
			lc => "fr",
			ingredients_text =>
				"Farine de blé 60%. Les pourcentages sont exprimés sur le produit avant cuisson. Sucre 40% (% exprimé sur la pâte)"
		},
		["en:wheat-flour", "en:sugar"],
	],
	[{lc => "fr", ingredients_text => "Artichaut coupé"}, ["en:artichoke"],],
	[{lc => "fr", ingredients_text => "Artichaut coupe"}, ["en:artichoke"],],
	[{lc => "fr", ingredients_text => "Banane cuite"}, ["en:banana"],],
	[{lc => "fr", ingredients_text => "Banane coupée cuite"}, ["en:banana"],],
	[{lc => "fr", ingredients_text => "Fromage étrange à pâte cuite"}, ["fr:Fromage étrange à pâte cuite"],],
	[{lc => "fr", ingredients_text => "Banane coupée et cuite au naturel"}, ["en:banana"],],
	[{lc => "fr", ingredients_text => "Lamelles de bananes déshydratées"}, ["en:banana"],],
	[
		{
			lc => "fr",
			ingredients_text =>
				"émincé de filet de poulet traité en salaison cuit rôti, Pourcentages exprimés sur les pâtes alimentaires aux oeufs "
		},
		["fr:filet-de-poulet-traite-en-salaison-cuit"],
	],
	[{lc => "fr", ingredients_text => "sucre 22g**"}, ["en:sugar"],],

	# [ { lc => "de", ingredients_text => "Wasser, Kohlensäure, Farbstoff Zuckerkulör E 150d, Süßungsmittel Aspartam* und Acesulfam-K, Säuerungsmittel Phosphorsäure und Citronensäure, Säureregulator Natriumcitrat, Aroma Koffein, Aroma. enthält eine Phenylalaninquelle"}, [ "en:sugar" ], ],
	[
		{
			lc => "de",
			ingredients_text =>
				"Wasser, Kohlensäure, Süßungsmittel Aspartam* und Acesulfam-K. *enthält eine Phenylalaninquelle"
		},
		["en:water", "en:carbonic-acid", "en:e951", "en:e950"],
	],
	[{lc => "de", ingredients_text => "Aspartam und Acesulfam-K"}, ["en:e951", "en:e950"],],
	[
		{lc => "de", ingredients_text => "Farbstoffe (Betenrot, Paprikaextrakt, Kurkumin)"},
		["en:e162", "en:e160c", "en:e100"],
	],

	[{lc => "fr", ingredients_text => "graisse végétale bio (colza)"}, ["en:vegetable-fat", "en:colza-oil"]],

	[{lc => "fr", ingredients_text => "lait cru de lapin"}, ["fr:lait cru de lapin"]],
	[
		{lc => "fr", ingredients_text => "aubergine crue, dés de jambon cru coupés, jambon de montagne cru"},
		["en:aubergine", "en:raw-ham", "fr:jambon de montagne cru"]
	],
	[
		{lc => "en", ingredients_text => "raw cane sugar, raw bananas, raw sliced tomatoes, cooked raw sugar"},
		["en:unrefined-cane-sugar", "en:banana", "en:tomato", "en:unrefined-sugar"]
	],

	[
		{lc => "en", ingredients_text => "vegetable oil (coconut & rapeseed)"},
		["en:vegetable-oil", "en:coconut-oil", "en:rapeseed-oil"]
	],

	[{lc => "fr", ingredients_text => "amidon de blé. traces de _céleri_."}, ["en:wheat-starch"]],

	[
		{
			lc => "fr",
			ingredients_text => "Fraises. Contient du lait et des noix. Peut contenir : crustacés, céleri et moutarde."
		},
		["en:strawberry"]
	],
	[
		{
			lc => "en",
			ingredients_text => "Apples. Contains: milk, nuts and mustard. May contains traces of celery."
		},
		["en:apple"]
	],

	# Currently "Kann [allergens] enthalten" is not supported
	# [ { lc => "de", ingredients_text => "Paprikaextrakt. Kann Haselnüsse, Mandeln enthalten."}, ["en:e160c"]],

	# issue with "Organic 100% juice" being turned into the en:pure-juice label
	# and all sub-ingredients being discarded
	[
		{lc => "en", ingredients_text => "Organic 100% juice (organic pear, organic apple), natural flavor."},
		['en:juice', 'en:natural-flavouring', 'en:pear-juice', 'en:apple-juice']
	],
	[{lc => "en", ingredients_text => "au jus (beef stock, water)"}, ['en:au jus', 'en:beef-broth', 'en:water']],
	# pure juice is a label, and currently not an ingredient
	# it makes the sub ingredients being discarded
	# recognize unknown ingredients that are labels as labels only if they
	# don't have sub-ingredients
	[{lc => "en", ingredients_text => "pure juice (orange juice)"}, ['en:pure juice', 'en:orange-juice']],
	# using vegan in case we add "pure juice" as an ingredient at some point
	[{lc => "en", ingredients_text => "vegan (orange juice)"}, ['en:orange-juice']],

	# Spanish and is "e" before "i" or "hi"
	[{lc => "es", ingredients_text => "agua de coco e hielo"}, ['en:coconut-water', 'en:ice']],

	# Additive number + name
	[{lc => "fr", ingredients_text => "acide citrique E330"}, ["en:e330"]],
	[{lc => "fr", ingredients_text => "E330 acide citrique"}, ["en:e330"]],
	[{lc => "en", ingredients_text => "E-330 citric acid"}, ["en:e330"]],
	# citric acid E-330 does not work, as "acid" is an additive class
	# and it currently gets turned into citric acid: E-330
	# (which is not that bad)
	#[ { lc => "en", ingredients_text => "citric acid E-330"} , ["en:e330"]],
	[{lc => "en", ingredients_text => "tartrazine E-102"}, ["en:e102"]],
	# caramel: e150, match e150c
	[{lc => "es", ingredients_text => "caramelo E-150c"}, ["en:e150c"]],
	# mismatch between name and number
	[{lc => "fr", ingredients_text => "acide citrique E120"}, ["fr:acide citrique e120"]],

	# removal of "allergy advice..." in %ignore_regexps
	[
		{
			lc => "en",
			ingredients_text => "salt, spice. allergy advice! for allergens, see ingredients in bold, water."
		},
		['en:salt', 'en:spice', 'en:water']
	],
	[
		{
			lc => "en",
			ingredients_text =>
				"salt, spice. allergy advice: for allergens, see ingredients in bold. May contain traces of nuts."
		},
		['en:salt', 'en:spice']
	],
	[
		{
			lc => "en",
			ingredients_text =>
				"salt, spice. allergen advice: for allergens including cereals containing gluten, see ingredients in bold. May contain traces of nuts."
		},
		['en:salt', 'en:spice']
	],
	[
		{
			lc => "fr",
			ingredients_text =>
				"sucre, lécithine de soja, sel. Allergènes : voir les ingrédients en gras. Traces éventuelles de gluten et de fruits à coque."
		},
		['en:sugar', 'en:soya-lecithin', 'en:salt']
	],

	[{lc => "nl", ingredients_text => "romano"}, ['nl:romano']],

	# MSC
	[
		{lc => "fr", ingredients_text => "72% saumon MSC, colin d'Alaska certifié MSC, Cabillaud labellisé MSC"},
		['en:salmon', 'en:alaska-pollock', 'en:cod']
	],
	[{lc => "fr", ingredients_text => "poisson ascorbique"}, ["fr:poisson ascorbique"],],
	# AOP
	[{lc => "fr", ingredients_text => "piment d'Espelette AOP"}, ["en:espelette-chili-pepper"],],

	# palm oil false negative
	[
		{
			lc => "fr",
			ingredients_text => "huiles végétales non hydrogénées (huile de palme certifiée durable, huile de colza)"
		},
		['en:non-hydrogenated-vegetable-oils', 'en:palm-oil', 'en:colza-oil']
	],
	[{lc => "fr", ingredients_text => "huile de palme certifiée durable"}, ['en:palm-oil']],
	[{lc => "fr", ingredients_text => "huile de palme RSPO"}, ['en:palm-oil']],
	# label synonyms that are part of the name of an ingredient
	[
		{lc => "fr", ingredients_text => "colorants : charbon végétal, extraits végétaux à pouvoir colorant (curcuma)"},
		['en:e153', 'fr:extraits-vegetaux-a-pouvoir-colorant', 'en:turmeric']
	],
	[
		{lc => "fr", ingredients_text => "huile de palme biologique, farine de blé bio"},
		['en:palm-oil', 'en:wheat-flour']
	],
	# processing or end of the name of the ingredient after the closing parenthesis
	[
		{
			lc => "fr",
			ingredients_text =>
				"sucre, cacao maigre (11 % de beurre de cacao) en poudre (20%), cacahuètes (arachides) grillées*, oignons (France) émincés 5%, chocolat (sucre, cacao) noir. *issu de l'agriculture biologique"
		},
		[
			'en:sugar', 'en:fat-reduced-cocoa-powder', 'en:roasted-peanut', 'en:onion',
			'en:dark-chocolate', 'en:cocoa-butter', 'en:sugar', 'en:cocoa'
		]
	],
	[{lc => "fr", ingredients_text => "Sulfate de cuivre (II) pentahydraté"}, ['en:e519']],
	# footnotes and mentions that are not ingredients
	[
		{
			lc => "fr",
			ingredients_text =>
				"Farine de blé*, ŒUFS*/** entiers frais, sucre*, sel. *Ingrédients issus de l'agriculture biologique. **Œufs de poules élevées en plein air. Fabriqué dans un atelier utilisant également : céleri, soja."
		},
		['en:wheat-flour', 'en:whole-fresh-eggs', 'en:sugar', 'en:salt', 'en:free-range-chicken-eggs']
	],
	[
		{
			lc => "fr",
			ingredients_text =>
				"Lait*, sel. *Issu d'animaux nés, élevés, abattus et transformés en France. Elaboré à partir de lait origine France. Traces de: fruits à coque, soja."
		},
		['en:milk', 'en:salt']
	],
	[
		{
			lc => "fr",
			ingredients_text =>
				"Sucre, beurre de cacao¹, jus de citron concentré (si nécessaire pour réguler l'acidité). ¹Bilan massique certifié Rainforest Alliance. www.ra.org/fr"
		},
		['en:sugar', 'en:cocoa-butter', 'en:concentrated-lemon-juice']
	],
	[
		{
			lc => "fr",
			ingredients_text =>
				"Ingrédients (pourcentages exprimés sur le poids total) : farine de blé\" 50%, sucre de canne\". \"ingrédients issus de l agriculture biologique"
		},
		['en:wheat-flour', 'en:cane-sugar']
	],

	# Russian and / or
	[{lc => "ru", ingredients_text => "яблоко и малина"}, ["en:apple", "en:raspberry"]],
	[{lc => "ru", ingredients_text => "яблоко и / или малина"}, ["en:apple", "en:raspberry"]],
	[{lc => "ru", ingredients_text => "бензоат натрия и сорбат калия"}, ["en:e211", "en:e202"]],

	# Russian oil
	[
		{lc => "ru", ingredients_text => "масло растительное (подсолнечное, соевое), Масло (Пальмовое)"},
		["en:vegetable-oil", "en:oil", "en:sunflower-oil", "en:soya-oil", "en:palm-oil"]
	],
	[{lc => "fr", ingredients_text => "Banane coupée et cuite au naturel"}, ["en:banana"],],
	[
		{lc => "fr", ingredients_text => "Ingrédient inconnu coupée et cuite au naturel"},
		["fr:Ingrédient inconnu coupée et cuite au naturel"],
	],
	[{lc => "fr", ingredients_text => "Ingrédient inconnu et sel"}, ["fr:Ingrédient inconnu", "en:salt"],],
	[{lc => "fr", ingredients_text => "Sel et ingrédient inconnu"}, ["en:salt", "fr:ingrédient inconnu"],],
	[{lc => "en", ingredients_text => "Toasted mango and unknown fruit"}, ["en:mango", "en:unknown fruit"],],
	[{lc => "en", ingredients_text => "colour (Natural Red 4, mg/kg 1b306(i))"}, ["en:e120", "en:mg/kg 1b306"],],

	# en:sourdough must stay distinct from en:sourdough-starter
	# (a "sourdough starter" synonym on en:sourdough used to silently merge both entries)
	[{lc => "en", ingredients_text => "wheat flour, sourdough, salt"}, ["en:wheat-flour", "en:sourdough", "en:salt"],],
	[{lc => "en", ingredients_text => "sourdough starter, water"}, ["en:sourdough-starter", "en:water"],],
	[{lc => "fr", ingredients_text => "farine de blé, levain, sel"}, ["en:wheat-flour", "en:sourdough", "en:salt"],],
	[{lc => "de", ingredients_text => "Roggenmehl, Sauerteig, Salz"}, ["en:rye-flour", "en:sourdough", "en:salt"],],
	[{lc => "nl", ingredients_text => "tarwebloem, zuurdesem, zout"}, ["en:wheat-flour", "en:sourdough", "en:salt"],],

	# distinct entries that used to be silently merged by a shared synonym
	[{lc => "en", ingredients_text => "tangerine, mandarin orange"}, ["en:tangerine", "en:mandarin"],],
	[{lc => "en", ingredients_text => "runner beans, flat beans"}, ["en:runner-bean", "en:flat-bean"],],
	[
		{lc => "en", ingredients_text => "atta, whole wheat flour, maida, refined wheat flour"},
		["en:atta", "en:whole-wheat-flour", "en:maida", "en:refined-wheat-flour"],
	],
	[
		{lc => "en", ingredients_text => "sustainable palm fruit oil, sustainable palm oil, palm oil"},
		["en:sustainable-palm-oil", "en:sustainable-palm-oil", "en:palm-oil"],
	],
	[{lc => "en", ingredients_text => "apples, raw apples without skin"}, ["en:apple", "en:raw-apples-without-skin"],],
	[
		{lc => "fr", ingredients_text => "arôme naturel de fruit de la passion, arôme de fruit de la passion"},
		["en:natural-passion-fruit-flavouring", "en:passion-fruit-flavouring"],
	],
	# same concept that was defined in two blocks: consolidated, the canonical id is unchanged
	[{lc => "en", ingredients_text => "komatsuna, mustard spinach"}, ["en:mustard-spinach", "en:mustard-spinach"],],
	[{lc => "en", ingredients_text => "lemon beebrush, lemon verbena"}, ["en:lemon-verbena", "en:lemon-verbena"],],
	[{lc => "en", ingredients_text => "vine spinach, basella leaves"}, ["en:basella-leaves", "en:basella-leaves"],],
	[{lc => "en", ingredients_text => "broccoli raab, rapini"}, ["en:rapini", "en:rapini"],],
	[{lc => "en", ingredients_text => "napa cabbage, chinese cabbage"}, ["en:chinese-cabbage", "en:chinese-cabbage"],],
	[{lc => "en", ingredients_text => "pepeiao, pepeao"}, ["en:pepeao", "en:pepeao"],],
	[
		{lc => "en", ingredients_text => "powdered glucose syrup, dehydrated glucose syrup"},
		["en:dehydrated-glucose-syrup", "en:dehydrated-glucose-syrup"],
	],
	[{lc => "en", ingredients_text => "wild blueberries, broccoli"}, ["en:wild-blueberry", "en:broccoli"],],
	[{lc => "fr", ingredients_text => "eau de source gazéifiée"}, ["en:carbonated-spring-water"],],
	# Greek (el)
	[
		{
			lc => "el",
			ingredients_text =>
				"Ζάχαρη, βούτυρο κακάο, κακαόμαζα, πλήρες γάλα σε σκόνη, λεκιθίνη ηλίανθου, φυσική αρωματική ύλη"
		},
		[
			"en:sugar", "en:cocoa-butter", "en:cocoa-paste", "en:whole-milk-powder",
			"en:sunflower-lecithin", "en:natural-flavouring"
		],
	],
	[
		{lc => "el", ingredients_text => "ημιαποβουτυρωμένο γάλα, καλλιέργεια γιαούρτης"},
		["en:semi-skimmed-milk", "en:yogurt-culture"],
	],
);

# restored entries keep the expected parents
for my $test_ref (
	['en:atta', 'en:whole-wheat-flour'],
	['en:maida', 'en:refined-wheat-flour'],
	['en:tangerine', 'en:mandarin'],
	['en:runner-bean', 'en:legume'],
	['en:sustainable-palm-oil', 'en:palm-oil'],
	['en:natural-passion-fruit-flavouring', 'en:natural-flavouring'],
	)
{
	my ($tag, $parent) = @$test_ref;
	ok(exists_taxonomy_tag('ingredients', $tag), "$tag exists");
	ok(is_a('ingredients', $tag, $parent), "$tag is a $parent");
}
ok(!is_a('ingredients', 'en:passion-fruit-flavouring', 'en:natural-flavouring'),
	'en:passion-fruit-flavouring is not a natural flavouring');

foreach my $test_ref (@tests) {

	my $product_ref = $test_ref->[0];
	my $expected_tags = $test_ref->[1];

	# print STDERR "ingredients_text: " . $product_ref->{ingredients_text} . "\n";

	extract_ingredients_from_text($product_ref);

	is($product_ref->{ingredients_original_tags}, $expected_tags) or diag Dumper $product_ref;
}

my $compound = 'fr:arome-naturel-de-pomme-avec-autres-aromes-naturels';
ok(exists_taxonomy_tag('ingredients', $compound), 'the declared French flavouring compound is known');
for my $parent ('en:natural-apple-flavouring', 'en:natural-flavouring') {
	ok(is_a('ingredients', $compound, $parent), "the flavouring compound retains $parent");
}

my $before = "";
my $after = "";
my $s = "aromas y antioxidante";
if ($s =~ / y /) {
	my $ingredient1 = $`;
	my $ingredient2 = $';
	my $product_ref = {lc => "es"};

	my $canon_ingredient = canonicalize_taxonomy_tag($product_ref->{lc}, "ingredients", $s);

	if (not exists_taxonomy_tag("ingredients", $canon_ingredient)) {

		my $canon_ingredient1 = canonicalize_taxonomy_tag($product_ref->{lc}, "ingredients", $ingredient1);
		my $canon_ingredient2 = canonicalize_taxonomy_tag($product_ref->{lc}, "ingredients", $ingredient2);

		if (    (exists_taxonomy_tag("ingredients", $canon_ingredient1))
			and (exists_taxonomy_tag("ingredients", $canon_ingredient2)))
		{

			$before = $ingredient1;
			$after = $ingredient2;
		}
	}
}

print "before: $before - after: $after\n";

done_testing();
