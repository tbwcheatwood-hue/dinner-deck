import 'dart:convert';

/// Canonical units. Mass and volume convert within their own dimension.
/// Volume-to-mass conversion is only allowed when an ingredient has a
/// reviewed density. Count units never convert unless the ingredient declares
/// an explicit equivalent.
enum QuantityUnit {
  gram,
  kilogram,
  milliliter,
  liter,
  teaspoon,
  tablespoon,
  cup,
  piece,
  clove,
  can,
  bunch,
  slice,
  pinch,
  wrap,
  portion,
}

enum UnitDimension { mass, volume, count }

extension QuantityUnitX on QuantityUnit {
  String get symbol => switch (this) {
    QuantityUnit.gram => 'g',
    QuantityUnit.kilogram => 'kg',
    QuantityUnit.milliliter => 'ml',
    QuantityUnit.liter => 'L',
    QuantityUnit.teaspoon => 'tsp',
    QuantityUnit.tablespoon => 'tbsp',
    QuantityUnit.cup => 'cup',
    QuantityUnit.piece => 'pc',
    QuantityUnit.clove => 'clove',
    QuantityUnit.can => 'can',
    QuantityUnit.bunch => 'bunch',
    QuantityUnit.slice => 'slice',
    QuantityUnit.pinch => 'pinch',
    QuantityUnit.wrap => 'wrap',
    QuantityUnit.portion => 'portion',
  };

  String get label => switch (this) {
    QuantityUnit.gram => 'grams',
    QuantityUnit.kilogram => 'kilograms',
    QuantityUnit.milliliter => 'milliliters',
    QuantityUnit.liter => 'liters',
    QuantityUnit.teaspoon => 'teaspoons',
    QuantityUnit.tablespoon => 'tablespoons',
    QuantityUnit.cup => 'cups',
    QuantityUnit.piece => 'pieces',
    QuantityUnit.clove => 'cloves',
    QuantityUnit.can => 'cans',
    QuantityUnit.bunch => 'bunches',
    QuantityUnit.slice => 'slices',
    QuantityUnit.pinch => 'pinches',
    QuantityUnit.wrap => 'wraps',
    QuantityUnit.portion => 'portions',
  };

  UnitDimension get dimension => switch (this) {
    QuantityUnit.gram || QuantityUnit.kilogram => UnitDimension.mass,
    QuantityUnit.milliliter ||
    QuantityUnit.liter ||
    QuantityUnit.teaspoon ||
    QuantityUnit.tablespoon ||
    QuantityUnit.cup => UnitDimension.volume,
    _ => UnitDimension.count,
  };

  /// Factor to the dimension base (g or ml). Count units return 1.
  double get toBase => switch (this) {
    QuantityUnit.gram => 1,
    QuantityUnit.kilogram => 1000,
    QuantityUnit.milliliter => 1,
    QuantityUnit.liter => 1000,
    QuantityUnit.teaspoon => 5,
    QuantityUnit.tablespoon => 15,
    QuantityUnit.cup => 240,
    _ => 1,
  };

  static QuantityUnit parse(String? value) {
    if (value == null) return QuantityUnit.gram;
    return QuantityUnit.values.firstWhere(
      (u) => u.name == value || u.symbol == value,
      orElse: () => QuantityUnit.gram,
    );
  }
}

String formatNumber(double value, {int maxDecimals = 2}) {
  if ((value - value.roundToDouble()).abs() < 0.005) {
    return value.round().toString();
  }
  var s = value.toStringAsFixed(maxDecimals);
  s = s.replaceFirst(RegExp(r'0+$'), '');
  s = s.replaceFirst(RegExp(r'\.$'), '');
  return s;
}

String formatQuantity(double value, QuantityUnit unit) {
  // Keep grams and milliliters readable; use kg/L for large amounts.
  if (unit == QuantityUnit.gram && value >= 1000) {
    return '${formatNumber(value / 1000)} kg';
  }
  if (unit == QuantityUnit.milliliter && value >= 1000) {
    return '${formatNumber(value / 1000)} L';
  }
  return '${formatNumber(value)} ${unit.symbol}';
}

String formatQuantityLong(double value, QuantityUnit unit) {
  final n = formatNumber(value);
  final label = value == 1 ? unit.symbol : unit.label;
  return '$n $label';
}

class Ingredient {
  const Ingredient({
    required this.id,
    required this.name,
    required this.category,
    required this.canonicalUnit,
    this.aliases = const [],
    this.allergenTags = const [],
    this.densityGPerMl,
    this.packageSize,
    this.packageUnit,
    this.unitEquivalents = const {},
    this.storageTip,
    this.kcalPer100g,
    this.proteinGPer100g,
    this.carbsGPer100g,
    this.fatGPer100g,
    this.fiberGPer100g,
    this.estCostPerUnit,
    this.barcode,
    this.defaultStorage = 'pantry',
    this.defaultShelfLifeDays,
    this.aisleOrder = 50,
  });

  final String id;
  final String name;
  final String category;
  final QuantityUnit canonicalUnit;
  final List<String> aliases;
  final List<String> allergenTags;

  /// Reviewed grams per millilitre. Null means volume-to-mass is unsupported.
  final double? densityGPerMl;

  /// Optional reviewed package size. Null means no package suggestion.
  final double? packageSize;
  final QuantityUnit? packageUnit;

  /// Explicit count/unit equivalents, expressed in [canonicalUnit].
  /// Example: garlic {clove: 3} means one clove is 3 g.
  final Map<String, double> unitEquivalents;
  final String? storageTip;

  /// Nutrition per 100 g of the raw ingredient. Null means unknown.
  final double? kcalPer100g;
  final double? proteinGPer100g;
  final double? carbsGPer100g;
  final double? fatGPer100g;
  final double? fiberGPer100g;

  /// Estimated price of one [canonicalUnit] in the user's local currency.
  final double? estCostPerUnit;
  final String? barcode;
  final String defaultStorage;
  final int? defaultShelfLifeDays;
  final int aisleOrder;

  bool get hasNutrition => kcalPer100g != null;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'category': category,
    'canonical_unit': canonicalUnit.name,
    'aliases': jsonEncode(aliases),
    'allergen_tags': jsonEncode(allergenTags),
    'density_g_per_ml': densityGPerMl,
    'package_size': packageSize,
    'package_unit': packageUnit?.name,
    'unit_equivalents': jsonEncode(unitEquivalents),
    'storage_tip': storageTip,
    'kcal_per_100g': kcalPer100g,
    'protein_g_per_100g': proteinGPer100g,
    'carbs_g_per_100g': carbsGPer100g,
    'fat_g_per_100g': fatGPer100g,
    'fiber_g_per_100g': fiberGPer100g,
    'est_cost_per_unit': estCostPerUnit,
    'barcode': barcode,
    'default_storage': defaultStorage,
    'default_shelf_life_days': defaultShelfLifeDays,
    'aisle_order': aisleOrder,
  };

  factory Ingredient.fromMap(Map<String, dynamic> m) => Ingredient(
    id: m['id'] as String,
    name: m['name'] as String,
    category: m['category'] as String? ?? 'other',
    canonicalUnit: QuantityUnitX.parse(m['canonical_unit'] as String?),
    aliases: _stringList(m['aliases']),
    allergenTags: _stringList(m['allergen_tags']),
    densityGPerMl: (m['density_g_per_ml'] as num?)?.toDouble(),
    packageSize: (m['package_size'] as num?)?.toDouble(),
    packageUnit: m['package_unit'] == null
        ? null
        : QuantityUnitX.parse(m['package_unit'] as String?),
    unitEquivalents: _doubleMap(m['unit_equivalents']),
    storageTip: m['storage_tip'] as String?,
    kcalPer100g: (m['kcal_per_100g'] as num?)?.toDouble(),
    proteinGPer100g: (m['protein_g_per_100g'] as num?)?.toDouble(),
    carbsGPer100g: (m['carbs_g_per_100g'] as num?)?.toDouble(),
    fatGPer100g: (m['fat_g_per_100g'] as num?)?.toDouble(),
    fiberGPer100g: (m['fiber_g_per_100g'] as num?)?.toDouble(),
    estCostPerUnit: (m['est_cost_per_unit'] as num?)?.toDouble(),
    barcode: m['barcode'] as String?,
    defaultStorage: m['default_storage'] as String? ?? 'pantry',
    defaultShelfLifeDays: (m['default_shelf_life_days'] as num?)?.toInt(),
    aisleOrder: (m['aisle_order'] as num?)?.toInt() ?? 50,
  );
}

