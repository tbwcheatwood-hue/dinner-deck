import 'package:dinner_deck/core/engine.dart';
import 'package:dinner_deck/data/models.dart';
import 'package:dinner_deck/data/seed_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('quantity conversion', () {
    test('mass and volume convert inside their dimension', () {
      expect(
        convertQuantity(1, QuantityUnit.kilogram, QuantityUnit.gram),
        1000,
      );
      expect(
        convertQuantity(500, QuantityUnit.gram, QuantityUnit.kilogram),
        0.5,
      );
      expect(
        convertQuantity(1, QuantityUnit.cup, QuantityUnit.milliliter),
        240,
      );
      expect(
        convertQuantity(3, QuantityUnit.teaspoon, QuantityUnit.tablespoon),
        1,
      );
    });

    test('unknown conversions return null', () {
      expect(convertQuantity(1, QuantityUnit.clove, QuantityUnit.gram), isNull);
      expect(
        convertQuantity(100, QuantityUnit.gram, QuantityUnit.milliliter),
        isNull,
      );
    });

    test('reviewed density allows mass to volume', () {
      const oil = Ingredient(
        id: 'oil',
        name: 'Oil',
        category: 'pantry',
        canonicalUnit: QuantityUnit.milliliter,
        densityGPerMl: 0.9,
      );
      final grams = convertQuantity(
        90,
        QuantityUnit.gram,
        QuantityUnit.milliliter,
        ingredient: oil,
      );
      expect(grams, closeTo(100, 0.001));
    });

    test('count equivalents use the ingredient table', () {
      final garlic = SeedData.ingredients.firstWhere((i) => i.id == 'garlic');
      final grams = convertQuantity(
        4,
        QuantityUnit.clove,
        QuantityUnit.piece,
        ingredient: garlic,
      );
      expect(grams, 4);
    });

    test('formatting keeps readable units', () {
      expect(formatQuantity(1500, QuantityUnit.gram), '1.5 kg');
      expect(formatQuantity(2.5, QuantityUnit.tablespoon), '2.5 tbsp');
    });
  });

  group('starter library', () {
    test('has at least 24 recipes with unique ids and ingredients', () {
      final recipes = SeedData.recipes;
      expect(recipes.length, greaterThanOrEqualTo(24));
      expect(recipes.map((r) => r.id).toSet().length, recipes.length);
      for (final recipe in recipes) {
        expect(recipe.ingredients, isNotEmpty, reason: recipe.title);
        expect(recipe.steps, isNotEmpty, reason: recipe.title);
        expect(recipe.imageAsset, startsWith('assets/images/'));
        for (final item in recipe.ingredients) {
          expect(
            SeedData.ingredients.any((i) => i.id == item.ingredientId),
            isTrue,
            reason: '${recipe.title} uses unknown ${item.ingredientId}',
          );
        }
      }
    });
  });

  group('planner engine', () {
    final recipes = {for (final r in SeedData.recipes) r.id: r};
    final ingredients = {for (final i in SeedData.ingredients) i.id: i};
    final date = DateTime(2026, 1, 5);

    ScheduledMeal meal(String id, String recipeId, int day) => ScheduledMeal(
      id: id,
      planId: 'plan',
      date: addDays(date, day),
      slot: MealSlot.dinner,
      kind: MealKind.recipe,
      recipeId: recipeId,
      servings: 2,
      status: MealStatus.planned,
      sortOrder: 0,
      createdAt: date,
    );

    test('shared components produce a prep proposal', () {
      final meals = [
        meal('m1', 'recipe-sunday-roast', 0),
        meal('m2', 'recipe-monday-bowl', 1),
        meal('m3', 'recipe-tuesday-wrap', 2),
        meal('m4', 'recipe-fish-tacos', 3),
        meal('m5', 'recipe-miso-noodles', 4),
      ];
      final proposal = PlannerEngine.proposePrep(
        plan: MealPlan(id: 'plan', weekStart: date, createdAt: date),
        meals: meals,
        recipes: recipes,
        components: {for (final c in SeedData.components) c.id: c},
        prepDate: date,
      );
      expect(proposal.componentIds, contains('component-herb-chicken'));
      expect(proposal.componentIds, contains('component-roasted-veg'));
      expect(proposal.componentIds, contains('component-herbed-grains'));
      expect(proposal.mealCount, greaterThanOrEqualTo(3));
      expect(proposal.tasks, isNotEmpty);
      expect(proposal.totalMinutes, greaterThan(0));
    });

    test('shopping lines merge the same ingredient across meals', () {
      final meals = [
        meal('m1', 'recipe-sunday-roast', 0),
        meal('m2', 'recipe-monday-bowl', 1),
        meal('m3', 'recipe-tuesday-wrap', 2),
      ];
      final lines = PlannerEngine.buildShoppingLines(
        plan: MealPlan(id: 'plan', weekStart: date, createdAt: date),
        meals: meals,
        recipes: recipes,
        ingredients: ingredients,
        existingItems: const [],
        inventory: const [],
        inventoryEnabled: false,
      );
      final chicken = lines
          .where((l) => l.ingredientId == 'chicken-breast')
          .toList();
      expect(chicken.length, 1);
      expect(chicken.single.quantity, greaterThan(0));
    });

    test('ranking never repeats a skipped recipe', () {
      final ranked = PlannerEngine.rankRecipes(
        recipes: SeedData.recipes
            .where((r) => r.mealTypes.contains('dinner'))
            .toList(),
        meals: const [],
        recipeById: recipes,
        ingredientById: ingredients,
        favorites: const {},
        skippedRecipeIds: {'recipe-sunday-roast'},
        filters: const DiscoveryFilters(),
      );
      expect(ranked.any((r) => r.recipe.id == 'recipe-sunday-roast'), isFalse);
      expect(ranked, isNotEmpty);
    });

    test('stock lowers the amount to buy on the shopping list', () {
      final meals = [meal('m1', 'recipe-sunday-roast', 0)];
      List<ShoppingLine> lines(List<InventoryLot> inventory, bool enabled) {
        return PlannerEngine.buildShoppingLines(
          plan: MealPlan(id: 'plan', weekStart: date, createdAt: date),
          meals: meals,
          recipes: recipes,
          ingredients: ingredients,
          existingItems: const [],
          inventory: inventory,
          inventoryEnabled: enabled,
        );
      }

      final withoutStock = lines(const [], false);
      final withStock = lines([
        InventoryLot(
          id: 'lot-chicken',
          ingredientId: 'chicken-breast',
          name: 'Chicken breast',
          quantity: 100,
          remaining: 100,
          unit: QuantityUnit.gram,
          enteredAt: date,
          storage: 'fridge',
        ),
      ], true);

      final plain = withoutStock.firstWhere(
        (l) => l.ingredientId == 'chicken-breast',
      );
      final stocked = withStock.firstWhere(
        (l) => l.ingredientId == 'chicken-breast',
      );
      expect(stocked.quantity, lessThan(plain.quantity));
      expect(stocked.fromInventory, greaterThan(0));
      expect(stocked.quantity, greaterThan(0));
    });
  });
}
