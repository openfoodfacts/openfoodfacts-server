#!/usr/bin/perl -w

use ProductOpener::PerlStandards;
use utf8;

use Test2::V0;
use Data::Dumper;
$Data::Dumper::Terse = 1;
$Data::Dumper::Sortkeys = 1;
use Log::Any::Adapter 'TAP';
use JSON;

use ProductOpener::Products qw/compute_languages/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::ProductsTags qw/:all/;
use ProductOpener::Ingredients
	qw/clean_ingredients_text detect_allergens_from_text extract_additives_from_text extract_ingredients_from_text/;
use ProductOpener::Test qw/compare_to_expected_results init_expected_results normalize_product_for_test_comparison/;

my ($test_id, $test_dir, $expected_result_dir, $update_expected_results) = (init_expected_results(__FILE__));

my @tests = (
	# French basic allergens test
	[
		'fr-basic-allergens',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr =>
				"Eau, LAIT, farine de BLE, sucre, sel, _oeufs_, moutarde, _crustacés_, fruits à coque, _céleri_, POISSON, crème de cassis. Contient mollusques. Peut contenir des traces d'arachide, de _soja_, de LUPIN, et de sésame "
		}
	],

	# French ingredients with allergens
	[
		'fr-ingredients-allergens',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "Farine (blé), graines [sésame], condiments (moutarde), sucre de canne, lait de coco"
		}
	],

	# French multiple allergens
	[
		'fr-multiple-allergens',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr =>
				"Farine de blé et de lupin, épices (soja, moutarde et céleri), crème de cassis, traces de fruits à coques, d'arachide et de poisson"
		}
	],

	# French pizza ingredients
	[
		'fr-pizza-ingredients',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr =>
				"Garniture 61% : sauce tomate 32% (purée de tomate, eau, farine de blé, sel, amidon de maïs), mozzarella 26%, chiffonnade de jambon cuit standard 21% (jambon de porc, eau, sel, dextrose, sirop de glucose, stabilisant : E451, arômes naturels, gélifiant : E407, lactose, bouillon de porc, antioxydant : E316, conservateur : E250, ferments), champignons de Paris 15% (champignons, extrait naturel de champignon concentré), olives noires avec noyau (stabilisant : E579), roquette 0,6%, basilic et origan. Pourcentages exprimés sur la garniture. Pâte 39% : farine de blé, eau, levure boulangère, sel, farine de blé malté."
		}
	],

	# French traces
	[
		'fr-traces',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr =>
				"Traces éventuelles de céréales contenant du gluten, fruits à coques, arachide, soja et oeuf."
		}
	],

	# French scallops
	[
		'fr-noix-saint-jacques',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "Noix de Saint-Jacques"
		}
	],

	# French scallops abbreviated
	[
		'fr-noix-st-jacques',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "Noix de St-Jacques"
		}
	],

	# French scallops without "noix"
	[
		'fr-saint-jacques',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "Saint Jacques"
		}
	],

	# French scallops abbreviated without "noix"
	[
		'fr-st-jacques',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "St Jacques"
		}
	],

	# French wheat flour
	[
		'fr-farine-ble',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "Farine de blé 97%"
		}
	],

	# French wheat flour with allergens in allergens field
	[
		'fr-farine-ble-sulfites',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr => "Farine de blé 97%",
			allergens => "Sulfites"
		}
	],

	# French multiple allergens with traces
	[
		'fr-moutarde-ble-traces-oeufs',
		{
			lc => "fr",
			lang => "fr",
			ingredients_text_fr =>
				"farine de graines de moutarde, 100 % semoule de BLE dur de qualité supérieure Traces éventuelles d'oeufs"
		}
	],

	# French allergens field only
	[
		'fr-allergens-field-only',
		{
			lc => "fr",
			lang => "fr",
			allergens => "Lait de vache, autres fruits à coque, autres céréales contenant du gluten"
		}
	],

	# Finnish basic allergens
	[
		'fi-basic-allergens',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi =>
				"Vesi, MAITO, VEHNÄjauho, sokeri, suola, _kananmunat_, sinappi, _äyriäiset_, pähkinöitä, _selleri_, KALA, _nilviäisiä_. Saattaa sisältää pieniä määriä LUPIINEJA, maapähkinöitä, _soijaa_ ja seesamia "
		}
	],

	# Finnish ingredients with allergens
	[
		'fi-ingredients-allergens',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi => "Jauho (vehnä), siemenet [seesami], mausteet (sinappi), ruokosokeri, kookosmaito"
		}
	],

	# Finnish multiple allergens with traces
	[
		'fi-multiple-allergens-traces',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi =>
				"vehnä ja lupiinijauho, mausteet (soija, sinappi ja selleri), saattaa sisältää pieniä määriä pähkinöitä, maapähkinöitä ja kalaa"
		}
	],

	# Finnish pizza ingredients
	[
		'fi-pizza-ingredients',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi =>
				"Täyte 61% : tomaattikastike 32% (tomaattipyree, vesi, vehnäjauho, suola, maissitärkkelys), mozzarella 26%, kinkku 21% (siankinkku, vesi, suola, dekstroosi, glukoosisiirappi, stabilisointiaine : E451, luontaiset aromit, hyytelöimisaine : E407, laktoosi, sianlihaliemi, hapettumisenestoaine : E316, säilöntäaine : E250, hapatteet), herkkusienet 15% (herkkusienet, luontainen herkkusieniuute), mustat oliivit (stabilisointiaine : E579), sinappikaali 0,6%, basilika ja oregano."
		}
	],

	# Finnish traces
	[
		'fi-traces',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi =>
				"Saattaa sisältää muita gluteenia sisältäviä viljoja, pähkinöitä, maapähkinöitä, soijaa ja kananmunia."
		}
	],

	# Finnish wheat flour
	[
		'fi-vehnajauho',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi => "vehnäjauho 97%"
		}
	],

	# Finnish wheat flour with allergens in allergens field
	[
		'fi-vehnajauho-sulfiitteja',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi => "vehnäjauho 97%",
			allergens => "Sulfiitteja"
		}
	],

	# Finnish mustard and wheat with traces of eggs
	[
		'fi-sinappi-vehna-kananmuna',
		{
			lc => "fi",
			lang => "fi",
			ingredients_text_fi => "sinappijauhe, VEHNÄsuurimo. Saattaa sisältää kananmunaa"
		}
	],

	# Finnish allergens field only
	[
		'fi-allergens-field-only',
		{
			lc => "fi",
			lang => "fi",
			allergens => "Lehmänmaito, pähkinöitä, gluteenia sisältäviä viljoja."
		}
	],

	# French allergens with markup styles
	[
		'fr-allergens-markup',
		{
			lc => "fr",
			ingredients_text_fr => "Eau, BLE, _CELERI_, __GLUTEN__, _poisson_, FRAISE, _banane_, lupin, _mollusque_"
		}
	],

	# French salmon not highlighted
	[
		'fr-salmon-not-highlighted',
		{
			lc => "fr",
			ingredients_text_fr => "Filet de saumon sauvage certifié MSC, pêché en Pacifique Nord-est (100%)"
		}
	],

	# French allergens in ingredients and separate field
	[
		'fr-allergens-ingredients-and-field',
		{
			lc => "fr",
			ingredients_text_fr => "Saumon, oeufs, blé, chocolat",
			allergens => "Moutarde. Traces éventuelles de lupin"
		}
	],

	# French allergens and traces in separate fields
	[
		'fr-allergens-traces-fields',
		{
			lc => "fr",
			ingredients_text_fr => "Filet de saumon sauvage",
			allergens => "Céleri, crustacés et lupin. Peut contenir du soja, des sulfites et de la moutarde.",
			traces => "Oeufs"
		}
	],

	# French allergens uppercase format
	[
		'fr-allergens-uppercase',
		{
			lc => "fr",
			allergens =>
				"GLUTEN. TRACES POTENTIELLES: CRUSTACÉS, ŒUFS, POISSONS, SOJA, LAIT, FRUITS À COQUES, CÉLERI, MOUTARDE ET SULFITES."
		}
	],

	# English oat flakes
	[
		'en-oat-flakes',
		{
			lc => "en",
			lang => "en",
			ingredients_text_en => "Whole Grain Oat Flakes (65.0%)"
		}
	],

	# German with underscores
	[
		'de-underscores',
		{
			lc => "de",
			lang => "de",
			ingredients_text_de =>
				"Seitan 65% (_Weizen_eiweiß, Wasser), Rapsöl, Kidneybohnen, _Dinkel_vollkornmehl (_Weizen_art), Apfelessig, Gewürze, Tomatenmark, _Soja_soße (Wasser, _Soja_bohnen, Salz, _Weizen_mehl), Kartoffelstärke, Salz."
		}
	],

	# French salmon allergens and multiple traces
	[
		'fr-saumon-allergens-multiple-traces',
		{
			lc => "fr",
			ingredients_text_fr =>
				"Filet de saumon* 93%, jus de citron* 5%, sel marin, poivre*. *Ingrédients issus de l'agriculture biologique. Traces possibles de crustacés, mollusques, lait et gluten.",
			allergens => "poisson",
			traces => "crustacés, mollusques, lait, gluten"
		}
	],

	# Serbian "may contain" variants
	[
		'sr-moze-da-sadrzi',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr => "šećer, kakao maslac, mleko u prahu. Može da sadrži kikiriki, susam."
		}
	],
	[
		'sr-moze-sadrzati-u-tragovima',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr =>
				"šećer, kakao maslac, mleko u prahu. Može sadržati lešnik, badem, kikiriki u tragovima."
		}
	],
	[
		'sr-moze-da-sadrzi-u-tragovima',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr => "šećer, kakao maslac, mleko u prahu. Može da sadrži u tragovima: kikiriki."
		}
	],
	[
		'sr-moguce-je-prisustvo',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr => "pšenično brašno, voda, so. Moguće je prisustvo celera, jaja u tragovima."
		}
	],
	[
		'sr-moguce-je-prisustvo-without-diacritics',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr => "pšenično brašno, voda, so. Moguce je prisustvo kikirikija i soje u tragovima."
		}
	],
	[
		'sr-traces-list-with-and',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr =>
				"šećer, kakao maslac. Može da sadrži tragove kikirikija, susama i soje. Može sadržati tragove mleka, slačice i lupine."
		}
	],
	[
		'sr-wheat-without-diacritics',
		{
			lc => "sr",
			lang => "sr",
			ingredients_text_sr => "_PSENICNO_ brasno, secer, so."
		}
	],

	# Latvian traces: first item after "Var saturēt", trailing "daļiņas", "iespējama ... klātbūtne"
	# the first item right after "klātbūtne:" is not picked up yet
	[
		'lv-traces',
		{
			lc => "lv",
			lang => "lv",
			ingredients_text_lv =>
				"Kviešu milti, cukurs, sāls. Var saturēt olas un sojas daļiņas. Produktā iespējama šādu alergēnu klātbūtne: piens, sinepes."
		}
	],

	# Latvian traces: "Varsaturēt" without a space
	[
		'lv-traces-without-space',
		{
			lc => "lv",
			lang => "lv",
			ingredients_text_lv => "Cūkgaļa, sāls. Varsaturēt olas un sojas daļiņas."
		}
	],

	# Latvian traces: genitive "lipekļa" (gluten) followed by another allergen, "nevar izslēgt alergēnu" (cannot exclude allergens)
	[
		'lv-traces-gluten-genitive-cannot-exclude',
		{
			lc => "lv",
			lang => "lv",
			ingredients_text_lv =>
				"Cukurs, kakao sviests, sāls. Var saturēt kviešu lipekļa un olu daļiņas. Ražots darba vidē, kur nevar izslēgt alergēnu (riekstu, lipekļa, piena produktu, sezama sēklu) ietekmi."
		}
	],

	# Lithuanian traces: "Gali turėti", trailing "pėdsakų", "kitų", "produktų"
	[
		'lt-traces',
		{
			lc => "lt",
			lang => "lt",
			ingredients_text_lt =>
				"Kvietiniai miltai, cukrus, rapsų aliejus. Gali turėti sojų, pieno produktų, žemės riešutų ir kitų riešutų pėdsakų."
		}
	],

	# Lithuanian whole grain "visų grūdo dalių" is not a "may contain" phrase
	[
		'lt-whole-grain',
		{
			lc => "lt",
			lang => "lt",
			ingredients_text_lt =>
				"Visų grūdo dalių kvietiniai miltai 40%, visų grūdo dalių _AVIŽŲ_ dribsniai, cukrus. Gali būti pieno pėdsakų."
		}
	],
	# Russian "possible presence of traces"
	[
		'ru-traces-possible-presence',
		{
			lc => "ru",
			lang => "ru",
			ingredients_text_ru =>
				"сахар, мука пшеничная. Возможно наличие следов: молочных продуктов, арахиса, кунжута."
		}
	],
	# Russian traces sentence with a non-allergen item: it stays in the ingredients list,
	# the traces must still not be tagged as contained allergens
	[
		'ru-traces-with-non-allergen-item',
		{
			lc => "ru",
			lang => "ru",
			ingredients_text_ru =>
				"вишня, сахар. Продукт может содержать фрагменты косточек, арахиса, кунжута, грецкого ореха."
		}
	],
	# Russian "were not used in production, but their presence cannot be excluded"
	[
		'ru-traces-not-used-in-production',
		{
			lc => "ru",
			lang => "ru",
			ingredients_text_ru =>
				"сахар, какао тертое. При производстве не использовались орехи, арахис, кунжут, но их наличие в продукте полностью исключить невозможно."
		}
	],
	# Russian nominative allergen forms in a traces sentence
	[
		'ru-traces-nominative-forms',
		{
			lc => "ru",
			lang => "ru",
			ingredients_text_ru => "сахар, какао тертое. Продукт может содержать сою и молочные продукты."
		}
	],
	# Norwegian allergen names in a traces sentence
	[
		'nb-traces',
		{
			lc => "nb",
			lang => "nb",
			ingredients_text_nb =>
				"sukker, salt. Kan inneholde spor av skalldyr, bløtdyr, lupin, sulfitter, pekannøtter."
		}
	],
	# Czech traces sentence with a non-allergen item: the items after it stay in the ingredients list,
	# they must still be tagged as traces only, not as contained allergens
	[
		'cs-traces-with-non-allergen-item',
		{
			lc => "cs",
			lang => "cs",
			ingredients_text_cs =>
				"Cukr, kakaové máslo. Může obsahovat stopy arašídů, jiných skořápkových plodů, vajec, sezamu a celeru."
		}
	],
	[
		'cs-traces-accusative-forms',
		{
			lc => "cs",
			lang => "cs",
			ingredients_text_cs => "Koření, jedlá sůl. Může obsahovat hořčici a sezamová semínka."
		}
	],
	[
		'cs-traces-sesame-seeds',
		{
			lc => "cs",
			lang => "cs",
			ingredients_text_cs => "Ovesné vločky, cukr. Může obsahovat vejce, mléko, semena sezamu a ořechy."
		}
	],
	# Czech "may contain" written without diacritics
	[
		'cs-traces-without-diacritics',
		{
			lc => "cs",
			lang => "cs",
			ingredients_text_cs => "Cukr, kakaová hmota. MUZE OBSAHOVAT JINÉ OŘECHY A PŠENICI."
		}
	],
	# Bulgarian "и" (and) in the ingredients list and in the traces sentence:
	# contained allergens stay allergens, "may contain" ones stay traces
	[
		'bg-and-allergens-and-traces',
		{
			lc => "bg",
			lang => "bg",
			ingredients_text_bg =>
				"захар, лешници и мляко на прах, какаово масло. Може да съдържа следи от фъстъци и сусамено семе."
		}
	],
	[
		'bg-and-traces-short-names',
		{
			lc => "bg",
			lang => "bg",
			ingredients_text_bg => "захар, какаово масло. Може да съдържа следи от фъстъчени ядки и сусам."
		}
	],
	[
		'bg-may-contain-may-have-traces',
		{
			lc => "bg",
			lang => "bg",
			ingredients_text_bg => "захар, какаово масло. Може да има следи от фъстъци."
		}
	],
	[
		'bg-traces-allergen-forms',
		{
			lc => "bg",
			lang => "bg",
			ingredients_text_bg =>
				"захар, какаово масло. Продуктът може да съдържа следи от ядки, пшенично нишесте, зърнени култури съдържащи глутен, съдържащи глутен зърнени култури, яйчен меланж, яйчни продукти, яйчен протеин, соев лецитин, соеви продукти, мляко на прах, сухо мляко, суроватка на прах, млечни протеини, орехови ядки, сусамено семе."
		}
	],
	# Swedish allergen names in a traces sentence
	[
		'sv-traces',
		{
			lc => "sv",
			lang => "sv",
			ingredients_text_sv => "socker, salt. Kan innehålla spår av selleri, sötmandel, kamutvete, pistaschnöt."
		}
	],
	# "may contain" without "traces"
	[
		'sl-may-contain-without-traces',
		{
			lc => "sl",
			lang => "sl",
			ingredients_text_sl => "Sladkor, kakavovo maslo. Lahko vsebuje mleko."
		}
	],
	[
		'el-may-contain-without-traces',
		{
			lc => "el",
			lang => "el",
			ingredients_text_el => "Ζάχαρη, βούτυρο κακάο. Μπορεί να περιέχει γάλα."
		}
	],
	[
		'de-contains',
		{
			lc => "de",
			lang => "de",
			ingredients_text_de => "Zucker, Gewürze (enthält Senf)."
		}
	],
	[
		'de-may-contain-starting-like-contains',
		{
			lc => "de",
			lang => "de",
			ingredients_text_de => "Zucker, Kakaobutter. Enthält möglicherweise Milch."
		}
	],
	# a word before the "may contain" phrase
	[
		'cs-word-before-may-contain',
		{
			lc => "cs",
			lang => "cs",
			ingredients_text_cs => "Cukr, kakaové máslo. Výrobek může obsahovat arašídy a sóju."
		}
	],
	# Croatian allergen forms in a traces sentence
	[
		'hr-traces-allergen-forms',
		{
			lc => "hr",
			lang => "hr",
			ingredients_text_hr =>
				"šećer, kakaov maslac. Može sadržavati tragove soje, glutena od drugih žitarica, gluten od drugih žitarica, pšenica, raž, zob, zobi, pir, pira, psenica, psenice, psenicna, psenicne, psenicni, psenicno, razi, razeno, jecam, jecma, jecmeni, jecmeno, jecmenog, bjelanjak jajeta, indijske oraščice, indijske oraščiće, mekušci, mekušce, ribu, pistacija, oraha, ljuske orašastog voća te koštice, gorušica, sjemena sezama, iz pira."
		}
	],
	# Estonian allergen forms in a traces sentence
	[
		'et-traces-allergen-forms',
		{
			lc => "et",
			lang => "et",
			ingredients_text_et =>
				"suhkur, kakaovõi. Võib sisaldada gluteeni, gluteeni sisaldavaid teravilju, teisi gluteeni sisaldavaid teravilju, kaera, rukki, munatooteid, maapähkleid, maapähklit, maapähklite, piimatooteid, piimavalku, pähkleid, pähklite, teisi pähkleid, muid pähkleid, erinevaid pähkleid, mandleid, mandlit, metsapähkleid, metspähkleid, sarapuupähkleid, sarapuupähklit, kašupähkleid, sellerit, sinepit, sinepi, seesamiseemneid, seesamiseemnete."
		}
	],
	[
		'et-traces-allergen-forms-round-3',
		{
			lc => "et",
			lang => "et",
			ingredients_text_et =>
				"suhkur. Võib sisaldada sellerit, pähklite jälgi, munatooteid, pähklite jääke, piimatooteid, soja osakesi, seesamiseemnete jälgi, sinepit."
		}
	],
	# Turkish: "içerir" (contains) after the allergens, also in a parenthesis after an ingredient
	[
		'tr-contains-suffix',
		{
			lc => "tr",
			lang => "tr",
			ingredients_text_tr =>
				"Buğday unu (gluten içerir), şeker, aroma vericiler (süt içerir). Yer fıstığı ve soya içerir. Fenilalanin kaynağı içerir. Bu ürün 8 porsiyon içerir."
		}
	],
	# Turkish: statements after ":", with "/" or with a comma before "ve" (and)
	[
		'tr-contains-suffix-colon-and-slash',
		{
			lc => "tr",
			lang => "tr",
			ingredients_text_tr => "Şeker, tuz (süt/fındık içerir). Alerjen uyarısı: Gluten, susam, ve soya içerir."
		}
	],
	# Turkish: line breaks and "&" in the list, a line break inside an allergen name
	[
		'tr-contains-suffix-line-break-and-ampersand',
		{
			lc => "tr",
			lang => "tr",
			ingredients_text_tr => "Şeker, tuz (yumurta & susam içerir). Süt ve\nsoya içerir. Yer\nfıstığı içerir."
		}
	],
	# Turkish: "contains" sentence in all caps
	[
		'tr-contains-suffix-caps',
		{
			lc => "tr",
			lang => "tr",
			ingredients_text_tr => "Şeker, tuz. ALERJEN UYARISI: GLUTEN VE YUMURTA İÇERİR."
		}
	]
);

