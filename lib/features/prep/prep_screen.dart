import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import 'prep_session_screen.dart';

class PrepScreen extends StatelessWidget {
  const PrepScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final proposal = controller.prepProposal;
    final sessions = controller.sessions;

    return Scaffold(
      backgroundColor: PrepPalette.background,
      body: SafeArea(
        child: PageBody(
          scrollable: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PREP',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 2.4,
                  fontWeight: FontWeight.w800,
                  color: PrepPalette.sage,
                ),
              ),
              Text(
                'Cook once. Eat well.',
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium?.copyWith(color: PrepPalette.ink),
              ),
              const SizedBox(height: 4),
              Text(
                'Dinner Deck groups shared components and spreads them across your equipment.',
                style: TextStyle(color: PrepPalette.muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              if (proposal.isEmpty && sessions.isEmpty)
                _EmptyPrepCard()
              else if (!proposal.isEmpty)
                _ProposalCard(proposal: proposal, sessions: sessions),
              if (controller.prepWarnings.isNotEmpty) ...[
                const SizedBox(height: 14),
                for (final warning in controller.prepWarnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: PrepPalette.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: PrepPalette.warning),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: PrepPalette.warning,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              warning,
                              style: const TextStyle(
                                color: PrepPalette.cream,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              Text(
                'Prep sessions',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: PrepPalette.ink),
              ),
              const SizedBox(height: 10),
              if (sessions.isEmpty)
                Text(
                  'Accept the proposal above to create your first session.',
                  style: TextStyle(color: PrepPalette.muted),
                )
              else
                for (final session in sessions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _SessionCard(session: session),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyPrepCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: PrepPalette.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.restaurant_menu_rounded,
            color: PrepPalette.peach,
            size: 30,
          ),
          const SizedBox(height: 10),
          Text(
            'No shared prep yet',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(color: PrepPalette.ink),
          ),
          const SizedBox(height: 4),
          Text(
            'Plan dinners that share chicken, roasted vegetables or grains. '
            'Dinner Deck will propose a Sunday prep session.',
            style: TextStyle(color: PrepPalette.muted, height: 1.4),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () => controller.setTab(1),
            icon: const Icon(
              Icons.calendar_month_rounded,
              color: PrepPalette.sage,
            ),
            label: const Text(
              'Open the week planner',
              style: TextStyle(color: PrepPalette.sage),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProposalCard extends StatelessWidget {
  const _ProposalCard({required this.proposal, required this.sessions});

  final PrepProposal proposal;
  final List<PrepSession> sessions;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final completed = sessions
        .where((s) => s.status == PrepStatus.completed)
        .any((s) => dateOnly(s.date) == dateOnly(proposal.date));
    final existing = sessions
        .where((s) => dateOnly(s.date) == dateOnly(proposal.date))
        .toList();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [PrepPalette.card, PrepPalette.cardAlt],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: PrepPalette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: PrepPalette.sageDeep,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  DateFormat('EEE d MMM').format(proposal.date),
                  style: const TextStyle(
                    color: PrepPalette.cream,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${proposal.tasks.length} tasks · ${proposal.totalMinutes} min',
                style: const TextStyle(color: PrepPalette.muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            proposal.title,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(color: PrepPalette.ink),
          ),
          const SizedBox(height: 4),
          Text(
            'Covers ${proposal.mealCount} planned meals.',
            style: const TextStyle(color: PrepPalette.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in proposal.componentIds)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: PrepPalette.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: PrepPalette.line),
                  ),
                  child: Text(
                    controller.componentById[id]?.name ?? id,
                    style: const TextStyle(
                      color: PrepPalette.cream,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          for (final task in proposal.tasks.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: PrepPalette.sage,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      task.name,
                      style: const TextStyle(
                        color: PrepPalette.cream,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    '${task.durationMinutes} min',
                    style: const TextStyle(
                      color: PrepPalette.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (existing.isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: PrepPalette.cream,
                  side: const BorderSide(color: PrepPalette.line),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        PrepSessionScreen(sessionId: existing.first.id),
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  completed ? 'Review this session' : 'Open this prep session',
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: PrepPalette.sage,
                  foregroundColor: PrepPalette.background,
                ),
                onPressed: () async {
                  final session = await controller.createPrepSession(proposal);
                  if (!context.mounted || session == null) return;
                  showToast(
                    context,
                    'Prep session created for ${session.title}.',
                  );
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PrepSessionScreen(sessionId: session.id),
                    ),
                  );
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Accept prep plan'),
              ),
            ),
        ],
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});

  final PrepSession session;

  @override
  Widget build(BuildContext context) {
    final done = session.tasks.where((t) => t.status == 'done').length;
    final statusLabel = switch (session.status) {
      PrepStatus.completed => 'Completed',
      PrepStatus.inProgress => 'In progress',
      PrepStatus.planned => 'Planned',
      PrepStatus.draft => 'Draft',
    };
    return PressableScale(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PrepSessionScreen(sessionId: session.id),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PrepPalette.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PrepPalette.line),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: PrepPalette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                session.status == PrepStatus.completed
                    ? Icons.task_alt_rounded
                    : Icons.kitchen_rounded,
                color: PrepPalette.sage,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.title,
                    style: const TextStyle(
                      color: PrepPalette.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${DateFormat('EEE d MMM').format(session.date)} · $done/${session.tasks.length} tasks · $statusLabel',
                    style: const TextStyle(
                      color: PrepPalette.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: PrepPalette.muted),
          ],
        ),
      ),
    );
  }
}
