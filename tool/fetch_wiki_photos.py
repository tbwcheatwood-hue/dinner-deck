#!/usr/bin/env python3
"""Fetch representative dish photos from Wikipedia lead images.

The file for each article is then checked on Wikimedia Commons for a free
license. Photos are replaced only when a free license is confirmed.
"""
import io
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

from PIL import Image

UA = "DinnerDeckApp/1.0 (offline recipe demo; photo fetch script)"
WP = "https://en.wikipedia.org/w/api.php"
COMMONS = "https://commons.wikimedia.org/w/api.php"
OUT = "assets/images"
CREDITS = "assets/credits/photo_credits.json"
ALLOWED = ("cc0", "public domain", "cc by", "cc-by", "pd-", "pd ")

ARTICLES = {
    "sunday-roast": "Roast chicken",
    "monday-bowl": "Buddha bowl",
    "tuesday-wrap": "Wrap (food)",
    "fish-tacos": "Fish taco",
    "miso-noodles": "Ramen",
    "shakshuka": "Shakshuka",
    "turkey-meatballs": "Meatball",
    "pulled-pork-tacos": "Pulled pork",
    "salmon-asparagus": "Salmon as food",
    "chicken-shawarma": "Shawarma",
    "beef-chili": "Chili con carne",
    "mushroom-risotto": "Risotto",
    "pesto-gnocchi": "Gnocchi",
    "halloumi-traybake": "Halloumi",
    "lentil-dal": "Dal",
    "shrimp-stirfry": "Stir frying",
    "pork-lettuce-wraps": "Lettuce",
    "eggplant-parmesan": "Parmigiana",
    "chickpea-curry": "Chana masala",
    "steak-salad": "Salad",
    "breakfast-frittata": "Frittata",
    "chicken-soup": "Chicken soup",
    "bean-quesadilla": "Quesadilla",
    "pasta-puttanesca": "Pasta alla Puttanesca",
    "roasted-veg-salad": "Vegetable",
}


def get(url, params):
    url = url + "?" + urllib.parse.urlencode(params)
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=40) as r:
                return json.load(r)
        except urllib.error.HTTPError as exc:
            if exc.code != 429 or attempt == 3:
                raise
            time.sleep(8 * (attempt + 1))
    raise RuntimeError("unreachable")


def strip_html(value):
    return re.sub(r"<[^>]+>", "", value or "").strip()


def page_image(title):
    data = get(WP, {
        "action": "query", "format": "json", "prop": "pageimages",
        "piprop": "original|name", "titles": title, "redirects": "1",
    })
    pages = (data.get("query") or {}).get("pages", {})
    for page in pages.values():
        name = page.get("pageimage")
        if name:
            return name, page.get("title", title)
    return None, title


def commons_info(filename):
    data = get(COMMONS, {
        "action": "query", "format": "json", "titles": f"File:{filename}",
        "prop": "imageinfo", "iiprop": "url|extmetadata|size",
        "iiurlwidth": "1200",
    })
    pages = (data.get("query") or {}).get("pages", {})
    for page in pages.values():
        info = (page.get("imageinfo") or [{}])[0]
        if info.get("thumburl"):
            return page, info
    return None, None


def main():
    credits = {}
    if os.path.exists(CREDITS):
        with open(CREDITS, encoding="utf-8") as f:
            credits = json.load(f)
    for slug, article in ARTICLES.items():
        target = os.path.join(OUT, slug + ".jpg")
        try:
            filename, resolved = page_image(article)
            if not filename:
                print("NO IMAGE", slug, article)
                continue
            page, info = commons_info(filename)
            if not info:
                print("NO INFO", slug, filename)
                continue
            meta = info.get("extmetadata") or {}
            license_name = strip_html((meta.get("LicenseShortName") or {}).get("value", ""))
            if not any(a in license_name.lower() for a in ALLOWED):
                print("LICENSE SKIP", slug, license_name)
                continue
            req = urllib.request.Request(info["thumburl"], headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
            img = Image.open(io.BytesIO(raw)).convert("RGB")
            img.thumbnail((1200, 1200))
            img.save(target, "JPEG", quality=82, optimize=True)
            credits[slug] = {
                "file": "assets/images/" + slug + ".jpg",
                "title": page["title"],
                "author": strip_html((meta.get("Artist") or {}).get("value", "")) or "Unknown",
                "license": license_name,
                "licenseUrl": (meta.get("LicenseUrl") or {}).get("value", ""),
                "page": info.get("descriptionurl", ""),
                "article": resolved,
            }
            print("ok", slug, "->", page["title"], "|", license_name)
        except Exception as exc:  # noqa: BLE001
            print("FAIL", slug, exc)
        time.sleep(1.5)
    with open(CREDITS, "w", encoding="utf-8") as f:
        json.dump(credits, f, indent=2, ensure_ascii=False)
    print("credits", len(credits))


if __name__ == "__main__":
    sys.exit(main())
