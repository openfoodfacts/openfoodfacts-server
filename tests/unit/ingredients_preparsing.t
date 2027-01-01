#!/usr/bin/perl -w

# Tests of Ingredients::preparse_ingredients_text()

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Log::Any::Adapter 'TAP';

use ProductOpener::Products qw/:all/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results/;
use ProductOpener::IngredientsStrings qw/protect_compound_unit_slashes/;
use ProductOpener::Ingredients
	qw/normalize_a_of_b normalize_enumeration preparse_ingredients_text separate_additive_class/;

#use Log::Any::Adapter 'TAP', filter => "none";

is(normalize_a_of_b("en", "oil", "olive", 1), "olive oil");
is(normalize_a_of_b("es", "aceta", "oliva", 1), "aceta de oliva");
is(normalize_a_of_b("fr", "huile végétale", "olive", 1), "huile végétale d'olive");

is(normalize_enumeration("en", "phosphates", "calcium and sodium", 1),
	"phosphates (calcium phosphates, sodium phosphates)");
is(
	normalize_enumeration("en", "vegetal oil", "sunflower, palm", 1),
	"vegetal oil (sunflower vegetal oil, palm vegetal oil)"
);
is(
	normalize_enumeration("fr", "huile", "colza, tournesol et olive", 1),
	"huile (huile de colza, huile de tournesol, huile d'olive)"
);

is(separate_additive_class("fr", "colorant", " ", "", "naturel"), "colorant ");
is(separate_additive_class("fr", "colorant", " ", "", "carmins"), "colorant : ");
is(separate_additive_class("fr", "colorant", " ", "", "E120, sel"), "colorant : ");
is(separate_additive_class("fr", "colorant", " ", "", "E120 et E150b"), "colorant : ");
is(separate_additive_class("fr", "colorant", " ", "", "caramel au sulfite d'ammonium"), "colorant : ");
is(separate_additive_class("fr", "colorant", " ", "", "caramel au sulfite d'ammonium et rocou"), "colorant : ");

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

