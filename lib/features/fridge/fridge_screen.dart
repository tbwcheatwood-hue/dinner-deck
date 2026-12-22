import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../ui/widgets.dart';

class FridgeScreen extends StatefulWidget {
  const FridgeScreen({super.key});

  @override
  State<FridgeScreen> createState() => _FridgeScreenState();
}

class _FridgeScreenState extends State<FridgeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final conflicts = controller.conflictList;
    final expiring = controller.inventory
        .where(
          (lot) =>
              lot.expiresAt != null &&
              lot.remaining > 0 &&
              daysBetween(DateTime.now(), lot.expiresAt!) <= 2,
        )
        .toList();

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
                          'FRIDGE',
                          style: theme.textTheme.labelMedium?.copyWith(
                            letterSpacing: 2.4,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          'What you already have',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                  RoundAction(
                    icon: Icons.add_rounded,
                    tooltip: 'Add stock',
                    onPressed: () => _addStock(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Prepared')),
                  ButtonSegment(value: 1, label: Text('Stock')),
                ],
                selected: {_tab},
                onSelectionChanged: (set) => setState(() => _tab = set.first),
              ),
              if (conflicts.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final conflict in conflicts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ErrorNotice(message: conflict.message),
                  ),
              ],
              if (expiring.isNotEmpty && _tab == 1) ...[
                const SizedBox(height: 12),
                SoftCard(
                  color: AppColors.orangeSoft,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hourglass_bottom_rounded,
                        color: AppColors.orangeDeep,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${expiring.length} item${expiring.length == 1 ? '' : 's'} '
                          'expire within 2 days. Use them first.',
                          style: const TextStyle(
                            color: AppColors.orangeDeep,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (_tab == 0) _PreparedList() else _StockList(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addStock(BuildContext context) async {
    final controller = AppScope.read(context);
    var ingredient = controller.ingredients.isEmpty
        ? null
        : controller.ingredients.first;
    final qty = TextEditingController(text: '1');
    var storage = 'pantry';
    DateTime? expires;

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
                  title: 'Add stock',
                  subtitle:
                      'Stock is optional. It is deducted from the list only when enabled.',
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<Ingredient>(
                  initialValue: ingredient,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ingredient'),
                  items: [
                    for (final i in controller.ingredients)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          '${i.name} (${i.canonicalUnit.symbol})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setSheetState(() => ingredient = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qty,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Quantity'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final option in const ['pantry', 'fridge', 'freezer'])
                      ChoiceChip(
                        label: Text(option),
                        selected: storage == option,
                        onSelected: (_) =>
                            setSheetState(() => storage = option),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.now().add(const Duration(days: 5)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) setSheetState(() => expires = picked);
                  },
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(
                    expires == null
                        ? 'Add expiry date (optional)'
                        : 'Expires ${DateFormat('d MMM').format(expires!)}',
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final amount = double.tryParse(
                        qty.text.replaceAll(',', '.'),
                      );
                      if (ingredient == null || amount == null || amount <= 0) {
                        showToast(
                          ctx,
                          'Pick an ingredient and a positive amount.',
                        );
                        return;
                      }
                      await controller.addInventory(
                        ingredientId: ingredient!.id,
                        quantity: amount,
                        unit: ingredient!.canonicalUnit,
                        storage: storage,
                        expiresAt: expires,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Add to fridge'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    qty.dispose();
  }
}

class _PreparedList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final lots = controller.preparedLots;
    if (lots.isEmpty) {
      return const EmptyState(
        icon: Icons.kitchen_outlined,
        title: 'No prepared food yet',
        message: 'Complete a prep session and the food you made shows up here.',
        compact: true,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final lot in lots)
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(lot.name, style: theme.textTheme.titleSmall),
                    ),
                    AppPill(
                      label: lot.storage,
                      compact: true,
                      icon: lot.storage == 'freezer'
                          ? Icons.ac_unit_rounded
                          : Icons.kitchen_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatQuantity(lot.actualQty - controller.availableForLot(lot.id), lot.unit)} '
                  'of ${formatQuantity(lot.actualQty, lot.unit)} allocated to meals · '
                  'prepared ${DateFormat('EEE d MMM').format(lot.preparedAt)}',
                  style: theme.textTheme.bodySmall,
                ),
                if (lot.expiryEstimate != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Estimated use by ${DateFormat('d MMM').format(lot.expiryEstimate!)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.orangeDeep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StockList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final lots = controller.inventory;
    if (lots.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No stock tracked',
        message:
            'Add what is in your pantry and fridge. The shopping list can subtract it.',
        compact: true,
      );
    }
    return Column(
      children: [
        for (final lot in lots)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SoftCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      lot.storage == 'freezer'
                          ? Icons.ac_unit_rounded
                          : lot.storage == 'fridge'
                          ? Icons.kitchen_rounded
                          : Icons.shelves,
                      color: theme.colorScheme.secondary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(lot.name, style: theme.textTheme.titleSmall),
                        Text(
                          '${formatQuantity(lot.remaining, lot.unit)} left '
                          'of ${formatQuantity(lot.quantity, lot.unit)}'
                          '${lot.expiresAt == null ? '' : ' · best before ${DateFormat('d MMM').format(lot.expiresAt!)}'}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Use some',
                    onPressed: () => _consume(context, lot),
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 20,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () => controller.deleteInventory(lot.id),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _consume(BuildContext context, InventoryLot lot) async {
    final controller = AppScope.read(context);
    final field = TextEditingController(text: formatNumber(lot.remaining));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Use ${lot.name}'),
        content: TextField(
          controller: field,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Amount (${lot.unit.symbol})'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final amount = double.tryParse(field.text.replaceAll(',', '.'));
              if (amount == null || amount <= 0) return;
              await controller.consumeInventory(lot.id, amount);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Use it'),
          ),
        ],
      ),
    );
    field.dispose();
  }
}
