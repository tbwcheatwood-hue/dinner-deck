import 'dart:math' as math;

import '../data/models.dart';
import 'units.dart';

class DiscoveryFilters {
  const DiscoveryFilters({
    this.mealType = MealSlot.dinner,
    this.maxMinutes = 180,
    this.maxTotalMinutes,
    this.minServings = 1,
    this.cuisine,
    this.cost,
    this.costTiers = const {},
    this.dietTags = const {},
    this.excludedAllergens = const {},
    this.excludedDiets = const {},
    this.equipment = const {},
    this.availableIngredientIds = const {},
    this.matchStockMinPct = 0,
    this.sortBy = RecipeSort.relevance,
    this.favoritesOnly = false,
  });

  final MealSlot mealType;
  final int maxMinutes;

  /// Hard cap on prep plus cook minutes. Null means use [maxMinutes].
  final int? maxTotalMinutes;
  final int minServings;
  final String? cuisine;
  final String? cost;
  final Set<String> costTiers;
  final Set<String> dietTags;
  final Set<String> excludedAllergens;
  final Set<String> excludedDiets;
  final Set<String> equipment;
  final Set<String> availableIngredientIds;

  /// 0 to 100. Hide recipes below this share of ingredients already in stock.
  final int matchStockMinPct;
  final RecipeSort sortBy;
  final bool favoritesOnly;

  bool get isDefault =>
      mealType == MealSlot.dinner &&
      maxMinutes == 180 &&
      maxTotalMinutes == null &&
      minServings == 1 &&
      cuisine == null &&
      cost == null &&
      costTiers.isEmpty &&
      dietTags.isEmpty &&
      excludedAllergens.isEmpty &&
      excludedDiets.isEmpty &&
      equipment.isEmpty &&
      availableIngredientIds.isEmpty &&
      matchStockMinPct == 0 &&
      sortBy == RecipeSort.relevance &&
      !favoritesOnly;

  DiscoveryFilters copyWith({
    MealSlot? mealType,
    int? maxMinutes,
    int? maxTotalMinutes,
    bool clearMaxTotalMinutes = false,
    int? minServings,
    String? cuisine,
    bool clearCuisine = false,
    String? cost,
    bool clearCost = false,
    Set<String>? costTiers,
    Set<String>? dietTags,
    Set<String>? excludedAllergens,
    Set<String>? excludedDiets,
    Set<String>? equipment,
    Set<String>? availableIngredientIds,
    int? matchStockMinPct,
    RecipeSort? sortBy,
    bool? favoritesOnly,
  }) => DiscoveryFilters(
    mealType: mealType ?? this.mealType,
    maxMinutes: maxMinutes ?? this.maxMinutes,
    maxTotalMinutes: clearMaxTotalMinutes
        ? null
        : (maxTotalMinutes ?? this.maxTotalMinutes),
    minServings: minServings ?? this.minServings,
    cuisine: clearCuisine ? null : (cuisine ?? this.cuisine),
    cost: clearCost ? null : (cost ?? this.cost),
    costTiers: costTiers ?? this.costTiers,
    dietTags: dietTags ?? this.dietTags,
    excludedAllergens: excludedAllergens ?? this.excludedAllergens,
    excludedDiets: excludedDiets ?? this.excludedDiets,
    equipment: equipment ?? this.equipment,
    availableIngredientIds:
        availableIngredientIds ?? this.availableIngredientIds,
    matchStockMinPct: matchStockMinPct ?? this.matchStockMinPct,
    sortBy: sortBy ?? this.sortBy,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
  );
}

class RankedRecipe {
  const RankedRecipe({
    required this.recipe,
    required this.score,
    required this.reason,
    this.tags = const [],
    this.stockMatchPct = 0,
  });

  final Recipe recipe;
  final int score;
  final String reason;

  /// Short truthful labels such as "Shares roast chicken". Safe to show.
  final List<String> tags;

