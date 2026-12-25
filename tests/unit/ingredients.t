#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use JSON;

use ProductOpener::Config qw/:all/;
use ProductOpener::ProductsTags qw/compute_field_tags/;
use ProductOpener::Ingredients qw/extract_ingredients_from_text/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

my @tests = (

	# FR

	[
		'fr-chocolate-cake',
		{
			lc => "fr",
			ingredients_text =>
				"farine (12%), chocolat (beurre de cacao (15%), sucre [10%], protéines de lait, oeuf 1%) - émulsifiants : E463, E432 et E472 - correcteurs d'acidité : E322/E333 E474-E475, acidifiant (acide citrique, acide phosphorique) - sel"
		}
	],

	[
		'fr-palm-kernel-fat',
		{
			lc => "fr",
			ingredients_text => "graisse de palmiste"
		}
	],

	# pet food additive section: the "/kg" dosage context must not become a
	# sub-ingredient, and microgram dosages (µg) must not leave a "µg" sub-ingredient
	[
		'fr-feed-additive-dosages',
		{
			lc => "fr",
			ingredients_text =>
				"Additifs nutritionnels (/kg) : Vitamine D3 : 160 UI, Vitamine E : 15 mg, Biotine : 20 µg"
		}
	],

	# same dosage contexts with a "per" word and a unit list
	[
		'fr-feed-dosage-per-word',
		{
			lc => "fr",
			ingredients_text => "Additifs (par kg) : antioxydants : E306, vitamines (en mg)"
		}
	],

	# a comma-separated list of units is also a dosage context
	[
		'fr-feed-dosage-unit-list',
		{
			lc => "fr",
			ingredients_text => "Additifs (mg, kg) : E306, vitamine C : 100 mg"
		}
	],

	# the three microgram spellings (micro sign, Greek mu, ASCII fold) are all
	# consumed with the dosage and normalized to g
	[
		'fr-feed-microgram-forms',
		{
			lc => "fr",
			ingredients_text =>
				"Additifs nutritionnels : vitamine E : 15 mg, vitamine D3 : 100 µg, vitamine B12 : 2 μg, biotine : 5 ug"
		}
	],

	# emphasis underscores are markup, not part of ingredient names: they are
	# stripped from the parsed names, and kept in the stored ingredients text
	# (allergen markup "_lait_")
	[
		'fr-emphasis-underscores',
		{
			lc => "fr",
			ingredients_text => "farine, _sucre_, sel"
		}
	],

	[
		'fr-emphasis-underscores-sub-ingredient',
		{
			lc => "fr",
			ingredients_text => "sauce (_crustacés_, eau), _lait_ écrémé"
		}
	],

	# decimal commas protected during preparsing (U+201A) must be restored in
	# the stored text; the id of unknown ingredients keeps the protected form,
	# so that ingredient tags are not split in two
	[
		'fr-unknown-name-with-decimal-comma',
		{
			lc => "fr",
			ingredients_text => "substances minérales (2,3 Tetrasodiumpyrophosphate)"
		}
	],

	# more unknown names with a protected decimal comma: each stays a single
	# ingredient tag
	[
		'fr-protected-decimal-comma-one-tag',
		{
			lc => "fr",
			ingredients_text => "farine, 1,2-propanediol, sucre, sodium (E,E)-hexa-2,4-dienoate, sel"
		}
	],

	# a known name with a decimal comma resolves to its canonical id and gets
	# the original comma back in its text
	[
		'en-known-name-with-decimal-comma',
		{
			lc => "en",
			ingredients_text => "sugar, Tert-butyl-1,4-benzenediol, salt"
		}
	],

	# FEDIAF label forms of trace mineral sources, with hydration and
	# oxidation-state qualifiers, must resolve to their taxonomy entries
	[
		'fr-feed-mineral-forms',
		{
			lc => "fr",
			ingredients_text =>
				"Substances minérales : Sulfate de zinc monohydraté : 37,1 mg, Oxyde de manganèse (II) : 3,2 mg, Sulfate de cuivre (II) pentahydraté : 4,8 mg, Iodate de calcium anhydre : 2 mg"
		}
	],

	# "Matières minérales" is the analytical constituent (crude ash) on feed
	# labels, not the minerals additive class
	[
		'fr-feed-matieres-minerales',
		{
			lc => "fr",
			ingredients_text => "viande, céréales, Constituants analytiques : matières minérales 7%, protéines 22%"
		}
	],

	[
		'fr-marmelade',
		{
			lc => "fr",
			ingredients_text =>
				"Marmelade d'oranges 41% (sirop de glucose-fructose, sucre, pulpe d'orange 4.5%, jus d'orange concentré 1.4% (équivalent jus d'orange 7.8%), pulpe d'orange concentrée 0.6% (équivalent pulpe d'orange 2.6%), gélifiant (pectines), acidifiant (acide citrique), correcteurs d'acidité (citrate de calcium, citrate de sodium), arôme naturel d'orange, épaississant (gomme xanthane)), chocolat 24.9% (sucre, pâte de cacao, beurre de cacao, graisses végétales (illipe, mangue, sal, karité et palme en proportions variables), arôme, émulsifiant (lécithine de soja), lactose et protéines de lait), farine de blé, sucre, oeufs, sirop de glucose-fructose, huile de colza, poudre à lever (carbonate acide d'ammonium, diphosphate disodique, carbonate acide de sodium), sel, émulsifiant (lécithine de soja)."
		}
	],

	# test synonyms for flavouring/flavour/flavor/flavoring
	[
		'en-flavour-synonyms',
		{
			lc => "en",
			ingredients_text => "Natural orange flavor, Lemon flavouring"
		}
	],
	# flavour declarations on labels from India: "flavouring substance(s)", natural / nature identical / artificial
	[
		'en-india-flavouring-substances',
		{
			lc => "en",
			ingredients_text =>
				"Refined wheat flour (maida), sugar, cocoa solids, iodised salt, flavours (natural, nature identical and artificial (vanilla) flavouring substances), nature-identical flavouring substance, artificial (butter) flavouring substance. Contains added flavours (nature identical & artificial flavouring substances)"
		}
	],
	# colour declarations on labels from India: "permitted" colours, "food colour"
	[
		'en-india-permitted-colours',
		{
			lc => "en",
			ingredients_text =>
				"Sugar, liquid glucose, permitted emulsifier (INS 322), food colour (INS 150d). Contains permitted natural colour (INS 160c) and permitted synthetic food colours (INS 102, INS 110)"
		}
	],
	# test synonyms for emulsifier/emulsifying - also checking if synonyms are case sensitive
	[
		'en-emulsifier-synonyms',
		{
			lc => "en",
			ingredients_text => "Emulsifying (INS 471, INS 477) & Stabilizing Agents (INS 412, INS 410)"
		}
	],
	# FR * label
	[
		"fr-starred-label",
		{
			lc => "fr",
			ingredients_text =>
				"pâte de cacao* de Madagascar 75%, sucre de canne*, beurre de cacao*. * issus du commerce équitable et de l'agriculture biologique (100% du poids total)."
		}
	],

	# FR additive
	[
		"fr-additive",
		{
			lc => "fr",
			ingredients_text => "gélifiant (pectines)",
		}
	],

	# FR percents
	[
		"fr-percents",
		{
			lc => "fr",
			ingredients_text => "Fraise 12,3% ; Orange 6.5%, Pomme (3,5%)",
		}
	],

	# FR origins labels
	[
		"fr-origins-labels",
		{
			lc => "fr",
			ingredients_text =>
				"Fraise origine France, Cassis (origine Afrique du Sud), Framboise (origine : Belgique), Pamplemousse bio, Orange (bio), Citron (issue de l'agriculture biologique), cacao et beurre de cacao (commerce équitable), cerises issues de l'agriculture biologique",
		}
	],

	# FR percents origins
	[
		"fr-percents-origins",
		{
			lc => "fr",
			ingredients_text =>
				"80% jus de pomme biologique, 20% de coing biologique, sel marin, 98% chlorure de sodium (France, Italie)",
		}
	],

	[
		"fr-percents-origins-2",
		{
			lc => "fr",
			ingredients_text =>
				"émulsifiant : lécithines (tournesol), arôme)(UE), farine de blé 33% (France), sucre, beurre concentré* 6,5% (France)",
		}
	],

	# FR vegetal origin
	[
		"fr-vegetal-origin",
		{
			lc => "fr",
			ingredients_text =>
				"mono - et diglycérides d'acides gras d'origine végétale, huile d'origine végétale, gélatine (origine végétale)",
		}
	],

	# from vegetal origin
	[
		"en-vegetal-ingredients",
		{
			lc => "en",
			ingredients_text =>
				"Gelatin (vegetal), Charcoal (not from animals), ferments (from plants), non-animal rennet, flavours (derived from plants)",
		}
	],

	# FR labels
	[
		"fr-labels",
		{
			lc => "fr",
			ingredients_text => "jus d'orange (sans conservateur), saumon (msc), sans gluten",
		}
	],

	# Processing

	[
		"fr-processing-multi",
		{
			lc => "fr",
			ingredients_text =>
				"tomates pelées cuites, rondelle de citron, dés de courgette, lait cru, aubergines crues, jambon cru en tranches",
		}
	],

	# Bugs #3827, #3706, #3826 - truncated purée

	[
		"fr-truncated-puree",
		{
			lc => "fr",
			ingredients_text => "19% purée de tomate, 90% boeuf, 100% pur jus de fruit, 45% de matière grasses",
		}
	],

	# FI additives, percent

	[
		"fi-additives-percents",
		{
			lc => "fi",
			ingredients_text =>
				"jauho (12%), suklaa (kaakaovoi (15%), sokeri [10%], maitoproteiini, kananmuna 1%) - emulgointiaineet : E463, E432 ja E472 - happamuudensäätöaineet : E322/E333 E474-E475, happo (sitruunahappo, fosforihappo) - suola"
		}
	],

	# FI percents

	[
		"fi-percents",
		{
			lc => "fi",
			ingredients_text => "Mansikka 12,3% ; Appelsiini 6.5%, Omena (3,5%)",
		}
	],

	# FI additives and origins

	[
		"fi-additive",
		{
			lc => "fi",
			ingredients_text => "hyytelöimisaine (pektiinit)",
		}
	],

	[
		"fi-origins",
		{
			lc => "fi",
			ingredients_text =>
				"Mansikka alkuperä Suomi, Mustaherukka (alkuperä Etelä-Afrikka), Vadelma (alkuperä : Ruotsi), Appelsiini (luomu), kaakao ja kaakaovoi (reilu kauppa)",
		}
	],

	[
		"fi-additives-origins",
		{
			lc => "fi",
			ingredients_text => "emulgointiaine : auringonkukkalesitiini, aromi)(EU), vehnäjauho 33% (Ranska), sokeri",
		}
	],

	# FI labels
	[
		"fi-labels",
		{
			lc => "fi",
			ingredients_text => "appelsiinimehu (säilöntäaineeton), lohi (msc), gluteeniton",
		}
	],

	# bug #3432 - mm. should not match Myanmar
	[
		"fi-do-not-match-myanmar",
		{
			lc => "fi",
			ingredients_text => "mausteet (mm. kurkuma, inkivääri, paprika, valkosipuli, korianteri, sinapinsiemen)",
		},
	],

	# FI - organic label as part of the ingredient
	[
		"fi-organic-label-part-of-ingredient",
		{
			lc => "fi",
			ingredients_text => "vihreä luomutee, luomumaito, luomu ohramallas",
		}
	],

	# a label and multiple origins in parenthesis -- does not work yet
	[
		"fr-label-and-multiple-origins",
		{
			lc => "fr",
			ingredients_text => "oeufs (d'élevage au sol, Suisse, France)",
		}
	],

	# Do not mistake single letters for labels, bug #3300
	[
		"xx-single-letters",
		{
			lc => "fr",
			ingredients_text =>
				"a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t,u,v,w,x,y,z,0,1,2,3,4,5,6,7,8,9,10,100,1000,vt,leaf,something(bio),somethingelse(u)",
		}
	],

	# Origins with regions
	[
		"en-origins",
		{
			lc => "en",
			ingredients_text =>
				"California almonds, South Carolina peaches, South Carolina black olives, fresh tomatoes (California), Oranges (Florida, USA), orange juice concentrate from Florida",
		},
	],
	# Do not match U to US -> United States (by removing the "plural" S from US)
	[
		"en-origins-u",
		{
			lc => "en",
			ingredients_text => "Something (U)"
		}
	],
	# French origins
	[
		"fr-origins",
		{
			lc => "fr",
			ingredients_text =>
				"Fraises de Bretagne, beurre doux de Normandie, tomates cerises (Bretagne), pommes (origine : Normandie)"
		}
	],
	[
		"fr-origins-agriculture-ue-non-ue",
		{
			lc => "fr",
			ingredients_text => "Fraises (agriculture UE/Non UE)"
		}
	],
	[
		"fr-origins-emmental-allemagne-france-pays-bas-contient-lait",
		{
			lc => "fr",
			ingredients_text => "emmental (Allemagne, France, Pays-Bas, contient lait)",
		}
	],

	# ES percent, too many loops

	[
		"es-percent-loop",
		{
			lc => "es",
			ingredients_text =>
				"Tomate, pimiento (12%), atún (10%), aceite de oliva virgen extra (4%), huevo (3%), cebolla (3%), azúcar, almidón de maíz, sal y acidulante: ácido cítrico.",
		}
	],

	# Ingredient that is also an existing label - https://github.com/openfoodfacts/openfoodfacts-server/issues/4907

	[
		"fr-huile-de-palme-certifiee-durable",
		{
			lc => "fr",
			ingredients_text => "huiles végétales non hydrogénées (huile de palme certifiée durable, huile de colza)",
		},
	],

	# Russian oil parsing
	[
		"ru-russian-oil",
		{
			lc => "ru",
			ingredients_text => "масло растительное (подсолнечное, соевое), Масло (соевое)",
		},
	],

	# Spanish label with "e" meaning "y"
	[
		"es-procedente-e-agricultura-biologica",
		{
			lc => "es",
			ingredients_text =>
				"Leche entera pasteurizada de vaca*, fermentos lácticos de gránulos de kéfir. *Procedente e agricultura ecológica.",
		},
	],

	# Irradiated spices
	[
		"fr-epices-irradiees",
		{
			lc => "fr",
			ingredients_text => "Epices irradiées, sésame (irradié), thym (non-irradié)",
		}
	],

	# E471 (niet dierlijk)
	[
		"nl-e471-niet-dierlijk",
		{
			lc => "nl",
			ingredients_text => "E471 (niet dierlijk)",
		}
	],

	# Specific ingredients mentions
	[
		"fr-specific-ingredients",
		{
			lc => "fr",
			ingredients_text =>
				"Sucre de canne*, abricots*, jus de citrons concentré*, gélifiant : pectines de fruits. *biologique.
Préparée avec 50 grammes de fruits pour 100gr de produit fini.
Préparé avec 32,5 % de légumes -
Préparés avec 25,2g de tomates.
PREPARE AVEC 30% DE TRUC INCONNU.
Teneur totale en sucres : 60 g pour 100 g de produit fini.
Teneur en lait: minimum 40%.
Teneur minimum en jus de fruits 35 grammes pour 100 grammes de produit fini.
Présence exceptionnelle possible de noyaux ou de morceaux de noyaux.
Origine des abricots: Provence.
Teneur en citron de 5,5%",
		}
	],

	[
		"en-specific-ingredients",
		{
			lc => "en",
			ingredients_text => "Milk, cream, sugar. Sugar content: 3 %. Total milk content: 75.2g",
		},
	],

	[
		"en-specific-ingredients-multiple-strings-of-one-ingredient",
		{
			lc => "en",
			ingredients_text => "Milk, cream, sugar. Total milk content: 88%. Origin of milk: UK",
		},
	],

	# Labels that indicate the origin of some ingredients
	[
		"fr-viande-porcine-francaise",
		{
			lc => "fr",
			ingredients_text => "endives 40%, jambon cuit, jaunes d'oeufs, sel",
			labels => "viande porcine française, oeufs de France",
		}
	],

	# Ingredients analysis: keep track of unknown ingredients even if a product is non vegan
	[
		"en-ingredients-analysis-unknown-ingredients",
		{
			lc => "en",
			ingredients_text =>
				"milk, some unknown ingredient, another unknown ingredient, salt, sugar, pepper, spices, water",
		}
	],

	# origins field
	# also test an ingredient with 2 words: bell peppers, which used to break.
	[
		"en-origin-field",
		{
			lc => "en",
			ingredients_text =>
				"Strawberries (Spain), raspberries, blueberries, gooseberries, white peaches, bell peppers. Origin of bell peppers: Guatemala",
			origin_en => "Origin of raspberries: New Caledonia. Blueberries: Canada ; White peaches : Mexico",
		}
	],

	# origins field
	[
		"fr-origin-field",
		{
			lc => "fr",
			ingredients_text =>
				"Coquillettes, comté, jambon supérieur, vin blanc, vin rouge (italie), vin rosé (origine : Espagne), crème UHT, parmesan, ricotta (origine Italie), sel, poivre. Origine du poivre: Népal.",
			origin_fr =>
				"Origine des coquillettes : Italie. Origine du Comté AOP 4 mois : France. Origine du jambon supérieur : France. Vin blanc : Europe. Origine Crème UHT : France. Origine du parmesan : Italie. Fabriqué en France. Tomates d'Italie. Origine du riz : Inde, Thaïlande.",
		}
	],

	# origins with not taxonomized entries
	[
		"en-origin-field-with-not-taxonomized-entries",
		{
			lc => "en",
			ingredients_text => "Peaches. Some unknown ingredient, another unknown ingredient.
Origin of peaches: Spain. Origin of some unknown ingredient: France. origin of Another Unknown Ingredient: Malta",
		}
	],

	# Origins with commas
	[
		"en-origin-field-with-commas",
		{
			lc => "en",
			ingredients_text => "Milk, sugar. Origin of the milk: Belgium, Spain",
		}
	],

	# Origins with commas
	[
		"en-origin-field-with-commas-and",
		{
			lc => "en",
			ingredients_text =>
				"Milk, sugar. Origin of the milk: UK, European Union. Origin of sugar: Paraguay, Uruguay and Costa Rica.",
		}
	],

	# Origins : X from Y
	[
		"en-origin-ingredient-from-origin",
		{
			lc => "en",
			ingredients_text => "Red peppers, yellow peppers",
			origin_en => "Red peppers from Spain, Italy and France, Yellow peppers from South America",
		}
	],

	# Origins : X from Y
	[
		"en-origin-ingredient-origin-and-origin",
		{
			lc => "en",
			ingredients_text => "Red peppers, yellow peppers",
			origin_en => "Red peppers: Spain or South America, Yellow peppers: Mexico, Canada and California",
		}
	],

	[
		"en-origin-and",
		{
			lc => "en",
			ingredients_text => "Tomatoes (France and Italy)",
		}
	],

	# Origins : French - X from Y
	[
		"fr-origin-ingredient-origin-and-origin",
		{
			lc => "fr",
			ingredients_text =>
				"Pomme de Terre 47%, Porc 22%, Lait demi-écrémé (contient Lait) 5.5%, Crème liquide (contient Lait) 5.5%, Eau 5.5%,
			Beurre (contient Lait) 2.7%, Moutarde à l'ancienne (contient Moutarde, Sulfites) 2.7%, Crème (contient Lait) 2.7%, Moutarde de Dijon (contient Moutarde, Sulfites) 2.7%,
			Miel de fleurs 2.7%, Epices (contient Sésame) 0.55%, bouillon (contient Gluten, Lait, Céleri) 0.55%, Sel fin 0.14%",
			origin_fr =>
				"Pomme de Terre de France, Porc de France, Lait demi-écrémé de France, Crème liquide de France, Eau de France, Beurre de France,
				Moutarde à l'ancienne de France, Crème de France, Moutarde de Dijon de France, Miel de fleurs de France, Epices : Inde, Bouillon de France, Sel fin de France",
		}
	],

	[
		"fr-origin-and",
		{
			lc => "fr",
			ingredients_text => "Pomme de Terre (France et Italie)",
		}
	],

	[
		"en-vitamin",
		{
			lc => "en",
			ingredients_text => "vitamin a, salt",
		}
	],

	# test "（" and "）"parenthesis found in some countries (Japan)
	[
		"ja-parenthesis",
		{
			lc => "ja",
			ingredients_text => "しょうゆ（本醸造）、糖類（ぶどう糖果糖液糖、水あめ、砂糖）、みりん、食塩、かつお節、さば節、たん白加水分解物混合物、こんぶ、調味料（アミノ酸等）、アルコール",
		}
	],
	# test "／" slash found in some countries (Japan)
	[
		"ja-slash",
		{
			lc => "ja",
			ingredients_text => "砂糖、小麦粉、全粉乳、カカオマス、ショートニング、植物油脂、ココアバター、小麦全粒粉、小麦ふすま、食塩、小麦胚芽 ／ 加工デンプン、乳化剤（大豆由来）、膨脹剤、香料",
		}
	],
	# origins
	[
		"ja-origins",
		{
			lc => "ja",
			ingredients_text => "塩(国産),
クレームフレーシュ(国内製造),
肉(オーストラリア),
オリーブ油(ブラジル産、エチオピア産),
白ワインビネガー(オーストラリア又はフィンランド又はその他),
麦芽(国内製造又は韓国製造),
糖類(外国製造又は国内製造),
ココア(輸入又は国産 (5%未満)),
えだまめ(北海道産).
パンの実(三陸産),
クレメンタイン(九州産)"
		}
	],

	[
		"ja-origin-and",
		{
			lc => "ja",
			ingredients_text => "トマト(ときがわ町])",
		}
	],

	# U+00B7 "·" (Middle Dot) is a character found in ingredient forsome countries (Catalan)
	[
		"ca-middle-dot",
		{
			lc => "ca",
			ingredients_text =>
				"Formatge mozzarella (llet de vaca pasteuritzada, sal, ferments làctics i quall) i antiaglomerant (cel·lulosa).",
		}
	],
	# synonyms between demi-complet -> semi-complet
	[
		"fr-semi",
		{
			lc => "fr",
			ingredients_text => "farine demi-complète de riz, farine de blé demi complet",
		}
	],
	# illegal division by zero
	[
		"fr-illegal-division-by-zero",
		{
			lc => "fr",
			ingredients_text => "Analyse moyenne pour 1 00 g: 1472 kJ,",
		}
	],
	[
		"en-illegal-division-by-zero",
		{
			lc => "en",
			ingredients_text => "each capsule contains: paracetamol 500 m 5 060198 790 0 mg.",
		}
	],
	# mechanicaly separated meat
	[
		"en-mechanicaly-separated-meat",
		{
			lc => "en",
			ingredients_text => "mechanicaly separated poultry meat",
		}
	],
	[
		"fr-mechanicaly-separated-meat",
		{
			lc => "fr",
			ingredients_text =>
				"viande de dinde séparée mécaniquement, viande séparée mécaniquement de porc, viande séparée mecaniquement de poulet halal",
		}
	],
	# halal
	[
		"fr-halal",
		{
			lc => "fr",
			ingredients_text => "viande halal, gélatine de boeuf halal, collagène halal, foie gras de canard halal",
		}
	],
	# kosher
	[
		"en-kosher",
		{
			lc => "en",
			ingredients_text => "kosher sea salt, kosher american cheese, kosher bovine gelatine",
		}
	],
	# nova 4 for fruit juice concentrates
	[
		"en-nova-4-fruit-juice-concentrates",
		{
			lc => "en",
			ingredients_text => "apple juice concentrates",
		}
	],
	# Japanese additives
	[
		"ja-additives",
		{
			lc => "ja",
			ingredients_text => "増粘剤(加工デンプン、キサンタン)、酢酸Na、トレハロース、加工デンプン、グリシン、調味料(アミノ酸等)、酸化防止剤(V.C,V.E)、着色料(野菜色素)",
		},
	],
	# 148g per 100g
	[
		"en-quantity-per-100g",
		{
			lc => "en",
			ingredients_text => "tomatoes (148 g per 100g), pork (200 g per 100 g of finished product)",
		},
	],
	[
		"fr-quantity-per-100g",
		{
			lc => "fr",
			ingredients_text => "tomates (148 g par 100g), porc (200 gr par 100 g de produit fini)",
		}
	],
	[
		"en-content-of-ingredient",
		{
			lc => "en",
			ingredients_text => "total content of milk 80%, content of fruits 120g per 100g"
		}
	],
	[
		"en-ingredient-content",
		{
			lc => "en",
			ingredients_text =>
				"strawberry content: 5%, min cocoa content: 40,3g, total milk content minimum 30%, fruit content: 10%; apples content 50.20g per 100g of product"
		}
	],
	# an ingredient of the list that ends with "content" is not a content statement if its name is not a known ingredient
	[
		"en-ingredient-content-not-a-statement",
		{
			lc => "en",
			ingredients_text =>
				"sugar, cocoa powder with reduced fat content 10%, cocoa powder with milk content 5%. Total milk content 73%.",
		}
	],
	[
		"en-prepared-with",
		{
			lc => "en",
			ingredients_text => "70g of onions per 100g, prepared with 100g of cucumber per 100g of product,
				made with 150 g of tomatoes per 100ml, prepared with: 50% of potatoes"
		}
	],
	# units from the xx language need to be recognized in languages with few unit translations
	[
		"nn-specific-ingredients-quantity-per-100g",
		{
			lc => "nn",
			ingredients_text => "Bringebær 80%, vatn, fortjukkingsmiddel (pektin). 80 g bær pr. 100 g."
		}
	],
	[
		"fr-content-of-ingredient",
		{
			lc => "fr",
			ingredients_text =>
				"Taux minimum de légumes : 30%, teneur minimale en lait de 14% - teneur totale de fruits 15%"
		}
	],
	[
		"fr-prepared-with",
		{
			lc => "fr",
			ingredients_text =>
				"Elaboré avec 50g d'abricots, produit avec 30% d'asperges, fabriquée avec 500g de viande pour 100g, préparé à partir de 140 g de tomates pour 100g de produit"
		}
	],
	# quantity of ingredients used for 100 g of finished product (often more than 100 g for dry-cured meat)
	# 20593094
	[
		"fr-per-100g-prepared-with-meat",
		{
			lc => "fr",
			ingredients_text =>
				"viande de porc, sel, sucre, dextrose, poivre, carvi, ferments, conservateur : nitrite de sodium, Enveloppe : boyau naturel de porc, 100 g de saucisse de Montbéliard sont élaborés à partir de 110 g de viande de porc."
		}
	],
	# 2827502012717, 5400112544518, 5400141012705, 4010352068104
	[
		"fr-per-100g-prepared-with-wordings",
		{
			lc => "fr",
			ingredients_text =>
				"Viande de porc, sel. 100 g de jambon cru ont été élaborés à partir de 195 g de viande de porc. 100 g de produit est préparé avec 164 g de viande de porc. 100 g de produit fini préparé à partir de 137 g de viande de bœuf. 100 g de salami sont fabriqués avec 135 g de viande de dinde."
		}
	],
	# 20898120, 19022611
	[
		"fr-per-100g-prepared-with-several-ingredients",
		{
			lc => "fr",
			ingredients_text =>
				"Viande de porc, viande de bœuf, sel. 100 g de salami biologique sont élaborés à partir de 92 g de viande de porc et 46 g de viande de bœuf. 100 g de céréales sont élaborés à partir de 47 g de farine de blé complet, 4,6 g de farine de blé, 0,5 g de farine de riz complet et 29 g de semoule de maïs complet."
		}
	],
	# 4006639199609, 4001956211270, 4006639128708
	[
		"de-per-100g-prepared-with",
		{
			lc => "de",
			ingredients_text =>
				"Schweinefleisch, Rindfleisch, Speisesalz, Dextrose, Gewürze. 100 g Salami werden aus 108 g Schweinefleisch und 20 g Rindfleisch hergestellt. 100 g Salami, hergestellt aus 119 g Schweinefleisch und 21 g Rindfleisch. 100 g Salami werden hergestellt aus 60 g Hähnchenfleisch, 54 g Putenfleisch und 11 g Palmfett."
		}
	],
	# 20290894, 2951773308399
	[
		"en-per-100g-prepared-with",
		{
			lc => "en",
			ingredients_text =>
				"pork, salt, glucose syrup, smoke, 100g of smoked pork are made from 104g of pork, 100g of this product are prepared from 101g of meat"
		}
	],
	# 4056489347705
	[
		"nl-per-100g-prepared-with",
		{
			lc => "nl",
			ingredients_text =>
				"varkensvlees, zout, dextrose, 100 g pancetta wordt bereid uit 125 g varkensvlees, Gekoeld bewaren"
		}
	],
	# fruits 50% and pear 30% is not a specific ingredient
	[
		"en-fruits-sub-ingredients",
		{lc => "en", ingredients_text => "fruits 50% (apple 40%, pear 30%, cranberry, lemon), sugar"},
	],
	# 50g of ingredient
	[
		"en-quantity-of-ingredient",
		{lc => "en", ingredients_text => "50g of tomatoes, 35% garlic, 20cl of water, 10ml of rapeseed oil"}
	],
	[
		"fr-quantity-of-ingredient",
		{lc => "fr", ingredients_text => "50g de tomates, 35% d'ail, 20cl d'eau, 10ml d'huile de colza"}
	],
	# 'and' + processing
	[
		"en-ing1-and-ing2-processing",
		{
			lc => "en",
			ingredients_text => "apple,
non-hydrogenated banana,
cherry and date,
hardened elderberry and fig,
grape and treated huckleberry,
desalted jackfruit and grilled kiwifruit,
lemon and unknown_fruit,
toasted mango and unknown_fruit2,
nectarine and fried unknown_fruit3,
puffed orange and caramelized unknown_fruit4.",
		}
	],
	[
		"en-ing1-and-ing2-processing-parenthesis",
		{
			lc => "en",
			ingredients_text =>
				"fruits (apple, banana and dried cherry), vegetables (pitted avocado, peeled black radish).",
		}
	],
	# category / types enumeration
	[
		"en-category-types",
		{
			lc => "de",
			ingredients_text => "pflanzliche Öle und Fette (Raps, Palm, Shea, Sonnenblumen)",
		}
	],
	[
		"fr-viande-de-boeuf-issue-d-animaux-nourris-sans-ogm",
		{
			lc => "fr",
			ingredients_text => "Viande de boeuf issue d'animaux nourris sans OGM",
		}
	],
	# French ingredient
	[
		"fr-oignon-francais-tomate-francaise",
		{
			lc => "fr",
			ingredients_text => "Oignon français, tomate française",
		}
	],
	[
		'fr-legumes-issus-de-l-agriculture-durable',
		{
			lc => "fr",
			ingredients_text => "Légumes issus de l'agriculture durable",
		}
	],
	[
		"fr-farines-labels-and-processes",
		{
			lc => "fr",
			ingredients_text =>
				"Farine de blé CRC, farine de maïs fermentée, farine sans gluten, farine de petit épeautre fortifiée",
		}
	],
	# Label in a list of ingredients: the product should have labels organic and gluten-free.
	[
		"en-wheat-flour-organic-gluten-free",
		{
			lc => "en",
			ingredients_text => "wheat flour. MSC (fish). organic. gluten-free",
		}
	],
	# Removing a label with stopwords without removing the stopwords in origins
	[
		"fr-cacao-issu-de-l-agriculture-biologique-de-madagascar",
		{
			lc => "fr",
			ingredients_text => "cacao issu de l'agriculture biologique de Madagascar",
		}
	],
	# Allergens in parenthesis
	[
		"en-allergens-in-parenthesis",
		{
			lc => "en",
			ingredients_text =>
				"butter (milk), surimi (fish), wheat flour (gluten), dough (flour, gluten, salt, water)",
		}
	],
	# Japanese allergens in parenthesis
	[
		"ja-allergens-in-parenthesis",
		{
			lc => "ja",
			ingredients_text => "香料 (ラッカセイ, 種実類, 魚).",
		}
	],
	# Ingredients in parenthesis that are in the allergens taxonomy
	# Those ingredients should not be removed from the ingredients list
	# e.g. if we have "butter (milk)", we may want to consider that milk is not a sub ingredient, but an indication of an allergen
	# but if we have "cheese (parmigiano reggiano)", we definitely want to keep "parmigiano reggiano" as a sub ingredient
	[
		"en-ingredients-in-parenthesis-that-are-in-the-allergens-taxonomy",
		{
			lc => "en",
			ingredients_text => "butter (milk), cheese (parmigiano reggiano)",
		}
	],
	[
		"fr-ingredients-in-parenthesis-that-are-in-the-allergens-taxonomy",
		{
			lc => "fr",
			ingredients_text => "beurre (lait), fromage (parmesan)",
		}
	],
	# Infinite loop https://github.com/openfoodfacts/openfoodfacts-server/issues/9755
	[
		"fr-infinite-loop-allergens",
		{
			lc => "fr",
			ingredients_text =>
				"Sucre, LAIT* entier en poudre 25%, graisse végétale (palme, palmiste), beurre de cacao1, pâte de cacao1, LAIT* écrémé en poudre 3%, huile de tournesol, émulsifiant: lécithines, arômes de vanille. Traces éventuelles de fruits à coque et de céréales contenant du gluten. Cacao: 30% minimum dans le chocolat au lait. *Lait: origine UE et/ou non UE (Royaume-Uni)",
		}
	],
	# , and salt
	[
		"en-comma-and-pepper",
		{
			lc => "en",
			ingredients_text => "sugar, salt, and pepper",
		}
	],
	# some unknown ingredient and a known one
	[
		"en-some-unknown-ingredient-and-salt",
		{
			lc => "en",
			ingredients_text => "some unknown ingredient and salt",
		}
	],

	# Do not consider A at the end of the string to be a stopword
	# https://github.com/openfoodfacts/openfoodfacts-server/pull/11095
	[
		"en-ingredient-ending-with-a",
		{
			lc => "en",
			ingredients_text => "E124, Ponceau 4R, Cochineal Red A, Cochineal Red, a pear",
		}
	],

	# Vegetable oils with one unrecognized oil
	[
		"en-vegetable-oils-with-one-unrecognized-oil",
		{
			lc => "en",
			ingredients_text => "vegetable oils (sunflower, soy, something strange)",
		}
	],

	# Multi-word oils inside a generic name: "palm kernel" and "palm stearin"
	# must be expanded as a single ingredient each, not left as a dangling word
	# after "palm" was matched (e.g. "palm, palm, stearin, palm kernel").
	[
		"en-vegetable-oils-palm-stearin-palm-kernel",
		{
			lc => "en",
			ingredients_text => "vegetable oils (palm stearin, palm, palm kernel)",
		}
	],

	[
		"en-vegetable-oils-palm-stearin-palm-kernel-with-other-oils",
		{
			lc => "en",
			ingredients_text => "vegetable oils (coconut, palm stearin, palm, palm kernel)",
		}
	],

	# Oils that resolve to their taxonomy id via an "X vegetable oil(s)" synonym
	# (ingredients.txt). Guards the synonym entries added for these oils.
	[
		"en-vegetable-oils-five-resolved-oils",
		{
			lc => "en",
			ingredients_text => "vegetable oils (avocado, olive, colza, cottonseed, safflower)",
		}
	],

	# émulsifiant : lécithines (tournesol)
	[
		"fr-emulsifiant-lecithines-tournesol",
		{
			lc => "fr",
			ingredients_text => "émulsifiant : lécithines (tournesol)",
		}
	],

	# émulsifiant e471
	[
		"fr-emulsifiant-e471-emulsifiant-lecithine-de-soja",
		{
			lc => "fr",
			ingredients_text => "émulsifiant e471, émulsifiant lécithine de soja",
		}
	],

	# SV koncentrat från (morot, svarta vinbär)
	[
		"sv-koncentrat-fran-morot-svarta-vinbar",
		{
			lc => "sv",
			ingredients_text => "koncentrat från (morot, svarta vinbär)",
		}
	],

	# SV vegetabilisk olja (solros, raps i varierande proportion)
	# https://github.com/openfoodfacts/openfoodfacts-server/issues/11991
	[
		"sv-vegetabilisk-olja-solros-raps-i-varierande-proportion",
		{
			lc => "sv",
			ingredients_text => "vegetabilisk olja (solros, raps i varierande proportion)",
		},
	],

	# FR - demi-secs processing + "garden peas medium" (official name in French for some peas)
	[
		"fr-haricots-blancs-demi-secs-garden-peas-medium",
		{
			lc => "fr",
			ingredients_text => "haricots blancs demi-secs, garden peas medium, carottes parisiennes",
		}
	],
	# JA check usage of “●” as separator
	# https://github.com/openfoodfacts/openfoodfacts-server/pull/13691
	[
		'ja-black-circle-separator',
		{
			lc => 'ja',
			ingredients_text => '小麦粉●砂糖●植物油脂●食塩●香料●乳化剤',
		},
	],
	# origins adjectives
	[
		'fr-origins-adjectives',
		{
			lc => 'fr',
			ingredients_text =>
				'Tomates italiennes, fraises bretonnes, pommes normandes, huile d’olive italienne, huile d’olive grecque, fromage anglais',
		}
	],
	[
		'fr-origins-adjectives-false-positives',
		{
			lc => 'fr',
			ingredients_text =>
				'Crème anglaise, sauce anglaise, pain suédois (farine, sel), maquereaux espagnols, maquereau espagnol',
		}
	],
	[
		'sv-origins-adjectives',
		{
			lc => 'sv',
			ingredients_text => 'svensk jordgubbe, svenska jordgubbar',
		}

	],
	# Recipes with ingredients by weight and volume
	[
		'en-ingredients-with-a-specific-density',
		{
			lc => 'en',
			ingredients_text => 'cooking oil 25 fl oz, milk 1dl, 5cl granulated sugar, water 1l, apple juice 20ml',
		}
	],
	[
		'fr-recipes-with-ingredients-by-weight-and-volume',
		{
			lc => 'fr',
			ingredients_text =>
				"3 kilos d'huile de palme, un kilo de farine, 5 tasses de farine, 30 g de sucre, une tasse de lait, 10 ml d’huile, 2 pincées de poivre, une pincée de sel",
		}
	],
	[
		'fr-recipes-with-spoons-and-ranges',
		{
			lc => 'fr',
			ingredients_text =>
				"2 c. à s. d'huile d'olive, 2 cuillères à soupe de sucre, 1 cuillère à café de sel, 3 c.s de farine, 1 c.à.c de cannelle, 1 càs de miel, 1 cuillerée à dessert de vinaigre, 1 c. à thé de vanille, 2 c. à table de beurre, 2 à 3 gousses d'ail, 10 à 12 % de sucre",
		}
	],
	[
		'fr-recipes-with-processing-and-count-units',
		{
			lc => 'fr',
			ingredients_text =>
				"poivre du moulin, poivre fraîchement moulu, 10 cl d'eau tiède, 50 g de beurre ramolli, 1 gousse d'ail coupée en deux, 2 gousses d'ail écrasées, pain rassis, 1 œuf battu, 2 sachets de sucre vanillé, 1 bouquet garni, 1 bouquet de persil, 1 botte de radis, 1 poignée de noisettes, 1 verre de vin blanc sec",
		}
	],
	[
		'fr-recipes-with-fractions-and-herbs',
		{
			lc => 'fr',
			ingredients_text =>
				"½ litre de lait, 1/2 cuillère à café de sel, 1 1/2 tasse de farine, ¼ c. à s. de poivre, 1½ kg de pommes de terre, 1 bouquet de persil, 1 petit bouquet de coriandre, 3 brins de thym, 1 petit verre de kirsch, 1 grand verre de lait",
		}
	],
	[
		'fr-recipes-with-spoon-abbreviations',
		{
			lc => 'fr',
			ingredients_text =>
				"1 cuil. à soupe de farine, 2 c.c. de sel, 1 càc de poivre, 1 c. soupe d'huile, 1 c à s de miel, 20 cl de lait tiédi, ⅔ litre d'eau, 3/2 de beurre",
		}
	],
	[
		'fr-recipes-with-common-ingredients',
		{
			lc => 'fr',
			ingredients_text =>
				"1 kg de pommes de terre à chair ferme, 250 g de semoule fine, 100 g de mie de pain, 4 tranches de pain de campagne, 3 oignons nouveaux, 2 cuillères à soupe d'huile de cuisson, 2 ou 3 œufs",
		}
	],
	[
		'fr-recipes-with-numbers-in-words',
		{
			lc => 'fr',
			ingredients_text =>
				"deux carottes, trois œufs, deux gousses d'ail, douze huîtres, dix cl de lait, une pincée de sel, deux noix de beurre",
		}
	],
	[
		'en-recipes-with-numbers-in-words',
		{
			lc => 'en',
			ingredients_text => "two eggs, three carrots, twelve oysters, a pinch of salt",
		}
	],
	[
		# "glacé" in candied fruits, frozen desserts, iced drinks, and ice water
		'fr-recipes-with-glace',
		{
			lc => 'fr',
			ingredients_text =>
				"10 cl d'eau glacée, 50 g de marrons glacés, 50 g de cerises glacées, écorces d'orange glacées, 20 cl de thé glacé, café glacé, nougat glacé, corn flakes glacés au sucre",
		}
	],
	[
		'en-recipes-with-iced',
		{
			lc => 'en',
			ingredients_text => "iced water, iced tea, iced coffee, sugar iced corn flakes, iced biscuits",
		}
	],
	[
		'en-recipes-with-spoons',
		{
			lc => 'en',
			ingredients_text => "2 tbsp olive oil, 1 tablespoon of sugar, 1 tsp salt, 2 teaspoons of cinnamon",
		}
	],
	# percent_or_quantity_regexp
	[
		'en-percent-or-quantity-regexp',
		{
			lc => 'en',
			ingredients_text => "cod 40g, salmon 30%, 20% tuna, mackerel (7%), 3g sardine",
		}
	],

	# Concentrations as mg/kg must not split on '/' (issue #6132)
	# Simplified Spanish reproducer (avoids "Ac." abbreviation which hits period+space separators)
	[
		"es-mg-per-kg",
		{
			lc => "es",
			ingredients_text =>
				"Hierro 30 mg/kg, ácido fólico 2,2 mg/kg, tiamina 6,3 mg/kg, riboflavina 1,3 mg/kg, niacina 13 mg/kg",
		}
	],

	# Spanish ingredients that were frequently unknown in production
	[
		"es-melva-thunnus-alalunga",
		{
			lc => "es",
			ingredients_text =>
				"Melva (66%), aceite de oliva (33%) y sal. Bonito del norte (Thunnus alalunga), aceite de oliva 35%, sal.",
		}
	],
	[
		"es-morcilla-sangre-vacuno-pimentones",
		{
			lc => "es",
			ingredients_text =>
				"morcilla curada 5,5% (tocino, papada, sangre y magro de cerdo, cebolla, pimentones, sal), gelatina (vacuno), sal de potasio, recubrimiento: colágeno.",
		}
	],
	[
		"es-frequent-unknown-ingredients",
		{
			lc => "es",
			ingredients_text =>
				"Fideos orientales 93,7% (harina de trigo, aceite de girasol, sal), empanado (30%) (pan rallado, agua), masa madre de trigo inactiva, sólidos lácteos ricos en calcio, dextrinomaltosa, almidones, grosella, espirulina, goma base, cobertura de chocolate con leche, cobertura 25% (azúcar, cacao), mazada, ricotta, algarroba, picatostes, anís verde, aroma a queso, café soluble descafeinado, humo de madera de haya, vinagre de uva, aceite de girasol y oliva, aroma natural de limón con otros aromas naturales.",
		}
	],
	[
		"en-compound-unit-minimum-qualifier",
		{
			lc => "en",
			ingredients_text => "Vitamin A 100 mg/kg minimum",
		}
	],
	[
		"en-label-promoted-compound-unit-slash",
		{
			lc => "en",
			ingredients_text => "organic (mg/kg 1b306)",
		}
	],
	# French petfood dosages (Open Pet Food Facts / related to #6132)
	[
		"fr-petfood-mg-per-kg",
		{
			lc => "fr",
			ingredients_text =>
				"extrait de yucca 180 mg/kg, fructooligosaccharides 480 mg/kg, glucosamine 180 mg/kg, méthylsulfométhane 180 mg/kg, sulfate de chondroïtine 125 mg/kg, mannanoligosaccharides 120 mg/kg",
		}
	],
	# Activity / count units (vitamins IU/UI/I.E, probiotics UFC) — no quantity_g
	[
		"fr-vitamin-ui-and-ufc",
		{
			lc => "fr",
			ingredients_text =>
				"Vitamine A 14000 U.I., Vitamine D 500 I.E, Vitamine E 10 IU, Enterococcus faecium 1000000000 UFC",
		}
	],
	# Slash between additives must still separate / stay as additive enumeration
	[
		"fr-additive-slash-still-works",
		{
			lc => "fr",
			ingredients_text => "correcteurs d'acidité : E322/E333, sel",
		}
	],
	# Compound-unit quantity glued between two ingredients (no comma): it must
	# be isolated so both ingredients are still extracted (#6132 follow-up)
	[
		"fr-petfood-mid-segment-mg-per-kg",
		{
			lc => "fr",
			ingredients_text => "L-carnitine 450 mg/kg sulfate de glucosamine 450 mg/kg, chondroïtine 450 mg/kg",
		}
	],
	# An additive class followed only by unit junk / unknown codes keeps its
	# node instead of being flattened into unknown children
	[
		"fr-additive-class-kept-over-unit-junk",
		{
			lc => "fr",
			ingredients_text => "Antioxygènes : Avec antioxydant naturel : mg/kg 1b306(i), sel",
		}
	],
	# Same, with the class itself ("antioxydant naturel") directly followed by
	# the unit junk (regression: read-only split chunk crash)
	[
		"fr-additive-class-natural-antioxidant-unit-junk",
		{
			lc => "fr",
			ingredients_text => "Avec antioxydant naturel : mg/kg 1b306(i)",
		}
	],
	# a lone roman numeral in parenthesis is an oxidation state, not a sub-ingredient
	[
		"fr-oxidation-states-not-sub-ingredients",
		{
			lc => "fr",
			ingredients_text => "Minéraux : sulfate de fer (II), sulfate de cuivre (ii), fer (iii), oxyde de zinc",
		}
	],
	# an unknown word after the numeral must not hide the known parent
	[
		"fr-oxidation-state-before-unknown-word",
		{
			lc => "fr",
			ingredients_text => "Sulfate de cuivre (II) pentahydraté, sulfate de fer (II) monohydraté",
		}
	],
	# taxonomies can store the numeral between spaces: "ijzer (II) citraat", "iron(III) oxide"
	[
		"nl-oxidation-state-spaced-in-taxonomy",
		{
			lc => "nl",
			ingredients_text => "ijzer (II) citraat, zout",
		}
	],
	[
		"en-oxidation-state-spaced-in-taxonomy",
		{
			lc => "en",
			ingredients_text => "colour: iron (III) oxide, salt",
		}
	],
	# the name stops before "and" or a quantity
	[
		"pl-oxidation-state-before-and",
		{
			lc => "pl",
			ingredients_text => "konserwant: Azotan(III) potasu i sól",
		}
	],
	[
		"pl-oxidation-state-before-percent",
		{
			lc => "pl",
			ingredients_text => "konserwant: Azotan(III) potasu 0,1%, sól",
		}
	],
	# processing words after the name
	[
		"en-oxidation-state-with-processing",
		{
			lc => "en",
			ingredients_text => "copper (II) sulfate powder, salt",
		}
	],
	[
		"fr-oxidation-state-with-processing",
		{
			lc => "fr",
			ingredients_text => "sulfate de cuivre (II) en poudre, sel",
		}
	],
	# the name continues after the numeral: "Azotan(III) potasu" is E249, "Azotan potasu" is E252
	[
		"pl-oxidation-state-inside-name",
		{
			lc => "pl",
			ingredients_text => "konserwant: Azotan(III) potasu, sól",
		}
	],
	# EU feed additive codes (Regulation 1831/2003 register) are synonyms of the additive
	[
		"fr-feed-additive-codes",
		{
			lc => "fr",
			ingredients_text =>
				"Additifs nutritionnels : Fer (3b103), Cuivre (3b405), vitamine A (3a672a), vitamine E (3a700), taurine (3a370). Antioxydant : 1b306(i)",
		}
	],
	# EU feed additive code before or after the name: kept if the name is the same entry as the code,
	# or one of its parents ("vitamine A" for 3a672a, retinyl acetate)
	[
		"fr-feed-additive-code-with-name",
		{
			lc => "fr",
			ingredients_text =>
				"Additifs nutritionnels : 3a672a vitamine A, vitamine E 3a700, 3b103 fer, taurine 3a370, 3a700 taurine",
		}
	],
	# handling of */ and **/ in the tail of the ingredients list
	[
		# https://se.openfoodfacts.org/product/7350056848709/%C3%B6rtsalt-original-spicemaster
		'sv-asterisk-slash',
		{
			lc => 'sv',
			ingredients_text =>
				'Havssalt (93%)**, basilika*, timjan*, rosmarin*, lök*, salvia, oregano* och vitlök* */ ekologiskt odlat **/oraffinerat havssalt med låg natriumhalt',
		},
	],
	[
		'en-asterisk-slash',
		{
			lc => 'en',
			ingredients_text =>
				'Sea salt (93%)**, basil*, thyme*, rosemary*, onion*, sage, oregano* and garlic* */ organically grown **/fair trade',
		},
	],
	# Ingredients list with new lines
	[
		'fr-ingredients-with-new-lines-simple-recipe',
		{
			lc => 'fr',
			ingredients_text =>
				"1 kg de sucre\r\n1 kg de farine\n\n1 litre d'eau\n1 pincée de sel\n1 sachet de levure chimique\npoivre, épices\n",
		},
	],
	[
		'en-ingredients-with-new-lines',
		{
			lc => 'en',
			ingredients_text =>
				"Water\nSugar\nGlucose Syrup\nModified Starch\nCitric Acid\nNatural Flavouring\nFruit and Vegetable Concentrates (Carrot, Blackcurrant, Apple, Lemon, Safflower, Spirulina)\nColours (Anthocyanins, Curcumin)\nAcidity Regulator (Sodium Citrates)\nPreservative (Potassium Sorbate)",
		},
	],
	# Ingredients with commas and new lines in middle of ingredient names that should not be split into multiple ingredients
	[
		'fr-ingredients-with-new-lines-and-commas-simple',
		{
			lc => 'fr',
			ingredients_text =>
				"Eau, Sucre, Sirop de\nGlucose, Amidon Modifié, Acide\nCitrique, Arôme Naturel,\nConcentrés de Fruits\net Légumes",
		},
	],
	[
		'en-ingredients-with-new-lines-and-commas',
		{
			lc => 'en',
			ingredients_text =>
				"Water, Sugar, Glucose Syrup, Modified\nStarch, Citric Acid, Natural\nFlavouring, Fruit and\n Vegetable Concentrates (Carrot,\nBlackcurrant, Apple, Lemon, Safflower, \nSpirulina), Colours (Anthocyanins, Curcumin), Acidity\nRegulator (Sodium Citrates), Preservative (Potassium Sorbate)",
		},
	],
	# Check that specific ingredients are not added twice when we parse ingredients twice (when they have newlines)
	[
		'en-ingredients-parsing-multiple-times-with-specific-ingredients-converting-newlines-to-commas',
		{
			lc => "en",
			ingredients_text => "Black grapes (Italy)\nsugar\neggs\npaprika.\nOrigin of paprika: Hungary",
			origin_en => "Origin of sugar: Guatemala",
			labels => "French Eggs",
		}
	],
	[
		'en-ingredients-parsing-multiple-times-with-specific-ingredients-not-converting-newlines-to-commas',
		{
			lc => "en",
			ingredients_text => "Black\ngrapes (Italy), sugar, eggs, paprika. Origin of paprika: Hungary",
			origin_en => "Origin of sugar: Guatemala",
			labels => "French Eggs",
		}
	],
	# Ingredient unit quantities
	[
		'en-ingredient-unit-quantities-1-egg-2-carrots',
		{
			lc => "en",
			ingredients_text => "1 egg, 2 carrots",
		}
	],
	[
		'en-ingredient-unit-quantities-1-large-egg-2-small-carrots',
		{
			lc => "en",
			ingredients_text => "1 large egg, 2 small carrots, 1 large apple",
		}
	],
	[
		'fr-ingredient-unit-quantities-1-gros-oeuf-2-petites-carottes',
		{
			lc => "fr",
			ingredients_text => "1 gros œuf, 2 petites carottes",
		}
	],
	# sizes stopwords
	[
		'en-1-small-size-orange-2-medium-size-apples',
		{
			lc => "en",
			ingredients_text => "1 small sized orange, 2 medium size apples",
		}
	],
	[
		'fr-ingredient-unit-quantities-3-concombres-de-petite-taille-2-aubergines-de-taille-moyenne',
		{
			lc => "fr",
			ingredients_text => "3 concombres de petite taille, 2 aubergines de taille moyenne",
		}
	],
	# E150c bug
	[
		"en-e150c",
		{
			lc => "en",
			ingredients_text => "E150c",
		}
	],
	# English ingredients but different main language: should still work
	[
		"en-ingredients-with-different-main-language",
		{
			lc => "fr",
			lang => "fr",
			ingredients_lc =>
				"sr",    # wrong ingredients_lc that was set previously before an ingredients_text language change
			ingredients_text => "sugar, salt, and pepper",
			ingredients_text_en => "sugar, salt, and pepper",
			ingredients_text_fr => "",
		}
	],
	# Bold mathematical unicode letters in ingredient names (issue #15592)
	[
		"en-bold-mathematical-unicode-letters",
		{
			lc => "en",
			ingredients_text => "𝑨𝒑𝒑𝒍𝒆, 𝑩𝒂𝒏𝒂𝒏𝒂, 𝑪𝒉𝒆𝒓𝒓𝒚, cheese (𝐌𝐢𝐥𝐤)",
		}
	],
	# Other letter variants
	[
		"en-letter-variants",
		{
			lc => "en",
			ingredients_text => "Wheat flour (𝐖𝐡𝐞𝐚𝐭), 𝑴𝒊𝒍𝒌 powder, 𝓢𝓸𝔂 lecithin, 𝔈𝔤𝔤 yolk, 𝔼𝕘𝕘 white, "
				. "𝗛𝗮𝘇𝗲𝗹𝗻𝘂𝘁 paste, 𝘊𝘢𝘴𝘩𝘦𝘸 𝘯𝘶𝘵𝘴, 𝙼𝚞𝚜𝚝𝚊𝚛𝚍 seed, Ｓｅｓａｍｅ seeds, "
				. "𝐒𝐨𝐮𝐫 𝐜𝐫𝐞𝐚𝐦, 𝐶𝑒𝑙𝑒𝑟𝑦, salt"
		}
	],
	[
		"de-letter-variants",
		{
			lc => "de",
			ingredients_text => "Zutaten: 𝐖𝐞𝐢𝐳𝐞𝐧mehl, Voll𝐦𝐢𝐥𝐜𝐡pulver, 𝐇𝐚𝐬𝐞𝐥𝐧ü𝐬𝐬𝐞, Ｓｅｓａｍöl, 𝑆𝑜𝑗𝑎lecithin, Salz",
		}
	],
	# Animal / vegetal origins
	[
		'en-animal-vegetal-origins',
		{
			lc => "en",
			ingredients_text => "fat (vegetal origin), gelatin (animal origin), natural flavors (vegetal)",
		}
	],
	[
		'fr-animal-vegetal-origins',
		{
			lc => "fr",
			ingredients_text =>
				"graisse (origine végétale), gélatine (origine animale), arômes naturels (végétaux), soupe (végétale), gélatine (animale)",
		}
	],
	[
		'nl-animal-vegetal-origins',
		{
			lc => "nl",
			ingredients_text =>
				"vet (plantaardige oorsprong), gelatine (dierlijke oorsprong), natuurlijke aroma's (plantaardig), E120 (dierlijk)",
		}
	],
	# Origin adjectives
	[
		'sv-nordisk-rapsolja',
		# https://se.openfoodfacts.org/product/7311442111401/vegansk-majonn%C3%A4s-kavli
		{
			lc => "sv",
			ingredients_text => "Nordisk rapsolja, vatten, socker",
		}
	],
	# Sheep's and goat's milk
	# https://github.com/openfoodfacts/openfoodfacts-server/issues/14853
	[
		'en-sheep-and-goat-milk',
		{
			lc => "en",
			ingredients_text => "Pasteurised sheep's and goat's milk, salt, starter culture, rennet.",
		}
	],
	# “Str. Thermophilus” abbreviation
	[
		'de-str-thermophilus',
		# https://de.openfoodfacts.org/produkt/5411188119098/natur-mit-kokosnuss-alpro
		{
			lc => "de",
			ingredients_text =>
				"_Sojabasis_ (Wasser, geschälte _Sojabohnen_ (10,4%)], Kokosmilch (4,3%) (Kokoscreme, Wasser), Zucker, Tricalciumcitrat, Säureregulatoren (Natriumcitrate, Citronensäure), Stabilisator (Pektine), natürliches Aroma, Meersalz, Antioxidationsmittel (stark tocopherol-tatige Extract, Fettsäureester der Ascorbinsäure), Vitamine (B12, D2), Joghurtkulturen (Str. Thermophilus, L. bulgaricus).",
		}
	],
	# Frequent unknown German ingredients (2026-11 analysis of German products)
	# traces with the plural forms of macadamia and pecan nuts
	[
		'de-traces-macadamia-pecan-nuts',
		# staging 20408923
		{
			lc => "de",
			ingredients_text =>
				"Zucker, Weizenmehl. Kann Spuren von Haselnüssen, Macadamianüssen, Pecannüssen und Eiern enthalten.",
		}
	],
	[
		'de-frequent-unknown-ingredients',
		{
			lc => "de",
			ingredients_text =>
				"Brechbohnen, Pecannüssen, Macadamianüssen, Haselnüssen, stark entölter Kakao, Erdbeermark, Himbeerpüree, Himbeermark, löslicher Bohnenkaffee, Mu-Err-Pilze, Liebstockwurzel, grüne Paprika, grüne Peperoni, Weizenröstmalzmehl, natürliches Zitronenaroma mit anderen natürlichen Aromen, färbendes Konzentrat aus Karotte, färbendes Spirulinakonzentrat, färbendes Rote-Bete-Saftkonzentrat, färbender Paprikaextrakt, färbender Kurkuma-Auszug, Hähnchenfett mit Haut, Geflügelfett mit Haut, Salatmayonnaise, Süßkraut, süße Brombeerblätter, kakaohaltige Fettglasur, essbare Hülle aus Rinderkollagen, Mango-Chutney, Lollo Rosso, Lollo Bionda, Weißbrot, mildgesäuerte Butter, gekörnte Brühe, Eibisch, Bibernelle, Schlüsselblume, Frauenmantel, Schafgarbe, Aroma Chinin, Gewürzgurken, Kochschinken, Molkeneiweißkäse Ricotta, Frischkäse Doppelrahmstufe, Schnittkäse, Edelschimmelkulturen, Starterkultur, Enzyme, Tomatensoße.",
		}
	],
	# Romanian: legacy cedilla forms (ş ţ) and missing diacritics
	[
		'ro-cedilla-and-missing-diacritics',
		{
			lc => "ro",
			ingredients_text =>
				"Faina alba de grau, zahar, ulei de rapiţă, emulsifianti (lecitina din floarea soarelui, mono - şi digliceride ale acizilor graşi), conservanti: sorbat de potasiu si benzoat de sodiu, ţelină. Poate conţine urme de muştar, lapte şi produse derivate.",
		}
	],
	# Romanian: phrases that are not ingredients
	[
		'ro-ignore-phrases',
		{
			lc => "ro",
			ingredients_text =>
				"Lapte normalizat (98%), cultură starter, condimente în proporţii variabile. Conține o sursă de fenilalanină. A se consuma de preferinţă înainte de: vezi pe ambalaj. Lot: vezi capac. Ambalat în atmosferă protectoare. Valoare energetică: 250 kJ. Producător: SC Exemplu SRL, Str. Florilor nr. 1, Jud. Cluj, România.",
		}
	],
	# origin statement after the ingredients list, with the ingredient first:
	# origins of the ingredient in specific_ingredients, not a new ingredient
	[
		'fr-ingredient-origin-statement-after-the-list',
		{
			lc => "fr",
			ingredients_text =>
				"Sucre, LAIT* entier en poudre 25%, pâte de cacao, arômes de vanille. *Lait: origine UE et/ou non UE (Royaume-Uni)",
		}
	],
	[
		'fr-ingredients-origin-statements-after-the-list',
		{
			lc => "fr",
			ingredients_text =>
				"Viande de porc, viande de bœuf, sel, dextrose. Porc : origine France. Viande de bœuf : Origine Union Européenne; Sel : origine UE",
		}
	],
	[
		'en-ingredient-origin-statement-after-the-list',
		{
			lc => "en",
			ingredients_text => "Sugar, whole milk, cocoa butter. Milk: origin France",
		}
	],
	# not an origin statement: ingredients of the list with their origins (in parenthesis, after a comma)
	[
		'fr-ingredient-origin-in-the-list',
		{
			lc => "fr",
			ingredients_text => "Fromage (lait : origine France), sucre, beurre : origine UE, farine",
		}
	],
	# ingredients list separated by ; : the ingredient is not in the text before, it is an ingredient of the list
	[
		'fr-ingredient-origin-in-a-list-separated-by-semicolons',
		{
			lc => "fr",
			ingredients_text => "Sucre; beurre : origine France; farine",
		}
	],
	# a statement with an unknown ingredient does not prevent the next ones from being matched
	[
		'fr-ingredient-origin-statement-after-an-unknown-ingredient',
		{
			lc => "fr",
			ingredients_text => "Sucre, lait. Machin : origine France. Lait : origine UE",
		}
	],
	# “osteløbe (mikrobiel)”
	# content statements at the end of the list go to specific_ingredients, not to the ingredients list
	[
		'fr-cocoa-content-statement-minimum',
		{
			lc => "fr",
			ingredients_text =>
				"Sucre, pâte de cacao, beurre de cacao, émulsifiant : lécithine de soja, arôme naturel de vanille. Cacao : 46% minimum.",
		}
	],
	[
		'fr-cocoa-milk-content-statement',
		{
			lc => "fr",
			ingredients_text =>
				"Sucre, beurre de cacao, lait entier en poudre, pâte de cacao. Le chocolat au lait contient cacao 35% minimum, matière sèche de lait 20% minimum.",
		}
	],
	[
		'en-cocoa-solids-content-statement',
		{
			lc => "en",
			ingredients_text =>
				"Sugar, cocoa butter, whole milk powder, cocoa mass, emulsifier (soya lecithin), flavouring. Milk chocolate contains cocoa solids 30% minimum, milk solids 20% minimum.",
		}
	],
	[
		'en-ingredient-in-the-filling-content-statement',
		{
			lc => "en",
			ingredients_text => "Sugar, wheat flour, strawberries, glucose syrup, strawberries in the filling: 49.8%",
		}
	],
	# the percent is relative to the filling: it is scaled with the percent of the filling
	[
		'en-ingredient-in-the-filling-with-filling-percent',
		{
			lc => "en",
			ingredients_text =>
				"Biscuit 60% (wheat flour, sugar, butter), filling 40% (sugar, strawberries, glucose syrup), strawberries in the filling: 49.8%",
		}
	],
	# nested filling: the percent of the filling in the product is 50% x 40% = 20%
	[
		'en-ingredient-in-the-nested-filling-with-percents',
		{
			lc => "en",
			ingredients_text =>
				"Cake 50% (wheat flour, filling 40% (sugar, strawberries), eggs), sugar, water, strawberries in the filling: 49.8%",
		}
	],
	# nested filling in a cake without a percent: the percent of the filling in the product is unknown
	[
		'en-ingredient-in-the-nested-filling-without-parent-percent',
		{
			lc => "en",
			ingredients_text =>
				"Cake (wheat flour, filling 40% (sugar, strawberries), eggs), sugar, water, strawberries in the filling: 49.8%",
		}
	],
	# no other cocoa in the list: "cacao 30% minimum" is the cocoa ingredient, not a content statement
	[
		'fr-cocoa-minimum-only-cocoa-in-the-list',
		{
			lc => "fr",
			ingredients_text => "Sucre, lait en poudre, cacao 30% minimum, sel",
		}
	],
	# minimum percents of ingredients in the list are kept
	[
		'fr-minimum-percents-in-the-list',
		{
			lc => "fr",
			ingredients_text => "Pomme 60 % minimum, poire 30 %, sucre, cacao 30%",
		}
	],
	# a content statement followed by an origin statement: two specific ingredients,
	# the cocoa percent must not be attached to the milk origin
	[
		'fr-cocoa-content-statement-and-milk-origin',
		{
			lc => "fr",
			ingredients_text =>
				"LAIT* entier en poudre 25%,  beurre de cacao1, pâte de cacao1, LAIT* écrémé en poudre 3%. Traces éventuelles de fruits à coque et de céréales contenant du gluten. Cacao: 30% minimum dans le chocolat au lait. *Lait: origine UE et/ou non UE (Royaume-Uni)",
		}
	],
	[
		'da-osteloebe-mikrobiel',
		# https://dk.openfoodfacts.org/product/5705830614940/salatost-i-tern-rema-1000
		{
			lc => "da",
			ingredients_text =>
				"96 % pasteuriseret _mælk_, 2,8 % salt, kultur (indeholder _mælk_), osteløbe (mikrobiel).",
		}
	],
	# Frequent Slovenian ingredients and additive class names
	[
		'sl-frequent-unknown-ingredients',
		{
			lc => "sl",
			ingredients_text =>
				"pšenična bela moka, glukozni sirup, kakavova masa, palmino olje, repično olje, jagode 12 %, maline, korenje, paradižnikov koncentrat, krompirjev škrob, modificiran škrob, maltodekstrin, jogurt, posneto mleko v prahu, piščančje meso, jedilna želatina, alkoholni kis, vinski kis, ekstrakt kvasa, kvas, karoteni, sirilo, kumarice, emulgatorja (sojini lecitini, E471), stabilizatorji (E407, E412), gostilo (E415), antioksidanta (E300, E306), konzervansa (E202, E211), sredstvi za vzhajanje (E500, E450), sredstvo za ohranjanje vlage (E422), barvila (E160a), sladili (E950, E955), vanilin sladkor.",
		}
	],
	# Greek (el) - FOODTURE representative products for Greece
	[
		'el-mortadella',
		# https://gr.openfoodfacts.org/product/20212780
		{
			lc => "el",
			ingredients_text =>
				"Κρέας χοιρινό 62%, νερό, άμυλο από πατάτα, αλάτι, πρωτεΐνες γάλακτος, σιρόπι γλυκόζης, ζάχαρη, μπαχαρικά, αρωματικές ύλες, σταθεροποιητές: διφωσφορικό νάτριο, τριφωσφορικό νάτριο, ρυθμιστής οξύτητας: κιτρικό οξύ, συντηρητικό: νιτρώδες νάτριο.",
		}
	],
	[
		'el-breadsticks',
		# https://gr.openfoodfacts.org/product/5201004058379
		{
			lc => "el",
			ingredients_text =>
				"Αλεύρι σίτου, σουσάμι 21%, αλεύρι σίτου ολικής άλεσης 20%, φυτικό έλαιο (φοινικέλαιο), ζάχαρη, σιρόπι γλυκόζης, μαλτοδεξτρίνη, αλάτι, γλουτένη σίτου, αλεύρι βύνης κριθαριού, μαγιά, αρωματική ύλη.",
		}
	],
	# concentrations per volume (g/l, mg/l, mg/100 ml) must not leave an orphan "l" ingredient
	[
		'de-extract-content-g-per-l',
		# 7616800204086
		{
			lc => "de",
			ingredients_text =>
				"Aufguss aus Schwarztee und Hagebutten/Karkadeblüten (Extraktgehalt: 1,2 g/l), Zucker, Zitronensaft aus Konzentrat 2%.",
		}
	],
	[
		'de-mineral-water-mg-per-l',
		# 42376132
		{
			lc => "de",
			ingredients_text =>
				"Mineralwasser mit Natrium 19,7 mg/l, Magnesium 5,9 mg/l, Calcium 40,0 mg/l, Hydrogencarbonat 194 mg/l",
		}
	],
	[
		'it-mineral-water-mg-per-l',
		# 80418207
		{
			lc => "it",
			ingredients_text => "Bicarbonati 80 mg/l, Calcio 94.2 mg/l, Cloruri 17.9 mg/l, Sodio 10 mg/L",
		}
	],
	[
		'fr-mg-per-100-ml-and-dl',
		{
			lc => "fr",
			ingredients_text => "Eau, sucre, calcium 120 mg/100 ml, magnésium 5 mg/dl, sel 2 g/l, ferments 10 UFC/ml",
		}
	],
	# subscript digits in vitamin names
	[
		'de-vitamins-subscript-digits',
		{
			lc => "de",
			ingredients_text => "Zucker, Vitamine (B₁, B₂, B₆, B₁₂, C, E, D₃), Salz",
		}
	],
	[
		'es-vitamins-subscript-digits',
		{
			lc => "es",
			ingredients_text => "azúcar, vitaminas (B₁, B₂, B₆, B₁₂, D₃), sal",
		}
	],
	# HTML entities mangled into ",quot,"
	[
		'it-mangled-html-entities',
		# 8017596115225
		{
			lc => "it",
			ingredients_text =>
				"Farina di GRANO tenero tipo ,quot,0,quot, 32%, acqua, semi di chia ,quot,Salvia hispanica,quot, (2,7%), sale ,lt,1%",
		}
	],
	[
		'en-html-entities',
		{
			lc => "en",
			ingredients_text => "wheat flour type ,quot,0,quot,, water, salt &amp; pepper, sugar &lt;1%",
		}
	],
	# Portuguese origins in parenthesis: "origem", "país de origem"
	[
		'pt-origins-in-parenthesis',
		{
			lc => "pt",
			ingredients_text =>
				"Leite (Origem: UE), carne de porco (País de origem: Portugal), azeite (origem: Espanha, Itália), açúcar (país de origem: França), amido (de origem vegetal)",
		}
	],
	# "Denominação de Origem Protegida" is a label (PDO), not an origin statement
	[
		'pt-pdo-not-origin',
		{
			lc => "pt",
			ingredients_text =>
				"Queijo (Denominação de Origem Protegida), vinho (Denominação de Origem Controlada), leite (origem: Portugal)",
		}
	],
	# Portuguese vitamins enumeration
	[
		'pt-vitamins',
		{
			lc => "pt",
			ingredients_text => "Leite, vitaminas (B1, B2, B6, B12, C, D3), vitaminas A e E",
		}
	],
	# a single vitamin followed by an elided word must not be split into an enumeration
	# (the "d" of "d'origine" is not vitamin D)
	[
		'fr-vitamin-d3-d-origine',
		{
			lc => "fr",
			ingredients_text =>
				"Huile de colza vierge, Vitamine D3 d'origine végétale, vitamine E d’origine végétale, vitamines B6 et D, extrait riche en tocophérol.",
		}
	],
	# IT - frequent unknown Italian ingredients (cereals, sugars, fats, fibres)
	[
		'it-cereals-sugars-fats-fibres',
		{
			lc => "it",
			ingredients_text =>
				"Semola rimacinata di grano duro, acqua, legumi, gocce di cioccolato fondente 10%, olio di semi di girasole altoleico, palmisti, fibre alimentari, psillio, cruschello di frumento, granturco, amido di frumento deglutinato, zucchero impalpabile, melasso, zucchero grezzo di canna, lievito per panificazione, proteine vegetali idrolizzate, semola di mais",
		}
	],
	# IT - frequent unknown Italian ingredients (vegetables, fruits, fish, meat)
	[
		'it-vegetables-fish-meat',
		{
			lc => "it",
			ingredients_text =>
				"Lattughino verde, lattughino rosso, spinacino, cavolo nero, bieta, asparagi, barbabietola rossa, peperone rosso, cetriolo, fagioli di soia, amarena, armelline, cotenna, merluzzo, gamberetti, alga nori",
		}
	],
	# IT - frequent unknown Italian ingredients (dairy, ferments, eggs)
	[
		'it-dairy-ferments-eggs',
		{
			lc => "it",
			ingredients_text =>
				"Yogurt di latte intero, yogurt colato, fermenti lattici specifici vivi (Lactococcus cremoris, Leuconostoc mesenteroides), fermenti vivi, uova da galline allevate a terra, preparazione alla vaniglia, galattosio",
		}
	],
	# IT - storage, best before and other statements printed inside the ingredients list
	[
		'it-label-statements',
		{
			lc => "it",
			ingredients_text =>
				"Latte intero, zucchero, cacao magro (cacao: 25% min). Conservare in luogo fresco e asciutto, al riparo dalla luce. Dopo l'apertura conservare in frigorifero. Da consumarsi preferibilmente entro il: vedi retro. Confezionato in atmosfera protettiva. L'eventuale separazione dell'olio è un processo naturale. Prodotto nello stabilimento di Lavis (TN)",
		}
	],
	# IT - origin of the wheat (Italian pasta labelling), the milling country is not an origin
	[
		'it-origin-paese-di-coltivazione',
		{
			lc => "it",
			ingredients_text =>
				"Semola di grano duro, acqua. Paese di coltivazione del grano: Italia. Paese di molitura: Italia",
		}
	],
	# IT - percentages of the finished product
	[
		'it-percent-sul-prodotto-finito',
		{
			lc => "it",
			ingredients_text =>
				"Farina di mais 7% sul prodotto finito, zucchero, olio di semi di girasole 3% sul prodotto finito. Le percentuali sono espresse sul prodotto finito",
		}
	],
	# IT - fruit content of jams
	[
		'it-frutta-utilizzata',
		{
			lc => "it",
			ingredients_text =>
				"Pesche, zucchero, gelificante: pectina, correttore di acidità: acido citrico. Frutta utilizzata: 50 g per 100 g di prodotto finito",
		}
	],
	# European Portuguese (pt-PT) ingredient names: polme, alperce, sêmea, couratos, fiambre, colza...
	[
		'pt-european-portuguese-fruit-and-dairy',
		# based on real ingredient lists of Portuguese products (5601312078630, 5601312504337, 7613035619425)
		{
			lc => "pt",
			ingredients_text =>
				"Polme de Pêssego (55%), Polme de Maçã (35%), polme de manga, polme de pêra, polme de morango, alperce, framboesa, kiwi, tâmaras, frutos vermelhos, sólidos lácteos reconstituídos, matéria gorda láctea anidra, concentrado de minerais do leite, lactosoro ácido, ovo líquido, albumina de ovo, bifidobactérias, ricota, queijo emmental, pepitas de chocolate, chocolate negro, coco, açúcar de coco, oligofrutose, sêmea de trigo, trigo sarraceno, farinha de trigo espelta, farinha de alfarroba, óleo de girassol alto oleico, óleos vegetais (colza, palmoleína), matéria gorda vegetal, fibra de citrinos, fibra solúvel de milho, amido de tapioca, fécula de mandioca, concentrado de cenoura negra, bagas de goji, goma base, ésteres de esteróis vegetais.",
		}
	],
	[
		'pt-european-portuguese-meat-and-vegetables',
		# based on real ingredient lists of Portuguese products (8480000057815, 5601119007970, 5601240022088)
		{
			lc => "pt",
			ingredients_text =>
				"Perna de suíno (74%), carne de bovino, carne de vaca, frango, fiambre, entremeada de suíno, carnes separadas mecanicamente de frango, couratos, proteína de suíno, hemoglobina, feijão encarnado, feijão manteiga, massa de alho, malagueta, cravinho, ervas aromáticas, água, sal.",
		}
	],
	# Frequent Czech ingredients and additive class names
	[
		'cs-frequent-unknown-ingredients',
		{
			lc => "cs",
			ingredients_text =>
				"celozrnné ovesné vločky, kukuřičné lupínky, pšeničná sladová mouka, hrachová mouka, hrachová vláknina, citrusová vláknina, bambusová vláknina, karamelizovaný cukr, řepný cukr, kokosový cukr, javorový sirup, kakao se sníženým obsahem tuku, kakaové boby, čokoládový prášek, sezamová pasta, datlová pasta, rajčatový prášek, meruňkové pyré, jahodové pyré, višně, květák, ledový salát, černá mrkev, koncentrát z mrkve, kuřecí maso, bramborová bílkovina, bramborové vločky, mák, dýňová semínka, zeleninový vývar, pramenitá voda, himalájská sůl, jedlá sůl s jódem, řepkový lecitin, lékořicový extrakt, kypřící látky (uhličitany draselné), konzervanty (E202), nosič (E1520), balicí plyny (E941).",
		}
	],
	[
		'sk-frequent-unknown-ingredients',
		{
			lc => "sk",
			ingredients_text =>
				"pitná voda, soľ, cibuľa, zemiaky, mrkva, jahody, cuketa, datle, cícer, okara, múka pšeničná, múka sójová, zemiakový škrob, pšeničný škrob, rastlinné oleje, kokosový olej, rastlinné tuky, kokosový tuk, sušené odtučnené mlieko, mliečna bielkovina, hrachová bielkovina, odtučnený kakaový prášok, trstinový cukor, fruktóza, droždie, kvasničný extrakt, kvasný ocot liehový, koreniny, byliny, kurkuma, biele korenie, sušený cesnak, cesnak, koreň petržlenu, zelerové semeno, karamelový sirup, maltodextrín, prírodná minerálna voda, ryžové vločky, ľanové semienko, kvasný ocot vínny, kvasnicový extrakt, namočený cícer, horčičné semeno, petržlenová vňať, prírodná aróma, arómy, jogurtová kultúra, enzým laktáza, poleva, kyseliny (kyselina citrónová), regulátory kyslosti (citrany sodné), emulgátory (E471), stabilizátory (guma guar, xantánová guma), zahusťovadlá (metylcelulóza), antioxidanty (E300, E306), konzervačné látky (E202, disiričitan draselný), kypriace látky (uhličitany amónne), farbivá (karotény, amoniakový sulfitový karamel), protihrudkové činidlo (E551), zvýrazňovače chuti (E621), želírujúce látky (E440), polevové činidlá (E903), nosič (E1520), baliace plyny (E941), zvlhčovadlá (E422).",
		}
	],
	[
		'sl-ingredients-and-traces',
		{
			lc => "sl",
			ingredients_text =>
				"izvirska voda, fižol 38 %, pražena čebula, polnomastno mleko, lešnikova pasta, breskov sok, izvleček črnega čaja, koncentrirani izvleček pomaranče, kokošja maščoba, kokošje meso, rižev škrob, grahova moka, jajčni rumenjak, naravna aroma vanilije, pektini, natrijevi citrati, kalcijevi citrati. Lahko vsebuje sledi mleka, jajc, glutena, pšenice, rakov, rib, arašidov, oreškov, oreščkov, lešnikov, mandljev, listne zelene, gorčičnega semena, sezamovih semen, volčji bob, volčjega boba in sezama.",
		}
	],
	[
		'lv-oils-fibres-and-traces',
		{
			lc => "lv",
			ingredients_text =>
				"cukurs, augu eļļas (rapšu, rapšu sēklu, palmu, kokosriekstu), augu tauki (palmu, palmu kodolu, palmu sēklu), šķiedrvielas (kartupeļu, ceļmalītes), augu eļļas un tauki (saulespuķu, kokosriekstu), sāls. Var saturēt olas un sojas daļiņas.",
		}
	],
	[
		'lt-oils-fats-and-traces',
		{
			lc => "lt",
			ingredients_text =>
				"visų grūdo dalių kvietiniai miltai, cukrus, augaliniai aliejai (palmių, rapsų, saulėgrąžų), augaliniai riebalai (palmių branduolių, palmių, sviestmedžio), riebalai (kokosų), aliejai (rapsų, kukurūzų), palmių ir rapsų aliejus, druska. Gali turėti sojų pupelių ir kitų riešutų pėdsakų.",
		}
	],
	[
		'cs-oils-and-fats',
		{
			lc => "cs",
			ingredients_text =>
				"cukr, rostlinné tuky (palmový, palmojádrový, bambucký), rostlinné oleje (řepkový, slunečnicový), rostlinný olej (kokosový), rostlinný tuk: palmový, rostlinný tuk (řepkový), sůl",
		}
	],
	[
		'cs-frequent-unknown-ingredients-3',
		{
			lc => "cs",
			ingredients_text =>
				"texturovaná hrachová bílkovina, mlékařská kultura, mlékařské kultury, sýrařské kultury, mlékárenské kultury, mléčné kultury, sušený vaječný bílek, přírodní citronové aroma, ječná mouka sladová, mouka pšeničná sladová, xylanáza, dýňové semínko, startovací kultury, salát lollo bionda, bazalkové pesto, petržel hladkolistá, rýžová krupice, chilli koření, bílá cibule, nové koření celé, výtažek z bezového květu, fruktózový sirup, máselný tuk, hovězí maso, sirup z karamelizovaného cukru, pohanková mouka, citronová tráva, celozrnný oves, koncentrát ze spiruliny, žampiony, syrovátkový výrobek, červené fazole, škrob kukuřičný, cibule červená, kamenná sůl, sůl kamenná, drcená rajčata, banány, maltózový sirup, citronový olej, rajský protlak, rostlinný olej palmový, meduňka, koncentrát šťávy z černé mrkve, mrkvová šťáva, paprika zelená, rýžové vločky, bramborový protein, fosforečnany draselné, přírodní extrakt s vysokým obsahem tokoferolů, fosforečnany vápenaté, alginát sodný, citronan sodný, vinan draselný, extrakt z papriky, betakaroten, pyrofosforečnan železitý. Může obsahovat stopy mléka, ořechy, ořechů, mandlí, lískových ořechů, suché skořápkové plody, kešu ořechů, lepku, obiloviny obsahující lepek, pšenici, ryb, korýšů, lupiny, oxidu siřičitého, siřičitanů, sezamových semen.",
		}
	],
	[
		'lt-frequent-unknown-ingredients',
		{
			lc => "lt",
			ingredients_text =>
				"natūrali kvapioji medžiaga, varškė, joduotoji druska, kukurūzų kruopos, ruginiai miltai, augalinis aliejus, kiaulienos baltymai, mažesnio riebumo kakavos milteliai, sumažinto riebumo kakavos milteliai, jūros druska, kmynai, gliukozės ir fruktozės sirupas, pieno rūgšties bakterijų kultūros, pieno rūgšties bakterijos, invertuotas cukraus sirupas, kokosų riebalai, agurkai, spirito actas, razinos, fermentai, jautiena, šokolado gabaliukai, kviečių krakmolas, juodieji pipirai, apyniai, avietės, bananai, juodoji ceilono arbata, pomidorai, kefyrinis raugas, liesas pienas, mangai, obuolių tyrė, jogurtinių bakterijų kultūros, jogurto bakterijų kultūros, jogurto bakterijos, linų sėmenys, braškės, juodieji serbentai, natūrali vanilės kvapioji medžiaga, skrebučiai, sūrio milteliai, cukraus sirupas, gliukuronolaktonas, kiaulienos nugarinė, kukurūzų dribsniai, laktazės fermentas, mikrobiologinės kilmės fermentas, pomidorų milteliai, vyšnios, česnakas, oligofruktozė, saulėgrąžų sėklos, garstyčių sėklos, kvapioji rūkymo medžiaga, sojos baltymų izoliatas, sausas gliukozės sirupas, svogūnas, raudonos paprikos, raudonėliai, čiobreliai, kvapieji pipirai, kalendros, dašis, bazilikai, manų kruopų, saldžiųjų išrūgų milteliai, ementalio sūrio, vištų kiaušinių milteliai, kokoso aliejus, kiaulienos kumpis, sojų baltymų hidrolizatas, ryžiai, saldžiosios paprikos, palmių branduolių aliejus, palmių branduolių riebalai, alyvpalmių riebalai, sviestmedžių riebalai, sviestmedžio riebalai, taukmedžio riebalai, sviestmedžių aliejus, sviestmedžio aliejus, taukmedžio aliejus, avižų aliejus, natrio citratai, karotenai, difosfatai, pektinai, karminas, citrinos rūgštis, guaro guma, natrio sacharinas, taurinas, stabilizatoriai (E407), rūgštingumą reguliuojančios medžiagos (E331), konservantai (E200), dažikliai (E100), tirštikliai (E415), tešlos kildymo medžiagos (E500), antioksidantai (E306), saldikliai (E420), aromato ir skonio stiprikliai (E621), pakeistų savybių krakmolas (E1422), pagalbinė medžiaga (E1520), pagalbinės medžiagos (E1520), glazūros medžiaga (E903), glazūros medžiagos (E903), įpakavimo dujos (E941), propelentas (E942), propelentai (E942), izoliuojanti medžiaga (E385), izoliuojančios medžiagos (E385), rūgštys (E330), drėgmę išlaikančios medžiagos (E422). Gali turėti pieno, sojų pupelių, sezamo sėklų.",
		}
	],
	[
		'sl-oils-fats-and-starch',
		{
			lc => "sl",
			ingredients_text =>
				"Ovsena moka 29%, rastlinska maščoba (palmina, repična), rastlinska olja (repično, sončnično), rastlinske maščobe (palma, shea), rastlinske maščobe (palmova, repična), rastlinski maščobi (kokosova, palmova), rastlinsko olje (palmino, sončnica), rastlinske maščobe (palmine koščice, oljna palma, oljna ogrščica), rastlinska olja in maščobe (palmovo, sojino, laneno), škrob (koruzni, pšenični), olje palminih koščic, maščoba palminih koščic, sol.",
		}
	],
	[
		'hr-frequent-unknown-ingredients',
		{
			lc => "hr",
			ingredients_text =>
				"pšenično brašno T 850, pšenične bjelančevine, tapiokin škrob, dijetalna vlakna, vlakna cikorije, suncokretove sjemenke, integralne zobene pahuljice, pšenične klice, proteini graška, mliječni protein, sir mascarpone, zrnati sir, atlantski losos, životinjsko sirilo, kvaščevi ekstrakti, limunova kora, mladi luk, bijeli grah, aroma vanilina, natrijev alginat, eritritol, karminska kiselina, kolin klorid, vitamin A palmitat, željezo, kromov klorid, crni slanutak, zeleni grah, sok crvene naranče, ječmena krupica, pileća koža, zrna soje, zaštitne kulture, sredstvo za obradu brašna (E300), sredstva za želiranje (E440), tvar za rahljenje tijesta (E500), sekvestrant (E385), nosač (E1520), plinovi za pakiranje (E941).",
		}
	],
	[
		'et-frequent-unknown-ingredients',
		{
			lc => "et",
			ingredients_text =>
				"maitsetaimed, ürdid, sinepipulber, jodeeritud sool, joogivesi, suhkrusiirup, õunapüree, piimašokolaad, rukkijahu, hernevalk, meresool, rukkilinnasejahu, veiniäädikas, cayenne'i pipar, cayenne pipar, ensüümid, invertsuhkrusiirup, kartulihelbed, linnaseekstrakt, peedisuhkur, sidrunimahl, marineeritud kurk, mikrobioloogiline laap, modifitseeritud kartulitärklis, munakollasepulber, taimne kiud, täielikult hüdrogeenitud kookosõli, õunamahla kontsentraat, chia seemned, hernekiud, juustupulber, kanepijahu, kanepiseemned, kirsipüree, köögiviljad, küpsised, nisulinnasejahu, peedipulber, punapeet, puuviljapektiin, rabarberimahl, rafineeritud rapsiõli, rasvatu piim, riivsai, sealihavalk, sheaõli, suitsuaroom, toorjuust, tsitruskiud, täielikult hüdrogeenitud päevalilleõli, vaarikad, broileriliha, glükoosisiirupi pulber, loomne valk, apelsinimahl kontsentreeritud mahlast, hirveliha, kodujuust, kõvanisujahu, kaerapõhi, maasikamahl, pruun suhkur, rukkitäisterajahu, valge peakapsas, viinamarjamahl kontsentreeritud mahlast, kuivatatud sibul, piiritusäädikas, sealiha, broileri rinnafilee, hibiskus, seapekk, tainas, rukkipüülijahu, koorejäätis, vitamiin c, mononaatriumglutamaat, naatriumisoaskorbaat, trifosfaat, dekstriin, difosfaadid, guargummi, stabilisaatorid (E407), emulgaatorid (E471), värvaine (E160a), toiduvärvid (E150c), värvained (E100), antioksüdandid (E306), happed (E330), maitsetugevdajad (E621), maitsetugevdaja (E631), paakumisvastased ained (E551), vahutamisvastased ained (E900), kandeaine (E1520), kandeained (E1518), mahuained (E1200), emulgeerivad soolad (E339), tardained (E509), vahustusained (E999), želeerivad ained (E440), tarret andvad ained (E406), glaseerained (E903), niiskusesäilitajad (E422), modifitseeritud tärklised (E1422), pakendusgaas (E941), pakendusgaasid (E938), propellendid (E942), sekvestrandid (E385), magusained (E950), konservant (E202), konservandid (E211), jahu parendajad (E300).",
		}
	],
	[
		'sr-frequent-unknown-ingredients',
		{
			lc => "sr",
			ingredients_text =>
				"aroma, pšenično brašno, obrano mleko u prahu, surutka u prahu, suncokretovo ulje, biljna mast, biljno ulje, palmino ulje, maltodekstrin, kakao masa, laktoza, crni luk, punomasno mleko u prahu, krompirov skrob, ekstrakt kvasca, prirodna aroma, kokosovo ulje, mleko, morska so, senf, beli luk u prahu, svinjsko meso, koncentrat paradajza, pirinčano brašno, pšenični skrob, seme susama, lešnik, kikiriki, med, kurkuma, čokolada, pekarski kvasac, prezle, instant kafa, jogurtna kultura, maslinovo ulje, pšenični griz, kukuruz, ražano brašno, vinsko sirće, sušeni crni luk, mrkva, ruzmarin, šećer u prahu, beli pasulj, suvo grožđe, cimet, grašak, jodirana so, tunjevina, crni čaj, sojino ulje, mleveni crni biber, pšenično brašno t500, kakao prah sa redukovanim sadržajem kakao maslaca, mononatrijum glutaminat, natrijum hidrogenkarbonat, askorbinska kiselina, guar guma, karagenan, ksantan guma, natrijum nitrit, aspartam, difosfati, sorbitol, natrijum benzoat, kalcijum karbonat, sukraloza, kalcijum propionat, želatin, riboflavini, karoteni, vitamini, tiamin, kalcijum d pantotenat, taurin, emulgator (E471), emulgatori (E322), konzervans (E202), konzervansi (E211), antioksidans (E300), stabilizator (E407), stabilizatori (E412), zgušnjivač (E415), zgušnjivači (E410), sredstvo za dizanje testa (E500), sredstva za dizanje testa (E503), pojačivač arome (E621), pojačivač ukusa (E631), boje (E150d), modifikovani skrob (E1422), zaslađivač (E951), zaslađivači (E955), sredstvo za želiranje (E440), humektant (E422), regulatori kiselosti (E330), sredstvo protiv zgrudnjavanja (E551), sredstvo za tretiranje brašna (E300), sredstvo za glaziranje (E903), učvršćivač (E509). može sadržati tragove jezgrastog voća, lešnika, mleka, slačice, glutena, susama, sezama, lupine, soju.",
		}
	],
	[
		'cs-frequent-unknown-ingredients-2',
		{
			lc => "cs",
			ingredients_text =>
				"chilli, sóju, sóji, surový třtinový cukr, ibišek, petrželová nať, citronový koncentrát, švestky, sul, jablečný protlak, strouhaný kokos, sladká paprika, vanilkové aroma, zeleninová směs, citrónová šťáva, jedlá želatina, citrón, sezamová semínka, ředkev, pšeničná mouka hladká, bezvodý mléčný tuk, saturejka, škrobový sirup, extrakt z kurkumy, guma euchema, mandlová pasta, regulator kyselosti (E330). Muže obsahovat stopy mléka, celeru, hořčici.",
		}
	],
	[
		'ru-frequent-unknown-ingredients',
		{
			lc => "ru",
			ingredients_text =>
				"концентрат сывороточного белка, концентрат сывороточных белков, концентрат молочного белка, злаки, пищевые волокна, клетчатка, соль морская пищевая, экстракты пряностей, сухари панировочные, масло рапсовое, мука пшеничная хлебопекарная, молокосвертывающий ферментный препарат микробного происхождения, молокосвёртывающий ферментный препарат микробного происхождения, сливки нормализованные, нормализованные сливки, сливки из коровьего молока, изолят соевого белка, глютен пшеничный, шпик, мука кукурузная, закваска молочнокислых микроорганизмов, закваска мезофильных и термофильных молочнокислых микроорганизмов, закваска молочнокислых культур, экстракт дрожжей, изомальтоолигосахарид, белок соевый, шкурка свиная, клубни топинамбура, картофель свежий, инвертный сироп, сок лимона, сок лимона прямого отжима, вода питьевая подготовленная, питьевая вода, мука соевая, пшеничная клетчатка, клетчатка пшеничная, шоколад молочный, ароматизатор пищевой, ароматизаторы пищевые, ароматизатор, ароматизаторы, вкусоароматические вещества, чеснок сушеный, водорастворимые волокна кукурузы, овощи сушеные, сок лимона концентрированный, концентрированный сок лимона, филе куриное, масло кокосовое рафинированное, гороховый белок, белок гороховый, мука миндальная, сыворотка молочная, сырный порошок, сухой яичный белок, филе куриной грудки, морковь столовая свежая, ферментный препарат животного происхождения, огурцы свежие, масло ши, имбирь молотый, сироп глюкозный, белок молочный, моллюски, казеинат натрия, масло оливковое, пшеничный белок, зелень укропа, укроп свежий, семена горчицы, ароматизатор горчица, мясо птицы механической обвалки, мякоть кокоса, желток яичный, крупа гречневая, масло пальмовое рафинированное дезодорированное, маринад, печенье, текстурированный растительный белок, нитритная соль, растительные волокна, мясо куриное, чеснок молотый, чеснок сушёный молотый, лук зеленый, петрушка свежая, соус соевый, сок яблочный концентрированный, чабер, крахмал тапиоковый, темный шоколад, соя бобы, масло растительное рафинированное дезодорированное, уксус спиртовой, пюре из яблок, белок животный, коньяк, стружка кокосовая, морковь сушеная, сок яблочный, сахар молочный пищевой, сухой глюкозный сироп, хлопья картофельные, меланж яичный жидкий пастеризованный, молоко коровье цельное, орех мускатный, уксус рисовый, концентрированный сок черной моркови, экстракт ячменного солода, персиковое пюре, масло подсолнечное рафинированное высокоолеиновое, мальтодекстрин картофельный, сок ананаса концентрированный, курага, пюре из манго, сок апельсиновый, альфа токоферол, ацесульфам калия, цитраты натрия, трифосфаты, трикальций фосфат, стевиолгликозиды, стевия, эритрит, токоферолы, ацетаты натрия, полифосфат натрия, геллановая камедь, йодат калия, сахаринат натрия, тары камедь, камедь тары, диоксид кремния аморфный, диацетат натрия, агент антислеживающий e536, аскорбилпальмитат, агар агар, полидекстрозы, полидекстроза, камедь целлюлозы, эфиры полиглицерина и взаимоэтерифицированных рициноловых кислот, цитрат натрия 3 замещённый, глюконо дельта лактон, изомальт, гуанилат натрия, кислота аскорбиновая, эфиры глицерина и смоляных кислот, витамины, в6, витамин в6, витамин в12, в12, витамин с, витамин d3, d3, витамин в1, в1, витамин е, l карнитина l тартрат, агент антислеживающий (E551), антислеживающий агент (E551), носитель (E1520), глазирователь (E903). Может содержать следы кешью, глютена, пшеницы, злаков, ракообразных, яиц, яичных продуктов, рыбы, арахиса, сои, сою, молока, молочных продуктов, молочного белка, орехов, фундука, миндаля, грецкого ореха, пекана, ядер орехов, сельдерея, горчицы, кунжута, семян кунжута, диоксид серы, моллюсков.",
		}
	],
	[
		'ru-vitamins-list',
		{
			lc => "ru",
			ingredients_text => "витамины (B6, B12), витамин d3, d3",
		}
	],
	# Fat content of ingredients, stored in fat_percent or fat_in_dry_matter_percent (+ _min / _max),
	# and not taken as the percent of the ingredient
	[
		'fat-content-fr',
		{
			lc => "fr",
			ingredients_text =>
				"crème fraîche à 30% de matières grasses, lait entier (3,6% MG, origine France), fromage à 45% de MG sur extrait sec, Yogourt (lait pasteurisé avec au moins 3,8% de matière grasse), fromage frais à 40% de matière grasse 30%, mayonnaise allégée en matières grasses 20%, sel. 18% de matière grasse",
		}
	],
	[
		'fat-content-en',
		{
			lc => "en",
			ingredients_text =>
				"25% fat milk, cream (35% fat), cheese 45% fat in dry matter, cheese with 4% milk fat, 10% fat reduced cocoa powder, pork fat 20%",
		}
	],
	[
		'fat-content-de',
		{
			lc => "de",
			ingredients_text =>
				"Vollmilch 3,5% Fett, Sahne (30 % Fett), Joghurt mit 3,8 % Fett, Speisequark 40% Fett i. Tr., Milch (Fettgehalt 1,5%), fettarmes Kakaopulver 10%, Käse, 45 % Fett i.Tr.",
		}
	],
	[
		'fat-content-nl',
		{
			lc => "nl",
			ingredients_text => "volle melk met een vetgehalte van 3,5%, room 35% vet, Gouda 48+, kaas 48% vet i.d.s.",
		}
	],
	[
		'fat-content-es',
		{
			lc => "es",
			ingredients_text => "leche entera (3,6% materia grasa), nata (35% M.G.), leche con 3,5% de materia grasa",
		}
	],
	['fat-content-it', {lc => "it", ingredients_text => "panna 35% di grassi, latte 3,6% di materia grassa"}],
	['fat-content-pt', {lc => "pt", ingredients_text => "natas m.g. 35%, leite (3,5% m.g.), queijo"}],
	[
		'fat-content-sv',
		{
			lc => "sv",
			ingredients_text => "mjölk 3% fetthalt, grädde (40% fett), salt",
		}
	],
	['fat-content-da', {lc => "da", ingredients_text => "mælk (3,5% fedt), fløde 38% fedt, ost 45+"}],
	['fat-content-fi', {lc => "fi", ingredients_text => "maito (3,5% rasvaa), kerma 35% rasvaa"}],
	['fat-content-pl', {lc => "pl", ingredients_text => "mleko (3,2% tłuszczu), śmietana 30% tłuszczu"}],
	[
		'fat-content-cs',
		{
			lc => "cs",
			ingredients_text =>
				"sýr (tuk v sušině 30 %), kakaový prášek se sníženým obsahem tuku 10%, smetana 33 % tuku"
		}
	],
	[
		'fat-content-hu',
		{
			lc => "hu",
			ingredients_text =>
				"túró (zsírtartalom a szárazanyagban: 45%), tej (2,8% zsírtartalom), zsírszegény kakaópor 10%"
		}
	],
	['fat-content-ro', {lc => "ro", ingredients_text => "lapte 3,5% grăsime, grăsime vegetală 20%"}],
	# percent of the ingredient before its fat content, fat content in parentheses shared by 2 ingredients,
	# abbreviation with a dot before a separator
	[
		'fat-content-fr-2',
		{
			lc => "fr",
			ingredients_text =>
				"lait 90% à 3,5% de MG, lait et crème (35% MG), lait entier (3,6% M.G., origine France), sucre",
		}
	],
	# reduced fat names keep their fat content words and percent
	['fat-content-de-reduced', {lc => "de", ingredients_text => "Kakaopulver mit reduziertem Fettgehalt 10%, Zucker"}],
	[
		'fat-content-lv-reduced',
		{lc => "lv", ingredients_text => "kakao pulveris ar samazinātu tauku saturu 10%, cukurs"}
	],
	[
		'fat-content-it-reduced',
		{lc => "it", ingredients_text => "cacao in polvere a ridotto contenuto di grassi 10%, zucchero"}
	],
	[
		'fat-content-sl-reduced',
		{lc => "sl", ingredients_text => "kakav v prahu z zmanjšano vsebnostjo maščob 10%, sladkor"}
	],
	['fat-content-el', {lc => "el", ingredients_text => "στραγγιστό γιαούρτι 2% λιπαρών, γάλα (3,5% λιπαρά)"}],
	[
		'fat-content-hr',
		{lc => "hr", ingredients_text => "pasterizirano mlijeko s 3,2% mliječne masti, vrhnje (20% m.m.)"}
	],
	[
		'fat-content-ru',
		{
			lc => "ru",
			ingredients_text =>
				"Творог м. д. ж. 9% (молоко нормализованное, закваска), масло сливочное м.д.ж. 82,5%, сыр м.д. ж. в сухом веществе 45%, сливки массовая доля жира 33 %, масло сливочное м.д.ж. 82,5-85%, молоко с массовой долей жира не менее 3,2%, молоко жирностью 3,2%",
		}
	],
	[
		'fat-content-sl',
		{
			lc => "sl",
			ingredients_text =>
				"mleko (3,5% m.m.), smetana 30% mlečne maščobe, jogurt z najmanj 3,2% mlečne maščobe, sir 45% maščobe v suhi snovi, lešniki najmanj 13%",
		}
	],
	[
		'fat-content-sr',
		{
			lc => "sr",
			ingredients_text =>
				"mleko (2,8% m.m.), pavlaka 20% mlečne masti, sir 45% masti u suvoj materiji, mleko sa 3,2% mlečne masti",
		}
	],
	[
		'fat-content-lt',
		{
			lc => "lt",
			ingredients_text => "pienas (2,5% riebumo), grietinė 30% riebalų, sūris 45% riebalų sausosiose medžiagose"
		}
	],
	[
		'fat-content-lv',
		{
			lc => "lv",
			ingredients_text =>
				"piens (2% tauku), krējums 30% tauku, siers 45% tauku sausnā, piens ar tauku saturu 3,2%"
		}
	],
	[
		'fat-content-et',
		{
			lc => "et",
			ingredients_text =>
				"piim (2,5% rasva), koor 35% rasva, juust 45% rasva kuivaines, piim rasvasisaldusega 3,5%"
		}
	],
	[
		'fat-content-sk',
		{
			lc => "sk",
			ingredients_text =>
				"mlieko (3,5% tuku), smotana 33% tuku, syr (tuk v sušine 45%), mlieko s obsahom tuku 1,5%"
		}
	],
	[
		'fat-content-bg',
		{
			lc => "bg",
			ingredients_text => "прясно мляко 3% масленост, сметана (30% мазнини), сирене 45% мазнини в сухото вещество"
		}
	],
	[
		'fat-content-nb',
		{
			lc => "nb",
			ingredients_text => "melk (3,5% fett), fløte 38% fett, ost 45% fett i tørrstoff, melk med fettinnhold 1,5%"
		}
	],
	[
		'nb-frequent-unknown-ingredients',
		{
			lc => "nb",
			ingredients_text =>
				"natriumcitrat, natriumklorid, meierismør, naturlig vaniljearoma, eplejuicekonsentrat, fullkornsspeltflak, kokosflak, hvetemaltmel, maltet hvetemel, sideflesk av svin, hvitvinseddik, gulrøtter, semolina durumhvetemel, semolina durumhvete, fjørfeekstrakt, vårløk, åkerbønner, sitrusfiber, soppekstrakt, kardemomme, melkeprotein, hvitløkspulver, naturlige aromaer, fettredusert kakao, vaniljearoma, pekannøtter, maltodextrin, melis, sakkarose, nellik, risstivelse, glykosesirup, invertsukkersirup, sirup av invertsukker, invertsirup, soyabønner, muskat, muskatnøtt, rosiner, helmelkspulver, sheaolje, valnøtter, valnøtt, tomatkonsentrat, tomatpasta, dextrose, laktase, appelsinjuice fra konsentrat, havrekli, sammalt rug, smøraroma, sitronsaft, mango, soyaprotein, gressløk, tørket løk, extra virgin olivenolje, ekstra jomfru olivenolje, soyalecithin, drue, fersken, sitronjuice fra konsentrat, naturlig appelsinaroma, konsentrert tomatpuré, knuste tomater, konsentrert smør, smørolje, svinelever, makrellfilet, rømme, kyllingfilet, kikerter, tørrgjær, mangopuré, alkohol, svisker, svinefett, grønn paprika, potetflak, dadler, sammalt rugmel, fullkornsmel av rug, smaksstoffer, havreflak, kullsyret vann, grønn pepper, salt tilsatt jod, svineprotein, chilli, eggepulver, heleggpulver, røkt paprika, konsentrert sitronjuice, sitronkonsentrat, destillert eddik, svart gulrot, byggflak, guava, havrefiber, hyllebærkonsentrat, hvetemalt, pinjekjerner, siktet rugmel, edamer, kokosnøttolje, agurker, maiskjerner, glukosefruktosesirup, naturlig sitronaroma, grønn chili, tørket hvitløk, hvitløkspuré, laurbærblad, spriteddik, palmekjernefett, kefirkultur, fullkornshvete, kyllingskinn, myseprodukt, maisgryn, bambusfiber, hydrolysert soyaprotein, galanga, rips, kyllingaroma, makadamianøtter, hyllebærjuice, kostfiber, agavesirup, erteprotein, svor, xylanase, glykose, gul løk, sulfitter, linser, tørket glukosesirup, epler, appelsinskall, hvitløksekstrakt, glukuronolakton, ferskenjuice, fullkornsmel av hvete, natriumdifosfat, dinatriumdifosfat, trikalsiumfosfat, glyserol, pektin, gummi arabicum, akasiegummi, arabisk gummi, lecitin, lecithin, antocyaner, cellulosegummi, steviolglykosid, tokoferolrik ekstrakt, natriumfosfater, gellan-gummi, gellangummi, melkesyreestere av mono- og diglyserider av fettsyrer, ammoniumklorid, polydekstrose, kaliumjodat, guargummi, vinsyre, kalsiumfosfater, kalsiumfosfat, dikaliumfosfat, beta-apokarotenal, natriumdiacetat, mononatriumglutamat, kaliumfosfater, natriumpropionat, ammoniumkarbonater, kaliumkarbonater, sorbitolsirup, natriumbicarbonat, natriumsakkarin, aspartame, acesulfame-k, amylase, invertase, briljantblå fcf, natriumbensoat, nisin, curcumin, metylcellulose, inositol, cyanokobalamin, salterstatter (E508). Kan inneholde spor av melk, pekannøtter, pekannøtt, pistasjnøtter, makadamianøtter, macadamianøtter, pistasjenøtter, peanøttolje, skalldyr, krepsdyr, bløtdyr, lupin, sulfitter, sulfitt.",
		}
	],
	[
		'ru-sugar-statement',
		{
			lc => "ru",
			ingredients_text =>
				"Творог (молоко нормализованное, закваска), масло сливочное, сыр, сливки, сметана, сахар. Содержат сахара природного (естественного) происхождения.",
		}
	],
	[
		'sv-recognise-origin-odlat-i',
		{
			# https://se.openfoodfacts.org/product/7318690501237/penne-rigate-ica-basic
			lc => "sv",
			ingredients_text => "Mjöl av _vete_* och _durumvete_**, vatten. *Odlat i: Lettland. **Odlat i: EU/icke EU.",
		}
	],
	[
		'sv-label-statements-are-not-ingredients',
		{
			lc => "sv",
			ingredients_text =>
				"Laxfilé 97%, salt, socker*. Enstaka ben kan förekomma. Kan innehålla spår av nötter (inga jordnötter). *Ursprung: Sverige. Fött, uppfött och slaktat i Sverige. Förpackad i en skyddande atmosfär. Förvaras svalt och torrt. Bäst före: se botten. Nettovikt: 250 g. Näringsvärde per 100 g. Energi 195 kJ, varav mättat fett 1,5 g, Energidryck.",
		}
	],
	[
		'et-dash-before-and-is-not-a-separator',
		{
			lc => "et",
			ingredients_text =>
				"vesi, happesuse regulaator - sidrunhape, looduslik lõhna - ja maitseaine, looduslikud lõhna- ja maitseained, lõhna- ja maitseaine - vanilliin.",
		}
	],
	[
		'et-oils-and-fats',
		{
			lc => "et",
			ingredients_text =>
				"suhkur, taimne rasv (palmi, kookos), taimne õli (rapsi), taimsed õlid (palmi, shea, palmituuma), taimsed rasvad (rapsi-, palmi-, kookos-), täielikult hüdrogeenitud taimne rasv (kookos), taimsed õlid muutuvas suhtes (rapsi, palmi), sool, kookos, vitamiinid (C, D, B9, K2, PP).",
		}
	],
	[
		'et-sh-sub-ingredients',
		{
			lc => "et",
			ingredients_text =>
				"emulgaator (letsitiin sh soja), vürtsid (sh sinep, must pipar), maitsetaimed sh seller, lõhna - ja maitseained (sh. vanilliin), vürtsid (sh.kaneel), sheaõli, sool.",
		}
	],
	[
		'et-sh-without-brackets',
		{
			lc => "et",
			ingredients_text => "maitsetaimed sh seller, vürtsid, suhkur, maltodekstriin.",
		}
	],
	[
		'et-cocoa-claims',
		{
			lc => "et",
			ingredients_text =>
				"suhkur, kakaovõi, kakaomass. Kakao: vähemalt 30% piimašokolaadis. Šokolaadis kakaod vähemalt 47%. Piimašokolaad sisaldab lisaks kakaovõile ka teisi taimseid rasvu. Tume šokolaad Kakao sisaldus vähemalt 50%. Sisaldab fenüülalaniini allikat.",
		}
	],
	[
		'lv-frequent-unknown-ingredients',
		{
			lc => "lv",
			ingredients_text =>
				"kakao masa, saldais krējums, vanilīns, šokolāde, lauru lapas, sinepju pulveris, maizes raugs, pārtikas ražošanas sāls, vārāmā sāls, dzērvenes, garšaugi, ābolu biezenis, želatīns, pārtikas želatīns, kefīrs, kokosriekstu ella, rafinēta rapšu eļļa, ķiploku pulveris, ķirbju sēklas, citronu sulas koncentrāts, olu pulveris, bietes, rabarberi, siera pulveris, tomāti, zemeņu biezenis, dabīgs minerālūdens, ierauga kultūra, palmu ella, sausie sīpoli, kaltēti sīpoli, grauzdēti zemesrieksti, kviešu iesala milti, olu dzeltenuma pulveris, tomātu biezenis, apelsīnu sula, augu ella, augu eļļa, baltie galviņkāposti, emulgators sojas lecitīni, ferments laktāze, fruktozes glikozes sīrups, glikuronolaktons, kakao pulveris ar samazinātu tauku saturu, krustnagliņas, margarīns, melno burkānu koncentrāts, mencu aknas, nātrija ciklamāts, pastinaks, pūdercukurs, rīsu ciete, smaržīgie pipari, teksturēts zirņu proteīns, zemenes, zirnīši, čili, auzu pārslas pilngraudu, kviešu ieraugs, kviešu olbaltumvielas, rudzu pārslas, sojas olbaltumviela, sviests saldkrējuma, acerolas milti, aromatizētājs vanilīns, cāļa ādas, vistu ādas, cūku tauki, iebiezināts piens ar cukuru, mehāniski atdalīta cāļa gaļa, melno burkānu sulas koncentrāts, pelēkie zirņi, rudzu ieraugs, rudzu iesala milti, skumbrijas scomber scombrus, ābolu sulas koncentrāts, dabīga ābolu sula, miežu putraimi, vaniļas cukurs, mandeļu skaidiņas, apelsīnu miziņa, rīsu proteīns, sarkanie asie pipari, citrons, avene, vistas krūtiņas fileja, selerijas sakne, cieto kviešu mannas putraimi, vistas gaļa, cūkgaļas olbaltumvielas, pākšu pupiņas, sēņu pulveris, sojas pupiņu milti, pektīns, nātrija citrāti, dzeramā soda, kalcija citrāts, karotīni, rozmarīna ekstrakts, trinātrija citrāts, karmīns, vitamīns b12, krāsvielas (E100), pārtikas krāsviela (E100), pārtikas krāsvielas (E100), biezinātāji (E415), stabilizators (E407), antioksidanti (E306), maizes uzlabotājs (E300), modificētā ciete (E1422), modificētās cietes (E1422), nesējviela (E1520), nesējvielas (E1520), skābes (E330), pretsalipes vielas (E551), putu dzēsēji (E900), apjoma palielinātāji (E1200), cietinātāji (E509), putu veidotāji (E999), recinātāji (E440), glazētājvielas (E903), mitrumuzturētāji (E422), aizsarggāze (E941), aizsarggāzes (E941), propelenti (E942), irdinātāji (E500), sekvestranti (E385), miltu apstrādes līdzekļi (E300). Var saturēt piena, riekstu, riekstus, citus riekstus, citu riekstu, citu riekstu daļiņas, mandeļu, zemesriekstu, zemesriekstus, olu, olu daļiņas, pienu, piena daļiņas, seleriju, sinepju, lupīnu, soju, sojas produktu, sojas daļiņas, sezama sēklu, sezama sēklu daļiņas, kviešu daļiņas.",
		}
	],
	[
		'fi-frequent-unknown-ingredients',
		{
			lc => "fi",
			ingredients_text =>
				"silava, salaattisekoitus, kuorittu soijapapu, vadelmahillo, e322 soijalesitiini, entsyymit, vihreä papu, kevätsipuli, oligofruktoosikuitu, suippokaali, e322 auringonkukkalesitiini, jääsalaatti, chilitahna, glukoosifruktoosisiirappi, savupaprika, sushiriisi, granola, kananmunan keltuainen, omenaviinietikka, hiilihappopitoinen vesi, poltettu sokeri, siipikarjanrasva, linssiproteiini, rasvaton maito jauheesta, puristettu kookospähkinä, ksantaani, rasvahappojen monoglyseridi, rasvahappojen monoglyseridit, rasvahappojen diglyseridi, rasvahappojen diglyseridit, pyridoksiini, happamuudensaatoaine (E331), sailontaaine (E200), kantaja-aineet (E1520), kantaja-aine (E1520), kiillotusaineet (E903), kiillotusaine (E903), jauhon käsittelyaineet (E300), jauhon käsittelyaine (E300), aromivahventeet (E621), antioksidantit (E306), elintarvikevärit (E100), sakeutusaine (E415), sakeutusaineet (E415). Saattaa sisältää maito, spelttivehnä, spelttivehnää, kamut-vehnä, kamut-vehnää, muuta gluteenia sisältävää viljaa, soijan.",
		}
	],
	[
		'sl-processing-and-frequent-unknown-ingredients',
		{
			lc => "sl",
			ingredients_text =>
				"durum pšenica, olivno olje, kumin, grahov škrob, sušena čebula, sušeni česen, luščine svetlega trpotca, sirilo mikrobnega izvora, aromi, alkohol, žafranika, kokosov oreh, redkev, pšenični slad, robide, popečeni kruhki, ječmenov zdrob, zgoščeni sok rdeče pese, višnjev sok, zgoščeni sok črnega korena, breskve, sladka smetana, čebula, pasterizirano mleko, fermentirana smetana, sušeno korenje, dehidrirana čebula, popolnoma hidrogenirana kokosova maščoba, hidrogenirano palmino olje, rehidrirano posneto mleko, olupljeni mandlji, pražena kava, mleta kava, kuhana čičerika, sterilizirana smetana, liofilizirane maline, nariban kokos, homogenizirano mleko. lahko vsebuje sledi mleka, lupinasto sadje, lupinastega sadja, pistacije.",
		}
	],
	[
		'sr-frequent-unknown-ingredients-round-2',
		{
			lc => "sr",
			ingredients_text =>
				"suncokretovo, suncokretovo biljno ulje, kokosovo, palmina, palmino, lešnici, kukuruzni maltodekstrin, začin, repičino, uljane repice, ekstrakt paprike, kukuruzno brašno, kakao buter, čokolada u prahu, kaša jagode, slatka pavlaka, heljdino brašno, pirinač, koncentrisani sok limuna, proteini mleka, acerola u prahu, jabuka, kokosova, kvaščev ekstrakt, lan, čili u prahu, starter kultura, modifikovani krompirov skrob, vlakna graška, pileće kožice, jagode, hidrolizovani biljni protein, palmin olein, belance u prahu, koncentrovani sok od jabuke, suncokretova, maltozni sirup, sojini proteini, smeđi šećer, cvekla, prirodna aroma limuna, potpuno hidrogenizovana palmina mast, kafa, seme lana, sok od breskve, krastavac, pileće meso, kukuruz šećerac, alkoholno sirće, alkohol, kanola ulje, crni biber, jestivi želatin, crveni pasulj, potpuno hidrogenizovano palmino ulje koštice, spanać, kajsija, estri mono- i diacetilvinske kiseline i mono- i diglicerida masnih kiselina, mono- i diacetil estri vinske kiseline mono i diglicerida masnih kiselina, mono i diacetil estri vinske kiseline, l-askorbinska kiselina, silicijum dioksid, lecitini, karamel amonijačni, jabučna kiselina, natrijum-acetati, pektini, poliglicerolpoliricinoleat, amonijum-karbonati, natrijum-fosfati, natrijum-eritorbat, kalcijum hlorid, dl-α-tokoferilacetat, dl-alfa-tokoferil-acetat, kiselina (E330), kiseline (E330).",
		}
	],
	[
		'sr-and-in-lists',
		{
			lc => "sr",
			ingredients_text =>
				"šećer, emulgatori (sojin lecitin i E476), vitamini (A i D), sredstva za dizanje testa (E503 i E500).",
		}
	],
	[
		'sr-roman-numeral-and-elided-pairs',
		{
			lc => "sr",
			ingredients_text =>
				"meso I kategorije, svinjsko meso I kategorije, pileće meso prve kategorije, pšenične i ovsene pahuljice.",
		}
	],
	[
		'sk-oils-fats-and-traces',
		{
			lc => "sk",
			ingredients_text =>
				"cukor, rastlinné tuky (palmový, palmojadrový), rastlinné oleje (repkový, slnečnicový, v rôznych pomeroch), rastlinný olej (kukuričný), rastlinný tuk (kokosový), soľ. Môže obsahovať stopy arašidov, sezam a iné orechy.",
		}
	],
	[
		'sk-frequent-unknown-ingredients-round-2',
		{
			lc => "sk",
			ingredients_text =>
				"izoglukózový sirup, červená paprika, pšeničná bielkovina, ražná múka, tekvicové semená, jahodové pyré, lesné jahody, glukózo-fruktózový sirup, sójové lecitíny, lieskovooriešková pasta, vanilkový extrakt, sója, dymová aróma, kukuričná krupica, maslový tuk, mikrobiálne syridlo, citrusová vláknina, jedlá morská soľ, sušená sladká srvátka, čili, extra panenský olivový olej, ryžový škrob, invertný cukrový sirup, sirup z invertného cukru, lieskovce, cibuľový prášok, kokos, celozrnné ovsené vločky, odtučnená sójová múka, muškátový orech, červená repa, rastlinný olej slnečnicový, zmes korenín, hrachová vláknina, kokosový krém, mlieko sušené odtučnené, sušené mlieko odtučnené, paradajkový koncentrát, kukurica, jablká, sušený glukózový sirup, koncentrát citrónovej šťavy, pohánková múka, alkohol, koreninové extrakty, kakaový prášok so zníženým obsahom tuku, koncentrát spiruliny, kvasnice, odtučnené mlieko, rímska rasca, kakaová pasta, melasa z trstinového cukru, paradajková šťava, celozrnná jačmenná múka, celozrnná ražná múka, extrakt z jačmenného sladu, kardamóm, sirup z karamelizovaného cukru, koncentrát z čiernej mrkvy, citrónová šťava, karamelizovaný cukor, hrachový bielkovinový izolát, pšeničný bulgur, prírodný paprikový extrakt, hroznový cukor, čierna ríbezľa, ibištek, palmojadrový olej, palmojadrový tuk, kukuričný olej, ľanový olej, sójový olej, tokoferolový extrakt, pektíny, invertáza, octany sodné, sorbitoly, fosforečnany sodné, askorbylpalmitát. Môže obsahovať mlieko, orechov, škrupinové plody, lieskové orechy, sezam, semená sezamu, pšenicu, obilniny obsahujúce glutén, lepku.",
		}
	],
	[
		'hr-frequent-unknown-ingredients-round-2',
		{
			lc => "hr",
			ingredients_text =>
				"bha, kalijevi tartrati, magnezijeve soli masnih kiselina, visoko fruktozni sirup, integralne ječmene pahuljice, vino marsala, brašno pšeničnog slada, integralno pirovo brašno, ljuti feferon, teksturirane bjelančevine graška, integralne pšenične pahuljice, jalapeño papričice, mliječne kulture, bobice bazge.",
		}
	],
	[
		'hr-yeast-extract',
		{
			lc => "hr",
			ingredients_text => "voda, sol, kvaščevi ekstrakti, šećer, ekstrakt kvasca, suncokretovo ulje.",
		}
	],
	[
		'cs-fat-and-oil-lists',
		{
			lc => "cs",
			ingredients_text =>
				"rostlinné tuky (slunečnicový, řepkový, palmový), rostlinné tuky (palmový, olivový), rostlinné oleje (slunečnicový, řepkový, olivový), sůl",
		}
	],
	[
		'lt-fat-and-oil-lists',
		{
			lc => "lt",
			ingredients_text =>
				"augaliniai riebalai (saulėgrąžų, rapsų, palmių), augaliniai riebalai (saulėgrąžų, kukurūzų), augaliniai riebalai (alyvpalmių, alyvpalmių branduolių), augaliniai aliejai (alyvpalmių branduolių), augaliniai aliejai (saulėgrąžų, rapsų, kukurūzų), druska",
		}
	],
	[
		'lv-fat-and-oil-lists',
		{
			lc => "lv",
			ingredients_text =>
				"augu tauki (saulespuķu, rapšu, palmu), augu eļļa (saulespuķu, rapšu sēklu), augu eļļas un tauki (saulespuķu, rapšu, palmu), augu tauki un eļļas (kokosriekstu, rapšu sēklu), sāls",
		}
	],
	# Bulgarian "и" (and) and "или" (or) separate ingredients
	[
		'bg-and-in-lists',
		{
			lc => "bg",
			ingredients_text =>
				"захар, палмово масло и слънчогледово масло, какаово масло, сол и вода, емулгатори: соев лецитин и E476, лешници или бадеми.",
		}
	],
	[
		'bg-frequent-unknown-ingredients',
		{
			lc => "bg",
			ingredients_text =>
				"чубрица, витамин с, витамин E, пастьоризиран яйчен меланж, суха суроватка, какаова глазура, растителна мазнина палмова, растителна палмова мазнина, сирище, мая за сирене, какаов крем, слънчогледово растително масло, палмово олио, суха сладка суроватка, цикламат, цикламати, брашно пшенично тип 500, крема сирене, пивоварен ечемик, млечна суроватка, хмелов екстракт, йогурт, вафлени кори, рафинирани растителни масла, сладка суроватка, тъмен шоколад, хидролизиран растителен протеин, сух яйчен жълтък, соев протеин изолат, дрожди, сирищни ензими с животински произход, лют червен пипер, зърнени култури, млечнокисели бактерии, корнфлейкс, дрождев екстракт, сирене моцарела, сирене гауда, пшеничен белтък, млян черен пипер, текстуриран грахов белтък, брашно от щир, яйчен меланж, сух яйчен меланж, сушен яйчен меланж, витамин в6, калциев d пантотенат, витамин в1, натриев стеароил 2 лактилат, e160а, глицеролови естери на дървесни смоли, карбоксиметил целулоза, натриев изоаскорбат, натриев дифосфат, полиглицеролови естери на мастните киселини, натриев кисел пирофосфат, стевиолови гликозиди от стевия, киселинен регулатор (E331), регулатори на киселинност (E331), влагозадържащи агенти (E422), овлажнител (E422), овлажнители (E422), агент за обработка на брашно (E300), агент за обработка на брашна (E300), агенти за обработка на брашно (E300), подобрител на брашното (E300), подобрител за брашно (E300), подобрители на брашно (E300), киселини (E330), антислепващи агенти (E551), антипенители (E900), пълнители (E1200), носител (E1520), носители (E1520), втвърдители (E509), пенообразувател (E999), пенообразуватели (E999), пенител (E999), желиращи агенти (E440), глазиращи агенти (E903), опаковъчни газове (E941), пропелент (E942), пропеленти (E942), комплексообразувател (E385), подобрител на вкуса (E621), подобрители на вкуса (E621). Продуктът може да съдържа следи от соя, сусамено семе, мляко на прах, сухо мляко, суроватка на прах, млечни протеини, яйчен меланж, яйчни продукти, яйчен протеин, соев лецитин, соеви продукти, пшенично нишесте, зърнени култури съдържащи глутен, съдържащи глутен зърнени култури, орехови ядки.",
		}
	],
	[
		'sv-frequent-unknown-ingredients',
		{
			lc => "sv",
			ingredients_text =>
				"kollagenhydrolysat, goudaost, kapris, cottage cheese, karamellsocker, potatisfibrer, växtoljor, sojaproteinisolat, vassleproteinisolat, fett från kyckling, fett från nötkött, vetegluten, galangal, galangarot, pistage, solrosfröolja, majsolja, nordhavsräkor, naturligt aromämne, sardeller, bladpersilja, sidfläsk av gris, kalvfond, naturlig vitlöksarom, mâchesallat, kromklorid, arabiskt gummi, riboflaviner, klorofyllinkopparkomplex, naturliga färgämnen (E100), antioxidanter (E306), bärare (E1520), förpackningsgaser (E941), drivgaser (E942), mineralämnen (E170). Kan innehålla spår av mjölk, kamutvete, sötmandel, pistaschnöt.",
		}
	],
	[
		'et-frequent-unknown-ingredients-round-2',
		{
			lc => "et",
			ingredients_text =>
				"naatriumvesinik glutamaat, tokoferoolide segu, kaaliumfosfaadid, modifitseeritud riisitärklis, sojavalgud, tapiokitärklis, sojavalgu kontsentraat, suhkruhernes, maasikad, musta porgandi mahlakontsentraat, kohupiim, piimavalk, porgandid, tekstureeritud hernevalk, riisi valk, pärmi ekstrakt, loorberilehed, rosinad, rasvata piimapulber, rasvata piima pulber, piimhappebakter, piimhappekultuur, sojaletsitiinid, roosuhkur, maisiõli, piimavadaku pulber, sheapähkliõli, võiseemikurasv, kookoserasv, palmituumarasv, päevalillerasv, vitamiin d3.",
		}
	],
	[
		'en-india-frequent-unknown-ingredients',
		{
			lc => "en",
			ingredients_text =>
				"Bengal gram flour (besan), split pulse moong (moong dal), split pulse bengal gram (chana dal), moth dal, vanaspati, choco chips, popping corn, schezwan pepper",
		}
	],
	[
		'id-frequent-unknown-ingredients',
		{
			lc => "id",
			ingredients_text =>
				"garam, perisa sintetik, tepung terigu, maltodekstrin, perisa alami, kacang tanah, rempah rempah, rempah, ekstrak ragi, lemak nabati, sirup glukosa, susu skim bubuk, ekstrak malt, kakao massa, padatan susu, dekstrosa, gula pasir, oat, pasta tomat, susu bubuk, susu bubuk full cream, pati jagung, pati tapioka, sayuran kering, kecap manis, bawang goreng, kakao bubuk, mustard bubuk, pati gandum, telur bubuk, krimer, rumput laut kering, tomat, cabe bubuk, cuka, ikan sarden, kafein, sereal, sirup jagung tinggi fruktosa, bawang bombay bubuk, cabe, gula halus, dekstrosa monohidrat, kentang, bawang bombay, kalium sorbat, asesulfam k, sukralosa, dinatrium 5 ribonukleotida, dinatrium 5' ribonukleotida, askorbil palmitat, mononatrium l glutamat, asam askorbat, trinatrium sitrat, kalsium laktat, dinatrium 5' guanilat, dinatrium 5 guanilat, dinatrium 5' inosinat, dinatrium 5 inosinat, tokoferol, gom xanthan, kalium klorida, asam fosfat, amonium bikarbonat, magnesium karbonat, natrium sitrat, natrium askorbat, zat besi, penguat rasa (E621), pengawet (E200), pengembang (E500), penstabil (E407), pengemulsi (E181), pemanis buatan (E420), antioksidan (E306), sekuestran (E385), pengental (E415), pati termodifikasi (E1422), pewarna alami (E100), antikempal (E551), anti kempal (E551).",
		}
	],
	[
		'ar-frequent-unknown-ingredients',
		{
			lc => "ar",
			ingredients_text =>
				"دقيق القمح, ليسيثين الصويا, شراب الجلوكوز, أولين النخيل, زبدة كاكاو, عجينة كاكاو, كتلة الكاكاو, فانلين, البصل, نكهة طبيعية, مالتوديكسترين, مالتودكسترين, البندق, البيض, الفانيليا, بودرة الكاكاو, بودرة كاكاو, زيت نخيل, مسحوق البصل, مسحوق الثوم, مسحوق الخبيز, نشاء البطاطس, نشاء الذرة المعدل, القمح, بودرة حليب منزوع الدسم, حبوب تحتوي على الغلوتين, دهن النخيل, زيت دوار الشمس, شوكولاتة بالحليب, مسحوق مصل الحليب, نكهة صناعية, سيترات الصوديوم, حامض الستريك, حمض الستريك, إي ٤٠٧, إي٤٧٥, الانثوسيانين, تارترازين, إي 500, إي ٣٢٢, حمض اللاكتيك, حمض الماليك, صمغ الزانثان, غليسيرول, فيتامينات, فيتامين ب12, فيتامين أ, مستحلب (E181), مواد حافظة (E200), لون (E100), ألوان (E100), مواد رافعة (E500), عوامل رفع (E500), منظم حموضة (E331), منظم الحموضة (E331), مادة منظمة للحموضة (E331), منظمات الحموضة (E331), محسنات النكهة (E621), محسن نكهة (E621), مادة مرطبة (E422), مرطب (E422), مادة مثبتة (E407), مانع للتكتل (E551), مانع تكتل (E551), نشاء معدل (E1422), مادة حمضية (E330), مواد حمضية (E330).",
		}
	],
	[
		'tr-oil-lists',
		{
			lc => "tr",
			ingredients_text =>
				"Bitkisel Yağ (Palm, Ayçiçek, Pamuk, Kanola), bitkisel yağlar (palm çekirdek, hindistan cevizi), bitkisel yağ (palm, palm çekirdeği), bitkisel sıvı yağ (fındık, mısır, soya, kolza, susam), palm ve ayçiçek bitkisel yağı, tuz",
		}
	],
	[
		'et-frequent-unknown-ingredients-round-3',
		{
			lc => "et",
			ingredients_text =>
				"valge sinepi seemned, hemoglobin, kirss, värskelt purustatud tomatid, pastöriseeritud rasvata piim, vähese rasvasisaldusega kakaopulber. Võib sisaldada pähklid, pähkleid, pähklite, teisi pähkleid, muid pähkleid, erinevaid pähkleid, pähklite jälgi, pähklite jääke, mandleid, mandlit, metsapähkleid, metspähkleid, sarapuupähkleid, sarapuupähklit, kašupähkleid, maapähkleid, maapähklit, maapähklite, gluteeni, gluteeni sisaldavaid teravilju, teisi gluteeni sisaldavaid teravilju, kaera, rukki, sinepit, sinepi, sellerit, seesamiseemneid, seesamiseemnete, seesamiseemnete jälgi, munatooteid, piimatooteid, piimavalku, soja osakesi.",
		}
	],
	[
		'tr-frequent-unknown-ingredients',
		{
			lc => "tr",
			ingredients_text =>
				"aroma vericiler, aroma verici, ayçiçek lesitini, peyniraltı suyu tozu, tam yağlı süt tozu, tam yağlı süttozu, invert şeker şurubu, süt proteini, doğal aroma verici, doğal aroma vericiler, pirinç unu, peynir mayası, dekstroz, hindiba kökü lifi, çilek, elma suyu konsantresi, bitkisel lif, maya ekstraktı, yoğurt kültürü, çözünebilir kahve, patates nişastası, nohut unu, baharatlar, baharat, pancar şekeri, inülin, yağsız süttozu, tam buğday unu, keten tohumu, içme suyu, domates salçası, hurma suyu konsantresi, buğday nişastası, hurma suyu, doğal mineralli su, mısır irmiği, dana yağı, çay ekstraktı, bezelye proteini, sodyum siklamat, palm olein yağı, palm çekirdeği, portakal suyu konsantresi, piliç eti, vişne, sakız mayası, durum buğdayı irmiği, sofra tuzu, kahve beyazlatıcısı, iyotlu tuz, siyah çay ekstraktı, glukoz fruktoz şurubu, domates püresi, fındık püresi, tapyoka nişastası, pirinç patlağı, modifiye patates nişastası, siyah havuç suyu konsantresi, laktaz enzimi, sığır jelatini, buğday kepeği, modifiye mısır nişastası, kefir kültürü, ahududu, mısır unu, süt kreması, maltodekstrin, yağı azaltılmış kakao tozu, baharat karışımı, peynir kültürü, sodyum hidrojen karbonat, sodyum sitrat, amonyum hidrojen karbonat, amonyum bikarbonat, sukraloz, sodyum polifosfat, yağ asitlerinin mono ve digliseritleri, yağ asitlerinin mono ve digliseridleri, sodyum asit pirofosfat, disodyum difosfat, asesülfam k, poligliserol polirisinoleat, poligliserol polirisinolat, gliserol, trisodyum sitrat, gam arabik, akasya gamı, silikon dioksit, selüloz gam, keçiboynuzu gamı, keçi boynuzu gamı, dipotasyum fosfat, yağ asitlerinin mono ve digliseritlerinin mono ve diasetil tartarik asit esterleri, kalsiyum disodyum edta, sodyum laktat, yağ asitlerinin poligliserol esterleri, kalsiyum propiyonat, ağaç reçinesinin gliserol esterleri, pancar kökü kırmızısı, sakkarin, disodyum guanilat, steviol glikozitler, trikalsiyum fosfat, tokoferolce zengin ekstrakt, amonyum fosfatitler, amonyum sülfit karamel, betakaroten, beta karoten, bitkisel yağ asitlerinin mono ve digliseritleri, lesitinler, disodyum 5' ribonükleotitler, sodyum diasetat, ksilitol, karnauba mumu, potasyum karbonat, maltitol, alfa tokoferol, vitaminler, b6 vitamini, inositol, modifiye nişasta (E1422), modifiye nişastalar (E1422), asit (E330), asitler (E330), asitlik düzenleyici (E331), asitlik düzenleyiciler (E331), asitliği düzenleyici (E331), topaklanmayı önleyici (E551), topaklanmayı önleyiciler (E551), köpüklenmeyi önleyici (E900), köpüklenmeyi önleyiciler (E900), antioksidan (E306), antioksidanlar (E306), hacim arttırıcı (E1200), hacim arttırıcılar (E1200), taşıyıcı (E1520), taşıyıcılar (E1520), renklendirici (E100), renklendiriciler (E100), emülgatör (E181), emülgatörler (E181), emülsifiye edici tuz (E452), emülsifiye edici tuzlar (E452), sertleştirici (E509), sertleştiriciler (E509), aroma arttırıcı (E621), aroma arttırıcılar (E621), un işlem maddesi (E300), un işlem maddeleri (E300), köpük oluşturucu (E999), köpük oluşturucular (E999), jelleştirici (E440), jelleştiriciler (E440), parlatıcı (E903), parlatıcılar (E903), nem verici (E422), nem vericiler (E422), ambalajlama gazı (E941), ambalajlama gazları (E941), koruyucu (E200), koruyucular (E200), itici gaz (E942), itici gazlar (E942), kabartıcı (E500), kabartıcılar (E500), metal bağlayıcı (E385), metal bağlayıcılar (E385), stabilizör (E407), stabilizörler (E407), stabilizatör (E407), tatlandırıcı (E420), tatlandırıcılar (E420), kıvam arttırıcı (E415), kıvam arttırıcılar (E415), kıvam artırıcı (E415).",
		}
	],
);

