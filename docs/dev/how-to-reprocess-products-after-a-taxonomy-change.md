# How to reprocess products after a taxonomy change

The tags of a taxonomized field (`brands_tags`, `categories_tags`, `labels_tags`, etc.) are computed when the field is
changed. A value that matches no taxonomy entry is stored as it was entered, with its language prefix: the brand
"Twix" gives `xx:Twix`.

When a matching entry is added to the taxonomy later (e.g. `xx: Twix` in `taxonomies/brands.txt`, with the canonical
tag `xx:twix`), searches and facets look for the canonical tag, but existing products keep `xx:Twix` until their field
is computed again. They then don't match a search for the brand, and they are not excluded by a "does not contain"
search either ([#14198](https://github.com/openfoodfacts/openfoodfacts-server/issues/14198)).

This runbook reprocesses those products after a taxonomy change is deployed.

## 1. List the tags and the products

```bash
./scripts/find_unrecognized_tags_now_in_taxonomy.pl --tagtype brands --codes-output brands_codes.txt \
    | tee brands_tags.tsv
```

- `brands_tags.tsv`: one line per tag that now matches a taxonomy entry, tab separated: tag type, tag in the products,
  canonical tag, number of products. Check that the canonical tags are the expected entries.
- `brands_codes.txt`: the codes of the products that have at least one of those tags.

`--tagtype` can be repeated (e.g. `--tagtype brands --tagtype labels`). The script only reads MongoDB.

## 2. Reprocess the products

On the production server, as the `off` user, in `/srv/off`:

```bash
./scripts/update_all_products.pl --query-codes-from-file brands_codes.txt --fields brands \
    --key taxonomy_brands_20261208 2>&1 | tee taxonomy_brands_20261208.log
```

- `--fields brands` computes the brands tags again. For fields that other computations depend on (e.g. categories,
  labels), also add `--analyze-and-enrich-product-data`.
- `--key` records the run in `update_key`, so an interrupted run can be resumed with the same command.

To reprocess the products of a single tag, the `!` suffix queries the tag as stored, without canonicalizing it:

```bash
./scripts/update_all_products.pl --query 'brands_tags=xx:Twix!' --fields brands
```

## 3. Check

Run step 1 again: the tags that were reprocessed are no longer listed.
