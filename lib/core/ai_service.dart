import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/models.dart';
import 'ai_prompts.dart';

/// Optional client for a local OpenAI-compatible server (LM Studio, Ollama).
/// The app never needs it. No key leaves the device.
///
/// Every method that needs the model checks the config first and throws a
/// clear [AiException] when the model is off. Nothing here fakes a result.
class AiService {
  const AiService();

  Future<List<String>> listModels(AiConfig config) async {
    final response = await http
        .get(
          _uri(config, 'models'),
          headers: {
            if (config.apiKey.isNotEmpty)
              'Authorization': 'Bearer ${config.apiKey}',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw AiException('Server returned ${response.statusCode}.');
    }
    final body = jsonDecode(response.body);
    final data = body is Map && body['data'] is List
        ? body['data'] as List
        : [];
    return [
      for (final entry in data)
        if (entry is Map && entry['id'] != null) entry['id'].toString(),
    ];
  }

  Future<String> ask(AiConfig config, String prompt) =>
      complete(config, prompt, temperature: 0.7, seconds: 60);

  /// One chat completion. Used by every structured feature.
  Future<String> complete(
    AiConfig config,
    String prompt, {
    double temperature = 0.2,
    int seconds = 45,
  }) async {
    if (!config.enabled) {
      throw const AiException(
        'Local AI is off. Turn it on in Settings to use this feature.',
      );
    }
    if (config.model.trim().isEmpty) {
      throw const AiException(
        'No model is selected. Pick a model in Settings first.',
      );
    }
    try {
      final response = await http
          .post(
            _uri(config, 'chat/completions'),
            headers: {
              'Content-Type': 'application/json',
              if (config.apiKey.isNotEmpty)
                'Authorization': 'Bearer ${config.apiKey}',
            },
            body: jsonEncode({
              'model': config.model,
              'temperature': temperature,
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'You are a practical home-cooking helper. You answer '
                      'with strict JSON when asked. You never invent data.',
                },
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(Duration(seconds: seconds));
      if (response.statusCode != 200) {
        throw AiException('Server returned ${response.statusCode}.');
      }
      final body = jsonDecode(response.body);
      final choices = body is Map ? body['choices'] : null;
      if (choices is List && choices.isNotEmpty) {
        final message = choices.first is Map ? choices.first['message'] : null;
        final content = message is Map ? message['content'] : null;
        if (content is String && content.trim().isNotEmpty) {
          return content.trim();
        }
      }
      throw const AiException('The local model sent no message.');
    } on AiException {
      rethrow;
    } on FormatException {
      throw const AiException('The local model sent a malformed response.');
    } catch (error) {
      throw AiException('Could not reach the local model: $error');
    }
  }

  // -------------------------------------------------------------------------
  // Recipe import
  // -------------------------------------------------------------------------

  /// Parse pasted recipe text with the local model.
  Future<RecipeDraft> parseRecipeFromText(
    AiConfig config,
    String rawText,
    List<Ingredient> canonical,
  ) async {
    if (rawText.trim().isEmpty) {
      throw const AiException('The text is empty.');
    }
    final index = _IngredientIndex(canonical);
    final answer = await complete(
      config,
      recipeFromTextPrompt(rawText, canonical),
    );
    final map = _decodeObject(answer);
    return _draftFromMap(
      map,
      index,
      usedModel: true,
      sourceUrl: null,
    );
  }

  /// Import a recipe from a web page. JSON-LD is read on the device first and
  /// needs no model. The model is only a fallback for messy pages.
  Future<RecipeDraft> fetchAndParseRecipeFromUrl(
    AiConfig config,
    String url,
    List<Ingredient> canonical,
  ) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      throw const AiException('Enter a full http or https link.');
    }
    final index = _IngredientIndex(canonical);
    late final String html;
    try {
      final response = await http
          .get(
            uri,
            headers: const {
              'User-Agent': 'DinnerDeck/1.1 (local recipe import)',
              'Accept': 'text/html,application/xhtml+xml',
            },
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw AiException('The page returned ${response.statusCode}.');
      }
      html = response.body;
    } on AiException {
      rethrow;
    } catch (error) {
      throw AiException('Could not download that page: $error');
    }

    final jsonLd = _extractJsonLdRecipe(html);
    if (jsonLd != null) {
      final draft = _draftFromJsonLd(jsonLd, index, url: url.trim());
      if (draft != null) return draft;
    }

    final answer = await complete(config, recipeFromHtmlPrompt(html, canonical));
    final map = _decodeObject(answer);
    if (map['error'] != null) {
      throw const AiException(
        'No recipe was found on that page. Try pasting the text instead.',
      );
    }
    return _draftFromMap(map, index, usedModel: true, sourceUrl: url.trim());
  }

  // -------------------------------------------------------------------------
  // Cooking help
  // -------------------------------------------------------------------------

  /// Two or three swaps for one missing ingredient.
  Future<List<Substitution>> suggestSubstitutions(
    AiConfig config,
    Recipe recipe,
    RecipeIngredient missing,
    List<InventoryLot> stock,
  ) async {
    final missingName = missing.ingredientId
        .replaceAll('-', ' ')
        .replaceAll('_', ' ');
    final answer = await complete(
      config,
      substitutionsPrompt(recipe, missing, null, stock),
    );
    final list = _decodeObject(answer)['substitutions'];
    if (list is! List || list.isEmpty) {
      throw const AiException('The local model sent no swaps.');
    }
    final out = <Substitution>[];
    for (final entry in list.take(3)) {
      if (entry is! Map) continue;
      final name = entry['swap_name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      out.add(
        Substitution(
          ingredientName: missingName,
          swapName: name,
          swapQuantity: _toDouble(entry['swap_quantity'], fallback: 1),
          swapUnit: _unitFromText(entry['swap_unit']?.toString()),
          note: entry['note']?.toString().trim() ?? '',
        ),
      );
    }
    if (out.isEmpty) {
      throw const AiException('The local model sent no usable swaps.');
    }
    return out;
  }

  /// Recipe picks that use up food which is about to spoil. Only real ids from
  /// [topMatches] are returned.
  Future<List<FridgeRescueSuggestion>> suggestFridgeRescueMeals(
    AiConfig config,
    List<InventoryLot> expiringLots,
    List<RecipeSummary> topMatches,
  ) async {
    if (topMatches.isEmpty) {
      throw const AiException('No candidate recipes to choose from.');
    }
    final byId = {for (final r in topMatches) r.id: r};
    final answer = await complete(
      config,
      fridgeRescuePrompt(expiringLots, topMatches),
    );
    final raw = _decodeObject(answer)['picks'];
    final list = raw is List
        ? raw
        : raw is Map && raw['picks'] is List
        ? raw['picks'] as List
        : const [];
    final out = <FridgeRescueSuggestion>[];
    for (final entry in list) {
      if (entry is! Map) continue;
      final id = entry['recipe_id']?.toString();
      final match = id == null ? null : byId[id];
      if (match == null) continue;
      out.add(
        FridgeRescueSuggestion(
          recipeId: match.id,
          title: match.title,
          reason: entry['reason']?.toString().trim() ?? '',
        ),
      );
    }
    if (out.isEmpty) {
      throw const AiException(
        'The local model picked no recipe from your library.',
      );
    }
    return out;
  }

  /// Dinners for a week, chosen only from [candidates].
  Future<List<String>> generateWeekPlan(
    AiConfig config,
    String request,
    List<RecipeSummary> candidates,
    AppSettings settings,
  ) async {
    if (candidates.isEmpty) {
      throw const AiException('The library has no recipes to choose from.');
    }
    final answer = await complete(
      config,
      weekPlanPrompt(request, candidates, settings),
    );
    final valid = {for (final r in candidates) r.id};
    final decoded = _decodeListOrObject(answer);
    final raw = decoded is List ? decoded : decoded['recipe_ids'];
    final ids = <String>[];
    if (raw is List) {
      for (final entry in raw) {
        final id = entry?.toString().trim();
        if (id == null || id.isEmpty) continue;
        if (!valid.contains(id)) continue;
        if (ids.contains(id)) continue;
        ids.add(id);
      }
    }
    if (ids.isEmpty) {
      throw const AiException(
        'The local model chose no recipe from your library. Try again or '
        'plan the week by hand.',
      );
    }
    return ids;
  }

  // -------------------------------------------------------------------------
  // JSON helpers
  // -------------------------------------------------------------------------

  String _base(AiConfig config) {
    var base = config.baseUrl.trim();
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    if (!base.endsWith('/v1') && !base.contains('/v1/')) base = '$base/v1';
    return base;
  }

  Uri _uri(AiConfig config, String path) => Uri.parse('${_base(config)}/$path');
}

/// Thrown for any user-facing AI problem. The message is safe to show.
class AiException implements Exception {
  const AiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// A recipe the importer read, ready for review before saving.
class RecipeDraft {
  const RecipeDraft({
    required this.title,
    this.subtitle = '',
    this.description = '',
    this.cuisine = '',
    this.prepMinutes = 0,
    this.cookMinutes = 0,
    this.baseServings = 2,
    this.difficulty = 'easy',
    this.costTier = 'moderate',
    this.mealTypes = const ['dinner'],
    this.tags = const [],
    this.dietTags = const [],
    this.allergenTags = const [],
    this.equipment = const [],
    this.steps = const [],
    this.ingredients = const [],
    this.sourceUrl,
    this.notes = '',
    this.unmappedIngredients = const [],
    this.usedModel = false,
  });

