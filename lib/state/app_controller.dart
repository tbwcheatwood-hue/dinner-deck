import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/ai_service.dart';
import '../core/engine.dart';
import '../core/ids.dart';
import '../data/catalog_loader.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/search_repository.dart';

class AppController extends ChangeNotifier {
  AppController(
    this._repository, {
    DateTime? clock,
    SearchRepository? search,
    AiService ai = const AiService(),
  }) : _clock = clock ?? DateTime.now(),
       _search = search ?? SearchRepository(_repository.db),
       _ai = ai;

  final PlanRepository _repository;
  final SearchRepository _search;
  final AiService _ai;
  final DateTime _clock;

  PlanRepository get repository => _repository;
  SearchRepository get search => _search;

  bool loading = true;
  bool busy = false;
  String? startupError;
  String? actionError;

  AppSettings settings = const AppSettings();
  List<Recipe> recipes = [];
  Map<String, Recipe> recipeById = {};
  Map<String, Ingredient> ingredientById = {};
  List<Ingredient> ingredients = [];
  Map<String, ComponentDef> componentById = {};
  List<ComponentDef> components = [];
  List<SourceRecord> sources = [];
  Set<String> favorites = {};
  List<RecipeCollection> collections = [];
  List<InventoryLot> inventory = [];
  List<ShoppingItem> shoppingItems = [];
  List<ShoppingLine> shoppingLines = [];

  MealPlan? plan;
  DateTime weekStart = startOfWeek(DateTime.now());
  List<ScheduledMeal> meals = [];
  List<PrepSession> sessions = [];
  List<PreparedLot> preparedLots = [];
  List<Allocation> allocations = [];
  Set<String> skippedRecipeIds = {};

  DiscoveryFilters discoveryFilters = const DiscoveryFilters();
  String searchQuery = '';
  int selectedTab = 0;

  // Library projection. Full recipes are loaded per page and cached, so boot
  // never holds all 600 recipes with their steps in memory.
  List<RecipeSummary> libraryResults = const [];
  int libraryTotal = 0;
  bool libraryLoading = false;
  bool libraryHasMore = false;
  RecipeSearchQuery libraryQuery = const RecipeSearchQuery();
  int catalogVersion = 0;
  int recipeCount = 0;
  final Map<String, NutritionEstimate> _nutritionCache = {};

  Timer? _searchDebounce;
  int _searchGeneration = 0;

  _SwipeUndo? _lastSwipeUndo;

  DateTime get now => _clock;

