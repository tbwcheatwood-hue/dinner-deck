import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'seed_data.dart';

/// Local SQLite store. The schema is versioned; all changes run in a
/// transaction. There is no server dependency.
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? path, this.seed = true})
    : _factory = factory ?? databaseFactory,
      _path = path;

  static const int schemaVersion = 3;

  final DatabaseFactory _factory;
  final String? _path;
  final bool seed;
  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database async {
    if (_db != null) return _db!;
    // Several loads run at startup. Share one open so seeding cannot run
    // twice and hit a primary-key conflict.
    if (_opening != null) return _opening!;
    _opening = _open();
    try {
      _db = await _opening;
    } finally {
      _opening = null;
    }
    return _db!;
  }

  Future<Database> _open() async {
    final path = _path ?? p.join(await getDatabasesPath(), 'dinner_deck.db');
    _db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createV1(db);
          await _migrateToV2(db);
          await _migrateToV3(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _migrateToV2(db);
          if (oldVersion < 3) await _migrateToV3(db);
        },
      ),
    );
    if (seed) {
      await SeedData.ensureSeeded(_db!);
    }
    return _db!;
  }

  Future<String> get path async => _path ?? (await database).path;

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE sources (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT NOT NULL DEFAULT '',
        license TEXT NOT NULL DEFAULT '',
        license_url TEXT NOT NULL DEFAULT '',
        url TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE ingredients (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        canonical_unit TEXT NOT NULL,
        aliases TEXT NOT NULL DEFAULT '[]',
        allergen_tags TEXT NOT NULL DEFAULT '[]',
        density_g_per_ml REAL,
        package_size REAL,
        package_unit TEXT,
        unit_equivalents TEXT NOT NULL DEFAULT '{}',
        storage_tip TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE ingredient_aliases (
        alias TEXT PRIMARY KEY COLLATE NOCASE,
        ingredient_id TEXT NOT NULL,
        FOREIGN KEY (ingredient_id) REFERENCES ingredients(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE components (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        equipment TEXT NOT NULL DEFAULT '[]',
        prep_minutes INTEGER NOT NULL DEFAULT 20,
        unit TEXT NOT NULL,
        steps TEXT NOT NULL DEFAULT '[]',
        storage_guidance TEXT NOT NULL DEFAULT '',
        safety_source_id TEXT NOT NULL DEFAULT '',
        timer_minutes INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE recipes (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        subtitle TEXT NOT NULL DEFAULT '',
        description TEXT NOT NULL DEFAULT '',
        cuisine TEXT NOT NULL DEFAULT '',
        image_asset TEXT NOT NULL,
        prep_minutes INTEGER NOT NULL,
        cook_minutes INTEGER NOT NULL,
        base_servings INTEGER NOT NULL,
        difficulty TEXT NOT NULL DEFAULT 'easy',
        cost_tier TEXT NOT NULL DEFAULT 'moderate',
        meal_types TEXT NOT NULL DEFAULT '["dinner"]',
        tags TEXT NOT NULL DEFAULT '[]',
        diet_tags TEXT NOT NULL DEFAULT '[]',
        allergen_tags TEXT NOT NULL DEFAULT '[]',
        equipment TEXT NOT NULL DEFAULT '[]',
        steps TEXT NOT NULL DEFAULT '[]',
        source_id TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        is_user_created INTEGER NOT NULL DEFAULT 0,
        created_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (source_id) REFERENCES sources(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE recipe_ingredients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipe_id TEXT NOT NULL,
        ingredient_id TEXT NOT NULL,
        quantity REAL NOT NULL,
        unit TEXT NOT NULL,
        note TEXT,
        optional INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (recipe_id) REFERENCES recipes(id) ON DELETE CASCADE,
        FOREIGN KEY (ingredient_id) REFERENCES ingredients(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE recipe_components (
        recipe_id TEXT NOT NULL,
        component_id TEXT NOT NULL,
        quantity_per_serving REAL NOT NULL,
        unit TEXT NOT NULL,
        PRIMARY KEY (recipe_id, component_id),
        FOREIGN KEY (recipe_id) REFERENCES recipes(id) ON DELETE CASCADE,
        FOREIGN KEY (component_id) REFERENCES components(id)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_recipe_ingredients_recipe ON recipe_ingredients(recipe_id)',
    );
    await db.execute('''
      CREATE TABLE favorites (
        recipe_id TEXT PRIMARY KEY,
        created_at TEXT NOT NULL,
        FOREIGN KEY (recipe_id) REFERENCES recipes(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE collections (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE collection_recipes (
        collection_id TEXT NOT NULL,
        recipe_id TEXT NOT NULL,
        PRIMARY KEY (collection_id, recipe_id),
        FOREIGN KEY (collection_id) REFERENCES collections(id) ON DELETE CASCADE,
        FOREIGN KEY (recipe_id) REFERENCES recipes(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE plans (
        id TEXT PRIMARY KEY,
        week_start TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE scheduled_meals (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL,
        date TEXT NOT NULL,
        slot TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'recipe',
        recipe_id TEXT,
        custom_title TEXT,
        servings INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'planned',
        notes TEXT NOT NULL DEFAULT '',
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        completed_at TEXT,
        FOREIGN KEY (plan_id) REFERENCES plans(id) ON DELETE CASCADE,
        FOREIGN KEY (recipe_id) REFERENCES recipes(id) ON DELETE SET NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_meals_plan_date ON scheduled_meals(plan_id, date)',
    );
    await db.execute('''
      CREATE TABLE prep_sessions (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL,
        date TEXT NOT NULL,
        title TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'planned',
        created_at TEXT NOT NULL,
        started_at TEXT,
        completed_at TEXT,
        FOREIGN KEY (plan_id) REFERENCES plans(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE prep_tasks (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        component_id TEXT NOT NULL,
        name TEXT NOT NULL,
        planned_yield REAL NOT NULL,
        actual_yield REAL,
        unit TEXT NOT NULL,
        duration_minutes INTEGER NOT NULL,
        equipment TEXT NOT NULL DEFAULT '[]',
        scheduled_start_minutes INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending',
        sort_order INTEGER NOT NULL DEFAULT 0,
        storage_note TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (session_id) REFERENCES prep_sessions(id) ON DELETE CASCADE,
        FOREIGN KEY (component_id) REFERENCES components(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE prepared_lots (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        component_id TEXT NOT NULL,
        name TEXT NOT NULL,
        planned_qty REAL NOT NULL,
        actual_qty REAL NOT NULL,
        unit TEXT NOT NULL,
        prepared_at TEXT NOT NULL,
        storage TEXT NOT NULL DEFAULT 'fridge',
        user_storage_note TEXT NOT NULL DEFAULT '',
        expiry_estimate TEXT,
        safety_source_id TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (session_id) REFERENCES prep_sessions(id) ON DELETE CASCADE,
        FOREIGN KEY (component_id) REFERENCES components(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE allocations (
        id TEXT PRIMARY KEY,
        prepared_lot_id TEXT NOT NULL,
        meal_id TEXT NOT NULL,
        component_id TEXT NOT NULL,
        quantity REAL NOT NULL,
        created_at TEXT NOT NULL,
        consumed_at TEXT,
        UNIQUE (prepared_lot_id, meal_id, component_id),
        FOREIGN KEY (prepared_lot_id) REFERENCES prepared_lots(id) ON DELETE CASCADE,
        FOREIGN KEY (meal_id) REFERENCES scheduled_meals(id) ON DELETE CASCADE,
        FOREIGN KEY (component_id) REFERENCES components(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE inventory_lots (
        id TEXT PRIMARY KEY,
        ingredient_id TEXT NOT NULL,
        name TEXT NOT NULL,
        quantity REAL NOT NULL,
        remaining REAL NOT NULL,
        unit TEXT NOT NULL,
        entered_at TEXT NOT NULL,
        storage TEXT NOT NULL DEFAULT 'pantry',
        note TEXT NOT NULL DEFAULT '',
        expires_at TEXT,
        FOREIGN KEY (ingredient_id) REFERENCES ingredients(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE shopping_items (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL,
        ingredient_id TEXT,
        name TEXT NOT NULL,
        quantity REAL NOT NULL DEFAULT 0,
        unit TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'other',
        checked INTEGER NOT NULL DEFAULT 0,
        manual INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (plan_id) REFERENCES plans(id) ON DELETE CASCADE,
        FOREIGN KEY (ingredient_id) REFERENCES ingredients(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE completion_events (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        idempotency_key TEXT NOT NULL UNIQUE,
        payload TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE discovery_actions (
        recipe_id TEXT NOT NULL,
        action TEXT NOT NULL,
        week_start TEXT NOT NULL,
        created_at TEXT NOT NULL,
        PRIMARY KEY (recipe_id, week_start),
        FOREIGN KEY (recipe_id) REFERENCES recipes(id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _migrateToV2(Database db) async {
    await db.execute('ALTER TABLE prep_tasks ADD COLUMN timer_end TEXT');
  }

  Future<void> _migrateToV3(Database db) async {
    await db.execute('ALTER TABLE shopping_items ADD COLUMN checked_at TEXT');
  }
}
