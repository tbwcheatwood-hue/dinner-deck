import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../core/ids.dart';
import 'database.dart';
import 'models.dart';

class PrepCompletionResult {
  const PrepCompletionResult({
    required this.alreadyCompleted,
    required this.allocations,
    required this.conflicts,
    required this.actualYields,
  });

  final bool alreadyCompleted;
  final List<Allocation> allocations;
  final List<MealConflict> conflicts;
  final Map<String, double> actualYields;
}

class PlanRepository {
  PlanRepository(this.db);

  final AppDatabase db;

  Future<Database> get _d => db.database;

  // -------------------------------------------------------------------------
  // Library
  // -------------------------------------------------------------------------

  Future<List<Ingredient>> loadIngredients() async {
    final rows = await (await _d).query('ingredients', orderBy: 'name');
    return rows.map(Ingredient.fromMap).toList();
  }

  Future<List<ComponentDef>> loadComponents() async {
    final rows = await (await _d).query('components', orderBy: 'name');
    return rows.map(ComponentDef.fromMap).toList();
  }

  Future<List<SourceRecord>> loadSources() async {
    final rows = await (await _d).query('sources', orderBy: 'title');
    return rows.map(SourceRecord.fromMap).toList();
  }

  Future<List<Recipe>> loadRecipes() async {
    final database = await _d;
    final rows = await database.query(
      'recipes',
      orderBy: 'is_user_created, title',
    );
    if (rows.isEmpty) return [];
    final ingredientRows = await database.query('recipe_ingredients');
    final componentRows = await database.query('recipe_components');
    final ingredientsByRecipe = <String, List<RecipeIngredient>>{};
    for (final r in ingredientRows) {
      ingredientsByRecipe
          .putIfAbsent(r['recipe_id'] as String, () => [])
          .add(RecipeIngredient.fromMap(r));
    }
    final componentsByRecipe = <String, List<ComponentUse>>{};
    for (final r in componentRows) {
      componentsByRecipe
          .putIfAbsent(r['recipe_id'] as String, () => [])
          .add(ComponentUse.fromMap(r));
    }
    return rows.map((r) {
      final id = r['id'] as String;
      return Recipe(
        id: id,
        title: r['title'] as String,
        subtitle: r['subtitle'] as String? ?? '',
        description: r['description'] as String? ?? '',
        cuisine: r['cuisine'] as String? ?? '',
        imageAsset: r['image_asset'] as String,
        prepMinutes: r['prep_minutes'] as int? ?? 0,
        cookMinutes: r['cook_minutes'] as int? ?? 0,
        baseServings: r['base_servings'] as int? ?? 2,
        difficulty: r['difficulty'] as String? ?? 'easy',
        costTier: r['cost_tier'] as String? ?? 'moderate',
        mealTypes: stringListFromDb(r['meal_types']),
        tags: stringListFromDb(r['tags']),
        dietTags: stringListFromDb(r['diet_tags']),
        allergenTags: stringListFromDb(r['allergen_tags']),
        equipment: stringListFromDb(r['equipment']),
        ingredients: ingredientsByRecipe[id] ?? const [],
        components: componentsByRecipe[id] ?? const [],
        steps: stringListFromDb(r['steps']),
        sourceId: r['source_id'] as String,
        notes: r['notes'] as String? ?? '',
        isUserCreated: (r['is_user_created'] as int? ?? 0) == 1,
        createdAt: r['created_at'] == null
            ? null
            : DateTime.tryParse(r['created_at'] as String),
        updatedAt: r['updated_at'] == null
            ? null
            : DateTime.tryParse(r['updated_at'] as String),
      );
    }).toList();
  }

