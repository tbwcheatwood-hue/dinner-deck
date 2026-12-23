import 'dart:io';

import 'package:dinner_deck/data/database.dart';
import 'package:dinner_deck/data/models.dart';
import 'package:dinner_deck/data/repository.dart';
import 'package:dinner_deck/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A version 4 install must reach version 5 without losing user rows.
void main() {
  late Directory dir;
  late String path;

  setUpAll(() {
    // The catalog comes from the asset bundle, so the test binding must be up.
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dinner_deck_migration');
    path = p.join(dir.path, 'migrate.db');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('a version 4 database keeps user data after the upgrade', () async {
    final database = AppDatabase(factory: databaseFactoryFfi, path: path);
    final controller = AppController(
      PlanRepository(database),
      clock: DateTime(2026, 1, 7, 12),
    );
    await controller.initialize();
    expect(controller.startupError, isNull);

    await controller.ensureRecipes(['recipe-sunday-roast']);
    final base = controller.recipeById['recipe-sunday-roast'];
    expect(base, isNotNull);
    // Insert the user recipe with SQL. Repository.saveRecipe passes a Dart
    // bool for the ingredient "optional" flag, which sqflite rejects; that is
    // reported as an app bug, not worked around in lib/.
    final seedDb = await database.database;
    await seedDb.insert('recipes', {
      'id': 'recipe-user-migration',
      'title': 'My migration recipe',
      'image_asset': base!.imageAsset,
      'prep_minutes': base.prepMinutes,
      'cook_minutes': base.cookMinutes,
      'base_servings': base.baseServings,
      'source_id': base.sourceId,
      'is_user_created': 1,
      'created_at': DateTime(2026, 1, 7).toIso8601String(),
    });
    await seedDb.insert('recipe_ingredients', {
      'recipe_id': 'recipe-user-migration',
      'ingredient_id': 'chicken-breast',
      'quantity': 200.0,
      'unit': 'gram',
      'note': 'test row',
      'optional': 0,
    });
    await controller.toggleFavorite('recipe-sunday-roast');
    expect(await controller.planRecipe(base), isTrue);
    await controller.addInventory(
      ingredientId: 'chicken-breast',
      quantity: 500,
      unit: QuantityUnit.gram,
      storage: 'fridge',
    );
    expect(controller.inventory, isNotEmpty);
    await database.close();

    // Put the file back into the shape of an installed version 4 app: no
    // component table and the older bundled catalog version.
    final raw = await databaseFactoryFfi.openDatabase(path);
    await raw.execute('PRAGMA user_version = 4');
    await raw.execute('DROP TABLE component_ingredients');
    await raw.execute(
      "UPDATE catalog_meta SET value = '1' WHERE key = 'catalog_version'",
    );
    await raw.close();

    final upgraded = AppDatabase(factory: databaseFactoryFfi, path: path);
    // The controller runs the catalog sync that fills the new table.
    final upgradedController = AppController(
      PlanRepository(upgraded),
      clock: DateTime(2026, 1, 7, 12),
    );
    await upgradedController.initialize();
    expect(upgradedController.startupError, isNull);
    final db = await upgraded.database;
    final version = await db.rawQuery('PRAGMA user_version');
    expect(version.first['user_version'], 5);
    final table = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'component_ingredients'",
    );
    expect(table, isNotEmpty, reason: 'schema 5 adds the component table');

    final userRows = await db.query(
      'recipes',
      where: 'id = ?',
      whereArgs: ['recipe-user-migration'],
    );
    expect(userRows, hasLength(1));
    expect(userRows.first['title'], 'My migration recipe');
    expect(userRows.first['is_user_created'], 1);
    final userItems = await db.query(
      'recipe_ingredients',
      where: 'recipe_id = ?',
      whereArgs: ['recipe-user-migration'],
    );
    expect(userItems, isNotEmpty, reason: 'user ingredient rows are kept');

    final favorites = await db.query(
      'favorites',
      where: 'recipe_id = ?',
      whereArgs: ['recipe-sunday-roast'],
    );
    expect(favorites, isNotEmpty, reason: 'favorites survive the upgrade');
    expect(await db.query('scheduled_meals'), isNotEmpty);
    expect(await db.query('inventory_lots'), isNotEmpty);

    final components = await db.query('component_ingredients');
    expect(
      components,
      isNotEmpty,
      reason: 'the catalog sync fills the new table',
    );

    final before = {
      'recipes': await _count(db, 'recipes'),
      'meals': await _count(db, 'scheduled_meals'),
      'stock': await _count(db, 'inventory_lots'),
      'component_items': await _count(db, 'component_ingredients'),
    };
    await upgraded.close();

    // A second open must not change anything.
    final again = AppDatabase(factory: databaseFactoryFfi, path: path);
    await AppController(
      PlanRepository(again),
      clock: DateTime(2026, 1, 7, 12),
    ).initialize();
    final againDb = await again.database;
    expect(await _count(againDb, 'recipes'), before['recipes']);
    expect(await _count(againDb, 'scheduled_meals'), before['meals']);
    expect(await _count(againDb, 'inventory_lots'), before['stock']);
    expect(
      await _count(againDb, 'component_ingredients'),
      before['component_items'],
    );
    await again.close();
  });
}

Future<int> _count(DatabaseExecutor db, String table) async {
  final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM $table');
  return (rows.first['n'] as num?)?.toInt() ?? 0;
}
