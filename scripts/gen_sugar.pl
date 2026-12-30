#!/usr/bin/perl -w

# This file is part of Product Opener.
#
# Product Opener
# Copyright (C) 2011-2023 Association Open Food Facts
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
use utf8;

use CGI::Carp qw(fatalsToBrowser);

use ProductOpener::Config qw/:all/;
use ProductOpener::Store qw/get_string_id_for_lang store/;
use ProductOpener::Paths qw/%BASE_DIRS/;
use ProductOpener::Texts qw/:all/;
use ProductOpener::Display qw/$static_subdomain/;
use ProductOpener::Tags qw/:all/;
use ProductOpener::Users qw/:all/;
use ProductOpener::Images qw/display_image/;
use ProductOpener::Lang qw/$lc  %Lang %lang_lc lang/;
use ProductOpener::Mail qw/:all/;
use ProductOpener::Products qw/product_url/;
use ProductOpener::Food qw/:all/;
use ProductOpener::Ingredients qw/:all/;
use ProductOpener::Images qw/:all/;
use ProductOpener::Lang qw/:all/;
use ProductOpener::Data qw/get_products_collection/;

use URI::Escape::XS qw/uri_escape uri_unescape/;

use CGI qw/:cgi :form escapeHTML/;
use URI::Escape::XS;
use Storable qw/dclone/;
use Encode;
use JSON::MaybeXS;

print STDERR ("Please fix this script before using it:\n"
		. "1- do not write to lang/ (its git controlled)\n"
		. "2- use Paths.pm for paths (not /srv/sugar),\n"
		. "3- only do one script of gen_sugar.pl and gen_sucre.pl,\n"
		. "4- fix bugs\n"
		. "5- use matomo instead of GA\n"
		. "Or perhaps rework all this to use a single html page + json data\n");
die();

# Generate a list of the top brands, categories, users, additives etc.

my @fields = qw (
	brands
	categories
	packaging
	origins
	ingredients
	labels
	nutrition
	traces
	users
	photographers
	informers
	correctors
	checkers
	additives
	allergens
	emb_codes
	cities
	purchase_places
	stores
	ingredients_from_palm_oil
	ingredients_that_may_be_from_palm_oil
	states
);

# foreach my $l (values %lang_lc) {

