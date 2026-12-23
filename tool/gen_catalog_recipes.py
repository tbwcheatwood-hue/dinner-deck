#!/usr/bin/env python3
"""Generate tool/catalog_src/recipes.json from template families.

Every recipe is original app content written by these templates. The output is
deterministic: the same script always writes the same file. Run it before
tool/build_catalog.py when a family or an ingredient changes.

    python3 tool/gen_catalog_recipes.py
"""

from __future__ import annotations

import json
import os
import sys

from build_catalog import convert_factor

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "catalog_src")
ING_PATH = os.path.join(SRC, "ingredients.json")
COMP_PATH = os.path.join(SRC, "components.json")
OUT_PATH = os.path.join(SRC, "recipes.json")

VERSION = 2

# ---------------------------------------------------------------------------
# Ingredient reference data: (id, label, grams per serving, tag)
# ---------------------------------------------------------------------------

PROTEINS = [
    ("chicken-breast", "chicken breast", 160),
    ("chicken-thigh", "chicken thighs", 170),
    ("beef-mince", "ground beef", 150),
    ("turkey-mince", "ground turkey", 150),
    ("pork-shoulder", "pork shoulder", 170),
    ("salmon", "salmon fillets", 150),
    ("white-fish", "white fish", 160),
    ("shrimp", "shrimp", 140),
    ("tofu", "firm tofu", 180),
    ("halloumi", "halloumi", 120),
    ("lamb-mince", "ground lamb", 150),
    ("bacon", "bacon", 90),
]

VEG = [
    ("broccoli", "broccoli", 160),
    ("carrot", "carrots", 150),
    ("zucchini", "zucchini", 170),
    ("bell-pepper", "red peppers", 150),
    ("sweet-potato", "sweet potato", 170),
    ("cauliflower", "cauliflower", 180),
    ("green-beans", "green beans", 150),
    ("mushrooms", "mushrooms", 150),
    ("kale", "kale", 120),
    ("spinach", "spinach", 120),
    ("eggplant", "eggplant", 180),
    ("cabbage", "cabbage", 160),
    ("peas", "peas", 120),
    ("cherry-tomatoes", "cherry tomatoes", 150),
    ("asparagus", "asparagus", 150),
    ("bok-choy", "bok choy", 160),
    ("leek", "leek", 130),
    ("fennel", "fennel", 150),
    ("green-beans", "green beans", 150),
    ("radish", "radishes", 100),
]

STARCH = [
    ("brown-rice", "brown rice", 65),
    ("quinoa", "quinoa", 60),
    ("farro", "farro", 65),
    ("couscous", "couscous", 60),
    ("bulgur", "bulgur", 65),
    ("orzo", "orzo", 70),
    ("pasta", "pasta", 80),
    ("rice-noodles", "rice noodles", 70),
    ("ramen-noodles", "ramen noodles", 75),
    ("polenta", "polenta", 70),
    ("gnocchi", "gnocchi", 180),
    ("potato", "potatoes", 200),
]

FLAVOURS = [
    {
        "id": "lemon-herb",
        "label": "Lemon herb",
        "cuisine": "Mediterranean",
        "spices": ["dried-oregano", "thyme"],
        "acid": ("lemon", 0.5, "piece", "lemon, juiced"),
        "fat": "olive-oil",
        "extra": [("garlic", 2, "clove", "garlic, sliced")],
        "finish": "parsley",
    },
    {
        "id": "smoky-paprika",
        "label": "Smoked paprika",
        "cuisine": "Spanish",
        "spices": ["paprika", "cumin"],
        "acid": ("lemon", 0.5, "piece", "lemon, cut into wedges"),
        "fat": "olive-oil",
        "extra": [("yellow-onion", 1, "piece", "onion, sliced")],
        "finish": "parsley",
    },
    {
        "id": "cumin-lime",
        "label": "Cumin lime",
        "cuisine": "Mexican",
        "spices": ["cumin", "paprika"],
        "acid": ("lime", 0.5, "piece", "lime, juiced"),
        "fat": "vegetable-oil",
        "extra": [("bell-pepper", 1, "piece", "pepper, diced")],
        "finish": "cilantro",
    },
    {
        "id": "soy-ginger",
        "label": "Soy ginger",
        "cuisine": "East Asian",
        "spices": ["ginger"],
        "acid": ("lime", 0.5, "piece", "lime, juiced"),
        "fat": "sesame-oil",
        "extra": [("soy-sauce", 15, "milliliter", "soy sauce"), ("garlic", 2, "clove", "garlic, grated")],
        "finish": "scallion",
    },
    {
        "id": "coconut-curry",
        "label": "Coconut curry",
        "cuisine": "Indian",
        "spices": ["curry-powder", "garam-masala"],
        "acid": ("lime", 0.5, "piece", "lime, juiced"),
        "fat": "vegetable-oil",
        "extra": [("coconut-milk", 200, "milliliter", "coconut milk"), ("ginger", 10, "gram", "ginger, grated")],
        "finish": "cilantro",
    },
    {
        "id": "tomato-garlic",
        "label": "Tomato garlic",
        "cuisine": "Italian",
        "spices": ["dried-oregano", "thyme"],
        "acid": ("lemon", 0.3, "piece", "lemon, juiced"),
        "fat": "olive-oil",
        "extra": [("canned-tomatoes", 200, "gram", "canned tomatoes"), ("garlic", 2, "clove", "garlic, sliced")],
        "finish": "basil",
    },
    {
        "id": "miso-sesame",
        "label": "Miso sesame",
        "cuisine": "Japanese",
        "spices": ["ginger"],
        "acid": ("lime", 0.5, "piece", "lime, juiced"),
        "fat": "sesame-oil",
        "extra": [("miso", 20, "gram", "miso"), ("soy-sauce", 10, "milliliter", "soy sauce")],
        "finish": "scallion",
    },
    {
        "id": "honey-mustard",
        "label": "Honey mustard",
        "cuisine": "American",
        "spices": ["paprika"],
        "acid": ("lemon", 0.3, "piece", "lemon, juiced"),
        "fat": "olive-oil",
        "extra": [("mustard", 15, "gram", "Dijon mustard"), ("honey", 10, "gram", "honey")],
        "finish": "thyme",
    },
    {
        "id": "tahini-lemon",
        "label": "Tahini lemon",
        "cuisine": "Middle Eastern",
        "spices": ["cumin"],
        "acid": ("lemon", 0.5, "piece", "lemon, juiced"),
        "fat": "olive-oil",
        "extra": [("tahini", 20, "milliliter", "tahini")],
        "finish": "parsley",
    },
    {
        "id": "harissa-chili",
        "label": "Chili crisp",
        "cuisine": "North African",
        "spices": ["cumin", "paprika"],
        "acid": ("lemon", 0.5, "piece", "lemon, juiced"),
        "fat": "olive-oil",
        "extra": [("chili-crisp", 10, "gram", "chili crisp")],
        "finish": "cilantro",
    },
    {
        "id": "lemon-dill",
        "label": "Lemon dill",
        "cuisine": "Nordic",
        "spices": ["dill"],
        "acid": ("lemon", 0.5, "piece", "lemon, juiced"),
        "fat": "butter",
        "extra": [("greek-yogurt", 40, "gram", "Greek yogurt")],
        "finish": "dill",
    },
    {
        "id": "garlic-rosemary",
        "label": "Garlic rosemary",
        "cuisine": "French",
        "spices": ["rosemary", "thyme"],
        "acid": ("lemon", 0.3, "piece", "lemon, juiced"),
        "fat": "olive-oil",
        "extra": [("garlic", 3, "clove", "garlic, crushed")],
        "finish": "parsley",
    },
]

PROTEIN_EXTRA = {
    "chicken-breast": [("olive-oil", 10, "milliliter", "olive oil")],
    "chicken-thigh": [("olive-oil", 10, "milliliter", "olive oil")],
    "salmon": [("lemon", 0.5, "piece", "lemon slices")],
    "white-fish": [("lemon", 0.5, "piece", "lemon slices")],
    "tofu": [("cornstarch", 8, "gram", "cornstarch")],
    "halloumi": [],
    "eggs": [("butter", 8, "gram", "butter")],
}

