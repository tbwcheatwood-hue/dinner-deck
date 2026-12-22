import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import 'recipe_detail_screen.dart';
import 'recipe_editor_screen.dart';

/// Paginated, filterable recipe library. All search work happens in SQLite on
/// the device, so the screen never needs a network.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  RecipeSearchQuery _query = const RecipeSearchQuery();
  Timer? _inputDebounce;
  bool _initialized = false;

  static const _diets = <String, String>{
    'vegetarian': 'Vegetarian',
    'vegan': 'Vegan',
    'gluten-free': 'Gluten free',
    'high-protein': 'High protein',
    'low-carb': 'Low carb',
  };

  static const _equipment = <String>['oven', 'stove', 'air fryer', 'no cook'];
  static const _costs = <String, String>{
    'budget': 'Budget',
    'moderate': 'Moderate',
    'premium': 'Premium',
  };

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final controller = AppScope.read(context);
    _query = controller.libraryQuery;
    _searchController.text = _query.text;
  }

  @override
  void dispose() {
    _inputDebounce?.cancel();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 400) {
      final controller = AppScope.read(context);
      if (controller.libraryHasMore && !controller.libraryLoading) {
        controller.loadNextLibraryPage();
      }
    }
  }

  void _apply(RecipeSearchQuery next, {bool debounce = false}) {
    setState(() => _query = next);
    final controller = AppScope.read(context);
    _inputDebounce?.cancel();
    if (debounce) {
      _inputDebounce = Timer(const Duration(milliseconds: 120), () {
        controller.runSearch(next);
      });
    } else {
      controller.runSearch(next);
    }
  }

  void _clearAll() {
    _inputDebounce?.cancel();
    _searchController.clear();
    setState(() => _query = const RecipeSearchQuery());
    AppScope.read(context).clearSearch();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final results = controller.libraryResults;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recipe library'),
        actions: [
          PopupMenuButton<RecipeSort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _query.sortBy,
            onSelected: (value) => _apply(_query.copyWith(sortBy: value)),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: RecipeSort.relevance,
                child: Text('Relevance'),
              ),
              PopupMenuItem(
                value: RecipeSort.stockMatch,
                child: Text('Stock match'),
              ),
              PopupMenuItem(
                value: RecipeSort.quickest,
                child: Text('Quickest'),
              ),
              PopupMenuItem(
                value: RecipeSort.rating,
                child: Text('Highest rated'),
              ),
              PopupMenuItem(
                value: RecipeSort.cheapest,
                child: Text('Cheapest'),
              ),
            ],
          ),
          IconButton(
            tooltip: 'New recipe',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RecipeEditorScreen()),
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: PageBody(
        scrollable: true,
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) =>
                  _apply(_query.copyWith(text: value), debounce: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Search recipes, ingredients, cuisines, tags...',
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear text',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _apply(_query.copyWith(text: ''));
                        },
                      ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip(
                    label: 'Can cook now',
                    selected: _query.minStockMatchPct > 0,
                    icon: Icons.kitchen_outlined,
                    onTap: () => _apply(
                      _query.copyWith(
                        minStockMatchPct: _query.minStockMatchPct > 0 ? 0 : 50,
                      ),
                    ),
                  ),
                  _chip(
                    label: 'Favorites',
                    selected: _query.favoritesOnly,
                    icon: Icons.favorite_border_rounded,
                    onTap: () => _apply(
                      _query.copyWith(favoritesOnly: !_query.favoritesOnly),
                    ),
                  ),
                  _chip(
                    label: 'Under 30 min',
                    selected: _query.maxTotalMinutes == 30,
                    icon: Icons.timer_outlined,
                    onTap: () => _apply(
                      _query.copyWith(
                        maxTotalMinutes: _query.maxTotalMinutes == 30
                            ? null
                            : 30,
                        clearMaxTime: _query.maxTotalMinutes == 30,
                      ),
                    ),
                  ),
                  for (final entry in _diets.entries)
                    _chip(
                      label: entry.value,
                      selected: _query.dietTags.contains(entry.key),
                      onTap: () => _apply(
                        _query.copyWith(dietTags: _toggle(_query.dietTags, entry.key)),
                      ),
                    ),
                  for (final tool in _equipment)
                    _chip(
                      label: _titleCase(tool),
                      selected: _query.equipment.contains(tool),
                      icon: Icons.restaurant_outlined,
                      onTap: () => _apply(
                        _query.copyWith(equipment: _toggle(_query.equipment, tool)),
                      ),
                    ),
                  for (final entry in _costs.entries)
                    _chip(
                      label: entry.value,
                      selected: _query.costTiers.contains(entry.key),
                      onTap: () => _apply(
                        _query.copyWith(
                          costTiers: _toggle(_query.costTiers, entry.key),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    controller.libraryLoading && results.isEmpty
                        ? 'Searching...'
                        : '${controller.libraryTotal} recipes'
                              '${results.length < controller.libraryTotal ? ' · showing ${results.length}' : ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (controller.catalogVersion > 0)
                  Text(
                    'Catalog v${controller.catalogVersion}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (controller.hasActiveFilters || _query.text.isNotEmpty)
                  TextButton(
                    onPressed: _clearAll,
                    child: const Text('Clear'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (results.isEmpty && !controller.libraryLoading)
              EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No recipes found',
                message: _query.text.isEmpty
                    ? 'Try another filter, or add your own recipe.'
                    : 'No match for "${_query.text}". Try another word or an ingredient.',
                compact: true,
              )
            else
              for (final summary in results)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _RecipeRow(
                    summary: summary,
                    nutrition: controller.nutritionForSummary(summary),
                    onTap: () async {
                      await controller.ensureRecipes([summary.id]);
                      if (!context.mounted) return;
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              RecipeDetailScreen(recipeId: summary.id),
                        ),
                      );
                      if (context.mounted) setState(() {});
                    },
                    onFavorite: () async {
                      await controller.toggleFavorite(summary.id);
                      await controller.searchNow(_query);
                      if (context.mounted) setState(() {});
                    },
                  ),
                ),
            if (controller.libraryLoading && results.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              ),
            if (controller.libraryHasMore && !controller.libraryLoading)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: controller.loadNextLibraryPage,
                    icon: const Icon(Icons.expand_more_rounded),
                    label: Text(
                      'Load more (${controller.libraryTotal - results.length} left)',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        avatar: icon == null ? null : Icon(icon, size: 16),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }

  static Set<String> _toggle(Set<String> values, String value) {
    final next = {...values};
    if (!next.remove(value)) next.add(value);
    return next;
  }

  static String _titleCase(String value) =>
      value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
}

class _RecipeRow extends StatelessWidget {
  const _RecipeRow({
    required this.summary,
    required this.nutrition,
    required this.onTap,
    required this.onFavorite,
  });

  final RecipeSummary summary;
  final NutritionEstimate nutrition;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final favorite = summary.isFavorite;
    final kcal = nutrition.kcalPerServing;
    final cost = nutrition.costPerServing;
    return SoftCard(
      padding: const EdgeInsets.all(10),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 76,
              height: 84,
              child: RecipeImage(
                path: summary.imageAsset,
                cacheWidth: 240,
                fallbackLabel: summary.title,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        summary.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (summary.rating != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 15,
                            color: AppColors.orange,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '${summary.rating}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  summary.subtitle.isEmpty ? summary.cuisine : summary.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MetaChip(
                      icon: Icons.schedule_rounded,
                      label: '${summary.totalMinutes} min',
                    ),
                    MetaChip(
                      icon: Icons.people_outline_rounded,
                      label: '${summary.baseServings}',
                    ),
                    if (summary.stockMatchPct > 0)
                      MetaChip(
                        icon: Icons.kitchen_outlined,
                        label: '${summary.stockMatchPct}% in stock',
                      ),
                    if (kcal > 0)
                      MetaChip(
                        icon: Icons.local_fire_department_outlined,
                        label: '${kcal.round()} kcal',
                      ),
                    if (cost > 0)
                      MetaChip(
                        icon: Icons.payments_outlined,
                        label: cost.toStringAsFixed(2),
                      ),
                    if (summary.isUserCreated)
                      const MetaChip(
                        icon: Icons.edit_note_rounded,
                        label: 'Yours',
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: favorite ? 'Remove favorite' : 'Favorite',
            onPressed: onFavorite,
            icon: Icon(
              favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: favorite ? AppColors.orange : null,
            ),
          ),
        ],
      ),
    );
  }
}