foreach my $test_ref (@tests) {
	my $testid = $test_ref->[0];
	my $product_ref = $test_ref->[1];

	# If we have "allergens" or "traces" values, write them to the corresponding tags
	# traces need to be first, as allergens might add traces
	foreach my $field ("traces", "allergens") {
		my $value = $product_ref->{$field};
		if (defined $value) {
			set_field_input_tags_for_source($product_ref, $product_ref->{lc}, $field, "packaging", $value);
		}
		# We delete the field as it's used as an input (only for testing), not as an output of the product object
		# What matters is the allergens_tags and traces_tags fields, as well as tags_sources
		delete $product_ref->{$field};
	}

	# Run the test
	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	# Remove any user-specific fields that might cause test failures
	if (exists $product_ref->{allergens_from_user}) {
		delete $product_ref->{allergens_from_user};
	}
	if (exists $product_ref->{traces_from_user}) {
		delete $product_ref->{traces_from_user};
	}

	# Compare with expected results
	normalize_product_for_test_comparison($product_ref);
	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json", $update_expected_results);
}

# Allergens marked with underscores can be the beginning of compound words.
my @underscore_compound_word_tests = (
	["nl", "_soja_lecithine", '<span class="allergen">soja</span>lecithine', "en:soybeans"],
	["sv", "_vete_mjöl", '<span class="allergen">vete</span>mjöl', "en:gluten"],
);