# Diet content of the cook-once components. Bowls, wraps and salads take their
# protein from a component, so a recipe with no meat in its own item list can
# still contain meat. Key kept in sync with catalog_src/components.json.
COMPONENT_CONTENT = {
    "component-herb-chicken": {"meat"},
    "component-pulled-pork": {"meat"},
    "component-spiced-beef": {"meat"},
    "component-turkey-meatballs": {"meat", "gluten"},
    "component-baked-salmon": {"meat"},
    "component-shredded-chicken": {"meat"},
    "component-braised-lamb": {"meat"},
    "component-pesto": {"dairy"},
    "component-tzatziki": {"dairy"},
    "component-farro": {"gluten"},
    "component-roast-veg-couscous": {"gluten"},
}

VEGAN_PROTEINS = {"tofu", "canned-chickpeas", "canned-beans", "lentils"}
MEAT_PROTEINS = {
    "chicken-breast", "chicken-thigh", "beef-mince", "turkey-mince",
    "pork-shoulder", "salmon", "white-fish", "shrimp", "lamb-mince",
    "bacon", "sausages",
}
DAIRY = {"halloumi", "parmesan", "cheddar", "mozzarella", "greek-yogurt", "milk", "cream", "butter", "feta", "ricotta"}
GLUTEN_IDS = {"pasta", "orzo", "couscous", "bulgur", "farro", "bread", "pita", "ciabatta", "breadcrumbs", "flour", "gnocchi", "ramen-noodles", "tortilla-flour", "oats"}

# ---------------------------------------------------------------------------
# Recipe construction helpers
# ---------------------------------------------------------------------------


class Builder:
    def __init__(
        self,
        ingredients: dict[str, dict],
        components: dict[str, dict] | None = None,
    ):
        self.ingredients = ingredients
        self.components = components or {}
        self.recipes: list[dict] = []
        self.titles: set[str] = set()

    def add(
        self,
        *,
        rid: str,
        title: str,
        subtitle: str,
        description: str,
        cuisine: str,
        image_asset: str,
        prep: int,
        cook: int,
        servings: int,
        difficulty: str,
        cost_tier: str,
        meal_types: list[str],
        extra_tags: list[str],
        equipment: list[str],
        steps: list[str],
        items: list[tuple[str, float, str, str]],
        components: list[tuple[str, float, str]] | None = None,
        notes: str = "",
    ) -> None:
        if title in self.titles:
            # Two template cycles can land on the same parts. Keep the title
            # readable by adding a real serving variation instead of a number.
            for suffix in (
                ", weeknight style",
                ", family size",
                " with extra sauce",
                " for meal prep",
                " with a crisp topping",
                " for four",
                " with lemon yogurt",
            ):
                if title + suffix not in self.titles:
                    title = title + suffix
                    break
            else:
                raise SystemExit(f"duplicate title: {title}")
        self.titles.add(title)
        items = self._merge(items)
        seen_components = set()
        unique_components = []
        for use in components or []:
            if use[0] in seen_components:
                continue
            seen_components.add(use[0])
            unique_components.append(use)
        components = unique_components
        diet, allergens, kcal, protein, carbs, fat, fiber, cost = self._analyse(
            items, servings, components
        )
        tags = sorted(set(extra_tags))
        self.recipes.append(
            {
                "id": rid,
                "title": title,
                "subtitle": subtitle,
                "description": description,
                "cuisine": cuisine,
                "image_asset": image_asset,
                "image_url": None,
                "prep_minutes": prep,
                "cook_minutes": cook,
                "base_servings": servings,
                "difficulty": difficulty,
                "cost_tier": cost_tier,
                "meal_types": meal_types,
                "tags": tags,
                "diet_tags": diet,
                "allergen_tags": allergens,
                "equipment": equipment,
                "steps": steps,
                "source_id": "src-dinner-deck",
                "notes": notes,
                "catalog_version": VERSION,
                "ingredients": [
                    {
                        "ingredient_id": i[0],
                        "quantity": round(i[1], 2),
                        "unit": i[2],
                        "note": i[3],
                        "optional": False,
                    }
                    for i in items
                ],
                "components": [
                    {
                        "component_id": c[0],
                        "quantity_per_serving": round(c[1], 2),
                        "unit": c[2],
                    }
                    for c in (components or [])
                ],
                "nutrition_estimate": {
                    "kcal_per_serving": round(kcal, 1),
                    "protein_g_per_serving": round(protein, 1),
                    "carbs_g_per_serving": round(carbs, 1),
                    "fat_g_per_serving": round(fat, 1),
                    "fiber_g_per_serving": round(fiber, 1),
                },
                "est_cost_per_serving": round(cost, 2),
            }
        )

    def _merge(self, items):
        merged: dict[tuple[str, str, str], float] = {}
        order: list[tuple[str, str, str]] = []
        for iid, qty, unit, note in items:
            key = (iid, unit, note)
            if key not in merged:
                merged[key] = 0.0
                order.append(key)
            merged[key] += qty
        return [(k[0], merged[k], k[1], k[2]) for k in order]

    def _analyse(self, items, servings, components=None):
        """Estimate per-serving nutrition and derive tags from ingredient data."""
        totals = {"kcal": 0.0, "protein": 0.0, "carbs": 0.0, "fat": 0.0, "fiber": 0.0}
        cost = 0.0
        allergens: set[str] = set()
        has_meat = False
        has_dairy = False
        has_egg = False
        has_gluten = False
        # A component is a cook-once dish. Its own ingredient list is listed
        # per 100 g or 100 ml of the finished component, so a bowl, wrap or
        # salad gets the nutrition, cost and diet flags of the food it holds.
        per_serving = dict.fromkeys(
            ("kcal", "protein", "carbs", "fat", "fiber", "cost"), 0.0
        )
        for use in components or []:
            content = set(COMPONENT_CONTENT.get(use[0], set()))
            comp = self.components.get(use[0])
            scale = use[1] / 100.0
            for item in (comp or {}).get("ingredients", []):
                iid = item["ingredient_id"]
                ing = self.ingredients.get(iid)
                if ing is None:
                    raise SystemExit(f"component {use[0]}: unknown ingredient {iid}")
                if iid in MEAT_PROTEINS:
                    content.add("meat")
                if iid in DAIRY:
                    content.add("dairy")
                if iid == "eggs":
                    content.add("egg")
                if iid in GLUTEN_IDS or "gluten" in ing.get("allergen_tags", []):
                    content.add("gluten")
                allergens.update(ing.get("allergen_tags", []))
                qty = item["quantity"] * scale
                canonical = ing["canonical_unit"]
                if item["unit"] == canonical and canonical in ("gram", "milliliter"):
                    hundreds = qty / 100.0
                    for key, field in (
                        ("kcal", "kcal_per_100g"),
                        ("protein", "protein_g_per_100g"),
                        ("carbs", "carbs_g_per_100g"),
                        ("fat", "fat_g_per_100g"),
                        ("fiber", "fiber_g_per_100g"),
                    ):
                        per_serving[key] += (ing.get(field) or 0.0) * hundreds
                price = ing.get("est_cost_per_unit")
                if price is not None:
                    price_factor = convert_factor(ing, item["unit"])
                    if price_factor:
                        per_serving["cost"] += price * qty * price_factor
            if "meat" in content:
                has_meat = True
            if "dairy" in content:
                has_dairy = True
            if "egg" in content:
                has_egg = True
            if "gluten" in content:
                has_gluten = True
        for iid, qty, unit, _ in items:
            ing = self.ingredients.get(iid)
            if ing is None:
                raise SystemExit(f"unknown ingredient {iid}")
            allergens.update(ing.get("allergen_tags", []))
            if iid in MEAT_PROTEINS:
                has_meat = True
            if iid in DAIRY:
                has_dairy = True
            if iid == "eggs":
                has_egg = True
            if iid in GLUTEN_IDS or "gluten" in ing.get("allergen_tags", []):
                has_gluten = True
            factor = None
            canonical = ing["canonical_unit"]
            if unit == canonical and canonical in ("gram", "milliliter"):
                factor = qty / 100.0
            elif canonical in ("gram", "milliliter") and unit == canonical:
                factor = qty / 100.0
            if factor is not None:
                for key, field in (
                    ("kcal", "kcal_per_100g"),
                    ("protein", "protein_g_per_100g"),
                    ("carbs", "carbs_g_per_100g"),
                    ("fat", "fat_g_per_100g"),
                    ("fiber", "fiber_g_per_100g"),
                ):
                    totals[key] += (ing.get(field) or 0.0) * factor
            price = ing.get("est_cost_per_unit")
            if price is not None:
                # Price is per canonical unit, so convert before multiplying.
                price_factor = convert_factor(ing, unit)
                if price_factor:
                    cost += price * qty * price_factor
        per = {k: v / servings for k, v in totals.items()}
        for key in per:
            per[key] += per_serving[key]
        diet = []
        if not has_meat and not has_dairy and not has_egg:
            diet.append("vegan")
        if not has_meat:
            diet.append("vegetarian")
        if not has_gluten:
            diet.append("gluten-free")
        if per["protein"] >= 30:
            diet.append("high-protein")
        if per["carbs"] <= 20:
            diet.append("low-carb")
        return (
            sorted(set(diet)),
            sorted(allergens),
            per["kcal"],
            per["protein"],
            per["carbs"],
            per["fat"],
            per["fiber"],
            cost / servings + per_serving["cost"],
        )