  final String title;
  final String subtitle;
  final String description;
  final String cuisine;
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
  final List<String> steps;
  final List<RecipeIngredient> ingredients;
  final String? sourceUrl;
  final String notes;

  /// Names that did not match a canonical ingredient. They are shown to the
  /// cook instead of being saved with a guessed id.
  final List<String> unmappedIngredients;

  /// True when the local model produced this draft. False means the on-device
  /// JSON-LD reader did all the work.
  final bool usedModel;

  bool get isUsable => title.trim().isNotEmpty && steps.isNotEmpty;
}

/// One suggested ingredient swap.
class Substitution {
  const Substitution({
    required this.ingredientName,
    required this.swapName,
    required this.swapQuantity,
    required this.swapUnit,
    this.note = '',
  });

  final String ingredientName;
  final String swapName;
  final double swapQuantity;
  final QuantityUnit swapUnit;
  final String note;
}

/// A recipe that uses food which is about to spoil.
class FridgeRescueSuggestion {
  const FridgeRescueSuggestion({
    required this.recipeId,
    required this.title,
    this.reason = '',
  });

  final String recipeId;
  final String title;
  final String reason;
}

// ---------------------------------------------------------------------------
// Pure helpers. These are public so tests can check them without a server.
// ---------------------------------------------------------------------------

/// Remove reasoning blocks, code fences and trailing commas from a model
/// answer, then return the JSON text.
String sanitizeAiJson(String raw) {
  var text = raw.replaceAll(RegExp(r'<think[\s\S]*?</think>'), '');
  text = text.replaceAll(RegExp(r'<think[\s\S]*$'), '');
  text = text.replaceAll(RegExp(r'```[a-zA-Z]*'), '');
  text = text.replaceAll('```', '');
  final start = text.indexOf(RegExp(r'[\[{]'));
  if (start < 0) return text.trim();
  final lastObj = text.lastIndexOf('}');
  final lastList = text.lastIndexOf(']');
  final end = lastObj > lastList ? lastObj : lastList;
  if (end <= start) return text.trim();
  var slice = text.substring(start, end + 1);
  slice = slice.replaceAllMapped(
    RegExp(r',\s*([}\]])'),
    (match) => match.group(1) ?? '',
  );
  return slice.trim();
}

Map<String, dynamic> _decodeObject(String raw) {
  final text = sanitizeAiJson(raw);
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw const FormatException('Expected an object.');
  } on FormatException {
    throw const AiException('The local model sent JSON in an odd shape.');
  }
}

dynamic _decodeListOrObject(String raw) {
  final text = sanitizeAiJson(raw);
  try {
    final decoded = jsonDecode(text);
    if (decoded is List) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  } on FormatException {
    throw const AiException('The local model sent JSON in an odd shape.');
  }
  throw const AiException('The local model sent JSON in an odd shape.');
}

// ---------------------------------------------------------------------------
// Ingredient matching and unit parsing
// ---------------------------------------------------------------------------

class _IngredientIndex {
  _IngredientIndex(List<Ingredient> ingredients)
    : byIdCache = {for (final i in ingredients) i.id: i} {
    for (final ingredient in ingredients) {
      _add(ingredient.name, ingredient);
      for (final alias in ingredient.aliases) {
        _add(alias, ingredient);
      }
    }
  }