/// Convert [value] from [from] to [to]. Returns null when no reviewed
/// conversion exists. Never guesses a density or a package size.
double? convertQuantity(
  double value,
  QuantityUnit from,
  QuantityUnit to, {
  Ingredient? ingredient,
}) {
  if (from == to) return value;
  if (from.dimension == to.dimension) {
    return value * from.toBase / to.toBase;
  }
  if (ingredient == null) return null;

  // Explicit ingredient-specific equivalents first (clove -> g, etc.).
  final canonical = ingredient.canonicalUnit;
  double? inCanonical;
  if (from == canonical) {
    inCanonical = value;
  } else if (ingredient.unitEquivalents.containsKey(from.name)) {
    inCanonical = value * ingredient.unitEquivalents[from.name]!;
  }
  if (inCanonical != null) {
    if (canonical == to) return inCanonical;
    if (canonical.dimension == to.dimension) {
      return inCanonical * canonical.toBase / to.toBase;
    }
    if (ingredient.densityGPerMl != null) {
      if (canonical.dimension == UnitDimension.mass &&
          to.dimension == UnitDimension.volume) {
        return inCanonical / ingredient.densityGPerMl! / to.toBase;
      }
      if (canonical.dimension == UnitDimension.volume &&
          to.dimension == UnitDimension.mass) {
        return inCanonical * ingredient.densityGPerMl! / to.toBase;
      }
    }
  }

  // Reviewed density allows mass <-> volume directly.
  if (ingredient.densityGPerMl != null) {
    if (from.dimension == UnitDimension.mass &&
        to.dimension == UnitDimension.volume) {
      final grams = value * from.toBase;
      return grams / ingredient.densityGPerMl! / to.toBase;
    }
    if (from.dimension == UnitDimension.volume &&
        to.dimension == UnitDimension.mass) {
      final ml = value * from.toBase;
      return ml * ingredient.densityGPerMl! / to.toBase;
    }
  }
  return null;
}

class RecipeIngredient {
  const RecipeIngredient({
    required this.ingredientId,
    required this.quantity,
    required this.unit,
    this.note,
    this.optional = false,
  });

  final String ingredientId;
  final double quantity;
  final QuantityUnit unit;
  final String? note;
  final bool optional;

  Map<String, dynamic> toMap() => {
    'ingredient_id': ingredientId,
    'quantity': quantity,
    'unit': unit.name,
    'note': note,
    'optional': optional,
  };

  factory RecipeIngredient.fromMap(Map<String, dynamic> m) => RecipeIngredient(
    ingredientId: m['ingredient_id'] as String,
    quantity: (m['quantity'] as num).toDouble(),
    unit: QuantityUnitX.parse(m['unit'] as String?),
    note: m['note'] as String?,
    // SQLite stores booleans as 0/1.
    optional: m['optional'] is int
        ? (m['optional'] as int) == 1
        : (m['optional'] as bool? ?? false),
  );

  RecipeIngredient scaled(double factor) => RecipeIngredient(
    ingredientId: ingredientId,
    quantity: quantity * factor,
    unit: unit,
    note: note,
    optional: optional,
  );
}

class ComponentUse {
  const ComponentUse({
    required this.componentId,
    required this.quantityPerServing,
    required this.unit,
  });

  final String componentId;
  final double quantityPerServing;
  final QuantityUnit unit;

  Map<String, dynamic> toMap() => {
    'component_id': componentId,
    'quantity_per_serving': quantityPerServing,
    'unit': unit.name,
  };

  factory ComponentUse.fromMap(Map<String, dynamic> m) => ComponentUse(
    componentId: m['component_id'] as String,
    quantityPerServing: (m['quantity_per_serving'] as num).toDouble(),
    unit: QuantityUnitX.parse(m['unit'] as String?),
  );
}

class ComponentDef {
  const ComponentDef({
    required this.id,
    required this.name,
    required this.description,
    required this.equipment,
    required this.prepMinutes,
    required this.unit,
    required this.steps,
    required this.storageGuidance,
    required this.safetySourceId,
    this.timerMinutes,
    this.ingredients = const [],
  });

  final String id;
  final String name;
  final String description;
  final List<String> equipment;
  final int prepMinutes;
  final QuantityUnit unit;
  final List<String> steps;
  final String storageGuidance;
  final String safetySourceId;
  final int? timerMinutes;

  /// What the component is made of, for 100 g or 100 ml of the finished
  /// component. Nutrition and cost for a recipe that uses the component come
  /// from this list.
  final List<RecipeIngredient> ingredients;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'equipment': jsonEncode(equipment),
    'prep_minutes': prepMinutes,
    'unit': unit.name,
    'steps': jsonEncode(steps),
    'storage_guidance': storageGuidance,
    'safety_source_id': safetySourceId,
    'timer_minutes': timerMinutes,
  };

  factory ComponentDef.fromMap(
    Map<String, dynamic> m, {
    List<RecipeIngredient> ingredients = const [],
  }) => ComponentDef(
    id: m['id'] as String,
    name: m['name'] as String,
    description: m['description'] as String? ?? '',
    equipment: _stringList(m['equipment']),
    prepMinutes: m['prep_minutes'] as int? ?? 20,
    unit: QuantityUnitX.parse(m['unit'] as String?),
    steps: _stringList(m['steps']),
    storageGuidance: m['storage_guidance'] as String? ?? '',
    safetySourceId: m['safety_source_id'] as String? ?? 'src-usda-leftovers',
    timerMinutes: m['timer_minutes'] as int?,
    ingredients: ingredients,
  );
}

class Recipe {
  const Recipe({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.cuisine,
    required this.imageAsset,
    required this.prepMinutes,
    required this.cookMinutes,
    required this.baseServings,
    required this.difficulty,
    required this.costTier,
    required this.mealTypes,
    required this.tags,
    required this.dietTags,
    required this.allergenTags,
    required this.equipment,
    required this.ingredients,
    required this.components,
    required this.steps,
    required this.sourceId,
    this.notes = '',
    this.isUserCreated = false,
    this.createdAt,
    this.updatedAt,
    this.imageUrl,
    this.catalogVersion = 1,
    this.rating,
    this.cookCount = 0,
    this.lastCookedAt,
  });