  Future<void> saveRecipe(Recipe recipe) async {
    final database = await _d;
    await database.transaction((txn) async {
      await txn.insert('recipes', {
        'id': recipe.id,
        'title': recipe.title,
        'subtitle': recipe.subtitle,
        'description': recipe.description,
        'cuisine': recipe.cuisine,
        'image_asset': recipe.imageAsset,
        'prep_minutes': recipe.prepMinutes,
        'cook_minutes': recipe.cookMinutes,
        'base_servings': recipe.baseServings,
        'difficulty': recipe.difficulty,
        'cost_tier': recipe.costTier,
        'meal_types': jsonEncode(recipe.mealTypes),
        'tags': jsonEncode(recipe.tags),
        'diet_tags': jsonEncode(recipe.dietTags),
        'allergen_tags': jsonEncode(recipe.allergenTags),
        'equipment': jsonEncode(recipe.equipment),
        'steps': jsonEncode(recipe.steps),
        'source_id': recipe.sourceId,
        'notes': recipe.notes,
        'is_user_created': recipe.isUserCreated ? 1 : 0,
        'created_at': (recipe.createdAt ?? DateTime.now()).toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete(
        'recipe_ingredients',
        where: 'recipe_id = ?',
        whereArgs: [recipe.id],
      );
      for (final i in recipe.ingredients) {
        await txn.insert('recipe_ingredients', {
          'recipe_id': recipe.id,
          ...i.toMap(),
        });
      }
      await txn.delete(
        'recipe_components',
        where: 'recipe_id = ?',
        whereArgs: [recipe.id],
      );
      for (final c in recipe.components) {
        await txn.insert('recipe_components', {
          'recipe_id': recipe.id,
          'component_id': c.componentId,
          'quantity_per_serving': c.quantityPerServing,
          'unit': c.unit.name,
        });
      }
    });
  }

  Future<int> mealCountForRecipe(String recipeId) async {
    final rows = await (await _d).rawQuery(
      'SELECT COUNT(*) AS n FROM scheduled_meals WHERE recipe_id = ?',
      [recipeId],
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<void> deleteRecipe(String recipeId) async {
    await (await _d).delete('recipes', where: 'id = ?', whereArgs: [recipeId]);
  }

  Future<Set<String>> loadFavorites() async {
    final rows = await (await _d).query('favorites');
    return rows.map((e) => e['recipe_id'] as String).toSet();
  }

  Future<void> setFavorite(String recipeId, bool favorite) async {
    final database = await _d;
    if (favorite) {
      await database.insert('favorites', {
        'recipe_id': recipeId,
        'created_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } else {
      await database.delete(
        'favorites',
        where: 'recipe_id = ?',
        whereArgs: [recipeId],
      );
    }
  }

  Future<List<RecipeCollection>> loadCollections() async {
    final database = await _d;
    final collections = await database.query('collections', orderBy: 'name');
    final links = await database.query('collection_recipes');
    return collections.map((c) {
      final id = c['id'] as String;
      return RecipeCollection(
        id: id,
        name: c['name'] as String,
        recipeIds: links
            .where((l) => l['collection_id'] == id)
            .map((l) => l['recipe_id'] as String)
            .toList(),
      );
    }).toList();
  }

  Future<void> saveCollection(RecipeCollection collection) async {
    final database = await _d;
    await database.transaction((txn) async {
      await txn.insert('collections', {
        'id': collection.id,
        'name': collection.name,
        'created_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete(
        'collection_recipes',
        where: 'collection_id = ?',
        whereArgs: [collection.id],
      );
      for (final recipeId in collection.recipeIds) {
        await txn.insert('collection_recipes', {
          'collection_id': collection.id,
          'recipe_id': recipeId,
        });
      }
    });
  }

  // -------------------------------------------------------------------------
  // Settings
  // -------------------------------------------------------------------------

  Future<AppSettings> loadSettings() async {
    final rows = await (await _d).query('settings');
    final map = {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
    Map<String, dynamic> ai = {};
    if (map['ai'] != null) {
      try {
        ai = Map<String, dynamic>.from(jsonDecode(map['ai']!) as Map);
      } catch (_) {}
    }
    return AppSettings(
      themeMode: map['theme_mode'] ?? 'system',
      inventoryEnabled: map['inventory_enabled'] == 'true',
      defaultMealSlot: MealSlot.values.firstWhere(
        (e) => e.name == map['default_meal_slot'],
        orElse: () => MealSlot.dinner,
      ),
      defaultServings: int.tryParse(map['default_servings'] ?? '') ?? 2,
      reduceMotion: map['reduce_motion'] == 'true',
      ai: AiConfig.fromMap(ai),
      onboarded: map['onboarded'] == 'true',
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final database = await _d;
    final values = {
      'theme_mode': settings.themeMode,
      'inventory_enabled': settings.inventoryEnabled.toString(),
      'default_meal_slot': settings.defaultMealSlot.name,
      'default_servings': settings.defaultServings.toString(),
      'reduce_motion': settings.reduceMotion.toString(),
      'ai': jsonEncode(settings.ai.toMap()),
      'onboarded': settings.onboarded.toString(),
    };
    final batch = database.batch();
    for (final e in values.entries) {
      batch.insert('settings', {
        'key': e.key,
        'value': e.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  // -------------------------------------------------------------------------
  // Plans and meals
  // -------------------------------------------------------------------------

  Future<MealPlan> getOrCreatePlan(DateTime weekStart) async {
    final database = await _d;
    final key = dateKey(weekStart);
    final existing = await database.query(
      'plans',
      where: 'week_start = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (existing.isNotEmpty) return MealPlan.fromMap(existing.first);
    final plan = MealPlan(
      id: newId('plan'),
      weekStart: dateOnly(weekStart),
      createdAt: DateTime.now(),
    );
    await database.insert('plans', plan.toMap());
    return plan;
  }

  Future<MealPlan?> findPlan(DateTime weekStart) async {
    final rows = await (await _d).query(
      'plans',
      where: 'week_start = ?',
      whereArgs: [dateKey(weekStart)],
      limit: 1,
    );
    return rows.isEmpty ? null : MealPlan.fromMap(rows.first);
  }

  Future<List<ScheduledMeal>> loadMeals(String planId) async {
    final rows = await (await _d).query(
      'scheduled_meals',
      where: 'plan_id = ?',
      whereArgs: [planId],
      orderBy:
          'date, CASE slot WHEN \'breakfast\' THEN 0 WHEN \'lunch\' THEN 1 WHEN \'dinner\' THEN 2 ELSE 3 END, sort_order, created_at',
    );
    return rows.map(ScheduledMeal.fromMap).toList();
  }

  Future<void> insertMeal(ScheduledMeal meal) async {
    await (await _d).insert('scheduled_meals', meal.toMap());
  }

  Future<void> updateMeal(ScheduledMeal meal) async {
    await (await _d).update(
      'scheduled_meals',
      meal.toMap(),
      where: 'id = ?',
      whereArgs: [meal.id],
    );
  }

  Future<void> deleteMeal(String mealId) async {
    await (await _d).delete(
      'scheduled_meals',
      where: 'id = ?',
      whereArgs: [mealId],
    );
  }

  Future<int> nextMealSortOrder(
    String planId,
    DateTime date,
    MealSlot slot,
  ) async {
    final rows = await (await _d).rawQuery(
      'SELECT MAX(sort_order) AS m FROM scheduled_meals WHERE plan_id = ? AND date = ? AND slot = ?',
      [planId, dateKey(date), slot.name],
    );
    return (Sqflite.firstIntValue(rows) ?? -1) + 1;
  }

  Future<void> recordDiscoveryAction(
    String recipeId,
    String action,
    DateTime weekStart,
  ) async {
    await (await _d).insert('discovery_actions', {
      'recipe_id': recipeId,
      'action': action,
      'week_start': dateKey(weekStart),
      'created_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<DiscoveryAction>> loadDiscoveryActions(DateTime weekStart) async {
    final rows = await (await _d).query(
      'discovery_actions',
      where: 'week_start = ?',
      whereArgs: [dateKey(weekStart)],
    );
    return rows
        .map(
          (r) => DiscoveryAction(
            recipeId: r['recipe_id'] as String,
            action: r['action'] as String,
            weekStart: weekStart,
            createdAt: DateTime.parse(r['created_at'] as String),
          ),
        )
        .toList();
  }

  Future<void> clearDiscoveryActions(DateTime weekStart) async {
    await (await _d).delete(
      'discovery_actions',
      where: 'week_start = ?',
      whereArgs: [dateKey(weekStart)],
    );
  }

  Future<void> clearDiscoveryActionsForRecipe(
    String recipeId,
    DateTime weekStart,
  ) async {
    await (await _d).delete(
      'discovery_actions',
      where: 'recipe_id = ? AND week_start = ?',
      whereArgs: [recipeId, dateKey(weekStart)],
    );
  }

  // -------------------------------------------------------------------------
  // Prep sessions
  // -------------------------------------------------------------------------

  Future<List<PrepSession>> loadPrepSessions(String planId) async {
    final database = await _d;
    final sessionRows = await database.query(
      'prep_sessions',
      where: 'plan_id = ?',
      whereArgs: [planId],
      orderBy: 'date, created_at',
    );
    if (sessionRows.isEmpty) return [];
    final taskRows = await database.query('prep_tasks', orderBy: 'sort_order');
    final tasksBySession = <String, List<PrepTask>>{};
    for (final t in taskRows) {
      tasksBySession
          .putIfAbsent(t['session_id'] as String, () => [])
          .add(PrepTask.fromMap(t));
    }
    return sessionRows.map((s) {
      final id = s['id'] as String;
      return PrepSession.fromMap(s, tasks: tasksBySession[id] ?? const []);
    }).toList();
  }

  Future<PrepSession> createPrepSession(PrepSession session) async {
    final database = await _d;
    await database.transaction((txn) async {
      await txn.insert(
        'prep_sessions',
        session.copyWith(tasks: const []).toMap(),
      );
      for (final task in session.tasks) {
        await txn.insert('prep_tasks', task.toMap());
      }
    });
    return session;
  }

  Future<void> deletePrepSession(String sessionId) async {
    await (await _d).delete(
      'prep_sessions',
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> updatePrepTask(PrepTask task) async {
    final database = await _d;
    final values = task.toMap()..remove('id');
    await database.update(
      'prep_tasks',
      values,
      where: 'id = ?',
      whereArgs: [task.id],
    );
  }

  Future<void> startPrepSession(String sessionId) async {
    await (await _d).update(
      'prep_sessions',
      {
        'status': PrepStatus.inProgress.name,
        'started_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<List<Allocation>> loadAllocationsForPlan(String planId) async {
    final rows = await (await _d).rawQuery(
      '''
      SELECT a.* FROM allocations a
      JOIN prepared_lots pl ON pl.id = a.prepared_lot_id
      JOIN prep_sessions ps ON ps.id = pl.session_id
      WHERE ps.plan_id = ?
    ''',
      [planId],
    );
    return rows.map(Allocation.fromMap).toList();
  }

  Future<List<PreparedLot>> loadPreparedLotsForPlan(String planId) async {
    final rows = await (await _d).rawQuery(
      '''
      SELECT pl.* FROM prepared_lots pl
      JOIN prep_sessions ps ON ps.id = pl.session_id
      WHERE ps.plan_id = ?
      ORDER BY pl.prepared_at
    ''',
      [planId],
    );
    return rows.map(PreparedLot.fromMap).toList();
  }

  Future<List<PreparedLot>> loadAllPreparedLots() async {
    final rows = await (await _d).query(
      'prepared_lots',
      orderBy: 'prepared_at DESC',
    );
    return rows.map(PreparedLot.fromMap).toList();
  }

  Future<PrepCompletionResult> completePrepSession({
    required PrepSession session,
    required Map<String, double> actualYields,
    required Map<String, String> storageNotes,
    required String storage,
    required int estimatedShelfLifeDays,
  }) async {
    final database = await _d;
    final idempotencyKey = 'prep-session-complete:${session.id}';
    final existing = await database.query(
      'completion_events',
      where: 'idempotency_key = ?',
      whereArgs: [idempotencyKey],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final allocations = await loadAllocationsForPlan(session.planId);
      return PrepCompletionResult(
        alreadyCompleted: true,
        allocations: allocations,
        conflicts: const [],
        actualYields: {
          for (final t in session.tasks) t.id: t.actualYield ?? t.plannedYield,
        },
      );
    }

    final now = DateTime.now();
    final allocations = <Allocation>[];
    final conflicts = <MealConflict>[];
    final completedYields = <String, double>{};

    await database.transaction((txn) async {
      // Re-check inside the write transaction so two taps cannot both create
      // production records.
      final eventCheck = await txn.query(
        'completion_events',
        where: 'idempotency_key = ?',
        whereArgs: [idempotencyKey],
        limit: 1,
      );
      if (eventCheck.isNotEmpty) return;

      final sessionRow = await txn.query(
        'prep_sessions',
        where: 'id = ?',
        whereArgs: [session.id],
        limit: 1,
      );
      if (sessionRow.isEmpty) throw StateError('Prep session not found');
      if (sessionRow.first['status'] == PrepStatus.completed.name) return;

      final taskRows = await txn.query(
        'prep_tasks',
        where: 'session_id = ?',
        whereArgs: [session.id],
        orderBy: 'sort_order',
      );
      final mealRows = await txn.query(
        'scheduled_meals',
        where: 'plan_id = ?',
        whereArgs: [session.planId],
        orderBy:
            'date, CASE slot WHEN \'breakfast\' THEN 0 WHEN \'lunch\' THEN 1 WHEN \'dinner\' THEN 2 ELSE 3 END, sort_order, id',
      );
      final meals = mealRows.map(ScheduledMeal.fromMap).toList();
      final recipeIds = meals
          .where((m) => m.recipeId != null)
          .map((m) => m.recipeId!)
          .toSet()
          .toList();
      final componentRows = recipeIds.isEmpty
          ? <Map<String, Object?>>[]
          : await txn.query(
              'recipe_components',
              where:
                  'recipe_id IN (${List.filled(recipeIds.length, '?').join(',')})',
              whereArgs: recipeIds,
            );

      for (var index = 0; index < taskRows.length; index++) {
        final task = PrepTask.fromMap(taskRows[index]);
        final actual = (actualYields[task.id] ?? task.plannedYield)
            .clamp(0, double.infinity)
            .toDouble();
        completedYields[task.id] = actual;
        final note = storageNotes[task.id] ?? '';
        final lot = PreparedLot(
          id: 'lot_${task.id}',
          sessionId: session.id,
          componentId: task.componentId,
          name: task.name,
          plannedQty: task.plannedYield,
          actualQty: actual,
          unit: task.unit,
          preparedAt: now,
          storage: storage,
          userStorageNote: note,
          expiryEstimate: estimatedShelfLifeDays > 0
              ? now.add(Duration(days: estimatedShelfLifeDays))
              : null,
          safetySourceId: 'src-usda-leftovers',
        );
        await txn.insert(
          'prepared_lots',
          lot.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        var remaining = actual;
        for (final meal in meals) {
          if (meal.recipeId == null) continue;
          final uses = componentRows.where(
            (r) =>
                r['recipe_id'] == meal.recipeId &&
                r['component_id'] == task.componentId,
          );
          if (uses.isEmpty) continue;
          final use = uses.first;
          final desired =
              (use['quantity_per_serving'] as num).toDouble() * meal.servings;
          if (desired <= 0) continue;
          final amount = remaining >= desired ? desired : remaining;
          if (amount <= 0) {
            conflicts.add(
              MealConflict(
                type: 'yield-shortfall',
                mealId: meal.id,
                taskId: task.id,
                severity: ConflictSeverity.warning,
                message:
                    '${meal.customTitle ?? 'Meal'} needs ${formatQuantity(desired, task.unit)} of ${task.name.toLowerCase()}, but none of the recorded yield is left.',
              ),
            );
            continue;
          }
          final allocation = Allocation(
            id: 'alloc_${task.id}_${meal.id}_${task.componentId}',
            preparedLotId: lot.id,
            mealId: meal.id,
            componentId: task.componentId,
            quantity: amount,
            createdAt: now,
          );
          await txn.insert(
            'allocations',
            allocation.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          allocations.add(allocation);
          remaining -= amount;
          if (amount + 0.0001 < desired) {
            conflicts.add(
              MealConflict(
                type: 'yield-shortfall',
                mealId: meal.id,
                taskId: task.id,
                severity: ConflictSeverity.warning,
                message:
                    '${meal.customTitle ?? 'Meal'} is ${formatQuantity(desired - amount, task.unit)} short of ${task.name.toLowerCase()}. Adjust this meal or record a replacement.',
              ),
            );
          }
        }

        await txn.update(
          'prep_tasks',
          {
            'actual_yield': actual,
            'status': 'completed',
            'storage_note': note,
            'timer_end': null,
          },
          where: 'id = ?',
          whereArgs: [task.id],
        );
      }

      // A meal becomes "prepared" only when every declared component has an
      // allocation. It is never marked cooked by this transaction.
      final allAllocations = await txn.query('allocations');
      for (final meal in meals) {
        if (meal.recipeId == null || meal.status != MealStatus.planned) {
          continue;
        }
        final uses = componentRows
            .where((r) => r['recipe_id'] == meal.recipeId)
            .toList();
        if (uses.isEmpty) continue;
        var fullyAllocated = true;
        for (final use in uses) {
          final needed =
              (use['quantity_per_serving'] as num).toDouble() * meal.servings;
          final got = allAllocations
              .where(
                (a) =>
                    a['meal_id'] == meal.id &&
                    a['component_id'] == use['component_id'],
              )
              .fold<double>(
                0,
                (sum, a) => sum + (a['quantity'] as num).toDouble(),
              );
          if (got + 0.0001 < needed) {
            fullyAllocated = false;
            break;
          }
        }
        if (fullyAllocated) {
          await txn.update(
            'scheduled_meals',
            {'status': MealStatus.prepared.name},
            where: 'id = ? AND status = ?',
            whereArgs: [meal.id, MealStatus.planned.name],
          );
        }
      }

      await txn.update(
        'prep_tasks',
        {'status': 'done'},
        where: 'session_id = ?',
        whereArgs: [session.id],
      );
      await txn.update(
        'prep_sessions',
        {
          'status': PrepStatus.completed.name,
          'completed_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [session.id],
      );
      await txn.insert('completion_events', {
        'id': newId('event'),
        'type': 'prep_session_completed',
        'entity_id': session.id,
        'idempotency_key': idempotencyKey,
        'payload': jsonEncode({
          'actual_yields': completedYields,
          'conflicts': conflicts.map((c) => c.message).toList(),
          'allocations': allocations.length,
        }),
        'created_at': now.toIso8601String(),
      });
    });

    return PrepCompletionResult(
      alreadyCompleted: false,
      allocations: allocations,
      conflicts: conflicts,
      actualYields: completedYields,
    );
  }

  Future<bool> setMealStatus(ScheduledMeal meal, MealStatus status) async {
    final database = await _d;
    if (status == meal.status) return false;
    final key = 'meal-${status.name}:${meal.id}';
    final now = DateTime.now();
    var changed = false;
    await database.transaction((txn) async {
      final existing = await txn.query(
        'completion_events',
        where: 'idempotency_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (existing.isNotEmpty) return;
      await txn.update(
        'scheduled_meals',
        {
          'status': status.name,
          'completed_at': status == MealStatus.completed
              ? now.toIso8601String()
              : null,
        },
        where: 'id = ?',
        whereArgs: [meal.id],
      );
      if (status == MealStatus.completed) {
        await txn.update(
          'allocations',
          {'consumed_at': now.toIso8601String()},
          where: 'meal_id = ? AND consumed_at IS NULL',
          whereArgs: [meal.id],
        );
      }
      await txn.insert('completion_events', {
        'id': newId('event'),
        'type': 'meal_status_changed',
        'entity_id': meal.id,
        'idempotency_key': key,
        'payload': jsonEncode({'from': meal.status.name, 'to': status.name}),
        'created_at': now.toIso8601String(),
      });
      changed = true;
    });
    return changed;
  }

  // -------------------------------------------------------------------------
  // Inventory
  // -------------------------------------------------------------------------

  Future<List<InventoryLot>> loadInventory() async {
    final rows = await (await _d).query(
      'inventory_lots',
      orderBy: 'entered_at DESC',
    );
    return rows.map(InventoryLot.fromMap).toList();
  }

  Future<void> addInventoryLot(
    InventoryLot lot, {
    String reason = 'purchase',
  }) async {
    final database = await _d;
    await database.transaction((txn) async {
      await txn.insert('inventory_lots', lot.toMap());
      await txn.insert('completion_events', {
        'id': newId('event'),
        'type': 'inventory_added',
        'entity_id': lot.id,
        'idempotency_key': 'inventory-add:${lot.id}',
        'payload': jsonEncode({
          'quantity': lot.quantity,
          'unit': lot.unit.name,
          'reason': reason,
        }),
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  Future<void> updateInventoryLot(
    InventoryLot lot, {
    String reason = 'correction',
  }) async {
    final database = await _d;
    await database.transaction((txn) async {
      await txn.update(
        'inventory_lots',
        lot.toMap(),
        where: 'id = ?',
        whereArgs: [lot.id],
      );
      await txn.insert('completion_events', {
        'id': newId('event'),
        'type': 'inventory_corrected',
        'entity_id': lot.id,
        'idempotency_key': newId('inventory-edit'),
        'payload': jsonEncode({'remaining': lot.remaining, 'reason': reason}),
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  Future<void> deleteInventoryLot(String id) async {
    await (await _d).delete('inventory_lots', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> consumeInventory(String id, double amount) async {
    final database = await _d;
    final rows = await database.query(
      'inventory_lots',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final lot = InventoryLot.fromMap(rows.first);
    final remaining = (lot.remaining - amount)
        .clamp(0, double.infinity)
        .toDouble();
    await database.transaction((txn) async {
      await txn.update(
        'inventory_lots',
        {'remaining': remaining},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('completion_events', {
        'id': newId('event'),
        'type': 'inventory_consumed',
        'entity_id': id,
        'idempotency_key': newId('inventory-use'),
        'payload': jsonEncode({'amount': amount, 'remaining': remaining}),
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  // -------------------------------------------------------------------------
  // Shopping
  // -------------------------------------------------------------------------

  Future<List<ShoppingItem>> loadShoppingItems(String planId) async {
    final rows = await (await _d).query(
      'shopping_items',
      where: 'plan_id = ?',
      whereArgs: [planId],
      orderBy: 'sort_order, name',
    );
    return rows.map(ShoppingItem.fromMap).toList();
  }

  Future<void> replaceGeneratedShoppingItems(
    String planId,
    List<ShoppingItem> generated,
  ) async {
    final database = await _d;
    await database.transaction((txn) async {
      final old = await txn.query(
        'shopping_items',
        where: 'plan_id = ? AND manual = 0',
        whereArgs: [planId],
      );
      final checked = <String, bool>{
        for (final r in old)
          '${r['ingredient_id']}:${r['unit']}':
              (r['checked'] as int? ?? 0) == 1,
      };
      await txn.delete(
        'shopping_items',
        where: 'plan_id = ? AND manual = 0',
        whereArgs: [planId],
      );
      for (final item in generated) {
        final key = '${item.ingredientId}:${item.unit.name}';
        await txn.insert(
          'shopping_items',
          item.copyWith(checked: checked[key] ?? item.checked).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> addManualShoppingItem(ShoppingItem item) async {
    await (await _d).insert('shopping_items', item.toMap());
  }

  Future<void> updateShoppingItem(ShoppingItem item) async {
    final database = await _d;
    await database.update(
      'shopping_items',
      {
        ...item.toMap(),
        'checked_at': item.checked ? DateTime.now().toIso8601String() : null,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteShoppingItem(String id) async {
    await (await _d).delete('shopping_items', where: 'id = ?', whereArgs: [id]);
  }

  // -------------------------------------------------------------------------
  // Backup helpers
  // -------------------------------------------------------------------------

  Future<List<Map<String, Object?>>> exportTable(String table) async {
    return (await _d).query(table);
  }

  Future<int> countTable(String table) async {
    final rows = await (await _d).rawQuery('SELECT COUNT(*) AS n FROM $table');
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  /// Tables in dependency order. A restore writes parents before children.
  static const List<String> backupTables = [
    'settings',
    'sources',
    'ingredients',
    'ingredient_aliases',
    'components',
    'recipes',
    'recipe_ingredients',
    'recipe_components',
    'favorites',
    'collections',
    'collection_recipes',
    'plans',
    'scheduled_meals',
    'prep_sessions',
    'prep_tasks',
    'prepared_lots',
    'allocations',
    'inventory_lots',
    'shopping_items',
    'completion_events',
    'discovery_actions',
  ];

  Future<Map<String, List<Map<String, Object?>>>> exportBackup() async {
    final out = <String, List<Map<String, Object?>>>{};
    for (final table in backupTables) {
      out[table] = await exportTable(table);
    }
    return out;
  }

  /// Replace all local rows with the backup. Runs in one transaction and
  /// leaves foreign keys off only for the duration of the write.
  Future<void> importBackup(Map<String, dynamic> tables) async {
    final db = await _d;
    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      await db.transaction((txn) async {
        for (final table in backupTables.reversed) {
          await txn.delete(table);
        }
        for (final table in backupTables) {
          final rows = tables[table];
          if (rows is! List) continue;
          for (final row in rows) {
            if (row is Map) {
              await txn.insert(table, Map<String, Object?>.from(row));
            }
          }
        }
      });
    } finally {
      await db.execute('PRAGMA foreign_keys = ON');
    }
  }
}