my @tests = (
	{
		id => '1',
		lc => 'fr',
		ingredients_text => 'Sel marin, blé, lécithine de soja'
	},
	{
		id => '2',
		lc => 'fr',
		ingredients_text => 'Vitamine A'
	},
	{
		id => '3',
		lc => 'fr',
		ingredients_text => 'Vitamines A, B et C'
	},
	{
		id => '4',
		lc => 'fr',
		ingredients_text => 'Vitamines (B1, B2, B6, PP)'
	},
	{
		id => '5',
		lc => 'fr',
		ingredients_text => 'Huile de palme'
	},
	{
		id => '6',
		lc => 'fr',
		ingredients_text => 'Huile (palme)'
	},
	{
		id => '7',
		lc => 'fr',
		ingredients_text => 'Huile (palme, colza)'
	},
	{
		id => '8',
		lc => 'fr',
		ingredients_text => 'Huile (palme et colza)'
	},
	{
		id => '9',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme et de colza'
	},
	{
		id => '10',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme et d\'olive'
	},
	{
		id => '11',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme, de colza et de tournesol'
	},
	{
		id => '12',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme, de colza, de tournesol'
	},
	{
		id => '13',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme, de colza et d\'olive en proportion variable'
	},
	{
		id => '14',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme, de colza et d\'olive'
	},
	{
		id => '15',
		lc => 'fr',
		ingredients_text => 'phosphate et sulfate de calcium'
	},
	{
		id => '16',
		lc => 'fr',
		ingredients_text => 'sulfates de calcium et potassium'
	},
	{
		id => '17',
		lc => 'fr',
		ingredients_text => 'chlorures (sodium et potassium)'
	},
	{
		id => '18',
		lc => 'fr',
		ingredients_text => 'chlorures (sodium, potassium)'
	},
	{
		id => '19',
		lc => 'fr',
		ingredients_text => 'fraises 30%'
	},
	{
		id => '20',
		lc => 'fr',
		ingredients_text =>
			'Marmelade d\'oranges 41% (sirop de glucose-fructose, sucre, pulpe d\'orange 4.5%, jus d\'orange concentré 1.4% (équivalent jus d\'orange 7.8%), pulpe d\'orange concentrée 0.6% (équivalent pulpe d\'orange 2.6%), gélifiant (pectines), acidifiant (acide citrique), correcteurs d\'acidité (citrate de calcium, citrate de sodium), arôme naturel d\'orange, épaississant (gomme xanthane)), chocolat 24.9% (sucre, pâte de cacao, beurre de cacao, graisses végétales (illipe, mangue, sal, karité et palme en proportions variables), arôme, émulsifiant (lécithine de soja), lactose et protéines de lait), farine de blé, sucre, oeufs, sirop de glucose-fructose, huile de colza, poudre à lever (carbonate acide d\'ammonium, diphosphate disodique, carbonate acide de sodium), sel, émulsifiant (lécithine de soja).'
	},
	{
		id => '21',
		lc => 'fr',
		ingredients_text => 'graisses végétales (illipe, mangue, sal, karité et palme en proportions variables)'
	},
	{
		id => '22',
		lc => 'fr',
		ingredients_text => 'graisses végétales (illipe, mangue, palme)'
	},
	{
		id => '23',
		lc => 'fr',
		ingredients_text => 'graisses végétales (illipe)'
	},
	{
		id => '24',
		lc => 'fr',
		ingredients_text => 'graisses végétales (illipe et sal)'
	},
	{
		id => '25',
		lc => 'fr',
		ingredients_text => 'gélifiant pectine'
	},
	{
		id => '26',
		lc => 'fr',
		ingredients_text => 'gélifiant (pectine)'
	},
	{
		id => '27',
		lc => 'fr',
		ingredients_text => 'agent de traitement de la farine (acide ascorbique)'
	},
	{
		id => '28',
		lc => 'fr',
		ingredients_text => 'lait demi-écrémé'
	},
	{
		id => '29',
		lc => 'fr',
		ingredients_text => 'Saveur vanille : lait demi-écrémé 77%, sucre'
	},
	{
		id => '30',
		lc => 'fr',
		ingredients_text => 'colorants alimentaires E (124,122,133,104,110)'
	},
	{
		id => '31',
		lc => 'fr',
		ingredients_text => 'INS 240,241,242b'
	},
	{
		id => '32',
		lc => 'fr',
		ingredients_text => 'colorants E (124, 125, 120 et 122'
	},
	{
		id => '33',
		lc => 'fr',
		ingredients_text => 'E250-E251'
	},
	{
		id => '34',
		lc => 'fr',
		ingredients_text => 'E250-E251-E260'
	},
	{
		id => '35',
		lc => 'fr',
		ingredients_text => 'E 250b-E251-e.260(ii)'
	},
	{
		id => '36',
		lc => 'fr',
		ingredients_text => 'émulsifiants : E463, E432 et E472 - correcteurs d\'acidité : E322/E333 E474-E475'
	},
	{
		id => '37',
		lc => 'fr',
		ingredients_text => 'E100 E122'
	},
	{
		id => '38',
		lc => 'fr',
		ingredients_text => 'E103 et E140'
	},
	{
		id => '39',
		lc => 'fr',
		ingredients_text => 'E103 ET E140'
	},
	{
		id => '40',
		lc => 'fr',
		ingredients_text => 'curcumine et E140'
	},
	{
		id => '41',
		lc => 'fr',
		ingredients_text => 'E140 et tartrazine'
	},
	{
		id => '42',
		lc => 'fr',
		ingredients_text => 'Acide citrique, colorant : e120, vitamine C, E-500'
	},
	{
		id => '43',
		lc => 'fr',
		ingredients_text => 'poudres à lever (carbonates acides d’ammonium et de sodium, acide citrique)'
	},
	{
		id => '44',
		lc => 'en',
		ingredients_text => 'REAL SUGARCANE, SALT, ANTIOXIDANT (INS 300), INS 334, INS345'
	},
	{
		id => '45',
		lc => 'es',
		ingredients_text => 'colores E (120, 124 y 125)'
	},
	{
		id => '46',
		lc => 'es',
		ingredients_text => 'Leche desnatada de vaca, enzima lactasa y vitaminas A, D, E y ácido fólico.'
	},
	{
		id => '47',
		lc => 'es',
		ingredients_text =>
			'Leche desnatada, leche desnatada en polvo, zumo de lima, almidón de maíz, extracto de ginseng 0,19%, aromas, fermentos lácticos con Lcasei, colorante: caramelo natural, edulcorantes: sucralosa y acesulfamo K, estabilizante: goma xantana, vitaminas: D, B6, ácido fólico y B12 Origen de la feche. España. Preparación: Agitar antes de abrir.'
	},
	{
		id => '48',
		lc => 'es',
		ingredients_text =>
			'edulcorantes (acesulfamo K y sucralosa) y vitaminas (riboflavina (vitamina B2) y cianocobalamina vitamina B12))'
	},
	{
		id => '49',
		lc => 'es',
		ingredients_text => 'aceites vegetales [aceite de girasol (70%) y aceite de oliva virgen (30%)] y sal'
	},
	{
		id => '50',
		lc => 'es',
		ingredients_text => 'Trazas de cacahuete, huevo y frutos de cáscara.'
	},
	{
		id => '51',
		lc => 'es',
		ingredients_text =>
			'sal y acidulante (ácido cítrico). Puede contener trazas de cacahuete, huevo y frutos de cáscara.'
	},
	{
		id => '52',
		lc => 'da',
		ingredients_text => 'bl. a. inkl. mod. past. emulgator E322 E103, E140, E250 og E100'
	},
	{
		id => '53',
		lc => 'nb',
		ingredients_text => 'bl. a. inkl. E322 E103, E140, E250 og E100'
	},
	{
		id => '54',
		lc => 'sv',
		ingredients_text => 'bl. a. förtjockn.medel inkl. emulgeringsmedel E322 E103, E140, E250 och E100'
	},
	{
		id => '55',
		lc => 'da',
		ingredients_text =>
			'Vitaminer A, B og C. Vitaminer (B2, E, D), Hvede**. Indeholder mælk. Kan indeholde spor af soja, mælk, mandler og sesam. ** = Økologisk'
	},
	{
		id => '56',
		lc => 'is',
		ingredients_text => 'Vítamín (B2, E og D). Getur innihaldið hnetur, soja og mjólk í snefilmagni.'
	},
	{
		id => '57',
		lc => 'nb',
		ingredients_text =>
			'Vitaminer A, B og C. Vitaminer (B2, E, D). Kan inneholde spor av andre nøtter, soya og melk.'
	},
	{
		id => '58',
		lc => 'sv',
		ingredients_text =>
			'Vitaminer (B2, E och D), Vete*. Innehåller hasselnötter. Kan innehålla spår av råg, jordnötter, mandel, hasselnötter, cashewnötter och valnötter. *Ekologisk'
	},
	{
		id => '59',
		lc => 'fi',
		ingredients_text => 'Vitamiinit A, B ja C'
	},
	{
		id => '60',
		lc => 'fi',
		ingredients_text => 'Vitamiinit (B1, B2, B6)'
	},
	{
		id => '61',
		lc => 'fi',
		ingredients_text => 'mansikat 30%'
	},
	{
		id => '62',
		lc => 'fi',
		ingredients_text => 'sakeuttamisaine pektiini'
	},
	{
		id => '63',
		lc => 'fi',
		ingredients_text => 'sakeuttamisaine (pektiini)'
	},
	{
		id => '64',
		lc => 'fi',
		ingredients_text => 'jauhonparanne (askorbiinihappo)'
	},
	{
		id => '65',
		lc => 'fi',
		ingredients_text => 'E250-E251'
	},
	{
		id => '66',
		lc => 'fi',
		ingredients_text => 'E250-E251-E260'
	},
	{
		id => '67',
		lc => 'fi',
		ingredients_text => 'E 250b-E251-e.260(ii)'
	},
	{
		id => '68',
		lc => 'fi',
		ingredients_text => 'E100 E122'
	},
	{
		id => '69',
		lc => 'fi',
		ingredients_text => 'E103 ja E140'
	},
	{
		id => '70',
		lc => 'fi',
		ingredients_text => 'E103 JA E140'
	},
	{
		id => '71',
		lc => 'fi',
		ingredients_text => 'kurkumiini ja E140'
	},
	{
		id => '72',
		lc => 'fi',
		ingredients_text => 'E140 ja karoteeni'
	},
	{
		id => '73',
		lc => 'fi',
		ingredients_text => 'omenamehu, vesi, sokeri. jossa käsitellään myös maitoa.'
	},
	{
		id => '74',
		lc => 'fi',
		ingredients_text => 'omenamehu, vesi, sokeri. Saattaa sisältää pieniä määriä selleriä, sinappia ja vehnää.'
	},
	{
		id => '75',
		lc => 'fi',
		ingredients_text => 'omenamehu, vesi, sokeri. Saattaa sisältää pienehköjä määriä selleriä, sinappia ja vehnää.'
	},
	{
		id => '76',
		lc => 'fi',
		ingredients_text => 'luomurypsiöljy, luomu kaura, vihreä luomutee'
	},
	{
		id => '77',
		lc => 'fr',
		ingredients_text => 'arôme naturel de citron-citron vert et d\'autres agrumes'
	},
	{
		id => '78',
		lc => 'fr',
		ingredients_text => 'arômes naturels de citron et de limette'
	},
	{
		id => '79',
		lc => 'fr',
		ingredients_text => 'arôme naturel de pomme avec d\'autres arômes naturels'
	},
	{
		id => '80',
		lc => 'fr',
		ingredients_text => 'jus de pomme, eau, sucre. Traces de lait.'
	},
	{
		id => '81',
		lc => 'fr',
		ingredients_text => 'jus de pomme, eau, sucre. Traces possibles de céleri, moutarde et gluten.'
	},
	{
		id => '82',
		lc => 'fr',
		ingredients_text => 'jus de pomme, eau, sucre. Traces possibles de céleri, de moutarde et gluten.'
	},
	{
		id => '83',
		lc => 'fr',
		ingredients_text => 'Traces de moutarde'
	},
	{
		id => '84',
		lc => 'fr',
		ingredients_text => 'Sucre de canne Traces éventuelles d\'oeufs'
	},
	{
		id => '85',
		lc => 'fr',
		ingredients_text => 'huile végétale de tournesol et/ou colza'
	},
	{
		id => '86',
		lc => 'de',
		ingredients_text => 'Zucker. Kann Spuren von Sellerie.'
	},
	{
		id => '87',
		lc => 'de',
		ingredients_text => 'Zucker. Kann Spuren von Senf und Sellerie.'
	},
	{
		id => '88',
		lc => 'de',
		ingredients_text => 'Zucker. Kann Spuren von Senf und Sellerie enthalten'
	},
	{
		id => '89',
		lc => 'it',
		ingredients_text => 'Puo contenere tracce di frutta a guscio, sesamo, soia e uova'
	},
	{
		id => '90',
		lc => 'it',
		ingredients_text => 'Il prodotto può contenere tracce di GRANO, LATTE, UOVA, FRUTTA A GUSCIO e SOIA.'
	},
	{
		id => '91',
		lc => 'fr',
		ingredients_text => 'Jus de pomme*** 68%, jus de poire***32% *** Ingrédients issus de l\'agriculture biologique'
	},
	{
		id => '92',
		lc => 'fr',
		ingredients_text =>
			'Pâte de cacao°* du Pérou 65 %, sucre de canne°*, beurre de cacao°*, sel *, lait °. °Issus de l\'agriculture biologique (100 %). *Issus du commerce équitable (100 % du poids total avec 93 % SPP).'
	},
	{
		id => '93',
		lc => 'fr',
		ingredients_text =>
			'pâte de cacao* de Madagascar 75%, sucre de canne*, beurre de cacao*. * issus du commerce équitable et de l\'agriculture biologique (100% du poids total).'
	},
	{
		id => '94',
		lc => 'fr',
		ingredients_text =>
			'Céleri - rave 21% - Eau, légumes 33,6% (carottes, céleri - rave, poivrons rouges 5,8% - haricots - petits pois bio - haricots verts - courge - radis, pommes de terre - patates - fenouil - cerfeuil tubéreux - persil plat)'
	},
	{
		id => '95',
		lc => 'fr',
		ingredients_text =>
			'poudres à lever : carbonates d\'ammonium - carbonates de sodium - phosphates de calcium, farine, sel'
	},
	{
		id => '96',
		lc => 'en',
		ingredients_text => 'FD&C Red #40 Lake and silicon dioxide'
	},
	{
		id => '97',
		lc => 'fr',
		ingredients_text => 'Lait pasteurisé à 1,1% de Mat. Gr.'
	},
	{
		id => '98',
		lc => 'fr',
		ingredients_text => 'matière grasse végétale (palme) raffinée'
	},
	{
		id => '99',
		lc => 'fr',
		ingredients_text => 'huile d\'olive vierge, origan'
	},
	{
		id => '100',
		lc => 'fr',
		ingredients_text => 'huile de tournesol, cacao maigre en poudre 5.2%'
	},
	{
		id => '101',
		lc => 'pl',
		ingredients_text => 'regulatory kwasowości: kwas cytrynowy i cytryniany sodu.'
	},
	{
		id => '102',
		lc => 'de',
		ingredients_text =>
			'Wasser, Kohlensäure, Farbstoff Zuckerkulör E 150d, Süßungsmittel Aspartam* und Acesulfam-K, Säuerungsmittel Phosphorsäure und Citronensäure, Säureregulator Natriumcitrat, Aroma Koffein, Aroma. enthält eine Phenylalaninquelle'
	},
	{
		id => '103',
		lc => 'de',
		ingredients_text => 'Farbstoffe Betenrot, Paprikaextrakt, Kurkumin'
	},
	{
		id => '104',
		lc => 'de',
		ingredients_text =>
			'Zucker, Glukosesirup, Glukose-Fruktose-Sirup, Stärke, 8,5% Süßholzsaft, brauner Zuckersirup, modifizierte Stärke, Aromen, pflanzliches Öl (Sonnenblume), Überzugsmittel: Bienenwachs, weiß und gelb'
	},
	{
		id => '105',
		lc => 'de',
		ingredients_text =>
			'Zucker, Glukosesirup, Glukose-Fruktose-Sirup, Stärke, 8,5% Süßholzsaft, brauner Zuckersirup, modifizierte Stärke, Aromen, pflanzliches Öl (Sonnenblume), Überzugsmittel: Bienenwachs (weiß und gelb)'
	},
	{
		id => '106',
		lc => 'fr',
		ingredients_text => 'graisse végétale bio (colza)'
	},
	{
		id => '107',
		lc => 'fr',
		ingredients_text =>
			'huiles végétales* (huile de tournesol*, huile de colza*). *Ingrédients issus de l\'agriculture biologique'
	},
	{
		id => '108',
		lc => 'fr',
		ingredients_text => 'huile biologique (tournesol, olive)'
	},
	{
		id => '109',
		comment => "xyz: test an unrecognized oil -> do not change",
		lc => 'fr',
		ingredients_text => 'huile biologique (tournesol, xyz)'
	},
	{
		id => '110',
		lc => 'fr',
		ingredients_text => 'huiles biologiques (tournesol, olive)'
	},
	{
		id => '111',
		lc => 'fr',
		ingredients_text => 'huiles (tournesol*, olive). * : bio'
	},
	{
		id => '112',
		lc => 'fr',
		ingredients_text => 'huiles* (tournesol*, olive vierge extra), sel marin. *issus de l\'agriculture biologique.'
	},
	{
		id => '113',
		lc => 'fr',
		ingredients_text => 'riz de Camargue (1), sel. (1): IGP : Indication Géographique Protégée.'
	},
	{
		id => '114',
		lc => 'fr',
		ingredients_text =>
			'cacao (1), sucre (2), beurre de cacao (1). (1) : Commerce équitable. (2) Issue de l\'agriculture biologique.'
	},
	{
		id => '115',
		lc => 'fr',
		ingredients_text =>
			'Céréales 63,7% (BLE complet 50,5%*, semoule de maïs*), sucre*, sirop de BLE*, cacao maigre en poudre 3,9%*, cacao en poudre 1,7%*, sel, arôme naturel. *Ingrédients issus de l\'agriculture biologique.'
	},
	{
		id => '116',
		lc => 'fr',
		ingredients_text => 'émulsifiant : mono - et diglycérides d\'acides gras.'
	},
	{
		id => '117',
		lc => 'fr',
		ingredients_text => 'Sucre. Fabriqué dans un atelier qui utilise des fruits à coques.'
	},
	{
		id => '118',
		lc => 'fr',
		ingredients_text => 'Sucre. Fabriqué dans un atelier utilisant des fruits à coques et du sésame.'
	},
	{
		id => '119',
		lc => 'fr',
		ingredients_text => 'Sucre. Fabriqué dans un atelier qui manipule du lait, de la moutarde et du céleri.'
	},
	{
		id => '120',
		lc => 'fr',
		ingredients_text => 'Sucre. Peut contenir des fruits à coques et du sésame.'
	},
	{
		id => '121',
		lc => 'en',
		ingredients_text => 'vegetable oil (coconut & rapeseed)'
	},
	{
		id => '122',
		lc => 'fr',
		ingredients_text => 'Masse de cacao°, Quinoa° (1,8%). °Produits issus de l\'agriculture biologique.'
	},
	{
		id => '123',
		lc => 'de',
		ingredients_text => 'Emulgator (Sojalecithine, Mono - und Diglyceride von Speisefettsäuren, Sorbitantristearat)'
	},
	{
		id => '124',
		lc => 'fr',
		ingredients_text => 'Tomates* (20%). *Ingrédients Bio'
	},
	{
		id => '125',
		lc => 'fr',
		ingredients_text => 'Tomates* (20%). *Ingrédients biologiques'
	},
	{
		id => '126',
		lc => 'fr',
		ingredients_text =>
			'Chocolat. Contient du lait et des noisettes. Peut contenir du blé, du soja et des crustacés.'
	},
	{
		id => '127',
		lc => 'en',
		ingredients_text => 'Chocolate. Contains milk, hazelnuts and other nuts. May contain celery and mustard.'
	},
	{
		id => '128',
		lc => 'fr',
		ingredients_text =>
			'phosphates d\'ammonium et de calcium, Phosphate d\'aluminium et de sodium, diphosphate d\'aluminium et de sodium'
	},
	{
		id => '129',
		lc => 'fr',
		ingredients_text => 'Ingrédient(s) : lentilles vertes* - *issu(e)(s) de l\'agriculture biologique.'
	},
	{
		id => '130',
		lc => 'en',
		ingredients_text => 'S. thermophilus, L casei, L.bulgaricus'
	},
	{
		id => '131',
		lc => 'fr',
		ingredients_text =>
			'jus de citron*. *Ingrédients issus de l\'agriculture biologique Peut contenir : œuf, moutarde, graine de sésame, poisson,soja, lait,fruits à coque, céleri.'
	},
	{
		id => '132',
		lc => 'fr',
		ingredients_text =>
			'Farine, levure. Peut contenir des traces de _soja_, _amandes_, _noisettes_ et _noix de cajou_.'
	},
	{
		id => '133',
		lc => 'es',
		ingredients_text => 'Agua, aceite de girasol*. * Ingredientes ecológicos.'
	},
	{
		id => '134',
		lc => 'es',
		ingredients_text => 'Agua, aceite de girasol*, arroz* (5 %). (*) Ingredientes ecológicos.'
	},
	{
		id => '135',
		lc => 'es',
		ingredients_text =>
			'Tofu* 88% (agua, habas de soja*). *cumple con el reglamento de agricultura ecológica CE 2092/91'
	},
	{
		id => '136',
		lc => 'es',
		ingredients_text => 'agua, almendra* (5,5%). *= procedentes de la agricultura ecológica'
	},
	{
		id => '137',
		comment => "test for bug #3273 that introduced unwanted separators before natural flavor",
		lc => 'en',
		ingredients_text => 'non-gmo natural flavor'
	},
	{
		id => '138',
		lc => 'en',
		ingredients_text => 'vit. e, vitamins b2, B3 and K, vit d, vit a & c, vit. B12'
	},
	{
		id => '139',
		lc => 'fr',
		ingredients_text => 'vit. pp, vit c, vit. a et b6'
	},
	{
		id => '140',
		lc => 'pl',
		ingredients_text => 'witaminy A i D'
	},
	{
		id => '141',
		lc => 'fr',
		ingredients_text =>
			'colorant de surface : caramel ordinaire, agent de traitement de farine (E300), acide citrique'
	},
	{
		id => '142',
		lc => 'es',
		ingredients_text =>
			'Agua, edulcorantes (INS420, INS 960, INS N\'952, INS N°954, INS°950, INS N 955), conservantes (INS.218, INS #202, INS N 216).'
	},
	# Spanish Vitamin E can be mistaken for "e" meaning "and"
	{
		id => '143',
		lc => 'es',
		ingredients_text => 'Vitamina E y C'
	},
	{
		id => '144',
		lc => 'es',
		ingredients_text => 'color E 124'
	},
	{
		id => '145',
		lc => 'es',
		ingredients_text => 'colores E (124, 125)'
	},
	{
		id => '146',
		lc => 'it',
		ingredients_text => 'vitamine A, B, E e K'
	},
	# Additives normalization
	{
		id => '147',
		lc => 'en',
		ingredients_text => 'E 102, E-104 color, E-101(i), E101 (ii), E160a(iv), e172-i, E-160 i'
	},
	{
		id => '148',
		lc => 'fr',
		ingredients_text => 'E102-E1400'
	},
	{
		id => '149',
		lc => 'de',
		ingredients_text => 'E172i-E174ii, E102(i)-E101i'
	},
	{
		id => '150',
		lc => 'fr',
		ingredients_text => 'correcteurs d\'acidité : E322/E333 E474-E475'
	},
	{
		id => '151',
		lc => 'es',
		ingredients_text => 'E-330; E-331; Estabilizantes (E-327; E-418)'
	},
	{
		id => '152',
		lc => 'es',
		ingredients_text => 'E120 color'
	},
	{
		id => '153',
		lc => 'es',
		ingredients_text => 'E172-i'
	},
	{
		id => '154',
		lc => 'es',
		ingredients_text => 'E172 i'
	},
	{
		id => '155',
		lc => 'es',
		ingredients_text => '(E172i)'
	},
	{
		id => '156',
		lc => 'es',
		ingredients_text => 'E102(i)-E101i'
	},
	{
		id => '157',
		lc => 'es',
		ingredients_text => 'E102(i)'
	},
	{
		id => '158',
		lc => 'es',
		ingredients_text => 'S.I.N.:160 b'
	},
	{
		id => '159',
		lc => 'pt',
		ingredients_text => 'estabilizadores (E 422, E 412)'
	},
	{
		id => '160',
		lc => 'es',
		ingredients_text => 'contiene apio y derivados de leche'
	},
	{
		id => '161',
		lc => 'fr',
		ingredients_text => 'E160a(ii)'
	},
	{
		id => '162',
		lc => 'fr',
		ingredients_text => '(E160a-ii)'
	},
	{
		id => '163',
		lc => 'fr',
		ingredients_text => 'colorant (E160a(ii))'
	},
	{
		id => '164',
		comment => "# do not separate acide acétique into acide : acétique",
		lc => 'fr',
		ingredients_text => 'Esters glycéroliques de l\'acide acétique et d\'acides gras'
	},
	{
		id => '165',
		lc => 'fr',
		ingredients_text => 'acide acétique'
	},
	# russian abbreviations
	{
		id => '166',
		lc => 'ru',
		ingredients_text => 'мука пшеничная х/п в/с'
	},
	# w/ with and w/o without abbreviations
	{
		id => '167',
		lc => 'en',
		ingredients_text => 'Organic garbanzo beans (cooked w/o salt), water'
	},
	{
		id => '168',
		lc => 'en',
		ingredients_text => 'sugar, cocoa (processed w/alkali), egg yolk'
	},
	# * ingrédient issu..
	{
		id => '169',
		lc => 'fr',
		ingredients_text => 'LAIT entier pasteurisé*. *ingrédient issu de l\'agriculture biologique.'
	},
	{
		id => '170',
		lc => 'fr',
		ingredients_text => 'vitamines B1, B6, B9, PP et E'
	},
	{
		id => '171',
		lc => 'fr',
		ingredients_text => 'vitamines (B1, acide folique (B9))'
	},
	# (origins, contains milk)
	{
		id => '172',
		lc => 'en',
		ingredients_text => 'Chocolate (Italy, contains milk)'
	},
	{
		id => '173',
		lc => 'en',
		ingredients_text => 'Chocolate (contains milk)'
	},
	{
		id => '174',
		lc => 'en',
		ingredients_text => 'Chocolate. Contains (milk)'
	},
	# ¹ and ² symbols
	{
		id => '175',
		lc => 'fr',
		ingredients_text =>
			'Sel, sucre², graisse de palme¹, amidons¹ (maïs¹, pomme de terre¹), oignon¹ : 8,9%, ail¹, oignon grillé¹ : 1,4%, épices¹ et aromate¹ (livèche¹ : 0,4%, curcuma¹, noix de muscade¹), carotte¹ : 0,5%. Peut contenir : céleri, céréales contenant du gluten, lait, moutarde, œuf, soja. ¹Ingrédients issus de l\'Agriculture Biologique. ² Ingrédients issus du commerce équitable'
	},
	{
		id => '176',
		comment => "# Russian е character",
		lc => 'ru',
		ingredients_text => 'е322, Куркумины e100, е-1442, (е621)'
	},
	# New ingredients categories + types : generalized from French to other languages
	{
		id => '177',
		lc => 'fr',
		ingredients_text => 'huiles végétales (palme, olive et tournesol)'
	},
	{
		id => '178',
		lc => 'fr',
		ingredients_text => 'huile végétale : colza'
	},
	{
		id => '179',
		lc => 'fr',
		ingredients_text => 'huile végétale : colza, fraises'
	},
	{
		id => '180',
		lc => 'fr',
		ingredients_text => 'huile végétale : colza et tomates'
	},
	{
		id => '181',
		lc => 'en',
		ingredients_text => 'vegetable oil: sunflower'
	},
	{
		id => '182',
		lc => 'en',
		ingredients_text => 'vegetable oil (palm)'
	},
	{
		id => '183',
		lc => 'en',
		ingredients_text => 'vegetable oils (palm, olive)'
	},
	{
		id => '184',
		lc => 'en',
		ingredients_text => 'organic vegetable oils (sunflower, colza and rapeseed)'
	},
	# used to have bad output: sunflower vegetable oils, colza vegetable oilsand strawberry
	{
		id => '185',
		lc => 'en',
		ingredients_text => 'vegetable oils : sunflower, colza and strawberry'
	},
	# Polish oils
	{
		id => '186',
		lc => 'pl',
		ingredients_text => 'oleje roślinne (słonecznikowy)'
	},
	{
		id => '187',
		lc => 'pl',
		ingredients_text => 'oleje roślinne: słonecznikowy'
	},
	{
		id => '188',
		lc => 'pl',
		ingredients_text => 'oleje roślinne (słonecznikowy, rzepakowy)'
	},
	{
		id => '189',
		lc => 'pl',
		ingredients_text => 'oleje roślinne (sojowy, słonecznikowy, kokosowy, rzepakowy) w zmiennych proporcjach'
	},
	# Polish meats
	{
		id => '190',
		lc => 'pl',
		ingredients_text => 'tłuszcze roślinne (palmowy nieutwardzony, shea)'
	},
	# Polish juices and concentrates
	{
		id => '191',
		lc => 'pl',
		ingredients_text => 'tłuszcze roślinne (kokosowy i palmowy) w zmiennych proporcjach'
	},
	{
		id => '192',
		lc => 'pl',
		ingredients_text => 'mięso (wołowe, wieprzowe, cielęce)'
	},
	{
		id => '193',
		lc => 'pl',
		ingredients_text => 'przeciery z (jabłek, bananów, marchwi)'
	},
	# Russian oils (more tests needed)
	{
		id => '194',
		lc => 'ru',
		ingredients_text => 'масло (Подсолнечное)'
	},
	{
		id => '195',
		lc => 'ru',
		ingredients_text => 'Масло (подсолнечное)'
	},
	{
		id => '196',
		lc => 'ru',
		ingredients_text => 'масло растительное (подсолнечное, соевое)'
	},
	# grammes -> g
	{
		id => '197',
		lc => 'fr',
		ingredients_text => 'Teneur en fruits: 50gr pour 100 grammes'
	},
	# test conflicts between the word "and" in some languages and additives variants. With letters i or e or a.
	{
		id => '198',
		lc => 'hr',
		ingredients_text => 'bojilo: E 150a, tvari za rahljenje: E 500 i E 503, sol.'
	},
	{
		id => '199',
		lc => 'hr',
		ingredients_text => 'bojilo: E 150a, tvari za rahljenje: E 500 i, E 503, sol.'
	},
	{
		id => '200',
		lc => 'hr',
		ingredients_text => 'bojilo: E 150a, tvari za rahljenje: E 500(i), E 503, sol.'
	},
	{
		id => '201',
		lc => 'hr',
		ingredients_text => 'bojilo: E 150a, tvari za rahljenje: E 500i, E 503, sol.'
	},
	{
		id => '202',
		lc => 'it',
		ingredients_text => 'formaggio, E 472 e, E470a.'
	},
	{
		id => '203',
		lc => 'it',
		ingredients_text => 'formaggio, E 472 e E470a.'
	},
	{
		id => '204',
		lc => 'sk',
		ingredients_text => 'syr, E470 a E470a, mlieko.'
	},
	# normalize category and types
	{
		id => '205',
		lc => 'fr',
		ingredients_text => 'Piments (vert, rouge, jaune)'
	},
	{
		id => '206',
		lc => 'de',
		ingredients_text => 'pflanzliches Fett (Kokosnuss, Palmkern)'
	},
	{
		id => '207',
		lc => 'de',
		ingredients_text => 'pflanzliche Öle und Fette (Raps, Palm, Shea, Sonnenblumen)'
	},
	{
		id => '208',
		lc => 'fr',
		ingredients_text => 'Huiles végétales de palme, de colza et de tournesol'
	},
	{
		id => '209',
		lc => 'fr',
		ingredients_text => 'arôme naturel de pomme avec d\'autres âromes'
	},
	{
		id => '210',
		lc => 'fr',
		ingredients_text => 'Carbonate de magnésium, fer élémentaire'
	},
	{
		id => '211',
		lc => 'fr',
		ingredients_text => 'huile végétale (colza)'
	},
	{
		id => '212',
		lc => 'fr',
		ingredients_text => 'huile végétale : colza'
	},
	{
		id => '213',
		lc => 'hr',
		ingredients_text => 'ječmeni i pšenični slad'
	},
	{
		id => '214',
		lc => 'hr',
		ingredients_text => 'ječmeni, ječmeni i pšenični slad'
	},
	{
		id => '215',
		lc => 'hr',
		ingredients_text => 'Pasterizirano mlijeko (s 1.0% mliječne masti)'
	},
	{
		id => '216',
		lc => 'en',
		ingredients_text => 'Vegetal oil (sunflower, olive and palm)'
	},
	{
		id => '217',
		lc => 'en',
		ingredients_text => 'vegetable oil (palm)'
	},
	{
		id => '218',
		lc => 'en',
		ingredients_text => 'vegetable oil: palm'
	},
	{
		id => '219',
		lc => 'fr',
		ingredients_text => 'protéines végétales (soja, blé)'
	},
	{
		id => '220',
		lc => 'de',
		ingredients_text => 'pflanzliche Proteine (Erbsen, Sonnenblumen)'
	},
	# Should not develop the enumeration if it contains unknown types (like "sel" here)
	{
		id => '221',
		lc => 'fr',
		ingredients_text => 'Piments (vert, rouge, jaune, sel)'
	},
	{
		id => '222',
		lc => 'fr',
		ingredients_text => 'Huile de palme, noisettes et tournesol'
	},
	{
		id => '223',
		lc => 'fr',
		ingredients_text => 'Huile de palme, noisettes'
	},
	{
		id => '224',
		lc => 'fr',
		ingredients_text => 'arôme naturel de citron, citron vert et d\'autres agrumes'
	},
	{
		id => '225',
		lc => 'fr',
		ingredients_text => 'Huiles végétales (colza, palme)',
	},
	{
		id => '226',
		lc => 'fr',
		ingredients_text => 'Huiles végétales 54.5% (colza, palme)',
	},
	{
		id => '227',
		lc => 'fr',
		ingredients_text => 'Huiles végétales non hydrogénées (colza, palme)',
	},
	{
		id => '228',
		lc => 'fr',
		ingredients_text => 'Huiles végétales bio (olive, palme, tournesol)',
	},
	{
		id => '229',
		lc => 'ru',
		ingredients_text => 'Масло (Пальмовое), масло растительное (подсолнечное, соевое)',
	},
	# additive class + additive
	# émulsifiant e471, émulsifiant lécithine de soja
	{
		id => '230',
		lc => 'fr',
		ingredients_text =>
			'émulsifiant e471, émulsifiant lécithine de soja, acidifiant acide citrique, acidifiant e330, emulsifiant lecithine de tournesol, émulsifiant lécithine',
	},
	# margarine
	{
		id => '231',
		lc => 'fr',
		ingredients_text => 'Huiles végétales biologiques non hydrogénées (colza, palme)',
	},
	# As of 2026/04/15, the 3 following tests fail, there is code that should handle the * symbol but it is not working
	{
		id => '232',
		lc => 'fr',
		ingredients_text => 'Huiles végétales biologiques non hydrogénées (colza*, palme*)',
	},
	{
		id => '233',
		lc => 'fr',
		ingredients_text => 'Huiles végétales biologiques non hydrogénées (colza* et palme*)',
	},
	{
		id => '234',
		lc => 'fr',
		ingredients_text => 'Huiles végétales biologiques non hydrogénées (colza*)',
	},
	# Misspellings
	{
		id => 'misspelling-correction',
		lc => 'fr',
		ingredients_text => 'Sucre, tomates en dès, sel',
	},
	{
		id => 'misspelling-case-preserve',
		lc => 'fr',
		ingredients_text => 'Dès de courgettes, TOMATES EN DÈS, dès d\'aubergine,sel',
	},
	{
		id => '239',
		lc => 'en',
		ingredients_text => 'E160a (i)'    # additive normalization regression check
	},
	# orphan additive variants must be re-attached, not stripped: in languages whose "and"
	# word is " i " (ca, hr, pl, uk), the additives normalization does not accept a space
	# before the parenthetical variant
	{
		id => '240',
		lc => 'pl',
		ingredients_text => 'barwnik: e160a (ii)'
	},
	{
		id => '241',
		lc => 'ca',
		ingredients_text => 'colorant e160a (ii) i conservant e451 (i)'
	},
	# variant re-attachment also applies when the upstream lookahead fails
	# (e.g. "*" after the closing paren)
	{
		id => '242',
		lc => 'en',
		ingredients_text => 'Annatto e160b(ii)*'
	},
	# the re-attach accepts the same whitespace as the removed numerals would
	{
		id => '243',
		lc => 'en',
		ingredients_text => 'carotenes e160a  (ii)'
	},
	# the letter after the E-number is optional: "e451 (i)" re-attaches like "e451a (i)"
	{
		id => '244',
		lc => 'pl',
		ingredients_text => 'regulator kwasowosci: e451 (i)'
	},
	# oxidation states in roman numeral parens are kept: stripping the numeral would turn
	# "Azotan(III) potasu" (an E249 nitrite synonym) into "Azotan potasu" (an E252 nitrate
	# synonym)
	{
		id => '245',
		lc => 'pl',
		ingredients_text => 'konserwant: Azotan(III) potasu'
	},
	{
		'id' => 'ingredients-starting-with-ingredients',
		'lc' => 'en',
		'ingredients_text' =>
			'INGREDIENTS Greek Style Yogurt (Milk) (85%), Water, Sugar, Coconut Milk (2%), Desiccated Coconut, Maize Starch, Flavourings, Lactic Acid, Live Bacterial Cultures [Bifidobacterium, Lactobacillus bulgaricus, Streptococcus thermophilus].'
	},
	{
		id => 'bold-single-character',
		lc => 'en',
		ingredients_text => "Whey Powder (\x{1D40C} Milk)",
	},
	{
		id => 'bold-multichar',
		lc => 'en',
		ingredients_text => "Sugar, \x{1D412}\x{1D428}\x{1D432}\x{1D41A} Lecithin, Salt",
	},
	{
		id => 'bold-fullwidth',
		lc => 'en',
		ingredients_text => "Whey Power (\x{FF2C}\x{FF21}\x{FF22})",
	},
	# Allergens between underscores
	{
		id => 'en-allergens-between-underscores',
		lc => 'en',
		ingredients_text => "Sugar, _Milk_, Salt, _Soy_, _Sour cream_, false_positive, _other_ _false positives_",
	},
	{
		id => 'de-allergens-between-underscores',
		lc => 'de',
		ingredients_text => "Zucker, _Milch_, Salz, _Soja_, _Sesam_öl",
	},
	{
		id => 'fr-allergens-between-underscores',
		lc => 'fr',
		ingredients_text => "Eau, BLE, _CELERI_, __GLUTEN__, _poisson_, FRAISE, _banane_, lupin, _mollusque_"
	},
	{
		id => 'de-palm-and-coconut-oil',
		'lc' => 'de',
		'ingredients_text' => 'Palm- und Kokosnuss-Pflanzenfett'
	},
	# combined symbols: both labels are applied
	{
		id => 'fr-combined-symbols',
		lc => 'fr',
		ingredients_text =>
			"Farine de BLÉ*/** 45%, OEUFS entiers*/** 12.5%, sucre*. *Ingrédients issus de l'agriculture biologique. **Ingrédients issus du commerce équitable."
	},
	# singular types in an oil enumeration: Olive -> Olivenöl, Sonnenblume -> Sonnenblumenöl
	{
		id => 'de-vegetable-oils-olive-sunflower',
		lc => 'de',
		ingredients_text => 'Zwiebeln, pflanzliche Öle (Olive, Sonnenblume), Öle (Raps und Sonnenblumen)'
	},
	# g. U. abbreviation must not be split at the dots
	{
		id => 'de-protected-designation-of-origin',
		lc => 'de',
		ingredients_text =>
			'Grana padano g. U. Käse (Milch, Lysozym aus Ei), Pecorino Romano g. U. Käse (Schafsmilch), Parmigiano Reggiano g.U., Salz'
	},
	# types without a category must not be grouped under an empty parent
	{
		id => 'de-types-without-category',
		lc => 'de',
		ingredients_text => 'Zucker, Raps, Sonnenblumen, Salz'
	},
	# Portuguese vitamin enumerations
	{
		id => 'pt-vitamins-enumeration',
		lc => 'pt',
		ingredients_text => 'Leite, vitaminas (B1, B2, B6, C, D), vitaminas A e E'
	},
	# Hungarian traces: the "may contain" word comes after the allergens
	{
		id => 'hu-traces-stop-word-at-end-1',
		lc => 'hu',
		ingredients_text => 'Egyéb dióféléket és földimogyorót tartalmazhat.'
	},
	{
		id => 'hu-traces-stop-word-at-end-2',
		lc => 'hu',
		ingredients_text => 'Nyomokban földimogyorót, dióféléket és glutént tartalmazhat.'
	},
	{
		id => 'hu-traces-stop-word-at-end-3',
		lc => 'hu',
		ingredients_text => 'Földimogyorót, szóját, tejet, dióféléket és szezámmagot tartalmazhat.'
	},
	{
		id => 'hu-traces-stop-word-at-end-after-comma',
		lc => 'hu',
		ingredients_text => 'cukor, tej, búzaliszt, földimogyorót és szóját tartalmazhat.'
	},
	{
		id => 'hu-traces-stop-word-at-end-after-sentence',
		lc => 'hu',
		ingredients_text => 'Cukor, tej, búzaliszt. Földimogyorót és szóját tartalmazhat.'
	},
	# Turkish traces: "eser miktarda" before the allergens, "içerebilir" after them
	{
		id => 'tr-traces-prefix-and-suffix',
		lc => 'tr',
		ingredients_text => 'Şeker, kakao yağı. Eser miktarda yumurta, susam ve fındık içerebilir.'
	},
	{
		id => 'tr-traces-suffix-only',
		lc => 'tr',
		ingredients_text => 'Şeker, kakao yağı. Süt ve fındık içerebilir.'
	},
	{
		id => 'fr-oil-and-fat-lists',
		lc => 'fr',
		ingredients_text =>
			'huiles et graisses végétales (palme, colza), graisses végétales (palme, coprah), matière grasse végétale (tournesol), graisses végétales (soja), matière grasse végétale (colza), huile végétale (palme)'
	},
	# Arabic: "may contain" and "contains" statements, and "cereals containing gluten" kept as an ingredient
	{
		id => 'ar-traces-may-contain',
		lc => 'ar',
		ingredients_text => 'سكر، ملح. قد يحتوي على آثار من الحليب و البندق.'
	},
	{
		id => 'ar-allergens-contains',
		lc => 'ar',
		ingredients_text => 'دقيق القمح، سكر. يحتوي على: الحليب. قد يحتوي على الفول السوداني.'
	},
	{
		id => 'ar-cereals-containing-gluten',
		lc => 'ar',
		ingredients_text => 'سكر، حبوب تحتوي على الغلوتين، ملح.'
	},
	# the word right before the "may contain" phrase is dropped (known limitation)
	{
		id => 'ar-traces-after-arabic-comma-list',
		lc => 'ar',
		ingredients_text => 'قمح، غلوتين، صويا، حليب قد يحتوي على: بيض.'
	},
	{
		id => 'ar-allergens-contains-after-colon',
		lc => 'ar',
		ingredients_text => 'سكر، ملح. مسببات الحساسية: يحتوي على السمسم.'
	},
	{
		id => 'ar-vitamins-and',
		lc => 'ar',
		ingredients_text => 'سكر، فيتامين A و D3'
	},
	# Turkish allergens: "içerir" after the allergens, in a parenthesis or at the start of a sentence
	{
		id => 'tr-contains-suffix',
		lc => 'tr',
		ingredients_text =>
			'Buğday unu (Gluten İçerir), şeker. Süt ürünü ve soya proteini içerir. Bu ürün 8 porsiyon içerir.'
	}
);

