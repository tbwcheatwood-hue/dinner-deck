import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import 'recipe_detail_screen.dart';
import 'recipe_editor_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _favoritesOnly = false;
  bool _quickOnly = false;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final query = controller.searchQuery.toLowerCase();
    final recipes = controller.recipes.where((recipe) {
      if (_favoritesOnly && !controller.isFavorited(recipe.id)) return false;
      if (_quickOnly && !recipe.isQuick) return false;
      if (query.isEmpty) return true;
      return recipe.title.toLowerCase().contains(query) ||
          recipe.subtitle.toLowerCase().contains(query) ||
          recipe.cuisine.toLowerCase().contains(query) ||
          recipe.tags.any((t) => t.toLowerCase().contains(query));
    }).toList()..sort((a, b) => a.title.compareTo(b.title));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recipe library'),
        actions: [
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
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              onChanged: controller.setSearchQuery,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search title, cuisine or tag',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Favorites'),
                  selected: _favoritesOnly,
                  onSelected: (v) => setState(() => _favoritesOnly = v),
                ),
                FilterChip(
                  label: const Text('30 min or less'),
                  selected: _quickOnly,
                  onSelected: (v) => setState(() => _quickOnly = v),
                ),
                ActionChip(
                  avatar: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Clear'),
                  onPressed: () {
                    controller.setSearchQuery('');
                    setState(() {
                      _favoritesOnly = false;
                      _quickOnly = false;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${recipes.length} of ${controller.recipes.length} recipes',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            if (recipes.isEmpty)
              const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No recipes found',
                message: 'Try a different word, or clear the filters.',
                compact: true,
              )
            else
              for (final recipe in recipes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    padding: const EdgeInsets.all(10),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              RecipeDetailScreen(recipeId: recipe.id),
                        ),
                      );
                      if (context.mounted) setState(() {});
                    },
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SizedBox(
                            width: 72,
                            height: 72,
                            child: RecipeImage(
                              path: recipe.imageAsset,
                              cacheWidth: 240,
                              fallbackLabel: recipe.title,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                recipe.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                recipe.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${recipe.totalMinutes} min · ${recipe.baseServings} servings'
                                '${recipe.isUserCreated ? ' · yours' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Favorite',
                          onPressed: () async {
                            await controller.toggleFavorite(recipe.id);
                            setState(() {});
                          },
                          icon: Icon(
                            controller.isFavorited(recipe.id)
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: controller.isFavorited(recipe.id)
                                ? AppColors.orange
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
