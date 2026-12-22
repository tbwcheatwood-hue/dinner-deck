#!/usr/bin/env python3
"""Replace specific photos with Commons results that match dish keywords.

Used after the general fetchers when a lead image is off-topic. Only free
licenses are accepted, and every replacement updates the credit file.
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
CREDITS = "assets/credits/photo_credits.json"
OUT = "assets/images"
ALLOWED = ("cc0", "public domain", "cc by", "cc-by", "pd-", "pd ")

# slug -> (search query, [title keywords], [reject words])
TARGETS = {
    "fish-tacos": ("fish taco plate", ["taco"], ["carnitas", "pastor"]),
    "salmon-asparagus": ("grilled salmon asparagus", ["salmon"], ["sashimi", "sushi"]),
    "turkey-meatballs": ("meatballs tomato sauce", ["meatball"], ["soup"]),
    "pulled-pork-tacos": ("pork tacos plate", ["taco"], ["pulling"]),
    "lentil-dal": ("dal lentil curry bowl", ["dal", "lentil"], ["types of"]),
    "pork-lettuce-wraps": ("lettuce wraps", ["lettuce", "wrap"], []),
    "bean-quesadilla": ("quesadilla cheese", ["quesadilla"], ["empanada"]),
    "steak-salad": ("steak salad plate", ["steak", "salad"], []),
    "breakfast-frittata": ("frittata", ["frittata"], []),
}


def get(params):
    params = dict(params, format="json")
    url = API + "?" + urllib.parse.urlencode(params)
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


def candidates(query):
    for attempt in range(4):
        data = get({
            "action": "query", "generator": "search",
            "gsrsearch": f"filetype:bitmap {query}", "gsrnamespace": "6",
            "gsrlimit": "20", "prop": "imageinfo",
            "iiprop": "url|extmetadata|size", "iiurlwidth": "1200",
        })
        pages = list((data.get("query") or {}).get("pages", {}).values())
        if pages:
            return pages
        time.sleep(6 * (attempt + 1))
    return []


def main():
    with open(CREDITS, encoding="utf-8") as f:
        credits = json.load(f)
    for slug, (query, must, reject) in TARGETS.items():
        if os.path.exists(os.path.join(OUT, slug + '.jpg')) and slug in credits and slug not in (
            'fish-tacos', 'salmon-asparagus', 'turkey-meatballs', 'lentil-dal',
            'pork-lettuce-wraps', 'bean-quesadilla', 'steak-salad',
            'breakfast-frittata', 'pulled-pork-tacos',
        ):
            continue
        chosen = None
        try:
            for page in candidates(query):
                title = page["title"].lower()
                if any(word in title for word in reject):
                    continue
                if must and not any(word in title for word in must):
                    continue
                info = (page.get("imageinfo") or [{}])[0]
                meta = info.get("extmetadata") or {}
                license_name = strip_html((meta.get("LicenseShortName") or {}).get("value", ""))
                if not any(a in license_name.lower() for a in ALLOWED):
                    continue
                if not info.get("thumburl"):
                    continue
                chosen = (page, info, meta, license_name)
                break
            if not chosen:
                print("MISS", slug)
                continue
            page, info, meta, license_name = chosen
            req = urllib.request.Request(info["thumburl"], headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
            img = Image.open(io.BytesIO(raw)).convert("RGB")
            img.thumbnail((1200, 1200))
            img.save(os.path.join(OUT, slug + ".jpg"), "JPEG", quality=82, optimize=True)
            credits[slug] = {
                "file": "assets/images/" + slug + ".jpg",
                "title": page["title"],
                "author": strip_html((meta.get("Artist") or {}).get("value", "")) or "Unknown",
                "license": license_name,
                "licenseUrl": (meta.get("LicenseUrl") or {}).get("value", ""),
                "page": info.get("descriptionurl", ""),
                "article": query,
            }
            print("ok", slug, "->", page["title"], "|", license_name)
        except Exception as exc:  # noqa: BLE001
            print("FAIL", slug, exc)
        time.sleep(2)
    with open(CREDITS, "w", encoding="utf-8") as f:
        json.dump(credits, f, indent=2, ensure_ascii=False)
    print("credits", len(credits))


if __name__ == "__main__":
    sys.exit(main())
