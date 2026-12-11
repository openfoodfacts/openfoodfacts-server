# Ecobalyse food2 packaging entries: issues to report to Ecobalyse

Date: 2026-12-01. Data: `processes_packaging_food2.json` (296 per-item food2 packaging entries).
Note: this list was prepared with the help of AI (Claude Code, Claude Opus 5.5).

Open Food Facts selects one Ecobalyse packaging entry per product, based on the food category, the
material, the shape and the quantity parsed from the entries. The entries below have a `displayName`
that does not match their `activityName`, and the activity is what gives the impacts.
Until they are fixed in Ecobalyse, they are corrected in `packaging_entries_overrides.tsv`.

| Ecobalyse id | displayName | activityName | Issue |
|---|---|---|---|
| 5a4135e0-ac80-45b9-8319-d71596704c87 | Sachet en plastique (PE) pour dessert pour bébés - 340g - Proxy | Baby biscuits and cereals, 340g, Proxy Pack, Rigid plastic, other than bottles | Not a bag and not a dessert: rigid plastic for baby biscuits and cereals |
| 07eec62f-92b6-439b-931b-1fc9ca492583 | Pot en plastique (PP) pour fromage végétal - 125g - Proxy | Plant based spread, 500g, Proxy Pack, Glass | Display names of the 2 entries are swapped |
| 9645360c-d481-42ec-9217-916fc3672e28 | Pot en verre pour tartinade végétale - 500g - Proxy | Plant-based cheese, 125g, Proxy Pack, Rigid plastic, other than bottles | Display names of the 2 entries are swapped |
| 954ca15f-e1ba-4317-b107-64b2dad9640d | Bouteille en acier pour sirop - 500g - Proxy | Sirop, 500g, Proxy Pack, Rigid plastic, other than bottles | Plastic, not steel |
| 9 entries, e.g. 4f441c18-5f86-4a6b-945d-d559ac0780d3 | Sachet en papier pour farine - 1000g - Proxy (and baguette, sucre, biscotte, aide culinaire, cornet de glace…) | …, Proxy Pack, Cardboard | Paper bags modelled with a cardboard activity. Is this intended? |

Other remarks on the data:

- The `packaging_type:*` categories are coarse. Bricks, films, drink cans and tubes have no type,
  multipacks of bricks or pots are `packet`, steel and aluminium cans are `box`, and plastic pots
  (yogurt, cream) are `jar`. A more detailed shape would make the entries easier to match.
- Bottle quantities are in L or cL (e.g. "0,5L", "75cl") while all other entries are in g.
