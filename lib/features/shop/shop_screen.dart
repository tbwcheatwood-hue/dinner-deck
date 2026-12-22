import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';

class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final lines = controller.shoppingLines;
    final checked = lines.where((l) => l.checked).length;
    final categories = <String, List<ShoppingLine>>{};
    for (final line in lines) {
      categories.putIfAbsent(line.category, () => []).add(line);
    }
    final names = categories.keys.toList()..sort();

    return Scaffold(
      body: SafeArea(
        child: PageBody(
          scrollable: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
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
                          'SHOP',
                          style: theme.textTheme.labelMedium?.copyWith(
                            letterSpacing: 2.4,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          'One list for the week',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                  RoundAction(
                    icon: Icons.copy_rounded,
                    tooltip: 'Copy list',
                    onPressed: () async {
                      final text = lines
                          .map(
                            (l) =>
                                '${l.checked ? 'x' : '-'} ${formatQuantity(l.quantity, l.unit)} ${l.name}',
                          )
                          .join('\n');
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) {
                        showToast(context, 'Shopping list copied.');
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  RoundAction(
                    icon: Icons.add_rounded,
                    tooltip: 'Add an item',
                    onPressed: () => _addManual(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                lines.isEmpty
                    ? 'Plan some dinners and the list builds itself.'
                    : '$checked of ${lines.length} items checked',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: lines.isEmpty ? 0 : checked / lines.length,
                  minHeight: 7,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  color: AppColors.green,
                ),
              ),
              const SizedBox(height: 16),
              if (lines.isEmpty)
                EmptyState(
                  icon: Icons.shopping_basket_outlined,
                  title: 'Your list is empty',
                  message:
                      'Add dinners to the week. Ingredients merge across recipes, and shared prep is counted once.',
                  action: FilledButton(
                    onPressed: () => controller.setTab(0),
                    child: const Text('Find dinners'),
                  ),
                )
              else
                for (final category in names) ...[
                  SectionHeading(
                    title: _titleCase(category),
                    subtitle: '${categories[category]!.length} items',
                    padding: const EdgeInsets.only(top: 8, bottom: 6),
                  ),
                  for (final line in categories[category]!)
                    _ShoppingRow(line: line),
                ],
            ],
          ),
        ),
      ),
    );
  }

  static String _titleCase(String value) =>
      value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

  Future<void> _addManual(BuildContext context) async {
    final controller = AppScope.read(context);
    final name = TextEditingController();
    final qty = TextEditingController(text: '1');
    var unit = QuantityUnit.piece;
    var category = 'other';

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetTitle(
                title: 'Add to the list',
                subtitle: 'Extras appear alongside generated items.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Item'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: qty,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Quantity'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<QuantityUnit>(
                      initialValue: unit,
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: [
                        for (final u in QuantityUnit.values)
                          DropdownMenuItem(value: u, child: Text(u.label)),
                      ],
                      onChanged: (v) => setSheetState(() => unit = v ?? unit),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final c in const [
                    'produce',
                    'proteins',
                    'dairy',
                    'pantry',
                    'dry goods',
                    'bakery',
                    'frozen',
                    'other',
                  ])
                    DropdownMenuItem(value: c, child: Text(_titleCase(c))),
                ],
                onChanged: (v) => setSheetState(() => category = v ?? category),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final title = name.text.trim();
                    final amount = double.tryParse(
                      qty.text.replaceAll(',', '.'),
                    );
                    if (title.isEmpty || amount == null || amount <= 0) {
                      showToast(ctx, 'Enter a name and a positive quantity.');
                      return;
                    }
                    await controller.addManualShoppingItem(
                      name: title,
                      quantity: amount,
                      unit: unit,
                      category: category,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Add item'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    name.dispose();
    qty.dispose();
  }
}

class _ShoppingRow extends StatelessWidget {
  const _ShoppingRow({required this.line});

  final ShoppingLine line;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    return Opacity(
      opacity: line.checked ? 0.55 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: BorderRadius.circular(16),
        ),
        child: CheckboxListTile(
          value: line.checked,
          onChanged: line.itemId == null
              ? null
              : (v) => controller.toggleShoppingItem(line.itemId!, v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          title: Text(
            line.name,
            style: theme.textTheme.titleSmall?.copyWith(
              decoration: line.checked ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: Text(
            [
              formatQuantity(line.quantity, line.unit),
              if (line.packageSuggestion != null) line.packageSuggestion!,
              if (line.fromInventory > 0)
                'using ${formatQuantity(line.fromInventory, line.unit)} in stock',
              if (line.note.isNotEmpty) line.note,
              if (line.manual) 'added by you',
            ].join(' · '),
          ),
          secondary: line.manual && line.itemId != null
              ? IconButton(
                  tooltip: 'Delete item',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => controller.deleteShoppingItem(line.itemId!),
                )
              : null,
        ),
      ),
    );
  }
}