  final Map<String, Ingredient> byIdCache;
  final Map<String, Ingredient> _exact = {};

  void _add(String text, Ingredient ingredient) {
    final key = _normalize(text);
    if (key.isEmpty) return;
    _exact.putIfAbsent(key, () => ingredient);
    _exact.putIfAbsent(_singular(key), () => ingredient);
  }

  Ingredient? match(String name) {
    final key = _normalize(name);
    if (key.isEmpty) return null;
    final exact = _exact[key];
    if (exact != null) return exact;
    final singular = _exact[_singular(key)];
    if (singular != null) return singular;
    // Last resort: a clear whole-word overlap on the longest key.
    Ingredient? best;
    var bestLength = 0;
    for (final entry in _exact.entries) {
      final candidate = entry.key;
      if (candidate.length < 4 || candidate.length <= bestLength) continue;
      if (key.contains(candidate) || candidate.contains(key)) {
        best = entry.value;
        bestLength = candidate.length;
      }
    }
    return best;
  }

  static String _normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _singular(String text) {
    if (text.endsWith('ies') && text.length > 4) {
      return '${text.substring(0, text.length - 3)}y';
    }
    if (text.endsWith('es') && text.length > 4) {
      return text.substring(0, text.length - 2);
    }
    if (text.endsWith('s') && text.length > 3) {
      return text.substring(0, text.length - 1);
    }
    return text;
  }
}

const Map<String, QuantityUnit> _unitWords = {
  'g': QuantityUnit.gram,
  'gram': QuantityUnit.gram,
  'grams': QuantityUnit.gram,
  'gr': QuantityUnit.gram,
  'kg': QuantityUnit.kilogram,
  'kilo': QuantityUnit.kilogram,
  'kilogram': QuantityUnit.kilogram,
  'kilograms': QuantityUnit.kilogram,
  'ml': QuantityUnit.milliliter,
  'milliliter': QuantityUnit.milliliter,
  'milliliters': QuantityUnit.milliliter,
  'millilitre': QuantityUnit.milliliter,
  'l': QuantityUnit.liter,
  'liter': QuantityUnit.liter,
  'litre': QuantityUnit.liter,
  'liters': QuantityUnit.liter,
  'tsps': QuantityUnit.teaspoon,
  'tsp': QuantityUnit.teaspoon,
  'teaspoon': QuantityUnit.teaspoon,
  'teaspoons': QuantityUnit.teaspoon,
  'tbsp': QuantityUnit.tablespoon,
  'tbsps': QuantityUnit.tablespoon,
  'tablespoon': QuantityUnit.tablespoon,
  'tablespoons': QuantityUnit.tablespoon,
  'cup': QuantityUnit.cup,
  'cups': QuantityUnit.cup,
  'piece': QuantityUnit.piece,
  'pieces': QuantityUnit.piece,
  'pc': QuantityUnit.piece,
  'clove': QuantityUnit.clove,
  'cloves': QuantityUnit.clove,
  'can': QuantityUnit.can,
  'cans': QuantityUnit.can,
  'tin': QuantityUnit.can,
  'tins': QuantityUnit.can,
  'bunch': QuantityUnit.bunch,
  'bunches': QuantityUnit.bunch,
  'slice': QuantityUnit.slice,
  'slices': QuantityUnit.slice,
  'pinch': QuantityUnit.pinch,
  'pinches': QuantityUnit.pinch,
};

/// When the source gives no unit, small numbers are counts and large numbers
/// are the ingredient's own unit (usually grams).
QuantityUnit _defaultUnit(Ingredient ingredient, double quantity) {
  if (quantity > 0 && quantity < 50) {
    if (ingredient.unitEquivalents.containsKey('piece')) {
      return QuantityUnit.piece;
    }
    return QuantityUnit.piece;
  }
  return ingredient.canonicalUnit;
}

QuantityUnit _unitFromText(String? raw) {
  if (raw == null) return QuantityUnit.gram;
  final key = raw
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[^a-z]'), '');
  return _unitWords[key] ?? QuantityUnit.gram;
}

const Map<String, double> _unicodeFractions = {
  '½': 0.5,
  '⅓': 1 / 3,
  '⅔': 2 / 3,
  '¼': 0.25,
  '¾': 0.75,
  '⅛': 0.125,
  '⅜': 0.375,
  '⅝': 0.625,
  '⅞': 0.875,
};

int _boundedInt(
  dynamic value,
  int min,
  int max, {
  int fallback = 0,
}) {
  final number = _toDouble(value, fallback: fallback.toDouble()).round();
  if (number < min) return min;
  if (number > max) return max;
  return number;
}

double _toDouble(dynamic value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = _parseNumber(value);
    return parsed ?? fallback;
  }
  return fallback;
}

