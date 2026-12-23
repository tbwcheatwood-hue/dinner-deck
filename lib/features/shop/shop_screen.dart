import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  Future<Map<String, StoreAisle>>? _aisles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load the aisle order once. It changes only through the editor.
    _aisles ??= AppScope.of(context).loadStoreAisles();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final lines = controller.shoppingLines;
    final checked = lines.where((l) => l.checked).toList();
    final open = lines.where((l) => !l.checked).toList();
    final cost = open.fold<double>(0, (sum, l) => sum + (l.estCost ?? 0));

    return Scaffold(
      body: SafeArea(
        child: PageBody(
          scrollable: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          child: FutureBuilder<Map<String, StoreAisle>>(
            future: _aisles,
            builder: (context, snapshot) {
              final aisles = snapshot.data ?? const <String, StoreAisle>{};
              final groups = _groupLines(lines, aisles);
              return Column(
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
                        icon: Icons.qr_code_2_rounded,
                        tooltip: 'Show list as a QR code',
                        onPressed: () => _showQr(context, open),
                      ),
                      const SizedBox(width: 8),
                      RoundAction(
                        icon: Icons.add_rounded,
                        tooltip: 'Add an item',
                        onPressed: () => _addManual(context),
                      ),
                      const SizedBox(width: 4),
                      PopupMenuButton<String>(
                        tooltip: 'More actions',
                        onSelected: (value) async {
                          if (value == 'copy') {
                            await _copy(context, lines);
                          } else if (value == 'aisles') {
                            await _editAisles(context, aisles);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'copy',
                            child: Text('Copy list'),
                          ),
                          PopupMenuItem(
                            value: 'aisles',
                            child: Text('Store aisle order'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    lines.isEmpty
                        ? 'Plan some dinners and the list builds itself.'
                        : '${checked.length} of ${lines.length} items checked · '
                              '${open.length} left',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: lines.isEmpty ? 0 : checked.length / lines.length,
                      minHeight: 7,
                      backgroundColor: theme.colorScheme.surfaceContainerHighest,
                      color: AppColors.green,
                    ),
                  ),
                  const SizedBox(height: 14),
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
                  else ...[
                    _SummaryCard(
                      openCount: open.length,
                      totalCost: cost,
                      checkedCount: checked.length,
                      onCheckout: () => _checkout(context),
                    ),
                    const SizedBox(height: 8),
                    for (final group in groups) ...[
                      SectionHeading(
                        title: group.name,
                        subtitle:
                            '${group.lines.length} item${group.lines.length == 1 ? '' : 's'}'
                            '${group.cost > 0 ? ' · ~\$${group.cost.toStringAsFixed(2)}' : ''}',
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                      ),
                      for (final line in group.lines) _ShoppingRow(line: line),
                    ],
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Group lines by aisle, in the saved store order. Checked items sit at the
  /// end of their aisle so the next thing to pick is always on top.
  static List<_AisleGroup> _groupLines(
    List<ShoppingLine> lines,
    Map<String, StoreAisle> aisles,
  ) {
    final byCategory = <String, List<ShoppingLine>>{};
    for (final line in lines) {
      byCategory.putIfAbsent(line.category, () => []).add(line);
    }
    int aisleIndex(ShoppingLine line) =>
        aisles[line.category]?.sortOrder ??
        line.aisleOrder ??
        500;
    final categories = byCategory.keys.toList()
      ..sort((a, b) {
        final orderA = aisleIndex(byCategory[a]!.first);
        final orderB = aisleIndex(byCategory[b]!.first);
        if (orderA != orderB) return orderA.compareTo(orderB);
        return _titleCase(a).compareTo(_titleCase(b));
      });
    return [
      for (final category in categories)
        _AisleGroup(
          name: aisles[category]?.displayName ?? _titleCase(category),
          lines: byCategory[category]!
            ..sort((a, b) {
              if (a.checked != b.checked) return a.checked ? 1 : -1;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            }),
          cost: byCategory[category]!
              .where((l) => !l.checked)
              .fold<double>(0, (sum, l) => sum + (l.estCost ?? 0)),
        ),
    ];
  }

  Future<void> _checkout(BuildContext context) async {
    final controller = AppScope.read(context);
    final moved = await controller.checkoutShoppingItemsToInventory();
    if (!context.mounted) return;
    showToast(
      context,
      moved == 0
          ? 'Check the items you bought first.'
          : '$moved item${moved == 1 ? '' : 's'} moved to the fridge.',
    );
  }

  Future<void> _copy(BuildContext context, List<ShoppingLine> lines) async {
    final text = lines
        .map(
          (l) =>
              '${l.checked ? 'x' : '-'} ${formatQuantity(l.quantity, l.unit)} ${l.name}',
        )
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showToast(context, 'Shopping list copied.');
  }

  Future<void> _showQr(BuildContext context, List<ShoppingLine> open) async {
    final text = open.isEmpty
        ? 'Dinner Deck shopping list is empty.'
        : [
            'Dinner Deck shopping list',
            for (final line in open)
              '${formatQuantity(line.quantity, line.unit)} ${line.name}',
          ].join('\n');
    await showAppSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(
              title: 'Your list as a QR code',
              subtitle:
                  '${open.length} item${open.length == 1 ? '' : 's'} left. Show it to a friend or scan it on another phone.',
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: QrImageView(
                data: text,
                size: 220,
                // The list can be long, so let the encoder pick the version.
                version: QrVersions.auto,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (ctx.mounted) showToast(ctx, 'List copied.');
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy the same list as text'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editAisles(
    BuildContext context,
    Map<String, StoreAisle> aisles,
  ) async {
    final controller = AppScope.read(context);
    final order = await showAppSheet<List<StoreAisle>>(
      context: context,
      builder: (_) => _AisleEditor(
        aisles: aisles.values.toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      ),
    );
    if (order == null) return;
    await controller.saveStoreAisles(order);
    if (!context.mounted) return;
    setState(() => _aisles = controller.loadStoreAisles());
    if (context.mounted) showToast(context, 'Store order saved.');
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

class _AisleGroup {
  const _AisleGroup({
    required this.name,
    required this.lines,
    required this.cost,
  });

  final String name;
  final List<ShoppingLine> lines;
  final double cost;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.openCount,
    required this.totalCost,
    required this.checkedCount,
    required this.onCheckout,
  });

  final int openCount;
  final double totalCost;
  final int checkedCount;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                '$openCount item${openCount == 1 ? '' : 's'} left',
                style: theme.textTheme.titleSmall,
              ),
              const Spacer(),
              if (totalCost > 0)
                AppPill(
                  label: '~\$${totalCost.toStringAsFixed(2)}',
                  icon: Icons.payments_outlined,
                ),
            ],
          ),
          if (totalCost > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Estimated from package prices. Checked items are not counted.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (checkedCount > 0) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: onCheckout,
                icon: const Icon(Icons.kitchen_outlined, size: 18),
                label: Text(
                  'Move $checkedCount bought item${checkedCount == 1 ? '' : 's'} to the fridge',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShoppingRow extends StatelessWidget {
  const _ShoppingRow({required this.line});

  final ShoppingLine line;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final parts = <String>[
      formatQuantity(line.quantity, line.unit),
      if (line.packageSuggestion != null) line.packageSuggestion!,
      if (line.fromInventory > 0)
        'using ${formatQuantity(line.fromInventory, line.unit)} in stock',
      if (line.note.isNotEmpty) line.note,
      if (line.manual) 'added by you',
    ];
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
          title: Row(
            children: [
              Expanded(
                child: Text(
                  line.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    decoration: line.checked ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (line.estCost != null && line.estCost! > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    '~\$${line.estCost!.toStringAsFixed(2)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(parts.join(' · ')),
              if (line.unsupportedConversion)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'Unit conversion is not reviewed. Check the shelf amount.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.orangeDeep,
                    ),
                  ),
                ),
              if (line.packagesToBuy != null && line.packageLeftoverQty > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'About ${formatQuantity(line.packageLeftoverQty, line.unit)} spare after the recipe.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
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

/// Reorder the aisles to match the walk through the user's store.
class _AisleEditor extends StatefulWidget {
  const _AisleEditor({required this.aisles});

  final List<StoreAisle> aisles;

  @override
  State<_AisleEditor> createState() => _AisleEditorState();
}

class _AisleEditorState extends State<_AisleEditor> {
  late final List<StoreAisle> _order = [...widget.aisles];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetTitle(
            title: 'Store aisle order',
            subtitle: 'Put the aisles in the order you walk them.',
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 360,
            child: ReorderableListView.builder(
              buildDefaultDragHandles: true,
              itemCount: _order.length,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (newIndex > oldIndex) newIndex -= 1;
                  final aisle = _order.removeAt(oldIndex);
                  _order.insert(newIndex, aisle);
                });
              },
              itemBuilder: (context, index) {
                final aisle = _order[index];
                return ListTile(
                  key: ValueKey(aisle.category),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.reorder_rounded),
                  title: Text(aisle.displayName),
                  trailing: Text('${index + 1}'),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final saved = [
                  for (var i = 0; i < _order.length; i++)
                    StoreAisle(
                      category: _order[i].category,
                      displayName: _order[i].displayName,
                      sortOrder: (i + 1) * 10,
                    ),
                ];
                Navigator.pop(context, saved);
              },
              child: const Text('Save order'),
            ),
          ),
        ],
      ),
    );
  }
}
