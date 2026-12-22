# Dinner Deck

A local-first meal planning app for Android, built with Flutter. Pick five
dinners by swiping. Dinner Deck finds shared prep, proposes a Sunday session,
builds one shopping list, and tracks what you actually made. No account, no
server, no paid AI.

## The five workspaces

| Tab | What it does |
| --- | --- |
| Discover | Ranked card deck with swipe to skip or add. Filters for slot, time, cost and favorites. Undo and reset. |
| Week | Seven day plan. Automatic week proposal, signature sample week, custom meals, servings, status and day moves. |
| Prep | Merges declared shared components, schedules tasks around equipment, records actual yield, allocates portions and shows shortfall warnings. |
| Shop | One merged list by aisle. Manual items, check off, copy as text. |
| Fridge | Prepared lots with free amounts, stock lots with expiry, consume and delete. |

Settings cover theme, default servings and slot, stock in shopping, optional
LM Studio or Ollama, JSON backup and restore, and photo credits.

## The signature flow

1. Swipe Sunday Roast Chicken & Grains, Monday Lemon Chicken Bowl and Tuesday
   Chicken Crunch Wrap into the week.
2. Open Prep. The proposal lists herb chicken, roasted vegetables, herbed
   grains, lemon tahini and pickled onion, with a time estimate.
3. Accept the plan. The session schedules tasks so the oven and stove are not
   needed twice at once.
4. Complete the session with the real yield. Portions are allocated to each
   meal. A short yield adds a warning and never invents food.
5. Shop shows the merged ingredient list. Fridge shows the prepared lots.

Everything is in SQLite on the device and works after a restart.

## Library and media

- 25 starter recipes, all recipe text written for this app.
- 25 photos from Wikimedia Commons. Each file, author, license and source page
  is listed in `assets/credits/PHOTO_CREDITS.md` and shown in the app under
  Settings → Photo credits.
- The recipe editor adds, edits and deletes your own recipes, takes a photo from
  the gallery or imports a JSON recipe object.

## Architecture

- `lib/data/models.dart`: models, units and reviewed conversion rules.
- `lib/data/database.dart`: versioned SQLite schema, version 3.
- `lib/data/repository.dart`: persistence, completion transactions, backups.
- `lib/data/seed_data.dart`: sources, ingredients, components and recipes.
- `lib/core/engine.dart`: deterministic ranking, prep proposal, scheduling,
  conflicts and shopping aggregation.
- `lib/state/app_controller.dart`: the API the screens use.
- `lib/features/*`: the five workspaces, library, settings and recipe editor.
- `lib/core/ai_service.dart`: optional OpenAI-compatible local model client.

The planner never calls a model. The assistant is optional and off by default.

## Build

The project uses Flutter 3.38.5, Dart 3.10.4 and JDK 17.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Release signing reads `android/key.properties` and
`android/app/dinner-deck-release.jks`. Both are ignored by git. Keep your own
keystore for a real release; the bundled one is only for this local build.

## Data and privacy

- No network permission is used except for an optional model server.
- Cleartext HTTP is allowed only for `127.0.0.1` and `localhost`.
- Backups are plain JSON files that you choose where to save.
- Storage advice is an estimate from USDA guidance and is not a safety
  guarantee.

## Testing

`flutter test` covers unit conversion, the 25 recipe library, prep proposals,
shopping merges, ranked discovery, a full five-swipe week, prep completion and
its idempotency key, short-yield conflicts, and persistence across restart.

GitHub Actions runs `flutter analyze` and `flutter test` on every push and pull
request. The workflow is `.github/workflows/ci.yml`.

## License

The code is released under the MIT license. See `LICENSE`.

The photos are not MIT. Each photo in `assets/images/` keeps the terms of its
Wikimedia Commons license and author. The full list is in
`assets/credits/PHOTO_CREDITS.md`. Keep the credits if you reuse a photo.