foreach my $l ('en') {

	$lc = $l;

	my $fields_ref = {code => 1, product_name => 1, brands => 1, quantity => 1, nutrition => 1};
	my %tags = ();

	my $query_ref = {lc => $lc, states_tags => 'en:complete'};

	my $cursor = get_products_collection()->query($query_ref);

	my %codes = ();
	my $html = '';

	$html .= <<HTML
<initjs>
    oTable = \$('#tagstable').DataTable({
	language: {
		search: "$Lang{tagstable_search}{$lc}",
		info: "_TOTAL_ ",
		infoFiltered: " - $Lang{tagstable_filtered}{$lc}"
	},
	paging: false
    });
</initjs>
<scripts>
<script src="$static_subdomain/js/datatables.min.js"></script>
</scripts>
<header>
<link rel="stylesheet" href="/js/datatables.min.css" />
</header>
HTML
		;

	$html
		.= '<table id="tagstable"><thead><tr><th>code</th><th>name</th><th>complete name</th><th>brands</th><th>quantity</th><th>g / cl</th><th>sucre g</th><th>cubes</th><th>sucres/100g|cl</th></tr></thead><tbody>';

	my @ids = ();

	my $k = 0;
	my $kk = 0;

	while (my $product_ref = $cursor->next) {

		$k++;

		my $sugar_value = deep_get($product_ref, "nutrition", "aggregated_set", "nutrients", "sugars", "value");

		if ((not defined $sugar_value) or ($sugar_value < 0.01)) {next;}

		$kk++;

		my $code = $product_ref->{code};

		my $q = $product_ref->{quantity};
		$q =~ s/.*=//;
		$q = lc($q);

		my $x = 1;
		if ($q =~ /(mg)$/) {
			$q = $`;
			$x = 0.1;
		}
		if ($q =~ /(kg)$/) {
			$q = $`;
			$x = 1000;
		}
		if ($q =~ /(g)$/) {
			$q = $`;
			$x = 1;
		}
		if ($q =~ /(ml)$/) {
			$q = $`;
			$x = 1;
		}
		if ($q =~ /(cl)$/) {
			$q = $`;
			$x = 10;
		}
		if ($q =~ /(dl)$/) {
			$q = $`;
			$x = 100;
		}
		if ($q =~ /(l)$/) {
			$q = $`;
			$x = 1000;
		}

		my $qx = $q * $x;

		my $s = $qx * $sugar_value / 100;
		my $sucres_g = int($s + 0.4999);
		my $sc = $s / 4;
		my $small = int($sc + 0.4999);
		my $big = $s / 6;
		my $cubes = sprintf("%.1f", $sc);
		my $cubes_small = sprintf("%.1f", $sc);
		my $cubes_big = sprintf("%.1f", $big);
		my $producturl = product_url($product_ref);
		$producturl =~ s/^\//https:\/\/world.openfoodfacts.org\//;

		my $code = $product_ref->{"code"};

		if (    ($product_ref->{quantity} =~ /^\d+\s?(mg|g|kg|ml|dl|cl|l)\s*$/i)
			and ($qx <= 2000)
			and ($sc <= 75)
			and ($sc > 1))
		{

			my $firstbrand = $product_ref->{brands};
			$firstbrand =~ s/,.*//;

			my $generic = '';
			if ($product_ref->{generic_name} =~ /\w/) {
				$generic = $product_ref->{generic_name} . "<br/>";
			}

			my $marques;
			my $brands = $product_ref->{brands};
			if ($brands =~ /,/) {
				$marques = "Brands: <b>$brands</b>";
				$marques =~ s/,/, /g;
			}
			else {
				$marques = "Brand: <b>$brands</b>";
			}

			my $quantity = lc($product_ref->{quantity});
			$quantity =~ s/(\d)([a-z])/$1 $2/i;
			$quantity =~ s/l/L/;

			my $name = $product_ref->{product_name};
			$name =~ s/$firstbrand$//e;
			$name =~ s/(\s|-|\/)+$//;
			if ($name !~ /$firstbrand/) {
				$name .= " " . $firstbrand;
			}

			my $escapedname = uri_escape($name);

			$name =~ s/"//g;

			my $id = get_string_id_for_lang("no_language", $name);

			$html
				.= "<tr><td>"
				. $product_ref->{code}
				. "</td><td><a href=\"https://howmuchsugar.in/$id\">"
				. $product_ref->{product_name}
				. "</a></td><td>"
				. $name
				. "</td><td>"
				. $product_ref->{brands}
				. "</td><td>"
				. $product_ref->{quantity}
				. "</td><td>$q x $x = $qx</td><td>$s</td><td>$sc</td><td>"
				. $sugar_value
				. "</td></tr>\n";

			my $description
				= "How much sugar is there in $name? Guess the equivalent amount of sugar cubes with this fun and educative game!";

			$product_ref->{jqm} = 1;
			my $img = display_image($product_ref, 'front', 200);
			$img =~ s/src="\//src="https:\/\/world.openfoodfacts.org\//;
			my $img_url = '';
			my $zoom = '';
			if ($img =~ /src="(.*?)"/) {
				$img_url = $1;
				$img_url =~ s/\.200/\.400/g;
				$zoom = '<a href="' . $img_url . '" class="nivoZoom topRight">' . $img . '</a>';
			}
			else {
				next;
			}

			my $page = <<HTML
<!DOCTYPE html>
<html>
<head>

<title>How much sugar in $name?</title>
<meta http-equiv="content-type" content="text/html; charset=UTF-8" />
<meta name="language" content="en-GB" />

<meta name="viewport" content="width=device-width, initial-scale=1.0" />

<meta property="fb:admins" content="706410516" />
<meta property="og:site_name" content="How much sugar?"/>
<meta property="fb:app_id" content="472618429477645" />
<meta property="og:type" content="food"/>
<meta property="og:title" content="How much sugar?"/>
<meta property="og:url" content="https://howmuchsugar.in/$id"/>

<meta property="og:image" content="https://howmuchsugar.in/howmuchsugar.png"/>
<meta property="og:image" content="$img_url"/>
<meta property="og:description" content="$description"/>
<meta name="description" content="$description" />

<script type="text/javascript" src="pixi.js"></script>
<script type="text/javascript" src="Box2dWeb-2.1.a.3.min.js"></script>


<link rel="stylesheet" href="https://code.jquery.com/ui/1.10.2/themes/start/jquery-ui.css" />
<script src="https://code.jquery.com/jquery-1.9.1.js"></script>
<script src="https://code.jquery.com/ui/1.10.2/jquery-ui.js"></script>
<script src="jquery.html5storage.min.js"></script>
<script type="text/javascript" src="sugar.js"></script>

<link rel="stylesheet" href="nivo-zoom-off.css" type="text/css" media="screen" />
<script src="jquery.nivo.zoom.pack.js" type="text/javascript"></script>

<style type="text/css" media="all">

*, *:before, *:after {
	box-sizing: inherit;
}

html {
	box-sizing: border-box;
}

body,html {
	min-height:101%;
	font-family: "Arial", "Helvetica", "Verdana", "sans-serif";
	font-size: 100%;
	padding:0px;
	margin:0px;
	width:100%;
	background:#d5e5ff;
}

img {
	max-width: 100%;
	height: auto;
}

h1 {
	font-size:20px;
}

#page {
max-width:990px;
width:100%;
box-sizing:border-box;
padding:0 30px 30px 30px;
margin:auto;
position:relative;
background: #3163ca;
min-height:101%;
color:white;
}

#main {
width:410px;
height:750px;
padding-left:20px;
padding-right:20px;
float:left;
margin-right:30px;
background: white url("sucres_bgl.png") no-repeat top;
position: relative;
color: black;
}

#progress {
	position:absolute;
	bottom:20px;
	color:darkblue;
	width:410px;
}

#progressmsg {
	margin-bottom:10px;
}

#sugar_cubes {
width:450px;
max-width:100%;
height:750px;
padding:0px;
margin:0px;
border:none;
overflow:hidden;
cursor: hand; cursor: pointer;
position:relative;
margin-bottom:5px;
touch-action: none;
}

#sugar_cubes canvas {
max-width: 100%;
height: auto;
display: block;
}

#sugar_cubes:active {
cursor: hand; cursor: pointer; cursor: move;
}


#content {
width:100%;
max-width:930px;
color:white;
clear:both;
font-size:0.8em;
box-sizing: border-box;
}


#sharebuttons {
	clear:both;
}

.sharebutton { float:left; padding-right:10px;padding-bottom:5px;}

a, a:visited {
	color:yellow;
	text-decoration:none;
}

a:hover {
	color:orange;
}

h1 {
	margin-top:0px;
	color:white;
}

#description {
	color:white;
	font-size:0.9em;
}

#product {
	background-color:white;
	text-align:center;
	display:block;
	width:200px;;
	height:220px;
	padding:10px;

	float:right;
	margin-left:20px;
	margin-bottom:20px;
}

#products {
	width:200px;
	height:200px;
	line-height:200px;
	text-align:center;
	padding:0px;
	margin:0px;
	display: table-cell;
	vertical-align:middle;
	background:white;
}

#products img {
	vertical-align:middle;
}

#info, #answer {
	font-size:0.9em;
	margin-bottom:10px;
}

#mice {
	float:left;
	width:410px;
	margin-right:30px;
	padding:20px;
	box-sizing:border-box;
}

#cubes_counter {
	float:left;
	width:450px;
	text-align:center;
	vertical-align:middle;
	color:white;
	box-sizing:border-box;
}

#cubes {
	font-size:64px;
}

#results {
	position:absolute;
	width:311px;
	max-width:90%;
	height:311px;
	bottom:120px;
	left:50%;
	transform:translateX(-50%);
	background: transparent url("score_bg.png") no-repeat center top;
	background-size: contain;
	color:black;
	display:none;
	padding:20px;
	box-sizing:border-box;
}

#score {
	text-align:center;
	font-size:40px;
}

#logo {
	border:none;
}

#help {
	position:absolute;
	left:20px;
	top:20px;
	width:250px;
	padding:20px;
	background-color:#ccffff;
	color:black;
	display:none;
	box-sizing:border-box;
}

#your_answer {
	color:#aff;
}

\@media (max-width: 960px) {
	#page {
		padding: 0 15px 30px 15px;
	}
	#main {
		float: none;
		width: 100%;
		max-width: 450px;
		height: auto !important;
		margin: 0 auto 20px auto;
		padding: 20px;
		box-sizing: border-box;
		background-size: cover;
	}
	#progress {
		position: static;
		width: 100%;
		margin-top: 20px;
	}
	#sugar_cubes {
		float: none;
		margin: 0 auto 20px auto;
		height: auto !important;
	}
	#sugar_cubes canvas {
		margin: 0 auto;
	}
	#mice {
		float: none !important;
		width: 100% !important;
		max-width: 450px;
		margin: 0 auto 10px auto !important;
		padding: 10px 0 !important;
		text-align: center;
	}
	#cubes_counter {
		float: none !important;
		width: 100% !important;
		max-width: 450px;
		margin: 0 auto 20px auto !important;
	}
	#product {
		float: none;
		margin: 15px auto;
	}
	#help {
		max-width: calc(100% - 40px);
	}
	#results {
		bottom: 10%;
	}
}

\@media (max-width: 480px) {
	#cubes {
		font-size: 40px;
	}
	#score {
		font-size: 28px;
	}
}

</style>

<script type="text/javascript">
var code = "$code";
var name = "$name";
var small = $small;
var small_f = $cubes_small;
var big = $cubes_big;
</script>

<script>
  (function(i,s,o,g,r,a,m){i['GoogleAnalyticsObject']=r;i[r]=i[r]||function(){
  (i[r].q=i[r].q||[]).push(arguments)},i[r].l=1*new Date();a=s.createElement(o),
  m=s.getElementsByTagName(o)[0];a.async=1;a.src=g;m.parentNode.insertBefore(a,m)
  })(window,document,'script','//www.google-analytics.com/analytics.js','ga');

  ga('create', 'UA-31851927-7', 'auto');
  ga('send', 'pageview');

</script>

</head>
<body>

<div id="page">

<div id="main">

<a href="/"><img id="logo" src="how_much_sugar.png" width="381" height="160" alt="How much sugar?" /></a>
<br/>

<h1 id="title">How much sugar in $name?</h1>


<div id="product">
<div id="products">
$zoom
</div>
<div style="text-align:center;font-style:italic;color:black;font-size:0.9em;margin-top:4px;">Click to zoom</div>
</div>

<p id="description">$generic$marques<br />Quantity: <b>$quantity</b></p>

<div id="info" >How many small sugar cubes (4g) corresponds to $quantity
 of $name ?</div>

<div id="answer" style="display:none">$quantity of <a href="$producturl">$name</a> contains $sucres_g g of sugar, which is equivalent to $cubes_small small sugar cubes (4g) or $cubes_big bigger sugar cubes (6g).</div>

<div id="sharebuttons">
<div style="float:left;margin-right:15px;width:150px;color:darkblue;background:white;padding:10px;">See if your friends know the answer!</div>
<div style="float:left;padding-right:15px;" class="sharebutton"><iframe allowtransparency="true" frameborder="0" scrolling="no" role="presentation"
src="https://platform.x.com/widgets/tweet_button.html?via=OpenFoodFactsUK&amp;count=vertical&amp;lang=fr&amp;text=How%20much%20sugar%20in%20$escapedname%20%3F" style="width:65px; height:63px;"></iframe></div>
<div style="float:left;padding-right:15px;" class="sharebutton"><fb:like href="https://howmuchsugar.in/$id" layout="box_count"></fb:like></div>
<div style="float:left;padding-right:15px;padding-bottom:10px;" class="sharebutton"><g:plusone size="tall" count="true" href="https://howmuchsugar.in/$id"></g:plusone></div>
</div>


<div id="progress">
<div id="progressmsg"></div>
<div id="progressbar"></div>
</div>


</div>

<div id="sugar_cubes">
<canvas id="c" width="450" height="750">To see the cubes fall, you need a newer browser, please upgrade it.</canvas>

<div id="help" >Use the <b>+</b> buttons to indicate how many small sugar cubes (4g) corresponds to $quantity of $name.<br/><br/>
Then press the <b>✓</b> button to check your answer.</div>

<div id="results">
<div id="score"></div>
<div id="score_share"></div>
<div id="score_stats"></div>
</div>
</div>


<div id="mice">
<p>Mice love sugar! Use your mouse to grab pieces of sugar and pile them up or throw them in the air as it pleases you.</p>
<form style="display:none">
<input type="button" name="saveButton" id="saveButton" value="Save" onclick="save_drawing(); return false;">
</form>
</div>

<div id="cubes_counter">
<div id="cubes">0</div><div id="cubes2">&nbsp;small sugar cubes&nbsp;</div><div id="your_answer"></div>
</div>


<div id="content">

<h2>Data source</h2>

<div style="float:right;margin-left:20px;margin-bottom:20px;"><a href="https://openfoodfacts.org"><img src="openfoodfacts-logo-en.png" alt="Open Food Facts" style="background-color:white;padding:5px;display:block"/></a></div>

<p>The food products data and pictures come from the collaborative, free and open <a href="https://openfoodfacts.org">Open Food Facts</a> database.
The data is available under the licence <a href="https://opendatacommons.org/licenses/odbl/1.0/">Open Database License</a>
and the photos are licensed under the licence
<a href="https://creativecommons.org/licenses/by-sa/3.0/deed">Creative Commons Attribution Share-Alike</a>.
The brands quoted are the property of their respective owners.</p>
<p>The database is built in a collaborative way through crowdsourcing (like Wikipedia), it is not possible to guarantee that it
does not contain any error. The composition and nutrition facts of food products may also have changed.
If you see an error, please <a href="mailto:stephane\@howmuchsugar.in">let us know</a> so that it can be corrected.
You can also correct it yourself on Open Food Facts.</p>

<h2>Contact</h2>

<p>The game "How much sugar?" was created by Stéphane Gigandet. You can contact me at <a href="mailto:stephane\@howmuchsugar.in">stephane\@howmuchsugar.in</a></p>
<p>&rarr; <a href="/">more info on "How much sugar?"</a></p>

</div>

</div>

<div id="fb-root"></div>

    <script type="text/javascript">
      window.fbAsyncInit = function() {
        FB.init({appId: '472618429477645', status: true, cookie: true,
                 xfbml: true});
     };

      (function() {
        var e = document.createElement('script');
        e.type = 'text/javascript';
        e.src = document.location.protocol +
          '//connect.facebook.net/en_GB/all.js';
        e.async = true;
        document.getElementById('fb-root').appendChild(e);
      }());


    </script>

<script type="text/javascript" src="https://apis.google.com/js/plusone.js">
  {lang: 'en'}
</script>

</body>
</html>
HTML
				;

			open(my $OUT, ">:encoding(UTF-8)", "/srv/sugar/html/$id.html");
			print $OUT $page;
			close $OUT;

			push @ids, $id;

		}

	}

	$html .= "</tbody></table>";

	open(my $OUT, ">:encoding(UTF-8)", "$BASE_DIRS{LANG}/$l/texts/sugar.html");
	print $OUT $html;
	close $OUT;

	store("/srv/sugar/data/products_ids.sto", \@ids);

	print "$k products, $kk products kept\n";
}

exit(0);

