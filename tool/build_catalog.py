#!/usr/bin/env python3
"""Validate tool/catalog_src and compile assets/db/catalog.db.

The app ships this SQLite file and copies catalog rows into its own database
with lib/data/catalog_loader.dart. Nothing here needs a network.

    python3 tool/build_catalog.py            # validate and build
    python3 tool/build_catalog.py --verify   # check catalog.db matches sources

Exit code is non-zero on any validation error.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import sqlite3
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(HERE, "catalog_src")
OUT = os.path.join(ROOT, "assets", "db", "catalog.db")

MIN_RECIPES = 600
MIN_COMPONENT_SHARE = 0.40
REQUIRED_INGREDIENT_UNITS = {
    "gram", "kilogram", "milliliter", "liter", "teaspoon", "tablespoon",
    "cup", "piece", "clove", "can", "bunch", "slice", "pinch", "wrap",
    "portion",
}

errors: list[str] = []
warnings: list[str] = []


def fail(message: str) -> None:
    errors.append(message)


def load(name: str):
    path = os.path.join(SRC, name)
    if not os.path.exists(path):
        fail(f"missing source file {path}")
        return []
    with open(path) as fh:
        try:
            return json.load(fh)
        except json.JSONDecodeError as exc:
            fail(f"{name} is not valid JSON: {exc}")
            return []


def check_duplicates(kind: str, rows: list[dict]) -> None:
    seen = set()
    for row in rows:
        rid = row.get("id")
        if not rid:
            fail(f"{kind}: entry without id: {row.get('name')!r}")
            continue
        if rid in seen:
            fail(f"{kind}: duplicate id {rid}")
        seen.add(rid)


def validate(ingredients, components, sources, recipes) -> None:
    check_duplicates("ingredient", ingredients)
    check_duplicates("component", components)
    check_duplicates("source", sources)
    check_duplicates("recipe", recipes)

    ing_by_id = {i["id"]: i for i in ingredients}
    comp_ids = {c["id"] for c in components}
    source_ids = {s["id"] for s in sources}

    for ing in ingredients:
        unit = ing.get("canonical_unit")
        if unit not in REQUIRED_INGREDIENT_UNITS:
            fail(f"ingredient {ing['id']}: bad canonical unit {unit!r}")
        if not ing.get("name"):
            fail(f"ingredient {ing['id']}: no name")
        kcal = ing.get("kcal_per_100g")
        if kcal is None:
            warnings.append(f"ingredient {ing['id']}: no kcal data")
        elif not 0 <= kcal <= 900:
            fail(f"ingredient {ing['id']}: kcal per 100 is out of range ({kcal})")
        for field in ("protein_g_per_100g", "carbs_g_per_100g", "fat_g_per_100g", "fiber_g_per_100g"):
            value = ing.get(field)
            if value is not None and not 0 <= value <= 100:
                fail(f"ingredient {ing['id']}: {field} is out of range ({value})")
        cost = ing.get("est_cost_per_unit")
        if cost is not None and not 0 <= cost <= 60:
            fail(f"ingredient {ing['id']}: cost per unit is out of range ({cost})")
        density = ing.get("density_g_per_ml")
        if density is not None and not 0.2 <= density <= 2.0:
            fail(f"ingredient {ing['id']}: density is out of range ({density})")
        shelf = ing.get("default_shelf_life_days")
        if shelf is not None and not 0 <= shelf <= 1095:
            fail(f"ingredient {ing['id']}: shelf life is out of range ({shelf})")
        if ing.get("default_storage") not in ("pantry", "fridge", "freezer"):
            fail(f"ingredient {ing['id']}: bad storage {ing.get('default_storage')!r}")
        for alias in ing.get("aliases", []):
            if not alias.strip():
                fail(f"ingredient {ing['id']}: empty alias")
            if alias.lower() == ing["name"].lower():
                warnings.append(f"ingredient {ing['id']}: alias repeats the name")

    aliases_seen: dict[str, str] = {}
    for ing in ingredients:
        for alias in [ing["name"], *ing.get("aliases", [])]:
            key = alias.strip().lower()
            if key in aliases_seen and aliases_seen[key] != ing["id"]:
                fail(f"alias {alias!r} is used by {aliases_seen[key]} and {ing['id']}")
            aliases_seen[key] = ing["id"]

    for comp in components:
        if comp.get("unit") not in REQUIRED_INGREDIENT_UNITS:
            fail(f"component {comp['id']}: bad unit {comp.get('unit')!r}")
        if not comp.get("steps"):
            fail(f"component {comp['id']}: no steps")
        if comp.get("safety_source_id") not in source_ids:
            fail(f"component {comp['id']}: unknown safety source")
        # A component lists what it is made of, per 100 g or 100 ml finished.
        # Nutrition and cost for any recipe that uses it come from this list.
        if not comp.get("ingredients"):
            fail(f"component {comp['id']}: no ingredients")
        seen_comp_ing: set[str] = set()
        for item in comp.get("ingredients", []):
            iid = item.get("ingredient_id")
            ing = ing_by_id.get(iid)
            if ing is None:
                fail(f"component {comp['id']}: unknown ingredient {iid!r}")
                continue
            if iid in seen_comp_ing:
                fail(f"component {comp['id']}: repeated ingredient {iid}")
            seen_comp_ing.add(iid)
            unit = item.get("unit")
            if unit not in REQUIRED_INGREDIENT_UNITS:
                fail(f"component {comp['id']}: bad unit {unit!r} for {iid}")
                continue
            if not convert_factor(ing, unit):
                fail(f"component {comp['id']}: no conversion for {iid} in {unit}")
            qty = item.get("quantity")
            if not isinstance(qty, (int, float)) or qty <= 0:
                fail(f"component {comp['id']}: bad quantity for {iid} ({qty!r})")

    titles = set()
    component_linked = 0
    for recipe in recipes:
        rid = recipe["id"]
        if not recipe.get("title"):
            fail(f"recipe {rid}: no title")
        title_key = recipe["title"].strip().lower()
        if title_key in titles:
            fail(f"recipe {rid}: duplicate title {recipe['title']!r}")
        titles.add(title_key)
        if recipe.get("source_id") not in source_ids:
            fail(f"recipe {rid}: unknown source {recipe.get('source_id')!r}")
        if not recipe.get("steps"):
            fail(f"recipe {rid}: no steps")
        if len(recipe.get("steps", [])) < 3:
            warnings.append(f"recipe {rid}: fewer than three steps")
        for field in ("prep_minutes", "cook_minutes", "base_servings"):
            value = recipe.get(field)
            if not isinstance(value, int) or value < 0:
                fail(f"recipe {rid}: bad {field} ({value!r})")
        if recipe.get("base_servings", 0) < 1:
            fail(f"recipe {rid}: servings must be at least 1")
        if not recipe.get("ingredients"):
            fail(f"recipe {rid}: no ingredients")
        for item in recipe.get("ingredients", []):
            iid = item.get("ingredient_id")
            ing = ing_by_id.get(iid)
            if ing is None:
                fail(f"recipe {rid}: unknown ingredient {iid!r}")
                continue
            unit = item.get("unit")
            if unit not in REQUIRED_INGREDIENT_UNITS:
                fail(f"recipe {rid}: bad unit {unit!r} for {iid}")
                continue
            if not convert_factor(ing, unit):
                fail(f"recipe {rid}: no conversion for {iid} in {unit}")
            qty = item.get("quantity")
            if not isinstance(qty, (int, float)) or qty <= 0:
                fail(f"recipe {rid}: bad quantity for {iid} ({qty!r})")
            if unit in ("gram", "milliliter", "teaspoon", "tablespoon", "cup") and qty > 5000:
                warnings.append(f"recipe {rid}: large quantity {qty} {unit} of {iid}")
        for use in recipe.get("components", []):
            cid = use.get("component_id")
            if cid not in comp_ids:
                fail(f"recipe {rid}: unknown component {cid!r}")
            if not use.get("quantity_per_serving", 0) > 0:
                fail(f"recipe {rid}: component {cid} has no quantity")
        if recipe.get("components"):
            component_linked += 1
        photo = recipe.get("image_asset") or ""
        if photo:
            if not os.path.exists(os.path.join(ROOT, photo)):
                fail(f"recipe {rid}: image asset not found {photo}")
        url = recipe.get("image_url")
        if url and not url.startswith("https://"):
            fail(f"recipe {rid}: image_url must be https")

    if len(recipes) < MIN_RECIPES:
        fail(f"only {len(recipes)} recipes, need at least {MIN_RECIPES}")
    if recipes and component_linked / len(recipes) < MIN_COMPONENT_SHARE:
        fail(
            f"only {component_linked}/{len(recipes)} recipes link a component "
            f"({component_linked / len(recipes) * 100:.0f}%), need "
            f"{MIN_COMPONENT_SHARE * 100:.0f}%"
        )


def convert_factor(ing: dict, unit: str) -> float | None:
    """Return the factor from `unit` to the ingredient's canonical unit.

    Count units only convert when the ingredient declares an equivalent, or
    when they are the canonical unit itself.
    """
    canonical = ing["canonical_unit"]
    if unit == canonical:
        return 1.0
    dimensions = {
        "mass": {"gram": 1, "kilogram": 1000},
        "volume": {"milliliter": 1, "liter": 1000, "teaspoon": 5, "tablespoon": 15, "cup": 240},
    }
    for dimension, units in dimensions.items():
        if unit in units:
            unit_dim = dimension
            break
    else:
        unit_dim = "count"
    if canonical in dimensions["mass"]:
        canonical_dim = "mass"
    elif canonical in dimensions["volume"]:
        canonical_dim = "volume"
    else:
        canonical_dim = "count"
    if unit_dim == canonical_dim and unit_dim != "count":
        return dimensions[unit_dim][unit] / dimensions[canonical_dim][canonical]
    equivalents = ing.get("unit_equivalents") or {}
    if unit in equivalents:
        return float(equivalents[unit])
    density = ing.get("density_g_per_ml")
    if density and unit_dim in ("mass", "volume") and canonical_dim in ("mass", "volume"):
        # Reviewed density allows mass <-> volume conversion.
        grams_per_unit = dimensions["mass"].get(unit) if unit_dim == "mass" else dimensions["volume"].get(unit)
        grams_per_unit = grams_per_unit or 1
        if unit_dim == "volume":
            grams = grams_per_unit * density
        else:
            grams = grams_per_unit
        if canonical_dim == "mass":
            return grams / dimensions["mass"][canonical]
        return grams / density / dimensions["volume"][canonical]
    return None


SCHEMA = """
PRAGMA journal_mode = OFF;
CREATE TABLE sources (
  id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL DEFAULT '',
  license TEXT NOT NULL DEFAULT '', license_url TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT ''
);
CREATE TABLE ingredients (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, category TEXT NOT NULL,
  canonical_unit TEXT NOT NULL, aliases TEXT NOT NULL DEFAULT '[]',
  allergen_tags TEXT NOT NULL DEFAULT '[]', density_g_per_ml REAL,
  package_size REAL, package_unit TEXT, unit_equivalents TEXT NOT NULL DEFAULT '{}',
  storage_tip TEXT, kcal_per_100g REAL, protein_g_per_100g REAL,
  carbs_g_per_100g REAL, fat_g_per_100g REAL, fiber_g_per_100g REAL,
  est_cost_per_unit REAL, barcode TEXT,
  default_storage TEXT DEFAULT 'pantry', default_shelf_life_days INTEGER,
  aisle_order INTEGER DEFAULT 50
);
CREATE TABLE ingredient_aliases (
  alias TEXT PRIMARY KEY COLLATE NOCASE, ingredient_id TEXT NOT NULL
);
CREATE TABLE components (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
  equipment TEXT NOT NULL DEFAULT '[]', prep_minutes INTEGER NOT NULL DEFAULT 20,
  unit TEXT NOT NULL, steps TEXT NOT NULL DEFAULT '[]',
  storage_guidance TEXT NOT NULL DEFAULT '', safety_source_id TEXT NOT NULL DEFAULT '',
  timer_minutes INTEGER
);
CREATE TABLE component_ingredients (
  component_id TEXT NOT NULL, ingredient_id TEXT NOT NULL,
  quantity REAL NOT NULL, unit TEXT NOT NULL,
  PRIMARY KEY (component_id, ingredient_id)
);
CREATE TABLE recipes (
  id TEXT PRIMARY KEY, title TEXT NOT NULL, subtitle TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '', cuisine TEXT NOT NULL DEFAULT '',
  image_asset TEXT NOT NULL, prep_minutes INTEGER NOT NULL, cook_minutes INTEGER NOT NULL,
  base_servings INTEGER NOT NULL, difficulty TEXT NOT NULL DEFAULT 'easy',
  cost_tier TEXT NOT NULL DEFAULT 'moderate', meal_types TEXT NOT NULL DEFAULT '["dinner"]',
  tags TEXT NOT NULL DEFAULT '[]', diet_tags TEXT NOT NULL DEFAULT '[]',
  allergen_tags TEXT NOT NULL DEFAULT '[]', equipment TEXT NOT NULL DEFAULT '[]',
  steps TEXT NOT NULL DEFAULT '[]', source_id TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '', is_user_created INTEGER NOT NULL DEFAULT 0,
  created_at TEXT, updated_at TEXT, image_url TEXT,
  catalog_version INTEGER DEFAULT 1, rating INTEGER,
  cook_count INTEGER NOT NULL DEFAULT 0, last_cooked_at TEXT
);
CREATE TABLE recipe_ingredients (
  id INTEGER PRIMARY KEY AUTOINCREMENT, recipe_id TEXT NOT NULL,
  ingredient_id TEXT NOT NULL, quantity REAL NOT NULL, unit TEXT NOT NULL,
  note TEXT, optional INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE recipe_components (
  recipe_id TEXT NOT NULL, component_id TEXT NOT NULL,
  quantity_per_serving REAL NOT NULL, unit TEXT NOT NULL,
  PRIMARY KEY (recipe_id, component_id)
);
CREATE TABLE catalog_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE INDEX idx_catalog_recipes_cuisine ON recipes(cuisine, difficulty, cost_tier);
CREATE INDEX idx_catalog_recipe_components ON recipe_components(component_id);
CREATE VIRTUAL TABLE recipes_fts USING fts5(
  recipe_id UNINDEXED, title, subtitle, description, cuisine, tags, diet_tags,
  steps, ingredients_text, tokenize='porter unicode61'
);
"""


def build(ingredients, components, sources, recipes) -> int:
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    if os.path.exists(OUT):
        os.remove(OUT)
    con = sqlite3.connect(OUT)
    con.executescript(SCHEMA)

    for s in sources:
        con.execute(
            "INSERT INTO sources VALUES (?,?,?,?,?,?,?)",
            (s["id"], s["title"], s.get("author", ""), s.get("license", ""),
             s.get("license_url", ""), s.get("url", ""), s.get("notes", "")),
        )
    for i in ingredients:
        con.execute(
            """INSERT INTO ingredients (
                 id, name, category, canonical_unit, aliases, allergen_tags,
                 density_g_per_ml, package_size, package_unit, unit_equivalents,
                 storage_tip, kcal_per_100g, protein_g_per_100g, carbs_g_per_100g,
                 fat_g_per_100g, fiber_g_per_100g, est_cost_per_unit, barcode,
                 default_storage, default_shelf_life_days, aisle_order)
               VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
            (
                i["id"], i["name"], i["category"], i["canonical_unit"],
                json.dumps(i.get("aliases", [])), json.dumps(i.get("allergen_tags", [])),
                i.get("density_g_per_ml"), i.get("package_size"), i.get("package_unit"),
                json.dumps(i.get("unit_equivalents", {})), i.get("storage_tip", ""),
                i.get("kcal_per_100g"), i.get("protein_g_per_100g"),
                i.get("carbs_g_per_100g"), i.get("fat_g_per_100g"),
                i.get("fiber_g_per_100g"), i.get("est_cost_per_unit"), i.get("barcode"),
                i.get("default_storage", "pantry"), i.get("default_shelf_life_days"),
                i.get("aisle_order", 50),
            ),
        )
        for alias in [i["name"], *i.get("aliases", [])]:
            con.execute(
                "INSERT OR IGNORE INTO ingredient_aliases VALUES (?,?)",
                (alias.strip(), i["id"]),
            )
    for c in components:
        con.execute(
            """INSERT INTO components (
                 id, name, description, equipment, prep_minutes, unit, steps,
                 storage_guidance, safety_source_id, timer_minutes)
               VALUES (?,?,?,?,?,?,?,?,?,?)""",
            (
                c["id"], c["name"], c.get("description", ""),
                json.dumps(c.get("equipment", [])), c.get("prep_minutes", 20),
                c["unit"], json.dumps(c.get("steps", [])),
                c.get("storage_guidance", ""), c.get("safety_source_id", ""),
                c.get("timer_minutes"),
            ),
        )
        for item in c.get("ingredients", []):
            con.execute(
                "INSERT INTO component_ingredients VALUES (?,?,?,?)",
                (c["id"], item["ingredient_id"], item["quantity"], item["unit"]),
            )
    now = dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()
    for r in recipes:
        con.execute(
            """INSERT INTO recipes (
                 id, title, subtitle, description, cuisine, image_asset,
                 prep_minutes, cook_minutes, base_servings, difficulty, cost_tier,
                 meal_types, tags, diet_tags, allergen_tags, equipment, steps,
                 source_id, notes, is_user_created, created_at, updated_at,
                 image_url, catalog_version, rating, cook_count, last_cooked_at)
               VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
            (
                r["id"], r["title"], r.get("subtitle", ""), r.get("description", ""),
                r.get("cuisine", ""), r.get("image_asset", ""), r["prep_minutes"],
                r["cook_minutes"], r["base_servings"], r.get("difficulty", "easy"),
                r.get("cost_tier", "moderate"), json.dumps(r.get("meal_types", [])),
                json.dumps(r.get("tags", [])), json.dumps(r.get("diet_tags", [])),
                json.dumps(r.get("allergen_tags", [])), json.dumps(r.get("equipment", [])),
                json.dumps(r.get("steps", [])), r.get("source_id", "src-dinner-deck"),
                r.get("notes", ""), 0, now, now, r.get("image_url"),
                r.get("catalog_version", 1), r.get("rating"), 0, None,
            ),
        )
        for item in r.get("ingredients", []):
            con.execute(
                """INSERT INTO recipe_ingredients
                   (recipe_id, ingredient_id, quantity, unit, note, optional)
                   VALUES (?,?,?,?,?,?)""",
                (
                    r["id"], item["ingredient_id"], item["quantity"], item["unit"],
                    item.get("note"), 1 if item.get("optional") else 0,
                ),
            )
        for use in r.get("components", []):
            con.execute(
                "INSERT OR IGNORE INTO recipe_components VALUES (?,?,?,?)",
                (r["id"], use["component_id"], use["quantity_per_serving"], use["unit"]),
            )

    con.execute(
        """INSERT INTO recipes_fts (
             recipe_id, title, subtitle, description, cuisine, tags, diet_tags,
             steps, ingredients_text)
           SELECT r.id, r.title, r.subtitle, r.description, r.cuisine, r.tags,
                  r.diet_tags, r.steps,
                  COALESCE((SELECT group_concat(part, ' ') FROM (
                     SELECT i.name AS part
                     FROM recipe_ingredients ri JOIN ingredients i ON i.id = ri.ingredient_id
                     WHERE ri.recipe_id = r.id
                     UNION ALL
                     SELECT a.alias AS part
                     FROM recipe_ingredients ri2
                     JOIN ingredient_aliases a ON a.ingredient_id = ri2.ingredient_id
                     WHERE ri2.recipe_id = r.id
                  )), '')
           FROM recipes r"""
    )

    meta = {
        "catalog_version": "2",
        "recipe_count": str(len(recipes)),
        "ingredient_count": str(len(ingredients)),
        "component_count": str(len(components)),
        "built_at": now,
    }
    con.executemany("INSERT INTO catalog_meta VALUES (?,?)", meta.items())
    con.commit()
    con.execute("VACUUM")
    con.close()
    return 0


def fingerprint(recipes, ingredients, components) -> str:
    payload = json.dumps(
        {
            "recipes": sorted((r["id"], r["title"]) for r in recipes),
            "ingredients": sorted(i["id"] for i in ingredients),
            "components": sorted(c["id"] for c in components),
        },
        sort_keys=True,
    ).encode()
    return hashlib.sha256(payload).hexdigest()


def verify(ingredients, components, recipes) -> int:
    if not os.path.exists(OUT):
        fail(f"{OUT} does not exist; run without --verify first")
        return 1
    con = sqlite3.connect(OUT)
    meta = dict(con.execute("SELECT key, value FROM catalog_meta"))
    if meta.get("recipe_count") != str(len(recipes)):
        fail(f"catalog.db has {meta.get('recipe_count')} recipes, sources have {len(recipes)}")
    db_titles = dict(con.execute("SELECT id, title FROM recipes"))
    src_titles = {r["id"]: r["title"] for r in recipes}
    missing = set(src_titles) - set(db_titles)
    extra = set(db_titles) - set(src_titles)
    if missing:
        fail(f"catalog.db is missing {len(missing)} recipes, for example {sorted(missing)[:3]}")
    if extra:
        fail(f"catalog.db has {len(extra)} recipes not in the sources, for example {sorted(extra)[:3]}")
    changed = [rid for rid in set(db_titles) & set(src_titles) if db_titles[rid] != src_titles[rid]]
    if changed:
        fail(f"{len(changed)} titles differ, for example {sorted(changed)[:3]}")
    fts_count = con.execute("SELECT COUNT(*) FROM recipes_fts").fetchone()[0]
    if fts_count != len(recipes):
        fail(f"FTS index has {fts_count} rows, expected {len(recipes)}")
    alias_count = con.execute("SELECT COUNT(*) FROM ingredient_aliases").fetchone()[0]
    if alias_count < len(ingredients):
        fail(f"alias table has {alias_count} rows for {len(ingredients)} ingredients")
    linked = con.execute(
        "SELECT COUNT(DISTINCT recipe_id) FROM recipe_components"
    ).fetchone()[0]
    if linked / len(recipes) < MIN_COMPONENT_SHARE:
        fail(f"only {linked} recipes link a component")
    comp_ing = con.execute("SELECT COUNT(*) FROM component_ingredients").fetchone()[0]
    expected = sum(len(c.get("ingredients", [])) for c in components)
    if comp_ing != expected:
        fail(f"component_ingredients has {comp_ing} rows, sources have {expected}")
    empty = con.execute(
        "SELECT COUNT(*) FROM components c WHERE NOT EXISTS "
        "(SELECT 1 FROM component_ingredients ci WHERE ci.component_id = c.id)"
    ).fetchone()[0]
    if empty:
        fail(f"{empty} components have no ingredient rows")
    for table in ("recipes", "ingredients", "components", "component_ingredients",
                  "recipe_ingredients", "recipe_components"):
        con.execute(f"PRAGMA quick_check")
    print(f"fingerprint {fingerprint(recipes, ingredients, components)[:16]}")
    con.close()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true", help="check catalog.db against the sources")
    args = parser.parse_args()

    ingredients = load("ingredients.json")
    components = load("components.json")
    sources = load("sources.json")
    recipes = load("recipes.json")

    validate(ingredients, components, sources, recipes)
    for warning in warnings:
        print(f"warning: {warning}")
    if errors:
        for error in errors:
            print(f"error: {error}")
        print(f"{len(errors)} validation errors; catalog.db was not written")
        return 1

    if args.verify:
        code = verify(ingredients, components, recipes)
    else:
        code = build(ingredients, components, sources, recipes)

    size = os.path.getsize(OUT) if os.path.exists(OUT) else 0
    linked = sum(1 for r in recipes if r.get("components"))
    print(
        f"catalog: {len(recipes)} recipes, {len(ingredients)} ingredients, "
        f"{len(components)} components, {linked} recipes linked to components "
        f"({linked / len(recipes) * 100:.0f}%), {len(sources)} sources"
    )
    print(f"output: {os.path.relpath(OUT, ROOT)} ({size / 1e6:.2f} MB)")
    if errors:
        for error in errors:
            print(f"error: {error}")
        return 1
    return code


if __name__ == "__main__":
    sys.exit(main())