foreach my $test_ref (@tests) {

	my $testid = $test_ref->{id};
	my $l = $test_ref->{lc};    # Language
	my $ingredients_text = $test_ref->{ingredients_text};
	my $preparsed = preparse_ingredients_text($l, $ingredients_text);
	$test_ref->{preparsed_ingredients_text} = $preparsed;

	compare_to_expected_results($test_ref, "$expected_result_dir/$testid.json", $update_expected_results);
}

foreach my $test (
	['fr', 'vitamine E 105 mg', 'vitamine E 105 mg'],
	['fr', 'vitamine  E 105 mg', 'vitamine E 105 mg'],
	['fr', "vitamine \tE 105 mg", 'vitamine E 105 mg'],
	['fr', 'vitamine E 105,125 mg', 'vitamine E 105,125 mg'],
	['el', 'βιταμίνη E 105 mg', 'βιταμίνη E 105 mg'],
	['ru', 'витамин е 105 мг', 'витамин е 105 мг'],
	['fr', 'vitamines A, C et E 105 mg', 'vitamines, vitamine A, vitamine C, vitamine E 105 mg'],
	['fr', 'vitamines A, C  et  E 105 mg', 'vitamines, vitamine A, vitamine C, vitamine E 105 mg'],
	['en', 'vitamins A, C and E 105 mg', 'vitamins, vitamin A, vitamin C, vitamin E 105 mg'],
	['pl', 'witaminy A, C i E 105 mg', 'witaminy, witamina A, witamina C, witamina E 105 mg'],
	['el', 'βιταμίνες A, B6 και D', 'βιταμίνες, vitamin A, vitamin B6, vitamin D'],
	['gl', 'vitamina A, B6 e D', 'vitamina, vitamin A, vitamin B6, vitamin D'],
	['id', 'vitamin A, B6 dan D', 'vitamin, vitamin A, vitamin B6, vitamin D'],
	['lt', 'vitaminai A, B6 ir D', 'vitaminai, vitamin A, vitamin B6, vitamin D'],
	['lv', 'vitamīni A, B6 un D', 'vitamīni, vitamin A, vitamin B6, vitamin D'],
	['ms', 'vitamin A, B6 dan D', 'vitamin, vitamin A, vitamin B6, vitamin D'],
	['nn', 'vitaminer A, B6 og D', 'vitaminer, vitamin A, vitamin B6, vitamin D'],
	['no', 'vitaminer A, B6 og D', 'vitaminer, vitamin A, vitamin B6, vitamin D'],
	['oc', 'vitamina A, B6 e D', 'vitamina, vitamin A, vitamin B6, vitamin D'],
	['tr', 'vitamin A, B6 ve D', 'vitamin, vitamin A, vitamin B6, vitamin D'],
	['tr', 'Vitaminler (E, A, D)', 'vitamin, vitamin E, vitamin A, vitamin D'],
	['sq', 'vitamina A, B6 dhe D', 'vitaminat, vitamin A, vitamin B6, vitamin D'],
	['tl', 'bitamina A, B6 at D', 'bitamina, vitamin A, vitamin B6, vitamin D'],
	['uk', 'вітаміни A, B6 i D', 'вітаміни, vitamin A, vitamin B6, vitamin D'],
	['uz', 'vitaminlar A, B6 va D', 'vitaminlar, vitamin A, vitamin B6, vitamin D'],
	['vi', 'vitamin A, B6 và D', 'vitamin, vitamin A, vitamin B6, vitamin D'],
	['fr', 'vitamines (A, C et E) 105 mg', 'vitamines, vitamine A, vitamine C, vitamine E 105 mg'],
	[
		'fr',
		'vitamines A, C et E 105 mg, colorant E 120',
		'vitamines, vitamine A, vitamine C, vitamine E 105 mg, colorant : e120'
	],
	['fr', 'E 330, E-160a(ii), INS 471', 'e330, e160aii, e471'],
	['ru', 'е 330', 'e330'],
	)
{
	my ($lc, $text, $expected) = @$test;
	is(preparse_ingredients_text($lc, $text), $expected, "vitamins and E-numbers: $lc / $text");
}

