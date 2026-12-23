import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../ui/widgets.dart';

/// Scan a product barcode and return the matching ingredient id.
///
/// The sheet always offers a name search, so it still works when the camera is
/// missing or no permission is given. It returns null when the user closes it
/// without a pick.
Future<String?> showBarcodeScanSheet(
  BuildContext context, {
  required List<Ingredient> ingredients,
}) {
  return showAppSheet<String>(
    context: context,
    builder: (_) => _BarcodeScanSheet(ingredients: ingredients),
  );
}

class _BarcodeScanSheet extends StatefulWidget {
  const _BarcodeScanSheet({required this.ingredients});

  final List<Ingredient> ingredients;

  @override
  State<_BarcodeScanSheet> createState() => _BarcodeScanSheetState();
}

class _BarcodeScanSheetState extends State<_BarcodeScanSheet> {
  late final MobileScannerController _scanner;
  late final Map<String, Ingredient> _byBarcode;
  final TextEditingController _search = TextEditingController();

  String? _lastUnknown;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _scanner = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
    _byBarcode = {
      for (final ingredient in widget.ingredients)
        if (ingredient.barcode != null && ingredient.barcode!.isNotEmpty)
          ingredient.barcode!: ingredient,
    };
  }

  @override
  void dispose() {
    _scanner.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_resolved) return;
    final value = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstOrNull;
    if (value == null || value.isEmpty) return;
    final match = _byBarcode[value];
    if (match != null) {
      _resolved = true;
      AppHaptics.tap();
      Navigator.of(context).pop(match.id);
      return;
    }
    if (_lastUnknown != value) {
      setState(() => _lastUnknown = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final matches = query.isEmpty
        ? const <Ingredient>[]
        : widget.ingredients
              .where(
                (i) =>
                    i.name.toLowerCase().contains(query) ||
                    i.aliases.any((a) => a.toLowerCase().contains(query)),
              )
              .take(6)
              .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetTitle(
              title: 'Scan a barcode',
              subtitle: 'Match a packet to an ingredient in your pantry.',
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 240,
                width: double.infinity,
                child: MobileScanner(
                  controller: _scanner,
                  onDetect: _onDetect,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _lastUnknown == null
                  ? '${_byBarcode.length} ingredients have a saved barcode.'
                  : 'No ingredient uses barcode $_lastUnknown. Try another packet or search by name.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: _lastUnknown == null
                    ? theme.colorScheme.onSurfaceVariant
                    : AppColors.orangeDeep,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Or type the ingredient name',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 6),
            for (final ingredient in matches)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.local_grocery_store_outlined),
                title: Text(ingredient.name),
                subtitle: Text(
                  'adds one ${ingredient.canonicalUnit.symbol}',
                  style: theme.textTheme.bodySmall,
                ),
                onTap: () => Navigator.of(context).pop(ingredient.id),
              ),
          ],
        ),
      ),
    );
  }
}
