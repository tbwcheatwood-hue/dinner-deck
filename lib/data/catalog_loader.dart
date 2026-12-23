import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show AssetBundle;
import 'package:sqflite/sqflite.dart';

import 'database.dart';

/// What a catalog sync did. [changed] is false when the device already had
/// this catalog version or newer.
class CatalogSyncResult {
  const CatalogSyncResult({
    this.recipesAdded = 0,
    this.recipesUpdated = 0,
    this.ingredientsUpserted = 0,
    this.componentsUpserted = 0,
    this.catalogVersion = 0,
    this.changed = false,
  });

  final int recipesAdded;
  final int recipesUpdated;
  final int ingredientsUpserted;
  final int componentsUpserted;
  final int catalogVersion;
  final bool changed;

  static const none = CatalogSyncResult();
}

/// Imports the bundled catalog (`assets/db/catalog.db`, built by
/// `tool/build_catalog.py`) into the local database.
///
/// Rows are copied with SQLite ATTACH in one transaction. Rules:
/// - only runs when the bundled catalog version is newer than the installed one
/// - never deletes user plans, stock or other user data
/// - never overwrites a recipe with `is_user_created = 1`
/// - leaves the library usable offline, because everything ends up in the
///   device database
class CatalogLoader {
  CatalogLoader(this.bundle, {this.assetPath = 'assets/db/catalog.db'});

  final AssetBundle bundle;
  final String assetPath;