double? _parseNumber(String input) {
  var text = input.trim().toLowerCase();
  if (text.isEmpty) return null;
  for (final entry in _unicodeFractions.entries) {
    text = text.replaceAll(entry.key, ' ${entry.value} ');
  }
  text = text.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9./ ]'), ' ');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return null;
  final parts = text.split(' ');
  var total = 0.0;
  var found = false;
  for (final part in parts) {
    if (part.isEmpty) continue;
    if (part.contains('/')) {
      final bits = part.split('/');
      final a = double.tryParse(bits[0]);
      final b = bits.length > 1 ? double.tryParse(bits[1]) : null;
      if (a == null || b == null || b == 0) continue;
      total += a / b;
      found = true;
    } else {
      final value = double.tryParse(part);
      if (value == null) continue;
      total += value;
      found = true;
    }
  }
  return found ? total : null;
}

/// Read an ingredient line such as "1 1/2 cups flour" or "2 tbsp olive oil".
({String name, double quantity, QuantityUnit? unit}) parseIngredientLine(
  String line,
) {
  final text = line.trim();
  if (text.isEmpty) return (name: '', quantity: 0, unit: null);
  final numberMatch = RegExp(
    r'^([0-9]+(?:[.,][0-9]+)?(?:\s+[0-9]+\s*/\s*[0-9]+)?|[0-9]+\s*/\s*[0-9]+|[½⅓⅔¼¾⅛⅜⅝⅞])',
  ).firstMatch(text);
  if (numberMatch == null) {
    return (name: text, quantity: 0, unit: null);
  }
  final quantity = _parseNumber(numberMatch.group(1) ?? '') ?? 0;
  var rest = text.substring(numberMatch.end).trim();
  QuantityUnit? unit;
  final words = rest.split(RegExp(r'\s+'));
  if (words.isNotEmpty) {
    final key = words.first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z]'), '');
    final found = _unitWords[key];
    if (found != null) {
      unit = found;
      rest = rest.substring(words.first.length).trim();
    }
  }
  rest = rest.replaceFirst(RegExp(r'^of\s+', caseSensitive: false), '');
  return (name: rest, quantity: quantity, unit: unit);
}

