# Catalog tools

The app ships a pre-built recipe catalog in `assets/db/catalog.db`. The app
copies it into the device database with `lib/data/catalog_loader.dart`, so the
library is searchable offline and no network is needed.

## Files

| Path | What it is |
| --- | --- |
| `catalog_src/ingredients.json` | 128 canonical ingredients with nutrition per 100 g, cost per unit, storage, shelf life, aisle and aliases. |
| `catalog_src/components.json` | 30 cook-once components (roast chicken, grains, sauces, pulled pork) used by batch prep. |
| `catalog_src/sources.json` | Recipe and food-safety sources. |
| `catalog_src/recipes.json` | 600 generated recipes. Every recipe text is original to Dinner Deck. |
| `gen_catalog_recipes.py` | Writes `recipes.json` from 15 template families. |
| `build_catalog.py` | Validates the sources and writes `assets/db/catalog.db`. |

## Rebuild

```bash
python3 tool/gen_catalog_recipes.py      # only when a family or ingredient changes
python3 tool/build_catalog.py            # validate and write assets/db/catalog.db
python3 tool/build_catalog.py --verify   # check the built file matches the sources
```

`build_catalog.py` stops with a non-zero exit code on:

- duplicate ids or recipe titles
- a recipe that points at an unknown ingredient, component or source
- a unit that cannot be converted to the ingredient's canonical unit
- nutrition, cost, density or shelf-life values outside a sane range
- a missing image file, a non-https image URL, or an empty step list
- fewer than 600 recipes, or fewer than 40% of recipes linked to a component

## Photos

The 25 starter photos in `assets/images/` are Wikimedia Commons files. Each one
now also has a WebP copy for the catalog. The 25 JPEG to WebP conversions cut
the image folder from 4.16 MB to 1.62 MB (61% smaller). Both files keep the same
author and license, listed in `assets/credits/photo_credits.json` and
`PHOTO_CREDITS.md`.

Catalog recipes use a WebP photo from the same family (for example every wrap
uses the wrap photo). These photos are illustrative, not a picture of the exact
dish.

The JPEG originals are still used by the 25 seeded recipes in
`lib/data/seed_data.dart`. Remove them only after those references change.

## App wiring

`CatalogLoader.syncIfNeeded(db)` runs once when the bundled catalog version is
newer than `catalog_meta.catalog_version`. It copies rows with `ATTACH`, keeps
`is_user_created = 1` recipes untouched, rebuilds the FTS5 index and does not
delete plans, stock or prepared lots.

`assets/db/` must be declared in `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/db/
```