# Food and feed codes share whitespace handling, without consuming a dosage.
foreach my $test (
	['3B 103, 3B 202, 3B 405, 3B 502, 3B 603, 3B 801', '3b103, 3b202, 3b405, 3b502, 3b603, 3b801'],
	["3b\t103, 3a\x{a0}672a, E  330", '3b103, 3a672a, e330'],
	['1b 306(i), 1b306(ii), 3a 825ii', '1b306(i), 1b306(ii), 3a825ii'],
	['3b 103 105 mg, E 330 105 mg', '3b103 105 mg, e330 105 mg'],
	['3b 999, 3a 700i, lot 1B 064, 2B 1003131447', '3b 999, 3a700i, lot 1B 064, 2B 1003131447'],
	['Omega 3b 150mg, Omega 3b 103 mg, Omega E 150 mg', 'Omega 3b 150mg, Omega 3b 103 mg, Omega E 150 mg'],
	['Omega-E 150mg, Omega-3b 103 mg', 'Omega-E 150mg, Omega-3b 103 mg'],
	['E 330 mg, INS 471 mg, 3b 103,5 mg', 'E 330 mg, INS 471 mg, 3b 103,5 mg'],
	['E 105,125 mg, E 1050 UI, 3b 103 mg/kg', 'E 105,125 mg, E 1050 UI, 3b 103 mg/kg'],
	['3b 103 fer 73,2 mg', '3b103 fer 73,2 mg'],
	['3b 103 et 3b 104, 3a 672a 3a 671', '3b103, 3b104, 3a672a, 3a671'],
	['3b607 et 3b605, E8 et 3b811', '3b607 et 3b605, E8 et 3b811'],
	['E 150 d, E 100g, 3b 103g', 'e150d, E 100g, 3b 103g'],
	)
{
	is(preparse_ingredients_text('fr', $test->[0]), $test->[1], "food and feed codes: $test->[0]");
}

