# Escaping text in HTML and JavaScript

This guide is for contributors and agents who render dynamic or user-supplied text in
Product Opener. It is based on the escaping fixes for search graph and map titles,
Highcharts labels and tooltips, and the invalid graph axis error message (issue #5607,
PR #14731).

## The rule: escape in the presentation layer, per output format

Escaping for XSS and other injection issues belongs in the **presentation / output
layer**, not in input parsing, business logic or the data model. Keep request
parameters, product fields and template data **raw**; escape each value only when it is
serialized into an output, using the encoder for that exact output format and context
(HTML text, HTML attribute, inline JavaScript, JSON, XML, URL). A value that is used in
several places is escaped separately for each place and format.

Do not use an HTML escaper for JSON or XML, or a JavaScript/JSON escaper as the only
protection for HTML. The output format decides the encoding: HTML uses HTML entities,
JSON uses a JSON serializer, XML uses the XML serializer, and inline JavaScript embedded
in an HTML `<script>` needs both a JavaScript/JSON string encoding and protection for the
surrounding HTML `<script>` element.

Concrete corrections in this area:

- `cgi/search.pl` no longer calls `remove_tags_and_quote()` on `graph_title` and
  `map_title` when reading them. They are kept raw and escaped when they are written:
  - as an HTML form value in `templates/web/pages/search_form/search_form.tt.html`:
    `[% graph_title | html %]` / `[% map_title | html %]`;
  - in the share button `title="..."` attribute in `cgi/search.pl`: `escapeHTML(...)`;
  - as Highcharts text in the inline script in `lib/ProductOpener/Display.pm`:
    `_encode_for_highcharts_text(...)`.
- `lib/ProductOpener/Display.pm` no longer pre-escapes titles with
  `escape_single_quote_and_newlines()`. That helper only escaped single quotes and
  newlines for an old `'...'` JavaScript string interpolation pattern; it is not an HTML
  or JavaScript escaper and must not be used in new code.
- `remove_tags_and_quote()` must not be used at input to "sanitize" values. It is a lossy
  legacy filter: it removes `<...>` sequences, escapes only `<`, `>`, `"` (not `&` or
  `'`) and trims whitespace. It produces a pre-escaped HTML string, not a raw value. That
  causes double escaping when HTML output escapes again, and corrupts values used in
  JSON, XML, URLs, JavaScript or form inputs. Do not copy it into new code. Existing call
  sites are legacy; when touching such a flow, remove the input filtering and escape at
  each output instead. See the dedicated section below.
- Library functions that return text should return plain text and say so in their POD.
  `validate_graph_axes()` returns a plain-text, translated error message; its caller must
  escape it for the output. It is rendered in `search_and_graph_products()` as:

  ```perl
  $html .= '<div class="alert-box alert">' . encode_entities($axes_error) . '</div>';
  ```

Escaping at input also causes double-escaping (`&lt;` becomes `&amp;lt;` on display) and
loses the original value for other outputs such as URLs, form inputs and JSON.

## Do not use `remove_tags_and_quote()` at input

`remove_tags_and_quote()` in `lib/ProductOpener/Text.pm` is a legacy filter, not an
escaper. It:

- deletes anything that looks like `<...>`, losing user data;
- replaces `<`, `>` and `"` with HTML entities, but not `&` or `'`;
- trims leading/trailing whitespace;
- returns a string that is pre-escaped for HTML.

Using it when reading a request parameter or storing a field does not fit the rule that
the presentation layer escapes per output format. It hides the raw value from later
outputs and is wrong for JSON, XML, URLs, JavaScript and even HTML that escapes again.

Bad — escaping/filtering at input and reusing the already-HTML-escaped string:

```perl
my $map_title = remove_tags_and_quote(decode utf8 => (single_param("map_title") // ''));
$template_data_ref->{map_title} = $map_title;
# Later: HTML interpolation still has to deal with "&lt;" as literal text.
```

Good — keep the raw value and escape at each output:

```perl
my $graph_title = decode utf8 => (single_param("graph_title") // '');
$template_data_ref->{graph_title} = $graph_title;
# HTML attribute: value="[% graph_title | html %]"
# HTML attribute in Perl: title="$title_html" with escapeHTML($title)
# Highcharts text in inline JS: _encode_for_highcharts_text($graph_title)
# URL query parameter: URI::Escape::XS::encodeURIComponent($graph_title)
```

Existing code still contains many `remove_tags_and_quote()` calls, especially when
parsing search and edit parameters. Treat those as legacy, not as the recommended
pattern. Do not add new calls. When you change a flow that already uses it, remove the
input filtering where this is safe for the surrounding behavior and escape at each output;
cover the change with the tests described below.

## Choose the encoder for the context

| Output context | What to use | Example in the code |
| --- | --- | --- |
| HTML text or a double-quoted HTML attribute in Perl | `encode_entities($value, '<>&"')` from `HTML::Entities` (include `'` too for single-quoted attributes), or CGI's `escapeHTML($value)` | `encode_entities($product_ref->{product_name}, '<>&"')` in `Display.pm`; `escapeHTML($request_ref->{title})` in `cgi/search.pl` |
| HTML text or attribute in a Template Toolkit `.tt.html` template | `[% value \| html %]` | `value="[% graph_title \| html %]"` in `search_form.tt.html` |
| A plain string literal inside an inline `<script>` in Perl | `_encode_for_inline_js($value)` in `ProductOpener::Display` | `text: $graph_title_js` in the Highcharts scripts |
| An already JSON-encoded structure inside an inline `<script>` | `_escape_inline_js($encoded_json)` in `ProductOpener::Display` | `_escape_inline_js($json_utf8->encode(\%data))` for scatter plot points |
| A Highcharts text option inside an inline `<script>` | `_encode_for_highcharts_text($value)` in `ProductOpener::Display` | chart title, subtitle, axis titles, categories, series names, legend title, tooltips |
| A value inserted into an HTML tooltip (`useHTML: true`) before it is put in JSON | HTML-escape the value first (`encode_entities($value, '<>&"')`), then JSON/inline-JS encode the data | `product_name` in `display_scatter_plot()` |
| A query parameter in a URL | `URI::Escape::XS::encodeURIComponent($value)` for the parameter, then HTML-escape the complete URL when it is put in an HTML attribute | `graph_title` / `map_title` in `cgi/search.pl` |
| JSON / JSONP output | Use the JSON encoder, never manual quote/backslash concatenation | `$json` / `$json_utf8` in `Display.pm` |
| XML / RSS output | Use the XML serializer (`XML::Simple` with `$xs->escape_value(...)`; `xml_escape()` in `Text.pm` for simple XML text), not HTML escaping | `display_structured_response()` and `display_structured_response_opensearch_rss()` in `Display.pm` |

`Template::Toolkit` is **not** configured with auto-escaping here. Always write the
`| html` filter explicitly when a value goes into HTML. In particular, user-controlled
values placed into `<input value="...">`, `title="..."` and other attributes must be
escaped even when the same value is also used in a URL or in JavaScript.

The `esq` / `edq` template helpers in `Display.pm` only escape single / double quotes for
use inside existing JavaScript/JSON string literals. They are not HTML or general
JavaScript escapers: they do not escape `<`, `>`, `&`, backslashes or control
characters. In knowledge-panel `.tt.json` templates, prefer `encode_json(value)` for a
complete JSON value. The Template Toolkit `| js` filter also only JSON-encodes a value;
it does **not** escape `<` for embedding in an inline `<script>`.

## Never interpolate raw values into a JavaScript string literal

Bad — only handles single quotes and newlines, and still misses backslashes, control
characters and `</script>`:

```perl
$title = escape_single_quote_and_newlines($title);
my $js = "text: '$title'";
```

Good — JSON-encode the complete JavaScript string literal, then make it safe for the
HTML `<script>` element:

```perl
my $graph_title_js = _encode_for_highcharts_text($graph_ref->{graph_title});
my $js = <<JS
    title: { text: $graph_title_js }
JS
;
```

The helpers in `lib/ProductOpener/Display.pm` are:

```perl
# Escape already encoded JSON/JS that will be embedded in an inline <script> element:
# "<" is escaped so that "</script>" cannot close the element early.
sub _escape_inline_js ($encoded) {
	$encoded =~ s/</\\u003c/g;
	return $encoded;
}

# Encode a value as a JavaScript string literal that is also safe in an inline <script>.
sub _encode_for_inline_js ($value) {
	return _escape_inline_js($json->encode($value // ''));
}
```

JSON encoding handles quotes, backslashes and control characters. Escaping `<` as
`\u003c` afterwards is still required because the HTML parser ends a `<script>` element at
the literal bytes `</script>` regardless of the JavaScript string quoting around it. The
JavaScript engine decodes `\u003c` back to `<` when it evaluates the string.

## Highcharts and other HTML-in-JavaScript sinks need two layers

Highcharts parses HTML markup in text options. Escaping for JavaScript alone is therefore
not enough: with a title of `fat<salt & pepper`, a JavaScript-only escape produces the
JavaScript string `"fat<salt & pepper"`, which Highcharts then interprets as HTML and
renders as `fat`. `&` must also be escaped so that a value such as `&lt;b&gt;` is not
decoded into markup by Highcharts.

For that reason Highcharts text goes through `_encode_for_highcharts_text()`:

```perl
# Encode a plain-text label for a Highcharts text option embedded in an inline <script>.
# Highcharts parses HTML markup in text options, so markup characters are entity-encoded
# first; JSON encoding then makes the value safe for the inline <script> element.
sub _encode_for_highcharts_text ($value) {
	return _encode_for_inline_js(encode_entities($value // '', '<>&"'));
}
```

Apply this helper to **every dynamic text value**, not just the user-supplied graph
title. That includes:

- chart title and subtitle;
- axis titles, units and axis title + unit combinations;
- `categories` labels (including interval labels generated on the server);
- series names and legend titles;
- tooltip titles, units and `headerFormat` fragments;
- translated labels such as `lang(...)` and `$Lang{...}{$lc}` values.

The same two-layer issue applies to HTML tooltips: the scatter plot tooltip uses
`useHTML: true` and inserts `this.point.product_name` into HTML, so `product_name` is
HTML-escaped before the point data is JSON encoded. `img` is intentional HTML generated by
`display_image()` and stays untouched:

```perl
$data{product_name}
	= defined $product_ref->{product_name}
	? encode_entities($product_ref->{product_name}, '<>&"')
	: undef;
# ...
$series{$seriesid} .= _escape_inline_js($json_utf8->encode(\%data)) . ',';
```

## Validation is separate from escaping

Escaping protects output contexts; it does not make an untrusted value valid input, and it
does not protect against values being interpreted before they reach an output. Graph axis
fields are therefore validated with an allow-list before any MongoDB query:

- `is_valid_search_graph_field()` in `Display.pm` accepts only known field shapes and
  rejects whitespace, angle brackets and quotes in folksonomy properties, and rejects
  unexpected characters in direct fields / packaging fields.
- `validate_graph_axes()` checks the required X axis and optional Y axis and returns a
  plain-text message.
- `search_and_graph_products()` performs the validation at the library boundary, so every
  caller is protected, not only `cgi/search.pl`. On error it logs the raw input and
  returns an escaped HTML alert instead of running a query or dying with a 500 error.
- Downstream helpers (`get_search_field_path_components()`, `get_search_field_title_and_details()`,
  `display_histogram()`) also treat missing/invalid fields as empty (`// ''`, empty path)
  so they do not warn or build bogus MongoDB paths when called directly.

Keep validation error messages as plain text in the function's return value. Escape them at
each output site, as described in the POD of `validate_graph_axes()`.

## End-to-end example: search graph and map titles

The search graph/map flow now demonstrates all of these rules together:

1. `cgi/search.pl` reads the raw title and keeps it raw for the query string and the
   search form:
   ```perl
   my $graph_ref = {graph_title => decode utf8 => (single_param("graph_title") // '')};
   my $map_title = decode utf8 => (single_param("map_title") // '');
   ```
2. The search form re-displays the raw value in an HTML attribute with `| html`.
3. The share button escapes the composed title for its HTML `title` attribute with
   `escapeHTML($request_ref->{title})`.
4. The inline Highcharts scripts encode the title and all other dynamic chart text with
   `_encode_for_highcharts_text(...)`; product point data is JSON encoded and passed
   through `_escape_inline_js(...)`.
5. The validation message returned by `validate_graph_axes()` is HTML-escaped with
   `encode_entities()` before being placed in the alert box.

Do not solve a new escaping bug by adding another `remove_tags_and_quote()` or
`escape_single_quote_and_newlines()` call. Find the exact output context and escape there.

## Testing escaping

Escaping changes need both encoder-level unit tests and end-to-end tests of the rendered
response.

Existing tests to extend:

- `tests/unit/display.t` tests the helpers directly:
  - `_encode_for_inline_js('</script>')` returns `"\u003c/script>"`;
  - `_encode_for_inline_js('it\'s "quoted"')` returns `"it's \"quoted\""`;
  - `_encode_for_highcharts_text('fat<salt')` returns `"fat&lt;salt"`;
  - `_encode_for_highcharts_text('</script><script>alert(1)</script>')` returns
    `"&lt;/script&gt;&lt;script&gt;alert(1)&lt;/script&gt;"`;
  - `_encode_for_highcharts_text('A & B "quoted" it\'s')` returns
    `"A &amp; B &quot;quoted&quot; it's"`.
- `tests/integration/web_html.t` tests actual requests, for example:
  - a graph title containing markup:
    `graph_title=fat%3Csalt%20%26%20pepper` — must render literally as
    `fat<salt & pepper`, not drop the part after `<`;
  - a script-closing graph title:
    `graph_title=%3C%2Fscript%3E%3Cscript%3Ealert(1)%3C%2Fscript%3E` — must stay inside the
    JS string and must not close the `<script>` element;
  - a map title trying to break out of an attribute:
    `map_title=%22%3E%3Cimg%20src%3Dx%20onerror%3Dalert(1)%3E`;
  - a graph request with no axis: `axis_x` missing, expecting the friendly validation
    alert rather than a 500 error.

Run the tests and regenerate expected results with the Makefile targets described in
`AGENTS.md` / `docs/dev/how-to-write-and-run-tests.md`:

```bash
make test-unit test=display.t
make test-int test=web_html.t
make test-int test="web_html.t :: --update-expected-results"  # after an intentional output change
```

Always inspect the regenerated HTML/JS diff: it should show the literal text preserved,
entities in the HTML context, and no unescaped `<` inside inline scripts.

## Review checklist

- [ ] The value is kept raw until the output (no escaping/filtering at input or in business logic).
- [ ] No new `remove_tags_and_quote()` call at input; legacy call sites are not copied.
- [ ] Every output format and context has its own escape: HTML text, HTML attribute,
      inline script, Highcharts text, HTML tooltip, URL, JSON, XML.
- [ ] Template Toolkit output uses `| html` explicitly where the context is HTML.
- [ ] Inline JavaScript uses JSON encoding plus `<` -> `\u003c`, not string interpolation
      into quotes.
- [ ] Highcharts text uses `_encode_for_highcharts_text()` for all dynamic text, including
      translations, categories, series names and tooltip fragments.
- [ ] `useHTML: true` tooltip fields are HTML-escaped before being JSON encoded.
- [ ] Error messages returned as plain text are escaped at the display site.
- [ ] Validation uses an allow-list at the library boundary and is covered by tests.
- [ ] Tests include markup (`<`, `&`, `"`), `</script>` and an attribute-breakout payload,
      and the expected output was reviewed.