// ---------------------------------------------------------------------------
// JSON-LD (schema.org/Recipe) reading, with no model call
// ---------------------------------------------------------------------------

Map<String, dynamic>? _extractJsonLdRecipe(String html) {
  final scripts = RegExp(
    r'''<script[^>]*type\s*=\s*["']application/ld\+json["'][^>]*>([\s\S]*?)</script>''',
    caseSensitive: false,
  ).allMatches(html);
  for (final script in scripts) {
    final raw = script.group(1);
    if (raw == null) continue;
    dynamic decoded;
    try {
      decoded = jsonDecode(raw.trim());
    } catch (_) {
      continue;
    }
    final found = _findRecipeNode(decoded);
    if (found != null) return found;
  }
  return null;
}

Map<String, dynamic>? _findRecipeNode(dynamic node, {int depth = 0}) {
  if (depth > 6 || node == null) return null;
  if (node is List) {
    for (final item in node) {
      final found = _findRecipeNode(item, depth: depth + 1);
      if (found != null) return found;
    }
    return null;
  }
  if (node is! Map) return null;
  final type = node['@type'];
  final types = <String>[
    if (type is List) ...type.map((e) => e.toString()),
    if (type is String) type,
  ];
  if (types.contains('Recipe')) {
    return Map<String, dynamic>.from(node);
  }
  for (final value in node.values) {
    if (value is Map || value is List) {
      final found = _findRecipeNode(value, depth: depth + 1);
      if (found != null) return found;
    }
  }
  return null;
}

int _isoDurationMinutes(dynamic value) {
  if (value is! String) return 0;
  final match = RegExp(
    r'^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?)?',
    caseSensitive: false,
  ).firstMatch(value.trim());
  if (match == null) return 0;
  final days = int.tryParse(match.group(1) ?? '') ?? 0;
  final hours = int.tryParse(match.group(2) ?? '') ?? 0;
  final minutes = int.tryParse(match.group(3) ?? '') ?? 0;
  return days * 1440 + hours * 60 + minutes;
}

