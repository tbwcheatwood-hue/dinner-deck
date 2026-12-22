import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ai_service.dart';
import '../../core/theme.dart';
import '../../core/ids.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';

class _IngredientRow {
  _IngredientRow({this.ingredientId, this.quantity = '1', this.unit});
  String? ingredientId;
  String quantity;
  QuantityUnit? unit;
}

class RecipeEditorScreen extends StatefulWidget {
  const RecipeEditorScreen({super.key, this.recipeId});

  final String? recipeId;

  @override
  State<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class _RecipeEditorScreenState extends State<RecipeEditorScreen> {
  final _title = TextEditingController();
  final _subtitle = TextEditingController();
  final _description = TextEditingController();
  final _cuisine = TextEditingController(text: 'Modern European');
  final _prep = TextEditingController(text: '10');
  final _cook = TextEditingController(text: '20');
  final _servings = TextEditingController(text: '2');
  final _steps = TextEditingController();
  final _rows = <_IngredientRow>[];
  String _difficulty = 'easy';
  String _cost = 'budget';
  String _imagePath = 'assets/images/roasted-veg-salad.jpg';
  bool _loaded = false;
  bool _saving = false;
  bool _importing = false;
  String? _importNote;
  List<String> _unmapped = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _subtitle,
      _description,
      _cuisine,
      _prep,
      _cook,
      _servings,
      _steps,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load() {
    if (_loaded) return;
    _loaded = true;
    final controller = AppScope.read(context);
    final recipe = widget.recipeId == null
        ? null
        : controller.recipeById[widget.recipeId];
    if (recipe == null) {
      _rows.add(_IngredientRow());
      return;
    }
    _title.text = recipe.title;
    _subtitle.text = recipe.subtitle;
    _description.text = recipe.description;
    _cuisine.text = recipe.cuisine;
    _prep.text = '${recipe.prepMinutes}';
    _cook.text = '${recipe.cookMinutes}';
    _servings.text = '${recipe.baseServings}';
    _steps.text = recipe.steps.join('\n');
    _difficulty = recipe.difficulty;
    _cost = recipe.costTier;
    _imagePath = recipe.imageAsset;
    for (final item in recipe.ingredients) {
      _rows.add(
        _IngredientRow(
          ingredientId: item.ingredientId,
          quantity: formatNumber(item.quantity),
          unit: item.unit,
        ),
      );
    }
    if (_rows.isEmpty) _rows.add(_IngredientRow());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final existing = widget.recipeId == null
        ? null
        : controller.recipeById[widget.recipeId];
    _load();

    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'New recipe' : 'Edit recipe'),
        actions: [
          if (existing != null && existing.isUserCreated)
            IconButton(
              tooltip: 'Delete recipe',
              onPressed: () async {
                final message = await controller.deleteRecipe(existing.id);
                if (!context.mounted) return;
                if (message == null) {
                  Navigator.pop(context);
                } else {
                  showToast(context, message);
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          TextButton(
            onPressed: _saving ? null : () => _save(context, existing),
            child: const Text('Save'),
          ),
        ],
      ),
      body: PageBody(
        scrollable: true,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    child: RecipeImage(path: _imagePath, cacheWidth: 300),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickImage(context),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: const Text('Choose photo'),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: _importing ? null : () => _importFromUrl(context),
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Import from link'),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: _importing ? null : () => _importFromText(context),
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        label: const Text('Paste recipe text'),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: _importing ? null : () => _importJson(context),
                        icon: const Icon(Icons.data_object_rounded, size: 18),
                        label: const Text('Import JSON'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_importing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              Text(
                'Reading the recipe. This can take a few seconds.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_importNote != null && !_importing) ...[
              const SizedBox(height: 12),
              SoftCard(
                padding: const EdgeInsets.all(12),
                color: AppColors.cobaltSoft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: AppColors.cobalt,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _importNote!,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Dismiss',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _importNote = null),
                      icon: const Icon(Icons.close_rounded, size: 16),
                    ),
                  ],
                ),
              ),
            ],
            if (_unmapped.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Not linked to an ingredient yet: ${_unmapped.join(', ')}. '
                'Pick the closest ingredient in the rows below, or add the row again.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.orangeDeep,
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _subtitle,
              decoration: const InputDecoration(labelText: 'Short subtitle'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _cuisine,
              decoration: const InputDecoration(labelText: 'Cuisine'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _prep,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Prep minutes',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _cook,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cook minutes',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _servings,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Servings'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _difficulty,
                    decoration: const InputDecoration(labelText: 'Difficulty'),
                    items: const [
                      DropdownMenuItem(value: 'easy', child: Text('Easy')),
                      DropdownMenuItem(value: 'medium', child: Text('Medium')),
                      DropdownMenuItem(
                        value: 'project',
                        child: Text('Project'),
                      ),
                    ],
                    onChanged: (v) =>
                        setState(() => _difficulty = v ?? _difficulty),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _cost,
                    decoration: const InputDecoration(labelText: 'Cost'),
                    items: const [
                      DropdownMenuItem(value: 'budget', child: Text('Budget')),
                      DropdownMenuItem(
                        value: 'moderate',
                        child: Text('Moderate'),
                      ),
                      DropdownMenuItem(
                        value: 'premium',
                        child: Text('Premium'),
                      ),
                    ],
                    onChanged: (v) => setState(() => _cost = v ?? _cost),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SectionHeading(
              title: 'Ingredients',
              action: TextButton.icon(
                onPressed: () => setState(() => _rows.add(_IngredientRow())),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < _rows.length; i++) _ingredientRow(context, i),
            const SizedBox(height: 12),
            SectionHeading(title: 'Method'),
            const SizedBox(height: 6),
            TextField(
              controller: _steps,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText:
                    'One step per line.\nKeep the method short and clear.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : () => _save(context, existing),
                icon: const Icon(Icons.save_rounded),
                label: const Text('Save recipe'),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Photos stay on this device. Recipe text you add is yours.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _ingredientRow(BuildContext context, int index) {
    final controller = AppScope.of(context);
    final row = _rows[index];
    final ingredient = row.ingredientId == null
        ? null
        : controller.ingredientById[row.ingredientId];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<String>(
              initialValue: row.ingredientId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Ingredient',
                isDense: true,
              ),
              items: [
                for (final i in controller.ingredients)
                  DropdownMenuItem(
                    value: i.id,
                    child: Text(i.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() {
                row.ingredientId = v;
                row.unit = controller.ingredientById[v]?.canonicalUnit;
              }),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 64,
            child: TextFormField(
              initialValue: row.quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Qty',
                isDense: true,
              ),
              onChanged: (v) => row.quantity = v,
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 92,
            child: DropdownButtonFormField<QuantityUnit>(
              initialValue: row.unit ?? ingredient?.canonicalUnit,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Unit',
                isDense: true,
              ),
              items: [
                for (final u in QuantityUnit.values)
                  DropdownMenuItem(value: u, child: Text(u.symbol)),
              ],
              onChanged: (v) => setState(() => row.unit = v),
            ),
          ),
          IconButton(
            tooltip: 'Remove ingredient',
            onPressed: _rows.length == 1
                ? null
                : () => setState(() => _rows.removeAt(index)),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Future<void> _importFromUrl(BuildContext context) async {
    final field = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import from a link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste a recipe page link. The page is read on this device. '
              'If the page has structured recipe data, no model is used.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: field,
              keyboardType: TextInputType.url,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'https://example.com/recipe',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, field.text.trim()),
            child: const Text('Fetch'),
          ),
        ],
      ),
    );
    field.dispose();
    if (url == null || url.isEmpty || !context.mounted) return;
    await _runImport(context, () => AppScope.read(context).importRecipeFromUrl(url));
  }

  Future<void> _importFromText(BuildContext context) async {
    final field = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste recipe text'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste the ingredients and method. Your local model turns it into '
              'a draft you can check before saving.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: field,
              minLines: 6,
              maxLines: 12,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Ingredients\n- 500 g chicken\n\nMethod\n1. ...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, field.text),
            child: const Text('Read it'),
          ),
        ],
      ),
    );
    field.dispose();
    if (text == null || text.trim().isEmpty || !context.mounted) return;
    await _runImport(
      context,
      () => AppScope.read(context).importRecipeFromText(text),
    );
  }

  Future<void> _runImport(
    BuildContext context,
    Future<RecipeDraft> Function() task,
  ) async {
    setState(() {
      _importing = true;
      _importNote = null;
      _unmapped = const [];
    });
    try {
      final draft = await task();
      if (!mounted) return;
      _applyDraft(draft);
      setState(() {
        _importNote = draft.usedModel
            ? 'Draft read by your local model. Check every line before saving.'
            : 'Draft read from the page on this device, with no model call. '
                  'Check every line before saving.';
      });
    } on AiException catch (error) {
      if (context.mounted) showToast(context, error.message);
    } catch (error) {
      if (context.mounted) showToast(context, 'Import failed: $error');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _applyDraft(RecipeDraft draft) {
    _title.text = draft.title;
    _subtitle.text = draft.subtitle;
    _description.text = draft.description;
    if (draft.cuisine.isNotEmpty) _cuisine.text = draft.cuisine;
    _prep.text = '${draft.prepMinutes}';
    _cook.text = '${draft.cookMinutes}';
    _servings.text = '${draft.baseServings}';
    _difficulty = ['easy', 'medium', 'project'].contains(draft.difficulty)
        ? draft.difficulty
        : _difficulty;
    _cost = ['budget', 'moderate', 'premium'].contains(draft.costTier)
        ? draft.costTier
        : _cost;
    _steps.text = draft.steps.join('\n');
    _rows.clear();
    for (final item in draft.ingredients) {
      _rows.add(
        _IngredientRow(
          ingredientId: item.ingredientId,
          quantity: formatNumber(item.quantity),
          unit: item.unit,
        ),
      );
    }
    if (_rows.isEmpty) _rows.add(_IngredientRow());
    _unmapped = draft.unmappedIngredients;
    setState(() {});
  }

  Future<void> _pickImage(BuildContext context) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final target = Directory(p.join(dir.path, 'recipe_images'));
      await target.create(recursive: true);
      final file = File(
        p.join(
          target.path,
          'recipe-${DateTime.now().millisecondsSinceEpoch}.jpg',
        ),
      );
      await File(picked.path).copy(file.path);
      setState(() => _imagePath = file.path);
    } catch (error) {
      if (context.mounted) {
        showToast(context, 'Could not read that photo: $error');
      }
    }
  }

  Future<void> _importJson(BuildContext context) async {
    final field = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import a recipe'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste JSON with title, subtitle, description, cuisine, prepMinutes, '
              'cookMinutes, servings, steps and ingredients (ingredientId, quantity, unit).',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: field,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: '{"title": "My dinner", ...}',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              try {
                final data = jsonDecode(field.text);
                if (data is! Map) {
                  throw const FormatException('Expected an object.');
                }
                _applyJson(Map<String, dynamic>.from(data));
                Navigator.pop(ctx);
              } catch (error) {
                showToast(ctx, 'Could not read that JSON: $error');
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
    field.dispose();
  }

  void _applyJson(Map<String, dynamic> data) {
    _title.text = (data['title'] ?? _title.text).toString();
    _subtitle.text = (data['subtitle'] ?? '').toString();
    _description.text = (data['description'] ?? '').toString();
    _cuisine.text = (data['cuisine'] ?? _cuisine.text).toString();
    _prep.text = (data['prepMinutes'] ?? 10).toString();
    _cook.text = (data['cookMinutes'] ?? 20).toString();
    _servings.text = (data['servings'] ?? 2).toString();
    final steps = data['steps'];
    if (steps is List) _steps.text = steps.join('\n');
    final ingredients = data['ingredients'];
    if (ingredients is List && ingredients.isNotEmpty) {
      _rows.clear();
      for (final item in ingredients) {
        if (item is! Map) continue;
        _rows.add(
          _IngredientRow(
            ingredientId: item['ingredientId']?.toString(),
            quantity: (item['quantity'] ?? 1).toString(),
            unit: item['unit'] == null
                ? null
                : QuantityUnitX.parse(item['unit'].toString()),
          ),
        );
      }
      if (_rows.isEmpty) _rows.add(_IngredientRow());
    }
    setState(() {});
  }

  Future<void> _save(BuildContext context, Recipe? existing) async {
    final controller = AppScope.read(context);
    final title = _title.text.trim();
    if (title.isEmpty) {
      showToast(context, 'Add a title first.');
      return;
    }
    final ingredients = <RecipeIngredient>[];
    for (final row in _rows) {
      final ingredient = row.ingredientId == null
          ? null
          : controller.ingredientById[row.ingredientId];
      final quantity = double.tryParse(row.quantity.replaceAll(',', '.'));
      if (ingredient == null || quantity == null || quantity <= 0) continue;
      ingredients.add(
        RecipeIngredient(
          ingredientId: ingredient.id,
          quantity: quantity,
          unit: row.unit ?? ingredient.canonicalUnit,
        ),
      );
    }
    if (ingredients.isEmpty) {
      showToast(context, 'Add at least one ingredient.');
      return;
    }
    final steps = _steps.text
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (steps.isEmpty) {
      showToast(context, 'Add at least one method step.');
      return;
    }
    setState(() => _saving = true);
    final recipe = Recipe(
      id: existing?.id ?? newId('recipe'),
      title: title,
      subtitle: _subtitle.text.trim(),
      description: _description.text.trim(),
      cuisine: _cuisine.text.trim(),
      imageAsset: _imagePath,
      prepMinutes: int.tryParse(_prep.text) ?? 10,
      cookMinutes: int.tryParse(_cook.text) ?? 20,
      baseServings: (int.tryParse(_servings.text) ?? 2).clamp(1, 40),
      difficulty: _difficulty,
      costTier: _cost,
      mealTypes: const ['dinner'],
      tags: const ['my recipe'],
      dietTags: existing?.dietTags ?? const [],
      allergenTags: existing?.allergenTags ?? const [],
      equipment: existing?.equipment ?? const [],
      ingredients: ingredients,
      components: existing?.components ?? const [],
      steps: steps,
      sourceId: existing?.sourceId ?? 'src-dinner-deck',
      notes: existing?.notes ?? '',
      isUserCreated: true,
      createdAt: existing?.createdAt,
      updatedAt: DateTime.now(),
    );
    try {
      await controller.saveRecipe(recipe);
      if (!context.mounted) return;
      Navigator.pop(context);
      showToast(context, 'Recipe saved.');
    } catch (error) {
      if (context.mounted) showToast(context, 'Could not save: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
