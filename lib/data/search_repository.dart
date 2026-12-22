import 'package:sqflite/sqflite.dart';

import 'database.dart';
import 'models.dart';

/// Search over the local catalogue. All work happens in SQLite on the device:
/// FTS5 for text, SQL for facet filters and a per-recipe stock match.
class SearchRepository {
  SearchRepository(this.db);

  final AppDatabase db;

  Future<Database> get _d => db.database;

  /// Search recipes and return one page of lightweight summaries.
  Future<RecipeSearchPage> searchRecipes(
    RecipeSearchQuery query, {
    int limit = 30,
    int offset = 0,
  }) async {
    final database = await _d;
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;

    final args = <Object?>[];
    final where = <String>[];
    final match = _ftsMatch(query.text);
    final hasMatch = match != null;

    if (hasMatch) {
      where.add('recipes_fts MATCH ?');
      args.add(match);
    }
    for (final tag in query.dietTags) {
      where.add("r.diet_tags LIKE ? ESCAPE '\\'");
      args.add('%${_like(tag)}%');
    }
    if (query.cuisines.isNotEmpty) {
      where.add(
        'r.cuisine IN (${List.filled(query.cuisines.length, '?').join(',')})',
      );
      args.addAll(query.cuisines);
    }
    if (query.difficulties.isNotEmpty) {
      where.add(
        'r.difficulty IN (${List.filled(query.difficulties.length, '?').join(',')})',
      );
      args.addAll(query.difficulties);
    }
    if (query.costTiers.isNotEmpty) {
      where.add(
        'r.cost_tier IN (${List.filled(query.costTiers.length, '?').join(',')})',
      );
      args.addAll(query.costTiers);
    }
    for (final tool in query.equipment) {
      where.add("r.equipment LIKE ? ESCAPE '\\'");
      args.add('%${_like(tool)}%');
    }
    for (final allergen in query.excludedAllergens) {
      where.add("r.allergen_tags NOT LIKE ? ESCAPE '\\'");
      args.add('%${_like(allergen)}%');
    }
    for (final diet in query.excludedDiets) {
      where.add("r.diet_tags NOT LIKE ? ESCAPE '\\'");
      args.add('%${_like(diet)}%');
    }
    if (query.mealType != null) {
      where.add("r.meal_types LIKE ? ESCAPE '\\'");
      args.add('%${_like(query.mealType!.name)}%');
    }
    if (query.maxTotalMinutes != null) {
      where.add('(r.prep_minutes + r.cook_minutes) <= ?');
      args.add(query.maxTotalMinutes);
    }
    if (query.favoritesOnly) {
      where.add('fav.recipe_id IS NOT NULL');
    }
    if (query.userCreatedOnly) {
      where.add('r.is_user_created = 1');
    }
    if (query.requireComponent) {
      where.add(
        'EXISTS (SELECT 1 FROM recipe_components rc WHERE rc.recipe_id = r.id)',
      );
    }

    final baseWhere = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final base = '''
      SELECT
        r.id, r.title, r.subtitle, r.cuisine, r.image_asset, r.image_url,
        r.prep_minutes, r.cook_minutes, r.base_servings, r.difficulty,
        r.cost_tier, r.meal_types, r.tags, r.diet_tags, r.allergen_tags,
        r.equipment, r.rating, r.cook_count, r.last_cooked_at,
        r.is_user_created,
        CASE WHEN fav.recipe_id IS NULL THEN 0 ELSE 1 END AS is_favorite,
        COALESCE(stock.total, 0) AS stock_total,
        COALESCE(stock.have, 0) AS stock_have,
        COALESCE(stock.expiring, 0) AS stock_expiring,
        CASE
          WHEN COALESCE(stock.total, 0) = 0 THEN 0
          ELSE CAST(COALESCE(stock.have, 0) * 100 / stock.total AS INTEGER)
        END AS stock_pct
        ${hasMatch ? ', bm25(recipes_fts) AS rank' : ', 0.0 AS rank'}
      FROM recipes r
      ${hasMatch ? 'JOIN recipes_fts ON recipes_fts.recipe_id = r.id' : ''}
      LEFT JOIN favorites fav ON fav.recipe_id = r.id
      LEFT JOIN (
        SELECT
          ri.recipe_id,
          COUNT(*) AS total,
          SUM(CASE WHEN EXISTS (
            SELECT 1 FROM inventory_lots il
            WHERE il.ingredient_id = ri.ingredient_id AND il.remaining > 0
          ) THEN 1 ELSE 0 END) AS have,
          SUM(CASE WHEN EXISTS (
            SELECT 1 FROM inventory_lots il
            WHERE il.ingredient_id = ri.ingredient_id
              AND il.remaining > 0
              AND il.expires_at IS NOT NULL
              AND date(il.expires_at) <= date('now', '+3 day')
          ) THEN 1 ELSE 0 END) AS expiring
        FROM recipe_ingredients ri
        WHERE ri.optional = 0
        GROUP BY ri.recipe_id
      ) stock ON stock.recipe_id = r.id
      $baseWhere
    ''';

    final stockFilter = query.minStockMatchPct > 0;
    final filtered = stockFilter
        ? 'SELECT * FROM ($base) WHERE stock_pct >= ?'
        : 'SELECT * FROM ($base)';
    final filterArgs = <Object?>[
      ...args,
      if (stockFilter) query.minStockMatchPct,
    ];

    final countRows = await database.rawQuery(
      'SELECT COUNT(*) AS n FROM ($filtered)',
      filterArgs,
    );
    final total = (countRows.first['n'] as num?)?.toInt() ?? 0;

    final orderBy = _orderBy(query, hasText: hasMatch);
    final rows = await database.rawQuery(
      'SELECT * FROM ($filtered) ORDER BY $orderBy LIMIT ? OFFSET ?',
      [...filterArgs, safeLimit, safeOffset],
    );

    final ids = [for (final row in rows) row['id'] as String];
    final componentIds = await _componentIdsFor(ids);

    final items = <RecipeSummary>[
      for (final row in rows)
        RecipeSummary.fromRow(
          row,
          componentIds: componentIds[row['id']] ?? const [],
          isFavorite: (row['is_favorite'] as num?)?.toInt() == 1,
          stockMatchPct: (row['stock_pct'] as num?)?.toInt() ?? 0,
        ),
    ];

    return RecipeSearchPage(
      items: items,
      total: total,
      offset: safeOffset,
      limit: safeLimit,
    );
  }

