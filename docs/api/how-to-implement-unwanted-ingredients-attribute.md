# How to implement the unwanted ingredients attribute

This guide explains how to use the `attribute_unwanted_ingredients_tags` parameter to flag unwanted ingredients in product read and search requests.

## Getting ingredient suggestions

To help users identify ingredients to flag as unwanted, you can use the **Taxonomies or Suggestions APIs** to get ingredient suggestions:

1. **Browse ingredients taxonomy**: Use the ingredients taxonomy to help users discover ingredient tags
   - Endpoint: `https://world.openfoodfacts.org/data/taxonomies/ingredients.json`
   - Or search for specific ingredients via the API

2. **Autocomplete ingredient search**: Help users find canonical ingredient tags by name
   - Use the taxonomy search to find ingredients by their common names in different languages

## Example usage

**Example 1: Checking a product for unwanted ingredients (Food)**

```bash
# Check if a product contains garlic or kiwi
curl "https://world.openfoodfacts.org/api/v3/product/3017620422003?fields=attribute_groups&attribute_unwanted_ingredients_tags=en:garlic,en:kiwi"
```

**Example 2: Checking cosmetic products for unwanted ingredients**

```bash
# Check a cosmetic product on Open Beauty Facts
curl "https://world.openbeautyfacts.org/api/v3/product/3600550448000?fields=attribute_groups&attribute_unwanted_ingredients_tags=en:parabens,en:sulfates"
```

**Example 3: Using cookies for persistent preferences**

```bash
# Set a cookie with unwanted ingredients
curl -b "attribute_unwanted_ingredients_tags=en:garlic,en:palm-oil" \
  "https://world.openfoodfacts.org/api/v3/product/3017620422003?fields=attribute_groups"
```

## Understanding the response

When unwanted ingredients are specified, the API will return an `unwanted_ingredients` attribute in the response with:
- **status**: "known", "unknown", or "not-applicable"
- **match**:
  - `0`: At least one unwanted ingredient is present
  - `100`: None of the unwanted ingredients are present
- **title**: Human-readable title (e.g., "Contains unwanted ingredients" or "No unwanted ingredients")
- **description_short**: List of found unwanted ingredients or confirmation message
- **description**: Detailed explanation with the list of ingredients checked

Example response when unwanted ingredient is found:
```json
{
  "id": "unwanted_ingredients",
  "name": "Unwanted ingredients",
  "status": "known",
  "match": 0,
  "title": "Contains unwanted ingredients",
  "description_short": "Garlic",
  "description": "Unwanted ingredients: Garlic",
  "icon_url": "https://static.openfoodfacts.org/images/attributes/dist/contains-unwanted-ingredients.svg"
}
```

Example response when no unwanted ingredients are found:
```json
{
  "id": "unwanted_ingredients",
  "name": "Unwanted ingredients",
  "status": "known",
  "match": 100,
  "title": "No unwanted ingredients",
  "description_short": "We did not detect the following ingredients: Garlic, Kiwi",
  "icon_url": "https://static.openfoodfacts.org/images/attributes/dist/no-unwanted-ingredients.svg"
}
```

## Platform-specific considerations

**For Open Food Facts (food products):**
- Common use cases include dietary restrictions (e.g., avoiding allergens, specific ingredients for religious reasons)
- Ingredients are matched against the ingredients taxonomy which includes common food ingredients

**For Open Beauty Facts (cosmetic products):**
- Common use cases include avoiding controversial cosmetic ingredients (e.g., parabens, sulfates, certain preservatives)
- Ingredients are matched against the cosmetic ingredients taxonomy

**For both platforms:**
- The feature requires that products have a complete ingredients list
- Unknown or unparsed ingredients may affect the accuracy of the detection
- If too many ingredients are unknown (>10% of total), the status will remain "unknown"
