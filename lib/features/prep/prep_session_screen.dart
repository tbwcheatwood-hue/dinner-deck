import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';

class PrepSessionScreen extends StatelessWidget {
  const PrepSessionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final session = controller.sessions
        .where((s) => s.id == sessionId)
        .firstOrNull;
    return Scaffold(
      backgroundColor: PrepPalette.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: PrepPalette.ink,
        titleTextStyle: const TextStyle(
          color: PrepPalette.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        title: Text(session?.title ?? 'Prep session'),
      ),
      body: session == null
          ? const Center(
              child: Text(
                'This session is not available.',
                style: TextStyle(color: PrepPalette.muted),
              ),
            )
          : _SessionBody(session: session),
    );
  }
}

class _SessionBody extends StatelessWidget {
  const _SessionBody({required this.session});

  final PrepSession session;

  @override
  Widget build(BuildContext context) {
    final done = session.tasks.where((t) => t.status == 'done').length;
    final canComplete = session.status != PrepStatus.completed;
    return SafeArea(
      child: PageBody(
        scrollable: true,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: PrepPalette.card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${done} of ${session.tasks.length} tasks done',
                    style: const TextStyle(
                      color: PrepPalette.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: session.tasks.isEmpty
                          ? 0
                          : done / session.tasks.length,
                      minHeight: 7,
                      backgroundColor: PrepPalette.surface,
                      color: PrepPalette.sage,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Work in the order below. Equipment stays free because tasks are scheduled around it.',
                    style: const TextStyle(
                      color: PrepPalette.muted,
                      height: 1.4,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final task in session.tasks)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _TaskCard(session: session, task: task),
              ),
            const SizedBox(height: 8),
            if (canComplete)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: PrepPalette.sage,
                    foregroundColor: PrepPalette.background,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => _complete(context, session),
                  icon: const Icon(Icons.done_all_rounded),
                  label: const Text('Complete prep session'),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: PrepPalette.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: PrepPalette.sageDeep),
                ),
                child: const Text(
                  'This session is complete. Leftovers are in the Fridge tab.',
                  style: TextStyle(color: PrepPalette.cream),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _complete(BuildContext context, PrepSession session) async {
    final controller = AppScope.read(context);
    final yields = <String, double>{
      for (final task in session.tasks)
        task.id: task.actualYield ?? task.plannedYield,
    };
    final notes = <String, String>{};
    var storage = 'fridge';
    var shelfLife = 4;

    await showAppSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            24 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SheetTitle(
                  title: 'Finish prep',
                  subtitle:
                      'Enter what you actually made. Shortfalls stay visible.',
                ),
                const SizedBox(height: 14),
                for (final task in session.tasks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.name,
                                style: Theme.of(ctx).textTheme.titleSmall,
                              ),
                              Text(
                                'Planned ${formatQuantity(task.plannedYield, task.unit)}',
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 96,
                          child: TextFormField(
                            initialValue: formatNumber(yields[task.id] ?? 0),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(isDense: true),
                            onChanged: (v) => yields[task.id] =
                                double.tryParse(v.replaceAll(',', '.')) ?? 0,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          task.unit.symbol,
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                Text('Storage', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final option in const ['fridge', 'freezer'])
                      ChoiceChip(
                        label: Text(option),
                        selected: storage == option,
                        onSelected: (_) =>
                            setSheetState(() => storage = option),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Estimated shelf life: $shelfLife days',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                Slider(
                  value: shelfLife.toDouble(),
                  min: 1,
                  max: 7,
                  divisions: 6,
                  onChanged: (v) => setSheetState(() => shelfLife = v.round()),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Shelf life is an estimate, based on USDA guidance. It is not a safety guarantee.',
                  style: TextStyle(fontSize: 11),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final result = await controller.completePrep(
                        session: session,
                        actualYields: yields,
                        storageNotes: notes,
                        storage: storage,
                        estimatedShelfLifeDays: shelfLife,
                      );
                      if (!context.mounted) return;
                      await showDialog<void>(
                        context: context,
                        builder: (dctx) => AlertDialog(
                          title: Text(
                            result.alreadyCompleted
                                ? 'Already completed'
                                : 'Prep complete',
                          ),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                result.alreadyCompleted
                                    ? 'This session was completed before. No duplicate lots were made.'
                                    : '${result.allocations.length} meal portions are allocated. Leftovers are tracked in the Fridge tab.',
                              ),
                              if (result.conflicts.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                for (final conflict in result.conflicts)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text(
                                      '• ${conflict.message}',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Open the Week tab to shrink those meal servings or swap a recipe.',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () => Navigator.pop(dctx),
                              child: const Text('OK'),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Save and allocate'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatefulWidget {
  const _TaskCard({required this.session, required this.task});

  final PrepSession session;
  final PrepTask task;

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> {
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final task =
        controller.sessions
            .where((s) => s.id == widget.session.id)
            .firstOrNull
            ?.tasks
            .where((t) => t.id == widget.task.id)
            .firstOrNull ??
        widget.task;
    final component = controller.componentById[task.componentId];
    final done = task.status == 'done';
    final remaining = task.timerEnd == null
        ? null
        : task.timerEnd!.difference(DateTime.now());
    final running = remaining != null && remaining.inSeconds > 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: done ? PrepPalette.surface : PrepPalette.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PrepPalette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.name,
                  style: TextStyle(
                    color: PrepPalette.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              Text(
                '${task.durationMinutes} min',
                style: const TextStyle(color: PrepPalette.muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Plan ${formatQuantity(task.plannedYield, task.unit)}'
            '${task.actualYield == null ? '' : ' · actual ${formatQuantity(task.actualYield!, task.unit)}'}'
            ' · starts +${task.scheduledStartMinutes} min',
            style: const TextStyle(color: PrepPalette.muted, fontSize: 12),
          ),
          if (component != null) ...[
            const SizedBox(height: 8),
            Text(
              component.description,
              style: const TextStyle(
                color: PrepPalette.cream,
                fontSize: 13,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            for (final step in component.steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('· ', style: TextStyle(color: PrepPalette.sage)),
                    Expanded(
                      child: Text(
                        step,
                        style: const TextStyle(
                          color: PrepPalette.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (component.storageGuidance.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  component.storageGuidance,
                  style: const TextStyle(
                    color: PrepPalette.sage,
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: PrepPalette.cream,
                  side: const BorderSide(color: PrepPalette.line),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () async {
                  final end = DateTime.now().add(
                    Duration(minutes: task.durationMinutes),
                  );
                  await controller.updateTask(task.copyWith(timerEnd: end));
                  _ticker?.cancel();
                  _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
                    if (!mounted) return;
                    if (DateTime.now().isAfter(end)) {
                      _ticker?.cancel();
                      HapticFeedback.mediumImpact();
                    }
                    setState(() {});
                  });
                  setState(() {});
                },
                icon: const Icon(Icons.timer_outlined, size: 16),
                label: Text(
                  running
                      ? '${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}'
                      : 'Start timer',
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: PrepPalette.sage,
                  side: const BorderSide(color: PrepPalette.sageDeep),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _logYield(context, task),
                icon: const Icon(Icons.scale_rounded, size: 16),
                label: const Text('Actual yield'),
              ),
              if (!done)
                TextButton.icon(
                  onPressed: () async {
                    await controller.updateTask(task.copyWith(status: 'done'));
                  },
                  icon: const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: PrepPalette.sage,
                  ),
                  label: const Text(
                    'Mark done',
                    style: TextStyle(color: PrepPalette.sage),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _logYield(BuildContext context, PrepTask task) async {
    final controller = AppScope.read(context);
    final field = TextEditingController(
      text: formatNumber(task.actualYield ?? task.plannedYield),
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(task.name),
        content: TextField(
          controller: field,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Actual ${task.unit.label}'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final value = double.tryParse(field.text.replaceAll(',', '.'));
              if (value == null || value < 0) return;
              await controller.updateTask(task.copyWith(actualYield: value));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    field.dispose();
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