foreach my $test_ref (@tests) {

	my $testid = $test_ref->[0];
	my $product_ref = $test_ref->[1];

	# Run the test

	if (defined $product_ref->{labels}) {

		compute_field_tags($product_ref, $product_ref->{lc}, "labels");
	}

	extract_ingredients_from_text($product_ref);

	# Note: extract_ingredients_from_text will create fields allergens/traces_from_ingredients
	# Those are kept in the unit tests, but in real processing, they are then removed by detect_allergens_from_text

	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json", $update_expected_results);
}

# Vitamin E dosages must survive additive normalization, including decimal commas
# that look like an enumeration of E-numbers.
foreach my $test (
	['fr', 'vitamine E 105 mg', '105 mg', 0.105],
	['fr', 'vitamine E 105mg', '105 mg', 0.105],
	['fr', 'vitamine  E 105 mg', '105 mg', 0.105],
	['fr', "vitamine \tE  105 mg", '105 mg', 0.105],
	['fr', "vitamine\x{a0}E 105 mg", '105 mg', 0.105],
	['fr', 'vitamine E 105,5 mg', '105.5 mg', 0.1055],
	['fr', 'vitamine E 105.5 mg', '105.5 mg', 0.1055],
	['fr', 'vitamine E 105,125 mg', '105.125 mg', 0.105125],
	['fr', 'vitamine E 1050 mg', '1050 mg', 1.05],
	['fr', 'vit. E 105 mg', '105 mg', 0.105],
	['fr', 'vitamine E (105 mg)', '105 mg', 0.105],
	['fr', 'vitamine E 105 UI', '105 UI', undef],
	['en', 'vitamin E 105 mg', '105 mg', 0.105],
	['de', 'Vitamin E 105 mg', '105 mg', 0.105],
	['es', 'vitamina E 105 mg', '105 mg', 0.105],
	['pl', 'witamina E 105 mg', '105 mg', 0.105],
	['el', 'βιταμίνη E 105 mg', '105 mg', 0.105],
	['ru', 'витамин E 105 мг', '105 мг', 0.105],
	['ru', 'витамин е 105 мг', '105 мг', 0.105],
	)
{
	my ($lc, $text, $quantity, $quantity_g, $id, $known) = @$test;
	my $product = {lc => $lc, ingredients_text => $text};
	extract_ingredients_from_text($product);
	is(
		[map {[@{$_}{qw(id quantity quantity_g is_in_taxonomy)}]} @{$product->{ingredients}}],
		[[$id // 'en:vitamin-e', $quantity, $quantity_g, $known // 1]],
		"vitamin E dosage: $lc / $text"
	);
}

foreach my $text (
	'vitamines A, C et E 105 mg',
	'vitamines  A, C et E 105 mg',
	'vitamines A, C  et  E 105 mg',
	"vitamines\x{a0}A, C et E 105 mg",
	"vitamines A, C\x{a0}et\x{a0}E 105 mg",
	)
{
	my $product = {lc => 'fr', ingredients_text => $text};
	extract_ingredients_from_text($product);
	is(
		[
			map {[@{$_}{qw(id quantity quantity_g is_in_taxonomy)}]}
			grep {$_->{id} ne 'en:vitamins'} @{$product->{ingredients}}
		],
		[['en:vitamin-a', undef, undef, 1], ['en:vitamin-c', undef, undef, 1], ['en:vitamin-e', '105 mg', 0.105, 1],],
		"only the last vitamin receives the dosage: $text"
	);
}

foreach my $test (
	['3b 103 105 mg', 'en:ferrous-sulfate', '105 mg', 0.105, 1],
	['3B 103 fer 73,2 mg', 'en:ferrous-sulfate', '73.2 mg', 0.0732, 1],
	['sulfate de fer 3b 103 73,2 mg', 'en:ferrous-sulfate', '73.2 mg', 0.0732, 1],
	['3a 672a vitamine A 13400 UI', 'en:retinyl-acetate', '13400 UI', undef, 1],
	['vitamine E 3a 700 105 mg', 'en:dl-alpha-tocopheryl-acetate', '105 mg', 0.105, 1],
	['3B 405 sulfate de cuivre 7,2 mg', 'en:e519', '7.2 mg', 0.0072, 1],
	['E 330 acide citrique 105 mg', 'en:e330', '105 mg', 0.105, 1],
	['1b 306(i) 105 mg', 'en:e306', '105 mg', 0.105, 1],
	['Omega 3b 150mg', 'fr:Omega 3b', '150 mg', 0.15, 0],
	['Omega 3b 103 mg', 'fr:Omega 3b', '103 mg', 0.103, 0],
	['Omega E 150 mg', 'fr:Omega E', '150 mg', 0.15, 0],
	['3b 103,5 mg', 'fr:3b', '103.5 mg', 0.1035, 0],
	['3b 502 manganèse 7,6 mg', 'en:manganous-oxide', '7.6 mg', 0.0076, 1],
	)
{
	my ($text, @expected) = @$test;
	my $product = {lc => 'fr', ingredients_text => $text};
	extract_ingredients_from_text($product);
	is([map {[@{$_}{qw(id quantity quantity_g is_in_taxonomy)}]} @{$product->{ingredients}}],
		[\@expected], "food and feed codes with quantities: $text");
}

my $feed_with_unknown_name = {lc => 'en', ingredients_text => '1b 306(i) unlisted extract 40 mg'};
extract_ingredients_from_text($feed_with_unknown_name);
is($feed_with_unknown_name->{ingredients}[0]{id}, 'en:e306', 'feed variant remains recognized before an unknown name');

my $ins_variants
	= {lc => 'pt', ingredients_text => 'Bicarbonato De Sódio (INS 500ii), Difosfato Tetrassódico (INS 450iii)'};
extract_ingredients_from_text($ins_variants);
is(
	[map {[$_->{id}, $_->{ingredients}[0]{id}]} @{$ins_variants->{ingredients}}],
	[['en:e500ii', 'en:e500ii'], ['en:e450iii', 'en:e450iii']],
	'INS variants retain every roman digit'
);

# OPFF 3770024561043: do not let a partly unknown code list change the
# newline interpretation and lose the taurine dosage at the end of the label.
my $multiline_codes = {lc => 'fr', ingredients_text => <<'LABEL'};
Porc 45 % (Cœur, Lobe de Poumon),
Poulet 28 % (Cœur, Foie), Eau, Huile de Colza, Carottes déshydratées, Courgettes déshydratées, Levure de bière, Minéraux, Thym.
CONSTITUANTS ANALYTIQUES
Protéines brutes : 10 %
Matières grasses brutes : 6 %
Cellulose brute : 0,6 %
Cendres brutes : 1,3 %
ENA (glucides) : 0,1 %
Humidité : 82 %
ADDITIFS NUTRITIONNELS
Manganèse (3b503) : 3 mg
Zinc (3b607 & 3b605) : 38 mg
Iode (3b203) : 0,51 mg
Sélénium (E8 & 3b811) : 19 µg
Vitamine D3 (3a671) : 427 UI
Vitamine E (3a700) : 388 mg
Vitamine B1 (3a821) : 54 mg
Vitamine B2 : 39 mg
Vitamine B3 (3a315) : 388 mg
Acide pantothénique (3a841) : 72 mg
Vitamine B6 (3a831) : 40 mg
Biotine (3a880) : 97 µg
Acide folique (3a316) : 9,7 mg
Vitamine B12 : 233 µg
Choline (3a890) : 58 mg
Taurine (3a370) : 660 mg
LABEL
extract_ingredients_from_text($multiline_codes);
my @identities = qw(en:protein en:manganese en:choline en:taurine);
is(
	[
		map {
			my $id = $_;
			my ($ingredient) = grep {$_->{id} eq $id} @{$multiline_codes->{ingredients}};
			[$ingredient->{id}, $ingredient->{quantity}]
		} @identities
	],
	[['en:protein', undef], ['en:manganese', '3 mg'], ['en:choline', '58 mg'], ['en:taurine', '660 mg']],
	'known ingredients and dosages survive mixed known and unknown codes on separate lines'
);

# Amino acids from the amino_acids taxonomy are included in the ingredients taxonomy
my $amino_acids = {
	lc => 'en',
	ingredients_text => 'L-glutamine, L-arginine, L-isoleucine, L-leucine',
};
extract_ingredients_from_text($amino_acids);
is(
	[map {[$_->{id}, $_->{is_in_taxonomy}]} @{$amino_acids->{ingredients}}],
	[['en:l-glutamine', 1], ['en:l-arginine', 1], ['en:l-isoleucine', 1], ['en:e641', 1]],
	'amino acids from the amino_acids taxonomy are recognized as ingredients'
);

# Real taxonomy: conjunctions must survive origin extraction and trailing quantities.
for my $case (
	['en', 'milk and cream', ['en:milk', 'en:cream']],
	['en', 'French milk and cream', ['en:milk', 'en:cream']],
	['en', 'French lactic acid and cultures', ['en:e270', 'en:microbial-culture']],
	['fr', 'sucre et caramel', ['en:sugar', 'en:e150']],
	['fr', 'viandes et sous-produits animaux 95% (dont poulet 4%)', ['en:meat-and-animal-derivatives']],
	['fr', 'oeufs, et graines de sésame', ['en:egg', 'en:sesame-seeds']],
	['fr', 'lait de brebis et de chèvre bio', ['en:sheep-and-goat-milk']],
	['fr', 'viande et sous-produits animaux bio', ['en:meat-and-animal-derivatives']],
	['en', 'organic milk and cream', ['en:milk', 'en:cream']],
	)
{
	my ($lc, $text, $ids) = @$case;
	my $product = {lc => $lc, ingredients_text => $text, product_type => 'food'};
	extract_ingredients_from_text($product);
	is([map {$_->{id}} @{$product->{ingredients}}], $ids, "real taxonomy conjunction: $text");
}

my $compound_percent = {
	lc => 'fr',
	product_type => 'food',
	ingredients_text => 'viandes et sous-produits animaux 95% (dont poulet 4%)'
};
ProductOpener::Ingredients::parse_ingredients_text_service($compound_percent, {}, []);
is($compound_percent->{ingredients}[0]{percent}, 95, 'real compound keeps its percentage');
is($compound_percent->{ingredients}[0]{ingredients}[0]{percent}, 4, 'real compound keeps its child percentage');

my $stray_conjunction = {lc => 'fr', product_type => 'food', ingredients_text => 'oeufs, et graines de sésame'};
extract_ingredients_from_text($stray_conjunction);
ProductOpener::Ingredients::detect_allergens_from_text($stray_conjunction);
is($stray_conjunction->{allergens_tags}, ['en:eggs', 'en:sesame-seeds'], 'stray conjunction keeps both allergens');

# 8720256082934: the allergen-label note is not an ingredient.
my $allergen_label_note = {
	lc => 'fr',
	product_type => 'food',
	ingredients_text => 'Eau, sel. Allergènes signalés en majuscules et en gras.',
};
extract_ingredients_from_text($allergen_label_note);
is(
	[map {$_->{id}} @{$allergen_label_note->{ingredients}}],
	['en:water', 'en:salt'],
	'allergen-label note does not add an ingredient'
);

# Real taxonomy: a coordination without labels whose second part is not a known ingredient
# (a processing, a variety) keeps its percentage on the known first part
sub flatten_ingredients ($ingredients_ref) {
	return map {($_, flatten_ingredients($_->{ingredients} // []))} @$ingredients_ref;
}

# 3270160137664: "assaisonnée" is a processing of the cooked potato, not another ingredient
my $processed_coordination = {
	lc => 'fr',
	product_type => 'food',
	ingredients_text =>
		"Soupe de poissons 40,7% (eau, poissons, carotte, crustacés, concentré de tomate, poireau, vin blanc, sel, ail, oignon frit, huile d'olive, muscade, poivre, fenouil, piment, laurier), eau, pomme de terre cuite et assaisonnée 12,5% (pomme de terre, sel), filet de colin d'Alaska (poissons) 8,5%, moule cuite décoquillée du Pacifique (mollusques) 6,5%, filet de tacaud (poissons) 4,5%, concentré de tomate"
};
extract_ingredients_from_text($processed_coordination);
is(
	[map {[$_->{id}, $_->{percent}, $_->{processing}]} @{$processed_coordination->{ingredients}}[2 .. 3]],
	[['en:cooked-potato', 12.5, 'en:seasoned'], ['en:alaskan-pollock-fillet', 8.5, undef]],
	'a coordinated processing stays on a single ingredient with its percentage'
);

# 3041091434043: the percentage of "saumon kéta et/ou rose" stays on the chum salmon
my $variety_coordination = {
	lc => 'fr',
	product_type => 'food',
	ingredients_text =>
		"Eau de cuisson - Pommes de terre 19,7 % - Epinards 16,0 % - Carottes 10,0 % - Saumon kéta et/ou rose du Pacifique en proportion variable 8,10 % (POISSON) - Panais - Oignons - Haricots verts - Amidon de maïs - Crème (LAIT) - Céleri (CELERI) - Huiles végétales (colza, tournesol) - Sel - Muscade - Poivre noir"
};
extract_ingredients_from_text($variety_coordination);
is(scalar @{$variety_coordination->{ingredients}}, 16, 'the coordination is split in 2 ingredients');
is(
	[map {[$_->{id}, $_->{percent}]} @{$variety_coordination->{ingredients}}[3 .. 5]],
	[['en:carrot', 10], ['en:chum-salmon', 8.1], ['fr:rose', undef]],
	'an unknown coordinated part does not take the percentage of the known part'
);

# When an unknown name is split in 2 later in the parsing, its percent or quantity is not given to both ingredients
for my $case (
	['poulet et xyzabc 20%', [['en:chicken', 20, undef], ['fr:xyzabc', undef, undef]]],
	['xyzabc et poulet 20%', [['fr:xyzabc', undef, undef], ['en:chicken', 20, undef]]],
	['poulet 10% et xyzabc', [['en:chicken', 10, undef], ['fr:xyzabc', undef, undef]]],
	['poulet et xyzabc 20 g', [['en:chicken', undef, '20 g'], ['fr:xyzabc', undef, undef]]],
	)
{
	my ($text, $expected) = @$case;
	my $product = {lc => 'fr', product_type => 'food', ingredients_text => "eau, $text, sel"};
	extract_ingredients_from_text($product);
	is(
		[map {[$_->{id}, $_->{percent}, $_->{quantity}]} @{$product->{ingredients}}],
		[['en:water', undef, undef], @$expected, ['en:salt', undef, undef]],
		"$text: the percent or quantity is counted once"
	);
}

# 3560071252038: an origin statement with "et" must not create ingredients
my $origin_statement = {
	lc => 'fr',
	product_type => 'food',
	ingredients_text =>
		"Viande de porc, gras de porc, piments d'Espagne séchés en poudre 3,9%, sel, _lactose_, ail, piment doux séché en poudre 0,5%, sucre, origan, piment de Cayenne séché en poudre 0,1%, muscade, cumin, conservateurs : ascorbate de sodium - nitrate de potassium - nitrite de sodium, ferments, boyau naturel de porc, conservateurs du boyau : sorbate de potassium et natamycine. \n135g de viande de porc mis en œuvre pour 100g de produit fini.\nViande et gras de porc origine Union Européenne et non-Union Européenne (Royaume-Uni)."
};
extract_ingredients_from_text($origin_statement);
my @origin_statement_texts = map {$_->{text}} flatten_ingredients($origin_statement->{ingredients});
ok((grep {$_ eq 'Viande et gras de porc'} @origin_statement_texts), 'origin statement keeps "viande et gras de porc"');
is([grep {/Union/i} @origin_statement_texts], [], 'origin statement does not create an ingredient from an origin');

# Single-ingredient synonyms and entries, each one checked on its own
foreach my $case (
	['en', 'Chrysanthemum', 'en:chrysanthemum'],
	['en', 'Lemon Myrtle', 'en:lemon-myrtle'],
	['en', 'food vinegar', 'en:table-vinegar'],
	['de', 'Leinsamenmehl', 'en:flax-flour'],
	['de', 'Hopfenauszüge', 'en:hop-extract'],
	['fr', 'jus de cerises à base de jus concentré', 'en:cherry-juice-from-concentrated-cherry-juice'],
	['pl', 'syrop z buraków cukrowych', 'en:sugar-beet-syrup'],
	['pt', 'proteína isolada de soja', 'en:soy-protein-isolate'],
	['hu', 'tejsav baktérium kultúra', 'en:lactic-ferments'],
	['ar', 'فيتامينات', 'en:vitamins'],
	)
{
	my ($lc, $text, $id) = @$case;
	my $product_ref = {lc => $lc, ingredients_text => $text};
	extract_ingredients_from_text($product_ref);
	is([map {[$_->{id}, $_->{is_in_taxonomy}]} @{$product_ref->{ingredients}}], [[$id, 1]], "$lc: $text");
}

done_testing();