foreach my $test_ref (@underscore_compound_word_tests) {
	my ($lc, $ingredients_text, $expected_html, $expected_allergen) = @{$test_ref};
	my $product_ref = {lc => $lc, lang => $lc, "ingredients_text_$lc" => $ingredients_text};

	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	is($product_ref->{"ingredients_text_with_allergens_$lc"},
		$expected_html, "allergen markup works inside a $lc compound word");
	is($product_ref->{allergens_tags}, [$expected_allergen], "allergen is detected inside a $lc compound word");
}

# The first allergen after "may contain" is a trace also in languages without a "contains" phrase.
my @may_contain_first_trace_tests = (
	[
		"el",
		"ζάχαρη, αλάτι. Μπορεί να περιέχει ίχνη από γάλα, ξηρούς καρπούς και σουσάμι.",
		["en:milk", "en:nuts", "en:sesame-seeds"]
	],
	["fi", "sokeri, suola. Voi sisältää vähäisiä määriä maitoa.", ["en:milk"]],
	[
		"id",
		"gula, kakao bubuk. Mungkin mengandung kacang tanah, susu dan kedelai.",
		["en:milk", "en:peanuts", "en:soybeans"]
	],
	[
		"id",
		"gula, garam. Dapat mengandung: telur, kacang hazel, dan kacang tanah.",
		["en:eggs", "en:nuts", "en:peanuts"]
	],
	["id", "gula, garam. Diproduksi menggunakan peralatan yang juga memproses telur dan ikan.", ["en:eggs", "en:fish"]],
	["is", "sykur, salt. Getur innihaldið hnetur í snefilmagni.", ["en:nuts"]],
	[
		"nb",
		"sukker, salt. Kan inneholde spor av melk, mandler, hasselnøtter, cashewnøtter og pistasjnøtter.",
		["en:milk", "en:nuts"]
	],
	[
		"pt",
		"Arroz (98%), sal, antioxidante (extracto rico em tocoferóis). Pode conter vestígios de soja e leite.",
		["en:milk", "en:soybeans"]
	],
	[
		"ru",
		"сахар, соль. На предприятии используются молочные продукты, яичные продукты, кунжут.",
		["en:eggs", "en:milk", "en:sesame-seeds"]
	],
	["sk", "Semolina z tvrdej pšenice, voda. Môže obsahovať stopy sóje a horčice.", ["en:mustard", "en:soybeans"]],
	[
		"sl",
		"naravna aroma, etilni alkohol. Lahko vsebuje sledi soje, volčjega boba, gorčice in sezama.",
		["en:lupin", "en:mustard", "en:sesame-seeds", "en:soybeans"]
	],
	[
		"tr",
		"Şeker, kakao yağı. Eser miktarda yumurta, susam ve fındık içerebilir.",
		["en:eggs", "en:nuts", "en:sesame-seeds"]
	],
	["tr", "Şeker, kakao yağı. İz miktarda süt içerebilir.", ["en:milk"]],
	["ar", "سكر، ملح. قد يحتوي على آثار من الحليب و البندق.", ["en:milk", "en:nuts"]],
	["ar", "دقيق القمح، سكر. يحتوي على: الحليب. قد يحتوي على الفول السوداني.", ["en:peanuts"]],
);