  final String id;
  final String title;
  final String subtitle;
  final String description;
  final String cuisine;
  final String imageAsset;
  final int prepMinutes;
  final int cookMinutes;
  final int baseServings;
  final String difficulty;
  final String costTier;
  final List<String> mealTypes;
  final List<String> tags;
  final List<String> dietTags;
  final List<String> allergenTags;
  final List<String> equipment;
  final List<RecipeIngredient> ingredients;
  final List<ComponentUse> components;
  final List<String> steps;
  final String sourceId;
  final String notes;
  final bool isUserCreated;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Remote image for catalog recipes. The app shows a local placeholder
  /// offline, so this is never required.
  final String? imageUrl;

  /// Bundled catalog revision that produced this row.
  final int catalogVersion;

  /// 1 to 5 stars, set by the cook. Null means not rated.
  final int? rating;
  final int cookCount;
  final DateTime? lastCookedAt;

  int get totalMinutes => prepMinutes + cookMinutes;
  bool get isQuick => totalMinutes <= 30;

  Recipe copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? description,
    String? cuisine,
    String? imageAsset,
    int? prepMinutes,
    int? cookMinutes,
    int? baseServings,
    String? difficulty,
    String? costTier,
    List<String>? mealTypes,
    List<String>? tags,
    List<String>? dietTags,
    List<String>? allergenTags,
    List<String>? equipment,
    List<RecipeIngredient>? ingredients,
    List<ComponentUse>? components,
    List<String>? steps,
    String? sourceId,
    String? notes,
    bool? isUserCreated,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? imageUrl,
    int? catalogVersion,
    int? rating,
    bool clearRating = false,
    int? cookCount,
    DateTime? lastCookedAt,
  }) => Recipe(
    id: id ?? this.id,
    title: title ?? this.title,
    subtitle: subtitle ?? this.subtitle,
    description: description ?? this.description,
    cuisine: cuisine ?? this.cuisine,
    imageAsset: imageAsset ?? this.imageAsset,
    prepMinutes: prepMinutes ?? this.prepMinutes,
    cookMinutes: cookMinutes ?? this.cookMinutes,
    baseServings: baseServings ?? this.baseServings,
    difficulty: difficulty ?? this.difficulty,
    costTier: costTier ?? this.costTier,
    mealTypes: mealTypes ?? this.mealTypes,
    tags: tags ?? this.tags,
    dietTags: dietTags ?? this.dietTags,
    allergenTags: allergenTags ?? this.allergenTags,
    equipment: equipment ?? this.equipment,
    ingredients: ingredients ?? this.ingredients,
    components: components ?? this.components,
    steps: steps ?? this.steps,
    sourceId: sourceId ?? this.sourceId,
    notes: notes ?? this.notes,
    isUserCreated: isUserCreated ?? this.isUserCreated,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    imageUrl: imageUrl ?? this.imageUrl,
    catalogVersion: catalogVersion ?? this.catalogVersion,
    rating: clearRating ? null : (rating ?? this.rating),
    cookCount: cookCount ?? this.cookCount,
    lastCookedAt: lastCookedAt ?? this.lastCookedAt,
  );
}

class SourceRecord {
  const SourceRecord({
    required this.id,
    required this.title,
    required this.author,
    required this.license,
    required this.licenseUrl,
    required this.url,
    required this.notes,
  });

  final String id;
  final String title;
  final String author;
  final String license;
  final String licenseUrl;
  final String url;
  final String notes;

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'author': author,
    'license': license,
    'license_url': licenseUrl,
    'url': url,
    'notes': notes,
  };

  factory SourceRecord.fromMap(Map<String, dynamic> m) => SourceRecord(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    author: m['author'] as String? ?? '',
    license: m['license'] as String? ?? '',
    licenseUrl: m['license_url'] as String? ?? '',
    url: m['url'] as String? ?? '',
    notes: m['notes'] as String? ?? '',
  );
}

enum MealSlot { breakfast, lunch, dinner, snack }

extension MealSlotX on MealSlot {
  String get label => switch (this) {
    MealSlot.breakfast => 'Breakfast',
    MealSlot.lunch => 'Lunch',
    MealSlot.dinner => 'Dinner',
    MealSlot.snack => 'Snack',
  };
}

enum MealStatus { planned, prepared, cooked, completed }

extension MealStatusX on MealStatus {
  String get label => switch (this) {
    MealStatus.planned => 'Planned',
    MealStatus.prepared => 'Prepared',
    MealStatus.cooked => 'Cooked',
    MealStatus.completed => 'Completed',
  };
}

enum MealKind { recipe, custom, restaurant, leftover }

extension MealKindX on MealKind {
  String get label => switch (this) {
    MealKind.recipe => 'Recipe',
    MealKind.custom => 'Custom meal',
    MealKind.restaurant => 'Restaurant outing',
    MealKind.leftover => 'Leftover night',
  };
}

class ScheduledMeal {
  const ScheduledMeal({
    required this.id,
    required this.planId,
    required this.date,
    required this.slot,
    required this.kind,
    this.recipeId,
    this.customTitle,
    required this.servings,
    required this.status,
    this.notes = '',
    required this.sortOrder,
    required this.createdAt,
    this.completedAt,
    this.sourceMealId,
  });

  final String id;
  final String planId;
  final DateTime date;
  final MealSlot slot;
  final MealKind kind;
  final String? recipeId;
  final String? customTitle;
  final int servings;
  final MealStatus status;
  final String notes;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime? completedAt;

  /// Set on a leftover night. Points at the cook night that made the food,
  /// so shopping and prep count it once.
  final String? sourceMealId;

  bool get isLeftover => sourceMealId != null;

  ScheduledMeal copyWith({
    String? id,
    String? planId,
    DateTime? date,
    MealSlot? slot,
    MealKind? kind,
    String? recipeId,
    String? customTitle,
    int? servings,
    MealStatus? status,
    String? notes,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? completedAt,
    String? sourceMealId,
    bool clearSourceMeal = false,
  }) => ScheduledMeal(
    id: id ?? this.id,
    planId: planId ?? this.planId,
    date: date ?? this.date,
    slot: slot ?? this.slot,
    kind: kind ?? this.kind,
    recipeId: recipeId ?? this.recipeId,
    customTitle: customTitle ?? this.customTitle,
    servings: servings ?? this.servings,
    status: status ?? this.status,
    notes: notes ?? this.notes,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    completedAt: completedAt ?? this.completedAt,
    sourceMealId: clearSourceMeal
        ? null
        : (sourceMealId ?? this.sourceMealId),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'plan_id': planId,
    'date': dateKey(date),
    'slot': slot.name,
    'kind': kind.name,
    'recipe_id': recipeId,
    'custom_title': customTitle,
    'servings': servings,
    'status': status.name,
    'notes': notes,
    'sort_order': sortOrder,
    'created_at': createdAt.toIso8601String(),
    'completed_at': completedAt?.toIso8601String(),
    'source_meal_id': sourceMealId,
  };