# ---------------------------------------------------------------------------
# Shared text helpers
# ---------------------------------------------------------------------------


def heat_oven(temp_c: int) -> str:
    f = round((temp_c * 9 / 5 + 32) / 5) * 5
    return f"Heat the oven to {temp_c} C / {f} F."


def protein_step(protein: str, method: str, minutes: int) -> list[str]:
    label = protein_label(protein)
    if method == "roast":
        return [
            "Pat the " + label + " dry and season well on all sides.",
            f"Roast for {minutes} minutes, turning once, until browned and cooked through.",
            "Check the centre of the thickest piece reaches 74 C / 165 F for poultry, then rest for 5 minutes.",
        ]
    if method == "sear":
        return [
            f"Cut the {label} into bite-size pieces and season.",
            "Sear in a hot pan in two batches so it browns instead of steaming.",
            f"Cook for {minutes} minutes in total, then set aside.",
        ]
    if method == "simmer":
        return [
            f"Add the {label} to the pan and brown it lightly.",
            f"Simmer gently for {minutes} minutes until tender and safe.",
            "Taste and adjust the seasoning before serving.",
        ]
    if method == "bake":
        return [
            f"Put the {label} on a lined tray and season.",
            f"Bake for {minutes} minutes until firm and lightly golden.",
        ]
    return [f"Cook the {label} for {minutes} minutes until done."]


def protein_label(pid: str) -> str:
    for p in PROTEINS:
        if p[0] == pid:
            return p[1]
    return pid.replace("-", " ")


def grain_step(grain: str, grams: float) -> list[str]:
    label = dict((s[0], s[1]) for s in STARCH).get(grain, grain)
    if grain in ("brown-rice", "quinoa", "farro", "bulgur"):
        return [
            f"Rinse {grams:.0f} g {label} and simmer in twice its volume of salted water.",
            "Cook until tender with a little bite, then drain and keep warm.",
        ]
    if grain in ("couscous",):
        return [
            f"Cover {grams:.0f} g couscous with boiling broth, cover and rest for 5 minutes.",
            "Fork through with olive oil and lemon.",
        ]
    if grain in ("pasta", "orzo", "rice-noodles", "ramen-noodles", "gnocchi"):
        return [
            f"Boil {grams:.0f} g {label} in well-salted water until just tender.",
            "Drain, keeping a cup of the cooking water to loosen the sauce.",
        ]
    return [f"Cook {grams:.0f} g {label} until tender."]


def flavour_items(flavour: dict, servings: int) -> list[tuple[str, float, str, str]]:
    items: list[tuple[str, float, str, str]] = []
    for spice in flavour["spices"]:
        items.append((spice, 1.5 * servings, "gram", spice.replace("-", " ")))
    acid_id, acid_qty, acid_unit, acid_note = flavour["acid"]
    items.append((acid_id, round(acid_qty * servings), acid_unit, acid_note))
    items.append((flavour["fat"], 8 * servings, "milliliter", "oil or fat"))
    for e in flavour["extra"]:
        qty = e[1] * (servings if e[2] in ("gram", "milliliter", "clove", "piece") else 1)
        items.append((e[0], qty, e[2], e[3]))
    items.append((flavour["finish"], 5 * servings, "gram", flavour["finish"] + ", chopped"))
    return items


def base_equipment(*extra: str) -> list[str]:
    return ["knife", "board", *extra]


# ---------------------------------------------------------------------------
# Families. Each returns exactly 40 recipes.
# ---------------------------------------------------------------------------

FAMILY_COUNT = 40


