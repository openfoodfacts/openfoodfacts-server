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
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

=encoding UTF-8

=head1 NAME

ProductOpener::Ingredients - process and analyze ingredients lists

=head1 SYNOPSIS

C<ProductOpener::IngredientsStrings> contains some strings and regular expressions used in C<ProductOpener::Ingredients>.

=head1 DESCRIPTION

[..]

=cut

package ProductOpener::IngredientsStrings;

use ProductOpener::PerlStandards;
use Exporter qw< import >;
use ProductOpener::Tags qw/generate_regexps_matching_taxonomy_entries/;

BEGIN {
	use vars qw(@ISA @EXPORT_OK %EXPORT_TAGS);
	@EXPORT_OK = qw(

		$middle_dot
		$commas
		$dashes
		$stops
		$cbrackets
		$obrackets
		$separators_except_comma
		$separators
		@symbols
		$symbols_regexp

		%may_contain_regexps
		%may_contain_suffix_regexps
		%contains_regexps
		%contains_suffix_regexps
		%contains_or_may_contain_regexps
		%contains_or_may_contain_suffix_regexps

		%abbreviations
		%of
		%from
		%and
		%and_of
		%and_or
		%the
		%per
		$one_hundred_grams_or_ml
		%of_finished_product
		%non_ingredient_statements

		%prepared_with
		%prepared_with_end
		%min_regexp
		%max_regexp
		%ignore_strings_after_percent
		%fat_content_strings
		%including
		%variable_proportions
		%numbers_in_words_regexp

		&convert_text_value_to_number

		%percent_or_quantity_regexps
		%percent_or_quantity_with_symbols_regexps
		%quantity_with_unit_regexps

		&init_percent_or_quantity_regexps
		&protect_compound_unit_slashes
		&isolate_compound_unit_quantities
		&unit_only_string
		&init_sizes_regexps

		%sizes_regexps
		%sizes_stopwords_regexps

	);    # symbols to export on request
	%EXPORT_TAGS = (all => [@EXPORT_OK]);
}

use vars @EXPORT_OK;

use ProductOpener::Tags qw/generate_regexps_matching_taxonomy_entries generate_regexps_matching_taxonomy_stopwords/;

# MIDDLE DOT with common substitutes (BULLET variants, BULLET OPERATOR and DOT OPERATOR (multiplication))
# U+00B7 "·" (Middle Dot). Is a common character in Catalan. To avoid to break ingredients,
#  spaces are added before and after the symbol hereafter.
# U+2022 "•" (Bullet)
# U+2023 "‣" (Triangular Bullet )
# U+25E6 "◦" (White Bullet)
# U+2043 "⁃" (Hyphen Bullet)
# U+204C "⁌" (Black Leftwards Bullet)
# U+204D "⁍" (Black Rightwards Bullet)
# U+2219 "∙" (Bullet Operator )
# U+22C5 "⋅" (Dot Operator)
# U+30FB "・" (Katakana Middle Dot)
# U+25CF "●" (Black Circle). Commonly used as an ingredient separator on Japanese product labels.
$middle_dot
	= qr/(?: \N{U+00B7} |\N{U+2022}|\N{U+2023}|\N{U+25E6}|\N{U+2043}|\N{U+204C}|\N{U+204D}|\N{U+2219}|\N{U+22C5}|\N{U+30FB}|\N{U+25CF})/i;

# Unicode category 'Punctuation, Dash', SWUNG DASH and MINUS SIGN
$dashes = qr/(?:\p{Pd}|\N{U+2053}|\N{U+2212})/i;

# ',' and synonyms - COMMA, SMALL COMMA, FULLWIDTH COMMA, IDEOGRAPHIC COMMA, SMALL IDEOGRAPHIC COMMA, HALFWIDTH IDEOGRAPHIC COMMA, ARABIC COMMA
$commas = qr/(?:\N{U+002C}|\N{U+FE50}|\N{U+FF0C}|\N{U+3001}|\N{U+FE51}|\N{U+FF64}|\N{U+060C})/i;

# '.' and synonyms - FULL STOP, SMALL FULL STOP, FULLWIDTH FULL STOP, IDEOGRAPHIC FULL STOP, HALFWIDTH IDEOGRAPHIC FULL STOP
$stops = qr/(?:\N{U+002E}|\N{U+FE52}|\N{U+FF0E}|\N{U+3002}|\N{U+FE61})/i;

# '(' and other opening brackets ('Punctuation, Open' without QUOTEs)
# U+201A "‚" (Single Low-9 Quotation Mark)
# U+201E "„" (Double Low-9 Quotation Mark)
# U+276E "❮" (Heavy Left-Pointing Angle Quotation Mark Ornament)
# U+2E42 "⹂" (Double Low-Reversed-9 Quotation Mark)
# U+301D "〝" (Reversed Double Prime Quotation Mark)
# U+FF08 "（" (Fullwidth Left Parenthesis) used in some countries (Japan)
$obrackets = qr/(?![\N{U+201A}|\N{U+201E}|\N{U+276E}|\N{U+2E42}|\N{U+301D}|\N{U+FF08}])[\p{Ps}]/i;

# ')' and other closing brackets ('Punctuation, Close' without QUOTEs)
# U+276F "❯" (Heavy Right-Pointing Angle Quotation Mark Ornament )
# U+301E "⹂" (Double Low-Reversed-9 Quotation Mark)
# U+301F "〟" (Low Double Prime Quotation Mark)
# U+FF09 "）" (Fullwidth Right Parenthesis) used in some countries (Japan)
$cbrackets = qr/(?![\N{U+276F}|\N{U+301E}|\N{U+301F}|\N{U+FF09}])[\p{Pe}]/i;