  factory ScheduledMeal.fromMap(Map<String, dynamic> m) => ScheduledMeal(
    id: m['id'] as String,
    planId: m['plan_id'] as String,
    date: parseDateKey(m['date'] as String),
    slot: MealSlot.values.firstWhere(
      (e) => e.name == m['slot'],
      orElse: () => MealSlot.dinner,
    ),
    kind: MealKind.values.firstWhere(
      (e) => e.name == m['kind'],
      orElse: () => MealKind.recipe,
    ),
    recipeId: m['recipe_id'] as String?,
    customTitle: m['custom_title'] as String?,
    servings: m['servings'] as int? ?? 2,
    status: MealStatus.values.firstWhere(
      (e) => e.name == m['status'],
      orElse: () => MealStatus.planned,
    ),
    notes: m['notes'] as String? ?? '',
    sortOrder: m['sort_order'] as int? ?? 0,
    createdAt: DateTime.parse(m['created_at'] as String),
    completedAt: m['completed_at'] == null
        ? null
        : DateTime.parse(m['completed_at'] as String),
    sourceMealId: m['source_meal_id'] as String?,
  );
}

class MealPlan {
  const MealPlan({
    required this.id,
    required this.weekStart,
    required this.createdAt,
  });

  final String id;
  final DateTime weekStart;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'id': id,
    'week_start': dateKey(weekStart),
    'created_at': createdAt.toIso8601String(),
  };

  factory MealPlan.fromMap(Map<String, dynamic> m) => MealPlan(
    id: m['id'] as String,
    weekStart: parseDateKey(m['week_start'] as String),
    createdAt: DateTime.parse(m['created_at'] as String),
  );
}

enum PrepStatus { draft, planned, inProgress, completed }

class PrepTask {
  const PrepTask({
    required this.id,
    required this.sessionId,
    required this.componentId,
    required this.name,
    required this.plannedYield,
    this.actualYield,
    required this.unit,
    required this.durationMinutes,
    required this.equipment,
    required this.scheduledStartMinutes,
    required this.status,
    required this.sortOrder,
    this.timerEnd,
    this.storageNote = '',
  });

  final String id;
  final String sessionId;
  final String componentId;
  final String name;
  final double plannedYield;
  final double? actualYield;
  final QuantityUnit unit;
  final int durationMinutes;
  final List<String> equipment;
  final int scheduledStartMinutes;
  final String status;
  final int sortOrder;
  final DateTime? timerEnd;
  final String storageNote;

  PrepTask copyWith({
    String? id,
    String? sessionId,
    String? componentId,
    String? name,
    double? plannedYield,
    double? actualYield,
    bool clearActualYield = false,
    QuantityUnit? unit,
    int? durationMinutes,
    List<String>? equipment,
    int? scheduledStartMinutes,
    String? status,
    int? sortOrder,
    DateTime? timerEnd,
    bool clearTimerEnd = false,
    String? storageNote,
  }) => PrepTask(
    id: id ?? this.id,
    sessionId: sessionId ?? this.sessionId,
    componentId: componentId ?? this.componentId,
    name: name ?? this.name,
    plannedYield: plannedYield ?? this.plannedYield,
    actualYield: clearActualYield ? null : (actualYield ?? this.actualYield),
    unit: unit ?? this.unit,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    equipment: equipment ?? this.equipment,
    scheduledStartMinutes: scheduledStartMinutes ?? this.scheduledStartMinutes,
    status: status ?? this.status,
    sortOrder: sortOrder ?? this.sortOrder,
    timerEnd: clearTimerEnd ? null : (timerEnd ?? this.timerEnd),
    storageNote: storageNote ?? this.storageNote,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'session_id': sessionId,
    'component_id': componentId,
    'name': name,
    'planned_yield': plannedYield,
    'actual_yield': actualYield,
    'unit': unit.name,
    'duration_minutes': durationMinutes,
    'equipment': jsonEncode(equipment),
    'scheduled_start_minutes': scheduledStartMinutes,
    'status': status,
    'sort_order': sortOrder,
    'timer_end': timerEnd?.toIso8601String(),
    'storage_note': storageNote,
  };

  factory PrepTask.fromMap(Map<String, dynamic> m) => PrepTask(
    id: m['id'] as String,
    sessionId: m['session_id'] as String,
    componentId: m['component_id'] as String,
    name: m['name'] as String,
    plannedYield: (m['planned_yield'] as num).toDouble(),
    actualYield: (m['actual_yield'] as num?)?.toDouble(),
    unit: QuantityUnitX.parse(m['unit'] as String?),
    durationMinutes: m['duration_minutes'] as int? ?? 20,
    equipment: _stringList(m['equipment']),
    scheduledStartMinutes: m['scheduled_start_minutes'] as int? ?? 0,
    status: m['status'] as String? ?? 'pending',
    sortOrder: m['sort_order'] as int? ?? 0,
    timerEnd: m['timer_end'] == null
        ? null
        : DateTime.tryParse(m['timer_end'] as String),
    storageNote: m['storage_note'] as String? ?? '',
  );
}

class PrepSession {
  const PrepSession({
    required this.id,
    required this.planId,
    required this.date,
    required this.title,
    required this.status,
    required this.createdAt,
    this.startedAt,
    this.completedAt,
    this.tasks = const [],
  });

  final String id;
  final String planId;
  final DateTime date;
  final String title;
  final PrepStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final List<PrepTask> tasks;

  PrepSession copyWith({
    String? id,
    String? planId,
    DateTime? date,
    String? title,
    PrepStatus? status,
    DateTime? createdAt,
    DateTime? startedAt,
    DateTime? completedAt,
    List<PrepTask>? tasks,
  }) => PrepSession(
    id: id ?? this.id,
    planId: planId ?? this.planId,
    date: date ?? this.date,
    title: title ?? this.title,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    startedAt: startedAt ?? this.startedAt,
    completedAt: completedAt ?? this.completedAt,
    tasks: tasks ?? this.tasks,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'plan_id': planId,
    'date': dateKey(date),
    'title': title,
    'status': status.name,
    'created_at': createdAt.toIso8601String(),
    'started_at': startedAt?.toIso8601String(),
    'completed_at': completedAt?.toIso8601String(),
  };

  factory PrepSession.fromMap(
    Map<String, dynamic> m, {
    List<PrepTask> tasks = const [],
  }) => PrepSession(
    id: m['id'] as String,
    planId: m['plan_id'] as String,
    date: parseDateKey(m['date'] as String),
    title: m['title'] as String? ?? 'Prep session',
    status: PrepStatus.values.firstWhere(
      (e) => e.name == m['status'],
      orElse: () => PrepStatus.planned,
    ),
    createdAt: DateTime.parse(m['created_at'] as String),
    startedAt: m['started_at'] == null
        ? null
        : DateTime.tryParse(m['started_at'] as String),
    completedAt: m['completed_at'] == null
        ? null
        : DateTime.tryParse(m['completed_at'] as String),
    tasks: tasks,
  );
}

class PreparedLot {
  const PreparedLot({
    required this.id,
    required this.sessionId,
    required this.componentId,
    required this.name,
    required this.plannedQty,
    required this.actualQty,
    required this.unit,
    required this.preparedAt,
    required this.storage,
    this.userStorageNote = '',
    this.expiryEstimate,
    this.safetySourceId = 'src-usda-leftovers',
  });

  final String id;
  final String sessionId;
  final String componentId;
  final String name;
  final double plannedQty;
  final double actualQty;
  final QuantityUnit unit;
  final DateTime preparedAt;
  final String storage;
  final String userStorageNote;
  final DateTime? expiryEstimate;
  final String safetySourceId;

  Map<String, dynamic> toMap() => {
    'id': id,
    'session_id': sessionId,
    'component_id': componentId,
    'name': name,
    'planned_qty': plannedQty,
    'actual_qty': actualQty,
    'unit': unit.name,
    'prepared_at': preparedAt.toIso8601String(),
    'storage': storage,
    'user_storage_note': userStorageNote,
    'expiry_estimate': expiryEstimate?.toIso8601String(),
    'safety_source_id': safetySourceId,
  };

