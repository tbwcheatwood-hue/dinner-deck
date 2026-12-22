import 'dart:io';

import 'package:dinner_deck/data/database.dart';
import 'package:dinner_deck/data/models.dart';
import 'package:dinner_deck/data/repository.dart';
import 'package:dinner_deck/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _meatIngredients = {
  'chicken-breast',
  'chicken-thigh',
  'beef-mince',
  'turkey-mince',
  'pork-shoulder',
  'salmon',
  'white-fish',
  'shrimp',
  'lamb-mince',
  'bacon',
  'sausages',
};

const _meatComponents = {
  'component-herb-chicken',
  'component-pulled-pork',
  'component-spiced-beef',
  'component-turkey-meatballs',
  'component-baked-salmon',
  'component-shredded-chicken',
  'component-braised-lamb',
};

void main() {
  late Directory dir;

  setUpAll(() {
    // The catalog comes from the asset bundle, so the test binding must be up.
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dinner_deck_search');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  late AppController controller;

  setUp(() async {
    final database = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'search.db'),
    );
    controller = AppController(
      PlanRepository(database),
      clock: DateTime(2026, 1, 7, 12),
    );
    await controller.initialize();
    expect(controller.startupError, isNull);
    expect(controller.catalogVersion, greaterThan(0));
  });

  test('the vegan filter returns no recipe that contains meat', () async {
    await controller.searchNow(
      const RecipeSearchQuery(dietTags: {'vegan'}),
    );
    final results = controller.libraryResults;
    expect(results, isNotEmpty);
    expect(controller.libraryTotal, greaterThan(100));

    for (final summary in results) {
      expect(summary.dietTags, contains('vegan'), reason: summary.id);
      expect(
        summary.componentIds.toSet().intersection(_meatComponents),
        isEmpty,
        reason: '${summary.id} is tagged vegan but uses a meat component',
      );
    }

    // The catalog bowl and wrap rows take their protein from a component, so
    // they must not appear under the vegan filter.
    final veganIds = {for (final s in results) s.id};
    expect(veganIds.contains('cat-bowl-001'), isFalse);

    final meatIds = <String>{};
    for (final ingredient in controller.ingredients) {
      if (_meatIngredients.contains(ingredient.id)) meatIds.add(ingredient.id);
    }
    for (final summary in results) {
      final recipe = controller.recipeById[summary.id];
      if (recipe == null) continue;
      final ids = recipe.ingredients.map((i) => i.ingredientId).toSet();
      expect(ids.intersection(meatIds), isEmpty, reason: summary.id);
    }
  });

  test('the second page adds new rows and no duplicates', () async {
    await controller.searchNow(const RecipeSearchQuery());
    final firstPage = controller.libraryResults;
    expect(firstPage.length, 30);
    expect(controller.libraryTotal, greaterThan(600));
    expect(controller.libraryHasMore, isTrue);

    await controller.loadNextLibraryPage();
    final both = controller.libraryResults;
    expect(both.length, 60);
    expect(both.map((s) => s.id).toSet().length, 60);
    expect(
      both.take(30).map((s) => s.id).toList(),
      firstPage.map((s) => s.id).toList(),
    );
    expect(controller.libraryHasMore, isTrue);

    // A new search goes back to the first page.
    await controller.searchNow(const RecipeSearchQuery(text: 'chicken'));
    expect(controller.libraryResults.length, lessThanOrEqualTo(30));
    expect(controller.libraryResults.first.id, isNotEmpty);
  });

  test('a filtered search paginates with the same total', () async {
    await controller.searchNow(
      const RecipeSearchQuery(
        dietTags: {'vegan'},
        sortBy: RecipeSort.quickest,
      ),
    );
    final total = controller.libraryTotal;
    expect(total, greaterThan(30));
    expect(controller.libraryResults.length, 30);
    await controller.loadNextLibraryPage();
    expect(controller.libraryResults.length, 60);
    expect(controller.libraryTotal, total);
    expect(controller.libraryResults.map((s) => s.id).toSet().length, 60);
  });
}
