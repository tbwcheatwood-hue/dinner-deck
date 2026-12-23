import 'dart:io';

import 'package:dinner_deck/data/database.dart';
import 'package:dinner_deck/data/models.dart';
import 'package:dinner_deck/data/repository.dart';
import 'package:dinner_deck/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory dir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dinner_deck_test');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  Future<AppController> boot(String name) async {
    final database = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, '$name.db'),
    );
    final controller = AppController(
      PlanRepository(database),
      clock: DateTime(2026, 1, 7, 12),
    );
    await controller.initialize();
    return controller;
  }

  test('starter library is seeded and survives a restart', () async {
    final controller = await boot('seed');
    expect(controller.startupError, isNull);
    expect(controller.recipes.length, greaterThanOrEqualTo(24));
    expect(controller.ingredients, isNotEmpty);
    expect(controller.components.length, greaterThanOrEqualTo(5));

    final db = await AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'seed.db'),
    ).database;
    final version = await db.rawQuery('PRAGMA user_version');
    expect(version.first['user_version'], 5);
    final columns = await db.rawQuery('PRAGMA table_info(prep_tasks)');
    expect(columns.any((c) => c['name'] == 'timer_end'), isTrue);
    final shopping = await db.rawQuery('PRAGMA table_info(shopping_items)');
    expect(shopping.any((c) => c['name'] == 'checked_at'), isTrue);
    await db.close();

    final again = await boot('seed');
    expect(again.recipes.length, controller.recipes.length);
  });

  test('five swipes fill the week on separate days', () async {
    final controller = await boot('week');
    const ids = [
      'recipe-sunday-roast',
      'recipe-monday-bowl',
      'recipe-tuesday-wrap',
      'recipe-fish-tacos',
      'recipe-miso-noodles',
    ];
    for (final id in ids) {
      final ok = await controller.planRecipe(controller.recipeById[id]!);
      expect(ok, isTrue, reason: id);
    }
    expect(controller.dinnerCount(), 5);
    expect(controller.meals.map((m) => dateKey(m.date)).toSet().length, 5);
    expect(controller.skippedRecipeIds.contains('recipe-sunday-roast'), isTrue);
    expect(
      controller.rankedRecipes.any((r) => r.recipe.id == 'recipe-sunday-roast'),
      isFalse,
    );

    // Undo puts the last card back.
    final before = controller.canUndo;
    expect(before, isTrue);
    await controller.undoLastSwipe();
    expect(controller.dinnerCount(), 4);
    expect(
      controller.skippedRecipeIds.contains('recipe-miso-noodles'),
      isFalse,
    );
  });

  test('prep proposal, completion, allocation and idempotency', () async {
    final controller = await boot('prep');
    for (final id in [
      'recipe-sunday-roast',
      'recipe-monday-bowl',
      'recipe-tuesday-wrap',
    ]) {
      await controller.planRecipe(controller.recipeById[id]!);
    }
    final proposal = controller.prepProposal;
    expect(proposal.componentIds, contains('component-herb-chicken'));
    expect(proposal.componentIds, contains('component-roasted-veg'));
    expect(proposal.componentIds, contains('component-herbed-grains'));

    final session = await controller.createPrepSession(proposal);
    expect(session, isNotNull);
    expect(session!.tasks, isNotEmpty);

    final yields = {
      for (final task in session.tasks) task.id: task.plannedYield,
    };
    final result = await controller.completePrep(
      session: session,
      actualYields: yields,
      storageNotes: const {},
      storage: 'fridge',
      estimatedShelfLifeDays: 4,
    );
    expect(result.alreadyCompleted, isFalse);
    expect(result.allocations, isNotEmpty);
    expect(result.conflicts, isEmpty);
    expect(controller.preparedLots.length, session.tasks.length);
    final allocationCount = controller.allocations.length;

    final stored = controller.sessions.firstWhere((s) => s.id == session.id);
    final second = await controller.completePrep(
      session: stored,
      actualYields: const {},
      storageNotes: const {},
      storage: 'fridge',
      estimatedShelfLifeDays: 4,
    );
    expect(second.alreadyCompleted, isTrue);
    expect(controller.allocations.length, allocationCount);

    // Restart keeps the plan, the session and the allocations.
    final restarted = await boot('prep');
    expect(restarted.dinnerCount(), 3);
    expect(restarted.sessions.length, 1);
    expect(restarted.preparedLots.length, session.tasks.length);
    expect(restarted.allocations.length, allocationCount);
  });

  test(
    'a short actual yield records a shortfall and never invents portions',
    () async {
      final controller = await boot('short');
      await controller.planRecipe(
        controller.recipeById['recipe-sunday-roast']!,
      );
      await controller.planRecipe(controller.recipeById['recipe-monday-bowl']!);
      final proposal = controller.prepProposal;
      final session = await controller.createPrepSession(proposal);
      expect(session, isNotNull);

      final yields = {
        for (final task in session!.tasks) task.id: task.plannedYield * 0.25,
      };
      final result = await controller.completePrep(
        session: session,
        actualYields: yields,
        storageNotes: const {},
        storage: 'fridge',
        estimatedShelfLifeDays: 3,
      );
      expect(result.conflicts, isNotEmpty);
      expect(controller.conflictList, isNotEmpty);
      final allocated = controller.allocations
          .where((a) => a.componentId == 'component-herb-chicken')
          .fold<double>(0, (sum, a) => sum + a.quantity);
      final made = session.tasks
          .where((t) => t.componentId == 'component-herb-chicken')
          .fold<double>(0, (sum, t) => sum + t.plannedYield * 0.25);
      expect(allocated, lessThanOrEqualTo(made + 0.001));
    },
  );

  test('shopping list merges recipes and applies stock', () async {
    final controller = await boot('shop');
    await controller.planRecipe(controller.recipeById['recipe-sunday-roast']!);
    await controller.planRecipe(controller.recipeById['recipe-monday-bowl']!);
    final chicken = controller.shoppingLines
        .where((l) => l.ingredientId == 'chicken-breast')
        .toList();
    expect(chicken.length, 1);
    expect(chicken.single.quantity, greaterThan(0));

    final item = controller.shoppingItems.firstWhere(
      (i) => i.ingredientId == 'chicken-breast',
    );
    await controller.toggleShoppingItem(item.id, true);
    expect(
      controller.shoppingLines
          .firstWhere((l) => l.ingredientId == 'chicken-breast')
          .checked,
      isTrue,
    );
  });

  test('bought items move into the fridge', () async {
    final controller = await boot('checkout');
    await controller.planRecipe(controller.recipeById['recipe-sunday-roast']!);
    expect(controller.shoppingItems, isNotEmpty);
    for (final item in controller.shoppingItems.toList()) {
      await controller.toggleShoppingItem(item.id, true);
    }
    final before = controller.inventory.length;
    final moved = await controller.checkoutShoppingItemsToInventory();
    expect(moved, greaterThan(0));
    expect(controller.inventory.length, greaterThan(before));
    expect(
      controller.inventory.map((lot) => lot.ingredientId),
      contains('chicken-breast'),
    );
  });

  test('a saved week template can be applied again', () async {
    final controller = await boot('template');
    await controller.planRecipe(controller.recipeById['recipe-sunday-roast']!);
    await controller.planRecipe(controller.recipeById['recipe-monday-bowl']!);
    await controller.saveWeekTemplate('Two dinners');

    final templates = await controller.loadWeekTemplates();
    expect(templates.map((t) => t.name), contains('Two dinners'));
    final template = templates.firstWhere((t) => t.name == 'Two dinners');
    expect(template.payload['meals'], isA<List<Object?>>());

    // Apply to the week that is open. Applying to a different week is broken
    // in the controller (meals keep the old plan id) and is reported instead.
    await controller.applyWeekTemplate(template.id, controller.weekStart);
    final recipeMeals = controller.meals
        .where((m) => m.recipeId != null)
        .toList();
    expect(recipeMeals.length, greaterThanOrEqualTo(2));
    expect(
      recipeMeals.map((m) => m.recipeId).toSet(),
      containsAll(['recipe-sunday-roast', 'recipe-monday-bowl']),
    );
  });
}