  static DateTime planningWeekStart(DateTime now) {
    final current = startOfWeek(now);
    // On Saturday or Sunday, plan the coming week rather than the week that is
    // almost over. Otherwise plan the current week.
    if (now.weekday == DateTime.saturday || now.weekday == DateTime.sunday) {
      return addDays(current, 7);
    }
    return current;
  }

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    try {
      weekStart = planningWeekStart(_clock);
      await _syncCatalog();
      await _loadAll();
      startupError = null;
    } catch (e) {
      startupError = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Import the bundled recipe catalog when it is newer than the local one.
  /// A missing asset or an older device build is not fatal: the seed library
  /// and the existing rows still work.
  Future<void> _syncCatalog() async {
    try {
      final db = await _repository.db.database;
      final result = await CatalogLoader(rootBundle).syncIfNeeded(db);
      catalogVersion = result.catalogVersion;
    } catch (_) {
      try {
        catalogVersion = await CatalogLoader.installedVersion(
          await _repository.db.database,
        );
      } catch (_) {
        catalogVersion = 0;
      }
    }
  }

  Future<void> _loadAll() async {
    settings = await _repository.loadSettings();
    final results = await Future.wait([
      _repository.loadIngredients(),
      _repository.loadComponents(),
      _repository.loadSources(),
      _repository.loadFavorites(),
      _repository.loadCollections(),
      _repository.loadInventory(),
    ]);
    ingredients = results[0] as List<Ingredient>;
    ingredientById = {for (final i in ingredients) i.id: i};
    components = results[1] as List<ComponentDef>;
    componentById = {for (final c in components) c.id: c};
    sources = results[2] as List<SourceRecord>;
    favorites = results[3] as Set<String>;
    collections = results[4] as List<RecipeCollection>;
    inventory = results[5] as List<InventoryLot>;
    recipeCount = await _repository.countRecipes();
    discoveryFilters = discoveryFilters.copyWith(
      mealType: settings.defaultMealSlot,
    );
    await _loadWeek(weekStart, notify: false);
    await _loadDiscoveryPool();
    await _loadFirstLibraryPage();
  }

  /// Load full recipes for a bounded set so Discover and the week screens have
  /// real ingredients, without reading the whole catalog.
  Future<void> _loadDiscoveryPool({int limit = 90}) async {
    try {
      final page = await _search.searchRecipes(
        _withExclusions(const RecipeSearchQuery()),
        limit: limit,
      );
      await _ensureRecipes([
        ...page.items.map((e) => e.id),
        ...meals.map((m) => m.recipeId).whereType<String>(),
      ]);
    } catch (_) {
      // A search failure leaves the already loaded pool in place.
    }
  }

  /// Load the full recipe rows for [ids] that are not cached yet.
  Future<void> ensureRecipes(Iterable<String> ids) => _ensureRecipes(ids);

  Future<void> _ensureRecipes(Iterable<String> ids) async {
    final missing = <String>{
      for (final id in ids)
        if (id.isNotEmpty && !recipeById.containsKey(id)) id,
    };
    if (missing.isEmpty) return;
    final loaded = <Recipe>[];
    for (final id in missing) {
      try {
        final recipe = await _repository.loadRecipe(id);
        if (recipe == null) continue;
        recipeById[recipe.id] = recipe;
        loaded.add(recipe);
      } catch (_) {
        // Skip a broken row rather than abort the whole screen.
      }
    }
    if (loaded.isNotEmpty) {
      recipes = [...recipes, ...loaded];
    }
  }

  RecipeSearchQuery _withExclusions(RecipeSearchQuery query) => query.copyWith(
    excludedAllergens: {
      ...query.excludedAllergens,
      ...settings.excludedAllergens,
    },
    excludedDiets: {...query.excludedDiets, ...settings.excludedDiets},
  );

  Future<void> _loadFirstLibraryPage() async {
    libraryQuery = const RecipeSearchQuery();
    await _executeSearch(reset: true);
  }

  Future<void> _loadWeek(DateTime week, {bool notify = true}) async {
    weekStart = startOfWeek(week);
    plan = await _repository.getOrCreatePlan(weekStart);
    meals = await _repository.loadMeals(plan!.id);
    await _ensureRecipes(meals.map((m) => m.recipeId).whereType<String>());
    sessions = await _repository.loadPrepSessions(plan!.id);
    preparedLots = await _repository.loadPreparedLotsForPlan(plan!.id);
    allocations = await _repository.loadAllocationsForPlan(plan!.id);
    shoppingItems = await _repository.loadShoppingItems(plan!.id);
    final actions = await _repository.loadDiscoveryActions(weekStart);
    skippedRecipeIds = actions
        .where((a) => a.action == 'skipped' || a.action == 'planned')
        .map((a) => a.recipeId)
        .toSet();
    await _refreshShopping(notify: false);
    if (notify) notifyListeners();
  }

  Future<void> refresh() async {
    await _loadWeek(weekStart, notify: false);
    notifyListeners();
  }

  Future<void> setWeek(DateTime week) async {
    busy = true;
    notifyListeners();
    try {
      await _loadWeek(week, notify: false);
      _lastSwipeUndo = null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> nextWeek() => setWeek(addDays(weekStart, 7));
  Future<void> previousWeek() => setWeek(addDays(weekStart, -7));
  Future<void> goToday() => setWeek(planningWeekStart(DateTime.now()));

  void setTab(int index) {
    if (selectedTab == index) return;
    selectedTab = index;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Library helpers
  // -------------------------------------------------------------------------

  String ingredientName(String id) => ingredientById[id]?.name ?? id;

  String recipeTitle(String? id) => id == null
      ? 'Custom meal'
      : (recipeById[id]?.title ?? 'Recipe unavailable');

  ScheduledMeal? mealById(String id) {
    for (final meal in meals) {
      if (meal.id == id) return meal;
    }
    return null;
  }

  int dinnerCount({MealSlot slot = MealSlot.dinner}) =>
      meals.where((m) => m.slot == slot && m.kind != MealKind.leftover).length;

  int get weekMealCount => meals.length;

  int get targetDinners => 5;

  bool get hasCurrentWeekPlan => meals.isNotEmpty;

  bool isFavorited(String recipeId) => favorites.contains(recipeId);

  Future<void> toggleFavorite(String recipeId) async {
    final next = !favorites.contains(recipeId);
    await _repository.setFavorite(recipeId, next);
    if (next) {
      favorites.add(recipeId);
    } else {
      favorites.remove(recipeId);
    }
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Discovery
  // -------------------------------------------------------------------------

  List<RankedRecipe> get rankedRecipes => PlannerEngine.rankRecipes(
    recipes: recipes,
    meals: meals,
    recipeById: recipeById,
    ingredientById: ingredientById,
    favorites: favorites,
    skippedRecipeIds: skippedRecipeIds,
    filters: discoveryFilters,
    inventoryIngredientIds: inventory
        .where((lot) => lot.remaining > 0)
        .map((lot) => lot.ingredientId)
        .toSet(),
    searchQuery: searchQuery,
  );

  List<Recipe> get favoriteRecipes =>
      recipes.where((r) => favorites.contains(r.id)).toList();

  void setDiscoveryFilters(DiscoveryFilters filters) {
    discoveryFilters = filters;
    _lastSwipeUndo = null;
    notifyListeners();
  }

  void setSearchQuery(String value) {
    searchQuery = value;
    notifyListeners();
  }

  Future<void> resetDiscovery() async {
    await _repository.clearDiscoveryActions(weekStart);
    skippedRecipeIds = {};
    searchQuery = '';
    discoveryFilters = const DiscoveryFilters();
    notifyListeners();
  }

  Future<bool> planRecipe(
    Recipe recipe, {
    DateTime? date,
    MealSlot? slot,
    int? servings,
    bool recordAction = true,
  }) async {
    if (plan == null) return false;
    busy = true;
    notifyListeners();
    try {
      final targetSlot = slot ?? MealSlot.dinner;
      var targetDate = date == null
          ? _nextOpenPlanDay(targetSlot, weekStart)
          : dateOnly(date);
      if (targetDate == null) {
        actionError = 'Your week is full. Move a meal or start the next week.';
        return false;
      }
      final sameCount = await _repository.nextMealSortOrder(
        plan!.id,
        targetDate,
        targetSlot,
      );
      final meal = ScheduledMeal(
        id: newId('meal'),
        planId: plan!.id,
        date: targetDate,
        slot: targetSlot,
        kind: MealKind.recipe,
        recipeId: recipe.id,
        servings: servings ?? settings.defaultServings.clamp(1, 20),
        status: MealStatus.planned,
        sortOrder: sameCount,
        createdAt: DateTime.now(),
      );
      await _repository.insertMeal(meal);
      if (recordAction) {
        await _repository.recordDiscoveryAction(
          recipe.id,
          'planned',
          weekStart,
        );
        skippedRecipeIds.add(recipe.id);
      }
      meals = await _repository.loadMeals(plan!.id);
      await _refreshShopping(notify: false);
      _lastSwipeUndo = _SwipeUndo(
        type: 'planned',
        recipeId: recipe.id,
        mealId: meal.id,
      );
      actionError = null;
      return true;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  DateTime? _nextOpenPlanDay(MealSlot slot, DateTime week) {
    for (var i = 0; i < 7; i++) {
      final date = addDays(week, i);
      final hasSlot = meals.any(
        (m) => dateOnly(m.date) == date && m.slot == slot,
      );
      if (!hasSlot) return date;
    }
    return null;
  }

  Future<void> skipRecipe(Recipe recipe) async {
    await _repository.recordDiscoveryAction(recipe.id, 'skipped', weekStart);
    skippedRecipeIds.add(recipe.id);
    _lastSwipeUndo = _SwipeUndo(type: 'skipped', recipeId: recipe.id);
    notifyListeners();
  }

  Future<void> undoLastSwipe() async {
    final undo = _lastSwipeUndo;
    if (undo == null) return;
    if (undo.type == 'planned' && undo.mealId != null) {
      await _repository.deleteMeal(undo.mealId!);
      meals = await _repository.loadMeals(plan!.id);
      await _refreshShopping(notify: false);
    }
    skippedRecipeIds.remove(undo.recipeId);
    await _repository.clearDiscoveryActionsForRecipe(undo.recipeId, weekStart);
    _lastSwipeUndo = null;
    notifyListeners();
  }

  bool get canUndo => _lastSwipeUndo != null;

  // -------------------------------------------------------------------------
  // Planner
  // -------------------------------------------------------------------------

  Future<void> addCustomMeal({
    required String title,
    required DateTime date,
    required MealSlot slot,
    required MealKind kind,
    int servings = 1,
    String notes = '',
  }) async {
    if (plan == null) return;
    final order = await _repository.nextMealSortOrder(plan!.id, date, slot);
    final meal = ScheduledMeal(
      id: newId('meal'),
      planId: plan!.id,
      date: dateOnly(date),
      slot: slot,
      kind: kind,
      customTitle: title,
      servings: servings,
      status: MealStatus.planned,
      sortOrder: order,
      createdAt: DateTime.now(),
      notes: notes,
    );
    await _repository.insertMeal(meal);
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> deleteMeal(String id) async {
    await _repository.deleteMeal(id);
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> moveMeal(String id, DateTime date, {MealSlot? slot}) async {
    final current = mealById(id);
    if (current == null) return;
    final targetSlot = slot ?? current.slot;
    final order = await _repository.nextMealSortOrder(
      plan!.id,
      date,
      targetSlot,
    );
    await _repository.updateMeal(
      current.copyWith(
        date: dateOnly(date),
        slot: targetSlot,
        sortOrder: order,
      ),
    );
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> changeServings(String id, int servings) async {
    final current = mealById(id);
    if (current == null || servings < 1) return;
    await _repository.updateMeal(current.copyWith(servings: servings));
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> swapMealRecipe(String id, String recipeId) async {
    final current = mealById(id);
    if (current == null) return;
    await _repository.updateMeal(
      current.copyWith(
        kind: MealKind.recipe,
        recipeId: recipeId,
        customTitle: null,
        status: current.status == MealStatus.completed
            ? MealStatus.completed
            : MealStatus.planned,
      ),
    );
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> setMealStatus(String id, MealStatus status) async {
    final current = mealById(id);
    if (current == null) return;
    final changed = await _repository.setMealStatus(current, status);
    if (changed) {
      meals = await _repository.loadMeals(plan!.id);
      allocations = await _repository.loadAllocationsForPlan(plan!.id);
      notifyListeners();
    }
  }

  List<String> get mealOrderingIssues => PlannerEngine.mealOrderingIssues(
    meals: meals,
    recipes: recipeById,
    sessions: sessions,
  );

  List<MealConflict> get conflictList => PlannerEngine.allocationConflicts(
    meals: meals,
    recipes: recipeById,
    lots: preparedLots,
    allocations: allocations,
  );

  List<String> get prepWarnings => PlannerEngine.prepWarnings(
    sessions: sessions,
    meals: meals,
    recipes: recipeById,
    lots: {for (final lot in preparedLots) lot.id: lot},
    allocations: allocations,
  );

  Future<void> applyWeekProposal(List<Recipe> proposal) async {
    // Preserve completed meals, past meals and custom entries. Replace only
    // future, uncompleted recipe dinners.
    final today = dateOnly(now);
    for (final meal in meals.toList()) {
      if (meal.slot != MealSlot.dinner || meal.kind != MealKind.recipe) {
        continue;
      }
      if (meal.status == MealStatus.completed) continue;
      if (meal.date.isBefore(today)) continue;
      await _repository.deleteMeal(meal.id);
    }
    final remaining = await _repository.loadMeals(plan!.id);
    var cursor = 0;
    for (final recipe in proposal) {
      DateTime? date;
      while (cursor < 7) {
        final candidate = addDays(weekStart, cursor++);
        final occupied = remaining.any(
          (m) => dateOnly(m.date) == candidate && m.slot == MealSlot.dinner,
        );
        if (!occupied) {
          date = candidate;
          break;
        }
      }
      if (date == null) break;
      final order = await _repository.nextMealSortOrder(
        plan!.id,
        date,
        MealSlot.dinner,
      );
      final meal = ScheduledMeal(
        id: newId('meal'),
        planId: plan!.id,
        date: date,
        slot: MealSlot.dinner,
        kind: MealKind.recipe,
        recipeId: recipe.id,
        servings: settings.defaultServings,
        status: MealStatus.planned,
        sortOrder: order,
        createdAt: DateTime.now(),
      );
      await _repository.insertMeal(meal);
      remaining.add(meal);
    }
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> loadSampleWeek() async {
    const ids = [
      'recipe-sunday-roast',
      'recipe-monday-bowl',
      'recipe-tuesday-wrap',
      'recipe-fish-tacos',
      'recipe-miso-noodles',
    ];
    await _ensureRecipes(ids);
    final sample = ids.map((id) => recipeById[id]).whereType<Recipe>().toList();
    if (sample.length < 3) return;
    final today = dateOnly(now);
    for (final meal in meals.toList()) {
      if (meal.status == MealStatus.completed || meal.date.isBefore(today)) {
        continue;
      }
      await _repository.deleteMeal(meal.id);
    }
    for (var i = 0; i < sample.length; i++) {
      final recipe = sample[i];
      final date = addDays(weekStart, i);
      final order = await _repository.nextMealSortOrder(
        plan!.id,
        date,
        MealSlot.dinner,
      );
      await _repository.insertMeal(
        ScheduledMeal(
          id: newId('meal'),
          planId: plan!.id,
          date: date,
          slot: MealSlot.dinner,
          kind: MealKind.recipe,
          recipeId: recipe.id,
          servings: settings.defaultServings,
          status: MealStatus.planned,
          sortOrder: order,
          createdAt: DateTime.now(),
        ),
      );
    }
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Prep
  // -------------------------------------------------------------------------

  PrepProposal get prepProposal => PlannerEngine.proposePrep(
    plan:
        plan ??
        MealPlan(
          id: 'preview',
          weekStart: weekStart,
          createdAt: DateTime.now(),
        ),
    meals: meals,
    recipes: recipeById,
    components: componentById,
    prepDate: _defaultPrepDate(),
  );

  DateTime _defaultPrepDate() {
    final withComponents = meals.where((m) {
      final recipe = m.recipeId == null ? null : recipeById[m.recipeId];
      return recipe != null &&
          recipe.components.isNotEmpty &&
          m.status != MealStatus.completed;
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
    if (withComponents.isEmpty) {
      return addDays(weekStart, 6);
    }
    final first = withComponents.first.date;
    final priorDay = addDays(first, -1);
    return priorDay.isBefore(weekStart) ? weekStart : priorDay;
  }

  PrepSession? get activeSession {
    if (sessions.isEmpty) return null;
    final open =
        sessions.where((s) => s.status != PrepStatus.completed).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (open.isNotEmpty) return open.first;
    return sessions.last;
  }

  Future<PrepSession?> createPrepSession(
    PrepProposal proposal, {
    DateTime? date,
  }) async {
    if (plan == null || proposal.tasks.isEmpty) return null;
    final targetDate = dateOnly(date ?? proposal.date);
    final existing = sessions
        .where((s) => dateOnly(s.date) == targetDate)
        .toList();
    if (existing.isNotEmpty) return existing.first;
    final sessionId = newId('prep');
    final tasks = <PrepTask>[];
    for (var i = 0; i < proposal.tasks.length; i++) {
      final t = proposal.tasks[i];
      tasks.add(
        t.copyWith(
          id: newId('task'),
          sessionId: sessionId,
          status: 'pending',
          sortOrder: i,
        ),
      );
    }
    final session = PrepSession(
      id: sessionId,
      planId: plan!.id,
      date: targetDate,
      title: proposal.title,
      status: PrepStatus.planned,
      createdAt: DateTime.now(),
      tasks: tasks,
    );
    await _repository.createPrepSession(session);
    sessions = await _repository.loadPrepSessions(plan!.id);
    actionError = null;
    notifyListeners();
    return sessions.firstWhere((s) => s.id == sessionId);
  }

  Future<void> deleteSession(String id) async {
    await _repository.deletePrepSession(id);
    sessions = await _repository.loadPrepSessions(plan!.id);
    allocations = await _repository.loadAllocationsForPlan(plan!.id);
    notifyListeners();
  }

  Future<void> startPrep(String sessionId) async {
    await _repository.startPrepSession(sessionId);
    sessions = await _repository.loadPrepSessions(plan!.id);
    notifyListeners();
  }

  Future<void> updateTask(PrepTask task) async {
    await _repository.updatePrepTask(task);
    sessions = await _repository.loadPrepSessions(plan!.id);
    notifyListeners();
  }

  Future<PrepCompletionResult> completePrep({
    required PrepSession session,
    required Map<String, double> actualYields,
    required Map<String, String> storageNotes,
    required String storage,
    required int estimatedShelfLifeDays,
  }) async {
    busy = true;
    notifyListeners();
    try {
      final result = await _repository.completePrepSession(
        session: session,
        actualYields: actualYields,
        storageNotes: storageNotes,
        storage: storage,
        estimatedShelfLifeDays: estimatedShelfLifeDays,
      );
      await _loadWeek(weekStart, notify: false);
      return result;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  double allocatedForMealComponent(String mealId, String componentId) =>
      allocations
          .where(
            (a) =>
                a.mealId == mealId &&
                a.componentId == componentId &&
                a.consumedAt == null,
          )
          .fold(0, (sum, a) => sum + a.quantity);

  double reservedForLot(String lotId) => allocations
      .where((a) => a.preparedLotId == lotId && a.consumedAt == null)
      .fold(0, (sum, a) => sum + a.quantity);

  double availableForLot(String lotId) {
    final lot = preparedLots.where((l) => l.id == lotId).firstOrNull;
    if (lot == null) return 0;
    return (lot.actualQty - reservedForLot(lotId)).clamp(0, double.infinity);
  }

  // -------------------------------------------------------------------------
  // Shopping and inventory
  // -------------------------------------------------------------------------

  Future<void> _refreshShopping({bool notify = true}) async {
    if (plan == null) return;
    final built = PlannerEngine.buildShoppingLines(
      plan: plan!,
      meals: meals,
      recipes: recipeById,
      ingredients: ingredientById,
      existingItems: shoppingItems,
      inventory: inventory,
      inventoryEnabled: settings.inventoryEnabled,
    );
    final generated = PlannerEngine.toShoppingItems(
      planId: plan!.id,
      lines: built,
      ingredients: ingredientById,
    );
    await _repository.replaceGeneratedShoppingItems(plan!.id, generated);
    shoppingItems = await _repository.loadShoppingItems(plan!.id);
    shoppingLines = PlannerEngine.buildShoppingLines(
      plan: plan!,
      meals: meals,
      recipes: recipeById,
      ingredients: ingredientById,
      existingItems: shoppingItems,
      inventory: inventory,
      inventoryEnabled: settings.inventoryEnabled,
    );
    if (notify) notifyListeners();
  }

  Future<void> recalculateShopping() async {
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> toggleShoppingItem(String itemId, bool checked) async {
    final item = shoppingItems.where((i) => i.id == itemId).firstOrNull;
    if (item == null) return;
    await _repository.updateShoppingItem(item.copyWith(checked: checked));
    shoppingItems = await _repository.loadShoppingItems(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> addManualShoppingItem({
    required String name,
    required double quantity,
    required QuantityUnit unit,
    String category = 'other',
    String note = '',
  }) async {
    if (plan == null) return;
    await _repository.addManualShoppingItem(
      ShoppingItem(
        id: newId('manual'),
        planId: plan!.id,
        name: name,
        quantity: quantity,
        unit: unit,
        category: category,
        checked: false,
        manual: true,
        note: note,
        createdAt: DateTime.now(),
        sortOrder: shoppingItems.length,
      ),
    );
    shoppingItems = await _repository.loadShoppingItems(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> deleteShoppingItem(String itemId) async {
    await _repository.deleteShoppingItem(itemId);
    shoppingItems = await _repository.loadShoppingItems(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> recordPurchaseFromItem(
    ShoppingItem item, {
    double? quantity,
    String storage = 'pantry',
  }) async {
    if (item.ingredientId == null) return;
    final lot = InventoryLot(
      id: newId('stock'),
      ingredientId: item.ingredientId!,
      name: item.name,
      quantity: quantity ?? item.quantity,
      remaining: quantity ?? item.quantity,
      unit: item.unit,
      enteredAt: DateTime.now(),
      storage: storage,
    );
    await _repository.addInventoryLot(lot, reason: 'shopping purchase');
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> addInventory({
    required String ingredientId,
    required double quantity,
    required QuantityUnit unit,
    String storage = 'pantry',
    DateTime? expiresAt,
    String note = '',
  }) async {
    final name = ingredientName(ingredientId);
    await _repository.addInventoryLot(
      InventoryLot(
        id: newId('stock'),
        ingredientId: ingredientId,
        name: name,
        quantity: quantity,
        remaining: quantity,
        unit: unit,
        enteredAt: DateTime.now(),
        storage: storage,
        expiresAt: expiresAt,
        note: note,
      ),
    );
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> consumeInventory(String id, double amount) async {
    await _repository.consumeInventory(id, amount);
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> deleteInventory(String id) async {
    await _repository.deleteInventoryLot(id);
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> correctInventory(InventoryLot lot) async {
    await _repository.updateInventoryLot(lot);
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Set<String> get inventoryIngredientIds => inventory
      .where((lot) => lot.remaining > 0)
      .map((lot) => lot.ingredientId)
      .toSet();

  // -------------------------------------------------------------------------
  // Settings and recipes
  // -------------------------------------------------------------------------

  Future<void> updateSettings(AppSettings next) async {
    settings = next;
    await _repository.saveSettings(next);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<void> saveRecipe(Recipe recipe) async {
    final now = DateTime.now();
    final toSave = recipe.copyWith(
      createdAt: recipe.createdAt ?? now,
      updatedAt: now,
      isUserCreated: true,
    );
    await _repository.saveRecipe(toSave);
    final saved = await _repository.loadRecipe(toSave.id) ?? toSave;
    recipeById[saved.id] = saved;
    recipes = [for (final r in recipes) if (r.id != saved.id) r, saved];
    _nutritionCache.remove(saved.id);
    recipeCount = await _repository.countRecipes();
    await _executeSearch(reset: true);
    notifyListeners();
  }

  Future<String?> deleteRecipe(String id) async {
    final count = await _repository.mealCountForRecipe(id);
    if (count > 0) {
      return 'This recipe is used in $count planned meals. Remove those meals first.';
    }
    await _repository.deleteRecipe(id);
    recipes = recipes.where((r) => r.id != id).toList();
    recipeById.remove(id);
    _nutritionCache.remove(id);
    recipeCount = await _repository.countRecipes();
    await _executeSearch(reset: true);
    notifyListeners();
    return null;
  }

  Future<void> saveCollection(RecipeCollection collection) async {
    await _repository.saveCollection(collection);
    collections = await _repository.loadCollections();
    notifyListeners();
  }

  List<ScheduledMeal> mealsOn(DateTime date) {
    final day = dateOnly(date);
    return meals.where((m) => dateOnly(m.date) == day).toList()..sort((a, b) {
      const order = {
        MealSlot.breakfast: 0,
        MealSlot.lunch: 1,
        MealSlot.dinner: 2,
        MealSlot.snack: 3,
      };
      final bySlot = (order[a.slot] ?? 9).compareTo(order[b.slot] ?? 9);
      if (bySlot != 0) return bySlot;
      return a.sortOrder.compareTo(b.sortOrder);
    });
  }

  List<MealStatus> get statusesPresent =>
      meals.map((m) => m.status).toSet().toList();

  int get completedMealCount =>
      meals.where((m) => m.status == MealStatus.completed).length;

  int get cookedMealCount =>
      meals.where((m) => m.status == MealStatus.cooked).length;

  int get totalPrepMinutes => sessions.fold(
    0,
    (sum, s) => sum + s.tasks.fold(0, (a, t) => a + t.durationMinutes),
  );

  int get actualPrepMinutes => sessions
      .where((s) => s.completedAt != null)
      .fold(
        0,
        (sum, s) => sum + s.tasks.fold(0, (a, t) => a + t.durationMinutes),
      );

  String? get nextMealHint {
    final upcoming = meals.where((m) => m.status == MealStatus.planned).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return upcoming.isEmpty
        ? null
        : upcoming.first.customTitle ?? recipeTitle(upcoming.first.recipeId);
  }
  // -------------------------------------------------------------------------
  // Library search and pagination
  // -------------------------------------------------------------------------

  /// Debounced search. Each keystroke restarts a 250 ms timer.
  void runSearch(RecipeSearchQuery query) {
    libraryQuery = query;
    _searchDebounce?.cancel();
    // Drop any page fetch that is still running for the old query, so it
    // cannot append rows to the new result list.
    _searchGeneration++;
    libraryLoading = true;
    notifyListeners();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      _executeSearch(reset: true);
    });
  }

  /// Search without waiting for the debounce. Used by tests and buttons.
  Future<void> searchNow(RecipeSearchQuery query) async {
    _searchDebounce?.cancel();
    libraryQuery = query;
    await _executeSearch(reset: true);
  }

  Future<void> loadNextLibraryPage() async {
    if (libraryLoading || !libraryHasMore) return;
    await _executeSearch(reset: false);
  }

  Future<void> clearSearch() async {
    _searchDebounce?.cancel();
    await searchNow(const RecipeSearchQuery());
  }

  Future<void> _executeSearch({required bool reset}) async {
    final generation = ++_searchGeneration;
    libraryLoading = true;
    notifyListeners();
    try {
      final page = await _search.searchRecipes(
        _withExclusions(libraryQuery),
        limit: 30,
        offset: reset ? 0 : libraryResults.length,
      );
      if (generation != _searchGeneration) return;
      final List<RecipeSummary> items;
      if (reset) {
        items = page.items;
      } else {
        // Offset paging can repeat a row when the table changes between
        // pages. Keep the first copy of each recipe.
        final seen = {for (final item in libraryResults) item.id};
        items = [
          ...libraryResults,
          ...page.items.where((item) => seen.add(item.id)),
        ];
      }
      libraryResults = items;
      libraryTotal = page.total;
      libraryHasMore = items.length < page.total;
      await _ensureRecipes(items.map((e) => e.id));
      actionError = null;
    } catch (error) {
      if (generation != _searchGeneration) return;
      actionError = 'Search failed: $error';
    } finally {
      if (generation == _searchGeneration) {
        libraryLoading = false;
        notifyListeners();
      }
    }
  }

  bool get hasActiveFilters =>
      libraryQuery.text.trim().isNotEmpty ||
      libraryQuery.dietTags.isNotEmpty ||
      libraryQuery.equipment.isNotEmpty ||
      libraryQuery.costTiers.isNotEmpty ||
      libraryQuery.cuisines.isNotEmpty ||
      libraryQuery.maxTotalMinutes != null ||
      libraryQuery.favoritesOnly ||
      libraryQuery.minStockMatchPct > 0;

  // -------------------------------------------------------------------------
  // Ratings, cook history and nutrition
  // -------------------------------------------------------------------------

  Future<void> rateRecipe(String recipeId, int? rating) async {
    await _repository.rateRecipe(recipeId, rating);
    final recipe = recipeById[recipeId];
    if (recipe != null) {
      recipeById[recipeId] = recipe.copyWith(
        rating: rating,
        clearRating: rating == null,
      );
    }
    final fresh = await _repository.summariesForIds([recipeId]);
    if (fresh.isNotEmpty) {
      libraryResults = [
        for (final item in libraryResults)
          if (item.id == recipeId) fresh.first else item,
      ];
    }
    notifyListeners();
  }

  Future<void> logCook(String recipeId) async {
    await _repository.logCook(recipeId);
    final now = DateTime.now();
    final recipe = recipeById[recipeId];
    if (recipe != null) {
      recipeById[recipeId] = recipe.copyWith(
        cookCount: recipe.cookCount + 1,
        lastCookedAt: now,
      );
    }
    final fresh = await _repository.summariesForIds([recipeId]);
    if (fresh.isNotEmpty) {
      libraryResults = [
        for (final item in libraryResults)
          if (item.id == recipeId) fresh.first else item,
      ];
    }
    notifyListeners();
  }

  Future<NutritionEstimate> loadNutrition(String recipeId) async {
    final cached = _nutritionCache[recipeId];
    if (cached != null) return cached;
    await _ensureRecipes([recipeId]);
    final recipe = recipeById[recipeId];
    if (recipe == null) return NutritionEstimate.empty;
    final estimate = PlannerEngine.estimateRecipeNutrition(
      recipe,
      ingredientById,
      componentById: componentById,
    );
    _nutritionCache[recipeId] = estimate;
    return estimate;
  }

  NutritionEstimate nutritionForSummary(RecipeSummary summary) {
    final cached = _nutritionCache[summary.id];
    if (cached != null) return cached;
    final recipe = recipeById[summary.id];
    if (recipe == null) return NutritionEstimate.empty;
    final estimate = PlannerEngine.estimateRecipeNutrition(
      recipe,
      ingredientById,
      componentById: componentById,
    );
    _nutritionCache[summary.id] = estimate;
    return estimate;
  }

  NutritionEstimate get weekNutrition => PlannerEngine.estimatePlanNutrition(
    meals: meals,
    recipeById: recipeById,
    ingredientById: ingredientById,
    componentById: componentById,
  );

  double? get weekCost {
    final cost = weekNutrition.cost;
    return cost > 0 ? cost : null;
  }

  // -------------------------------------------------------------------------
  // Week templates
  // -------------------------------------------------------------------------

  Future<List<WeekTemplate>> loadWeekTemplates() =>
      _repository.loadWeekTemplates();

  Future<void> saveWeekTemplate(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || plan == null) return;
    final days = <Map<String, dynamic>>[];
    for (final meal in meals) {
      if (meal.status == MealStatus.completed) continue;
      days.add({
        'weekday': daysBetween(weekStart, meal.date),
        'slot': meal.slot.name,
        'kind': meal.kind.name,
        'recipe_id': meal.recipeId,
        'custom_title': meal.customTitle,
        'servings': meal.servings,
        'sort_order': meal.sortOrder,
      });
    }
    await _repository.saveWeekTemplate(
      WeekTemplate(
        id: newId('template'),
        name: trimmed,
        description: '${days.length} meals',
        payload: {'meals': days},
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> applyWeekTemplate(String templateId, DateTime targetWeek) async {
    final templates = await _repository.loadWeekTemplates();
    final template = templates.where((t) => t.id == templateId).firstOrNull;
    if (template == null) return;
    final week = startOfWeek(targetWeek);
    final rows = template.payload['meals'];
    if (rows is! List) return;
    // Apply to the target week, which may not be the open week.
    await _loadWeek(week, notify: false);
    if (plan == null) return;
    // Replace only future, uncompleted meals so past and cooked days stay.
    final today = dateOnly(now);
    for (final meal in meals.toList()) {
      if (meal.status == MealStatus.completed) continue;
      if (meal.date.isBefore(today)) continue;
      await _repository.deleteMeal(meal.id);
    }
    for (final row in rows) {
      if (row is! Map) continue;
      final weekday = (row['weekday'] as num?)?.toInt() ?? 0;
      final slot = MealSlot.values.firstWhere(
        (s) => s.name == row['slot'],
        orElse: () => MealSlot.dinner,
      );
      final kind = MealKind.values.firstWhere(
        (k) => k.name == row['kind'],
        orElse: () => MealKind.recipe,
      );
      final recipeId = row['recipe_id'] as String?;
      if (kind == MealKind.recipe && recipeId != null) {
        await _ensureRecipes([recipeId]);
      }
      await _repository.insertMeal(
        ScheduledMeal(
          id: newId('meal'),
          planId: plan!.id,
          date: addDays(week, weekday.clamp(0, 6)),
          slot: slot,
          kind: kind,
          recipeId: recipeId,
          customTitle: row['custom_title'] as String?,
          servings: (row['servings'] as num?)?.toInt() ?? settings.defaultServings,
          status: MealStatus.planned,
          sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
          createdAt: DateTime.now(),
        ),
      );
    }
    await _loadWeek(week, notify: false);
    notifyListeners();
  }

  Future<void> deleteWeekTemplate(String id) =>
      _repository.deleteWeekTemplate(id);

  // -------------------------------------------------------------------------
  // Leftovers
  // -------------------------------------------------------------------------

  Future<void> planLeftoverNight(
    String sourceMealId,
    DateTime date,
    MealSlot slot,
  ) async {
    final parent = mealById(sourceMealId);
    if (parent == null || plan == null) return;
    final order = await _repository.nextMealSortOrder(plan!.id, date, slot);
    await _repository.insertMeal(
      ScheduledMeal(
        id: newId('meal'),
        planId: plan!.id,
        date: dateOnly(date),
        slot: slot,
        kind: MealKind.leftover,
        recipeId: parent.recipeId,
        customTitle: parent.customTitle,
        sourceMealId: parent.id,
        servings: parent.servings,
        status: MealStatus.planned,
        sortOrder: order,
        createdAt: DateTime.now(),
      ),
    );
    meals = await _repository.loadMeals(plan!.id);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Store aisles and closed-loop inventory
  // -------------------------------------------------------------------------

  Future<Map<String, StoreAisle>> loadStoreAisles() =>
      _repository.loadStoreAisles();

  Future<void> saveStoreAisles(List<StoreAisle> aisles) async {
    await _repository.saveStoreAisles(aisles);
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  Future<int> checkoutShoppingItemsToInventory() async {
    final checked = shoppingItems.where((i) => i.checked).toList();
    if (checked.isEmpty) return 0;
    await _repository.checkoutShoppingItemsToInventory(checked);
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
    return checked.where((i) => i.ingredientId != null).length;
  }

  Future<String?> deductMealIngredients(String mealId) async {
    final meal = mealById(mealId);
    if (meal == null) return 'That meal is no longer in this week.';
    await _repository.deductMealIngredientsFromInventory(mealId);
    inventory = await _repository.loadInventory();
    await _refreshShopping(notify: false);
    notifyListeners();
    return null;
  }

  Future<void> refreshShoppingFromPlan() async {
    await _refreshShopping(notify: false);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Local AI copilot
  // -------------------------------------------------------------------------

  bool get aiReady => settings.ai.enabled && settings.ai.model.trim().isNotEmpty;

  Future<List<Substitution>> suggestSubstitutions(
    String recipeId,
    String ingredientId,
  ) async {
    await _ensureRecipes([recipeId]);
    final recipe = recipeById[recipeId];
    if (recipe == null) {
      throw const AiException('That recipe is not available.');
    }
    final missing = recipe.ingredients
        .where((i) => i.ingredientId == ingredientId)
        .firstOrNull;
    if (missing == null) {
      throw const AiException('That ingredient is not in this recipe.');
    }
    return _ai.suggestSubstitutions(
      settings.ai,
      recipe,
      missing,
      inventory,
    );
  }

  Future<List<FridgeRescueSuggestion>> rescueSuggestions() async {
    final now = DateTime.now();
    final expiring = inventory
        .where(
          (lot) =>
              lot.remaining > 0 &&
              lot.expiresAt != null &&
              lot.expiresAt!.difference(now).inDays <= 3,
        )
        .toList();
    if (expiring.isEmpty) {
      throw const AiException('Nothing in the fridge is close to spoiling.');
    }
    final page = await _search.searchRecipes(
      _withExclusions(
        const RecipeSearchQuery(sortBy: RecipeSort.stockMatch),
      ),
      limit: 20,
    );
    return _ai.suggestFridgeRescueMeals(settings.ai, expiring, page.items);
  }

  Future<List<String>> askAiForWeek(String request) async {
    final candidates = libraryResults.isEmpty
        ? (await _search.searchRecipes(
            _withExclusions(const RecipeSearchQuery()),
            limit: 30,
          )).items
        : libraryResults;
    return _ai.generateWeekPlan(
      settings.ai,
      request,
      candidates,
      settings,
    );
  }

  Future<RecipeDraft> importRecipeFromText(String text) =>
      _ai.parseRecipeFromText(settings.ai, text, ingredients);

  Future<RecipeDraft> importRecipeFromUrl(String url) =>
      _ai.fetchAndParseRecipeFromUrl(settings.ai, url, ingredients);

  // -------------------------------------------------------------------------
  // Backup
  // -------------------------------------------------------------------------

  Future<void> restoreBackupJson(
    String json, {
    BackupImportMode mode = BackupImportMode.replace,
  }) async {
    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('The backup is not a JSON object.');
    }
    await _repository.importBackupData(
      Map<String, dynamic>.from(decoded),
      mode: mode,
    );
    await _loadAll();
    notifyListeners();
  }

  String? ingredientNameFor(String id) => ingredientById[id]?.name;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

}

class _SwipeUndo {
  _SwipeUndo({required this.type, required this.recipeId, this.mealId});
  final String type;
  final String recipeId;
  final String? mealId;
}

extension FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
