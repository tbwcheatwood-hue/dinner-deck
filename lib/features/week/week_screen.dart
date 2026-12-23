import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/engine.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import '../library/recipe_detail_screen.dart';
import 'qr_share_sheet.dart';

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
              if (controller.meals.isNotEmpty) ...[
                _WeekSummaryCard(controller: controller),
                const SizedBox(height: 10),
              ],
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
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => _saveTemplate(context),
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text('Save as template'),
                  ),
                  TextButton.icon(
                    onPressed: () => _openTemplates(context),
                    icon: const Icon(Icons.collections_bookmark_outlined, size: 18),
                    label: const Text('Templates'),
                  ),
                  TextButton.icon(
                    onPressed: () => showAppSheet<void>(
                      context: context,
                      builder: (_) => WeekQrSheet(controller: controller),
                    ),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: const Text('Share week'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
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
                if (live.recipeId != null && !live.isLeftover) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _planLeftover(ctx, live),
                          icon: const Icon(Icons.replay_rounded, size: 18),
                          label: const Text('Leftover night'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _deduct(ctx, live),
                          icon: const Icon(
                            Icons.inventory_2_outlined,
                            size: 18,
                          ),
                          label: const Text('Deduct stock'),
                        ),
                      ),
                    ],
                  ),
                ],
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

  Future<void> _saveTemplate(BuildContext context) async {
    final controller = AppScope.read(context);
    if (controller.meals.isEmpty) {
      showToast(context, 'Plan at least one meal first.');
      return;
    }
    final name = TextEditingController();
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save this week as a template'),
        content: TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Template name',
            hintText: 'Busy week',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) {
      await controller.saveWeekTemplate(name.text);
      if (context.mounted) {
        showToast(
          context,
          name.text.trim().isEmpty
              ? 'Give the template a name to save it.'
              : 'Template saved.',
        );
      }
    }
    name.dispose();
  }

  void _openTemplates(BuildContext context) {
    showAppSheet<void>(
      context: context,
      builder: (_) => _TemplatesSheet(
        controller: AppScope.read(context),
        targetWeek: AppScope.read(context).weekStart,
      ),
    );
  }

  /// Adds a leftover night that points at the cooked meal.
  Future<void> _planLeftover(BuildContext context, ScheduledMeal meal) async {
    final controller = AppScope.read(context);
    var day = dateOnly(addDays(meal.date, 1));
    final picked = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Plan a leftover night'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Pick the day that reuses this meal.'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < 7; i++)
                    ChoiceChip(
                      label: Text(
                        DateFormat('EEE').format(
                          addDays(controller.weekStart, i),
                        ),
                      ),
                      selected:
                          dateOnly(day) == addDays(controller.weekStart, i),
                      onSelected: (_) => setDialogState(
                        () => day = addDays(controller.weekStart, i),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add leftover night'),
            ),
          ],
        ),
      ),
    );
    if (picked != true) return;
    await controller.planLeftoverNight(meal.id, day, meal.slot);
    if (context.mounted) {
      showToast(
        context,
        'Leftover night added on ${DateFormat('EEEE').format(day)}.',
      );
    }
  }

  Future<void> _deduct(BuildContext context, ScheduledMeal meal) async {
    final controller = AppScope.read(context);
    final error = await controller.deductMealIngredients(meal.id);
    if (!context.mounted) return;
    showToast(
      context,
      error ?? 'Ingredients for this meal were taken from your stock.',
    );
  }
}

/// Nutrition, cost and prep load for the planned week.
class _WeekSummaryCard extends StatelessWidget {
  const _WeekSummaryCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cost = controller.weekCost;
    return SectionCard(
      title: 'This week at a glance',
      subtitle:
          '${controller.meals.length} meals · ${controller.totalPrepMinutes} min prep',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NutritionBadges(
            nutrition: controller.weekNutrition,
            showCost: false,
          ),
          if (cost != null) ...[
            const SizedBox(height: 8),
            Text(
              'Estimated shopping cost: ~\$${cost.toStringAsFixed(0)}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Lists saved week templates and applies one to the shown week.
class _TemplatesSheet extends StatefulWidget {
  const _TemplatesSheet({required this.controller, required this.targetWeek});

  final AppController controller;
  final DateTime targetWeek;

  @override
  State<_TemplatesSheet> createState() => _TemplatesSheetState();
}

class _TemplatesSheetState extends State<_TemplatesSheet> {
  late Future<List<WeekTemplate>> _templates = widget.controller
      .loadWeekTemplates();

  Future<void> _apply(WeekTemplate template) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Apply “${template.name}”?'),
        content: const Text(
          'Future meals in this week are replaced. Cooked and past meals stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.controller.applyWeekTemplate(template.id, widget.targetWeek);
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _delete(WeekTemplate template) async {
    await widget.controller.deleteWeekTemplate(template.id);
    if (!mounted) return;
    setState(() => _templates = widget.controller.loadWeekTemplates());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SheetTitle(
            title: 'Week templates',
            subtitle: 'Reuse a week you liked.',
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<WeekTemplate>>(
            future: _templates,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final templates = snapshot.data ?? const <WeekTemplate>[];
              if (templates.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'No templates yet. Save a week first.',
                    style: theme.textTheme.bodySmall,
                  ),
                );
              }
              return Column(
                children: [
                  for (final template in templates)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.collections_bookmark_outlined),
                      title: Text(template.name),
                      subtitle: Text(template.description),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Delete template',
                            onPressed: () => _delete(template),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                          TextButton(
                            onPressed: () => _apply(template),
                            child: const Text('Apply'),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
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