foreach my $test (
	['pt', 'INS 500ii, INS 450iii', 'e500ii, e450iii'],
	['ro', 'apă și sare', 'apă și sare'],
	['ro', 'lapte şi soia', 'lapte și soia'],    # ş (cedilla) is normalized to ș (comma below)
	['ro', 'E 330 şi E 331', 'e330, e331'],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]), $test->[2], "code variants and conjunctions: $test->[1]");
}

# Abbreviations with dots: a dot followed by a space matches ". ", "." or " ",
# other dots match "." or ". ", but no other character
foreach my $test (
	['en', 'salt, i.a. pepper', 'salt, inter alia pepper'],
	['en', 'salt, i. a. pepper', 'salt, inter alia pepper'],
	['es', 'm.g. 20%', 'materia grasa 20%'],
	['es', 'm. g. 20%', 'materia grasa 20%'],
	['es', '100 mxg', '100 mxg'],
	['nb', 'kons.middel (E202)', 'konserveringsmiddel (e202)'],
	['nb', 'kons. middel (E202)', 'konserveringsmiddel (e202)'],
	['nb', 'kons-middel (E202)', 'kons-middel (e202)'],
	['fr', '2 c.s. de sucre', '2 cuillère à soupe de sucre'],
	['fr', '2 c. s. de sucre', '2 cuillère à soupe de sucre'],
	['fr', '1 c. à s. de miel', '1 cuillère à soupe de miel'],
	['fr', '1 c à s de miel', '1 cuillère à soupe de miel'],
	['fr', '1 c.à.c de sel', '1 cuillère à café de sel'],
	['fr', 'en cas de doute', 'en cas de doute'],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]), $test->[2], "abbreviations: $test->[0] / $test->[1]");
}

