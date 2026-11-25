// «إضافة إلى المخزون» on a trader's account (owner answer of 2026-11-25): the
// weight received from him is entered item by item, «أكني بدخل إضافة أو تعديل
// وزنة», and his alert is done once the whole weight is entered.
import 'package:flutter/material.dart';

import '../../../theme/amount_format.dart';
import '../../../theme/app_tokens.dart';
import '../../daily_ledger/domain/jewelry_items.dart';
import '../../daily_ledger/presentation/ledger_form_fields.dart';
import '../domain/inventory_models.dart';
import 'command_host.dart';
import 'inventory_forms.dart';
import 'inventory_input.dart';
import 'inventory_quick_forms.dart';
import 'inventory_widgets.dart';

/// A weight that can be entered by item: received from a trader, of items,
/// and not all in the stock yet.
bool traderWeightByItem(ReceiptSnapshot receipt) =>
    receipt.policy == 'custody' &&
    receipt.ownerKind == 'trader' &&
    receipt.category == 'worked_jewelry' &&
    receipt.remainingCount != null &&
    receipt.remainingMilligrams > BigInt.zero;

class TraderStockForm extends StatefulWidget {
  const TraderStockForm({
    super.key,
    required this.scope,
    required this.traderName,
    required this.receipts,
    this.initialReceiptId,
    this.itemNames = const [],
    this.itemStates = const {},
  });

  final InventoryFormScope scope;
  final String traderName;

  /// The trader's weights; only those [traderWeightByItem] accepts are used.
  final List<ReceiptSnapshot> receipts;
  final String? initialReceiptId;

  /// Names the shop already uses, offered beside the built-in ones.
  final List<String> itemNames;

  /// Names the owner added or deleted with «إضافة أو حذف صنف».
  final ItemNameStates itemStates;

  @override
  State<TraderStockForm> createState() => _TraderStockFormState();
}

class _Line {
  _Line(this.id);

  /// Stable across removals, so a field keeps its own text.
  final int id;
  String? item;
  final grams = TextEditingController();
  final count = TextEditingController();

  void dispose() {
    grams.dispose();
    count.dispose();
  }
}

