import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import 'cook_mode_screen.dart';

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipeId,
    this.plannable = true,
  });

  final String recipeId;
  final bool plannable;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  int? _servings;
  NutritionEstimate? _nutrition;
  bool _nutritionRequested = false;
  bool _loggingCook = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nutritionRequested) return;
    _nutritionRequested = true;
    final controller = AppScope.of(context);
    controller.loadNutrition(widget.recipeId).then((value) {
      if (!mounted) return;
      setState(() => _nutrition = value);
    });
  }

  Future<void> _logCook(AppController controller, String title) async {
    if (_loggingCook) return;
    setState(() => _loggingCook = true);
    await controller.logCook(widget.recipeId);
    if (!mounted) return;
    setState(() => _loggingCook = false);
    showToast(context, 'Cook logged for $title.');
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final recipe = controller.recipeById[widget.recipeId];
    if (recipe == null) {
      return Scaffold(
        body: PageBody(
          child: EmptyState(
            icon: Icons.menu_book_outlined,
            title: 'Recipe not found',
            message: 'This recipe is no longer in your library.',
            action: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to library'),
            ),
          ),
        ),
      );
    }
    final servings = (_servings ?? recipe.baseServings).clamp(1, 40);
    final factor = servings / recipe.baseServings;
    final source = controller.sources
        .where((s) => s.id == recipe.sourceId)
        .firstOrNull;
    final favorite = controller.isFavorited(recipe.id);
    final summary = controller.libraryResults
        .where((s) => s.id == recipe.id)
        .firstOrNull;
    final unitSystem = controller.settings.units;
    final nutrition = _nutrition;

    return Scaffold(
      body: SafeArea(
        child: PageBody(
          scrollable: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AppBackButton(),
                  const Spacer(),
                  RoundAction(
                    icon: favorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    tooltip: favorite
                        ? 'Remove from favorites'
                        : 'Save to favorites',
                    foreground: favorite ? AppColors.orange : null,
                    onPressed: () => controller.toggleFavorite(recipe.id),
                  ),
                  const SizedBox(width: 8),
                  RoundAction(
                    icon: Icons.local_dining_rounded,
                    tooltip: 'Start cook mode',
                    onPressed: () => _openCookMode(recipe.id, servings),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: SizedBox(
                  height: 240,
                  width: double.infinity,
                  child: RecipeImage(
                    path: recipe.imageAsset,
                    fallbackLabel: recipe.title,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(recipe.title, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text(recipe.subtitle, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 14),
              Wrap(
                spacing: 14,
                runSpacing: 8,
                children: [
                  MetaChip(
                    icon: Icons.schedule_rounded,
                    label:
                        '${recipe.prepMinutes} min prep · ${recipe.cookMinutes} min cook',
                  ),
                  MetaChip(
                    icon: Icons.restaurant_rounded,
                    label: recipe.cuisine,
                  ),
                  MetaChip(
                    icon: Icons.attach_money_rounded,
                    label: recipe.costTier,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  DifficultyMeter(difficulty: recipe.difficulty),
                  const SizedBox(width: 8),
                  Text(recipe.difficulty, style: theme.textTheme.bodySmall),
                ],
              ),
              if (recipe.allergenTags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Allergens: ${recipe.allergenTags.join(', ')}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(recipe.description, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 18),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Nutrition and cost',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          'per serving',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (nutrition == null)
                      Text(
                        'Estimating from the ingredient list.',
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      NutritionBadges(nutrition: nutrition),
                  ],
                ),
              ),
              if (summary != null &&
                  (summary.stockMatchPct > 0 ||
                      controller.inventory.isNotEmpty)) ...[
                const SizedBox(height: 12),
                SoftCard(
                  child: StockMatchBar(pct: summary.stockMatchPct),
                ),
              ],
              const SizedBox(height: 12),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Your rating',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                recipe.cookCount == 0
                                    ? 'Not cooked yet.'
                                    : 'Cooked ${recipe.cookCount} time${recipe.cookCount == 1 ? '' : 's'}.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        RatingStars(
                          value: recipe.rating,
                          size: 22,
                          onChanged: (value) =>
                              controller.rateRecipe(recipe.id, value),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _loggingCook
                            ? null
                            : () => _logCook(controller, recipe.title),
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('I cooked this'),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.plannable) ...[
                const SizedBox(height: 18),
                SoftCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Servings',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Quantities scale from ${recipe.baseServings}.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      ServingStepper(
                        value: servings,
                        onChanged: (v) => setState(() => _servings = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final ok = await controller.planRecipe(
                        recipe,
                        servings: servings,
                      );
                      if (!context.mounted) return;
                      if (ok) {
                        showToast(
                          context,
                          '${recipe.title} added to your week.',
                        );
                      } else if (controller.actionError != null) {
                        showToast(context, controller.actionError!);
                      }
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add to this week'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: () => _openCookMode(recipe.id, servings),
                  icon: const Icon(Icons.local_dining_rounded),
                  label: const Text('Start cook mode'),
                ),
              ),
              const SizedBox(height: 22),
              SectionHeading(
                title: 'Ingredients',
                subtitle: '${recipe.ingredients.length} items',
                action: SegmentedUnitToggle(
                  value: unitSystem,
                  onChanged: (value) {
                    controller.updateSettings(
                      controller.settings.copyWith(
                        unitSystem: value == UnitSystem.us ? 'us' : 'metric',
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              SoftCard(
                child: Column(
                  children: [
                    for (final item in recipe.ingredients)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                '${controller.ingredientName(item.ingredientId)}'
                                '${item.optional ? ' (optional)' : ''}'
                                '${item.note == null ? '' : ' — ${item.note}'}',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              UnitConverter.formatForSystem(
                                item.quantity * factor,
                                item.unit,
                                controller.ingredientById[item.ingredientId],
                                unitSystem,
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (recipe.components.isNotEmpty) ...[
                const SizedBox(height: 22),
                SectionHeading(
                  title: 'Shared prep components',
                  subtitle: 'Cook once and reuse across the week.',
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in recipe.components)
                      AppPill(
                        icon: Icons.layers_rounded,
                        label:
                            controller.componentById[c.componentId]?.name ??
                            c.componentId,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              const SectionHeading(title: 'Method'),
              const SizedBox(height: 10),
              for (var i = 0; i < recipe.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            UnitConverter.convertTemperatures(
                              recipe.steps[i],
                              unitSystem,
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (recipe.notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Notes', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(recipe.notes, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 22),
              SoftCard(
                color: theme.colorScheme.surfaceContainerHighest,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Source and credit',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      source == null
                          ? 'Dinner Deck original recipe.'
                          : '${source.title} · ${source.author} · ${source.license}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (source != null && source.notes.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(source.notes, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCookMode(String recipeId, int servings) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CookModeScreen(recipeId: recipeId, servings: servings),
      ),
    );
  }
}