foreach my $test_ref (@may_contain_first_trace_tests) {
	my ($lc, $ingredients_text, $expected_traces) = @{$test_ref};
	my $product_ref = {lc => $lc, lang => $lc, "ingredients_text_$lc" => $ingredients_text};

	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	is($product_ref->{traces_tags}, $expected_traces, "first allergen after may contain is a trace ($lc)");
}

# Allergens of an Arabic "contains" list separated by Arabic commas
{
	my $product_ref = {lc => "ar", lang => "ar", ingredients_text_ar => "سكر. يحتوي على: قمح، غلوتين، حليب."};
	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);
	is($product_ref->{allergens_tags}, ["en:gluten", "en:milk"], "Arabic comma separates allergens (ar)");
}

# Arabic "contains" statement after a colon, and allergens between Arabic commas in the ingredients list
{
	my $product_ref
		= {lc => "ar", lang => "ar", ingredients_text_ar => "سكر، حليب، ملح. مسببات الحساسية: يحتوي على السمسم."};
	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);
	is($product_ref->{allergens_tags}, ["en:milk", "en:sesame-seeds"], "contains statement after a colon (ar)");
	like(
		$product_ref->{ingredients_text_with_allergens_ar},
		qr/<span class="allergen">حليب<\/span>/,
		"allergen between Arabic commas (ar)"
	);
}