class _TraderStockFormState extends State<TraderStockForm>
    with InvalidatesReview {
  final _lines = <_Line>[];

  /// Every line ever shown, so a removed one is still disposed.
  final _created = <_Line>[];
  String? _receiptId;

  /// The server confirmed the save: the page then says what is left of the
  /// weight, not what it held before this entry.
  bool _saved = false;

  List<ReceiptSnapshot> get _weights => [
    for (final receipt in widget.receipts)
      if (traderWeightByItem(receipt)) receipt,
  ];

  ReceiptSnapshot? get _receipt {
    final weights = _weights;
    for (final receipt in weights) {
      if (receipt.id == _receiptId) return receipt;
    }
    return weights.isEmpty ? null : weights.first;
  }

  List<String> get _items =>
      shopJewelryItems(widget.itemStates, alsoKnown: widget.itemNames);

  @override
  void initState() {
    super.initState();
    _receiptId = widget.initialReceiptId;
    _addLine();
  }

  @override
  void dispose() {
    revision.dispose();
    for (final line in _created) {
      line.dispose();
    }
    super.dispose();
  }

  void _addLine() {
    final line = _Line(_created.length);
    bindReview([line.grams, line.count]);
    _created.add(line);
    _lines.add(line);
  }

  /// Lines he started: an item, a weight or a count.
  List<_Line> get _entered => [
    for (final line in _lines)
      if (line.item != null ||
          line.grams.text.trim().isNotEmpty ||
          line.count.text.trim().isNotEmpty)
        line,
  ];

  List<TraderStockLine> _draft() => [
    for (final line in _entered)
      TraderStockLine(
        itemName: line.item ?? '',
        milligrams: readGrams(line.grams.text) ?? BigInt.zero,
        count: readCount(line.count.text) ?? BigInt.zero,
      ),
  ];

  InventoryResult<ReviewedCommand> _review(DayAnchor day) {
    final receipt = _receipt;
    if (receipt == null) {
      return const InventoryRejected(InventoryIssueCode.emptyCommand);
    }
    return reviewTraderStockAddition(
      day: day,
      receipt: receipt,
      lines: _draft(),
    );
  }

  /// What is left of the weight after the lines typed so far.
  ({BigInt milligrams, BigInt count}) _left(ReceiptSnapshot receipt) {
    var milligrams = receipt.remainingMilligrams;
    var count = receipt.remainingCount ?? BigInt.zero;
    for (final line in _draft()) {
      milligrams -= line.milligrams;
      count -= line.count;
    }
    return (milligrams: milligrams, count: count);
  }

  String _weightLabel(ReceiptSnapshot receipt) =>
      'عيار ${receipt.karat}: ${displayMilligrams(receipt.remainingMilligrams)} '
      'جرام و${receipt.remainingCount} قطعة';

  List<String> _summary(ReviewedCommand review, ReceiptSnapshot receipt) {
    final karat = receipt.karat;
    final lines = review.payload['lines'] as List;
    final total = BigInt.parse(review.payload['milligrams'] as String);
    final pieces = BigInt.parse(review.payload['count'] as String);
    final leftGrams = receipt.remainingMilligrams - total;
    final leftPieces = (receipt.remainingCount ?? BigInt.zero) - pieces;
    return [
      for (final line in lines.cast<Map<String, Object?>>())
        'إضافة ${displayMilligrams(BigInt.parse(line['milligrams'] as String))} '
            'جرام و${line['count']} قطعة: ${line['item_name']} عيار $karat',
      leftGrams == BigInt.zero
          ? 'لا يتبقى من وزنة ${widget.traderName} شيء لم يُضف.'
          : 'يتبقى من الوزنة: ${displayMilligrams(leftGrams)} جرام '
                'و$leftPieces قطعة',
      'يُسجَّل لحساب ${widget.traderName}: ${displayMilligrams(total)} جرام '
          'عيار $karat',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weights = _weights;
    final receipt = _receipt;
    final items = _items;
    return CommandHost(
      title: 'إضافة إلى المخزون',
      readOnly: widget.scope.readOnly,
      flow: widget.scope.flow,
      userId: widget.scope.userId,
      shopId: widget.scope.shopId,
      day: widget.scope.day,
      reloadDay: widget.scope.reloadDay,
      onConfirmed: () {
        if (mounted) setState(() => _saved = true);
        widget.scope.onConfirmed?.call();
      },
      watched: [revision],
      canReview: receipt != null,
      reviewBuilder: (review) => QuickReviewSummary(
        lines: receipt == null ? const [] : _summary(review, receipt),
      ),
      fields: [
        if (receipt == null)
          Text(
            'لا توجد وزنة لم تضاف إلى المخزون.',
            key: const Key('trader-stock-none'),
            style: theme.textTheme.bodyLarge,
          )
        else ...[
          Text(
            'وزنة ${widget.traderName}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppTokens.spaceSm),
          if (_saved)
            const SizedBox.shrink()
          else if (weights.length > 1)
            DropdownButtonFormField<String>(
              key: const Key('trader-stock-weight'),
              initialValue: receipt.id,
              isExpanded: true,
              decoration: ledgerFieldDecoration(context, label: 'الوزنة'),
              items: [
                for (final weight in weights)
                  DropdownMenuItem(
                    value: weight.id,
                    child: Text(_weightLabel(weight)),
                  ),
              ],
              onChanged: (value) => setState(() => _receiptId = value),
            )
          else
            Text(
              _weightLabel(receipt),
              key: const Key('trader-stock-weight-one'),
              style: theme.textTheme.bodyLarge,
            ),
          const SizedBox(height: AppTokens.spaceMd),
          for (final line in _lines) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: Key('trader-stock-item-${line.id}'),
                    initialValue: line.item,
                    isExpanded: true,
                    decoration: ledgerFieldDecoration(
                      context,
                      label: 'اختيار النوع',
                    ),
                    items: [
                      for (final item in items)
                        DropdownMenuItem(value: item, child: Text(item)),
                    ],
                    onChanged: (value) => setState(() => line.item = value),
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    key: Key('trader-stock-remove-${line.id}'),
                    tooltip: 'حذف السطر',
                    onPressed: () => setState(() {
                      // Its fields are disposed with the form.
                      _lines.remove(line);
                    }),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Row(
              key: Key('trader-stock-row-${line.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'عيار ${receipt.karat}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                Expanded(
                  child: inventoryField(
                    context: context,
                    controller: line.grams,
                    label: 'الوزن',
                    fieldKey: Key('trader-stock-grams-${line.id}'),
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                Expanded(
                  child: inventoryField(
                    context: context,
                    controller: line.count,
                    label: 'الكمية',
                    fieldKey: Key('trader-stock-count-${line.id}'),
                    keyboard: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceMd),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('trader-stock-add-line'),
              onPressed: _lines.length >= 50 ? null : () => setState(_addLine),
              icon: const Icon(Icons.add_rounded),
              label: const Text('صنف آخر'),
            ),
          ),
          const SizedBox(height: AppTokens.spaceSm),
          ListenableBuilder(
            listenable: revision,
            builder: (context, _) {
              final left = _left(receipt);
              final over =
                  left.milligrams < BigInt.zero || left.count < BigInt.zero;
              return Text(
                over
                    ? 'المُدخل أكبر من الوزنة.'
                    : _saved && left.milligrams == BigInt.zero
                    ? 'لا يتبقى من وزنة ${widget.traderName} شيء لم يُضف.'
                    : 'يتبقى من الوزنة: '
                          '${displayMilligrams(left.milligrams)} جرام '
                          'و${left.count} قطعة',
                key: const Key('trader-stock-left'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: over
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              );
            },
          ),
        ],
      ],
      onReview: _review,
    );
  }
}
