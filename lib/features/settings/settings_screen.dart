import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/ai_service.dart';
import '../../data/database.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';
import 'credits_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final settings = controller.settings;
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

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageBody(
        scrollable: true,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeading(title: 'Look and feel'),
            const SizedBox(height: 8),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'system', label: Text('System')),
                      ButtonSegment(value: 'light', label: Text('Light')),
                      ButtonSegment(value: 'dark', label: Text('Dark')),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (set) => controller.updateSettings(
                      settings.copyWith(themeMode: set.first),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Reduce motion'),
                    subtitle: const Text('Turns off press and page animation.'),
                    value: settings.reduceMotion,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(reduceMotion: v),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeading(title: 'Planning defaults'),
            const SizedBox(height: 8),
            SoftCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Default servings')),
                      ServingStepper(
                        value: settings.defaultServings,
                        onChanged: (v) => controller.updateSettings(
                          settings.copyWith(defaultServings: v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<MealSlot>(
                    initialValue: settings.defaultMealSlot,
                    decoration: const InputDecoration(
                      labelText: 'Discovery slot',
                    ),
                    items: [
                      for (final slot in MealSlot.values)
                        DropdownMenuItem(value: slot, child: Text(slot.label)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      controller.updateSettings(
                        settings.copyWith(defaultMealSlot: v),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use my stock in shopping'),
                    subtitle: const Text(
                      'Subtracts amounts you already have from the list.',
                    ),
                    value: settings.inventoryEnabled,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(inventoryEnabled: v),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeading(
              title: 'Units and food rules',
              subtitle: 'These hide recipes in Discover, Library and AI picks.',
            ),
            const SizedBox(height: 8),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Units')),
                      SegmentedUnitToggle(
                        value: settings.units,
                        onChanged: (value) => controller.updateSettings(
                          settings.copyWith(unitSystem: value.name),
                        ),
                      ),
                    ],
                  ),
                  if (diets.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('Hide these diets', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final diet in diets)
                          FilterChip(
                            label: Text(diet),
                            selected: settings.excludedDiets.contains(diet),
                            onSelected: (on) {
                              final next = {...settings.excludedDiets};
                              if (on) {
                                next.add(diet);
                              } else {
                                next.remove(diet);
                              }
                              controller.updateSettings(
                                settings.copyWith(excludedDiets: next),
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
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final allergen in allergens)
                          FilterChip(
                            label: Text(allergen),
                            selected: settings.excludedAllergens.contains(
                              allergen,
                            ),
                            onSelected: (on) {
                              final next = {...settings.excludedAllergens};
                              if (on) {
                                next.add(allergen);
                              } else {
                                next.remove(allergen);
                              }
                              controller.updateSettings(
                                settings.copyWith(excludedAllergens: next),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeading(
              title: 'Local assistant',
              subtitle:
                  'Optional. Works with LM Studio or Ollama on your network.',
            ),
            const SizedBox(height: 8),
            _AiCard(settings: settings),
            const SizedBox(height: 16),
            SectionHeading(title: 'Your data'),
            const SizedBox(height: 8),
            SoftCard(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.archive_outlined),
                    title: const Text('Export backup'),
                    subtitle: const Text('A JSON file with every table.'),
                    onTap: () => _export(context),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.unarchive_outlined),
                    title: const Text('Restore backup'),
                    subtitle: const Text(
                      'Replaces all local data with the file.',
                    ),
                    onTap: () => _restore(context),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Photo credits'),
                    subtitle: const Text('Licenses for the bundled photos.'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CreditsScreen()),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.library_books_outlined),
                    title: const Text('Recipe catalog'),
                    subtitle: Text(
                      'Version ${controller.catalogVersion} · '
                      '${controller.recipeCount} recipes in the local database',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.manage_search_rounded),
                    title: const Text('Rebuild search index'),
                    subtitle: const Text(
                      'Run this if search misses recipes it should find.',
                    ),
                    onTap: () => _rebuildIndex(context),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.info_outline_rounded),
                    title: const Text('About Dinner Deck'),
                    subtitle: Text(
                      '${controller.recipes.length} recipes · ${controller.ingredients.length} ingredients · offline only',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Dinner Deck keeps all data on this device. It is not a food-safety '
              'certificate. Follow local advice for cooling and storage.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    final controller = AppScope.read(context);
    try {
      final tables = await controller.repository.exportBackup();
      final payload = const JsonEncoder.withIndent('  ').convert({
        'app': 'dinner_deck',
        'format': 1,
        'exported_at': DateTime.now().toIso8601String(),
        'tables': tables,
      });
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/dinner-deck-backup-${DateTime.now().millisecondsSinceEpoch}.json',
      );
      await file.writeAsString(payload);
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save Dinner Deck backup',
        fileName: 'dinner-deck-backup.json',
        mimeType: 'application/json',
        bytes: Uint8List.fromList(utf8.encode(payload)),
      );
      if (!context.mounted) return;
      showToast(
        context,
        saved == null ? 'Backup written to ${file.path}' : 'Backup saved.',
      );
    } catch (error) {
      if (context.mounted) showToast(context, 'Export failed: $error');
    }
  }

  Future<void> _restore(BuildContext context) async {
    final controller = AppScope.read(context);
    // Merge keeps local rows and adds the file. Replace clears first.
    final mode = await showDialog<BackupImportMode>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore a backup'),
        content: const Text(
          'Merge adds rows from the file and keeps what you have. Replace '
          'clears local data first, and cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, BackupImportMode.merge),
            child: const Text('Merge'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, BackupImportMode.replace),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (mode == null) return;
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked.isEmpty) return;
      final text = utf8.decode(await picked.first.readAsBytes());
      final decoded = jsonDecode(text);
      if (decoded is! Map || decoded['tables'] is! Map) {
        throw const FormatException('This file is not a Dinner Deck backup.');
      }
      await controller.restoreBackupJson(text, mode: mode);
      if (!context.mounted) return;
      showToast(
        context,
        'Backup restored (${mode.name}). ${controller.recipeCount} recipes loaded.',
      );
    } catch (error) {
      if (context.mounted) showToast(context, 'Restore failed: $error');
    }
  }

  Future<void> _rebuildIndex(BuildContext context) async {
    final controller = AppScope.read(context);
    try {
      final db = await controller.repository.db.database;
      await AppDatabase.rebuildRecipeFts(db);
      if (!context.mounted) return;
      showToast(context, 'Search index rebuilt.');
    } catch (error) {
      if (context.mounted) showToast(context, 'Rebuild failed: $error');
    }
  }
}

class _AiCard extends StatefulWidget {
  const _AiCard({required this.settings});

  final AppSettings settings;

  @override
  State<_AiCard> createState() => _AiCardState();
}

class _AiCardState extends State<_AiCard> {
  late AiConfig _config = widget.settings.ai;
  late final TextEditingController _base = TextEditingController(
    text: _config.baseUrl,
  );
  late final TextEditingController _model = TextEditingController(
    text: _config.model,
  );
  late final TextEditingController _key = TextEditingController(
    text: _config.apiKey,
  );
  bool _testing = false;
  String? _result;

  @override
  void dispose() {
    _base.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final controller = AppScope.read(context);
    setState(() {
      _testing = true;
      _result = null;
    });
    _config = _config.copyWith(
      baseUrl: _base.text,
      model: _model.text,
      apiKey: _key.text,
    );
    try {
      final models = await const AiService().listModels(_config);
      setState(
        () => _result = models.isEmpty
            ? 'Connected. The server lists no models yet.'
            : 'Connected. Models: ${models.take(5).join(', ')}',
      );
    } catch (error) {
      setState(() => _result = 'Could not connect: $error');
    } finally {
      setState(() => _testing = false);
      await controller.updateSettings(widget.settings.copyWith(ai: _config));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable local assistant'),
            subtitle: const Text(
              'Off by default. Planning never depends on it.',
            ),
            value: _config.enabled,
            onChanged: (v) async {
              _config = _config.copyWith(enabled: v);
              setState(() {});
              await controller.updateSettings(
                widget.settings.copyWith(ai: _config),
              );
            },
          ),
          DropdownButtonFormField<String>(
            initialValue: _config.provider,
            decoration: const InputDecoration(labelText: 'Provider'),
            items: const [
              DropdownMenuItem(value: 'lmstudio', child: Text('LM Studio')),
              DropdownMenuItem(value: 'ollama', child: Text('Ollama')),
            ],
            onChanged: (v) {
              if (v == null) return;
              final defaultUrl = v == 'ollama'
                  ? 'http://127.0.0.1:11434/v1'
                  : 'http://127.0.0.1:1234/v1';
              _base.text = defaultUrl;
              _config = _config.copyWith(provider: v, baseUrl: defaultUrl);
              setState(() {});
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _base,
            decoration: const InputDecoration(labelText: 'Base URL'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _model,
            decoration: const InputDecoration(labelText: 'Model name'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _key,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'API key (optional)'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: _testing ? null : _test,
                icon: _testing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_tethering_rounded, size: 18),
                label: const Text('Test connection'),
              ),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  _config = _config.copyWith(
                    baseUrl: _base.text,
                    model: _model.text,
                    apiKey: _key.text,
                  );
                  await controller.updateSettings(
                    widget.settings.copyWith(ai: _config),
                  );
                  if (context.mounted) {
                    showToast(context, 'Assistant settings saved.');
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
          if (_result != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _result!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