# A list in parentheses inside a "may contain" sentence belongs to the traces, not to the ingredient before it
# [lc, ingredients text, expected traces, expected number of ingredients]
my @may_contain_parenthesis_tests = (
	["en", "sugar, cinnamon. May contain traces of nuts (almonds, hazelnuts).", ["en:nuts"], 2],
	[
		"fr",
		"sucre, cannelle. Peut contenir des traces de fruits à coque (noisettes, amandes) et de lait.",
		["en:milk", "en:nuts"], 2
	],
	["id", "gula, garam. Dapat Mengandung: susu dan kacang tanah.", ["en:milk", "en:peanuts"], 2],
	[
		"id", "gula, garam. Dapat mengandung: kacang pohon (kacang hazel, kacang mete), telur.",
		["en:eggs", "en:nuts"], 2
	],
	[
		"sl",
		"sladkor, cimet. Lahko vsebuje sledi zrnja soje, jajc, oreškov (mandlji, lešniki, pistacija).",
		["en:eggs", "en:nuts", "en:soybeans"], 2
	],
	[
		"sr",
		"šećer, prirodne arome. Može sadržati tragove kikirikija, soje i glutena (pšenica).",
		["en:gluten", "en:peanuts", "en:soybeans"], 2
	],
	[
		"pt",
		"açúcar, sal. Pode conter: nozes (amêndoa, avelã), ovo, amendoim, soja.",
		["en:eggs", "en:nuts", "en:peanuts", "en:soybeans"], 2
	],
);

