import 'package:flutter/material.dart';

import '../../core/engine.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import '../library/library_screen.dart';
import '../library/recipe_detail_screen.dart';
import '../settings/settings_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  double _drag = 0;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final deck = controller.rankedRecipes;
    final current = deck.isEmpty ? null : deck.first.recipe;
    final planned = controller.dinnerCount();
    final target = controller.targetDinners;

    return Scaffold(
      body: SafeArea(
        child: PageBody(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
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
                          'DINNER DECK',
                          style: theme.textTheme.labelMedium?.copyWith(
                            letterSpacing: 2.4,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          'What sounds good?',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                  RoundAction(
                    icon: Icons.search_rounded,
                    tooltip: 'Recipe library',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LibraryScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  RoundAction(
                    icon: Icons.tune_rounded,
                    tooltip: 'Filters',
                    onPressed: () => _openFilters(context, controller),
                  ),
                  const SizedBox(width: 8),
                  RoundAction(
                    icon: Icons.settings_outlined,
                    tooltip: 'Settings',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '$planned of $target dinners picked',
                    style: theme.textTheme.titleSmall,
                  ),
                  const Spacer(),
                  if (controller.canUndo)
                    TextButton.icon(
                      onPressed: controller.undoLastSwipe,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('Undo'),
                    ),
                  IconButton(
                    tooltip: 'Reset deck',
                    onPressed: () => _confirmReset(context, controller),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (planned / target).clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  color: AppColors.orange,
                ),
              ),
              const SizedBox(height: 14),
              if (controller.searchQuery.isNotEmpty ||
                  !controller.discoveryFilters.isDefault)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!controller.discoveryFilters.isDefault)
                        AppPill(
                          icon: Icons.tune_rounded,
                          label: 'Filters on',
                          background: AppColors.orangeSoft,
                          foreground: AppColors.orangeDeep,
                        ),
                      if (controller.searchQuery.isNotEmpty)
                        AppPill(
                          icon: Icons.search_rounded,
                          label: '"${controller.searchQuery}"',
                        ),
                      ActionChip(
                        label: const Text('Clear'),
                        onPressed: () async {
                          controller.setSearchQuery('');
                          controller.setDiscoveryFilters(
                            DiscoveryFilters(
                              mealType: controller.settings.defaultMealSlot,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: current == null
                    ? EmptyState(
                        icon: planned >= target
                            ? Icons.celebration_rounded
                            : Icons.explore_off_rounded,
                        title: planned >= target
                            ? 'Five dinners are planned'
                            : 'No more recipes match',
                        message: planned >= target
                            ? 'Open the Week tab to review, swap or cook.'
                            : 'Reset the deck or loosen your filters to see more recipes.',
                        action: FilledButton.icon(
                          onPressed: () async {
                            await controller.resetDiscovery();
                            controller.setDiscoveryFilters(
                              DiscoveryFilters(
                                mealType: controller.settings.defaultMealSlot,
                              ),
                            );
                          },
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Reset deck'),
                        ),
                      )
                    : GestureDetector(
                        onHorizontalDragUpdate: (d) =>
                            setState(() => _drag += d.delta.dx),
                        onHorizontalDragEnd: (d) {
                          final velocity = d.primaryVelocity ?? 0;
                          if (_drag.abs() > 90 || velocity.abs() > 700) {
                            final add =
                                velocity > 0 || (_drag > 90 && velocity >= 0);
                            _decide(context, controller, current, add);
                          }
                          setState(() => _drag = 0);
                        },
                        child: Transform.rotate(
                          angle: (_drag / 900).clamp(-0.12, 0.12),
                          child: Transform.translate(
                            offset: Offset(_drag * 0.4, 0),
                            child: _SwipeCard(
                              rank: deck.first,
                              canPlan: planned < target,
                              onOpen: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      RecipeDetailScreen(recipeId: current.id),
                                ),
                              ),
                              onFavorite: () =>
                                  controller.toggleFavorite(current.id),
                              favorite: controller.isFavorited(current.id),
                            ),
                          ),
                        ),
                      ),
              ),
              if (current != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _decide(context, controller, current, false),
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Skip'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: planned < target
                            ? () => _decide(context, controller, current, true)
                            : null,
                        icon: const Icon(Icons.add_rounded),
                        label: Text(
                          planned < target ? 'Add to week' : 'Week is full',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    'Swipe left to skip, right to add. ${deck.length} recipes left.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _decide(
    BuildContext context,
    AppController controller,
    Recipe recipe,
    bool add,
  ) async {
    setState(() => _drag = 0);
    if (add) {
      final ok = await controller.planRecipe(recipe);
      if (!context.mounted) return;
      if (ok) {
        showToast(
          context,
          'Added ${recipe.title} to your week.',
          action: SnackBarAction(
            label: 'Undo',
            onPressed: controller.undoLastSwipe,
          ),
        );
      } else {
        showToast(
          context,
          controller.actionError ?? 'Could not add that meal.',
        );
      }
    } else {
      await controller.skipRecipe(recipe);
      if (!context.mounted) return;
      showToast(
        context,
        'Skipped ${recipe.title}.',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: controller.undoLastSwipe,
        ),
      );
    }
  }

  Future<void> _confirmReset(
    BuildContext context,
    AppController controller,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset the deck?'),
        content: const Text(
          'Skipped and planned cards come back. Your week stays the same.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.resetDiscovery();
      controller.setDiscoveryFilters(
        DiscoveryFilters(mealType: controller.settings.defaultMealSlot),
      );
    }
  }

  void _openFilters(BuildContext context, AppController controller) {
    var filters = controller.discoveryFilters;
    // Tag lists come from the catalog, so no option can be empty.
    final diets = controller.recipes
        .expand((recipe) => recipe.dietTags)
        .toSet()
        .toList()
      ..sort();
    final allergens = controller.recipes
        .expand((recipe) => recipe.allergenTags)
        .toSet()
        .toList()
      ..sort();
    showAppSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle(
                  title: 'Tune your deck',
                  subtitle: 'Filters change the order of cards.',
                ),
                const SizedBox(height: 16),
                Text('Meal time', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final slot in MealSlot.values)
                      ChoiceChip(
                        label: Text(slot.label),
                        selected: filters.mealType == slot,
                        onSelected: (_) => setSheetState(
                          () => filters = filters.copyWith(mealType: slot),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Max total time: ${filters.maxMinutes} min',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                Slider(
                  value: filters.maxMinutes.toDouble().clamp(15, 180),
                  min: 15,
                  max: 180,
                  divisions: 11,
                  label: '${filters.maxMinutes} min',
                  onChanged: (v) => setSheetState(
                    () => filters = filters.copyWith(maxMinutes: v.round()),
                  ),
                ),
                const SizedBox(height: 8),
                Text('Budget', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final cost in const ['budget', 'moderate', 'premium'])
                      ChoiceChip(
                        label: Text(cost),
                        selected: filters.cost == cost,
                        onSelected: (on) => setSheetState(
                          () => filters = on
                              ? filters.copyWith(cost: cost)
                              : filters.copyWith(clearCost: true),
                        ),
                      ),
                  ],
                ),
                if (diets.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Diet', style: Theme.of(ctx).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final diet in diets)
                        FilterChip(
                          label: Text(diet),
                          selected: filters.dietTags.contains(diet),
                          onSelected: (on) {
                            final next = {...filters.dietTags};
                            if (on) {
                              next.add(diet);
                            } else {
                              next.remove(diet);
                            }
                            setSheetState(
                              () => filters = filters.copyWith(dietTags: next),
                            );
                          },
                        ),
                    ],
                  ),
                ],
                if (diets.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Hide these diets',
                    style: Theme.of(ctx).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final diet in diets)
                        FilterChip(
                          label: Text(diet),
                          selected: filters.excludedDiets.contains(diet),
                          onSelected: (on) {
                            final next = {...filters.excludedDiets};
                            if (on) {
                              next.add(diet);
                            } else {
                              next.remove(diet);
                            }
                            setSheetState(
                              () =>
                                  filters = filters.copyWith(excludedDiets: next),
                            );
                          },
                        ),
                    ],
                  ),
                ],
                if (allergens.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Hide these allergens',
                    style: Theme.of(ctx).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final allergen in allergens)
                        FilterChip(
                          label: Text(allergen),
                          selected: filters.excludedAllergens.contains(
                            allergen,
                          ),
                          onSelected: (on) {
                            final next = {...filters.excludedAllergens};
                            if (on) {
                              next.add(allergen);
                            } else {
                              next.remove(allergen);
                            }
                            setSheetState(
                              () => filters = filters.copyWith(
                                excludedAllergens: next,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Minimum stock match: ${filters.matchStockMinPct}%',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                Slider(
                  value: filters.matchStockMinPct.toDouble().clamp(0, 100),
                  min: 0,
                  max: 100,
                  divisions: 4,
                  label: '${filters.matchStockMinPct}%',
                  onChanged: (v) => setSheetState(
                    () => filters = filters.copyWith(
                      matchStockMinPct: v.round(),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text('Sort by', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final sort in RecipeSort.values)
                      ChoiceChip(
                        label: Text(_sortLabel(sort)),
                        selected: filters.sortBy == sort,
                        onSelected: (_) => setSheetState(
                          () => filters = filters.copyWith(sortBy: sort),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Favorites only'),
                  value: filters.favoritesOnly,
                  onChanged: (v) => setSheetState(
                    () => filters = filters.copyWith(favoritesOnly: v),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          controller.setDiscoveryFilters(
                            DiscoveryFilters(
                              mealType: controller.settings.defaultMealSlot,
                            ),
                          );
                          Navigator.pop(ctx);
                        },
                        child: const Text('Clear filters'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          controller.setDiscoveryFilters(filters);
                          Navigator.pop(ctx);
                        },
                        child: const Text('Apply'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _sortLabel(RecipeSort sort) => switch (sort) {
  RecipeSort.relevance => 'Best match',
  RecipeSort.stockMatch => 'My stock',
  RecipeSort.quickest => 'Quickest',
  RecipeSort.rating => 'Rated',
  RecipeSort.cheapest => 'Cheapest',
};

class _SwipeCard extends StatelessWidget {
  const _SwipeCard({
    required this.rank,
    required this.canPlan,
    required this.onOpen,
    required this.onFavorite,
    required this.favorite,
  });

  final RankedRecipe rank;
  final bool canPlan;
  final VoidCallback onOpen;
  final VoidCallback onFavorite;
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recipe = rank.recipe;
    return SoftCard(
      padding: EdgeInsets.zero,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                RecipeImage(
                  path: recipe.imageAsset,
                  fallbackLabel: recipe.title,
                  cacheWidth: 1000,
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  right: 70,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AppPill(
                      icon: Icons.auto_awesome_rounded,
                      label: rank.reason,
                      background: AppColors.cream.withValues(alpha: 0.92),
                      foreground: AppColors.cobaltDeep,
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 10,
                  child: RoundAction(
                    icon: favorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    tooltip: favorite ? 'Remove favorite' : 'Save favorite',
                    size: 44,
                    foreground: favorite
                        ? AppColors.orange
                        : AppColors.cobaltDeep,
                    background: AppColors.cream.withValues(alpha: 0.92),
                    onPressed: onFavorite,
                  ),
                ),
                if (recipe.isQuick)
                  Positioned(
                    right: 14,
                    bottom: 14,
                    child: AppPill(
                      icon: Icons.bolt_rounded,
                      label: '${recipe.totalMinutes} min',
                      background: AppColors.orange,
                      foreground: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recipe.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  recipe.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    MetaChip(
                      icon: Icons.restaurant_rounded,
                      label: '${recipe.baseServings} servings',
                    ),
                    MetaChip(
                      icon: Icons.schedule_rounded,
                      label: '${recipe.totalMinutes} min',
                    ),
                    MetaChip(
                      icon: Icons.attach_money_rounded,
                      label: recipe.costTier,
                    ),
                  ],
                ),
                if (rank.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in rank.tags)
                        AppPill(
                          label: tag,
                          compact: true,
                          background: AppColors.cobaltSoft,
                          foreground: AppColors.cobaltDeep,
                        ),
                    ],
                  ),
                ],
                if (rank.stockMatchPct > 0) ...[
                  const SizedBox(height: 10),
                  StockMatchBar(pct: rank.stockMatchPct),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
