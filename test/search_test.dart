import 'dart:io';

import 'package:dinner_deck/data/database.dart';
import 'package:dinner_deck/data/models.dart';
import 'package:dinner_deck/data/repository.dart';
import 'package:dinner_deck/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Full-text search, facet filters, stock sorting and page totals.
void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(() {
    // The catalog comes from the asset bundle, so the test binding must be up.
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dinner_deck_search_all');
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

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('free text finds only recipes that mention the word', () async {
    await controller.searchNow(const RecipeSearchQuery(text: 'chicken'));
    expect(controller.libraryTotal, greaterThan(20));
    expect(controller.libraryResults, isNotEmpty);

    for (final summary in controller.libraryResults) {
      final recipe = controller.recipeById[summary.id];
      expect(recipe, isNotNull, reason: summary.id);
      final haystack = [
        recipe!.title,
        recipe.subtitle,
        ...recipe.tags,
        ...recipe.steps,
        for (final item in recipe.ingredients)
          controller.ingredientName(item.ingredientId),
      ].join(' ').toLowerCase();
      expect(
        haystack.contains('chicken'),
        isTrue,
        reason: '${summary.id} does not mention chicken',
      );
    }
  });

  test('a diet filter keeps only matching rows', () async {
    await controller.searchNow(
      const RecipeSearchQuery(dietTags: {'gluten-free'}),
    );
    final glutenFreeTotal = controller.libraryTotal;
    expect(glutenFreeTotal, greaterThan(0));

    await controller.searchNow(
      const RecipeSearchQuery(text: 'chicken', dietTags: {'gluten-free'}),
    );
    expect(controller.libraryTotal, greaterThan(0));
    expect(controller.libraryTotal, lessThanOrEqualTo(glutenFreeTotal));
    for (final summary in controller.libraryResults) {
      expect(summary.dietTags, contains('gluten-free'), reason: summary.id);
    }
  });

  test('sorting by stock puts the best match first', () async {
    await controller.ensureRecipes(['recipe-sunday-roast']);
    final recipe = controller.recipeById['recipe-sunday-roast'];
    expect(recipe, isNotNull);
    for (final item in recipe!.ingredients) {
      final ingredient = controller.ingredientById[item.ingredientId];
      expect(ingredient, isNotNull, reason: item.ingredientId);
      await controller.addInventory(
        ingredientId: ingredient!.id,
        quantity: 500,
        unit: ingredient.canonicalUnit,
        storage: 'fridge',
      );
    }

    await controller.searchNow(
      const RecipeSearchQuery(sortBy: RecipeSort.stockMatch),
    );
    final results = controller.libraryResults;
    expect(results, isNotEmpty);
    expect(results.first.stockMatchPct, greaterThanOrEqualTo(90));
    for (var i = 1; i < results.length; i++) {
      expect(
        results[i].stockMatchPct,
        lessThanOrEqualTo(results[i - 1].stockMatchPct),
        reason: 'stock order broke at $i',
      );
    }
  });

  test('a hidden diet in settings removes those recipes', () async {
    await controller.searchNow(const RecipeSearchQuery());
    final before = controller.libraryTotal;

    await controller.updateSettings(
      controller.settings.copyWith(excludedDiets: {'vegan'}),
    );
    await controller.searchNow(const RecipeSearchQuery());
    expect(controller.libraryTotal, lessThan(before));
    for (final summary in controller.libraryResults) {
      expect(
        summary.dietTags,
        isNot(contains('vegan')),
        reason: '${summary.id} is hidden by settings',
      );
    }
  });

  test('paging returns every row of a filtered search once', () async {
    await controller.searchNow(
      const RecipeSearchQuery(
        dietTags: {'vegan'},
        sortBy: RecipeSort.quickest,
      ),
    );
    final total = controller.libraryTotal;
    expect(total, greaterThan(30));

    final seen = <String>{};
    var guard = 0;
    do {
      for (final summary in controller.libraryResults) {
        seen.add(summary.id);
      }
      if (!controller.libraryHasMore) break;
      await controller.loadNextLibraryPage();
    } while (guard++ < 60);

    for (final summary in controller.libraryResults) {
      seen.add(summary.id);
    }
    expect(seen.length, total);
    expect(seen.length, controller.libraryResults.length);
  });

  test('clearing the search restores the plain list', () async {
    await controller.searchNow(const RecipeSearchQuery(text: 'chicken'));
    expect(controller.libraryQuery.text, 'chicken');

    await controller.clearSearch();
    expect(controller.libraryQuery.text, isEmpty);
    expect(controller.libraryResults.length, 30);
    expect(controller.libraryTotal, greaterThan(600));
  });
}