foreach my $test_ref (@may_contain_parenthesis_tests) {
	my ($lc, $ingredients_text, $expected_traces, $expected_ingredients_n) = @{$test_ref};
	my $product_ref = {lc => $lc, lang => $lc, "ingredients_text_$lc" => $ingredients_text};

	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	is($product_ref->{traces_tags}, $expected_traces, "may contain list in parentheses: traces ($lc)");
	is($product_ref->{allergens_tags}, [], "may contain list in parentheses: no allergens ($lc)");
	is($product_ref->{ingredients_n}, $expected_ingredients_n, "may contain list in parentheses: ingredients ($lc)")
		or diag Dumper $product_ref->{ingredients};
}

# Norwegian "inneholder" (contains) in parentheses is an allergen, not an ingredient
my $nb_contains_ref = {lc => "nb", lang => "nb", ingredients_text_nb => "aroma (inneholder melk), salt."};
compute_languages($nb_contains_ref);
extract_ingredients_from_text($nb_contains_ref);
detect_allergens_from_text($nb_contains_ref);
is($nb_contains_ref->{allergens_tags}, ["en:milk"], "nb inneholder: allergen");
is($nb_contains_ref->{unknown_ingredients_n}, 0, "nb inneholder: no unknown ingredient");

# Indonesian "mengandung" (contains) is an allergen mention, and "contains allergens, see the ingredients in bold" is not an ingredient
my $id_contains_ref = {
	lc => "id",
	lang => "id",
	ingredients_text_id =>
		"cokelat hitam (mengandung susu), gula. Mengandung alergen, lihat daftar bahan yang dicetak tebal."
};
compute_languages($id_contains_ref);
extract_ingredients_from_text($id_contains_ref);
detect_allergens_from_text($id_contains_ref);
is($id_contains_ref->{allergens_tags}, ["en:milk"], "id mengandung: allergen");
is($id_contains_ref->{unknown_ingredients_n}, 0, "id mengandung: no unknown ingredient")
	or diag Dumper $id_contains_ref->{ingredients};

# [ingredients text, expected allergens, expected traces]
my @id_contains_tests = (
	["cokelat hitam (mengandung alergen susu), gula.", ["en:milk"], []],
	["gula, cokelat hitam. Tidak mengandung gluten.", [], []],
	["gula, cokelat hitam. Mungkin mengandung serealia yang mengandung gluten dan susu.", [], ["en:gluten", "en:milk"]],
);
foreach my $test_ref (@id_contains_tests) {
	my ($ingredients_text, $expected_allergens, $expected_traces) = @{$test_ref};
	my $product_ref = {lc => "id", lang => "id", ingredients_text_id => $ingredients_text};
	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);
	is($product_ref->{allergens_tags}, $expected_allergens, "id contains: allergens - $ingredients_text")
		or diag Dumper $product_ref->{ingredients};
	is($product_ref->{traces_tags}, $expected_traces, "id contains: traces - $ingredients_text");
}

# French "contiennent" (plural of "contient", contains) is an allergen mention, not an ingredient
# [ingredients text, expected allergens]
my @fr_contiennent_tests = (
	# Heinz organic tomato ketchup (8715700407760)
	[
		"Tomates* (180 g pour 100 g de ketchup), sucre*, vinaigre d'alcool*, sel, épices* (contiennent du _céleri_), poudre d'oignon*, poudre d'ail*. *Issus de l'agriculture biologique.",
		["en:celery"]
	],
	["sel, épices (contiennent du céleri), poivre.", ["en:celery"]],
	["sel, aromates (contiennent de la moutarde), poivre.", ["en:mustard"]],
	["sel, biscuits (contiennent des noisettes), poivre.", ["en:nuts"]],
	["sel, sauce (contiennent de l'oeuf), poivre.", ["en:eggs"]],
	["Sel, épices. Contiennent du céleri et de la moutarde.", ["en:celery", "en:mustard"]],
);