List<String> _asStringList(dynamic value) {
  if (value == null) return const [];
  if (value is String) {
    return value
        .split(RegExp(r'[,;]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  if (value is List) {
    return [
      for (final entry in value)
        if (entry is String && entry.trim().isNotEmpty) entry.trim(),
    ];
  }
  if (value is Map) {
    final name = value['name'];
    if (name is String && name.trim().isNotEmpty) return [name.trim()];
  }
  return const [];
}

String _firstString(dynamic value) {
  if (value is String) return value.trim();
  if (value is List) {
    for (final entry in value) {
      if (entry is String && entry.trim().isNotEmpty) return entry.trim();
    }
  }
  return '';
}

List<String> _instructionSteps(dynamic value) {
  if (value == null) return const [];
  if (value is String) {
    final lines = value
        .split(RegExp(r'[\r\n]+|(?<=\.)\s+(?=[A-Z])'))
        .map((e) => e.replaceFirst(RegExp(r'^\d+[.)]\s*'), '').trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return lines;
  }
  if (value is List) {
    final out = <String>[];
    for (final entry in value) {
      if (entry is String) {
        if (entry.trim().isNotEmpty) out.add(entry.trim());
      } else if (entry is Map) {
        final text = entry['text'];
        if (text is String && text.trim().isNotEmpty) {
          out.add(text.trim());
        } else {
          out.addAll(_instructionSteps(entry['itemListElement']));
        }
      }
    }
    return out;
  }
  if (value is Map) {
    return _instructionSteps(value['itemListElement']);
  }
  return const [];
}

int _servingsFromYield(dynamic value) {
  if (value is num) return value.toInt();
  final text = _firstString(value);
  if (text.isEmpty) return 2;
  final match = RegExp(r'\d+').firstMatch(text);
  final parsed = match == null ? null : int.tryParse(match.group(0)!);
  return parsed == null || parsed < 1 ? 2 : parsed;
}

RecipeDraft? _draftFromJsonLd(
  Map<String, dynamic> node,
  _IngredientIndex index, {
  required String url,
}) {
  final title = _firstString(node['name']);
  if (title.isEmpty) return null;
  final rawIngredients = _asStringList(node['recipeIngredient']);
  final steps = _instructionSteps(node['recipeInstructions']);
  if (rawIngredients.isEmpty || steps.isEmpty) return null;

  final ingredients = <RecipeIngredient>[];
  final unmapped = <String>[];
  for (final line in rawIngredients) {
    final parsed = parseIngredientLine(line);
    final match = index.match(parsed.name);
    if (match == null) {
      if (parsed.name.isNotEmpty) unmapped.add(parsed.name);
      continue;
    }
    final quantity = parsed.quantity > 0 ? parsed.quantity : 1.0;
    ingredients.add(
      RecipeIngredient(
        ingredientId: match.id,
        quantity: quantity,
        unit: parsed.unit ?? _defaultUnit(match, quantity),
      ),
    );
  }
  if (ingredients.isEmpty) return null;

  final keywords = _asStringList(node['keywords']);
  final categories = _asStringList(node['recipeCategory']);
  final combined = '${keywords.join(' ')} ${categories.join(' ')}'.toLowerCase();
  final dietTags = <String>[
    if (combined.contains('vegan')) 'vegan',
    if (combined.contains('vegetarian')) 'vegetarian',
    if (combined.contains('gluten free') || combined.contains('gluten-free'))
      'gluten-free',
    if (combined.contains('low carb')) 'low-carb',
    if (combined.contains('high protein')) 'high-protein',
  ];
  final cuisine = _firstString(node['recipeCuisine']);

  return RecipeDraft(
    title: title,
    subtitle: cuisine.isEmpty ? '' : '$cuisine recipe',
    description: _firstString(node['description']),
    cuisine: cuisine,
    prepMinutes: _isoDurationMinutes(node['prepTime']),
    cookMinutes: _isoDurationMinutes(node['cookTime'] ?? node['totalTime']),
    baseServings: _servingsFromYield(node['recipeYield']),
    mealTypes: _mealTypesFrom(categories),
    tags: keywords.take(8).toList(),
    dietTags: dietTags,
    allergenTags: const [],
    equipment: const [],
    steps: steps,
    ingredients: ingredients,
    sourceUrl: url,
    unmappedIngredients: unmapped,
    usedModel: false,
  );
}

RecipeDraft _draftFromMap(
  Map<String, dynamic> map,
  _IngredientIndex index, {
  required bool usedModel,
  required String? sourceUrl,
}) {
  final title = (map['title'] ?? map['name'] ?? '').toString().trim();
  if (title.isEmpty) {
    throw const AiException('The local model did not find a recipe title.');
  }
  final steps = _asStringList(map['steps'] ?? map['instructions']);
  final rawIngredients = map['ingredients'];
  final ingredients = <RecipeIngredient>[];
  final unmapped = <String>[];
  if (rawIngredients is List) {
    for (final entry in rawIngredients) {
      if (entry is String) {
        final parsed = parseIngredientLine(entry);
        final match = index.match(parsed.name);
        if (match == null) {
          if (parsed.name.isNotEmpty) unmapped.add(parsed.name);
          continue;
        }
        final quantity = parsed.quantity > 0 ? parsed.quantity : 1.0;
        ingredients.add(
          RecipeIngredient(
            ingredientId: match.id,
            quantity: quantity,
            unit: parsed.unit ?? _defaultUnit(match, quantity),
            note: '',
          ),
        );
      } else if (entry is Map) {
        final name = (entry['name'] ?? entry['ingredient'] ?? '')
            .toString()
            .trim();
        final match = index.match(name);
        if (match == null) {
          if (name.isNotEmpty) unmapped.add(name);
          continue;
        }
        final unitText = entry['unit']?.toString();
        ingredients.add(
          RecipeIngredient(
            ingredientId: match.id,
            quantity: _toDouble(entry['quantity'], fallback: 1) <= 0
                ? 1
                : _toDouble(entry['quantity']),
            unit: unitText == null
                ? _defaultUnit(
                    match,
                    _toDouble(entry['quantity'], fallback: 1),
                  )
                : _unitFromText(unitText),
            note: entry['note']?.toString() ?? '',
            optional: entry['optional'] == true,
          ),
        );
      }
    }
  }
  if (steps.isEmpty) {
    throw const AiException('The local model did not find cooking steps.');
  }
  final mealTypes = _asStringList(map['meal_types']);
  final dietTags = _asStringList(map['diet_tags']);
  return RecipeDraft(
    title: title,
    subtitle: (map['subtitle'] ?? '').toString(),
    description: (map['description'] ?? '').toString(),
    cuisine: (map['cuisine'] ?? '').toString(),
    prepMinutes: _boundedInt(map['prep_minutes'], 0, 1440),
    cookMinutes: _boundedInt(map['cook_minutes'], 0, 1440),
    baseServings: _boundedInt(map['base_servings'], 1, 24, fallback: 2),
    difficulty: _difficulty(map['difficulty']),
    costTier: _costTier(map['cost_tier']),
    mealTypes: mealTypes.isEmpty ? const ['dinner'] : mealTypes,
    tags: _asStringList(map['tags']),
    dietTags: dietTags,
    allergenTags: _asStringList(map['allergen_tags']),
    equipment: _asStringList(map['equipment']),
    steps: steps,
    ingredients: ingredients,
    sourceUrl: sourceUrl,
    notes: (map['notes'] ?? '').toString(),
    unmappedIngredients: unmapped,
    usedModel: usedModel,
  );
}

String _difficulty(dynamic value) {
  final text = value?.toString().toLowerCase() ?? '';
  if (text.contains('hard')) return 'hard';
  if (text.contains('medium') || text.contains('moderate')) return 'medium';
  return 'easy';
}

String _costTier(dynamic value) {
  final text = value?.toString().toLowerCase() ?? '';
  if (text.contains('budget') || text.contains('cheap')) return 'budget';
  if (text.contains('splurge') || text.contains('expensive')) return 'splurge';
  return 'moderate';
}

List<String> _mealTypesFrom(List<String> categories) {
  final out = <String>[];
  for (final category in categories) {
    final text = category.toLowerCase();
    for (final slot in ['breakfast', 'lunch', 'dinner', 'snack']) {
      if (text.contains(slot) && !out.contains(slot)) out.add(slot);
    }
  }
  return out.isEmpty ? const ['dinner'] : out;
}
