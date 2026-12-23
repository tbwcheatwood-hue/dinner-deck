import 'dart:io';

import 'package:dinner_deck/core/engine.dart';
import 'package:dinner_deck/data/database.dart';
import 'package:dinner_deck/data/repository.dart';
import 'package:dinner_deck/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A bowl, wrap or salad takes most of its food from cook-once components.
/// The estimate must count the component ingredients, not only the few items
/// the recipe lists itself.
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
    dir = await Directory.systemTemp.createTemp('dinner_deck_nutrition');
    final database = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'nutrition.db'),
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

  test('a component bowl counts its component ingredients', () async {
    await controller.loadNutrition('cat-bowl-001');
    final recipe = controller.recipeById['cat-bowl-001'];
    expect(recipe, isNotNull, reason: 'catalog bowl is missing');
    final bowl = recipe!;
    expect(bowl.components, isNotEmpty);

    final ownOnly = PlannerEngine.estimateRecipeNutrition(
      bowl,
      controller.ingredientById,
    );
    final withComponents = PlannerEngine.estimateRecipeNutrition(
      bowl,
      controller.ingredientById,
      componentById: controller.componentById,
    );

    // The bowl's own list is greens and dressing only.
    expect(ownOnly.kcalPerServing, lessThan(200));
    expect(withComponents.kcalPerServing, greaterThan(500));
    expect(withComponents.proteinPerServing, greaterThan(30));
    expect(
      withComponents.matchedIngredientCount,
      greaterThan(ownOnly.matchedIngredientCount),
    );

    // Every component the bowl uses must carry its ingredient list.
    for (final use in bowl.components) {
      final def = controller.componentById[use.componentId];
      expect(def, isNotNull, reason: use.componentId);
      expect(def!.ingredients, isNotEmpty, reason: use.componentId);
    }

    // The controller path used by the UI gives the same figure.
    final loaded = await controller.loadNutrition(bowl.id);
    expect(loaded.kcalPerServing, greaterThan(500));
  });

  test('component ingredients count in the cost estimate', () async {
    await controller.loadNutrition('cat-bowl-001');
    final bowl = controller.recipeById['cat-bowl-001']!;
    final ownOnly = PlannerEngine.estimateRecipeCost(
      bowl,
      controller.ingredientById,
    );
    final withComponents = PlannerEngine.estimateRecipeCost(
      bowl,
      controller.ingredientById,
      componentById: controller.componentById,
    );
    expect(ownOnly, isNotNull);
    expect(withComponents, isNotNull);
    expect(withComponents!, greaterThan(ownOnly!));
    final perServing = withComponents / bowl.baseServings;
    expect(perServing, inInclusiveRange(1.0, 12.0));
  });

  test('a meat component raises protein and keeps the diet tags honest', () async {
    await controller.loadNutrition('cat-wrap-001');
    final wrap = controller.recipeById['cat-wrap-001']!;
    final estimate = PlannerEngine.estimateRecipeNutrition(
      wrap,
      controller.ingredientById,
      componentById: controller.componentById,
    );
    expect(estimate.proteinPerServing, greaterThan(25));
    expect(wrap.dietTags, isNot(contains('vegan')));
    expect(wrap.dietTags, isNot(contains('vegetarian')));
  });
}