foreach my $test_ref (@fr_contiennent_tests) {
	my ($ingredients_text, $expected_allergens) = @{$test_ref};
	my $product_ref = {lc => "fr", lang => "fr", ingredients_text_fr => $ingredients_text};
	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);
	is($product_ref->{allergens_tags}, $expected_allergens, "fr contiennent: allergens - $ingredients_text")
		or diag Dumper $product_ref->{ingredients};
	is($product_ref->{unknown_ingredients_n}, 0, "fr contiennent: no unknown ingredient - $ingredients_text")
		or diag Dumper $product_ref->{ingredients};
}

# Without a "may contain" phrase in the language, an allergen is not a trace
my $ga_ref = {lc => "ga", lang => "ga", ingredients_text_ga => "plúr, uibheacha."};
compute_languages($ga_ref);
extract_ingredients_from_text($ga_ref);
detect_allergens_from_text($ga_ref);
is($ga_ref->{allergens_tags}, ["en:eggs"], "ga: allergen");
is($ga_ref->{traces_tags}, [], "ga: no trace");

# Items of a "may contain" sentence that stay in the ingredients list are not contained allergens
my @traces_left_in_ingredients_tests = (
	"Cukr. Může obsahovat stopy arašídů, ostatních skořápkových plodů, vajec, sezamu a celeru.",
	"Koření. Může obsahovat: mléko (včetně laktózy), hořčici.",
);

foreach my $ingredients_text (@traces_left_in_ingredients_tests) {
	my $product_ref = {lc => "cs", lang => "cs", ingredients_text_cs => $ingredients_text};

	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	is($product_ref->{allergens_tags}, [], "no allergen is contained in: $ingredients_text");
}

# The underscore markup is the allergen bolding markup: it must survive the
# ingredients text cleaning (which rewrites the stored ingredients text),
# still mark the allergen, and not leak into the parsed ingredient names.
my @underscore_markup_survives_cleaning_tests = (
	['fr-allergen-markup-kept', "fr", "farine de _blé_, sucre, _lait_ écrémé"],
	['fr-allergen-markup-unknown-allergen', "fr", "graines de _plantex_"],
);

foreach my $test_ref (@underscore_markup_survives_cleaning_tests) {
	my ($testid, $lc, $ingredients_text) = @{$test_ref};
	my $product_ref = {lc => $lc, lang => $lc, "ingredients_text_$lc" => $ingredients_text};

	compute_languages($product_ref);
	clean_ingredients_text($product_ref);
	extract_ingredients_from_text($product_ref);
	extract_additives_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	is($product_ref->{"ingredients_text_$lc"},
		$ingredients_text, "underscore markup is kept in the stored ingredients text");

	normalize_product_for_test_comparison($product_ref);
	compare_to_expected_results($product_ref, "$expected_result_dir/$testid.json", $update_expected_results);
}

# Additional tests for canonicalize_allergens_taxonomy_tag
my %bg_allergen_forms = (
	"пшенично нишесте" => "en:gluten",
	"зърнени култури съдържащи глутен" => "en:gluten",
	"съдържащи глутен зърнени култури" => "en:gluten",
	"яйчен меланж" => "en:eggs",
	"яйчни продукти" => "en:eggs",
	"яйчен протеин" => "en:eggs",
	"соев лецитин" => "en:soybeans",
	"соеви продукти" => "en:soybeans",
	"мляко на прах" => "en:milk",
	"сухо мляко" => "en:milk",
	"суроватка на прах" => "en:milk",
	"млечни протеини" => "en:milk",
	"орехови ядки" => "en:nuts",
	"сусамено семе" => "en:sesame-seeds",
	"сусам" => "en:sesame-seeds",
	"фъстъчени ядки" => "en:peanuts",
	"горчица" => "en:mustard",
	"зърнени храни съдържащи глутен" => "en:gluten",
);
foreach my $form (sort keys %bg_allergen_forms) {
	is(
		canonicalize_allergens_taxonomy_tag("bg", $form),
		$bg_allergen_forms{$form},
		"Testing canonicalize_allergens_taxonomy_tag for $form (bg)"
	);
}

is(canonicalize_allergens_taxonomy_tag("en", "egg"),
	"en:eggs", "Testing canonicalize_allergens_taxonomy_tag for egg (en)");
is(canonicalize_allergens_taxonomy_tag("fr", "fromage"),
	"en:milk", "Testing canonicalize_allergens_taxonomy_tag for fromage (fr)");
is(canonicalize_allergens_taxonomy_tag("en", "tuna"),
	"en:fish", "Testing canonicalize_allergens_taxonomy_tag for tuna (en)");
is(canonicalize_allergens_taxonomy_tag("de", "Glutenhaltiges Getreide: Weizen (wie Dinkel und Khorasan-Weizen)"),
	"en:gluten", "German legal allergen phrase maps despite its clarification");
is(canonicalize_allergens_taxonomy_tag("de", "Milch (einschließlich Laktose)"),
	"en:milk", "German milk phrase maps despite its clarification");
is(canonicalize_allergens_taxonomy_tag("cs", "Bio p\x{161}eni\x{10D}n\x{E1} mouka hladk\x{E1}"),
	"en:gluten", "Czech wheat flour wording maps through the ingredient taxonomy");