  factory PreparedLot.fromMap(Map<String, dynamic> m) => PreparedLot(
    id: m['id'] as String,
    sessionId: m['session_id'] as String,
    componentId: m['component_id'] as String,
    name: m['name'] as String,
    plannedQty: (m['planned_qty'] as num).toDouble(),
    actualQty: (m['actual_qty'] as num).toDouble(),
    unit: QuantityUnitX.parse(m['unit'] as String?),
    preparedAt: DateTime.parse(m['prepared_at'] as String),
    storage: m['storage'] as String? ?? 'fridge',
    userStorageNote: m['user_storage_note'] as String? ?? '',
    expiryEstimate: m['expiry_estimate'] == null
        ? null
        : DateTime.tryParse(m['expiry_estimate'] as String),
    safetySourceId: m['safety_source_id'] as String? ?? 'src-usda-leftovers',
  );
}

class Allocation {
  const Allocation({
    required this.id,
    required this.preparedLotId,
    required this.mealId,
    required this.componentId,
    required this.quantity,
    required this.createdAt,
    this.consumedAt,
  });

  final String id;
  final String preparedLotId;
  final String mealId;
  final String componentId;
  final double quantity;
  final DateTime createdAt;
  final DateTime? consumedAt;

  Allocation copyWith({DateTime? consumedAt}) => Allocation(
    id: id,
    preparedLotId: preparedLotId,
    mealId: mealId,
    componentId: componentId,
    quantity: quantity,
    createdAt: createdAt,
    consumedAt: consumedAt ?? this.consumedAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'prepared_lot_id': preparedLotId,
    'meal_id': mealId,
    'component_id': componentId,
    'quantity': quantity,
    'created_at': createdAt.toIso8601String(),
    'consumed_at': consumedAt?.toIso8601String(),
  };

  factory Allocation.fromMap(Map<String, dynamic> m) => Allocation(
    id: m['id'] as String,
    preparedLotId: m['prepared_lot_id'] as String,
    mealId: m['meal_id'] as String,
    componentId: m['component_id'] as String,
    quantity: (m['quantity'] as num).toDouble(),
    createdAt: DateTime.parse(m['created_at'] as String),
    consumedAt: m['consumed_at'] == null
        ? null
        : DateTime.tryParse(m['consumed_at'] as String),
  );
}

class InventoryLot {
  const InventoryLot({
    required this.id,
    required this.ingredientId,
    required this.name,
    required this.quantity,
    required this.remaining,
    required this.unit,
    required this.enteredAt,
    this.storage = 'pantry',
    this.note = '',
    this.expiresAt,
  });

  final String id;
  final String ingredientId;
  final String name;
  final double quantity;
  final double remaining;
  final QuantityUnit unit;
  final DateTime enteredAt;
  final String storage;
  final String note;
  final DateTime? expiresAt;

  InventoryLot copyWith({
    String? name,
    double? quantity,
    double? remaining,
    QuantityUnit? unit,
    DateTime? enteredAt,
    String? storage,
    String? note,
    DateTime? expiresAt,
    bool clearExpiry = false,
  }) => InventoryLot(
    id: id,
    ingredientId: ingredientId,
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    remaining: remaining ?? this.remaining,
    unit: unit ?? this.unit,
    enteredAt: enteredAt ?? this.enteredAt,
    storage: storage ?? this.storage,
    note: note ?? this.note,
    expiresAt: clearExpiry ? null : (expiresAt ?? this.expiresAt),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'ingredient_id': ingredientId,
    'name': name,
    'quantity': quantity,
    'remaining': remaining,
    'unit': unit.name,
    'entered_at': enteredAt.toIso8601String(),
    'storage': storage,
    'note': note,
    'expires_at': expiresAt?.toIso8601String(),
  };

  factory InventoryLot.fromMap(Map<String, dynamic> m) => InventoryLot(
    id: m['id'] as String,
    ingredientId: m['ingredient_id'] as String,
    name: m['name'] as String,
    quantity: (m['quantity'] as num).toDouble(),
    remaining: (m['remaining'] as num).toDouble(),
    unit: QuantityUnitX.parse(m['unit'] as String?),
    enteredAt: DateTime.parse(m['entered_at'] as String),
    storage: m['storage'] as String? ?? 'pantry',
    note: m['note'] as String? ?? '',
    expiresAt: m['expires_at'] == null
        ? null
        : DateTime.tryParse(m['expires_at'] as String),
  );
}

class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.planId,
    this.ingredientId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.category,
    required this.checked,
    required this.manual,
    this.note = '',
    required this.createdAt,
    required this.sortOrder,
  });

  final String id;
  final String planId;
  final String? ingredientId;
  final String name;
  final double quantity;
  final QuantityUnit unit;
  final String category;
  final bool checked;
  final bool manual;
  final String note;
  final DateTime createdAt;
  final int sortOrder;

  String get stableKey =>
      manual ? 'manual:$id' : 'gen:${ingredientId ?? name}:${unit.name}';

  ShoppingItem copyWith({
    String? name,
    double? quantity,
    QuantityUnit? unit,
    String? category,
    bool? checked,
    bool? manual,
    String? note,
    int? sortOrder,
  }) => ShoppingItem(
    id: id,
    planId: planId,
    ingredientId: ingredientId,
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    category: category ?? this.category,
    checked: checked ?? this.checked,
    manual: manual ?? this.manual,
    note: note ?? this.note,
    createdAt: createdAt,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'plan_id': planId,
    'ingredient_id': ingredientId,
    'name': name,
    'quantity': quantity,
    'unit': unit.name,
    'category': category,
    'checked': checked ? 1 : 0,
    'manual': manual ? 1 : 0,
    'note': note,
    'created_at': createdAt.toIso8601String(),
    'sort_order': sortOrder,
  };

  factory ShoppingItem.fromMap(Map<String, dynamic> m) => ShoppingItem(
    id: m['id'] as String,
    planId: m['plan_id'] as String,
    ingredientId: m['ingredient_id'] as String?,
    name: m['name'] as String,
    quantity: (m['quantity'] as num).toDouble(),
    unit: QuantityUnitX.parse(m['unit'] as String?),
    category: m['category'] as String? ?? 'other',
    checked: (m['checked'] as int? ?? 0) == 1,
    manual: (m['manual'] as int? ?? 0) == 1,
    note: m['note'] as String? ?? '',
    createdAt: DateTime.parse(m['created_at'] as String),
    sortOrder: m['sort_order'] as int? ?? 0,
  );
}

class CompletionEvent {
  const CompletionEvent({
    required this.id,
    required this.type,
    required this.entityId,
    required this.idempotencyKey,
    required this.payload,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String entityId;
  final String idempotencyKey;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'id': id,
    'type': type,
    'entity_id': entityId,
    'idempotency_key': idempotencyKey,
    'payload': jsonEncode(payload),
    'created_at': createdAt.toIso8601String(),
  };

  factory CompletionEvent.fromMap(Map<String, dynamic> m) => CompletionEvent(
    id: m['id'] as String,
    type: m['type'] as String,
    entityId: m['entity_id'] as String,
    idempotencyKey: m['idempotency_key'] as String,
    payload: Map<String, dynamic>.from(
      jsonDecode(m['payload'] as String) as Map,
    ),
    createdAt: DateTime.parse(m['created_at'] as String),
  );
}

class RecipeCollection {
  const RecipeCollection({
    required this.id,
    required this.name,
    this.recipeIds = const [],
  });

