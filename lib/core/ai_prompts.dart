import '../data/models.dart';

/// Prompt builders for the optional local model.
///
/// Every prompt asks for strict JSON. The service validates the answer and
/// never trusts it, so a weak local model cannot corrupt the database.
const _jsonRules = '''
Return only one JSON object. No prose, no markdown, no code fences.
Use these exact keys. Missing values use "" or [] or 0.
Numbers are plain JSON numbers, never strings with units.
Do not invent ingredient names that the app would have to guess.
''';

String _ingredientVocabulary(List<Ingredient> canonical, {int max = 320}) {
  final names = <String>[];
  for (final ingredient in canonical) {
    if (names.length >= max) break;
    names.add(ingredient.name);
  }
  return names.join(', ');
}

/// Parse free recipe text into a draft recipe.
String recipeFromTextPrompt(
  String rawText,
  List<Ingredient> canonical, {
  int maxTextChars = 8000,
}) {
  final text = rawText.length > maxTextChars
      ? rawText.substring(0, maxTextChars)
      : rawText;
  return '''
You convert home recipe text into structured data for an offline meal planner.

$_jsonRules

Schema:
{
  "title": string,
  "subtitle": string,
  "description": string,
  "cuisine": string,
  "prep_minutes": integer,
  "cook_minutes": integer,
  "base_servings": integer,
  "difficulty": "easy" | "medium" | "hard",
  "cost_tier": "budget" | "moderate" | "splurge",
  "meal_types": ["breakfast" | "lunch" | "dinner" | "snack"],
  "tags": [string],
  "diet_tags": [string],
  "allergen_tags": [string],
  "equipment": [string],
  "steps": [string],
  "ingredients": [
    {"name": string, "quantity": number, "unit": string, "note": string, "optional": boolean}
  ]
}

Rules:
- units are one of: g, kg, ml, l, tsp, tbsp, cup, piece, clove, can, bunch, slice, pinch.
- one step per array item, in cooking order, short sentences.
- keep quantities as written in the source; do not round.
- if the source gives no time, estimate from the method.
- prefer these known ingredient names when they fit: ${_ingredientVocabulary(canonical)}.

Recipe text:
"""
$text
"""
''';
}

/// Parse an HTML page, when JSON-LD was missing, into a draft recipe.
String recipeFromHtmlPrompt(
  String html,
  List<Ingredient> canonical, {
  int maxTextChars = 12000,
}) {
  final text = html.length > maxTextChars
      ? html.substring(0, maxTextChars)
      : html;
  return '''
You extract a recipe from a web page for an offline meal planner.

$_jsonRules

Use the same schema as this example:
{"title":"","subtitle":"","description":"","cuisine":"","prep_minutes":0,
 "cook_minutes":0,"base_servings":2,"difficulty":"easy","cost_tier":"moderate",
 "meal_types":["dinner"],"tags":[],"diet_tags":[],"allergen_tags":[],
 "equipment":[],"steps":[],"ingredients":[{"name":"","quantity":1,"unit":"g","note":"","optional":false}]}

Rules:
- units are one of: g, kg, ml, l, tsp, tbsp, cup, piece, clove, can, bunch, slice, pinch.
- ignore navigation, adverts and comments.
- if no recipe is present, return {"error":"no recipe"}.
- prefer these known ingredient names when they fit: ${_ingredientVocabulary(canonical)}.

Page content:
"""
$text
"""
''';
}

/// Ask for practical ingredient swaps.
String substitutionsPrompt(
  Recipe recipe,
  RecipeIngredient missing,
  Ingredient? missingIngredient,
  List<InventoryLot> stock,
) {
  final name = missingIngredient?.name ?? missing.ingredientId;
  final stockList = stock.isEmpty
      ? 'none'
      : stock
            .map(
              (lot) =>
                  '${lot.name} (${formatQuantity(lot.remaining, lot.unit)})',
            )
            .join(', ');
  return '''
You suggest ingredient swaps for a home cook.

$_jsonRules

Return: {"substitutions":[{"swap_name":string,"swap_quantity":number,
"swap_unit":string,"note":string}]}

Rules:
- 2 or 3 swaps only.
- swap_unit is one of: g, kg, ml, l, tsp, tbsp, cup, piece, clove, can, bunch, slice, pinch.
- the quantity must replace ${formatQuantity(missing.quantity, missing.unit)} of $name.
- prefer items the cook already has: $stockList.
- the note says how the flavour or texture changes, in one short sentence.

Recipe: ${recipe.title} (${recipe.baseServings} servings)
Missing ingredient: $name, ${formatQuantity(missing.quantity, missing.unit)}
''';
}

/// Ask which recipes to cook to use up food.
String fridgeRescuePrompt(
  List<InventoryLot> expiringLots,
  List<RecipeSummary> matches,
) {
  final lots = expiringLots
      .map((lot) => '${lot.name} (${formatQuantity(lot.remaining, lot.unit)})')
      .join(', ');
  final candidates = matches
      .map((r) => '${r.id} :: ${r.title}')
      .join('\n');
  return '''
You help a home cook use food before it spoils.

$_jsonRules

Return: {"picks":[{"recipe_id":string,"reason":string}]}

Rules:
- 1 to 3 picks.
- recipe_id must be copied exactly from the candidate list. Never invent an id.
- reason is one short sentence that names the expiring items used.

Expiring soon: $lots

Candidates:
$candidates
''';
}

/// Ask the model to choose a week from real recipe ids.
String weekPlanPrompt(
  String request,
  List<RecipeSummary> candidates,
  AppSettings settings, {
  int nights = 5,
}) {
  final list = candidates
      .map(
        (r) =>
            '${r.id} :: ${r.title} :: ${r.cuisine} :: '
            '${r.prepMinutes + r.cookMinutes} min :: '
            '${r.dietTags.join('/')}',
      )
      .join('\n');
  return '''
You plan dinners for one week from a fixed recipe list.

$_jsonRules

Return: {"recipe_ids":[string]}

Rules:
- exactly $nights ids, copied exactly from the candidate list.
- never invent an id and never repeat an id.
- respect the request and the settings.
- if nothing fits, return {"recipe_ids":[]}.

Request: $request
Servings: ${settings.defaultServings}
Avoid diets: ${settings.excludedDiets.join(', ')}
Avoid allergens: ${settings.excludedAllergens.join(', ')}

Candidates:
$list
''';
}