  /// 0 to 100. Share of ingredients already in stock.
  final int stockMatchPct;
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
    Set<String> expiringIngredientIds = const {},
    Map<String, int> ratings = const {},
    Map<String, int> cookCounts = const {},
    Map<String, DateTime?> lastCookedAt = const {},
    DateTime? now,
    String searchQuery = '',
  }) {
    final today = now ?? DateTime.now();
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
      if (filters.maxTotalMinutes != null &&
          recipe.totalMinutes > filters.maxTotalMinutes!) {
        continue;
      }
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
      if (filters.costTiers.isNotEmpty &&
          !filters.costTiers.contains(recipe.costTier)) {
        continue;
      }
      if (!filters.dietTags.every(recipe.dietTags.contains)) continue;
      if (filters.excludedDiets.any(recipe.dietTags.contains)) continue;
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
      final stockPct = _stockMatchPct(recipe, inventoryIngredientIds);
      if (filters.matchStockMinPct > 0 && stockPct < filters.matchStockMinPct) {
        continue;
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
      final tags = <String>[];
      ({ScheduledMeal meal, Recipe recipe})? componentMatch;
      for (final comp in recipe.components) {
        final prior = sharedComponentMeals[comp.componentId];
        if (prior == null || prior.isEmpty) continue;
        componentMatch ??= prior.first;
        score += 45;
        final def = comp.componentId
            .replaceFirst('component-', '')
            .replaceAll('-', ' ');
        tags.add('Shares $def');
        if (reasons.isEmpty) {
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
      final expiring = recipe.ingredients
          .where((i) => expiringIngredientIds.contains(i.ingredientId))
          .length;
      if (expiring > 0) {
        score += 30 + expiring * 5;
        tags.add('Uses $expiring expiring ${expiring == 1 ? 'item' : 'items'}');
        reasons.add(
          'Uses $expiring ${expiring == 1 ? 'ingredient' : 'ingredients'} that expire soon',
        );
      }
      final rating = ratings[recipe.id] ?? recipe.rating;
      if (rating != null && rating > 0) {
        score += rating * 4;
        if (rating >= 4) tags.add('Rated $rating');
      }
      final cooks = cookCounts[recipe.id] ?? recipe.cookCount;
      if (cooks > 0) score += math.min(cooks, 5) * 2;
      final lastCooked = lastCookedAt[recipe.id] ?? recipe.lastCookedAt;
      if (lastCooked != null) {
        final days = dateOnly(today).difference(dateOnly(lastCooked)).inDays;
        if (days >= 0 && days < 14) {
          // A strong cooldown keeps a recent favourite out of the deck for
          // two weeks without hiding it.
          score -= 140;
          tags.add('Cooked in the last two weeks');
        }
      }
      if (stockPct >= 60) {
        score += stockPct ~/ 5;
        tags.add('$stockPct% in stock');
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
      if (reasons.isEmpty) {
        reasons.add(
          recipe.isQuick
              ? 'Quick enough for a weeknight'
              : 'A complete, practical dinner',
        );
      }
      ranked.add(
        RankedRecipe(
          recipe: recipe,
          score: score,
          reason: reasons.first,
          tags: tags,
          stockMatchPct: stockPct,
        ),
      );
    }
    ranked.sort((a, b) => _compareRanked(a, b, filters.sortBy));
    return ranked;
  }

  static int _compareRanked(RankedRecipe a, RankedRecipe b, RecipeSort sortBy) {
    int byScore() => b.score.compareTo(a.score);
    final bySort = switch (sortBy) {
      RecipeSort.relevance => byScore(),
      RecipeSort.quickest => a.recipe.totalMinutes.compareTo(
        b.recipe.totalMinutes,
      ),
      RecipeSort.rating => (b.recipe.rating ?? 0).compareTo(
        a.recipe.rating ?? 0,
      ),
      RecipeSort.cheapest => _costRank(
        a.recipe.costTier,
      ).compareTo(_costRank(b.recipe.costTier)),
      RecipeSort.stockMatch => b.stockMatchPct.compareTo(a.stockMatchPct),
    };
    if (bySort != 0) return bySort;
    final second = byScore();
    if (second != 0) return second;
    return a.recipe.title.compareTo(b.recipe.title);
  }

  static int _costRank(String costTier) => switch (costTier) {
    'budget' => 0,
    'moderate' => 1,
    'splurge' => 2,
    _ => 3,
  };

  /// Share of a recipe's ingredients already in stock, 0 to 100.
  /// Pantry staples never count as missing.
  static int _stockMatchPct(Recipe recipe, Set<String> inventoryIngredientIds) {
    final relevant = recipe.ingredients
        .where((i) => !i.optional && !_pantryStaples.contains(i.ingredientId))
        .map((i) => i.ingredientId)
        .toSet();
    if (relevant.isEmpty) return 0;
    final have = relevant.where(inventoryIngredientIds.contains).length;
    return (have * 100 / relevant.length).round();
  }

  /// Short labels to show on a card, with the main reason as a fallback.
  static List<String> rankingReasonTags(RankedRecipe ranked) =>
      ranked.tags.isEmpty ? [ranked.reason] : ranked.tags;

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
              m.status != MealStatus.cooked &&
              m.sourceMealId == null,
        )
        .toList();
    final cookServings = cookServingsFor(meals);
    final usesByComponent =
        <String, List<({ScheduledMeal meal, double qty, QuantityUnit unit})>>{};
    for (final meal in eligible) {
      final recipe = recipes[meal.recipeId]!;
      for (final use in recipe.components) {
        if (!components.containsKey(use.componentId)) continue;
        final planned =
            use.quantityPerServing * (cookServings[meal.id] ?? meal.servings);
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
    bool aggregateLeftovers = true,
  }) {
    // A leftover night adds servings to its cook night instead of shopping
    // twice. Set [aggregateLeftovers] to false only to inspect raw rows.
    final cookServings = aggregateLeftovers
        ? cookServingsFor(meals)
        : <String, int>{for (final m in meals) m.id: m.servings};
    final totals = <String, _ShoppingDraft>{};
    for (final meal in meals) {
      if (meal.kind != MealKind.recipe || meal.recipeId == null) continue;
      if (aggregateLeftovers && meal.sourceMealId != null) continue;
      final recipe = recipes[meal.recipeId];
      if (recipe == null) continue;
      final servings = cookServings[meal.id] ?? meal.servings;
      final factor = recipe.baseServings <= 0
          ? 0.0
          : servings / recipe.baseServings;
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
      final existing = existingByStable[entry.key];

      String? packageSuggestion;
      int? packagesToBuy;
      double packageLeftover = 0;
      final packageSize = ingredient.packageSize;
      final packageUnit = ingredient.packageUnit ?? ingredient.canonicalUnit;
      double? packageInLineUnit;
      if (packageSize != null && packageSize > 0) {
        packageInLineUnit = convertQuantity(
          packageSize,
          packageUnit,
          draft.unit,
          ingredient: ingredient,
        );
      }
      if (remaining > 0 && packageSize != null && packageInLineUnit != null) {
        if (packageInLineUnit > 0) {
          final count = (remaining / packageInLineUnit).ceil();
          packagesToBuy = count;
          packageLeftover = math.max(
            0.0,
            count * packageInLineUnit - remaining,
          );
          packageSuggestion = count == 1
              ? 'Buy one ${formatQuantity(packageSize, packageUnit)} pack'
              : 'Buy $count × ${formatQuantity(packageSize, packageUnit)} packs';
        }
      }

      double? estCost;
      final costPerUnit = ingredient.estCostPerUnit;
      if (remaining > 0 && costPerUnit != null) {
        final canonicalNeeded = convertQuantity(
          remaining,
          draft.unit,
          ingredient.canonicalUnit,
          ingredient: ingredient,
        );
        if (canonicalNeeded != null) {
          var cost = canonicalNeeded * costPerUnit;
          if (packagesToBuy != null && packageSize != null) {
            final canonicalPack = convertQuantity(
              packageSize,
              packageUnit,
              ingredient.canonicalUnit,
              ingredient: ingredient,
            );
            if (canonicalPack != null) {
              cost = packagesToBuy * canonicalPack * costPerUnit;
            }
          }
          estCost = (cost * 100).roundToDouble() / 100;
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
          packagesToBuy: packagesToBuy,
          packageLeftoverQty: packageLeftover,
          estCost: estCost,
          aisleOrder: ingredient.aisleOrder,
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
      // Store order first, then the built-in aisle order as a fallback when
      // the catalog has not set a custom position.
      final aisleA = a.aisleOrder ?? 50;
      final aisleB = b.aisleOrder ?? 50;
      final byAisle = aisleA.compareTo(aisleB);
      if (byAisle != 0) return byAisle;
      final byCategory = _categoryRank(
        a.category,
      ).compareTo(_categoryRank(b.category));
      if (byCategory != 0) return byCategory;
      if (a.manual != b.manual) return a.manual ? 1 : -1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return lines;
  }

  static int _categoryRank(String category) {
    final index = _categoryOrder.indexOf(category);
    return index < 0 ? 99 : index;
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

  // -------------------------------------------------------------------------
  // Nutrition and cost
  // -------------------------------------------------------------------------

  /// Every ingredient a recipe eats, including the ingredients of the
  /// cook-once components it uses. Component amounts are listed per 100 g or
  /// 100 ml of the finished component, so they scale with the serving.
  static List<RecipeIngredient> _allIngredients(
    Recipe recipe,
    Map<String, ComponentDef> componentById,
  ) {
    final out = [...recipe.ingredients];
    final servings = recipe.baseServings > 0 ? recipe.baseServings : 1;
    for (final use in recipe.components) {
      final def = componentById[use.componentId];
      if (def == null) continue;
      final amount = convertQuantity(
        use.quantityPerServing * servings,
        use.unit,
        def.unit,
      );
      if (amount == null || amount <= 0) continue;
      final factor = amount / 100;
      for (final ri in def.ingredients) {
        out.add(ri.scaled(factor));
      }
    }
    return out;
  }

  /// Estimated nutrition for the whole recipe, from per-100 g ingredient
  /// data and reviewed unit conversions. Ingredients without data are left
  /// out, and [NutritionEstimate.isPartial] says so. No value is invented.
  ///
  /// When [componentById] holds a component's ingredient list, the recipe
  /// counts those ingredients too, so a bowl is not just its dressing.
  static NutritionEstimate estimateRecipeNutrition(
    Recipe recipe,
    Map<String, Ingredient> ingredientById, {
    Map<String, ComponentDef> componentById = const {},
  }) {
    var kcal = 0.0;
    var protein = 0.0;
    var carbs = 0.0;
    var fat = 0.0;
    var fiber = 0.0;
    var matched = 0;
    final ingredients = _allIngredients(recipe, componentById);
    for (final ri in ingredients) {
      final ingredient = ingredientById[ri.ingredientId];
      if (ingredient == null || !ingredient.hasNutrition) continue;
      final grams = UnitConverter.gramsFor(ri, ingredient);
      if (grams == null || grams <= 0) continue;
      matched++;
      final hundreds = grams / 100;
      kcal += (ingredient.kcalPer100g ?? 0) * hundreds;
      protein += (ingredient.proteinGPer100g ?? 0) * hundreds;
      carbs += (ingredient.carbsGPer100g ?? 0) * hundreds;
      fat += (ingredient.fatGPer100g ?? 0) * hundreds;
      fiber += (ingredient.fiberGPer100g ?? 0) * hundreds;
    }
    return NutritionEstimate(
      kcal: kcal,
      proteinG: protein,
      carbsG: carbs,
      fatG: fat,
      fiberG: fiber,
      servings: recipe.baseServings,
      ingredientCount: ingredients.length,
      matchedIngredientCount: matched,
    );
  }

  /// Estimated total cost of the recipe, in the same currency as
  /// [Ingredient.estCostPerUnit]. Null when no ingredient has a price.
  static double? estimateRecipeCost(
    Recipe recipe,
    Map<String, Ingredient> ingredientById, {
    Map<String, ComponentDef> componentById = const {},
  }) {
    var total = 0.0;
    var found = false;
    for (final ri in _allIngredients(recipe, componentById)) {
      final ingredient = ingredientById[ri.ingredientId];
      final costPerUnit = ingredient?.estCostPerUnit;
      if (ingredient == null || costPerUnit == null) continue;
      final amount = convertQuantity(
        ri.quantity,
        ri.unit,
        ingredient.canonicalUnit,
        ingredient: ingredient,
      );
      if (amount == null || amount <= 0) continue;
      total += amount * costPerUnit;
      found = true;
    }
    if (!found) return null;
    return (total * 100).roundToDouble() / 100;
  }

  /// Nutrition for a full plan. Leftover nights do not add nutrition twice;
  /// their servings are counted on the cook night.
  static NutritionEstimate estimatePlanNutrition({
    required List<ScheduledMeal> meals,
    required Map<String, Recipe> recipeById,
    required Map<String, Ingredient> ingredientById,
    Map<String, ComponentDef> componentById = const {},
  }) {
    final cookServings = cookServingsFor(meals);
    var kcal = 0.0;
    var protein = 0.0;
    var carbs = 0.0;
    var fat = 0.0;
    var fiber = 0.0;
    var cost = 0.0;
    var servingsTotal = 0;
    var ingredientCount = 0;
    var matchedCount = 0;
    for (final meal in meals) {
      if (meal.recipeId == null) continue;
      if (meal.sourceMealId != null &&
          cookServings.containsKey(meal.sourceMealId)) {
        continue;
      }
      final recipe = recipeById[meal.recipeId];
      if (recipe == null) continue;
      final base = estimateRecipeNutrition(
        recipe,
        ingredientById,
        componentById: componentById,
      );
      final servings = cookServings[meal.id] ?? meal.servings;
      final factor = recipe.baseServings <= 0
          ? 0.0
          : servings / recipe.baseServings;
      kcal += base.kcal * factor;
      protein += base.proteinG * factor;
      carbs += base.carbsG * factor;
      fat += base.fatG * factor;
      fiber += base.fiberG * factor;
      cost +=
          (estimateRecipeCost(
                recipe,
                ingredientById,
                componentById: componentById,
              ) ??
              0) *
          factor;
      servingsTotal += servings;
      ingredientCount += base.ingredientCount;
      matchedCount += base.matchedIngredientCount;
    }
    return NutritionEstimate(
      kcal: kcal,
      proteinG: protein,
      carbsG: carbs,
      fatG: fat,
      fiberG: fiber,
      cost: cost,
      servings: servingsTotal,
      ingredientCount: ingredientCount,
      matchedIngredientCount: matchedCount,
    );
  }

  /// Servings each cook night must produce. A leftover night adds its
  /// servings to the meal it points at. Dangling links count as their own
  /// meal so food is never dropped.
  static Map<String, int> cookServingsFor(List<ScheduledMeal> meals) {
    final byId = {for (final meal in meals) meal.id: meal};
    final out = <String, int>{};
    for (final meal in meals) {
      if (!meal.isLeftover) {
        out.putIfAbsent(meal.id, () => meal.servings);
        continue;
      }
      final parent = byId[meal.sourceMealId];
      if (parent == null) {
        out.putIfAbsent(meal.id, () => meal.servings);
        continue;
      }
      out[parent.id] = (out[parent.id] ?? parent.servings) + meal.servings;
    }
    return out;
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