  final String id;
  final String name;
  final List<String> recipeIds;
}

class DiscoveryAction {
  const DiscoveryAction({
    required this.recipeId,
    required this.action,
    required this.weekStart,
    required this.createdAt,
  });

  final String recipeId;
  final String action; // skipped | planned | undone
  final DateTime weekStart;
  final DateTime createdAt;
}

class MealConflict {
  const MealConflict({
    required this.type,
    required this.message,
    this.mealId,
    this.taskId,
    this.severity = ConflictSeverity.warning,
  });

  final String type;
  final String message;
  final String? mealId;
  final String? taskId;
  final ConflictSeverity severity;
}

enum ConflictSeverity { info, warning, blocking }

class PrepProposal {
  const PrepProposal({
    required this.date,
    required this.title,
    required this.componentIds,
    required this.mealIds,
    required this.tasks,
    required this.totalMinutes,
    required this.mealCount,
  });

  final DateTime date;
  final String title;
  final List<String> componentIds;
  final List<String> mealIds;
  final List<PrepTask> tasks;
  final int totalMinutes;
  final int mealCount;

  bool get isEmpty => componentIds.isEmpty;
}

class ShoppingLine {
  const ShoppingLine({
    required this.ingredientId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.category,
    required this.checked,
    required this.manual,
    this.note = '',
    this.itemId,
    this.packageSuggestion,
    this.fromInventory = 0,
    this.unsupportedConversion = false,
    this.packagesToBuy,
    this.packageLeftoverQty = 0,
    this.estCost,
    this.aisleOrder,
  });

  final String? ingredientId;
  final String name;
  final double quantity;
  final QuantityUnit unit;
  final String category;
  final bool checked;
  final bool manual;
  final String note;
  final String? itemId;
  final String? packageSuggestion;
  final double fromInventory;
  final bool unsupportedConversion;

  /// Number of whole packages to buy. Null when the size is unknown.
  final int? packagesToBuy;

  /// Amount left over after buying whole packages, in [unit].
  final double packageLeftoverQty;

  /// Estimated cost of the packages in the user's local currency.
  final double? estCost;

  /// Position of [category] in the store, from store_aisles.
  final int? aisleOrder;

  ShoppingLine copyWith({
    String? name,
    double? quantity,
    QuantityUnit? unit,
    String? category,
    bool? checked,
    bool? manual,
    String? note,
    String? itemId,
    String? packageSuggestion,
    double? fromInventory,
    bool? unsupportedConversion,
    int? packagesToBuy,
    double? packageLeftoverQty,
    double? estCost,
    int? aisleOrder,
  }) => ShoppingLine(
    ingredientId: ingredientId,
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    category: category ?? this.category,
    checked: checked ?? this.checked,
    manual: manual ?? this.manual,
    note: note ?? this.note,
    itemId: itemId ?? this.itemId,
    packageSuggestion: packageSuggestion ?? this.packageSuggestion,
    fromInventory: fromInventory ?? this.fromInventory,
    unsupportedConversion:
        unsupportedConversion ?? this.unsupportedConversion,
    packagesToBuy: packagesToBuy ?? this.packagesToBuy,
    packageLeftoverQty: packageLeftoverQty ?? this.packageLeftoverQty,
    estCost: estCost ?? this.estCost,
    aisleOrder: aisleOrder ?? this.aisleOrder,
  );
}

class AiConfig {
  const AiConfig({
    this.enabled = false,
    this.provider = 'lmstudio',
    this.baseUrl = 'http://127.0.0.1:1234/v1',
    this.model = '',
    this.apiKey = '',
  });

  final bool enabled;
  final String provider;
  final String baseUrl;
  final String model;
  final String apiKey;

  AiConfig copyWith({
    bool? enabled,
    String? provider,
    String? baseUrl,
    String? model,
    String? apiKey,
  }) => AiConfig(
    enabled: enabled ?? this.enabled,
    provider: provider ?? this.provider,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    apiKey: apiKey ?? this.apiKey,
  );

  Map<String, dynamic> toMap() => {
    'enabled': enabled,
    'provider': provider,
    'base_url': baseUrl,
    'model': model,
    'api_key': apiKey,
  };

  factory AiConfig.fromMap(Map<String, dynamic> m) => AiConfig(
    enabled: m['enabled'] as bool? ?? false,
    provider: m['provider'] as String? ?? 'lmstudio',
    baseUrl: m['base_url'] as String? ?? 'http://127.0.0.1:1234/v1',
    model: m['model'] as String? ?? '',
    apiKey: m['api_key'] as String? ?? '',
  );
}

enum UnitSystem { metric, us }

extension UnitSystemX on UnitSystem {
  String get label => switch (this) {
    UnitSystem.metric => 'Metric (g, ml, °C)',
    UnitSystem.us => 'US customary (oz, cups, °F)',
  };

  static UnitSystem parse(String? value) =>
      value == 'us' ? UnitSystem.us : UnitSystem.metric;
}

class AppSettings {
  const AppSettings({
    this.themeMode = 'system',
    this.inventoryEnabled = false,
    this.defaultMealSlot = MealSlot.dinner,
    this.defaultServings = 2,
    this.reduceMotion = false,
    this.ai = const AiConfig(),
    this.onboarded = false,
    this.unitSystem = 'metric',
    this.excludedAllergens = const {},
    this.excludedDiets = const {},
    this.aiAutoSuggestEnabled = false,
  });

  final String themeMode;
  final bool inventoryEnabled;
  final MealSlot defaultMealSlot;
  final int defaultServings;
  final bool reduceMotion;
  final AiConfig ai;
  final bool onboarded;

  /// 'metric' or 'us'. Use [units] for the enum.
  final String unitSystem;

  /// Allergens that hide a recipe everywhere: discover, library and AI.
  final Set<String> excludedAllergens;

  /// Diets to hide, for example 'vegan' when the cook wants meat.
  final Set<String> excludedDiets;

  final bool aiAutoSuggestEnabled;

  UnitSystem get units => UnitSystemX.parse(unitSystem);