# Ranges in French recipes
foreach my $test (
	["2 à 3 gousses d'ail", "2-3 gousses d'ail"],
	['2 ou 3 œufs', '2-3 œufs'],
	['1,5 à 2 kg de pommes de terre', '1.5-2 kg de pommes de terre'],
	['E330 ou 331', 'e330 ou 331'],
	)
{
	is(preparse_ingredients_text('fr', $test->[0]), $test->[1], "ranges: $test->[0]");
}

# Footnote markers with superscript parentheses, and footnote right after a comma
foreach my $test (
	[
		"Eau, extrait de thé vert⁽¹⁾ (0,12%), sucre, ⁽¹⁾ Certifié Rainforest Alliance.",
		"Eau, extrait de thé vert Vérifié Rainforest Alliance (0.12%), sucre"
	],
	[
		"Eau, extrait de thé vert(1), sucre,(1) Certifié Rainforest Alliance.",
		"Eau, extrait de thé vert Vérifié Rainforest Alliance, sucre"
	],
	)
{
	is(preparse_ingredients_text('fr', $test->[0]), $test->[1], "footnotes: $test->[0]");
}

# Misspellings with a hyphen
is(
	preparse_ingredients_text('fr', 'farine, sel-poivre'),
	'farine, sel, poivre',
	'misspelling with a hyphen: sel-poivre'
);

# a dash before "and" stands for the shared end of two compound words
foreach my $test (
	['et', "maasika lõhna - ja maitseaine", "maasika lõhna- ja maitseaine"],
	# a dash between two ingredients is still a separator
	['et', "suhkur - sool", "suhkur - sool"],
	['et', "suhkur - jahu", "suhkur - jahu"],
	# other languages are unchanged
	# Finnish: the dash is kept as a separator by this rule, but the compound words are then developed,
	# and as "aromiaineet" and "makuaineet" are both flavourings, we keep only 1 ingredient
	['fi', "aromi - ja makuaineet", "makuaineet"],
	['fr', "sel - et poivre", "sel - poivre"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]), $test->[2], "dash before and: $test->[0] / $test->[1]");
}