  /// Ingredient name and alias prefix search, for fridge quick entry.
  Future<List<String>> suggestIngredientIds(
    String text, {
    int limit = 8,
  }) async {
    final term = text.trim();
    if (term.isEmpty) return const [];
    final database = await _d;
    final pattern = '${_like(term)}%';
    final rows = await database.rawQuery(
      '''
      SELECT i.id AS id, 0 AS rank FROM ingredients i
      WHERE i.name LIKE ? ESCAPE '\\'
      UNION
      SELECT a.ingredient_id AS id, 1 AS rank FROM ingredient_aliases a
      WHERE a.alias LIKE ? ESCAPE '\\'
      ORDER BY rank, id
      LIMIT ?
      ''',
      [pattern, pattern, limit.clamp(1, 50)],
    );
    final seen = <String>{};
    final out = <String>[];
    for (final row in rows) {
      final id = row['id'] as String;
      if (seen.add(id)) out.add(id);
    }
    return out;
  }

  /// Rewrite the full-text index from the current recipe rows.
  Future<void> rebuildIndex() async {
    await AppDatabase.rebuildRecipeFts(await _d);
  }

  Future<Map<String, List<String>>> _componentIdsFor(
    List<String> recipeIds,
  ) async {
    if (recipeIds.isEmpty) return const {};
    final database = await _d;
    final rows = await database.query(
      'recipe_components',
      columns: ['recipe_id', 'component_id'],
      where: 'recipe_id IN (${List.filled(recipeIds.length, '?').join(',')})',
      whereArgs: recipeIds,
    );
    final out = <String, List<String>>{};
    for (final row in rows) {
      out
          .putIfAbsent(row['recipe_id'] as String, () => [])
          .add(row['component_id'] as String);
    }
    return out;
  }

  String _orderBy(RecipeSearchQuery query, {required bool hasText}) {
    switch (query.sortBy) {
      case RecipeSort.relevance:
        return hasText
            ? 'rank, stock_pct DESC, title'
            : 'stock_expiring DESC, title';
      case RecipeSort.stockMatch:
        return 'stock_pct DESC, stock_expiring DESC, title';
      case RecipeSort.quickest:
        return '(prep_minutes + cook_minutes) ASC, title';
      case RecipeSort.rating:
        return 'rating IS NULL, rating DESC, title';
      case RecipeSort.cheapest:
        return "CASE cost_tier WHEN 'budget' THEN 0 WHEN 'moderate' THEN 1 ELSE 2 END, title";
    }
  }

  /// Turn free text into a safe FTS5 MATCH expression. Returns null when the
  /// text has no usable tokens, so the query becomes a plain filter query.
  static String? _ftsMatch(String text) {
    final cleaned = text
        .replaceAll(RegExp(r"[^\p{L}\p{N}\s'-]+", unicode: true), ' ')
        .trim();
    if (cleaned.isEmpty) return null;
    final rawTokens = cleaned.split(RegExp(r'\s+'));
    final parts = <String>[];
    for (var i = 0; i < rawTokens.length; i++) {
      final token = rawTokens[i]
          .replaceAll(RegExp(r"^[-']+|[-']+$"), '')
          .replaceAll('"', '');
      if (token.isEmpty) continue;
      final isLast = i == rawTokens.length - 1;
      // Quote every token so FTS operators in the user text (OR, NEAR, -)
      // are matched as words instead of changing the query.
      parts.add(isLast ? '"$token"*' : '"$token"');
    }
    if (parts.isEmpty) return null;
    return parts.join(' AND ');
  }

  /// Escape LIKE wildcards in user text; the term is used inside %...%.
  static String _like(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
}
