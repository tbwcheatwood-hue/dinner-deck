import 'dart:math' as math;

import '../data/models.dart';

class DiscoveryFilters {
  const DiscoveryFilters({
    this.mealType = MealSlot.dinner,
    this.maxMinutes = 180,
    this.minServings = 1,
    this.cuisine,
    this.cost,
    this.dietTags = const {},
    this.excludedAllergens = const {},
    this.equipment = const {},
    this.availableIngredientIds = const {},
    this.favoritesOnly = false,
  });

  final MealSlot mealType;
  final int maxMinutes;
  final int minServings;
  final String? cuisine;
  final String? cost;
  final Set<String> dietTags;
  final Set<String> excludedAllergens;
  final Set<String> equipment;
  final Set<String> availableIngredientIds;
  final bool favoritesOnly;

  bool get isDefault =>
      mealType == MealSlot.dinner &&
      maxMinutes == 180 &&
      minServings == 1 &&
      cuisine == null &&
      cost == null &&
      dietTags.isEmpty &&
      excludedAllergens.isEmpty &&
      equipment.isEmpty &&
      availableIngredientIds.isEmpty &&
      !favoritesOnly;

  DiscoveryFilters copyWith({
    MealSlot? mealType,
    int? maxMinutes,
    int? minServings,
    String? cuisine,
    bool clearCuisine = false,
    String? cost,
    bool clearCost = false,
    Set<String>? dietTags,
    Set<String>? excludedAllergens,
    Set<String>? equipment,
    Set<String>? availableIngredientIds,
    bool? favoritesOnly,
  }) => DiscoveryFilters(
    mealType: mealType ?? this.mealType,
    maxMinutes: maxMinutes ?? this.maxMinutes,
    minServings: minServings ?? this.minServings,
    cuisine: clearCuisine ? null : (cuisine ?? this.cuisine),
    cost: clearCost ? null : (cost ?? this.cost),
    dietTags: dietTags ?? this.dietTags,
    excludedAllergens: excludedAllergens ?? this.excludedAllergens,
    equipment: equipment ?? this.equipment,
    availableIngredientIds:
        availableIngredientIds ?? this.availableIngredientIds,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
  );
}

class RankedRecipe {
  const RankedRecipe({
    required this.recipe,
    required this.score,
    required this.reason,
  });

  final Recipe recipe;
  final int score;
  final String reason;
}

class PlannerEngine {
  const PlannerEngine._();

  static const _pantryStaples = {
    'salt',
    'black-pepper',
    'olive-oil',
    'vegetable-oil',
    'sugar',
    'flour',
  };

  static const _categoryOrder = [
    'produce',
    'proteins',
    'dairy',
    'frozen',
    'dry goods',
    'bakery',
    'pantry',
    'other',
  ];

