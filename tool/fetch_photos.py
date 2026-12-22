#!/usr/bin/env python3
"""Download openly licensed food photos from Wikimedia Commons.

For each recipe slug the script searches Commons, accepts only free licenses,
downloads a 960px thumbnail, converts it to JPEG and writes credit metadata.
Run from the project root:  python3 tool/fetch_photos.py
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

API = "https://commons.wikimedia.org/w/api.php"
UA = "DinnerDeckApp/1.0 (offline recipe demo; photo fetch script)"
OUT = "assets/images"
CREDITS = "assets/credits/photo_credits.json"

ALLOWED = ("cc0", "public domain", "cc by", "cc-by", "pd-", "pd ")


def api(params):
    params["format"] = "json"
    url = API + "?" + urllib.parse.urlencode(params)
    for attempt in range(1, 5):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.load(r)
        except urllib.error.HTTPError as exc:
            if exc.code != 429 or attempt == 4:
                raise
            print("  429, waiting", 10 * attempt)
            time.sleep(10 * attempt)
    raise RuntimeError("unreachable")


def strip_html(value):
    return re.sub(r"<[^>]+>", "", value or "").strip()


def search(query, limit=8):
    for attempt in range(4):
        data = api({
            "action": "query",
            "generator": "search",
            "gsrsearch": f"filetype:bitmap {query}",
            "gsrnamespace": "6",
            "gsrlimit": str(limit),
            "prop": "imageinfo",
            "iiprop": "url|extmetadata|size",
            "iiurlwidth": "960",
        })
        pages = list((data.get("query") or {}).get("pages", {}).values())
        if pages:
            return pages
        time.sleep(6 * (attempt + 1))
    return []


def pick(query):
    for page in search(query):
        info = (page.get("imageinfo") or [{}])[0]
        meta = info.get("extmetadata") or {}
        license_name = strip_html((meta.get("LicenseShortName") or {}).get("value", ""))
        low = license_name.lower()
        if not any(a in low for a in ALLOWED):
            continue
        if info.get("width", 0) < 640 or info.get("height", 0) < 480:
            continue
        thumb = info.get("thumburl")
        if not thumb:
            continue
        return page, info, meta
    return None


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


DISHES = [
    ("sunday-roast", "roast chicken vegetables oven"),
    ("monday-bowl", "chicken grain bowl"),
    ("tuesday-wrap", "chicken wrap tortilla"),
    ("fish-tacos", "fish tacos"),
    ("miso-noodles", "miso noodle soup"),
    ("shakshuka", "shakshuka eggs tomato"),
    ("turkey-meatballs", "meatballs tomato sauce"),
    ("pulled-pork-tacos", "pork tacos"),
    ("salmon-asparagus", "baked salmon asparagus"),
    ("chicken-shawarma", "chicken shawarma"),
    ("beef-chili", "chili con carne bowl"),
    ("mushroom-risotto", "mushroom risotto"),
    ("pesto-gnocchi", "gnocchi pesto"),
    ("halloumi-traybake", "halloumi grilled"),
    ("lentil-dal", "dal lentils curry"),
    ("shrimp-stirfry", "shrimp stir fry vegetables"),
    ("pork-lettuce-wraps", "lettuce wraps"),
    ("eggplant-parmesan", "eggplant parmesan baked"),
    ("chickpea-curry", "chickpea curry"),
    ("steak-salad", "steak salad"),
    ("breakfast-frittata", "frittata vegetables"),
    ("chicken-soup", "chicken noodle soup"),
    ("bean-quesadilla", "quesadilla cheese"),
    ("pasta-puttanesca", "pasta puttanesca"),
    ("roasted-veg-salad", "roasted vegetable salad"),
]


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(os.path.dirname(CREDITS), exist_ok=True)
    credits = {}
    if os.path.exists(CREDITS):
        with open(CREDITS, encoding="utf-8") as f:
            credits = json.load(f)
    for slug, query in DISHES:
        target = os.path.join(OUT, slug + ".jpg")
        if os.path.exists(target) and slug in credits:
            print("skip", slug)
            continue
        found = None
        try:
            for attempt_query in (query, query + " dish"):
                found = pick(attempt_query)
                if found:
                    break
                time.sleep(3)
        except Exception as exc:  # noqa: BLE001
            print("SEARCH FAIL", slug, exc)
            time.sleep(15)
            continue
        if not found:
            print("MISS", slug, query)
            continue
        page, info, meta = found
        try:
            raw = download(info["thumburl"])
            img = Image.open(io.BytesIO(raw)).convert("RGB")
            img.thumbnail((1200, 1200))
            img.save(target, "JPEG", quality=82, optimize=True)
        except Exception as exc:  # noqa: BLE001
            print("FAIL", slug, exc)
            continue
        credits[slug] = {
            "file": "assets/images/" + slug + ".jpg",
            "title": page["title"],
            "author": strip_html((meta.get("Artist") or {}).get("value", "")) or "Unknown",
            "license": strip_html((meta.get("LicenseShortName") or {}).get("value", "")),
            "licenseUrl": (meta.get("LicenseUrl") or {}).get("value", ""),
            "page": info.get("descriptionurl", ""),
            "query": query,
        }
        print("ok", slug, credits[slug]["license"])
        time.sleep(3)

    with open(CREDITS, "w", encoding="utf-8") as f:
        json.dump(credits, f, indent=2, ensure_ascii=False)
    missing = [s for s, _ in DISHES if s not in credits]
    print("credits:", len(credits), "missing:", missing)


if __name__ == "__main__":
    sys.exit(main())