is(canonicalize_allergens_taxonomy_tag("de", "Milchschokoladenpulver"),
	"de:Milchschokoladenpulver", "A longer unknown word is not matched by an allergen prefix");
is(canonicalize_allergens_taxonomy_tag("en", "no wheat"),
	"en:no wheat", "An absence statement is not interpreted as an allergen");
is(
	canonicalize_allergens_taxonomy_tag("en", "cocoa butter"),
	"en:cocoa butter",
	"Known ingredient without allergens is not matched by subphrase (cocoa butter)"
);
is(
	canonicalize_allergens_taxonomy_tag("en", "coconut milk"),
	"en:coconut milk",
	"Known ingredient without allergens is not matched by subphrase (coconut milk)"
);
is(
	canonicalize_allergens_taxonomy_tag("it", "senza glutine"),
	"it:senza glutine",
	"Short absence note is not mapped to an allergen (senza glutine)"
);

my $allergen_product = {};
set_field_input_tags_for_source($allergen_product, "de", "allergens", "user",
	"Glutenhaltiges Getreide: Weizen (wie Dinkel und Khorasan-Weizen), Milch (einschließlich Laktose)");
is(
	[sort @{$allergen_product->{allergens_tags}}],
	["en:gluten", "en:milk"],
	"clarified allergen phrases are stored as canonical tags"
);

# Get an allergens id from the ingredients taxonomy, using the allergens:en: property
is(canonicalize_allergens_taxonomy_tag("en", "monkfish"),
	"en:fish", "Testing canonicalize_allergens_taxonomy_tag for monkfish (en)");
is(canonicalize_allergens_taxonomy_tag("en", "en:monkfish"),
	"en:fish", "Testing canonicalize_allergens_taxonomy_tag for en:monkfish (en)");
is(canonicalize_allergens_taxonomy_tag("es", "en:monkfish"),
	"en:fish", "Testing canonicalize_allergens_taxonomy_tag for en:monkfish (es)");

# Ingredients that are not in the allergens taxonomy
is(canonicalize_allergens_taxonomy_tag("en", "pineapple"),
	"en:pineapple", "Testing canonicalize_allergens_taxonomy_tag for pineapple (en)");

# Ingredients that are not in the ingredients taxonomy
is(
	canonicalize_allergens_taxonomy_tag("en", "some very strange ingredient"),
	"en:some very strange ingredient",
	"Testing canonicalize_allergens_taxonomy_tag for strange ingredient (en)"
);

# Long unstructured input does not cause excessive lookups
my $long_unstructured_input = join(" ", ("word") x 400);
is(canonicalize_allergens_taxonomy_tag("en", $long_unstructured_input),
	"en:$long_unstructured_input", "Long text without allergens is handled quickly without hang");

# A "may contain" statement ends at sentence boundaries so a following "contains" statement
# records allergens rather than traces (#15974), while keeping nested clauses, colons, and
# decimal percentages inside the traces sentence.
my @traces_boundary_tests = (
	["en", "Water, salt. May contain nuts. Contains milk.", ["en:milk"], ["en:nuts"]],
	["fr", "Eau, sel. Peut contenir des noix. Contient du lait.", ["en:milk"], ["en:nuts"]],
	["de", "Wasser, Salz. Kann Nüsse enthalten. Enthält Milch.", ["en:milk"], ["en:nuts"]],
	["es", "Agua, sal. Puede contener nuez. Contiene leche.", ["en:milk"], ["en:nuts"]],
	["en", "Water, salt. May contain nuts; contains milk.", ["en:milk"], ["en:nuts"]],
	["en", "Water, salt. May contain nuts.\nContains milk.", ["en:milk"], ["en:nuts"]],
	["en", "Water, salt. May contain nuts\nContains milk.", ["en:milk"], ["en:nuts"]],
	["en", "May contain traces of nuts,\nmilk and soy.", [], ["en:milk", "en:nuts", "en:soybeans"]],
	["en", "Water, salt. May contain nuts, E322. Contains milk.", ["en:milk"], ["en:nuts"]],
	["fr", "Peut contenir : lait ; noix ; soja", [], ["en:milk", "en:nuts", "en:soybeans"]],
	["en", "Water, salt. May contain _nuts_. Contains _milk_.", ["en:milk"], ["en:nuts"]],
	["en", "Water, salt. May contain NUTS. Contains MILK.", ["en:milk"], ["en:nuts"]],
	["en", "Water, salt. May contain: peanuts, nuts. Contains milk.", ["en:milk"], ["en:nuts", "en:peanuts"]],
	["en", "Water, salt. May contain _peanuts_ (0.5%) and _nuts_.", [], ["en:nuts", "en:peanuts"]],
	["en", "Water, salt. May contain cereals containing gluten and milk.", [], ["en:gluten", "en:milk"]],
);

foreach my $case (@traces_boundary_tests) {
	my ($lc, $text, $expected_allergens, $expected_traces) = @{$case};
	my $product_ref = {lc => $lc, lang => $lc, "ingredients_text_$lc" => $text};

	compute_languages($product_ref);
	extract_ingredients_from_text($product_ref);
	detect_allergens_from_text($product_ref);

	my $label = $text;
	$label =~ s/\n/\\n/g;
	is([sort @{$product_ref->{allergens_tags}}], $expected_allergens, "traces boundary allergens ($lc): $label");
	is([sort @{$product_ref->{traces_tags}}], $expected_traces, "traces boundary traces ($lc): $label");
}

done_testing();