  static List<RankedRecipe> rankRecipes({
    required List<Recipe> recipes,
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipeById,
    required Map<String, Ingredient> ingredientById,
    required Set<String> favorites,
    required Set<String> skippedRecipeIds,
    required DiscoveryFilters filters,
    Set<String> inventoryIngredientIds = const {},
    String searchQuery = '',
  }) {
    final selectedRecipes = meals
        .where((m) => m.recipeId != null && recipeById.containsKey(m.recipeId))
        .map((m) => (meal: m, recipe: recipeById[m.recipeId]!))
        .toList();
    final selectedRecipeIds = selectedRecipes.map((e) => e.recipe.id).toSet();
    final sharedIngredientCounts = <String, int>{};
    final sharedComponentMeals =
        <String, List<({ScheduledMeal meal, Recipe recipe})>>{};
    for (final entry in selectedRecipes) {
      for (final ing in entry.recipe.ingredients) {
        sharedIngredientCounts[ing.ingredientId] =
            (sharedIngredientCounts[ing.ingredientId] ?? 0) + 1;
      }
      for (final comp in entry.recipe.components) {
        sharedComponentMeals.putIfAbsent(comp.componentId, () => []).add(entry);
      }
    }

    final query = searchQuery.trim().toLowerCase();
    final ranked = <RankedRecipe>[];
    for (final recipe in recipes) {
      if (skippedRecipeIds.contains(recipe.id)) continue;
      if (selectedRecipeIds.contains(recipe.id)) continue;
      if (!recipe.mealTypes.contains(filters.mealType.name)) continue;
      if (recipe.totalMinutes > filters.maxMinutes) continue;
      if (recipe.baseServings < filters.minServings) continue;
      if (filters.cuisine != null &&
          filters.cuisine!.isNotEmpty &&
          recipe.cuisine != filters.cuisine) {
        continue;
      }
      if (filters.cost != null) {
        if (filters.cost == 'budget' && recipe.costTier != 'budget') continue;
        if (filters.cost == 'moderate' && recipe.costTier == 'splurge') {
          continue;
        }
      }
      if (!filters.dietTags.every(recipe.dietTags.contains)) continue;
      if (filters.excludedAllergens.any(recipe.allergenTags.contains)) continue;
      if (filters.favoritesOnly && !favorites.contains(recipe.id)) continue;
      if (filters.equipment.isNotEmpty &&
          !filters.equipment.every(recipe.equipment.contains)) {
        continue;
      }
      if (filters.availableIngredientIds.isNotEmpty) {
        final usesAvailable = recipe.ingredients.any(
          (i) => filters.availableIngredientIds.contains(i.ingredientId),
        );
        if (!usesAvailable) continue;
      }
      if (query.isNotEmpty) {
        final haystack = [
          recipe.title,
          recipe.subtitle,
          recipe.cuisine,
          ...recipe.tags,
          ...recipe.ingredients.map(
            (i) => ingredientById[i.ingredientId]?.name ?? '',
          ),
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) continue;
      }

      var score = 0;
      final reasons = <String>[];
      ({ScheduledMeal meal, Recipe recipe})? componentMatch;
      for (final comp in recipe.components) {
        final prior = sharedComponentMeals[comp.componentId];
        if (prior == null || prior.isEmpty) continue;
        componentMatch ??= prior.first;
        score += 45;
        if (reasons.isEmpty) {
          final def = comp.componentId
              .replaceFirst('component-', '')
              .replaceAll('-', ' ');
          reasons.add(
            'Uses the same $def as ${weekdayName(prior.first.meal.date)}’s ${prior.first.meal.slot.label.toLowerCase()}',
          );
        }
      }
      var sharedIngredients = 0;
      for (final ing in recipe.ingredients) {
        if ((sharedIngredientCounts[ing.ingredientId] ?? 0) > 0) {
          sharedIngredients++;
        }
      }
      if (sharedIngredients > 0) {
        score += sharedIngredients * 5;
        if (reasons.isEmpty) {
          reasons.add(
            'Shares $sharedIngredients ${sharedIngredients == 1 ? 'ingredient' : 'ingredients'} with your week',
          );
        }
      }
      final newIngredients = recipe.ingredients
          .where(
            (i) =>
                !_pantryStaples.contains(i.ingredientId) &&
                !inventoryIngredientIds.contains(i.ingredientId) &&
                (sharedIngredientCounts[i.ingredientId] ?? 0) == 0,
          )
          .length;
      if (newIngredients <= 2) {
        score += 14;
        if (reasons.isEmpty) {
          reasons.add(
            newIngredients == 0
                ? 'Everything is already on your list'
                : 'Only ${_numberWord(newIngredients)} additional ${newIngredients == 1 ? 'ingredient' : 'ingredients'} needed',
          );
        }
      }
      if (recipe.totalMinutes <= 30) score += 6;
      if (recipe.tags.contains('batch-friendly')) score += 4;
      if (favorites.contains(recipe.id)) score += 3;
      if (componentMatch == null && sharedIngredients == 0) {
        reasons.add(
          recipe.isQuick
              ? 'Quick enough for a weeknight'
              : 'A complete, practical dinner',
        );
      }
      ranked.add(
        RankedRecipe(recipe: recipe, score: score, reason: reasons.first),
      );
    }
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.recipe.title.compareTo(b.recipe.title);
    });
    return ranked;
  }

  static PrepProposal proposePrep({
    required MealPlan plan,
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipes,
    required Map<String, ComponentDef> components,
    DateTime? prepDate,
  }) {
    final eligible = meals
        .where(
          (m) =>
              m.kind == MealKind.recipe &&
              m.recipeId != null &&
              recipes.containsKey(m.recipeId) &&
              m.status != MealStatus.completed &&
              m.status != MealStatus.cooked,
        )
        .toList();
    final usesByComponent =
        <String, List<({ScheduledMeal meal, double qty, QuantityUnit unit})>>{};
    for (final meal in eligible) {
      final recipe = recipes[meal.recipeId]!;
      for (final use in recipe.components) {
        if (!components.containsKey(use.componentId)) continue;
        final planned = use.quantityPerServing * meal.servings;
        if (planned <= 0) continue;
        usesByComponent.putIfAbsent(use.componentId, () => []).add((
          meal: meal,
          qty: planned,
          unit: use.unit,
        ));
      }
    }
    final sharedIds = usesByComponent.entries
        .where((e) => e.value.map((x) => x.meal.id).toSet().length >= 2)
        .map((e) => e.key)
        .toList();
    if (sharedIds.isEmpty) {
      return PrepProposal(
        date: prepDate ?? plan.weekStart,
        title: 'Prep session',
        componentIds: const [],
        mealIds: const [],
        tasks: const [],
        totalMinutes: 0,
        mealCount: 0,
      );
    }
    // Keep library order stable, then a deterministic date.
    sharedIds.sort((a, b) {
      final defA = components[a]!;
      final defB = components[b]!;
      return defA.name.compareTo(defB.name);
    });
    final proposedDate = dateOnly(prepDate ?? plan.weekStart);
    final rawTasks = <_TaskDraft>[];
    for (final componentId in sharedIds) {
      final def = components[componentId]!;
      final uses = usesByComponent[componentId]!;
      final total = uses.fold<double>(0, (sum, use) {
        final converted = convertQuantity(
          use.qty,
          use.unit,
          def.unit,
          ingredient: null,
        );
        return sum + (converted ?? use.qty);
      });
      rawTasks.add(
        _TaskDraft(
          componentId: componentId,
          def: def,
          plannedYield: total,
          duration: def.prepMinutes,
        ),
      );
    }
    final scheduled = _scheduleTasks(rawTasks);
    final mealIds =
        <String>{
          for (final id in sharedIds)
            for (final use in usesByComponent[id]!) use.meal.id,
        }.toList()..sort((a, b) {
          final ma = eligible.firstWhere((m) => m.id == a);
          final mb = eligible.firstWhere((m) => m.id == b);
          return _compareMeals(ma, mb);
        });

    return PrepProposal(
      date: proposedDate,
      title: '${weekdayName(proposedDate)} prep',
      componentIds: sharedIds,
      mealIds: mealIds,
      tasks: scheduled.tasks,
      totalMinutes: scheduled.totalMinutes,
      mealCount: mealIds.length,
    );
  }

  static _ScheduleResult _scheduleTasks(List<_TaskDraft> drafts) {
    final scheduled = <_ScheduledTask>[];
    final tasks = <PrepTask>[];
    for (var i = 0; i < drafts.length; i++) {
      final draft = drafts[i];
      var start = 0;
      while (true) {
        final end = start + draft.duration;
        final conflict = scheduled.any(
          (other) =>
              other.start < end &&
              start < other.end &&
              draft.def.equipment.any(other.draft.def.equipment.contains),
        );
        if (!conflict) break;
        final nextStart = scheduled
            .where(
              (o) =>
                  draft.def.equipment.any(o.draft.def.equipment.contains) &&
                  o.start >= start,
            )
            .map((o) => o.end)
            .fold<int?>(null, (min, e) => min == null ? e : math.min(min, e));
        start = nextStart ?? (start + 5);
      }
      scheduled.add(_ScheduledTask(draft, start, start + draft.duration));
    }
    scheduled.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return a.draft.componentId.compareTo(b.draft.componentId);
    });
    for (var i = 0; i < scheduled.length; i++) {
      final s = scheduled[i];
      tasks.add(
        PrepTask(
          id: 'task_${s.draft.componentId}',
          sessionId: '',
          componentId: s.draft.componentId,
          name: s.draft.def.name,
          plannedYield: s.draft.plannedYield,
          unit: s.draft.def.unit,
          durationMinutes: s.draft.duration,
          equipment: s.draft.def.equipment,
          scheduledStartMinutes: s.start,
          status: 'pending',
          sortOrder: i,
          storageNote: s.draft.def.storageGuidance,
        ),
      );
    }
    final total = scheduled.isEmpty
        ? 0
        : scheduled.map((s) => s.end).reduce(math.max);
    return _ScheduleResult(tasks, total);
  }

  static List<String> prepWarnings({
    required List<PrepSession> sessions,
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipes,
    required Map<String, PreparedLot> lots,
    required List<Allocation> allocations,
  }) {
    final warnings = <String>[];
    for (final session in sessions) {
      if (session.status == PrepStatus.completed) continue;
      for (final meal in meals) {
        if (meal.recipeId == null) continue;
        final recipe = recipes[meal.recipeId];
        if (recipe == null) continue;
        final sessionComponentIds = session.tasks
            .map((t) => t.componentId)
            .toSet();
        final uses = recipe.components.where(
          (c) => sessionComponentIds.contains(c.componentId),
        );
        if (uses.isNotEmpty && meal.date.isBefore(session.date)) {
          final names = uses
              .map(
                (u) => session.tasks
                    .firstWhere((t) => t.componentId == u.componentId)
                    .name,
              )
              .join(', ');
          warnings.add(
            '${weekdayName(meal.date)}’s ${meal.slot.label.toLowerCase()} is before its prep session and depends on $names.',
          );
        }
      }
    }
    final byLot = <String, double>{};
    for (final a in allocations.where((a) => a.consumedAt == null)) {
      byLot[a.preparedLotId] = (byLot[a.preparedLotId] ?? 0) + a.quantity;
    }
    for (final e in byLot.entries) {
      final lot = lots[e.key];
      if (lot != null && e.value > lot.actualQty + 0.0001) {
        warnings.add(
          '${lot.name} has more reserved portions than its recorded yield. Fix the allocations before cooking.',
        );
      }
    }
    for (final meal in meals) {
      final mealAllocations = allocations
          .where((a) => a.mealId == meal.id && a.consumedAt == null)
          .toList();
      for (final a in mealAllocations) {
        final lot = lots[a.preparedLotId];
        if (lot?.expiryEstimate != null &&
            dateOnly(meal.date).isAfter(dateOnly(lot!.expiryEstimate!))) {
          warnings.add(
            '${weekdayName(meal.date)}’s meal is planned after the estimated storage window for ${lot.name}. This is an estimate, not a food-safety guarantee.',
          );
        }
      }
    }
    return warnings;
  }

  static List<MealConflict> allocationConflicts({
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipes,
    required List<PreparedLot> lots,
    required List<Allocation> allocations,
  }) {
    final conflicts = <MealConflict>[];
    final lotById = {for (final lot in lots) lot.id: lot};
    final byMealComponent = <String, double>{};
    for (final a in allocations) {
      final key = '${a.mealId}:${a.componentId}';
      byMealComponent[key] = (byMealComponent[key] ?? 0) + a.quantity;
    }
    for (final meal in meals) {
      if (meal.recipeId == null) continue;
      final recipe = recipes[meal.recipeId];
      if (recipe == null) continue;
      for (final use in recipe.components) {
        // Only prepped components can have a shortfall. Fresh components such
        // as a drizzle or quick pickle are made on the night and never
        // allocated from a prep lot.
        final wasPrepped = lots.any(
          (lot) => lot.componentId == use.componentId,
        );
        if (!wasPrepped) continue;
        final needed = use.quantityPerServing * meal.servings;
        final got = allocations
            .where(
              (a) =>
                  a.mealId == meal.id &&
                  a.componentId == use.componentId &&
                  a.consumedAt == null,
            )
            .fold<double>(0, (sum, a) => sum + a.quantity);
        if (got + 0.0001 < needed) {
          final def = use.componentId
              .replaceFirst('component-', '')
              .replaceAll('-', ' ');
          conflicts.add(
            MealConflict(
              type: 'uncovered-component',
              mealId: meal.id,
              message:
                  '${weekdayName(meal.date)}’s ${meal.slot.label.toLowerCase()} still needs ${formatQuantity(needed - got, use.unit)} of $def.',
            ),
          );
        }
      }
    }
    final reservedByLot = <String, double>{};
    for (final a in allocations.where((a) => a.consumedAt == null)) {
      reservedByLot[a.preparedLotId] =
          (reservedByLot[a.preparedLotId] ?? 0) + a.quantity;
    }
    for (final entry in reservedByLot.entries) {
      final lot = lotById[entry.key];
      if (lot != null && entry.value > lot.actualQty + 0.0001) {
        conflicts.add(
          MealConflict(
            type: 'over-allocated-lot',
            taskId: lot.sessionId,
            severity: ConflictSeverity.blocking,
            message:
                '${lot.name} is reserved ${formatQuantity(entry.value, lot.unit)} but only ${formatQuantity(lot.actualQty, lot.unit)} was made.',
          ),
        );
      }
    }
    return conflicts;
  }

  static List<ShoppingLine> buildShoppingLines({
    required MealPlan plan,
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipes,
    required Map<String, Ingredient> ingredients,
    required List<ShoppingItem> existingItems,
    required List<InventoryLot> inventory,
    required bool inventoryEnabled,
  }) {
    final totals = <String, _ShoppingDraft>{};
    for (final meal in meals) {
      if (meal.kind != MealKind.recipe || meal.recipeId == null) continue;
      final recipe = recipes[meal.recipeId];
      if (recipe == null) continue;
      final factor = meal.servings / recipe.baseServings;
      for (final ri in recipe.ingredients) {
        final ingredient = ingredients[ri.ingredientId];
        if (ingredient == null) continue;
        final converted = convertQuantity(
          ri.quantity * factor,
          ri.unit,
          ingredient.canonicalUnit,
          ingredient: ingredient,
        );
        final qty = converted ?? ri.quantity * factor;
        final unit = converted == null ? ri.unit : ingredient.canonicalUnit;
        final key = '${ingredient.id}:${unit.name}';
        totals.putIfAbsent(
          key,
          () => _ShoppingDraft(
            ingredient: ingredient,
            quantity: 0,
            unit: unit,
            unsupported:
                converted == null && ri.unit != ingredient.canonicalUnit,
          ),
        );
        totals[key]!.quantity += qty;
      }
    }

    final inventoryByKey = <String, double>{};
    if (inventoryEnabled) {
      for (final lot in inventory) {
        final ingredient = ingredients[lot.ingredientId];
        if (ingredient == null) continue;
        final converted = convertQuantity(
          lot.remaining,
          lot.unit,
          ingredient.canonicalUnit,
          ingredient: ingredient,
        );
        if (converted == null) continue;
        final key = '${ingredient.id}:${ingredient.canonicalUnit.name}';
        inventoryByKey[key] = (inventoryByKey[key] ?? 0) + converted;
      }
    }

    final existingByStable = {
      for (final item in existingItems.where((i) => !i.manual))
        '${item.ingredientId}:${item.unit.name}': item,
    };

    final lines = <ShoppingLine>[];
    for (final entry in totals.entries) {
      final draft = entry.value;
      final ingredient = draft.ingredient;
      final available = inventoryByKey[entry.key] ?? 0;
      final needed = draft.quantity;
      final remaining = math.max(0.0, needed - available);
      final stableIngredientKey = entry.key;
      final existing = existingByStable[stableIngredientKey];
      String? packageSuggestion;
      if (ingredient.packageSize != null && remaining > 0) {
        final pkg = ingredient.packageSize!;
        final pkgUnit = ingredient.packageUnit ?? ingredient.canonicalUnit;
        final pkgInLineUnit = convertQuantity(
          pkg,
          pkgUnit,
          draft.unit,
          ingredient: ingredient,
        );
        if (pkgInLineUnit != null && pkgInLineUnit > 0) {
          final count = (remaining / pkgInLineUnit).ceil();
          packageSuggestion = count == 1
              ? 'Optional size check: one ${formatQuantity(pkg, pkgUnit)} pack'
              : 'Optional size check: $count × ${formatQuantity(pkg, pkgUnit)} packs';
        }
      }
      lines.add(
        ShoppingLine(
          ingredientId: ingredient.id,
          name: ingredient.name,
          quantity: remaining,
          unit: draft.unit,
          category: ingredient.category,
          checked: existing?.checked ?? false,
          manual: false,
          itemId:
              existing?.id ??
              'shop:${plan.id}:${ingredient.id}:${draft.unit.name}',
          packageSuggestion: packageSuggestion,
          fromInventory: math.min(needed, available),
          unsupportedConversion: draft.unsupported,
          note: available > 0
              ? 'Using ${formatQuantity(math.min(needed, available), draft.unit)} of confirmed pantry stock'
              : '',
        ),
      );
    }
    for (final item in existingItems.where((i) => i.manual)) {
      lines.add(
        ShoppingLine(
          ingredientId: item.ingredientId,
          name: item.name,
          quantity: item.quantity,
          unit: item.unit,
          category: item.category,
          checked: item.checked,
          manual: true,
          itemId: item.id,
          note: item.note,
        ),
      );
    }
    lines.sort((a, b) {
      final catA = _categoryOrder.indexOf(a.category);
      final catB = _categoryOrder.indexOf(b.category);
      final c = (catA < 0 ? 99 : catA).compareTo(catB < 0 ? 99 : catB);
      if (c != 0) return c;
      if (a.manual != b.manual) return a.manual ? 1 : -1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return lines;
  }

  static List<ShoppingItem> toShoppingItems({
    required String planId,
    required List<ShoppingLine> lines,
    required Map<String, Ingredient> ingredients,
  }) {
    var index = 0;
    return lines.where((line) => !line.manual).map((line) {
      return ShoppingItem(
        id:
            line.itemId ??
            'shop:$planId:${line.ingredientId}:${line.unit.name}',
        planId: planId,
        ingredientId: line.ingredientId,
        name: line.name,
        quantity: line.quantity,
        unit: line.unit,
        category: line.category,
        checked: line.checked,
        manual: false,
        note: line.unsupportedConversion
            ? 'Unit conversion is not reviewed; check the shelf quantity yourself.'
            : line.note,
        createdAt: DateTime.now(),
        sortOrder: index++,
      );
    }).toList();
  }

  static List<Recipe> buildWeekProposal({
    required List<Recipe> recipes,
    required Map<String, Recipe> recipeById,
    required Map<String, Ingredient> ingredientById,
    required Set<String> favorites,
    required DiscoveryFilters filters,
    int days = 5,
  }) {
    final chosen = <Recipe>[];
    final skipped = <String>{};
    final hypotheticalMeals = <ScheduledMeal>[];
    final base = dateOnly(DateTime.now());
    for (var day = 0; day < days; day++) {
      final ranked = rankRecipes(
        recipes: recipes,
        meals: hypotheticalMeals,
        recipeById: recipeById,
        ingredientById: ingredientById,
        favorites: favorites,
        skippedRecipeIds: skipped,
        filters: filters,
      );
      if (ranked.isEmpty) break;
      final pick = ranked.first.recipe;
      chosen.add(pick);
      skipped.add(pick.id);
      hypotheticalMeals.add(
        ScheduledMeal(
          id: 'hypothetical-$day',
          planId: 'preview',
          date: addDays(base, day),
          slot: filters.mealType,
          kind: MealKind.recipe,
          recipeId: pick.id,
          servings: pick.baseServings,
          status: MealStatus.planned,
          sortOrder: 0,
          createdAt: DateTime.now(),
        ),
      );
    }
    return chosen;
  }

  static List<String> mealOrderingIssues({
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipes,
    required List<PrepSession> sessions,
  }) {
    final issues = <String>[];
    for (final session in sessions) {
      if (session.status == PrepStatus.completed) continue;
      final componentIds = session.tasks.map((t) => t.componentId).toSet();
      for (final meal in meals) {
        if (meal.recipeId == null) continue;
        final recipe = recipes[meal.recipeId];
        if (recipe == null) continue;
        final dependencies = recipe.components.where(
          (c) => componentIds.contains(c.componentId),
        );
        if (dependencies.isNotEmpty && meal.date.isBefore(session.date)) {
          issues.add(
            '${weekdayName(meal.date)}’s ${meal.slot.label.toLowerCase()} is before the ${weekdayName(session.date)} prep session.',
          );
        }
      }
    }
    return issues;
  }

  static int _compareMeals(ScheduledMeal a, ScheduledMeal b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    final slotOrder = {
      MealSlot.breakfast: 0,
      MealSlot.lunch: 1,
      MealSlot.dinner: 2,
      MealSlot.snack: 3,
    };
    final bySlot = (slotOrder[a.slot] ?? 9).compareTo(slotOrder[b.slot] ?? 9);
    if (bySlot != 0) return bySlot;
    final bySort = a.sortOrder.compareTo(b.sortOrder);
    if (bySort != 0) return bySort;
    return a.id.compareTo(b.id);
  }

  static String weekdayName(DateTime d) {
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[d.weekday - 1];
  }

  static String _numberWord(int n) => switch (n) {
    0 => 'no',
    1 => 'one',
    2 => 'two',
    3 => 'three',
    4 => 'four',
    _ => n.toString(),
  };
}

class _TaskDraft {
  const _TaskDraft({
    required this.componentId,
    required this.def,
    required this.plannedYield,
    required this.duration,
  });

  final String componentId;
  final ComponentDef def;
  final double plannedYield;
  final int duration;
}

class _ScheduledTask {
  const _ScheduledTask(this.draft, this.start, this.end);
  final _TaskDraft draft;
  final int start;
  final int end;
}

class _ScheduleResult {
  const _ScheduleResult(this.tasks, this.totalMinutes);
  final List<PrepTask> tasks;
  final int totalMinutes;
}

class _ShoppingDraft {
  _ShoppingDraft({
    required this.ingredient,
    required this.quantity,
    required this.unit,
    required this.unsupported,
  });

  final Ingredient ingredient;
  double quantity;
  final QuantityUnit unit;
  final bool unsupported;
}
