// «تسديد» on a trader's account (owner answer of 2026-11-27, ADR 0056
// decision 6): «زي إضافة أو تعديل وزنة بس هتكون خصم على طول»: grams from
// «الكسر» by karat, from his items, and cash by method. Anything he pays
// from may go below zero («يتسلب عادي»).
import 'package:flutter/material.dart';

import '../../../theme/amount_format.dart';
import '../../../theme/app_tokens.dart';
import '../../daily_ledger/domain/jewelry_items.dart';
import '../../daily_ledger/domain/opening_catalog.dart';
import '../../daily_ledger/domain/payment_method_catalog.dart';
import '../../daily_ledger/domain/quantities.dart';
import '../../daily_ledger/presentation/ledger_form_fields.dart';
import '../../daily_ledger/presentation/opening_copy.dart';
import '../application/inventory_gateway.dart';
import '../domain/inventory_models.dart';
import 'command_host.dart';
import 'inventory_forms.dart';
import 'inventory_input.dart';
import 'inventory_quick_forms.dart';
import 'inventory_widgets.dart';

const _coins = 'جنيهات';
const _bullion = 'سبائك';
const _scrapName = 'كسر';

/// «الكسر» as he lists it: 18 and 21, then the other karats behind a chip.
const _scrapKarats = [18, 21, 24, 22, 14];

class TraderPaymentForm extends StatefulWidget {
  const TraderPaymentForm({
    super.key,
    required this.scope,
    required this.trader,
    this.itemNames = const [],
    this.itemStates = const {},
    this.denominations = const [],
    this.coins = const [],
  });

  final InventoryFormScope scope;

  /// His account as last read: the weight and the money the shop owes him.
  final TraderDetail trader;

  /// Items on the shop's table, offered beside the built-in ones.
  final List<String> itemNames;

  /// Names the owner added or deleted with «إضافة أو حذف صنف».
  final ItemNameStates itemStates;
  final List<CatalogDenomination> denominations;
  final List<CatalogCoin> coins;

  @override
  State<TraderPaymentForm> createState() => _TraderPaymentFormState();
}

/// One item he pays from: the fields of «إضافة أو تعديل وزنة» on «خصم».
class _ItemBlock {
  _ItemBlock(this.id) {
    for (final karat in const [14, 18, 21, 22, 24]) {
      grams[karat] = TextEditingController();
      // In «خصم» the count starts at zero and he edits it.
      counts[karat] = TextEditingController(text: '0');
    }
  }

  /// Stable across removals, so a field keeps its own text.
  final int id;
  String? type;
  String? denominationId;
  String? coinId;
  bool moreKarats = false;
  bool itemMissing = false;
  final grams = <int, TextEditingController>{};
  final counts = <int, TextEditingController>{};

  String get category => switch (type) {
    _coins => 'coin',
    _bullion => 'bullion',
    _ => 'worked_jewelry',
  };

  List<int> get allKarats => switch (category) {
    'coin' => const [21],
    'bullion' => const [24],
    _ => const [18, 21, 14, 22],
  };

  List<int> get karats => moreKarats ? allKarats : allKarats.take(2).toList();

  bool get needsItem => type == _bullion || type == _coins;

  String? get itemId => switch (type) {
    _bullion => denominationId,
    _coins => coinId,
    _ => null,
  };

  void dispose() {
    for (final controller in [...grams.values, ...counts.values]) {
      controller.dispose();
    }
  }
}

