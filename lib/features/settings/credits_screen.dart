import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/widgets.dart';

class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  List<Map<String, dynamic>>? _credits;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/credits/photo_credits.json',
      );
      final decoded = jsonDecode(raw);
      final list = decoded is Map
          ? decoded.values
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      list.sort((a, b) => (a['file'] ?? '').compareTo(b['file'] ?? ''));
      if (mounted) setState(() => _credits = list);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Photo credits')),
      body: PageBody(
        scrollable: true,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: _error != null
            ? EmptyState(
                icon: Icons.broken_image_outlined,
                title: 'Credits unavailable',
                message: _error!,
              )
            : _credits == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All photos come from Wikimedia Commons. Each file is used '
                    'under the license shown. Follow the link for the original.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  for (final credit in _credits!)
                    SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (credit['file'] ?? '').toString().split('/').last,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${credit['title'] ?? ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${credit['author'] ?? 'Unknown'} · ${credit['license'] ?? ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                          if ((credit['page'] ?? '').toString().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: SelectableText(
                                credit['page'].toString(),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Recipe text and photos are separate works. Recipe wording '
                    'is original to Dinner Deck.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
      ),
    );
  }
}