# compound words abbreviated with a dash, sharing their end or their start
foreach my $test (
	# shared end
	['nl', "rogge- en tarwebloem, zout", "roggebloem, tarwebloem, zout"],
	['nl', "rogge - en tarwebloem", "roggebloem, tarwebloem"],
	['nl', "rogge-, spelt- en tarwebloem", "roggebloem, speltbloem, tarwebloem"],
	['de', "Weizen- und Roggenmehl, Salz", "Weizenmehl, Roggenmehl, Salz"],
	# shared start
	['nl', "tarwebloem, tarwekiemen en -zemelen, zout", "tarwebloem, tarwekiemen, tarwezemelen, zout"],
	['nl', "tarwekiemen en - zemelen", "tarwekiemen, tarwezemelen"],
	['de', "Weizenkeime und -kleie, Salz", "Weizenkeime, Weizenkleie, Salz"],
	# examples from products in each language
	['de', "Kuh-, Ziegen- und Schafsmilch", "Kuhmilch, Ziegenmilch, Schafsmilch"],
	# "Eisenoxide" and "Eisenhydroxide" are the same additive (E172): kept as 1 ingredient
	['de', "Farbstoff: Eisenoxide und -hydroxide", "Farbstoff: Eisenoxide"],
	['fi', "kalsiumkarbonaatti ja -fosfaatti", "kalsiumkarbonaatti, kalsiumfosfaatti"],
	['de', "Weizen- und Roggenvollkornmehl", "Weizenvollkornmehl, Roggenvollkornmehl"],
	['nl', "citroensap en -pulp", "citroensap, citroenpulp"],
	['nl', "zonnebloem- en katoenzaadolie", "zonnebloemolie, katoenzaadolie"],
	['sv', "gris- och nötkött", "griskött, nötkött"],
	# linking "s" (interfix) before the dash
	['de', "Rinds- und Schweinefleisch", "Rindsfleisch, Schweinefleisch"],
	['da', "hvidløgs- og løgpulver", "hvidløgspulver, løgpulver"],
	['nb', "lamme- og svinekjøtt", "lammekjøtt, svinekjøtt"],
	['fi', "rapsi- ja oliiviöljy", "rapsiöljy, oliiviöljy"],
	['nb', "syrer (melke- og sitronsyre)", "syrer (melkesyre, sitronsyre)"],
	['da', "syre (mælke- og citronsyre)", "syre (mælkesyre, citronsyre)"],
	['et', "hakkliha (sea- ja veiseliha)", "hakkliha (sealiha, veiseliha)"],
	# the added part takes the letter case of the word it is added to
	['de', "MALZ- und Maisextraktpulver", "MALZEXTRAKTPULVER, Maisextraktpulver"],
	['da', "emulgator (solsikke- og SOJALECITHIN)", "emulgator (solsikkelecithin, SOJALECITHIN)"],
	# unchanged: no known compound word, mono- and di- prefixes, language without compound words
	# all the expanded words are the same ingredient: keep only 1 ingredient
	['fi', "luontaiset aromi- ja makuaineet", "luontaiset makuaineet"],
	['fi', "sokeri, aromi- ja makuaineet, suola", "sokeri, makuaineet, suola"],
	['nl', "suiker - en zout", "suiker - en zout"],
	# the first word is the start of the complete word: we must not rebuild the complete word
	# ("palm" + "pitolie"), but we can find the shared end ("palm" + "olie")
	['nl', "palm- en palmpitolie", "palmolie, palmpitolie"],
	['de', "Milch- und Milchprodukte", "Milch - und Milchprodukte"],
	# the abbreviated form is itself a known ingredient (flavouring)
	['et', "looduslikud lõhna- ja maitseained", "looduslikud lõhna- ja maitseained"],
	['nl', "mono- en diglyceriden van vetzuren", "mono- en diglyceriden van vetzuren"],
	['de', "Mono- und Diglyceride von Speisefettsäuren", "Mono- und Diglyceride von Speisefettsäuren"],
	['en', "wheat germ and -bran", "wheat germ and - bran"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]),
		$test->[2], "dash abbreviated compound words: $test->[0] / $test->[1]");
}

# mono-, di-, tri- prefixes (examples from products)
foreach my $test (
	# prefix followed by "and" in the language of the ingredients list, and another prefix
	['fr', "di - et triphosphates", "di- et triphosphates"],
	['fr', "di-et triphosphates", "di- et triphosphates"],
	['fr', "di - et polyphosphates", "di- et polyphosphates"],
	['fr', "tri - et diphosphates", "tri- et diphosphates"],
	['de', "Di - und Triphosphate", "Di- und Triphosphate"],
	['en', "di - and triphosphates", "di- and triphosphates"],
	['it', "di - e trifosfati", "di- e trifosfati"],
	['en', "tri - and dicalcium phosphate", "tri- and dicalcium phosphate"],
	['en', "tri- and dicalcium phosphate", "tri- and dicalcium phosphate"],
	['fr', "mono - et diglycérides d'acides gras", "mono- et diglycérides d'acides gras"],
	['fr', "mono-et diglycérides d'acides gras", "mono- et diglycérides d'acides gras"],
	# several spaces after the dash
	['nl', "mono-  en diglyceriden van vetzuren", "mono- en diglyceriden van vetzuren"],
	['fr', "mono -  et diglycérides d'acides gras", "mono- et diglycérides d'acides gras"],
	['fr', "mono et diglycérides d'acides gras", "mono- et diglycérides d'acides gras"],
	['en', "mono - and diglycerides", "mono- and diglycerides"],
	['en', "mono-and diglycerides", "mono- and diglycerides"],
	['en', "mono - & diglycerides", "mono- and diglycerides"],
	['de', "Mono - und Diglyceride von Speisefettsäuren", "Mono- und Diglyceride von Speisefettsäuren"],
	['nl', "mono - en diglyceriden van vetzuren", "mono- en diglyceriden van vetzuren"],
	['pl', "mono - i diglicerydy kwasów tłuszczowych", "mono- i diglicerydy kwasów tłuszczowych"],
	['ro', "mono-şi digliceride ale acizilor grași", "mono- și digliceride ale acizilor grași"],
	# mono-diglycérides -> mono- et diglycérides
	['fr', "mono-diglycérides d'acides gras", "mono- et diglycérides d'acides gras"],
	['fr', "mono - diglycérides d'acides gras", "mono- et diglycérides d'acides gras"],
	['en', "mono-diglycerides", "mono- and diglycerides"],
	['en', "mono-di-glycerides", "mono- and diglycerides"],
	['es', "mono-diglicéridos de ácidos grasos", "mono- y diglicéridos de ácidos grasos"],
	# prefix joined to the next word
	['fr', "di-glycérides d'acides gras", "diglycérides d'acides gras"],
	[
		'en',
		"mono-sodium glutamate, mono - calcium phosphate, di-potassium phosphate",
		"monosodium glutamate, monocalcium phosphate, dipotassium phosphate"
	],
	['fr', "di-acétate de sodium, di-phosphates", "diacétate de sodium, diphosphates"],
	['de', "Mono - natriumglutamat", "Mononatriumglutamat"],
	['en', "tri-calcium phosphate", "tri-calcium phosphate"],
	# not joined to short words
	['en', "di-t-butyl hydroxyhydrocinnamate", "di-t-butyl hydroxyhydrocinnamate"],
	# short word that is not "and" in the language of the ingredients list (typo or other language):
	# not joined, but the dash is not kept as a separator
	['en', "mono - und Diglyceride", "mono- und Diglyceride"],
	['fr', "mono - and diglycerides", "mono- and diglycerides"],
	['ro', "mono - ti digliceride ale acizilor grași", "mono- ti digliceride ale acizilor grași"],
	# additive class without a colon, followed by mono- and diglycerides
	[
		'de',
		"Emulgator Mono - und Diglyceride von Speisefettsäuren",
		"Emulgator : Mono- und Diglyceride von Speisefettsäuren"
	],
	['fr', "émulsifiant mono - et diglycérides d'acides gras", "émulsifiant : mono- et diglycérides d'acides gras"],
	[
		'it',
		"emulsionante mono-e digliceridi degli acidi grassi",
		"emulsionante : mono- e digliceridi degli acidi grassi"
	],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]), $test->[2],
		"mono, di, tri prefixes: $test->[0] / $test->[1]");
}

# HTML entities, GMO thresholds and missing separators between ingredients with percents
foreach my $test (
	['en', "salt &amp; pepper", "salt and pepper"],
	# decoded once
	['en', "salt &amp;lt; pepper", "salt &lt; pepper"],
	['fr', "Jambon de porc nourri sans OGM (< 0,9%), sel", "Jambon de porc nourri sans OGM, sel"],
	['fr', "Jambon de porc nourri sans OGM (&lt; 0.9 %), sel", "Jambon de porc nourri sans OGM, sel"],
	['fr', "Lait de vaches nourries sans OGM <0,9 %, sucre", "Lait de vaches nourries sans OGM, sucre"],
	['fr', "carotte 23,4% oignon 9,9%, chou-fleur 9,9%", "carotte 23.4%, oignon 9.9%, chou-fleur 9.9%"],
	# not split: connectors ("ou" is turned to "et"), percent before the ingredient
	['fr', "lait écrémé à 1,4% de matière grasse 90%", "lait écrémé à 1.4% de matière grasse 90%"],
	['fr', "chocolat noir 70% cacao 20%, sucre", "chocolat noir 70% cacao 20%, sucre"],
	['fr', "lait entier 3,5% matière grasse 90%, sucre", "lait entier 3.5% matière grasse 90%, sucre"],
	['fr', "LAIT anhydre 21,8% cacao 10,9%", "LAIT anhydre 21.8%, cacao 10.9%"],
	['fr', "huile de tournesol 5% d'ail 3%", "huile de tournesol 5% d'ail 3%"],
	['fr', "Fraise 50% ou abricot 50%", "Fraise 50% et abricot 50%"],
	['fr', "FARINE, 32,1% BEURRE 5,6% SÉSAME", "FARINE, 32.1% BEURRE 5.6% SÉSAME"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]), $test->[2], "entities and percents: $test->[1]");
}

