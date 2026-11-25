import 'package:flutter/material.dart';

import '../../../theme/amount_format.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../domain/inventory_item_grid.dart';

/// Pooled opening stock has no item name; the table says so plainly.
String inventoryGridItemLabel(String name) =>
    name == 'رصيد افتتاحي مجمّع' ? 'رصيد افتتاحي (بدون صنف)' : name;

/// A count with thousands grouped; below zero it carries the same minus sign
/// as the weight under it.
String _count(BigInt value) {
  final digits = value.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return value.isNegative ? '−$digits' : digits;
}

/// «الأصناف حسب العيار»: item rows, one column per visible karat.
class InventoryItemGridView extends StatelessWidget {
  const InventoryItemGridView({
    super.key,
    required this.grid,
    required this.order,
    required this.expanded,
    required this.onExpanded,
    required this.onOrder,
    this.loading = false,
    this.failed = false,
    this.onRetry,
  });

  final InventoryItemGrid? grid;
  final List<int> order;
  final bool expanded;
  final ValueChanged<bool> onExpanded;
  final VoidCallback onOrder;
  final bool loading;
  final bool failed;
  final VoidCallback? onRetry;

  // Four karat columns fit a 375 px phone: 72 + 4 × (58 + 4) = 320.
  static const double cellWidth = 58;
  static const double cellGap = 4;
  static const double minNameWidth = 72;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visible = visibleInventoryKarats(order, expanded: expanded);
    final hidden = [
      for (final karat in order)
        if (!visible.contains(karat)) karat,
    ];
    final grid = this.grid;
    return Column(
      key: const Key('inventory-grid'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('الأصناف حسب العيار', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppTokens.spaceSm),
        Wrap(
          spacing: AppTokens.spaceSm,
          runSpacing: AppTokens.spaceSm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              key: const Key('inventory-grid-more-karats'),
              selected: expanded,
              onSelected: onExpanded,
              label: Text(
                expanded
                    ? 'عيارات أخرى'
                    : 'عيارات أخرى (${order.skip(2).join('، ')})',
              ),
            ),
            TextButton.icon(
              key: const Key('inventory-grid-order'),
              onPressed: onOrder,
              icon: const Icon(Icons.reorder),
              label: const Text('ترتيب العيارات'),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceSm),
        if (loading && grid == null)
          const LinearProgressIndicator()
        else if (failed && grid == null)
          Row(
            children: [
              const Expanded(
                child: Text('تعذر تحميل جدول الأصناف. أعد المحاولة.'),
              ),
              TextButton(
                key: const Key('inventory-grid-retry'),
                onPressed: onRetry,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          )
        else if (grid == null)
          Text(
            'لا توجد أصناف متاحة في المخزون.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              // Columns grow with the phone's font size, so «عيار 21» and
              // «عدد · وزن» keep one line each at 130 %.
              final scaled = MediaQuery.textScalerOf(
                context,
              ).scale(cellWidth).clamp(cellWidth, 96.0);
              final available = constraints.maxWidth;
              final cellsWidth = visible.length * (scaled + cellGap);
              final fits = available - cellsWidth >= minNameWidth;
              // Spare width is shared: the name column takes at most 40 %, and
              // the karat columns widen, so the numbers sit near their names
              // instead of at the far edge of the table.
              final nameWidth = fits
                  ? (available * 0.4).clamp(
                      minNameWidth,
                      available - cellsWidth,
                    )
                  : minNameWidth;
              final cell = fits
                  ? (available - nameWidth) / visible.length - cellGap
                  : scaled;
              final table = _Table(
                grid: grid,
                karats: visible,
                nameWidth: nameWidth,
                cellWidth: cell,
              );
              if (fits) return table;
              return SingleChildScrollView(
                key: const Key('inventory-grid-scroll'),
                scrollDirection: Axis.horizontal,
                child: table,
              );
            },
          ),
        if (hidden.isNotEmpty && grid != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'عيار ${hidden.join('، ')} مخفي. اضغط «عيارات أخرى» لإظهاره.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({
    required this.grid,
    required this.karats,
    required this.nameWidth,
    required this.cellWidth,
  });

  final InventoryItemGrid grid;
  final List<int> karats;
  final double nameWidth;
  final double cellWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final border = AppSemanticColors.of(context).tableBorder;

    Widget row({
      required Key key,
      required Widget name,
      required List<Widget> cells,
      bool top = false,
    }) => Container(
      key: key,
      decoration: BoxDecoration(
        border: Border(
          top: top
              ? BorderSide(color: scheme.outlineVariant, width: 1.5)
              : BorderSide.none,
          bottom: BorderSide(color: border),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: nameWidth, child: name),
          for (final cell in cells) ...[
            const SizedBox(width: InventoryItemGridView.cellGap),
            SizedBox(width: cellWidth, child: cell),
          ],
        ],
      ),
    );

    Widget value({
      required String count,
      required String grams,
      bool bold = false,
    }) => Column(
      children: [
        Text(
          count,
          textDirection: TextDirection.ltr,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            grams,
            textDirection: TextDirection.ltr,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: bold ? FontWeight.w700 : null,
            ),
          ),
        ),
      ],
    );

    String countOf(InventoryGridCell cell) =>
        cell.countKnown ? _count(cell.count) : '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row(
          key: const Key('inventory-grid-header'),
          name: Text('الصنف', style: theme.textTheme.labelLarge),
          cells: [
            for (final karat in karats)
              Column(
                children: [
                  Text(
                    'عيار $karat',
                    // onSurface keeps AA contrast for small labels.
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'عدد · وزن',
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        for (final item in grid.rows)
          row(
            key: Key('inventory-grid-row-${item.itemName}'),
            name: Text(
              inventoryGridItemLabel(item.itemName),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
            cells: [
              for (final karat in karats)
                Center(
                  key: Key('inventory-grid-cell-${item.itemName}-$karat'),
                  // A balance below zero may leave pieces with no weight.
                  child:
                      item.cells[karat] == null ||
                          (item.cells[karat]!.milligrams == BigInt.zero &&
                              item.cells[karat]!.count == BigInt.zero)
                      ? value(count: '0', grams: '0.00')
                      : value(
                          count: countOf(item.cells[karat]!),
                          grams: displayGrams(
                            item.cells[karat]!.milligrams.toString(),
                          ),
                        ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Bottom sheet to reorder the four karats. Returns the new order or null.
Future<List<int>?> showInventoryKaratOrder(
  BuildContext context,
  List<int> current,
) {
  Widget body(BuildContext context) =>
      _KaratOrderSheet(initial: List<int>.from(current));
  if (MediaQuery.sizeOf(context).width >= 600) {
    return showDialog<List<int>>(
      context: context,
      builder: (context) =>
          Dialog(child: SizedBox(width: 420, child: body(context))),
    );
  }
  return showModalBottomSheet<List<int>>(
    context: context,
    isScrollControlled: true,
    builder: body,
  );
}

class _KaratOrderSheet extends StatefulWidget {
  const _KaratOrderSheet({required this.initial});

  final List<int> initial;

  @override
  State<_KaratOrderSheet> createState() => _KaratOrderSheetState();
}

class _KaratOrderSheetState extends State<_KaratOrderSheet> {
  late List<int> _order = widget.initial;

  void _move(int index, int by) {
    final to = index + by;
    if (to < 0 || to >= _order.length) return;
    setState(() {
      final next = [..._order];
      final value = next.removeAt(index);
      next.insert(to, value);
      _order = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceMd),
        child: Column(
          key: const Key('inventory-karat-order-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('ترتيب العيارات', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'أول عيارين يظهران دائمًا.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            for (var i = 0; i < _order.length; i++)
              ListTile(
                key: Key('inventory-karat-order-${_order[i]}'),
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  child: Text('${i + 1}', style: theme.textTheme.labelMedium),
                ),
                title: Text('عيار ${_order[i]}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('inventory-karat-up-${_order[i]}'),
                      tooltip: 'تقديم عيار ${_order[i]}',
                      onPressed: i == 0 ? null : () => _move(i, -1),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      key: Key('inventory-karat-down-${_order[i]}'),
                      tooltip: 'تأخير عيار ${_order[i]}',
                      onPressed: i == _order.length - 1
                          ? null
                          : () => _move(i, 1),
                      icon: const Icon(Icons.arrow_downward),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppTokens.spaceSm),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceSm,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  key: const Key('inventory-karat-order-default'),
                  onPressed: () => setState(
                    () => _order = List<int>.from(inventoryDefaultKaratOrder),
                  ),
                  child: const Text('الترتيب الافتراضي'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  key: const Key('inventory-karat-order-save'),
                  onPressed: () => Navigator.of(context).pop(_order),
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