class _TraderPaymentFormState extends State<TraderPaymentForm>
    with InvalidatesReview {
  final _scrap = <int, TextEditingController>{};
  final _cash = <String, TextEditingController>{};
  final _blocks = <_ItemBlock>[];

  /// Every block ever shown, so a removed one is still disposed.
  final _created = <_ItemBlock>[];
  bool _moreScrap = false;

  /// The server confirmed the save: the page then shows what is left for him.
  bool _saved = false;

  late final List<CashMethod> _methods = PaymentMethodCatalog.entryChoices();

  @override
  void initState() {
    super.initState();
    for (final karat in _scrapKarats) {
      _scrap[karat] = TextEditingController();
    }
    for (final method in _methods) {
      _cash[method.code] = TextEditingController();
    }
    bindReview([..._scrap.values, ..._cash.values]);
    _addBlock();
  }

  @override
  void dispose() {
    revision.dispose();
    for (final controller in [..._scrap.values, ..._cash.values]) {
      controller.dispose();
    }
    for (final block in _created) {
      block.dispose();
    }
    super.dispose();
  }

  void _addBlock() {
    final block = _ItemBlock(_created.length);
    bindReview([...block.grams.values, ...block.counts.values]);
    _created.add(block);
    _blocks.add(block);
  }

  List<String> get _itemTypes => [
    for (final type in weightAdjustTypes(
      widget.itemNames,
      states: widget.itemStates,
    ))
      if (type != _scrapName) type,
  ];

  List<int> get _shownScrap =>
      _moreScrap ? _scrapKarats : _scrapKarats.take(2).toList();

  /// The shop's own bullion or coin items for a block's type.
  List<({String id, String label, BigInt weight})> _pieceItems(
    _ItemBlock block,
  ) => switch (block.type) {
    _bullion => [
      for (final item in widget.denominations)
        if (item.active)
          (id: item.id, label: item.label, weight: item.nominalMilligrams),
    ],
    _coins => [
      for (final item in widget.coins)
        if (item.active)
          (
            id: item.id,
            label: item.label,
            weight: item.nominalMilligrams ?? BigInt.zero,
          ),
    ],
    _ => const [],
  };

  ({String id, String label, BigInt weight})? _pieceItem(_ItemBlock block) {
    for (final item in _pieceItems(block)) {
      if (item.id == block.itemId) return item;
    }
    return null;
  }

  /// Bullion and coins have a known weight: the count times the item's
  /// weight. Only an older coin item saved without a weight is typed.
  bool _typedWeight(_ItemBlock block) {
    if (!block.needsItem) return true;
    final item = _pieceItem(block);
    return item != null && item.weight <= BigInt.zero;
  }

  BigInt _weightOf(_ItemBlock block, int karat) {
    if (_typedWeight(block)) {
      return readGrams(block.grams[karat]!.text) ?? BigInt.zero;
    }
    final item = _pieceItem(block);
    final count = readCount(block.counts[karat]!.text);
    if (item == null || count == null) return BigInt.zero;
    return item.weight * count;
  }

  BigInt? _countOf(_ItemBlock block, int karat) {
    final text = block.counts[karat]!.text.trim();
    return readCount(text) ??
        (text.isEmpty || BigInt.tryParse(text) == BigInt.zero
            ? BigInt.zero
            : null);
  }

  bool _countEntered(_ItemBlock block, int karat) {
    final text = block.counts[karat]!.text.trim();
    return text.isNotEmpty && BigInt.tryParse(text) != BigInt.zero;
  }

  /// The weight he pays, scrap first, then each item in the order shown.
  List<AdditionLine> _lines() => [
    for (final karat in _shownScrap)
      if (_scrap[karat]!.text.trim().isNotEmpty)
        AdditionLine(
          itemName: _scrapName,
          category: 'scrap',
          karat: karat,
          milligrams: readGrams(_scrap[karat]!.text) ?? BigInt.zero,
          count: null,
        ),
    for (final block in _blocks)
      if (block.type != null)
        for (final karat in block.karats)
          if ((_typedWeight(block) &&
                  block.grams[karat]!.text.trim().isNotEmpty) ||
              _countEntered(block, karat))
            AdditionLine(
              itemName: _pieceItem(block)?.label ?? block.type!,
              category: block.category,
              karat: karat,
              milligrams: _weightOf(block, karat),
              count: _countOf(block, karat),
            ),
  ];

  List<TraderTender> _tenders() => [
    for (final method in _methods)
      if (_cash[method.code]!.text.trim().isNotEmpty)
        (
          method: method.code,
          piastres: readPounds(_cash[method.code]!.text) ?? BigInt.zero,
        ),
  ];

  List<({int karat, BigInt milligrams})> get _owedGold => [
    for (final gold in widget.trader.goldRemaining)
      if (gold.remainingMilligrams > BigInt.zero)
        (karat: gold.karat, milligrams: gold.remainingMilligrams),
  ];

  bool get _owesAnything =>
      _owedGold.isNotEmpty ||
      widget.trader.cashPayableRemainingPiastres > BigInt.zero;

  InventoryResult<ReviewedCommand> _review(DayAnchor day) {
    for (final block in _blocks) {
      if (block.needsItem && _pieceItem(block) == null) {
        // A type he chose and then left untouched is not part of the payment.
        final entered = block.karats.any(
          (karat) => _countEntered(block, karat),
        );
        if (!entered) continue;
        if (!block.itemMissing) setState(() => block.itemMissing = true);
        return const InventoryRejected(InventoryIssueCode.itemRequired);
      }
    }
    return reviewTraderPayment(
      day: day,
      traderId: widget.trader.id,
      lines: _lines(),
      tenders: _tenders(),
      owedGold: _owedGold,
      owedPiastres: widget.trader.cashPayableRemainingPiastres,
    );
  }

  /// What is left for him after the payment typed so far, as his cards count
  /// a weight: as 21.
  ({BigInt gold21, BigInt piastres}) _left() {
    final leftUnits = traderUnitsLeft(_owedGold, [
      for (final line in _lines())
        (karat: line.karat, milligrams: line.milligrams),
    ]);
    var paid = BigInt.zero;
    for (final tender in _tenders()) {
      paid += tender.piastres;
    }
    return (
      gold21: traderUnitsAs21(leftUnits),
      piastres: widget.trader.cashPayableRemainingPiastres - paid,
    );
  }

  String _pounds(BigInt piastres) =>
      displayPounds(signedDecimalText(piastres, 2));

  List<String> _summary() {
    final name = widget.trader.displayName;
    final lines = _lines();
    final tenders = _tenders();
    final left = _left();
    return [
      for (final line in lines)
        'خصم ${displayMilligrams(line.milligrams)} جرام'
            '${line.count != null && line.count! > BigInt.zero ? ' و${line.count} قطعة' : ''}'
            ': ${line.itemName} عيار ${line.karat}',
      for (final tender in tenders)
        'خصم ${_pounds(tender.piastres)} جنيه: '
            '${cashMethodLabel(CashMethod.byCode(tender.method)!)}',
      if (lines.isNotEmpty)
        'وزنة $name 21 بعد التسديد: ${displayMilligrams(left.gold21)} جرام',
      if (tenders.isNotEmpty)
        'نقدية $name بعد التسديد: ${_pounds(left.piastres)} جنيه',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trader = widget.trader;
    final hiddenScrap = _scrapKarats.skip(2).toList();
    final types = _itemTypes;
    final heading = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return CommandHost(
      title: 'تسديد التاجر',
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
      canReview: _owesAnything,
      reviewBuilder: (_) => QuickReviewSummary(lines: _summary()),
      fields: [
        Text('حساب ${trader.displayName}', style: heading),
        const SizedBox(height: AppTokens.spaceSm),
        if (_saved)
          ListenableBuilder(
            listenable: revision,
            builder: (context, _) {
              final left = _left();
              return Text(
                'المتبقي له\n'
                'وزنة 21: ${displayMilligrams(left.gold21)} جرام\n'
                'نقدية: ${_pounds(left.piastres)} جنيه',
                key: const Key('pay-left-saved'),
                style: theme.textTheme.bodyLarge,
              );
            },
          )
        else if (!_owesAnything)
          Text(
            trader.pendingReceiptCount > BigInt.zero
                ? 'لا يوجد حساب مفتوح لهذا التاجر. له وزنة لم تضاف إلى المخزون؛ '
                      'أضفها أولًا من «إضافة إلى المخزون».'
                : 'لا يوجد حساب مفتوح لهذا التاجر.',
            key: const Key('pay-nothing-owed'),
            style: theme.textTheme.bodyLarge,
          )
        else ...[
          for (final gold in _owedGold)
            Text(
              'وزنة عيار ${gold.karat}: '
              '${displayMilligrams(gold.milligrams)} جرام',
              key: Key('pay-owed-gold-${gold.karat}'),
              style: theme.textTheme.bodyLarge,
            ),
          if (trader.cashPayableRemainingPiastres > BigInt.zero)
            Text(
              'نقدية: ${_pounds(trader.cashPayableRemainingPiastres)} جنيه',
              key: const Key('pay-owed-cash'),
              style: theme.textTheme.bodyLarge,
            ),
        ],
        if (_owesAnything) ...[
          const SizedBox(height: AppTokens.spaceMd),
          Text('الكسر', style: heading),
          const SizedBox(height: AppTokens.spaceSm),
          for (final karat in _shownScrap) ...[
            Row(
              key: Key('pay-scrap-row-$karat'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _KaratLabel(karat),
                const SizedBox(width: AppTokens.spaceSm),
                Expanded(
                  child: inventoryField(
                    context: context,
                    controller: _scrap[karat]!,
                    label: 'الوزن',
                    fieldKey: Key('pay-scrap-$karat'),
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceSm),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              key: const Key('pay-more-scrap'),
              selected: _moreScrap,
              onSelected: (value) => setState(() => _moreScrap = value),
              label: Text('عيارات أخرى (${hiddenScrap.join('، ')})'),
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          Text('الأصناف', style: heading),
          const SizedBox(height: AppTokens.spaceSm),
          for (final block in _blocks) ..._blockFields(context, block, types),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('pay-add-item'),
              onPressed: _blocks.length >= 10
                  ? null
                  : () => setState(_addBlock),
              icon: const Icon(Icons.add_rounded),
              label: const Text('صنف آخر'),
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          Text('النقدية', style: heading),
          const SizedBox(height: AppTokens.spaceSm),
          for (final method in _methods) ...[
            inventoryField(
              context: context,
              controller: _cash[method.code]!,
              cashAmount: true,
              label: cashMethodLabel(method),
              fieldKey: Key('pay-cash-${method.code}'),
            ),
            const SizedBox(height: AppTokens.spaceSm),
          ],
          ListenableBuilder(
            listenable: revision,
            builder: (context, _) {
              if (_saved) return const SizedBox.shrink();
              final left = _left();
              final over =
                  left.gold21 < BigInt.zero || left.piastres < BigInt.zero;
              return Text(
                over
                    ? 'المُدخل أكبر من حساب التاجر.'
                    : 'يتبقى له بعد التسديد\n'
                          'وزنة 21: ${displayMilligrams(left.gold21)} جرام\n'
                          'نقدية: ${_pounds(left.piastres)} جنيه',
                key: const Key('pay-left'),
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

  List<Widget> _blockFields(
    BuildContext context,
    _ItemBlock block,
    List<String> types,
  ) {
    final pieceItems = _pieceItems(block);
    final noItem = block.needsItem && pieceItems.isEmpty;
    final typed = _typedWeight(block);
    final hidden = block.allKarats.skip(2).toList();
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              key: Key('pay-item-type-${block.id}'),
              initialValue: block.type,
              isExpanded: true,
              decoration: ledgerFieldDecoration(context, label: 'اختيار النوع'),
              items: [
                for (final type in types)
                  DropdownMenuItem(value: type, child: Text(type)),
              ],
              onChanged: (value) => setState(() {
                block.type = value;
                block.denominationId = null;
                block.coinId = null;
                block.itemMissing = false;
                block.moreKarats = false;
              }),
            ),
          ),
          if (_blocks.length > 1)
            IconButton(
              key: Key('pay-remove-item-${block.id}'),
              tooltip: 'حذف السطر',
              onPressed: () => setState(() {
                // Its fields are disposed with the form.
                _blocks.remove(block);
              }),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      if (block.needsItem) ...[
        const SizedBox(height: AppTokens.spaceSm),
        if (noItem)
          Text(
            block.type == _bullion
                ? 'لا توجد أصناف سبائك. أضف الصنف أولًا من «إضافة أو حذف صنف».'
                : 'لا توجد أصناف جنيهات. أضف الصنف أولًا من «إضافة أو حذف صنف».',
            key: Key('pay-no-item-${block.id}'),
            style: Theme.of(context).textTheme.bodyLarge,
          )
        else
          DropdownButtonFormField<String>(
            key: Key('pay-item-piece-${block.id}'),
            initialValue: block.itemId,
            isExpanded: true,
            decoration: ledgerFieldDecoration(
              context,
              label: block.type == _bullion ? 'صنف السبائك' : 'صنف الجنيهات',
            ).copyWith(errorText: block.itemMissing ? 'اختر الصنف.' : null),
            items: [
              for (final item in pieceItems)
                DropdownMenuItem(value: item.id, child: Text(item.label)),
            ],
            onChanged: (value) => setState(() {
              if (block.type == _bullion) {
                block.denominationId = value;
              } else {
                block.coinId = value;
              }
              block.itemMissing = false;
            }),
          ),
      ],
      if (block.type != null && !noItem) ...[
        const SizedBox(height: AppTokens.spaceSm),
        for (final karat in block.karats) ...[
          Row(
            key: Key('pay-item-row-${block.id}-$karat'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KaratLabel(karat),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: typed
                    ? inventoryField(
                        context: context,
                        controller: block.grams[karat]!,
                        label: 'الوزن',
                        fieldKey: Key('pay-item-grams-${block.id}-$karat'),
                        keyboard: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      )
                    : ListenableBuilder(
                        listenable: block.counts[karat]!,
                        builder: (context, _) => InputDecorator(
                          key: Key('pay-item-computed-${block.id}-$karat'),
                          decoration: ledgerFieldDecoration(
                            context,
                            label: 'الوزن',
                          ),
                          child: Text(
                            displayMilligrams(_weightOf(block, karat)),
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: inventoryField(
                  context: context,
                  controller: block.counts[karat]!,
                  label: 'الكمية',
                  fieldKey: Key('pay-item-count-${block.id}-$karat'),
                  keyboard: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.spaceSm),
        ],
        if (hidden.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              key: Key('pay-item-more-${block.id}'),
              selected: block.moreKarats,
              onSelected: (value) => setState(() => block.moreKarats = value),
              label: Text('عيارات أخرى (${hidden.join('، ')})'),
            ),
          ),
      ],
      const SizedBox(height: AppTokens.spaceMd),
    ];
  }
}

class _KaratLabel extends StatelessWidget {
  const _KaratLabel(this.karat);

  final int karat;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 64,
    child: Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        'عيار $karat',
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );
}