  AppSettings copyWith({
    String? themeMode,
    bool? inventoryEnabled,
    MealSlot? defaultMealSlot,
    int? defaultServings,
    bool? reduceMotion,
    AiConfig? ai,
    bool? onboarded,
    String? unitSystem,
    Set<String>? excludedAllergens,
    Set<String>? excludedDiets,
    bool? aiAutoSuggestEnabled,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    inventoryEnabled: inventoryEnabled ?? this.inventoryEnabled,
    defaultMealSlot: defaultMealSlot ?? this.defaultMealSlot,
    defaultServings: defaultServings ?? this.defaultServings,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    ai: ai ?? this.ai,
    onboarded: onboarded ?? this.onboarded,
    unitSystem: unitSystem ?? this.unitSystem,
    excludedAllergens: excludedAllergens ?? this.excludedAllergens,
    excludedDiets: excludedDiets ?? this.excludedDiets,
    aiAutoSuggestEnabled: aiAutoSuggestEnabled ?? this.aiAutoSuggestEnabled,
  );
}

// ---------------------------------------------------------------------------
// Date helpers. All plan dates are local calendar dates without a time part.
// ---------------------------------------------------------------------------

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// Monday is the first day of the week.
DateTime startOfWeek(DateTime d) {
  final day = dateOnly(d);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

int daysBetween(DateTime a, DateTime b) =>
    dateOnly(b).difference(dateOnly(a)).inDays;

List<String> _stringList(dynamic value) {
  if (value == null) return const [];
  if (value is List) return value.map((e) => e.toString()).toList();
  if (value is String) {
    if (value.isEmpty) return const [];
    try {
      final decoded = jsonDecode(value);
      if (decoded is List) return decoded.map((e) => e.toString()).toList();
    } catch (_) {}
    return [value];
  }
  return const [];
}

Map<String, double> _doubleMap(dynamic value) {
  if (value == null) return const {};
  dynamic decoded = value;
  if (value is String) {
    if (value.isEmpty) return const {};
    try {
      decoded = jsonDecode(value);
    } catch (_) {
      return const {};
    }
  }
  if (decoded is Map) {
    return decoded.map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
  }
  return const {};
}

List<String> stringListFromDb(dynamic value) => _stringList(value);
Map<String, double> doubleMapFromDb(dynamic value) => _doubleMap(value);

// ---------------------------------------------------------------------------
// Shared contracts for the catalog, search and AI work. These types are the
// single source of truth for screens, repository and engine code.
// ---------------------------------------------------------------------------

/// Sort order for library and discover results.
enum RecipeSort { relevance, stockMatch, quickest, rating, cheapest }

enum BackupImportMode { replace, merge }

/// Lightweight recipe projection for lists, cards and the discover deck.
/// Full steps and ingredient rows stay in SQLite until a detail screen asks.
class RecipeSummary {
  const RecipeSummary({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.cuisine = '',
    this.imageAsset = '',
    this.imageUrl,
    this.prepMinutes = 0,
    this.cookMinutes = 0,
    this.baseServings = 2,
    this.difficulty = 'easy',
    this.costTier = 'moderate',
    this.mealTypes = const [],
    this.tags = const [],
    this.dietTags = const [],
    this.allergenTags = const [],
    this.equipment = const [],
    this.componentIds = const [],
    this.rating,
    this.cookCount = 0,
    this.lastCookedAt,
    this.isUserCreated = false,
    this.isFavorite = false,
    this.stockMatchPct = 0,
    this.kcalPerServing,
    this.estCostPerServing,
  });

  final String id;
  final String title;
  final String subtitle;
  final String cuisine;
  final String imageAsset;
  final String? imageUrl;
  final int prepMinutes;
  final int cookMinutes;
  final int baseServings;
  final String difficulty;
  final String costTier;
  final List<String> mealTypes;
  final List<String> tags;
  final List<String> dietTags;
  final List<String> allergenTags;
  final List<String> equipment;
  final List<String> componentIds;
  final int? rating;
  final int cookCount;
  final DateTime? lastCookedAt;
  final bool isUserCreated;
  final bool isFavorite;

  /// 0 to 100. Share of the recipe's ingredients already in stock.
  final int stockMatchPct;
  final double? kcalPerServing;
  final double? estCostPerServing;

  int get totalMinutes => prepMinutes + cookMinutes;

  factory RecipeSummary.fromRow(
    Map<String, Object?> row, {
    List<String> componentIds = const [],
    bool isFavorite = false,
    int stockMatchPct = 0,
  }) => RecipeSummary(
    id: row['id'] as String,
    title: row['title'] as String? ?? '',
    subtitle: row['subtitle'] as String? ?? '',
    cuisine: row['cuisine'] as String? ?? '',
    imageAsset: row['image_asset'] as String? ?? '',
    imageUrl: row['image_url'] as String?,
    prepMinutes: (row['prep_minutes'] as num?)?.toInt() ?? 0,
    cookMinutes: (row['cook_minutes'] as num?)?.toInt() ?? 0,
    baseServings: (row['base_servings'] as num?)?.toInt() ?? 2,
    difficulty: row['difficulty'] as String? ?? 'easy',
    costTier: row['cost_tier'] as String? ?? 'moderate',
    mealTypes: stringListFromDb(row['meal_types']),
    tags: stringListFromDb(row['tags']),
    dietTags: stringListFromDb(row['diet_tags']),
    allergenTags: stringListFromDb(row['allergen_tags']),
    equipment: stringListFromDb(row['equipment']),
    componentIds: componentIds,
    rating: (row['rating'] as num?)?.toInt(),
    cookCount: (row['cook_count'] as num?)?.toInt() ?? 0,
    lastCookedAt: row['last_cooked_at'] == null
        ? null
        : DateTime.tryParse(row['last_cooked_at'] as String),
    isUserCreated: (row['is_user_created'] as num?)?.toInt() == 1,
    isFavorite: isFavorite,
    stockMatchPct: stockMatchPct,
  );
}

/// Nutrition and cost for one serving or a whole recipe.
class NutritionEstimate {
  const NutritionEstimate({
    this.kcal = 0,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.fiberG = 0,
    this.cost = 0,
    this.servings = 1,
    this.ingredientCount = 0,
    this.matchedIngredientCount = 0,
  });

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;

  /// Estimated total cost for [servings] servings.
  final double cost;
  final int servings;
  final int ingredientCount;
  final int matchedIngredientCount;

  /// True when at least one ingredient had no nutrition data, so the figure
  /// is a lower bound rather than a complete estimate.
  bool get isPartial => matchedIngredientCount < ingredientCount;

  double get kcalPerServing => servings <= 0 ? kcal : kcal / servings;
  double get proteinPerServing => servings <= 0 ? proteinG : proteinG / servings;
  double get carbsPerServing => servings <= 0 ? carbsG : carbsG / servings;
  double get fatPerServing => servings <= 0 ? fatG : fatG / servings;
  double get fiberPerServing => servings <= 0 ? fiberG : fiberG / servings;
  double get costPerServing => servings <= 0 ? cost : cost / servings;

  NutritionEstimate scaledTo(int newServings) => NutritionEstimate(
    kcal: kcal,
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
    fiberG: fiberG,
    cost: cost,
    servings: newServings,
    ingredientCount: ingredientCount,
    matchedIngredientCount: matchedIngredientCount,
  );

  NutritionEstimate operator +(NutritionEstimate other) => NutritionEstimate(
    kcal: kcal + other.kcal,
    proteinG: proteinG + other.proteinG,
    carbsG: carbsG + other.carbsG,
    fatG: fatG + other.fatG,
    fiberG: fiberG + other.fiberG,
    cost: cost + other.cost,
    servings: servings + other.servings,
    ingredientCount: ingredientCount + other.ingredientCount,
    matchedIngredientCount:
        matchedIngredientCount + other.matchedIngredientCount,
  );

  static const empty = NutritionEstimate();
}

/// One shopping category and where it sits in the user's store.
class StoreAisle {
  const StoreAisle({
    required this.category,
    required this.displayName,
    required this.sortOrder,
  });

  final String category;
  final String displayName;
  final int sortOrder;

  Map<String, Object?> toMap() => {
    'category': category,
    'display_name': displayName,
    'sort_order': sortOrder,
  };

  factory StoreAisle.fromMap(Map<String, Object?> m) => StoreAisle(
    category: m['category'] as String,
    displayName: m['display_name'] as String? ?? m['category'] as String,
    sortOrder: (m['sort_order'] as num?)?.toInt() ?? 50,
  );
}

/// A saved week that can be applied to another week.
class WeekTemplate {
  const WeekTemplate({
    required this.id,
    required this.name,
    this.description = '',
    required this.payload,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String description;

  /// Barrel JSON: list of days, each with meals and servings.
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'payload': jsonEncode(payload),
    'created_at': createdAt.toIso8601String(),
  };

  factory WeekTemplate.fromMap(Map<String, Object?> m) => WeekTemplate(
    id: m['id'] as String,
    name: m['name'] as String? ?? '',
    description: m['description'] as String? ?? '',
    payload: _jsonMap(m['payload']),
    createdAt: DateTime.tryParse(m['created_at'] as String? ?? '') ??
        DateTime.now(),
  );
}

/// A full search request. Empty sets mean "no filter".
class RecipeSearchQuery {
  const RecipeSearchQuery({
    this.text = '',
    this.cuisines = const {},
    this.dietTags = const {},
    this.excludedAllergens = const {},
    this.excludedDiets = const {},
    this.difficulties = const {},
    this.costTiers = const {},
    this.equipment = const {},
    this.mealType,
    this.maxTotalMinutes,
    this.favoritesOnly = false,
    this.userCreatedOnly = false,
    this.requireComponent = false,
    this.minStockMatchPct = 0,
    this.sortBy = RecipeSort.relevance,
  });

  final String text;
  final Set<String> cuisines;
  final Set<String> dietTags;
  final Set<String> excludedAllergens;
  final Set<String> excludedDiets;
  final Set<String> difficulties;
  final Set<String> costTiers;
  final Set<String> equipment;
  final MealSlot? mealType;
  final int? maxTotalMinutes;
  final bool favoritesOnly;
  final bool userCreatedOnly;
  final bool requireComponent;

  /// 0 to 100. Recipes below this stock match are left out.
  final int minStockMatchPct;
  final RecipeSort sortBy;

  bool get isEmpty =>
      text.trim().isEmpty &&
      cuisines.isEmpty &&
      dietTags.isEmpty &&
      excludedAllergens.isEmpty &&
      excludedDiets.isEmpty &&
      difficulties.isEmpty &&
      costTiers.isEmpty &&
      equipment.isEmpty &&
      mealType == null &&
      maxTotalMinutes == null &&
      !favoritesOnly &&
      !userCreatedOnly &&
      !requireComponent &&
      minStockMatchPct == 0;

  RecipeSearchQuery copyWith({
    String? text,
    Set<String>? cuisines,
    Set<String>? dietTags,
    Set<String>? excludedAllergens,
    Set<String>? excludedDiets,
    Set<String>? difficulties,
    Set<String>? costTiers,
    Set<String>? equipment,
    MealSlot? mealType,
    bool clearMealType = false,
    int? maxTotalMinutes,
    bool clearMaxTime = false,
    bool? favoritesOnly,
    bool? userCreatedOnly,
    bool? requireComponent,
    int? minStockMatchPct,
    RecipeSort? sortBy,
  }) => RecipeSearchQuery(
    text: text ?? this.text,
    cuisines: cuisines ?? this.cuisines,
    dietTags: dietTags ?? this.dietTags,
    excludedAllergens: excludedAllergens ?? this.excludedAllergens,
    excludedDiets: excludedDiets ?? this.excludedDiets,
    difficulties: difficulties ?? this.difficulties,
    costTiers: costTiers ?? this.costTiers,
    equipment: equipment ?? this.equipment,
    mealType: clearMealType ? null : (mealType ?? this.mealType),
    maxTotalMinutes: clearMaxTime ? null : (maxTotalMinutes ?? this.maxTotalMinutes),
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    userCreatedOnly: userCreatedOnly ?? this.userCreatedOnly,
    requireComponent: requireComponent ?? this.requireComponent,
    minStockMatchPct: minStockMatchPct ?? this.minStockMatchPct,
    sortBy: sortBy ?? this.sortBy,
  );
}

/// One page of search results plus the total hit count.
class RecipeSearchPage {
  const RecipeSearchPage({
    required this.items,
    required this.total,
    required this.offset,
    required this.limit,
  });

  final List<RecipeSummary> items;
  final int total;
  final int offset;
  final int limit;

  bool get hasMore => offset + items.length < total;

  static const empty = RecipeSearchPage(
    items: [],
    total: 0,
    offset: 0,
    limit: 30,
  );
}

Map<String, dynamic> _jsonMap(dynamic value) {
  if (value == null) return const {};
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), v));
  }
  if (value is String) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
  }
  return const {};
}