# Danish oil / fat and protein categories and types
foreach my $test (
	# category followed by an enumeration of types
	['vegetabilsk olie (solsikke, raps)', 'vegetabilsk olie (solsikkeolie, rapsolie)'],
	['vegetabilsk olie (solsikke og raps)', 'vegetabilsk olie (solsikkeolie, rapsolie)'],
	['vegetabilske olier (palme, kokos og shea)', 'vegetabilske olier (palmeolie, kokosolie, sheaolie)'],
	['vegetabilsk fedt (palme, shea)', 'vegetabilsk fedt (palmefedt, sheafedt)'],
	# category followed by a single type
	['vegetabilsk olie (raps)', 'vegetabilsk olie (rapsolie)'],
	# oil must give oil even when the corresponding fat exists in the taxonomy (palmefedt, sheafedt)
	['vegetabilsk olie (palme)', 'vegetabilsk olie (palmeolie)'],
	['vegetabilsk fedt (palme)', 'vegetabilsk fedt (palmefedt)'],
	['vegetabilsk olie: solsikke', 'vegetabilsk olie (solsikkeolie)'],
	# Danish compound words with an elided first category: "solsikke- og rapsolie"
	['solsikke- og rapsolie', 'olie (solsikkeolie, rapsolie)'],
	['palme- og kokosfedt', 'fedt (palmefedt, kokosfedt)'],
	['sukker, solsikke- og rapsolie, salt', 'sukker, olie (solsikkeolie, rapsolie), salt'],
	# proteins
	['vegetabilsk protein (ærte, soja)', 'vegetabilsk protein (ærteprotein, sojaprotein)'],
	['protein (mælke, soja)', 'protein (mælkeprotein, sojaprotein)'],
	['ærte- og risprotein', 'protein (ærteprotein, risprotein)'],
	['vegetabilske proteiner (soja, majs)', 'vegetabilske proteiner (sojaprotein, majsprotein)'],
	# kikærte must not be matched as ærte
	['ærte- og kikærteprotein', 'protein (ærteprotein, kikærteprotein)'],
	[
		'vegetabilsk protein (havre, kartoffel, solsikke, hvede)',
		'vegetabilsk protein (havreprotein, kartoffelprotein, solsikkeprotein, hvedeprotein)'
	],
	['solsikke- og palmefedt', 'fedt (solsikkefedt, palmefedt)'],
	# not developed: one of the types is not listed
	['vegetabilsk olie (solsikke, hasselnød)', 'vegetabilsk olie (solsikke, hasselnød)'],
	# not developed: no category
	['sukker, solsikke, raps', 'sukker, solsikke, raps'],
	# "salt" starts with the "sal" type: must not be changed
	['salt og sojaolie', 'salt og sojaolie'],
	)
{
	is(preparse_ingredients_text('da', $test->[0]), $test->[1], "da categories and types: $test->[0]");
}

# HTML entities, mangled HTML entities (& and ; turned into commas), subscript digits
foreach my $test (
	['it', "farina di grano tenero tipo &quot;00&quot;, acqua", 'farina di grano tenero tipo "00", acqua'],
	['en', "salt &amp; pepper, sugar &lt;1%", "salt and pepper, sugar <1%"],
	['en', "rapeseed&nbsp;oil, baker&#39;s yeast", "rapeseed oil, baker's yeast"],
	['it', "Farina di GRANO tenero tipo ,quot,0,quot, 32%, acqua", 'Farina di GRANO tenero tipo "0" 32%, acqua'],
	['it', "semi di chia ,quot,Salvia hispanica,quot, (2,7%), sale", 'semi di chia "Salvia hispanica" (2.7%), sale'],
	['en', "wheat flour type ,quot,0,quot,, water", 'wheat flour type "0", water'],
	['it', "zucchero, sale ,lt,1%", "zucchero, sale <1%"],
	# not a mangled entity: "quot" or "lt" as separate list items are kept
	['it', "acqua, lt, sale", "acqua, lt, sale"],
	[
		'de',
		"Zucker, Vitamine (B₁, B₂, B₆, B₁₂, D₃)",
		"Zucker, vitamine, vitamin B1, vitamin B2, vitamin B6, vitamin B12, vitamin D3"
	],
	# a decimal concentration per volume is not turned into a percentage
	['de', "Extraktgehalt: 1,2 g/l", "Extraktgehalt: 1,2 g/l"],
	# per 100 g is still a percentage
	['de', "Fruchtgehalt: 45,5 g/100 g", "Fruchtgehalt: 45.5%/100 g"],
	['fr', "eau, CO₂", "eau, CO2"],
	# superscript digits are footnote markers and are kept
	['fr', "sucre¹, sel²", "sucre¹, sel²"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]),
		$test->[2], "entities and subscripts: $test->[0] / $test->[1]");
}

# slashes inside compound units are protected, but only when the numerator starts a token
foreach my $test (
	["Calcium 40 mg/l, Natrium", "Calcium 40 mg\N{U+2044}l, Natrium"],
	["Bifidobacterium 10 UFC/ml", "Bifidobacterium 10 UFC\N{U+2044}ml"],
	["Sellerie/L-Cystein", "Sellerie/L-Cystein"],
	["Zwiebeln/Knoblauch", "Zwiebeln/Knoblauch"],
	)
{
	is(protect_compound_unit_slashes($test->[0]), $test->[1], "compound unit slashes: $test->[0]");
}

# coordinated modifiers sharing the last word (noun) of an ingredient:
# expanded only if every "modifier noun" combination is a known ingredient
foreach my $test (
	['nl', "rode en witte druiven", "rode druiven, witte druiven"],
	['nl', "witte en rode druiven", "witte druiven, rode druiven"],
	['nl', "rode en witte druiven, suiker", "rode druiven, witte druiven, suiker"],
	['nl', "suiker, rode en witte druiven", "suiker, rode druiven, witte druiven"],
	['nl', "Rode en Witte Druiven", "Rode Druiven, Witte Druiven"],
	['en', "red and white grapes", "red grapes, white grapes"],
	['de', "rote und weiße Trauben", "rote Trauben, weiße Trauben"],
	# combined with the dash abbreviated compound words rule
	['nl', "tarwekiemen en -zemelen, rode en witte druiven", "tarwekiemen, tarwezemelen, rode druiven, witte druiven"],
	# unchanged: "modifier noun" combinations that are not known ingredients
	['nl', "zoute en zoete drop", "zoute en zoete drop"],
	['nl', "rode, witte en gele druiven", "rode, witte en gele druiven"],
	# unchanged: no shared noun after the "and"
	['nl', "suiker en zout", "suiker en zout"],
	# unchanged: the words before "and" are ingredients on their own, not modifiers
	['en', "fish and fish derivatives", "fish and fish derivatives"],
	['en', "egg and egg yolk", "egg and egg yolk"],
	['en', "sugar and glucose syrup", "sugar and glucose syrup"],
	['en', "milk and cocoa powder", "milk and cocoa powder"],
	['en', "water, sugar and glucose syrup, salt", "water, sugar and glucose syrup, salt"],
	# unchanged: mono-/di- prefixes, French elided preposition, English "infusions from"
	['nl', "mono- en diglyceriden van vetzuren", "mono- en diglyceriden van vetzuren"],
	['fr', "jus de carotte, d'aronia et de raisin", "jus de carotte, d'aronia et de raisin"],
	['en', "strong infusions from rooibos 1,4% and camomile", "strong infusions from rooibos 1.4% and camomile"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]),
		$test->[2], "coordinated modifiers with shared noun: $test->[0] / $test->[1]");
}

# a footnote legend naming the organic label is removed, its symbol becomes the label
foreach my $test (
	["cs", "cukr*, sůl. *z ekologického zemědělství", "cukr Bio, sůl."],
	["cs", "mléko*, kultury. * produkt kontrolovaného ekologického zemědělství", "mléko Bio, kultury."],
	["cs", "mléko*, kultury. *viz obal", "mléko*, kultury. *viz obal"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]), $test->[2], "organic legend: $test->[0] / $test->[1]");
}

# additive numbers without E or INS, in brackets right after an additive class, get an E
foreach my $test (
	["en", "acidity regulators (330 & 331)", "acidity regulators (e330, e331)"],
	["en", "acidity regulators (330, 331(iii))", "acidity regulators (e330, e331iii)"],
	# a number that is not an additive stays as it is
	["en", "colours (150d, 9999)", "colours (e150d, 9999)"],
	# unchanged: a percentage or a quantity, not additive numbers
	["en", "colour (12%)", "colour (12%)"],
	["en", "acid (330 g)", "acid (330 g)"],
	["en", "emulsifier (322 mg)", "emulsifier (322 mg)"],
	# unchanged: something else than numbers in the brackets
	["en", "acidity regulator (330, citric acid)", "acidity regulator (330, citric acid)"],
	# unchanged: not after an additive class
	["en", "milk solids (330)", "milk solids (330)"],
	)
{
	is(preparse_ingredients_text($test->[0], $test->[1]),
		$test->[2], "additive numbers without E or INS: $test->[0] / $test->[1]");
}

done_testing();
