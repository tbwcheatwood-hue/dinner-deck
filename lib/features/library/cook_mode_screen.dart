import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';

/// Full-screen cooking view. It shows one step at a time, keeps the screen
/// awake, and gives the cook a checklist of the ingredients.
class CookModeScreen extends StatefulWidget {
  const CookModeScreen({
    super.key,
    required this.recipeId,
    required this.servings,
  });

  final String recipeId;
  final int servings;

  @override
  State<CookModeScreen> createState() => _CookModeScreenState();
}

class _CookModeScreenState extends State<CookModeScreen> {
  int _step = 0;
  final Set<String> _checked = {};
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    // Keep the screen awake while cooking. A device that refuses the request
    // still shows the steps, so a failure is ignored.
    WakelockPlus.enable().catchError((Object _) {});
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((Object _) {});
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finished) return;
    setState(() => _finished = true);
    final controller = AppScope.of(context);
    await controller.logCook(widget.recipeId);
    if (!mounted) return;
    showToast(context, 'Cook logged. Enjoy your meal.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final recipe = controller.recipeById[widget.recipeId];
    if (recipe == null || recipe.steps.isEmpty) {
      return Scaffold(
        body: PageBody(
          child: EmptyState(
            icon: Icons.menu_book_outlined,
            title: 'Recipe not found',
            message: 'This recipe has no method to show.',
            action: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back'),
            ),
          ),
        ),
      );
    }
    final steps = recipe.steps;
    final last = _step >= steps.length - 1;
    final factor = recipe.baseServings <= 0
        ? 1.0
        : widget.servings / recipe.baseServings;
    final system = controller.settings.units;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  RoundAction(
                    icon: Icons.close_rounded,
                    tooltip: 'Leave cook mode',
                    onPressed: () => Navigator.of(context).pop(),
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
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          '${widget.servings} servings',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Step ${_step + 1} of ${steps.length}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  if (recipe.totalMinutes > 0)
                    MetaChip(
                      icon: Icons.schedule_rounded,
                      label: '${recipe.totalMinutes} min total',
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (_step + 1) / steps.length,
                  minHeight: 8,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SoftCard(
                        padding: const EdgeInsets.all(22),
                        child: Text(
                          steps[_step],
                          style: theme.textTheme.headlineSmall?.copyWith(
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      SectionHeading(
                        title: 'Ingredients',
                        subtitle: 'Tap to tick what you have used.',
                      ),
                      const SizedBox(height: 8),
                      SoftCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < recipe.ingredients.length; i++)
                              _IngredientTick(
                                key: ValueKey('ingredient-$i'),
                                label:
                                    '${controller.ingredientName(recipe.ingredients[i].ingredientId)}'
                                    '${recipe.ingredients[i].optional ? ' (optional)' : ''}',
                                amount: formatQuantity(
                                  recipe.ingredients[i].quantity * factor,
                                  recipe.ingredients[i].unit,
                                ),
                                checked: _checked.contains('$i'),
                                onChanged: (value) => setState(() {
                                  if (value) {
                                    _checked.add('$i');
                                  } else {
                                    _checked.remove('$i');
                                  }
                                }),
                              ),
                          ],
                        ),
                      ),
                      if (recipe.components.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final use in recipe.components)
                              AppPill(
                                icon: Icons.layers_rounded,
                                label:
                                    controller
                                        .componentById[use.componentId]
                                        ?.name ??
                                    use.componentId,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Amounts are in ${system == UnitSystem.us ? 'US customary' : 'metric'} units. Change this in Settings.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_step > 0)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() => _step -= 1),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Back'),
                      ),
                    ),
                  if (_step > 0) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _finished
                          ? null
                          : () {
                              if (last) {
                                _finish();
                              } else {
                                AppHaptics.tap();
                                setState(() => _step += 1);
                              }
                            },
                      icon: Icon(
                        last ? Icons.check_rounded : Icons.arrow_forward_rounded,
                      ),
                      label: Text(last ? 'Finish cooking' : 'Next step'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IngredientTick extends StatelessWidget {
  const _IngredientTick({
    super.key,
    required this.label,
    required this.amount,
    required this.checked,
    required this.onChanged,
  });

  final String label;
  final String amount;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CheckboxListTile(
      value: checked,
      onChanged: (value) => onChanged(value ?? false),
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        label,
        style: theme.textTheme.bodyMedium?.copyWith(
          decoration: checked ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(amount, style: theme.textTheme.bodySmall),
    );
  }
}