# U+FF0F "／" (Fullwidth Solidus) used in some countries (Japan)
$separators_except_comma = qr/(;|:|$middle_dot|\[|\{|\(|\N{U+FF08}|( $dashes ))|(\/|\N{U+FF0F})/i
	;    # separators include the dot . followed by a space, but we don't want to separate 1.4 etc.

# Do not split numbered names such as "FD&C Yellow No. 5", "CI Nr. 3", "CI n. 4".
$separators = qr/((?!(?<=\b(?:no|nr|n))$stops\s*\d)$stops\s|$commas|$separators_except_comma)/i;

# Symbols to indicate labels like organic, fairtrade etc.
@symbols = ('\*\*\*', '\*\*', '\*', '°°°', '°°', '°', '\(1\)', '\(2\)', '¹', '²');
$symbols_regexp = join('|', @symbols);

# do not add sub ( ) in the regexps below as it would change which parts gets matched in $1, $2 etc. in other regexps that use those regexps
# put the longest strings first, so that we can match "possible traces" before "traces"
%may_contain_regexps = (

	en =>
		"made in a facility that processes foods containing|made in a facility that handles|Produced in a factory handling|it may contain traces of|may contain traces of|may also contain|also may contain|possible traces|may be present|may contain|traces",
	ar =>
		'قد [يت]حتو[يى] على [آأا]ثار ضئيلة من|قد [يت]حتو[يى] على كميات ضئيلة من|يمكن [أا]ن [يت]حتو[يى] هذا المنتو?ج على [آأا]ثار من|يمكن [أا]ن [يت]حتو[يى] هذا المنتو?ج على [آأا]ثار|قد [يت]حتو[يى] هذا المنتو?ج على [آأا]ثار|يمكن [أا]ن [يت]حتو[يى] على [آأا]ثار من|يمكن [أا]ن [يت]حتو[يى] على [آأا]ثار|قد [يت]حتو[يى] على [آأا]ثار من|قد [يت]حتو[يى] على [آأا]ثار|إمكانية وجود [آأا]ثار|يمكن [أا]ن [يت]حتو[يى] على|قد [يت]حتو[يى] على',
	bg =>
		"продуктът може да съдържа следи от|може да съдържа следи от|mоже да съдържа следи от|може да има следи от|може да има следи|може да съдържа",
	bs => "može da sadrži",
	ca => "pot contenir",
	cs => "může obsahovat stopy|může obsahovat|muže obsahovat stopy|muže obsahovat|muze obsahovat stopy|muze obsahovat",
	da =>
		"produktet kan indeholde|kan også indeholde bestanddele fra|kan indeholde spor af|kan indeholde spor|eventuelle spor|kan indeholde|mulige spor",
	de => "Kann enthalten|Kann Spuren|Spuren|Kann Anteile|Anteile|Kann auch|Kann|Enthält möglicherweise",
	el => "Μπορεί να περιέχει ίχνη από|Μπορεί να περιέχει|Μπορει να περιεχει",
	es => "puede contener huellas de|puede contener trazas de|puede contener|trazas|traza",
	et => "võib sisaldada vähesel määral|võib sisaldada|võib sisalda|osakesi",
	fi =>
		"saattaa sisältää pienehköjä määriä muita|saattaa sisältää pieniä määriä muita|saattaa sisältää pienehköjä määriä|saattaa sisältää myös pieniä määriä|saattaa sisältää pieniä määriä|voi sisältää vähäisiä määriä|saattaa sisältää hivenen|saattaa sisältää pieniä|saattaa sisältää jäämiä|sisältää pienen määrän|jossa käsitellään myös|saattaa sisältää myös|joka käsittelee myös|jossa käsitellään|saattaa sisältää",
	fr =>
		"peut contenir des traces de toutes les autres|transformé dans une usine manipulant|traces d'allergènes potentielles de|peut contenir des traces d'autres|traces d'allergènes potentielles|il peut contenir des traces de|il peut contenir des traces|peut contenir des traces de|traces éventuelles d'autres|traces eventuelles d'autres|peut contenir des traces|peut également contenir|traces potentielles de|traces éventuelles de|traces eventuelles de|présence possible de|trace potentielle de|traces possibles de|trace éventuelle de|trace eventuelle de|traces potentielles|traces éventuelles|traces eventuelles|qui manipule aussi|trace possible de|présence possible|trace potentielle|qui utilise également|utilisant également|qui utilise aussi|utilisant aussi|traces possibles|trace éventuelle|trace eventuelle|traces d'autres|trace possible|peut contenir|qui manipule|manipulisant|qui utilise|utilisant|traces|trace",
	hr =>
		"mogući ostaci|mogući sadržaj|mogući tragovi|može sadržavati|može sadržavati alergene u tragovima|može sadržavati tragove|može sadržavati u tragovima|može sadržati|može sadržati tragove|proizvod može sadržavati|proizvod može sadržavati tragove",
	hu => "nyomokban|tartalmazhat",
	id =>
		"diproduksi menggunakan peralatan yang juga memproses|mungkin mengandung alergen|dapat mengandung alergen|mungkin mengandung|dapat mengandung|bisa mengandung",
	is => "getur innihaldið leifar|gæti innihaldið snefil|getur innihaldið",
	it =>
		"Pu[òo] contenere tracce di|pu[òo] contenere|che utilizza anche|possibili tracce|eventuali tracce|possibile traccia|eventuale traccia|tracce|traccia",
	lt => "sudėtyje gali būti|Taip pat, gali būti|gali turėti|gali būti",
	lv =>
		"alergēni|iespējama šādu alergēnu klātbūtne|nevar izslēgt alergēnu|kupātdesiņa var|pārpalikumi|produkts var|dalinas|sastāva var but|var saturé|var ?satur[eēéë]t",
	mk => "Производот може да содржи|може да содржи",
	nl =>
		"Dit product kan sporen van|bevat mogelijk sporen van|Kan sporen bevatten van|Kan sporen van|bevat mogelijk|sporen van|Geproduceerd in ruimtes waar|Kan ook",
	nb =>
		"kan inneholde spor av|kan forekomme spor av|kan inneholde spor|kan forekomme spor|kan inneholde|kan forekomme",
	pl =>
		"może zawierać śladowe ilości|produkt może zawierać|może zawierać alergeny|może zawierać ślady|może zawierać|możliwa obecność|w produkcie możliwa obecność|wyprodukowano w zakładzie przetwarzającym|w zakładzie przetwarzane są również|w związku z używaniem w zakładzie",
	pt => "pode conter vestígios de|pode conter",
	ro => "poate con[țţt]ine urme de|poate con[țţt]ine|poate con[țţt]in|produsul poate conţine urme de",
	ru =>
		"может содержать незначительное количество|может содержать остаточные следы|может содержать следовые количества|может содержать следы|может содержать|возможно наличие незначительного количества|возможно наличие незначительных количеств|возможно наличие следовых количеств|возможно наличие следов|возможно наличие|возможно незначительное содержание|возможно незначительное количество|возможно незначительное наличие|возможно незначительное присутствие|возможно присутствие незначительного количества|возможно присутствие следов|возможно содержание|могут содержаться незначительные следы|могут содержаться следы|возможность содержания в наших продуктах следов следующих аллергенов|на предприятии|при производстве не использовались",
	sk => "výrobok môže obsahovat|môže obsahovať stopy|môže obsahovať",
	sl => "lahko vsebuje sledi|lahko vsebuje sledove|lahko vsebujejo|lahko vsebuje",
	sr =>
		"može da sadrži tragove|može da sadrži u tragovima|može sadržati u tragovima|može sadržati tragove|može sadrzati tragove|moguće je prisustvo|moguce je prisustvo|može da sadrži|može sadržati|može sadržavati",
	sv =>
		"denna produkt kan innet?h[åa]lla sp[åa]r av|kan innehålla små mängder|kan innehålla spår av|innehåller spår av|kan innehålla spår|kan innehålla",
	tr => "eser miktarda|[iİ]z miktarda",
);

# Languages where the "may contain" statement comes after the allergens
# e.g. Hungarian: "Földimogyorót, szóját és tejet tartalmazhat."
# (for the languages in %may_contain_regexps, it comes before: "May contain peanuts")
%may_contain_suffix_regexps = (hu => "tartalmazhat", tr => "[iİ]çerebilir",);

%contains_regexps = (

	en => "contains",
	# only at the start of a statement, not in "قد يحتوي على" (may contain) or "حبوب تحتوي على" (cereals containing)
	ar =>
		'(?<![^,،.;:؛()\/ -])(?<![^,،.;:؛()\/ -] )(?:هذا المنتو?ج [يت]حتو[يى] على|[يت]حتو[يى] هذا المنتو?ج على|[يت]حتو[يى] المنتو?ج على|[يت]حتو[يى] على)',
	bg => "съдържа",
	ca => "conté",
	cs => "obsahují",
	da => "indeholder",
	de => "enthält(?! möglicherweise)",
	es => "contiene",
	et => "sisaldab",
	fr => "contiennent|contient",
	hr => "sadrže",
	# not after "mungkin" / "dapat" / "bisa" (may contain) or "tidak" (does not contain)
	id =>
		"mengandung(?<!\\b[Mm]ungkin [Mm]engandung)(?<!\\b[Dd]apat [Mm]engandung)(?<!\\b[Bb]isa [Mm]engandung)(?<!\\b[Tt]idak [Mm]engandung)(?: bahan)?(?: alergen)?",
	it => "contengono",
	lt => "yra",
	nb => "inneholder",
	nl => "bevat",
	pl => "zawiera|zawierają",
	ro => "con[țţt]ine|con[țţt]in",
	sv => "innehåller",
);

%contains_or_may_contain_regexps = (
	allergens => \%contains_regexps,
	traces => \%may_contain_regexps,
);

# Languages where the "contains" statement comes after the allergens
# e.g. Turkish: "Buğday unu (gluten içerir)"
%contains_suffix_regexps = (tr => "[iİ]çer[iİ]r",);

%contains_or_may_contain_suffix_regexps = (
	allergens => \%contains_suffix_regexps,
	traces => \%may_contain_suffix_regexps,
);

# Abbreviations that contain dots.
# The dots interfere with the parsing: replace them with the full name.

%abbreviations = (

	all => [
		["B. actiregularis", "bifidus actiregularis"],    # Danone trademark
		["B. lactis", "bifidobacterium lactis"],
		["L. acidophilus", "lactobacillus acidophilus"],
		["L. bulgaricus", "lactobacillus bulgaricus"],
		["L. delbrueckii subsp. bulgaricus", "lactobacillus bulgaricus"],
		["Lactobacillus delbrueckii subsp. bulgaricus", "lactobacillus bulgaricus"],
		["L. casei", "lactobacillus casei"],
		["L. lactis", "lactobacillus lactis"],
		["L. delbrueckii subsp. lactis", "lactobacillus lactis"],
		["Lactobacillus delbrueckii subsp. lactis", "lactobacillus lactis"],
		["L. plantarum", "lactobacillus plantarum"],
		["L. reuteri", "lactobacillus reuteri"],
		["L. rhamnosus", "lactobacillus rhamnosus"],
		["S. thermophilus", "streptococcus thermophilus"],
		["Str. thermophilus", "streptococcus thermophilus"],
	],

	en => [
		["w/o", "without"],
		["w/", "with "],    # note trailing space
		["vit.", "vitamin"],
		["i.a.", "inter alia"],

	],

	ca => [["vit.", "vitamina"], ["m.g.", "matèria grassa"]],

	da => [
		["bl. a.", "blandt andet"],
		["inkl.", "inklusive"],
		["mod.", "modificeret"],
		["past.", "pasteuriserede"],
		["pr.", "per"],
	],

	de => [
		["inkl.", "inklusive"],
		["vit.", "vitamin"],
		# geschützte Ursprungsbezeichnung / geschützte geografische Angabe (labels)
		["g. g. A.", "ggA"],
		["g. U.", "gU"],
		# minimum / maximum before a percent: "Kakao mind. 30 %"
		# (". " is an ingredients separator, so dotted abbreviations are expanded)
		["mind.", "mindestens"],
		["min.", "mindestens"],
		["max.", "maximal"],
		# fat in dry matter: "Speisequark 40 % Fett i. Tr."
		# (no final dot: the dot stays, it can end the ingredient: "Käse 45 % Fett i. Tr. Zutaten: ...")
		["i. Tr", "in der Trockenmasse"],
	],

	es => [
		["vit.", "vitamina"],
		["m.g.", "materia grasa"],
		# fat in dry matter: "queso (45% m.g. s/e.s.)"
		["s/e.s", "sobre extracto seco"],
		["e.s", "extracto seco"],
	],

	fi => [["mikro.", "mikrobiologinen"], ["mm.", "muun muassa"], ["sis.", "sisältää"], ["n.", "noin"],],

	fr => [
		["vit.", "Vitamine"],
		["Mat. Gr.", "Matières Grasses"],
		# fat content: "lait (3,6% M.G.)", fat in dry matter: "fromage à 45% MG sur E.S."
		["M.G", "matières grasses"],
		["E.S", "extrait sec"],
		# Spoons in cooking recipes
		["c. à s.", "cuillère à soupe"],
		["c.à.s.", "cuillère à soupe"],
		["c.s.", "cuillère à soupe"],
		["càs", "cuillère à soupe"],
		["c. à soupe", "cuillère à soupe"],
		["c. soupe", "cuillère à soupe"],
		["c. à table", "cuillère à soupe"],
		["c. à c.", "cuillère à café"],
		["c.à.c.", "cuillère à café"],
		["c.c.", "cuillère à café"],
		["càc", "cuillère à café"],
		["c. à café", "cuillère à café"],
		["c. café", "cuillère à café"],
		["c. à thé", "cuillère à café"],
		["c. thé", "cuillère à café"],
		["c. à dessert", "cuillère à dessert"],
		["cuil.", "cuillère"],
		["cuill.", "cuillère"],
	],

	hr => [
		["temp.", "temperaturi"],
		["konc.", "koncentrirani"],
		["m.m.", "mliječne masti"],
		["regul. kisel.", "regulator kiselosti"],
		["reg. kis.", "regulator kiselosti"],
		["sv.", "svinjsko"],
		["zgrud.", "zgrudnjavanja"],
	],

	hu => [
		# minimum / maximum before a percent: "kakaó min. 50%"
		["min.", "minimum"],
		["max.", "maximum"],
	],

	it => [
		# fat in dry matter: "formaggio 45% di grassi s.s."
		["s.s", "sostanza secca"],
		# minimum / maximum before a percent: "pomodoro min. 60%"
		["min.", "minimo"],
		["max.", "massimo"],
	],

	nb => [
		["bl. a.", "blant annet"],
		["inkl.", "inklusive"],
		["papr.", "paprika"],
		["fullherdet kokos - og rapsolje", "fullherdet kokosolje og fullherdet rapsolje"],
		["kons.middel", "konserveringsmiddel"],
		["surhetsreg.midde", "surhetsregulerende middel"],
		["mod.", "modifisert"],
		["fort.middel", "fortykningsmiddel"],
		["veg.", "vegetabilsk"],
		["pr.", "per"],
	],

	nl => [
		# fat in dry matter: "Goudse kaas 48% vet i.d.s."
		["i.d.s", "in de droge stof"],
		# minimum / maximum before a percent: "zout max. 1%"
		["min.", "minimaal"],
		["max.", "maximaal"],
	],

	pt => [
		# fat content: "natas m.g. 35%" (the final dot is part of the abbreviation, the percent follows)
		["m.g.", "matéria gorda"],
		# minimum / maximum before a percent: "avelãs mín. 10%"
		["mín.", "mínimo"],
		["min.", "mínimo"],
		["máx.", "máximo"],
		["max.", "máximo"],
	],

	ro => [
		# minimum / maximum before a percent: "cacao min. 50%"
		["min.", "minim"],
		["max.", "maxim"],
	],

	ru => [
		["в/с", "высшего сорта"],    # or "высший сорт". = top grade, superfine. applied to flour.
		["х/п", "хлебопекарная"],    # bakery/baking, also for flour.
									 # fat content: "Творог м. д. ж. 9%"
		["м.д.ж.", "массовая доля жира"],
	],

	sr => [
		# minimum / maximum before a percent: "so max. 1.5%"
		["min.", "minimum"],
		["max.", "maksimum"],
	],

	sv => [
		["bl. a.", "bland annat"],
		["förtjockn.medel", "förtjockningsmedel"],
		["inkl.", "inklusive"],
		["kons.medel", "konserveringsmedel"],
		["max.", "maximum"],
		["mikrob.", "mikrobiellt"],
		["min.", "minimum"],
		["mod.", "modifierad"],
		["past.", "pastöriserad"],
		["stabil.", "stabiliseringsämne"],
		["surhetsreg.", "surhetsreglerande"],
		["veg.", "vegetabilisk"],
		["veg", "vegetabilisk"],
		["ca.", "cirka"],
	],
);

%of = (
	en => " of ",
	ca => " de ",
	da => " af ",
	de => " von ",
	es => " de ",
	fr => " de la | de | du | des | d'| de l'",
	is => " af ",
	it => " di | d'",
	nb => " av ",
	nl => " van ",
	nn => " av ",
	no => " av ",
	sv => " av ",
);

%from = (
	en => " from ",
	da => " fra ",
	de => " aus ",
	es => " de ",
	fr => " de la | de | du | des | d'| de l'",
	hr => " iz ",
	it => " dal | della | dalla | dagli | dall'",
	nb => " fra ",
	nl => " uit ",
	nn => " frå ",
	no => " fra | frå ",
	pl => " z | ze ",
	sv => " från ",
);

%and = (
	en => " and ",
	ar => " و ",
	bg => " и ",
	br => " ha | hag ",
	ca => " i ",
	cs => " a ",
	da => " og ",
	de => " und ",
	el => " και ",
	es => " y ",    # Spanish "e" before "i" and "hi" is handled by preparse_text()
	et => " ja ",
	fi => " ja ",
	fr => " et ",
	gl => " e ",
	hr => " i ",
	hu => " és ",
	id => " dan ",
	is => " og ",
	it => " e ",
	lt => " ir ",
	lv => " un ",
	mg => " sy ",
	ms => " dan ",
	nb => " og ",
	nl => " en ",
	nn => " og ",
	no => " og ",
	oc => " e ",
	pl => " i ",
	pt => " e ",
	ro => " și | şi ",
	ru => " и ",
	sk => " a ",
	sl => " in ",
	sq => " dhe ",
	sr => " i ",
	sv => " och ",
	tl => " at ",
	tr => " ve ",
	uk => " i ",
	uz => " va ",
	vi => " và ",
	yo => " ati ",
);

%and_of = (
	en => " and of ",
	ca => " i de ",
	da => " og af ",
	de => " und von ",
	es => " y de ",
	fr => " et de la | et de l'| et du | et des | et d'| et de ",
	is => " og af ",
	it => " e di | e d'",
	nb => " og av ",
	nn => " og av ",
	no => " og av ",
	sv => " och av ",
);

%and_or = (
	en => " and | or | and/or | and / or ",
	bg => " и | или | и/или | и / или ",
	da => " og | eller | og/eller | og / eller ",
	de => " und | oder | und/oder | und / oder ",
	es => " y | e | o | y/o | y / o ",
	fi => " ja | tai | ja/tai | ja / tai ",
	fr => " et | ou | et/ou | et / ou ",
	hr => " i | ili | i/ili | i / ili ",
	is => " og | eða | og/eða | og / eða ",
	it => " e | o | e/o | e / o",
	ja => "又は",    # or
	nb => " og | eller | og/eller | og / eller ",
	nl => " en/of | en / of ",
	nn => " og | eller | og/eller | og / eller ",
	no => " og | eller | og/eller | og / eller ",
	pl => " i | oraz | lub | albo ",
	ru => " и | или | и/или | и / или ",
	sv => " och | eller | och/eller | och / eller ",
);

%the = (
	en => " the ",
	es => " el | la | los | las ",
	da => " den | det | de ",
	fr => " le | la | les | l'",
	it => " il | lo | la | i | gli | le | l'",
	nb => " den | det | de ",
	nl => " de | het ",
	nn => " den | det | de ",
	no => " den | det | de ",
	sv => " den | det | de ",
);

# Strings to identify phrases like "75g per 100g of finished product"
%per = (
	en => " per | for ",
	da => " per ",
	es => " por | por cada ",
	fr => " pour | par ",
	hr => " na ",
	it => " per ",
	nb => " (?:per|pr.) ",
	nl => " per ",
	nn => " (?:per|pr.) ",
	no => " (?:per|pr.) ",
	sv => "((?: bär)|(?:\, varav tillsatt socker \\d+\\s*g))? per ",
);

$one_hundred_grams_or_ml = '100\s*(?:g|gr|ml)';

%of_finished_product = (
	en => " of (?:finished )?product",
	es => " de producto(?: terminado| final)?",
	fr => " (?:de|sur) produit(?: fini)?",
	hr => " (?:gotovog )?proizvoda",
	it => " di prodotto(?: finito)?",
	nl => " van het volledige product",
	sv => " sylt",
);

# Statements on the label that are not ingredients, removed from the ingredients list
# e.g. "Содержит сахара природного (естественного) происхождения." (contains naturally occurring sugars)
# groups need to be non-capturing: prefixed with (?:

%non_ingredient_statements
	= (ru =>
		'содерж(?:ит|ат|атся)\s+(?:только\s+)?сахара\s+(?:только\s+)?(?:природного|естественного)\s*(?:\(\s*(?:природного|естественного)\s*\)\s*)?происхождения',
	);

=head1 FUNCTIONS

=head2 init_percent_or_quantity_regexps($ingredients_lc) - initialize regular expressions needed for ingredients parsing

This function creates regular expressions that match quantities or percent of an ingredient,
including localized strings like "minimum"

=cut

# prepared with
# e.g. "prepared with 50g of fruits per 100g", "100 g of product are made from 130 g of pork"
%prepared_with = (
	en => "(?:made|prepared|produced) (?:with|from)",
	da => "fremstillet af",
	# "100 g Salami werden aus 128 g Schweinefleisch hergestellt", "100 g Salami, hergestellt aus 119 g Schweinefleisch"
	de => "(?:hergestellt|zubereitet) (?:aus|mit)|(?:werden|wurden|wird|sind|ist) (?:aus|mit)",
	es => "elabora con",
	fr => "(?:(?:é|e)labor(?:é|e)|fabriqu(?:é|e)|pr(?:é|e)par(?:é|e)|produit)(?:e)?(?:s)? (?:avec|(?:à|a) partir)",
	hr => "(?:proizvedeno od|sadrži)",
	# "100 g pancetta wordt bereid uit 125 g varkensvlees"
	nl => "bereid (?:met|uit)",
	sv => "är|med",
);

# end of a "prepared with" phrase, for languages that put the verb after the ingredients
# e.g. "100 g Salami werden aus 128 g Schweinefleisch hergestellt"
%prepared_with_end = (de => "hergestellt|zubereitet",);

%min_regexp = (
	en => "min|min\.|minimum",
	ca => "min|min\.|mín|mín\.|mínim|minim",
	cs => "min|min\.",
	da => "min\.|minimum|mindst",
	de => "min|min\.|mind\.|mindestens",
	es => "min|min\.|mín|mín\.|mínimo|minimo|minimum",
	fr => "min|min\.|mini|minimum",
	hr => "min|min\.|mini|minimum|najmanje",
	hu => "min|min\.|minimum|legalább",
	it => "min|min\.|minimo|minima",
	nb => "min\.|minimum",
	nl => "min|min\.|minimaal|ten minste",
	nn => "min\.|minimum",
	no => "min\.|minimum",
	pl => "min|min\.|minimum",
	ru => "не менее|минимум",
	pt => "min|min\.|mín|mín\.|mínimo|minimo|no mínimo",
	ro => "min|min\.|minim|minimum",
	sl => "min|min\.|minimum|najmanj",
	sr => "min|min\.|minimum|najmanje",
	sv => "minimum|minst",
);

%max_regexp = (
	en => "max|max\.|maximum",
	ca => "max|max\.|màxim",
	cs => "max|max\.",
	da => "maks\.|maksimum|højst",
	de => "max|max\.|maximal|höchstens",
	es => "max|max\.|máximo",
	fr => "max|max\.|maxi|maximum",
	hr => "max|max\.|maxi|maximum|maksimum|najviše",
	hu => "max|max\.|maximum|legfeljebb",
	it => "max|max\.|massimo|massima",
	nb => "maks\.|maksimum",
	nl => "max|max\.|maximaal",
	nn => "maks\.|maksimum",
	no => "maks\.|maksimum",
	pl => "max|max\.|maximum",
	pt => "max|max\.|máx|máx\.|máximo|maximo",
	ro => "max|max\.|maxim|maximum",
	sr => "max|max\.|maksimum|najviše",
	sv => "max|maximum|högst",
);

# Words that can be ignored after a percent
# e.g. 50% du poids total, 30% of the total weight
# groups need to be non-capturing: prefixed with (?:

%ignore_strings_after_percent = (
	en => "of (?:the )?(?:total weight|grain is wholegrain rye)",
	es => "(?:en el chocolate(?: con leche)?)",
	fi => "jauhojen määrästä",
	fr => "(?:dans le chocolat(?: (?:blanc|noir|au lait))?)|(?:du poids total|du poids)",
	it => "(?:sul|del|nel) prodotto finito",    # "farina di mais 7% sul prodotto finito"
);

=head2 %fat_content_strings

Words used to state the fat content of an ingredient, by language, used by
extract_fat_content_from_ingredient() in Ingredients.pm.

e.g. "lait à 3,5 % de matières grasses", "Vollmilch 3,5 % Fett", "cream (35% fat)",
"Speisequark 40 % Fett i. Tr.", "Творог массовая доля жира 9%"

Each language can have:

=over

=item fat - words for fat, that can follow the percent: "3,5 % Fett", "35% fat"

=item fat_content - words that say that the number is a fat content: "Fettgehalt", "vetgehalte"

They can be before or after the percent: "Fettgehalt 3,5 %", "3,5 % Fettgehalt"

=item with - words that link the ingredient and its fat content: "à", "with", "mit", "con"

=item of - words between the percent and the fat words: "de", "of", "di"

=item dry_matter - words that say that the fat content is in dry matter: "i. Tr.", "sur extrait sec"

=item dry_matter_plus - 1 if "48+" is a fat in dry matter content (Dutch and Danish cheeses)

=item min - words for a minimum, in addition to %min_regexp: "au moins 3,8 %"

=item max - words for a maximum, in addition to %max_regexp: "moins de 15 %"

=item reduced - words for "reduced", that make a fat content word part of the name of the ingredient

"kakaový prášek se sníženým obsahem tuku 10%" is 10% of fat reduced cocoa powder

=back

All values are regexps, groups need to be non-capturing.
Dotted abbreviations (e.g. "i. Tr.", "м. д. ж.") are expanded with %abbreviations
before the text is split, as ". " is an ingredients separator.

=cut

%fat_content_strings = (
	bg => {
		fat => "мазнини|масленост",
		fat_content => "масленост",
		with => "с",
		dry_matter => "в сухото вещество",
	},
	ca => {
		fat => "mat[eè]ria grassa|greix",
		with => "amb|a",
		of => "de",
		dry_matter => "sobre (?:l'?)?extracte sec",
	},
	cs => {
		fat => "tuku",
		fat_content => "obsah(?:em)? tuku|tuk(?= v sušině)",
		with => "s|se",
		reduced => "sn[ií]žen\\p{L}*",
		dry_matter => "v sušině",
	},
	da => {
		fat => "fedt|mælkefedt",
		fat_content => "fedtindhold",
		with => "med",
		dry_matter => "i tørstof(?:fet)?",
		dry_matter_plus => 1,
	},
	de => {
		fat => "Fett",
		fat_content => "Fettgehalt|Fettanteil|Fett(?= in der Trockenmasse)",
		with => "mit",
		reduced => "reduziert\\p{L}*|vermindert\\p{L}*",
		dry_matter => "in der Trockenmasse",
		dry_matter_plus => 1,
	},
	el => {
		fat => "λιπαρά|λιπαρών|λίπος",
		with => "με",
		dry_matter => "επί ξηρού|στην ξηρά ουσία",
	},
	en => {
		fat => "fat|milk ?fat|butter ?fat",
		fat_content => "fat content",
		with => "with",
		reduced => "reduced",
		max => "less than|not more than",
		of => "of",
		dry_matter => "(?:in|on) (?:the )?dry matter|fdm",
	},
	es => {
		fat => "materia grasa(?: láctea)?|grasa|m\\.g\\.?",
		fat_content => "contenido (?:en|de) grasa|contenido graso",
		with => "con|al|a",
		of => "de",
		dry_matter => "(?:sobre|en) (?:el )?extracto seco|(?:sobre|en) (?:la )?materia seca|(?:s/|/)?e\\.s\\.?",
	},
	et => {
		fat => "rasva|rasvasisaldus(?:ega)?",
		fat_content => "rasvasisaldus(?:ega)?",
		dry_matter => "kuivaines",
	},
	fi => {
		fat => "rasvaa|rasva",
		fat_content => "rasvapitoisuus",
		dry_matter => "kuiva-aineessa|kuiva-aineesta",
	},
	fr => {
		fat => "mati[èe]res?\\s+grasses?(?:\\s+laiti[èe]res?)?|m\\.?\\s?g\\.?",
		fat_content => "(?:taux|teneur) (?:de|en) mati[èe]res? grasses?",
		with => "à|a|avec|soit",
		min => "au moins",
		max => "moins de",
		of => "de|d'",
		dry_matter =>
			"sur (?:l'?)?extrait sec|sur (?:la )?mati[èe]re s[èe]che|dans (?:l'?)?extrait sec|(?:s/|/)?e\\.?s\\.?",
	},
	hr => {
		fat => "mliječne masti|masti|m\\.m\\.?",
		fat_content => "udio (?:mliječne )?masti",
		with => "sa|s",
		dry_matter => "u suhoj tvari",
	},
	hu => {
		fat => "zsír|zsírtartalom|zsírtartalmú|zsírtartalommal",
		fat_content => "zsírtartalom|zsírtartalmú|zsírtartalommal",
		min => "legalább",
		dry_matter => "(?:a )?szárazanyagban",
	},
	it => {
		fat => "grassi|grasso|materia grassa",
		fat_content => "contenuto di grassi|tenore di grassi",
		with => "con|al|a",
		of => "di",
		reduced => "ridott\\p{L}*",
		dry_matter => "(?:sulla|nella) sostanza secca|(?:sull'|nell')?estratto secco|s\\.s\\.?",
	},
	lt => {
		fat => "riebumo|riebalų",
		fat_content => "riebumas|riebumo",
		dry_matter => "sausosiose medžiagose",
	},
	lv => {
		fat => "tauku",
		fat_content => "tauku saturs|tauku saturu",
		with => "ar",
		reduced => "samazināt\\p{L}*",
		dry_matter => "sausnā",
	},
	nb => {
		fat => "fett",
		fat_content => "fettinnhold",
		with => "med",
		dry_matter => "i tørrstoff(?:et)?",
	},
	nl => {
		fat => "vet",
		fat_content => "vetgehalte(?: van)?",
		with => "met(?: een)?",
		dry_matter => "in de droge stof",
		dry_matter_plus => 1,
	},
	pl => {
		fat => "tłuszczu|tłuszcz",
		fat_content => "zawartoś(?:ć|ci) tłuszczu",
		reduced => "obniżon\\p{L}*",
		with => "o|z",
		dry_matter => "w suchej masie",
	},
	pt => {
		fat => "gordura|mat[ée]ria gorda|m\\.\\s?g\\.?",
		fat_content => "teor de gordura|m\\.\\s?g\\.?|mat[ée]ria gorda",
		with => "com|a",
		of => "de",
		dry_matter => "(?:no|sobre o) extrato seco|(?:na|sobre a) mat[ée]ria seca|(?:s/|/)?e\\.s\\.?",
	},
	ro => {
		fat => "gr[ăa]sime",
		fat_content => "con[țţt]inut de gr[ăa]sime",
		reduced => "redus\\p{L}*|sc[ăa]zut\\p{L}*",
		with => "cu",
		dry_matter => "(?:[îi]n|din) substan[țţt]a usc[ăa]t[ăa]",
	},
	ru => {
		fat => "жира|жирности",
		fat_content => "массов\\p{L}*\\s+дол\\p{L}*\\s+жира|жирност\\p{L}*",
		with => "с",
		reduced => "пониженн\\p{L}*|сниженн\\p{L}*",
		dry_matter => "в сухом веществе|в пересч[её]те на сухое вещество",
	},
	sk => {
		fat => "tuku",
		fat_content => "obsah(?:om)? tuku|tuk(?= v sušine)",
		with => "s|so",
		reduced => "zn[ií]žen\\p{L}*",
		dry_matter => "v sušine",
	},
	sl => {
		fat => "maščobe|mlečne maščobe|m\\.m\\.?",
		fat_content => "vsebnost(?:jo)? (?:mlečne )?maščob[ea]?",
		with => "z|s",
		reduced => "zmanjšan\\p{L}*",
		dry_matter => "v suhi snovi",
	},
	sr => {
		fat => "mlečne masti|masti|m\\.m\\.?",
		fat_content => "udeo (?:mlečne )?masti",
		with => "sa|s",
		dry_matter => "u suvoj materiji",
	},
	uk => {
		fat => "жиру|жирності",
		fat_content => "масов\\p{L}*\\s+част\\p{L}*\\s+(?:молочного\\s+)?жиру|жирніст\\p{L}*",
		with => "з|із",
		reduced => "знижен\\p{L}*",
		dry_matter => "(?:у|в) сухій речовині",
	},
	sv => {
		fat => "fett|fetthalt",
		fat_content => "fetthalt",
		with => "med",
		dry_matter => "i torrsubstans(?:en)?",
	},
);

# Words for "including" that introduce sub-ingredients of the preceding ingredient
# e.g. "vürtsid (sh sinep)" -> "vürtsid (sinep)"
# groups need to be non-capturing: prefixed with (?:

%including = (et => 'sh\.?',);

# "In variable proportions", removed from the ingredients list
# e.g. "taimsed rasvad muutuvas suhtes (palmi, kookose)" -> "taimsed rasvad (palmi, kookose)"
# groups need to be non-capturing: prefixed with (?:

%variable_proportions = (et => '(?:muutuvas|varieeruvas) suhtes',);

# Numbers from 1 to 12 in words, as regexps: the first element is 1, the second is 2 etc.
# Used to parse "a pinch of salt", "une pincée de sel", "deux carottes" etc.
my %numbers_in_words = (
	en => ["a|an|one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"],
	da => ["en|et", "to", "tre", "fire", "fem", "seks", "syv", "otte", "ni", "ti", "elleve", "tolv"],
	es => ["un|una", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve", "diez", "once", "doce"],
	fr => ["un|une", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix", "onze", "douze"],
	it => ["un|una", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci", "undici", "dodici"],
	nb => ["[eé]n|[eé]i|ett?", "to", "tre", "fire", "fem", "seks", "sju|syv", "åtte", "ni", "ti", "elleve", "tolv"],
	nl => ["een", "twee", "drie", "vier", "vijf", "zes", "zeven", "acht", "negen", "tien", "elf", "twaalf"],
	nn => ["[eé]in|[eé]i|eitt?", "to", "tre", "fire", "fem", "seks", "sju|syv", "åtte", "ni", "ti", "elleve", "tolv"],
	no => ["[eé]i?n|[eé]i|ei?tt?", "to", "tre", "fire", "fem", "seks", "sju|syv", "åtte", "ni", "ti", "elleve", "tolv"],
	sv => ["en|ett", "två", "tre", "fyra", "fem", "sex", "sju", "åtta", "nio", "tio", "elva", "tolv"],
);

# Regexp matching the numbers in words of a language
%numbers_in_words_regexp = map {$_ => join('|', @{$numbers_in_words{$_}})} keys %numbers_in_words;

sub convert_text_value_to_number($target_lc, $value) {
	my $numbers_ref = $numbers_in_words{$target_lc};
	if (defined $numbers_ref) {
		foreach my $i (0 .. $#$numbers_ref) {
			if ($value =~ /^\s*(?:$numbers_ref->[$i])\s*$/i) {
				return $i + 1;
			}
		}
	}
	return $value;
}

sub init_sizes_regexps() {

	# Create a list of regexps with each synonyms of all sizes
	%sizes_regexps = %{
		generate_regexps_matching_taxonomy_entries(
			"sizes",
			"unique_regexp",
			{
				match_space_with_dash => 1,
				include_xx => 1,
			}
		)
	};

	# Create a list of regexps for the sizes stopwords (e.g. "size", "taille", "tamaño")
	%sizes_stopwords_regexps = %{generate_regexps_matching_taxonomy_stopwords("sizes",)};
	return;
}

my %units_regexps = ();

sub init_units_regexps() {

	# Create a list of regexps with each synonyms of all units
	%units_regexps = %{
		generate_regexps_matching_taxonomy_entries(
			"units",
			"unique_regexp",
			{
				match_space_with_dash => 1,
				include_xx => 1,
			}
		)
	};

	return;
}

%percent_or_quantity_regexps = ();
%quantity_with_unit_regexps = ();

# Overlay for compound / activity units (mg/kg, IU/kg, UFC/g, U.I, I.E).
# Simple mass/volume units come from taxonomies/units.txt via init_units_regexps.
# These lists are used by protect_compound_unit_slashes and prepended to the
# taxonomy regexp so a solidus is not treated as an ingredient separator.
#
# Solidus forms: plain /, U+2044 after protect_compound_unit_slashes, fullwidth ／
my $UNIT_SOLIDUS_REGEXP = '(?:\/|\N{U+2044}|\N{U+FF0F})';

# Numerators for concentrations / activity per mass (order: longer tokens first where needed)
my @UNIT_MASS_NUMERATORS = ('mg', 'mcg', 'µg', 'ug', 'g');
# International units (matched case-insensitively at use sites):
#   i.?u    → IU, I.U (English)
#   u.?i    → UI, U.I (French / Spanish unités internationales)
#   i.?e    → IE, I.E (e.g. German Internationale Einheiten)
# The terminal period is punctuation, not part of the unit, so it is left for
# ingredient-list and sentence parsing.
# Colony-forming units: UFC / CFU
my @UNIT_ACTIVITY_NUMERATORS = ('i\.?u', 'u\.?i', 'i\.?e', 'ufc', 'cfu');
# Denominators after solidus (100 g before bare g, 100 ml before ml):
# per mass (mg/kg, UFC/g) and per volume (mineral water "Calcium 80 mg/l",
# "Extraktgehalt: 1,2 g/l", "UFC/ml"). Without the volume denominators the
# solidus splits the list and leaves an orphan "l" ingredient.
my @UNIT_DENOMINATORS = ('100\s*g', '100\s*ml', 'kg', 'g', 'ml', 'cl', 'dl', 'l');
# A denominator must not be the start of a longer word ("g/lait", "mg/litre")
# or of an elided article ("hareng/l'huile")
my $UNIT_DENOMINATOR_END_REGEXP = '(?![\p{L}\'\N{U+2019}])';

=head2 _compound_unit_regexp_alternatives ()

Build regex alternatives for compound units: C<numerator + solidus + denominator>
(e.g. C<mg/kg>, C<IU/kg>, C<UFC/g>).

=cut

sub _compound_unit_regexp_alternatives() {

	my @numerators = (@UNIT_MASS_NUMERATORS, @UNIT_ACTIVITY_NUMERATORS);
	my @alternatives;
	foreach my $numerator (@numerators) {
		foreach my $denominator (@UNIT_DENOMINATORS) {
			push @alternatives,
				$numerator . '\s*' . $UNIT_SOLIDUS_REGEXP . '\s*' . $denominator . $UNIT_DENOMINATOR_END_REGEXP;
		}
	}
	return @alternatives;
}

=head2 protect_compound_unit_slashes ($text)

Replace the solidus inside known compound units (e.g. C<mg/kg>, C<IU/kg>, C<UFC/g>)
with Unicode fraction slash U+2044 so that ingredient separator matching does not
split on it.

Additive enumerations such as C<E322/E333> are left unchanged because the pattern
only matches known unit names from the shared unit vocabulary.

=cut

sub protect_compound_unit_slashes ($text) {

	return $text if not defined $text;

	my $numerators = join('|', @UNIT_MASS_NUMERATORS, @UNIT_ACTIVITY_NUMERATORS);
	my $denominators = join('|', @UNIT_DENOMINATORS);

	# Only real solidus characters here (not U+2044): we replace them with U+2044.
	# The numerator must start a token: "Sellerie/L-Cystein" is not "ie/l"
	$text =~ s{
		(?<!\p{L})
		(
			(?:$numerators)
			\s*
			(?:/|\N{U+FF0F})
			\s*
			(?:$denominators)
		)
		\b
		$UNIT_DENOMINATOR_END_REGEXP
	}{
		my $unit = $1;
		$unit =~ s{(?:/|\N{U+FF0F})}{\N{U+2044}}g;
		$unit =~ s{\s+}{}g;
		$unit;
	}giex;

	return $text;
}

=head2 isolate_compound_unit_quantities ($ingredients_lc, $text)

Wrap compound-unit quantities (C<450 mg/kg>, C<500 IU/kg>, ...) in list
separators when they are glued between two words, so that the parser's
existing quantity extraction can pick them up: quantities are only consumed
at segment boundaries (after a separator, or at the start/end of an
ingredient). Protecting the solidus in C<protect_compound_unit_slashes>
removed the accidental C</> splits that used to create those boundaries, so
"L-carnitine 450 mg/kg sulfate de glucosamine" otherwise stays one segment
whose middle quantity glues into the ingredient name and breaks taxonomy
matching (#6132 follow-up).

Only compound units are isolated: simple units and percents have established
boundary behaviors (e.g. "12% de matière grasse") that must not change.
Localized minimum and maximum qualifiers after a quantity are kept at the
segment end so the existing quantity parser can consume them.

=cut

sub isolate_compound_unit_quantities ($ingredients_lc, $text) {

	return $text if not defined $text;

	my $compound_units = join('|', _compound_unit_regexp_alternatives());
	my $qualifiers = join('|', grep {defined} ($min_regexp{$ingredients_lc}, $max_regexp{$ingredients_lc}));
	$qualifiers = "(?!(?i:$qualifiers)\\b)" if length $qualifiers;

	# Isolate a compound quantity glued between two words:
	# "L-carnitine 450 mg/kg sulfate" -> "L-carnitine, 450 mg/kg, sulfate".
	# Left context: letter, digit or closing bracket (additive codes like
	# "3b103 110 mg/kg"); right context: a letter. Trailing quantities and
	# quantities already at a separator are consumed by existing rules.
	$text
		=~ s/(?<=[\p{L}\p{N}\)\]])\s+(\d+(?:[\.\,\N{U+201A}]\d+)?\s*(?:$compound_units))\s+$qualifiers(?=\p{L})/, $1, /g;

	return $text;
}

=head2 unit_only_string( $ingredients_lc, $string )

Return true if the string is only a dosage context: a unit, optionally
preceded by a solidus ("/kg", or U+2044 after protect_compound_unit_slashes)
or a "per" word ("par kg", "pro kg"), or a list of such units ("mg, kg"), so
that parenthesized dosage contexts like "Additifs nutritionnels (/kg)" or
"Additifs (par kg)" are not turned into sub-ingredients.

=cut

sub unit_only_string ($ingredients_lc, $string) {

	(scalar keys %units_regexps) or init_units_regexps();

	my $units = join(
		'|',
		grep {length} (
			_compound_unit_regexp_alternatives(), @UNIT_ACTIVITY_NUMERATORS,
			@UNIT_MASS_NUMERATORS, "(?i:\N{U+00B5}g|\N{U+03BC}g|ug)",
			$units_regexps{$ingredients_lc} // $units_regexps{xx} // '',
		)
	);
	$units =~ s{\\/}{(?:/|\N{U+2044}|\N{U+FF0F})}g;

	my $unit_list = "(?:$units)(?:\\s*[,,;/]\\s*(?:$units))*";
	my $per_word = '(?i:par|per|pro|en|in|je)\s+';

	return (($string // '') =~ /^\s*(?:$UNIT_SOLIDUS_REGEXP)?\s*(?:$per_word)?$unit_list\s*$/) ? 1 : 0;
}

sub init_percent_or_quantity_regexps($ingredients_lc) {

	(scalar keys %units_regexps) or init_units_regexps();

	if (not exists $percent_or_quantity_regexps{$ingredients_lc}) {

		my $prepared_with = $prepared_with{$ingredients_lc} || '';
		my $min_regexp = $min_regexp{$ingredients_lc} || '';
		my $max_regexp = $max_regexp{$ingredients_lc} || '';

		my $ignore_strings_after_percent = $ignore_strings_after_percent{$ingredients_lc} || '';

		# Regular expression to find percent or quantities
		# $percent_or_quantity_regexp has 2 capturing groups: one for the number, and one for the % sign or the unit
		#
		# Units come from the units taxonomy (#14141). Compound units (mg/kg) and
		# dotted activity spellings (U.I, I.E) are prepended so they win over
		# shorter taxonomy tokens such as "mg" or "g".
		# After protect_compound_unit_slashes the solidus is U+2044, so rewrite
		# taxonomy-escaped slashes to accept /, U+2044 and fullwidth ／.
		my $units_regexp_in_lc = $units_regexps{$ingredients_lc} // $units_regexps{xx} // '';
		$units_regexp_in_lc =~ s{\\/}{(?:/|\N{U+2044}|\N{U+FF0F})}g;
		my $compound_units = join('|', _compound_unit_regexp_alternatives());
		my $activity_units = join('|', @UNIT_ACTIVITY_NUMERATORS);
		# The units taxonomy stores the microgram symbol as a symbol: property instead of a
		# synonym (a plain "µg" synonym would be canonicalized to "g"), so the symbol forms
		# are added here: micro sign U+00B5, Greek small letter mu U+03BC seen in OCR, "ug"
		my $units_except_percent = join('|', grep {length} ($compound_units, $activity_units, $units_regexp_in_lc));

		my $numbers_in_words_regexp_in_lc = $numbers_in_words_regexp{$ingredients_lc} || 'do not match';

		# Number separators: plain comma, dot, and U+201A lower comma (used by the parser to
		# protect decimal commas so they are not treated as ingredient list separators).
		my $decimal_sep = '(?:\,|\.|\N{U+201A})';
		# A protected decimal comma needs a unit; otherwise "0,1,2" is parsed as unitless quantities.
		my $number = '(?:\d+(?:[,.]\d+)?|\d+\N{U+201A}\d+(?=\s*(?:' . $units_except_percent . '|\%)))';
		# Non-capturing, with a required unit, for protecting dosages during preparsing.
		# Code suffixes (E 150d) and conjunctions (E 500 i E 503) are
		# ambiguous with units such as days and international units. Keep code syntax.
		my $conjunction = $and{$ingredients_lc} || ' and ';
		$conjunction =~ s/^\s+|\s+$//g;
		$quantity_with_unit_regexps{$ingredients_lc}
			= $number
			. '(?!\s*[a-fh]\b)\s*(?!'
			. quotemeta($conjunction)
			. '\b)(?:'
			. $units_except_percent
			. '|\%)(?!\w)';

		$percent_or_quantity_regexps{$ingredients_lc} = '(?:' . "(?:$prepared_with )" . ' )?'   # optional produced with
			. '(?:>|' . $max_regexp . '|<|' . $min_regexp . '|\s|\.|:)*'    # optional maximum, minimum, and separators
			. '(?:\d+(?:' . $decimal_sep . '\d+)?\s*-\s*?)?'    # number+hyphens, first part (10-) of "10-12%"
			. '(' . $number    # number, possibly with a decimal separator
			. '|(?:'
			. $numbers_in_words_regexp_in_lc
			. ')\b' # 'une' (as in "une pincée"), 'deux', needs a word boundary after it to avoid matching "une" to "un e"
			. ')\s*' . '(' . $units_except_percent . '|\%|)\s*'    # % or unit or empty string "3 carrots"
				# note: \% needs to be added individually as it seems ignored as a synonym in the units taxonomy
			. '(?:' . $min_regexp . '|' . $max_regexp . '|'    # optional minimum, optional maximum
			. $ignore_strings_after_percent
			. '|\s|\)|\]|\}|(?:'
			. $symbols_regexp
			. '))*';    # strings that can be ignored

		# Symbol units (microgram U+00B5 / Greek mu U+03BC / ug) are kept out of the general
		# regexp above, because widening it changes which strings look like quantities everywhere
		# (dosage protection, dual-parse newline arbitration). They are only needed to consume a
		# parenthesized or column-separated dosage in its entirety: "Biotine : 100 µg" must not
		# leave a "µg" sub-ingredient, so only the unit capture group is widened.
		my $unit_capture = '(' . $units_except_percent . '|\%|)';
		my $unit_capture_with_symbols = '(' . $units_except_percent . '|(?i:\N{U+00B5}g|\N{U+03BC}g|ug)|\%|)';
		$percent_or_quantity_with_symbols_regexps{$ingredients_lc}
			= $percent_or_quantity_regexps{$ingredients_lc} =~ s/\Q$unit_capture\E/$unit_capture_with_symbols/r;
	}

	return;
}

1;