def family_traybake(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        protein = PROTEINS[i % len(PROTEINS)]
        veg = VEG[(i * 3) % len(VEG)]
        starch = STARCH[(i * 5) % len(STARCH)]
        fl = FLAVOURS[(i * 7) % len(FLAVOURS)]
        pid, plabel, pgrams = protein
        vid, vlabel, vgrams = veg
        sid, slabel, sgrams = starch
        servings = 2 if i % 2 == 0 else 4
        total_p = pgrams * servings
        total_v = vgrams * servings
        total_s = sgrams * servings
        oven = 200 if pid in ("salmon", "white-fish", "shrimp") else 210
        cook = 30 if pid in ("salmon", "white-fish", "shrimp", "tofu") else 40
        title = f"{fl['label']} {plabel} traybake with {vlabel}"
        steps = [
            heat_oven(oven),
            f"Cut {total_v:.0f} g {vlabel} into even pieces and spread on a large tray with {total_s:.0f} g {slabel}.",
            f"Toss with the spices, oil and salt, then nestle the {plabel} among the vegetables.",
            f"Roast for {cook} minutes until the vegetables are browned and the {plabel} is cooked through.",
            f"Finish with {fl['finish']} and the lemon or lime juice, then serve straight from the tray.",
        ]
        items = [
            (pid, total_p, "gram", plabel),
            (vid, total_v, "gram", vlabel),
            (sid, total_s, "gram", slabel),
            ("salt", 3 * servings, "gram", "salt"),
            ("black-pepper", 1 * servings, "gram", "black pepper"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-traybake-{i + 1:03d}",
            title=title,
            subtitle=f"One tray, {cook + 10} minutes",
            description=(
                f"{plabel.capitalize()} and {vlabel} roast together with {slabel} so the "
                "whole dinner is one tray and one wash-up."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=10,
            cook=cook,
            servings=servings,
            difficulty="easy",
            cost_tier="budget" if pid in ("chicken-thigh", "tofu", "eggs") else "moderate",
            meal_types=["dinner"],
            extra_tags=["one-pan", "traybake", "meal-prep"],
            equipment=base_equipment("oven", "tray"),
            steps=steps,
            items=items,
            components=[("component-roasted-veg", 120, "gram")],
            notes="The roasted vegetables keep for 4 days, so a double tray covers two dinners.",
        )


def family_braise(b: Builder, start: int) -> None:
    braise_proteins = [
        ("pork-shoulder", "pork shoulder", 180),
        ("beef-steak", "beef chuck", 180),
        ("chicken-thigh", "chicken thighs", 180),
        ("lamb-mince", "ground lamb", 160),
        ("turkey-mince", "ground turkey", 160),
        ("sausages", "sausages", 160),
        ("tofu", "firm tofu", 180),
        ("canned-beans", "white beans", 220),
    ]
    for i in range(FAMILY_COUNT):
        pid, plabel, pgrams = braise_proteins[i % len(braise_proteins)]
        vid, vlabel, vgrams = VEG[(i * 5 + 2) % len(VEG)]
        fl = FLAVOURS[(i * 3 + 1) % len(FLAVOURS)]
        servings = 4
        title = f"Slow {fl['label'].lower()} {plabel} with {vlabel}"
        steps = [
            heat_oven(160),
            f"Brown {pgrams * servings} g {plabel} in a heavy pot, then lift it out.",
            f"Soften {vgrams * servings} g {vlabel}, the onion and garlic in the same pot.",
            "Stir in the spices, then return the meat with the tomatoes or stock.",
            "Cover and cook for 90 minutes until the meat pulls apart with a fork.",
            f"Skim the fat, season, and scatter over {fl['finish']} before serving.",
        ]
        items = [
            (pid, pgrams * servings, "gram", plabel),
            (vid, vgrams * servings, "gram", vlabel),
            ("canned-tomatoes", 400, "gram", "canned tomatoes"),
            ("vegetable-broth", 300, "milliliter", "stock"),
            ("salt", 4, "gram", "salt"),
            ("black-pepper", 2, "gram", "black pepper"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-braise-{i + 1:03d}",
            title=title,
            subtitle="Slow-cooked, feeds four",
            description=(
                f"A one-pot {plabel} braise with {vlabel}. The leftovers taste better the "
                "next day and freeze well."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=20,
            cook=100,
            servings=servings,
            difficulty="medium",
            cost_tier="moderate",
            meal_types=["dinner"],
            extra_tags=["slow-cook", "one-pan", "meal-prep", "freezer-friendly"],
            equipment=base_equipment("oven", "heavy pot"),
            steps=steps,
            items=items,
            components=[("component-marinara", 80, "milliliter")],
            notes="Cool within 2 hours and refrigerate. Reheat until piping hot.",
        )


def family_stirfry(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        pid, plabel, pgrams = PROTEINS[i % len(PROTEINS)]
        vid, vlabel, vgrams = VEG[(i * 7 + 4) % len(VEG)]
        sid, slabel, sgrams = STARCH[(i * 3 + 6) % len(STARCH)]
        fl = FLAVOURS[(i * 5 + 3) % len(FLAVOURS)]
        servings = 2
        title = f"15-minute {fl['label'].lower()} {plabel} stir-fry"
        steps = [
            f"Slice the {plabel} thinly and toss with half the soy sauce.",
            f"Mix the remaining sauce, spices and a spoon of water in a small bowl.",
            f"Get a wok very hot, add the oil and stir-fry the {plabel} for 3 minutes.",
            f"Add {vgrams * servings} g {vlabel} and cook for 2 minutes more; it should stay crisp.",
            "Pour in the sauce and toss until glossy, then serve over hot noodles or rice.",
            f"Top with {fl['finish']} and a squeeze of lime.",
        ]
        items = [
            (pid, pgrams * servings, "gram", plabel),
            (vid, vgrams * servings, "gram", vlabel),
            (sid, sgrams * servings, "gram", slabel),
            ("salt", 2 * servings, "gram", "salt"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-stirfry-{i + 1:03d}",
            title=title,
            subtitle="Faster than takeaway",
            description=(
                f"{plabel.capitalize()}, {vlabel} and {slabel} in a single hot wok with a "
                "sharp sauce. Prep everything before the pan goes on."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=10,
            cook=10,
            servings=servings,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["dinner", "lunch"],
            extra_tags=["quick", "one-pan", "weeknight"],
            equipment=base_equipment("wok"),
            steps=steps,
            items=items,
            components=[("component-brown-rice", 150, "gram")],
        )


def family_grainbowl(b: Builder, start: int) -> None:
    bowl_proteins = [
        ("component-herb-chicken", "herb-roast chicken", 130),
        ("component-pulled-pork", "pulled pork", 130),
        ("component-spiced-beef", "spiced beef", 130),
        ("component-crispy-tofu", "crispy tofu", 140),
        ("component-baked-salmon", "baked salmon", 130),
        ("component-turkey-meatballs", "turkey meatballs", 140),
        ("component-shredded-chicken", "shredded chicken", 130),
        ("component-slow-beans", "slow-cooked beans", 150),
    ]
    grains = [
        ("component-herbed-grains", "herbed quinoa", 160),
        ("component-brown-rice", "brown rice", 170),
        ("component-farro", "farro", 160),
        ("component-roast-veg-couscous", "herb couscous", 170),
    ]
    dressings = [
        ("component-tahini-lemon", "lemon tahini", 40),
        ("component-hummus", "hummus", 50),
        ("component-tzatziki", "cucumber yogurt", 50),
        ("component-salsa-verde", "green salsa", 40),
        ("component-chimichurri", "chimichurri", 35),
    ]
    for i in range(FAMILY_COUNT):
        comp, clabel, cgrams = bowl_proteins[i % len(bowl_proteins)]
        grain, glabel, ggrams = grains[(i * 3) % len(grains)]
        dress, dlabel, dgrams = dressings[(i * 5) % len(dressings)]
        vid, vlabel, vgrams = VEG[(i * 7 + 1) % len(VEG)]
        fl = FLAVOURS[(i * 2) % len(FLAVOURS)]
        title = f"{fl['label']} grain bowl with {clabel} and {vlabel}"
        steps = [
            f"Warm the {glabel} and spoon it into wide bowls.",
            f"Add the {clabel} and {vgrams * 2:.0f} g {vlabel}.",
            "Spoon over the dressing and add pickled onion for crunch.",
            "Finish with fresh herbs and a little olive oil.",
        ]
        items = [
            (vid, vgrams * 2, "gram", vlabel),
            ("salt", 2, "gram", "salt"),
            ("black-pepper", 1, "gram", "black pepper"),
        ]
        b.add(
            rid=f"cat-bowl-{i + 1:03d}",
            title=title,
            subtitle="Built from Sunday prep",
            description=(
                f"A five-minute assembly bowl: {glabel}, {clabel}, raw {vlabel} and "
                f"{dlabel}. All parts come from one prep session."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=8,
            cook=0,
            servings=2,
            difficulty="easy",
            cost_tier="moderate",
            meal_types=["lunch", "dinner"],
            extra_tags=["no-cook", "assembly", "meal-prep", "quick"],
            equipment=base_equipment("bowl"),
            steps=steps,
            items=items,
            components=[(comp, cgrams, "gram"), (grain, ggrams, "gram"), (dress, dgrams, "milliliter")],
        )


def family_wrap(b: Builder, start: int) -> None:
    fills = [
        ("component-herb-chicken", "herb-roast chicken", 110),
        ("component-pulled-pork", "pulled pork", 110),
        ("component-turkey-meatballs", "turkey meatballs", 110),
        ("component-crispy-tofu", "crispy tofu", 120),
        ("component-spiced-beef", "spiced beef", 110),
        ("component-hummus", "hummus", 80),
        ("component-slow-beans", "slow-cooked beans", 120),
        ("component-baked-salmon", "baked salmon", 110),
    ]
    sauces = [
        ("component-tzatziki", "cucumber yogurt", 35),
        ("component-salsa-verde", "green salsa", 30),
        ("component-tahini-lemon", "lemon tahini", 30),
        ("component-hummus", "hummus", 35),
    ]
    for i in range(FAMILY_COUNT):
        fill, flabel, fgrams = fills[i % len(fills)]
        sauce, slabel, sgrams = sauces[(i * 3) % len(sauces)]
        vid, vlabel, vgrams = VEG[(i * 5 + 3) % len(VEG)]
        fl = FLAVOURS[(i * 7 + 2) % len(FLAVOURS)]
        servings = 2
        tortilla = "tortilla-corn" if i % 3 == 0 else "tortilla-flour"
        tortilla_qty = 8 if tortilla == "tortilla-corn" else 4
        title = f"{fl['label']} {flabel} wraps with {vlabel}"
        steps = [
            f"Shred or slice the {flabel} and warm it in a dry pan.",
            f"Finely slice {vgrams * servings} g {vlabel} and toss with lime juice.",
            "Warm the tortillas for 20 seconds each so they fold without cracking.",
            f"Spread with {slabel}, add the filling and vegetables, then roll tightly.",
            "Cut in half and serve with the extra sauce.",
        ]
        items = [
            (tortilla, tortilla_qty, "piece", "tortillas"),
            (vid, vgrams * servings, "gram", vlabel),
            ("lime", 1, "piece", "lime"),
            ("salt", 2, "gram", "salt"),
        ]
        b.add(
            rid=f"cat-wrap-{i + 1:03d}",
            title=title,
            subtitle="Packed-lunch ready",
            description=(
                f"Soft tortillas with {flabel}, crisp {vlabel} and {slabel}. Wrap tightly "
                "for a lunchbox that holds together."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=12,
            cook=5,
            servings=servings,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["lunch"],
            extra_tags=["quick", "portable", "meal-prep"],
            equipment=base_equipment("pan"),
            steps=steps,
            items=items,
            components=[(fill, fgrams, "gram"), (sauce, sgrams, "gram")],
        )


def family_salad(b: Builder, start: int) -> None:
    proteins = [
        ("component-herb-chicken", "herb-roast chicken", 120),
        ("component-baked-salmon", "baked salmon", 120),
        ("component-crispy-tofu", "crispy tofu", 130),
        ("component-slow-beans", "white beans", 140),
        ("component-shredded-chicken", "shredded chicken", 120),
        ("component-spiced-beef", "spiced beef", 120),
    ]
    greens = ["lettuce", "kale", "spinach", "arugula"]
    for i in range(FAMILY_COUNT):
        comp, clabel, cgrams = proteins[i % len(proteins)]
        green = greens[(i * 3) % len(greens)]
        grain = "component-farro" if i % 2 == 0 else "component-brown-rice"
        grain_label = "farro" if i % 2 == 0 else "brown rice"
        dress = "component-tahini-lemon" if i % 3 else "component-chimichurri"
        dress_label = "lemon tahini" if i % 3 else "chimichurri"
        vid, vlabel, vgrams = VEG[(i * 5 + 1) % len(VEG)]
        fl = FLAVOURS[(i * 4 + 1) % len(FLAVOURS)]
        title = f"{clabel.capitalize()} and {vlabel} salad with {dress_label}"
        steps = [
            f"Wash and dry 100 g {green} per person, then tear it into a large bowl.",
            f"Slice {vgrams * 2:.0f} g {vlabel} thinly and add it with the {grain_label}.",
            f"Flake or slice the {clabel} over the top.",
            "Dress just before serving and toss gently so the leaves do not bruise.",
            "Finish with toasted seeds or nuts and black pepper.",
        ]
        items = [
            (green, 100 * 2, "gram", green),
            (vid, vgrams * 2, "gram", vlabel),
            ("peanuts", 20, "gram", "toasted peanuts"),
            ("salt", 2, "gram", "salt"),
        ]
        b.add(
            rid=f"cat-salad-{i + 1:03d}",
            title=title,
            subtitle="Crisp, cold and filling",
            description=(
                f"A proper main-course salad: {clabel}, {vlabel}, {grain_label} and a "
                f"{dress_label} dressing. Dressing travels separately."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=15,
            cook=0,
            servings=2,
            difficulty="easy",
            cost_tier="moderate",
            meal_types=["lunch", "dinner"],
            extra_tags=["no-cook", "fresh", "meal-prep"],
            equipment=base_equipment("bowl"),
            steps=steps,
            items=items,
            components=[(comp, cgrams, "gram"), (grain, 120, "gram"), (dress, 40, "milliliter")],
        )


def family_soup(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        base = ["lentils", "canned-beans", "canned-chickpeas", "chicken-thigh", "white-fish", "tofu"][i % 6]
        base_label = {
            "lentils": "red lentils",
            "canned-beans": "white beans",
            "canned-chickpeas": "chickpeas",
            "chicken-thigh": "chicken thighs",
            "white-fish": "white fish",
            "tofu": "silken tofu",
        }[base]
        vid, vlabel, vgrams = VEG[(i * 5 + 2) % len(VEG)]
        fl = FLAVOURS[(i * 3 + 2) % len(FLAVOURS)]
        servings = 4
        title = f"{fl['label']} soup with {vlabel} and {base_label}"
        steps = [
            f"Soften the onion, garlic and {vgrams * servings} g {vlabel} in a large pot.",
            "Stir in the spices and cook for 1 minute until fragrant.",
            f"Add {700 * servings} ml stock and the {base_label}.",
            "Simmer for 25 minutes until everything is soft.",
            "Blend half the soup for body, then taste and adjust the salt.",
            f"Serve with {fl['finish']} and a lemon wedge.",
        ]
        items = [
            (vid, vgrams * servings, "gram", vlabel),
            ("yellow-onion", servings // 2, "piece", "onion"),
            ("garlic", 2, "clove", "garlic"),
            ("vegetable-broth", 700 * servings, "milliliter", "stock"),
            ("salt", 4, "gram", "salt"),
            (base, 120 * servings, "gram", base_label),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-soup-{i + 1:03d}",
            title=title,
            subtitle="A pot for four",
            description=(
                f"A thick {fl['label'].lower()} soup with {vlabel} and {base_label}. It "
                "freezes in portions and reheats in minutes."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=15,
            cook=30,
            servings=servings,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["lunch", "dinner"],
            extra_tags=["one-pan", "freezer-friendly", "meal-prep"],
            equipment=base_equipment("large pot"),
            steps=steps,
            items=items,
            components=[("component-slow-beans", 100, "gram")] if i % 3 == 0 else None,
        )


def family_pasta(b: Builder, start: int) -> None:
    shapes = ["pasta", "orzo", "gnocchi", "pasta"]
    for i in range(FAMILY_COUNT):
        shape = shapes[i % len(shapes)]
        vid, vlabel, vgrams = VEG[(i * 7 + 1) % len(VEG)]
        fl = FLAVOURS[(i * 3 + 5) % len(FLAVOURS)]
        protein = ["chicken-breast", "shrimp", "canned-chickpeas", "sausages", "zucchini"][i % 5]
        plabel = {
            "chicken-breast": "chicken strips",
            "shrimp": "shrimp",
            "canned-chickpeas": "chickpeas",
            "sausages": "sausage pieces",
            "zucchini": "extra zucchini",
        }[protein]
        servings = 2
        title = f"{fl['label']} {shape.replace('-', ' ')} with {vlabel} and {plabel}"
        steps = [
            "Boil the pasta in well-salted water until just tender; keep a cup of the water.",
            f"Sear the {plabel} in olive oil until browned.",
            f"Add {vgrams * servings} g {vlabel} and the garlic and cook for 4 minutes.",
            "Add the sauce and a splash of pasta water and toss to coat.",
            "Fold the pasta through and finish with parmesan and herbs.",
        ]
        items = [
            (shape, 90 * servings, "gram", shape.replace("-", " ")),
            (vid, vgrams * servings, "gram", vlabel),
            (protein, 120 * servings, "gram", plabel),
            ("parmesan", 15 * servings, "gram", "grated parmesan"),
            ("salt", 3 * servings, "gram", "salt"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-pasta-{i + 1:03d}",
            title=title,
            subtitle="20 minutes, one pot and pan",
            description=(
                f"{shape.capitalize()} tossed with {vlabel}, {plabel} and a {fl['label'].lower()} "
                "sauce. Starchy pasta water makes it cling."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=10,
            cook=15,
            servings=servings,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["dinner"],
            extra_tags=["quick", "weeknight"],
            equipment=base_equipment("pan", "large pot"),
            steps=steps,
            items=items,
            components=[("component-marinara", 100, "milliliter")],
        )


def family_curry(b: Builder, start: int) -> None:
    curries = [
        ("chicken-thigh", "chicken thighs", 170),
        ("canned-chickpeas", "chickpeas", 180),
        ("tofu", "firm tofu", 180),
        ("shrimp", "shrimp", 150),
        ("lamb-mince", "ground lamb", 160),
        ("white-fish", "white fish", 170),
    ]
    for i in range(FAMILY_COUNT):
        pid, plabel, pgrams = curries[i % len(curries)]
        vid, vlabel, vgrams = VEG[(i * 5 + 4) % len(VEG)]
        fl = FLAVOURS[(i * 3 + 2) % len(FLAVOURS)]
        servings = 4
        title = f"{fl['label']} {plabel} curry with {vlabel}"
        steps = [
            "Soften onion, garlic and ginger in a wide pan.",
            "Add the ground spices and fry for 1 minute so they bloom.",
            f"Add {pgrams * servings} g {plabel} and turn it in the spices.",
            f"Pour in the coconut milk with {vgrams * servings} g {vlabel} and simmer for 20 minutes.",
            "Season with salt and a squeeze of lime, then rest off the heat for 5 minutes.",
            "Serve with rice and fresh herbs.",
        ]
        items = [
            (pid, pgrams * servings, "gram", plabel),
            (vid, vgrams * servings, "gram", vlabel),
            ("yellow-onion", 1, "piece", "onion"),
            ("garlic", 3, "clove", "garlic"),
            ("coconut-milk", 400, "milliliter", "coconut milk"),
            ("brown-rice", 70 * servings, "gram", "brown rice"),
            ("salt", 4, "gram", "salt"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-curry-{i + 1:03d}",
            title=title,
            subtitle="Better on day two",
            description=(
                f"A coconut curry with {plabel} and {vlabel}. Make it ahead: the spices "
                "deepen overnight and it freezes cleanly."
            ),
            cuisine="Indian" if i % 2 == 0 else "Thai",
            image_asset="",
            prep=15,
            cook=25,
            servings=servings,
            difficulty="medium",
            cost_tier="moderate",
            meal_types=["dinner"],
            extra_tags=["one-pan", "meal-prep", "freezer-friendly"],
            equipment=base_equipment("wide pan"),
            steps=steps,
            items=items,
            components=[("component-coconut-curry", 120, "milliliter")],
        )


def family_grill(b: Builder, start: int) -> None:
    grills = [
        ("beef-steak", "steak", 200),
        ("chicken-thigh", "chicken thighs", 180),
        ("halloumi", "halloumi", 150),
        ("salmon", "salmon", 160),
        ("shrimp", "shrimp skewers", 160),
        ("pork-shoulder", "pork steaks", 180),
        ("eggplant", "eggplant steaks", 200),
        ("tofu", "tofu steaks", 200),
    ]
    for i in range(FAMILY_COUNT):
        pid, plabel, pgrams = grills[i % len(grills)]
        vid, vlabel, vgrams = VEG[(i * 7 + 3) % len(VEG)]
        fl = FLAVOURS[(i * 5 + 2) % len(FLAVOURS)]
        servings = 2
        title = f"Grilled {plabel} with {fl['label'].lower()} {vlabel}"
        steps = [
            f"Mix the marinade: oil, spices, garlic and acid.",
            f"Coat the {plabel} and leave it for 15 minutes while the grill heats.",
            f"Grill the {plabel} over high heat, turning once.",
            f"Grill {vgrams * servings} g {vlabel} alongside until charred but still firm.",
            "Rest the meat for 5 minutes, then serve with the vegetables and extra sauce.",
        ]
        items = [
            (pid, pgrams * servings, "gram", plabel),
            (vid, vgrams * servings, "gram", vlabel),
            ("salt", 3 * servings, "gram", "salt"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-grill-{i + 1:03d}",
            title=title,
            subtitle="Charred, not dried out",
            description=(
                f"{plabel.capitalize()} from a hot grill with {vlabel} and a quick "
                f"{fl['label'].lower()} marinade. A grill pan works indoors."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=15,
            cook=12,
            servings=servings,
            difficulty="medium",
            cost_tier="splurge" if pid in ("beef-steak", "salmon") else "moderate",
            meal_types=["dinner"],
            extra_tags=["grill", "quick", "high-protein"],
            equipment=base_equipment("grill"),
            steps=steps,
            items=items,
            components=[("component-herb-chicken", 40, "gram")] if pid == "chicken-thigh" else [("component-chimichurri", 30, "milliliter")],
        )


def family_slowcook(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        pid, pgrams = ["pork-shoulder", "beef-steak", "chicken-thigh", "turkey-mince", "lamb-mince", "canned-beans"][i % 6], 700
        plabel = {
            "pork-shoulder": "pork shoulder",
            "beef-steak": "beef chuck",
            "chicken-thigh": "chicken thighs",
            "turkey-mince": "ground turkey",
            "lamb-mince": "ground lamb",
            "canned-beans": "white beans",
        }[pid]
        vid, vlabel, vgrams = VEG[(i * 5 + 3) % len(VEG)]
        fl = FLAVOURS[(i * 3 + 1) % len(FLAVOURS)]
        servings = 4
        title = f"Slow-cooker {fl['label'].lower()} {plabel} with {vlabel}"
        steps = [
            "Put every ingredient into the slow cooker and stir once.",
            "Cook on low for 6 hours, or high for 3 hours, until the meat shreds easily.",
            "Skim any fat, then shred the meat into the sauce.",
            "Taste for salt and add acid just before serving.",
        ]
        items = [
            (pid, pgrams, "gram", plabel),
            (vid, vgrams * servings, "gram", vlabel),
            ("yellow-onion", 1, "piece", "onion"),
            ("vegetable-broth", 250, "milliliter", "stock"),
            ("salt", 5, "gram", "salt"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-slowcook-{i + 1:03d}",
            title=title,
            subtitle="Six hours unattended",
            description=(
                f"Load the slow cooker in the morning: {plabel}, {vlabel} and a "
                f"{fl['label'].lower()} sauce. Four servings with almost no work."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=10,
            cook=360,
            servings=servings,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["dinner"],
            extra_tags=["slow-cook", "meal-prep", "freezer-friendly"],
            equipment=["slow cooker"],
            steps=steps,
            items=items,
            components=[("component-pulled-pork", 100, "gram")] if pid == "pork-shoulder" else None,
        )


def family_nocook(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        vid, vlabel, vgrams = VEG[(i * 7 + 5) % len(VEG)]
        protein = ["canned-chickpeas", "tuna", "sardines", "halloumi", "tofu", "eggs", "canned-beans", "peanuts"][i % 8]
        plabel = {
            "canned-chickpeas": "chickpeas",
            "tuna": "tinned tuna",
            "sardines": "sardines",
            "halloumi": "halloumi",
            "tofu": "smoked tofu",
            "eggs": "boiled eggs",
            "canned-beans": "white beans",
            "peanuts": "roasted peanuts",
        }[protein]
        fl = FLAVOURS[(i * 5 + 4) % len(FLAVOURS)]
        base = ["bread", "pita", "lettuce", "ciabatta", "rice-noodles"][i % 5]
        title = f"No-cook {fl['label'].lower()} plate with {plabel} and {vlabel}"
        steps = [
            f"Put {vgrams * 2:.0f} g {vlabel} on a board and slice it thinly.",
            f"Arrange the {plabel} alongside with torn {base}.",
            "Mix the dressing in a jar and shake hard.",
            "Pour over, season, and eat straight away.",
        ]
        items = [
            (vid, vgrams * 2, "gram", vlabel),
            (protein, 120, "gram", plabel),
            (base, 120, "gram", base),
            ("olive-oil", 20, "milliliter", "olive oil"),
            ("salt", 2, "gram", "salt"),
        ] + flavour_items(fl, 2)
        b.add(
            rid=f"cat-nocook-{i + 1:03d}",
            title=title,
            subtitle="No hob, no oven",
            description=(
                f"A cold plate for hot days: {vlabel}, {plabel}, {base} and a sharp "
                f"{fl['label'].lower()} dressing."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=10,
            cook=0,
            servings=2,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["lunch", "snack"],
            extra_tags=["no-cook", "quick"],
            equipment=["knife", "board"],
            steps=steps,
            items=items,
            components=None,
        )


def family_breakfast(b: Builder, start: int) -> None:
    fruits = [("banana", "banana"), ("apple", "apple"), ("pear", "pear"), ("pomegranate", "pomegranate seeds"), ("peach" if False else "banana", "banana")]
    fruits = [("banana", "banana"), ("apple", "apple"), ("pear", "pear"), ("pomegranate", "pomegranate seeds")]
    savoury = [("bell-pepper", "peppers"), ("spinach", "spinach"), ("mushrooms", "mushrooms"), ("leek", "leek"), ("kale", "kale")]
    toast_toppings = [
        ("cherry-tomatoes", "tomatoes"), ("avocado", "avocado"),
        ("mushrooms", "garlic mushrooms"), ("radish", "radish"),
        ("feta", "feta and honey"),
    ]
    for i in range(FAMILY_COUNT):
        style = ["baked oats", "shakshuka", "breakfast wrap", "yogurt bowl", "pancakes", "frittata", "porridge", "toast plate"][i % 8]
        c = (i // 8) % 5
        fruit_id, fruit_label = fruits[c % len(fruits)]
        veg_id, veg_label = savoury[c]
        servings = 2
        if style == "baked oats":
            title = f"Baked oats with {fruit_label} and cinnamon"
            steps = [
                heat_oven(180),
                "Mix oats, milk, egg and a spoon of honey in a baking dish.",
                f"Fold in grated apple and half the {fruit_label}.",
                "Bake for 30 minutes until set, then rest for 5 minutes before serving.",
            ]
            items = [("oats", 60 * servings, "gram", "rolled oats"), ("milk", 200, "milliliter", "milk"),
                     ("eggs", servings, "piece", "egg"), ("honey", 10, "gram", "honey"),
                     ("apple", 1, "piece", "apple, grated"), (fruit_id, 1, "piece", fruit_label)]
            cook = 30
        elif style == "shakshuka":
            title = f"Shakshuka with {veg_label} and feta"
            steps = [
                "Soften sliced onion in a wide pan for 5 minutes.",
                "Add the tomatoes, cumin and paprika and simmer for 10 minutes.",
                f"Stir in the {veg_label} and cook until just tender.",
                "Make wells, crack in the eggs, cover and cook for 6 minutes.",
                "Crumble over feta, scatter parsley and serve with bread.",
            ]
            items = [("canned-tomatoes", 400, "gram", "canned tomatoes"), ("eggs", 4, "piece", "eggs"),
                     ("yellow-onion", 1, "piece", "onion"), (veg_id, 120 * servings, "gram", veg_label),
                     ("feta", 60, "gram", "feta"), ("cumin", 3, "gram", "cumin"),
                     ("paprika", 3, "gram", "paprika"), ("parsley", 8, "gram", "parsley"),
                     ("bread", 120, "gram", "bread")]
            cook = 22
        elif style == "breakfast wrap":
            title = f"{veg_label.capitalize()} and egg breakfast wraps"
            steps = [
                "Scramble the eggs softly in butter and season.",
                "Warm the tortillas and spread with yogurt.",
                f"Add the eggs, cooked {veg_label} and herbs, then roll tightly.",
            ]
            items = [("eggs", 3, "piece", "eggs"), ("butter", 8, "gram", "butter"),
                     ("tortilla-flour", 2, "piece", "tortillas"), ("greek-yogurt", 60, "gram", "Greek yogurt"),
                     (veg_id, 100 * servings, "gram", veg_label)]
            cook = 8
        elif style == "yogurt bowl":
            title = f"Yogurt bowl with {fruit_label} and toasted oats"
            steps = [
                "Toast the oats in a dry pan until they smell nutty.",
                "Spoon thick yogurt into bowls.",
                f"Top with sliced {fruit_label}, the oats and a spoon of honey.",
                "Add peanuts for crunch and eat cold.",
            ]
            items = [("greek-yogurt", 200 * servings, "gram", "Greek yogurt"), ("oats", 40 * servings, "gram", "rolled oats"),
                     ("honey", 10, "gram", "honey"), ("peanuts", 20 * servings, "gram", "peanuts"),
                     (fruit_id, 1, "piece", fruit_label)]
            cook = 4
        elif style == "pancakes":
            title = f"Buttermilk pancakes with {fruit_label}"
            steps = [
                "Whisk flour, milk, egg and a pinch of salt into a smooth batter.",
                "Rest the batter for 10 minutes so the flour hydrates.",
                "Cook ladlefuls in a hot buttered pan for 2 minutes a side.",
                f"Stack and serve with {fruit_label} and maple syrup.",
            ]
            items = [("flour", 120, "gram", "flour"), ("milk", 250, "milliliter", "milk"),
                     ("eggs", 2, "piece", "eggs"), ("butter", 15, "gram", "butter"),
                     ("maple-syrup", 30, "milliliter", "maple syrup"), (fruit_id, 1, "piece", fruit_label)]
            cook = 15
        elif style == "frittata":
            title = f"{veg_label.capitalize()} frittata with parmesan"
            steps = [
                heat_oven(180),
                f"Soften the {veg_label} in an ovenproof pan.",
                "Pour over beaten eggs with grated parmesan.",
                "Bake for 18 minutes until just set, then slice into wedges.",
            ]
            items = [("eggs", 6, "piece", "eggs"), ("parmesan", 30, "gram", "parmesan"),
                     (veg_id, 120 * servings, "gram", veg_label), ("olive-oil", 15, "milliliter", "olive oil")]
            cook = 25
        elif style == "porridge":
            title = f"Creamy porridge with {fruit_label}"
            steps = [
                "Simmer oats in milk for 5 minutes, stirring now and then.",
                "Season with a pinch of salt and a little honey.",
                f"Top with {fruit_label} and a spoon of yogurt.",
            ]
            items = [("oats", 80 * servings, "gram", "rolled oats"), ("milk", 300, "milliliter", "milk"),
                     ("honey", 10, "gram", "honey"), ("greek-yogurt", 60, "gram", "Greek yogurt"),
                     (fruit_id, 1, "piece", fruit_label)]
            cook = 8
        else:
            top_id, top_label = toast_toppings[c]
            title = f"Whipped ricotta toast with {top_label}"
            steps = [
                "Toast the bread until crisp.",
                "Whip ricotta with olive oil, salt and pepper and spread it thickly.",
                f"Pile on the {top_label} and season.",
                "Finish with a crack of pepper and a little olive oil.",
            ]
            qty = 120 if top_id in ("mushrooms", "feta") else 1
            unit = "piece" if top_id == "avocado" else "gram"
            items = [("bread", 120, "gram", "bread"), ("ricotta", 120, "gram", "ricotta"),
                     (top_id, qty, unit, top_label), ("olive-oil", 10, "milliliter", "olive oil"),
                     ("lemon", 0.5, "piece", "lemon, juiced")]
            cook = 6
        b.add(
            rid=f"cat-breakfast-{i + 1:03d}",
            title=title,
            subtitle="A slower morning",
            description=(
                f"{style.capitalize()} for two. Quick enough for a weekday, good enough "
                "for a day off, and it uses pantry staples."
            ),
            cuisine="Breakfast",
            image_asset="",
            prep=10,
            cook=cook,
            servings=servings,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["breakfast"],
            extra_tags=["breakfast", "quick" if cook <= 15 else "weekend"],
            equipment=base_equipment("pan"),
            steps=steps,
            items=items,
            components=None,
        )


def family_snack(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        style = ["hummus plate", "energy bites", "toast topper", "stuffed dates", "savoury muffins", "spiced nuts", "cheese board", "rice cakes"][i % 8]
        vid, vlabel, vgrams = VEG[(i * 5 + 2) % len(VEG)]
        title = f"{style.capitalize()} with {vlabel}"
        if style == "hummus plate":
            steps = [
                "Spread hummus over a shallow bowl and swirl a well in the middle.",
                "Drizzle with olive oil and sprinkle with paprika.",
                f"Arrange sliced {vlabel} and warm pita around the bowl.",
            ]
            items = [("canned-chickpeas", 150, "gram", "chickpeas, mashed"), ("olive-oil", 10, "milliliter", "olive oil"),
                     ("paprika", 2, "gram", "paprika"), ("pita", 1, "piece", "pita"),
                     (vid, vgrams, "gram", vlabel)]
            comps = [("component-hummus", 75, "gram")]
            cook = 0
        elif style == "energy bites":
            steps = [
                "Blend oats, dates, nuts and honey into a sticky mix.",
                "Roll into 12 small balls.",
                "Chill for 20 minutes so they hold.",
            ]
            items = [("oats", 80, "gram", "oats"), ("peanuts", 60, "gram", "peanuts"),
                     ("honey", 30, "gram", "honey"), ("maple-syrup", 20, "milliliter", "maple syrup"),
                     (vid, vgrams, "gram", vlabel)]
            comps = None
            cook = 0
        elif style == "toast topper":
            steps = [
                "Toast the bread and rub with garlic.",
                f"Mash {vlabel} with olive oil, salt and lemon.",
                "Spread thickly and finish with herbs.",
            ]
            items = [("bread", 120, "gram", "bread"), ("garlic", 1, "clove", "garlic"),
                     ("olive-oil", 15, "milliliter", "olive oil"),
                     (vid, vgrams, "gram", vlabel)]
            comps = None
            cook = 4
        elif style == "stuffed dates":
            steps = [
                "Split the dates and remove the stones.",
                "Fill with a spoon of peanut butter and a toasted nut.",
                "Dust with cinnamon and chill.",
            ]
            items = [("honey", 20, "gram", "honey"), ("peanuts", 40, "gram", "peanuts"),
                     ("greek-yogurt", 80, "gram", "Greek yogurt"),
                     (vid, vgrams, "gram", vlabel)]
            comps = None
            cook = 0
        elif style == "savoury muffins":
            steps = [
                heat_oven(190),
                "Mix flour, baking powder, egg and milk into a thick batter.",
                f"Fold in grated {vlabel} and cheese.",
                "Bake in a muffin tray for 20 minutes until risen and golden.",
            ]
            items = [("flour", 180, "gram", "flour"), ("eggs", 2, "piece", "eggs"),
                     ("milk", 150, "milliliter", "milk"), ("cheddar", 60, "gram", "cheddar"),
                     (vid, vgrams, "gram", vlabel)]
            comps = None
            cook = 25
        elif style == "spiced nuts":
            steps = [
                heat_oven(160),
                "Toss nuts with oil, honey and spices.",
                "Roast for 12 minutes, stirring once, then cool completely.",
            ]
            items = [("peanuts", 150, "gram", "peanuts"), ("honey", 15, "gram", "honey"),
                     ("paprika", 3, "gram", "paprika"), ("cumin", 2, "gram", "cumin"),
                     (vid, vgrams, "gram", vlabel)]
            comps = None
            cook = 15
        elif style == "cheese board":
            steps = [
                "Bring the cheese to room temperature for 20 minutes.",
                "Slice the cheese and arrange with the vegetables.",
                "Add bread, olives or pickles and a drizzle of honey.",
            ]
            items = [("cheddar", 80, "gram", "cheddar"), ("halloumi", 80, "gram", "halloumi"),
                     ("bread", 100, "gram", "bread"), ("honey", 15, "gram", "honey"),
                     (vid, vgrams, "gram", vlabel)]
            comps = None
            cook = 0
        else:
            steps = [
                "Spread rice cakes with a thin layer of yogurt or hummus.",
                f"Top with sliced {vlabel} and a pinch of salt.",
                "Eat within the hour so they stay crisp.",
            ]
            items = [("greek-yogurt", 80, "gram", "Greek yogurt"), ("salt", 1, "gram", "salt"),
                     (vid, vgrams, "gram", vlabel), ("peanuts", 20, "gram", "peanuts")]
            comps = None
            cook = 0
        b.add(
            rid=f"cat-snack-{i + 1:03d}",
            title=title,
            subtitle="Between meals",
            description=f"{style.capitalize()} with {vlabel}. A small plate that still has some protein and fibre.",
            cuisine="Snack",
            image_asset="",
            prep=8,
            cook=cook,
            servings=2,
            difficulty="easy",
            cost_tier="budget",
            meal_types=["snack"],
            extra_tags=["snack", "quick"],
            equipment=base_equipment("bowl"),
            steps=steps,
            items=items,
            components=comps,
        )


def family_pilaf(b: Builder, start: int) -> None:
    for i in range(FAMILY_COUNT):
        pid, plabel, pgrams = PROTEINS[(i * 5 + 3) % len(PROTEINS)]
        vid, vlabel, vgrams = VEG[(i * 3 + 5) % len(VEG)]
        fl = FLAVOURS[(i * 7 + 1) % len(FLAVOURS)]
        servings = 4
        title = f"One-pan {fl['label'].lower()} rice with {plabel} and {vlabel}"
        steps = [
            "Brown the protein in a wide pan with a lid, then set it aside.",
            f"Soften onion and {vgrams * servings} g {vlabel}, then stir in the spices.",
            "Add 300 g rice and turn it in the oil for a minute.",
            "Pour in 600 ml stock, return the protein, cover and simmer for 20 minutes.",
            "Rest off the heat for 10 minutes, then fluff with a fork and add herbs.",
        ]
        items = [
            (pid, pgrams * servings, "gram", plabel),
            (vid, vgrams * servings, "gram", vlabel),
            ("brown-rice", 75 * servings, "gram", "rice"),
            ("vegetable-broth", 150 * servings, "milliliter", "stock"),
            ("yellow-onion", 1, "piece", "onion"),
            ("salt", 4, "gram", "salt"),
        ] + flavour_items(fl, servings)
        b.add(
            rid=f"cat-pilaf-{i + 1:03d}",
            title=title,
            subtitle="One pan, four plates",
            description=(
                f"Rice cooked in the same pan as {plabel} and {vlabel}, so it takes on "
                "all the seasoning. Rest it before serving."
            ),
            cuisine=fl["cuisine"],
            image_asset="",
            prep=12,
            cook=30,
            servings=servings,
            difficulty="medium",
            cost_tier="budget",
            meal_types=["dinner"],
            extra_tags=["one-pan", "meal-prep"],
            equipment=base_equipment("wide pan with lid"),
            steps=steps,
            items=items,
            components=[("component-herbed-grains", 120, "gram")],
        )


FAMILIES = [
    family_traybake,
    family_braise,
    family_stirfry,
    family_grainbowl,
    family_wrap,
    family_salad,
    family_soup,
    family_pasta,
    family_curry,
    family_grill,
    family_slowcook,
    family_nocook,
    family_breakfast,
    family_snack,
    family_pilaf,
]


def main() -> int:
    ings = json.load(open(ING_PATH))
    comps = json.load(open(COMP_PATH))
    by_id = {i["id"]: i for i in ings}
    b = Builder(by_id, {c["id"]: c for c in comps})
    for index, family in enumerate(FAMILIES):
        family(b, index * FAMILY_COUNT)

    # Image credits: only reuse a bundled photo when one is recorded for a
    # generated recipe key. Generated recipes keep an empty asset, and the app
    # draws its cuisine placeholder instead.
    # Illustrative Commons photos, converted to WebP. The photo credits file
    # lists each one, and the same photo is reused across a family.
    family_photo = {
        "traybake": "halloumi-traybake",
        "braise": "beef-chili",
        "stirfry": "shrimp-stirfry",
        "bowl": "monday-bowl",
        "wrap": "tuesday-wrap",
        "salad": "roasted-veg-salad",
        "soup": "chicken-soup",
        "pasta": "pasta-puttanesca",
        "curry": "chickpea-curry",
        "grill": "chicken-shawarma",
        "slowcook": "pulled-pork-tacos",
        "nocook": "pork-lettuce-wraps",
        "breakfast": "breakfast-frittata",
        "snack": "bean-quesadilla",
        "pilaf": "mushroom-risotto",
    }
    for r in b.recipes:
        family = r["id"].split("-")[1]
        photo = family_photo.get(family)
        if photo:
            r["image_asset"] = f"assets/images/{photo}.webp"

    recipes = sorted(b.recipes, key=lambda r: r["id"])
    with_components = sum(1 for r in recipes if r["components"])
    json.dump(recipes, open(OUT_PATH, "w"), indent=1)
    print(
        f"wrote {len(recipes)} recipes to {os.path.relpath(OUT_PATH)} "
        f"({with_components} with components, "
        f"{with_components / len(recipes) * 100:.0f}%)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
