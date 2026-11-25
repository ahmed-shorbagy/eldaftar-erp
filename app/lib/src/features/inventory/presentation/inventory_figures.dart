import 'package:flutter/material.dart';

import '../../../theme/amount_format.dart';
import '../../../theme/app_tokens.dart';
import '../../daily_ledger/domain/quantities.dart';
import '../../daily_ledger/presentation/ledger_balance_sections.dart';
import '../domain/inventory_item_grid.dart';

String _count(BigInt value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// Horizontal card carousel for «الجرد الفوري» (ADR 0044 C-D5, owner feedback
/// of 2026-11-24): a detail card opens its breakdown, a total in karat 21
/// can be shown in another karat («التحييف»), and the owner orders the cards.
class InventoryFigureCarousel extends StatefulWidget {
  const InventoryFigureCarousel({
    super.key,
    required this.figures,
    this.onDetail,
    this.onReorder,
  });

  final List<InventoryFigure> figures;

  /// Opens the breakdown behind the detail card with this id.
  final ValueChanged<String>? onDetail;

  /// Opens «ترتيب الكروت». The button is hidden when null.
  final VoidCallback? onReorder;

  @override
  State<InventoryFigureCarousel> createState() =>
      _InventoryFigureCarouselState();
}

class _InventoryFigureCarouselState extends State<InventoryFigureCarousel> {
  final _controller = ScrollController();
  var _page = 0;

  /// The karat each convertible total is shown in; 21 until the owner taps.
  final _karats = <String, int>{};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _convert(InventoryFigure figure) async {
    final current = _karats[figure.id] ?? 21;
    final chosen = await showDialog<int>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SimpleDialog(
          key: const Key('inventory-convert'),
          title: const Text('التحييف إلى عيار'),
          children: [
            for (final karat in inventoryConversionKarats)
              SimpleDialogOption(
                key: Key('inventory-convert-$karat'),
                onPressed: () => Navigator.pop(context, karat),
                child: Row(
                  children: [
                    Expanded(child: Text('عيار $karat')),
                    if (karat == current) const Icon(Icons.check, size: 20),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _karats[figure.id] = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final figures = widget.figures;
    if (figures.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      key: const Key('inventory-figures'),
      builder: (context, constraints) {
        final visible = constraints.maxWidth >= 600 ? 4 : 2;
        final gap = AppTokens.spaceSm;
        final pageWidth = constraints.maxWidth;
        // Each slot carries half a gap on both sides, so `visible` slots are
        // exactly one viewport wide and page snapping lands on whole tiles.
        final slotWidth = pageWidth / visible;
        final pages = (figures.length / visible).ceil();
        return Column(
          children: [
            // The slot is as tall as a tile with a two-line label and the
            // open arrow, measured at the device's font size. A height scaled
            // from 100 % cut the unit off at 130 % on a phone (emulator check
            // of 2026-11-25), most on «الوزنة الأصلية 21», whose label wraps.
            SizedBox(
              height: LedgerMetricTile.compactExtent(context),
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.metrics.axis != Axis.horizontal) {
                    return false;
                  }
                  final page = (notification.metrics.pixels / pageWidth)
                      .round()
                      .clamp(0, pages - 1);
                  if (page != _page) setState(() => _page = page);
                  return false;
                },
                // The ambient RTL direction already starts a horizontal list
                // at the right edge, so the first figure («عيار 18», C-D5)
                // is the rightmost tile; `reverse` used to put it on the left.
                child: ListView.builder(
                  key: const Key('inventory-figures-page'),
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  physics: const PageScrollPhysics(),
                  itemCount: figures.length,
                  itemBuilder: (context, index) => SizedBox(
                    width: slotWidth,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: gap / 2),
                      child: _tile(figures[index]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < pages; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _page
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(
                                      context,
                                    ).colorScheme.outlineVariant,
                            ),
                            child: const SizedBox(width: 8, height: 8),
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.onReorder != null)
                  IconButton(
                    key: const Key('inventory-figures-order'),
                    tooltip: 'ترتيب الكروت',
                    visualDensity: VisualDensity.compact,
                    iconSize: 20,
                    onPressed: widget.onReorder,
                    icon: const Icon(Icons.reorder),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _tile(InventoryFigure figure) {
    final karat = _karats[figure.id] ?? 21;
    final String value;
    final String unit;
    final IconData icon;
    if (figure.id == 'cash') {
      // The cash total may be below zero (ADR 0051).
      value = displayPounds(signedDecimalText(figure.count!, 2));
      unit = 'جنيه';
      icon = Icons.payments_outlined;
    } else if (figure.count != null) {
      value = _count(figure.count!);
      unit = 'قطعة';
      icon = Icons.format_list_numbered;
    } else {
      value = displayGrams(inventoryFigureMilligrams(figure, karat).toString());
      unit = 'جرام';
      icon = Icons.scale_outlined;
    }
    final onDetail = widget.onDetail;
    final VoidCallback? onOpen = figure.convertible
        ? () => _convert(figure)
        : figure.detail && onDetail != null
        ? () => onDetail(figure.id)
        : null;
    return LedgerMetricTile(
      key: Key('inventory-figure-${figure.id}'),
      compact: true,
      label: figure.convertible
          ? inventoryFigureLabel(figure, karat)
          : figure.label,
      value: value,
      unit: unit,
      icon: icon,
      tone: LedgerMetricTone.primary,
      onOpen: onOpen,
      openTooltip: onOpen == null
          ? null
          : figure.convertible
          ? 'التحييف إلى عيار آخر'
          : 'عرض التفاصيل',
    );
  }
}

/// One line of a bullion or coin breakdown.
typedef InventoryPieceRow = ({String label, BigInt milligrams, BigInt count});

/// What a bullion or coin card holds, item by item: the pieces of each item
/// behind a count card, the weight of each behind a weight card.
class InventoryPieceBreakdown extends StatelessWidget {
  const InventoryPieceBreakdown({
    super.key,
    required this.rows,
    required this.weights,
    required this.emptyText,
  });

  final List<InventoryPieceRow> rows;

  /// True shows each item's weight; false shows its piece count.
  final bool weights;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (rows.isEmpty) {
      return Text(emptyText, key: const Key('inventory-breakdown-empty'));
    }
    return Column(
      key: const Key('inventory-breakdown'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceSm),
            child: Row(
              children: [
                Expanded(
                  child: Text(row.label, style: theme.textTheme.bodyLarge),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                Text(
                  weights
                      ? '${displayGrams(row.milligrams.toString())} جرام'
                      : '${_count(row.count)} قطعة',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// «ترتيب الكروت»: returns the new id order, or null when cancelled.
Future<List<String>?> showInventoryFigureOrder(
  BuildContext context,
  List<({String id, String label})> current,
) {
  Widget body(BuildContext context) => _FigureOrderSheet(initial: current);
  if (MediaQuery.sizeOf(context).width >= 600) {
    return showDialog<List<String>>(
      context: context,
      builder: (context) =>
          Dialog(child: SizedBox(width: 420, child: body(context))),
    );
  }
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    builder: body,
  );
}

class _FigureOrderSheet extends StatefulWidget {
  const _FigureOrderSheet({required this.initial});

  final List<({String id, String label})> initial;

  @override
  State<_FigureOrderSheet> createState() => _FigureOrderSheetState();
}

class _FigureOrderSheetState extends State<_FigureOrderSheet> {
  late List<({String id, String label})> _order = [...widget.initial];

  void _move(int index, int by) {
    final to = index + by;
    if (to < 0 || to >= _order.length) return;
    setState(() {
      final value = _order.removeAt(index);
      _order.insert(to, value);
    });
  }

  void _reset() {
    final byId = {for (final item in _order) item.id: item};
    setState(
      () => _order = [
        for (final id in inventoryDefaultFigureOrder)
          if (byId[id] != null) byId[id]!,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceMd),
          child: Column(
            key: const Key('inventory-figure-order-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('ترتيب الكروت', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppTokens.spaceSm),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < _order.length; i++)
                      ListTile(
                        key: Key('inventory-figure-order-${_order[i].id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 14,
                          child: Text(
                            '${i + 1}',
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                        title: Text(_order[i].label),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: Key('inventory-figure-up-${_order[i].id}'),
                              tooltip: 'تقديم ${_order[i].label}',
                              onPressed: i == 0 ? null : () => _move(i, -1),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              key: Key('inventory-figure-down-${_order[i].id}'),
                              tooltip: 'تأخير ${_order[i].label}',
                              onPressed: i == _order.length - 1
                                  ? null
                                  : () => _move(i, 1),
                              icon: const Icon(Icons.arrow_downward),
                            ),
                          ],
                        ),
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
                    key: const Key('inventory-figure-order-default'),
                    onPressed: _reset,
                    child: const Text('الترتيب الافتراضي'),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton(
                    key: const Key('inventory-figure-order-save'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop([for (final item in _order) item.id]),
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