// ---------------------------------------------------------------------------
// Method contracts. Implementations live in the repository, engine and AI
// service; these signatures are fixed for all screens and tests.
//
// PlanRepository (lib/data/repository.dart)
//   Future<List<RecipeSummary>> summariesForIds(List<String> ids);
//   Future<Recipe?> loadRecipe(String id);
//   Future<int> countRecipes();
//   Future<List<WeekTemplate>> loadWeekTemplates();
//   Future<void> saveWeekTemplate(WeekTemplate template);
//   Future<void> deleteWeekTemplate(String id);
//   Future<Map<String, StoreAisle>> loadStoreAisles();
//   Future<void> saveStoreAisles(List<StoreAisle> aisles);
//   Future<void> rateRecipe(String recipeId, int? rating);
//   Future<void> logCook(String recipeId);
//   Future<Ingredient?> ingredientByBarcode(String barcode);
//   Future<void> bindBarcode(String ingredientId, String barcode);
//   Future<void> checkoutShoppingItemsToInventory(List<ShoppingItem> items);
//   Future<void> deductMealIngredientsFromInventory(String mealId);
//   Future<void> importBackupData(
//     Map<String, dynamic> tables, {BackupImportMode mode});
//
// SearchRepository (lib/data/search_repository.dart)
//   Future<RecipeSearchPage> searchRecipes(
//     RecipeSearchQuery query, {int limit = 30, int offset = 0});
//   Future<List<String>> suggestIngredientIds(String text, {int limit = 8});
//   Future<void> rebuildIndex();
//
// PlannerEngine (lib/core/engine.dart)
//   static NutritionEstimate estimateRecipeNutrition(
//     Recipe recipe, Map<String, Ingredient> ingredientById);
//   static double? estimateRecipeCost(
//     Recipe recipe, Map<String, Ingredient> ingredientById);
//   static NutritionEstimate estimatePlanNutrition(
//     List<ScheduledMeal> meals, Map<String, Recipe> recipeById,
//     Map<String, Ingredient> ingredientById);
//   static List<ShoppingLine> buildShoppingLines({... leftOverAware});
//   static List<RankedRecipe> rankRecipes({..., ratings, cookCounts,
//     lastCookedAt, now});
//
// AiService (lib/core/ai_service.dart)
//   Future<RecipeDraft> parseRecipeFromText(
//     AiConfig config, String rawText, List<Ingredient> canonical);
//   Future<RecipeDraft> fetchAndParseRecipeFromUrl(
//     AiConfig config, String url, List<Ingredient> canonical);
//   Future<List<Substitution>> suggestSubstitutions(
//     AiConfig config, Recipe recipe, RecipeIngredient missing,
//     List<InventoryLot> stock);
//   Future<List<FridgeRescueSuggestion>> suggestFridgeRescueMeals(
//     AiConfig config, List<InventoryLot> expiringLots,
//     List<RecipeSummary> topMatches);
//   Future<List<String>> generateWeekPlan(
//     AiConfig config, String request, List<RecipeSummary> candidates,
//     AppSettings settings);
// ---------------------------------------------------------------------------