  /// Version recorded in the local `catalog_meta` table. Zero when the
  /// catalog has never been imported.
  static Future<int> installedVersion(DatabaseExecutor db) async {
    final rows = await db.query(
      'catalog_meta',
      where: 'key = ?',
      whereArgs: ['catalog_version'],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return int.tryParse(rows.first['value'] as String? ?? '') ?? 0;
  }

  Future<CatalogSyncResult> syncIfNeeded(Database db) async {
    // Load the bundled file. A missing asset is not fatal: the seed library
    // still works.
    final ByteData data;
    try {
      data = await bundle.load(assetPath);
    } catch (_) {
      return CatalogSyncResult.none;
    }
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (bytes.isEmpty) return CatalogSyncResult.none;

    final dir = await Directory.systemTemp.createTemp('dinner_deck_catalog');
    final file = File('${dir.path}/catalog.db');
    try {
      await file.writeAsBytes(bytes, flush: true);
      await db.execute('ATTACH DATABASE ? AS catalog', [file.path]);
      try {
        final hasMeta = await _tableExists(db, 'catalog');
        if (!hasMeta) return CatalogSyncResult.none;

        final bundled = await _catalogVersion(db);
        if (bundled <= 0) return CatalogSyncResult.none;
        final installed = await installedVersion(db);
        if (bundled <= installed) {
          return CatalogSyncResult(catalogVersion: installed);
        }

        final result = await _apply(db, bundled);
        return result;
      } finally {
        try {
          await db.execute('DETACH DATABASE catalog');
        } catch (_) {
          // A failed transaction may already have detached the file.
        }
      }
    } finally {
      try {
        if (await file.exists()) await file.delete();
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {
        // Temp cleanup can fail on a locked file; it is only a cache.
      }
    }
  }

  Future<int> _catalogVersion(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      "SELECT value FROM catalog.catalog_meta WHERE key = 'catalog_version' LIMIT 1",
    );
    if (rows.isEmpty) return 0;
    return int.tryParse(rows.first['value'] as String? ?? '') ?? 0;
  }

  Future<bool> _tableExists(DatabaseExecutor db, String schema) async {
    try {
      final rows = await db.rawQuery(
        "SELECT name FROM $schema.sqlite_master WHERE type = 'table' AND name = 'recipes' LIMIT 1",
      );
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _upsertTable(
    DatabaseExecutor db, {
    required String table,
    required List<String> columns,
    String? userCreatedGuard,
  }) async {
    final cols = columns.join(', ');
    if (userCreatedGuard != null) {
      // Add rows that are missing locally.
      await db.execute(
        'INSERT INTO main.$table ($cols) '
        'SELECT $cols FROM catalog.$table c '
        'WHERE NOT EXISTS (SELECT 1 FROM main.$table m WHERE m.id = c.id)',
      );
      // Update rows that exist and are not user-created.
      final sets = columns
          .where((c) => c != 'id')
          .map((c) => '$c = (SELECT c.$c FROM catalog.$table c WHERE c.id = main.$table.id)')
          .join(', ');
      await db.execute(
        'UPDATE main.$table SET $sets '
        'WHERE id IN (SELECT id FROM catalog.$table) AND $userCreatedGuard',
      );
    } else {
      await db.execute(
        'INSERT INTO main.$table ($cols) '
        'SELECT $cols FROM catalog.$table c '
        'WHERE NOT EXISTS (SELECT 1 FROM main.$table m WHERE m.id = c.id)',
      );
      final sets = columns
          .where((c) => c != 'id')
          .map((c) => '$c = (SELECT c.$c FROM catalog.$table c WHERE c.id = main.$table.id)')
          .join(', ');
      await db.execute(
        'UPDATE main.$table SET $sets WHERE id IN (SELECT id FROM catalog.$table)',
      );
    }
  }

  Future<CatalogSyncResult> _apply(Database db, int bundled) async {
    const recipeColumns = [
      'id', 'title', 'subtitle', 'description', 'cuisine', 'image_asset',
      'prep_minutes', 'cook_minutes', 'base_servings', 'difficulty', 'cost_tier',
      'meal_types', 'tags', 'diet_tags', 'allergen_tags', 'equipment', 'steps',
      'source_id', 'notes', 'is_user_created', 'created_at', 'updated_at',
      'image_url', 'catalog_version', 'rating', 'cook_count', 'last_cooked_at',
    ];
    const ingredientColumns = [
      'id', 'name', 'category', 'canonical_unit', 'aliases', 'allergen_tags',
      'density_g_per_ml', 'package_size', 'package_unit', 'unit_equivalents',
      'storage_tip', 'kcal_per_100g', 'protein_g_per_100g', 'carbs_g_per_100g',
      'fat_g_per_100g', 'fiber_g_per_100g', 'est_cost_per_unit', 'barcode',
      'default_storage', 'default_shelf_life_days', 'aisle_order',
    ];
    const componentColumns = [
      'id', 'name', 'description', 'equipment', 'prep_minutes', 'unit', 'steps',
      'storage_guidance', 'safety_source_id', 'timer_minutes',
    ];
    const sourceColumns = [
      'id', 'title', 'author', 'license', 'license_url', 'url', 'notes',
    ];

    final before = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM main.recipes WHERE id IN (SELECT id FROM catalog.recipes)',
    );
    final existingBefore = (before.first['n'] as num?)?.toInt() ?? 0;

    await db.transaction((txn) async {
      await _upsertTable(txn, table: 'sources', columns: sourceColumns);
      await _upsertTable(txn, table: 'ingredients', columns: ingredientColumns);
      await txn.execute(
        'INSERT OR IGNORE INTO main.ingredient_aliases (alias, ingredient_id) '
        'SELECT alias, ingredient_id FROM catalog.ingredient_aliases',
      );
      await _upsertTable(txn, table: 'components', columns: componentColumns);

      // A component's ingredient list is owned by the catalog, so it is
      // replaced for catalog components. User data is not touched.
      await txn.execute(
        'DELETE FROM main.component_ingredients WHERE component_id IN '
        '(SELECT id FROM catalog.components)',
      );
      await txn.execute(
        'INSERT OR IGNORE INTO main.component_ingredients '
        '(component_id, ingredient_id, quantity, unit) '
        'SELECT component_id, ingredient_id, quantity, unit '
        'FROM catalog.component_ingredients',
      );

      // Catalog recipes are refreshed. A user-created recipe with the same id
      // keeps its text and children.
      await _upsertTable(
        txn,
        table: 'recipes',
        columns: recipeColumns,
        userCreatedGuard: 'main.recipes.is_user_created = 0',
      );

      // Child rows are replaced for catalog recipes only. The recipe rows are
      // kept, so plans that point at them stay intact.
      await txn.execute(
        'DELETE FROM main.recipe_ingredients WHERE recipe_id IN ('
        'SELECT c.id FROM catalog.recipes c JOIN main.recipes r ON r.id = c.id '
        'WHERE r.is_user_created = 0)',
      );
      await txn.execute(
        'INSERT INTO main.recipe_ingredients '
        '(recipe_id, ingredient_id, quantity, unit, note, optional) '
        'SELECT c.recipe_id, c.ingredient_id, c.quantity, c.unit, c.note, c.optional '
        'FROM catalog.recipe_ingredients c '
        'JOIN main.recipes r ON r.id = c.recipe_id WHERE r.is_user_created = 0',
      );
      await txn.execute(
        'DELETE FROM main.recipe_components WHERE recipe_id IN ('
        'SELECT c.id FROM catalog.recipes c JOIN main.recipes r ON r.id = c.id '
        'WHERE r.is_user_created = 0)',
      );
      await txn.execute(
        'INSERT OR IGNORE INTO main.recipe_components '
        '(recipe_id, component_id, quantity_per_serving, unit) '
        'SELECT c.recipe_id, c.component_id, c.quantity_per_serving, c.unit '
        'FROM catalog.recipe_components c '
        'JOIN main.recipes r ON r.id = c.recipe_id WHERE r.is_user_created = 0',
      );

      final metaRows = await txn.rawQuery(
        'SELECT key, value FROM catalog.catalog_meta',
      );
      for (final row in metaRows) {
        await txn.rawInsert(
          'INSERT OR REPLACE INTO main.catalog_meta (key, value) VALUES (?, ?)',
          [row['key'], row['value']],
        );
      }
    });

    // Index text depends on ingredient names and aliases, which live in the
    // main database, so the index is rebuilt after the copy.
    await AppDatabase.rebuildRecipeFts(db);

    final counts = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM main.recipes WHERE id IN (SELECT id FROM catalog.recipes) AND is_user_created = 0',
    );
    final total = (counts.first['n'] as num?)?.toInt() ?? existingBefore;
    final added = total > existingBefore ? total - existingBefore : 0;
    final updated = existingBefore;

    return CatalogSyncResult(
      recipesAdded: added,
      recipesUpdated: updated,
      ingredientsUpserted: await _catalogCount(db, 'ingredients'),
      componentsUpserted: await _catalogCount(db, 'components'),
      catalogVersion: bundled,
      changed: true,
    );
  }

  Future<int> _catalogCount(DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM catalog.$table');
    return (rows.first['n'] as num?)?.toInt() ?? 0;
  }
}
