import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../state/app_controller.dart';
import '../../ui/widgets.dart';

/// The week as short text, for a QR code and for sharing.
String weekShareText(AppController controller) {
  final fmt = DateFormat('EEE d MMM');
  final lines = <String>[
    'Dinner Deck: week of ${DateFormat('d MMMM').format(controller.weekStart)}',
  ];
  final meals = [...controller.meals]
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.sortOrder.compareTo(b.sortOrder);
    });
  for (final meal in meals) {
    final title = meal.customTitle ?? controller.recipeTitle(meal.recipeId);
    lines.add(
      '${fmt.format(meal.date)}: $title '
      '(${meal.servings} servings${meal.isLeftover ? ', leftovers' : ''})',
    );
  }
  if (meals.isEmpty) lines.add('No meals planned yet.');
  return lines.join('\n');
}

/// Shows the week as a QR code and a share button.
class WeekQrSheet extends StatelessWidget {
  const WeekQrSheet({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = weekShareText(controller);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(
              title: 'Share this week',
              subtitle: 'Scan the code or send the text to your household.',
            ),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: QrImageView(
                  data: text,
                  version: QrVersions.auto,
                  size: 220,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF14224A),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF14224A),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SelectableText(
              text,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                SharePlus.instance.share(
                  ShareParams(
                    text: text,
                    subject: 'Dinner Deck week plan',
                    title: 'Dinner Deck week',
                  ),
                );
              },
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Share the plan'),
            ),
          ],
        ),
      ),
    );
  }
}
