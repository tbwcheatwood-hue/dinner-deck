import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/engine.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import '../library/recipe_detail_screen.dart';

class WeekScreen extends StatelessWidget {
  const WeekScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final days = List.generate(7, (i) => addDays(controller.weekStart, i));
    final fmt = DateFormat('d MMM');
    final planned = controller.dinnerCount();

    return Scaffold(
      body: SafeArea(
        child: PageBody(
          scrollable: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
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
                          'THE WEEK',
                          style: theme.textTheme.labelMedium?.copyWith(
                            letterSpacing: 2.4,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          'Your dinner plan',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                  RoundAction(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Previous week',
                    onPressed: controller.previousWeek,
                  ),
                  const SizedBox(width: 6),
                  RoundAction(
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Next week',
                    onPressed: controller.nextWeek,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    'Week of ${DateFormat('d MMMM').format(controller.weekStart)}',
                    style: theme.textTheme.titleSmall,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: controller.goToday,
                    child: const Text('Today'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SoftCard(
                color: AppColors.cobalt,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            planned >= controller.targetDinners
                                ? 'Five dinners ready'
                                : '$planned of ${controller.targetDinners} dinners planned',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.cream,
                            ),
                          ),
                        ),
                        Text(
                          '$planned/${controller.targetDinners}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.peach,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (planned / controller.targetDinners).clamp(
                          0.0,
                          1.0,
                        ),
                        minHeight: 7,
                        backgroundColor: Colors.white24,
                        color: AppColors.orange,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.orange,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _autoPlan(context),
                          icon: const Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                          ),
                          label: const Text('Plan my week'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.cream,
                            side: const BorderSide(color: Colors.white38),
                          ),
                          onPressed: controller.loadSampleWeek,
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Signature week'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (controller.mealOrderingIssues.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ErrorNotice(
                    message: controller.mealOrderingIssues.first,
                  ),
                ),
              for (final day in days) ...[
                const SizedBox(height: 10),
                _DaySection(
                  date: day,
                  label: DateFormat('EEEE').format(day),
                  sub: fmt.format(day),
                  isToday: dateOnly(day) == dateOnly(controller.now),
                  meals: controller.mealsOn(day),
                  onAdd: () => _addMeal(context, day),
                  onOpenMeal: (meal) => _mealSheet(context, meal),
                ),
              ],
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addMeal(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add meal'),
      ),
    );
  }

  Future<void> _autoPlan(BuildContext context) async {
    final controller = AppScope.read(context);
    final proposal = PlannerEngine.buildWeekProposal(
      recipes: controller.recipes,
      recipeById: controller.recipeById,
      ingredientById: controller.ingredientById,
      favorites: controller.favorites,
      filters: controller.discoveryFilters.copyWith(mealType: MealSlot.dinner),
      days: controller.targetDinners,
    );
    if (proposal.isEmpty) {
      if (context.mounted) {
        showToast(context, 'No recipes match the current filters.');
      }
      return;
    }
    await controller.applyWeekProposal(proposal);
    if (context.mounted) {
      showToast(context, '${proposal.length} dinners added to this week.');
    }
  }

  Future<void> _addMeal(BuildContext context, DateTime? date) async {
    final controller = AppScope.read(context);
    final titleController = TextEditingController();
    var day = dateOnly(
      date ?? addDays(controller.weekStart, DateTime.now().weekday - 1),
    );
    var slot = controller.settings.defaultMealSlot;
    var kind = MealKind.custom;

    await showAppSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle(
                  title: 'Add a meal',
                  subtitle: 'Keep the plan realistic.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Meal name',
                    hintText: 'Takeaway, leftovers, dinner out…',
                  ),
                ),
                const SizedBox(height: 14),
                Text('Day', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < 7; i++)
                      ChoiceChip(
                        label: Text(
                          DateFormat(
                            'EEE',
                          ).format(addDays(controller.weekStart, i)),
                        ),
                        selected:
                            dateOnly(day) == addDays(controller.weekStart, i),
                        onSelected: (_) => setSheetState(
                          () => day = addDays(controller.weekStart, i),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Slot', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in MealSlot.values)
                      ChoiceChip(
                        label: Text(s.label),
                        selected: slot == s,
                        onSelected: (_) => setSheetState(() => slot = s),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Kind', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final k in const [
                      MealKind.custom,
                      MealKind.restaurant,
                      MealKind.leftover,
                    ])
                      ChoiceChip(
                        label: Text(k.label),
                        selected: kind == k,
                        onSelected: (_) => setSheetState(() => kind = k),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final title = titleController.text.trim();
                      if (title.isEmpty) {
                        showToast(ctx, 'Give the meal a name first.');
                        return;
                      }
                      await controller.addCustomMeal(
                        title: title,
                        date: day,
                        slot: slot,
                        kind: kind,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Add meal'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    titleController.dispose();
  }

  Future<void> _mealSheet(BuildContext context, ScheduledMeal meal) async {
    final controller = AppScope.read(context);
    final current = controller.mealById(meal.id) ?? meal;
    final recipe = current.recipeId == null
        ? null
        : controller.recipeById[current.recipeId];

    await showAppSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final live = controller.mealById(meal.id) ?? current;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SheetTitle(
                  title:
                      live.customTitle ?? controller.recipeTitle(live.recipeId),
                  subtitle:
                      '${DateFormat('EEEE d MMMM').format(live.date)} · ${live.slot.label}',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppPill(
                      icon: Icons.people_rounded,
                      label: '${live.servings} servings',
                    ),
                    AppPill(icon: Icons.flag_rounded, label: live.status.label),
                    AppPill(
                      icon: Icons.category_rounded,
                      label: live.kind.label,
                    ),
                  ],
                ),
                if (recipe != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => RecipeDetailScreen(
                            recipeId: recipe.id,
                            plannable: false,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.menu_book_rounded),
                    label: const Text('Open recipe'),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text('Servings', style: Theme.of(ctx).textTheme.titleSmall),
                    const Spacer(),
                    ServingStepper(
                      value: live.servings,
                      onChanged: (v) async {
                        await controller.changeServings(live.id, v);
                        setSheetState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final status in MealStatus.values)
                      ChoiceChip(
                        label: Text(status.label),
                        selected: live.status == status,
                        onSelected: (_) async {
                          await controller.setMealStatus(live.id, status);
                          setSheetState(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Move to another day',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < 7; i++)
                      ChoiceChip(
                        label: Text(
                          DateFormat(
                            'EEE',
                          ).format(addDays(controller.weekStart, i)),
                        ),
                        selected:
                            dateOnly(live.date) ==
                            addDays(controller.weekStart, i),
                        onSelected: (_) async {
                          await controller.moveMeal(
                            live.id,
                            addDays(controller.weekStart, i),
                          );
                          setSheetState(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await controller.deleteMeal(live.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Remove'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.date,
    required this.label,
    required this.sub,
    required this.isToday,
    required this.meals,
    required this.onAdd,
    required this.onOpenMeal,
  });

  final DateTime date;
  final String label;
  final String sub;
  final bool isToday;
  final List<ScheduledMeal> meals;
  final VoidCallback onAdd;
  final ValueChanged<ScheduledMeal> onOpenMeal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Text(label, style: theme.textTheme.titleMedium),
              const SizedBox(width: 8),
              Text(sub, style: theme.textTheme.bodySmall),
              if (isToday) ...[
                const SizedBox(width: 8),
                AppPill(
                  label: 'Today',
                  compact: true,
                  background: AppColors.orangeSoft,
                  foreground: AppColors.orangeDeep,
                ),
              ],
              const Spacer(),
              IconButton(
                tooltip: 'Add meal to $label',
                onPressed: onAdd,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 21),
              ),
            ],
          ),
        ),
        if (meals.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'No meal planned yet.',
              style: theme.textTheme.bodySmall,
            ),
          )
        else
          for (final meal in meals)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.all(12),
                onTap: () => onOpenMeal(meal),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 58,
                        height: 58,
                        child: meal.recipeId == null
                            ? Container(
                                color: theme.colorScheme.secondaryContainer,
                                child: Icon(
                                  meal.kind == MealKind.restaurant
                                      ? Icons.storefront_rounded
                                      : meal.kind == MealKind.leftover
                                      ? Icons.replay_rounded
                                      : Icons.edit_note_rounded,
                                  color: theme.colorScheme.secondary,
                                ),
                              )
                            : RecipeImage(
                                path:
                                    controller
                                        .recipeById[meal.recipeId]
                                        ?.imageAsset ??
                                    '',
                                cacheWidth: 200,
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            meal.customTitle ??
                                controller.recipeTitle(meal.recipeId),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${meal.slot.label} · ${meal.servings} servings · ${meal.status.label}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
