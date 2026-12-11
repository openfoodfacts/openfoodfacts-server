# Explanation of FoodEx2 mappings

[FoodEx2](https://www.efsa.europa.eu/en/data/data-standardisation) is the food classification
and description system of EFSA (European Food Safety Authority).
Open Food Facts maps some of its taxonomies to FoodEx2, using the
FoodEx2 MTX catalogue 17.0 (2026-01-30), © EFSA, reused under CC BY 4.0.
The mappings are used, for instance, to link products and ingredients to datasets that are indexed by FoodEx2 codes
(e.g. life-cycle inventory data used to estimate the environmental impact of ingredients).

## FoodEx2 codes in a nutshell

A FoodEx2 code is made of:

- a **base term** (e.g. `A015H` Peanuts), from the food hierarchies,
- zero or more **facets**, each written as `<facet group>.<term code>` (e.g. `F28.A07GY` for Process = Roasting),
  joined to the base term with `#` and to each other with `$`.

Roasted peanuts are `A015H#F28.A07GY`.

Some base terms already carry **implicit facets**: they are part of the meaning of the term.
For instance `A02KF` Smoked salmon has the implicit facet `F28.A07JV` (Smoking).

## Where the mappings are stored

| Taxonomy | Properties | Content |
| --- | --- | --- |
| `taxonomies/food/categories.txt` | `foodex2_code:en`, `foodex2_implicit_facets:en`, `foodex2_extended_name:en`... | FoodEx2 base term of the category |
| `taxonomies/ingredients_processing.txt` | `foodex2_process:en`, `foodex2_physical_state:en`, `foodex2_part_nature:en`, `foodex2_qualitative_info:en` | FoodEx2 facet terms that describe the processing |

### Facet properties of ingredients processing

There is one property per FoodEx2 facet group:

| Property | FoodEx2 facet group | Example |
| --- | --- | --- |
| `foodex2_process:en` | F28 Process | `en:roasted`: `A07GY` (Roasting) |
| `foodex2_physical_state:en` | F03 Physical-state | `en:powder`: `A06JD` (Powder) |
| `foodex2_part_nature:en` | F02 Part-nature | `en:peel`: `A067G` (Fruit peel) |
| `foodex2_qualitative_info:en` | F10 Qualitative-info | `en:salted`: `A0CJK` (With added salt) |

Other facet groups (e.g. `foodex2_fat_content:en` for F07, `foodex2_extent_of_cooking:en` for F17)
can be added with the same naming scheme when an entry needs them.

Rules:

- Values are bare FoodEx2 term codes: no `F28.` prefix, no compound `F28.A07KF$F33.A0C1T` strings.
  This keeps the values easy to search and to cross-reference with the FoodEx2 catalogue.
- Several codes of the same group are separated by commas, e.g. `foodex2_process:en: A0C6N, A07KF` (pulping + concentration).
- Only entries whose meaning clearly matches a FoodEx2 term are mapped. Generic or ambiguous entries are left unmapped.
- Values are set explicitly on each entry and should be read with `get_property()`, not `get_inherited_property()`:
  some entries have parents whose facets do not all apply (e.g. `en:concentrated or powder` is a child of both
  `en:concentrated` and `en:powder`).
- An entry that merges several distinct FoodEx2 processes (e.g. "roasted" and "baked") must be split before it is mapped.

## Intended use: the FoodEx2 code of a parsed ingredient

The ingredients parser splits an ingredient that is not in the ingredients taxonomy into a known ingredient
and processing entries. For instance "roasted peanuts" becomes `en:peanut` with processing `en:roasted`.

The full FoodEx2 code of a parsed ingredient is:

1. the `foodex2_code` of the ingredient (the base term),
2. plus the facets of each of its processing entries (`foodex2_process` → `F28.<code>`, `foodex2_physical_state` → `F03.<code>`...),
3. minus the facets that are already implicit facets of the base term.

Example: "smoked salmon", if parsed as `en:salmon` + `en:smoked`, gives `<salmon code>#F28.A07JV`.
But if the ingredient is `en:smoked-salmon`, mapped to `A02KF` Smoked salmon, the implicit facets of `A02KF`
already contain `F28.A07JV`, so nothing is added and the full code is just `A02KF`.

The full code is **computed, not stored**: it depends on the ingredient, on its processing, and on the FoodEx2 version.
Storing it on each ingredient would duplicate information and would go stale when one of the mappings changes.

A `foodex2_process:en` property on an ingredients taxonomy entry is only a rare override, for ingredients whose name
implies a process that the parser cannot see (because the name is a single ingredient entry).

## Caveats

- FoodEx2 itself is not always consistent: roasted coffee terms (e.g. `A03GL` Coffee beans, roasted) have the
  implicit facet `F28.A07HC` Toasting, not `F28.A07GY` Roasting. When removing implicit facets, consumers may want
  to treat Roasting and Toasting as equivalent.
- Some processing entries still merge several FoodEx2 terms in their synonyms (e.g. "grilled" and "grillé", which
  in French often means roasted for nuts). They are listed in the pull requests that add the mappings, and should
  be split before their mapping is refined.
