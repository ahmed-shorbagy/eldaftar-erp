// The owner's buttons above the «الجرد الفوري» table (feedback of 2026-11-24):
// «إضافة أو تعديل وزنة», «إضافة أو حذف صنف» and «إضافة أو تعديل نقدية», with
// the old app's fields.
import 'package:flutter/material.dart';

import '../../../theme/amount_format.dart';
import '../../../theme/app_tokens.dart';
import '../../daily_ledger/domain/jewelry_items.dart';
import '../../daily_ledger/domain/opening_catalog.dart';
import '../../daily_ledger/domain/quantities.dart';
import '../../daily_ledger/presentation/ledger_form_fields.dart';
import '../../daily_ledger/presentation/opening_copy.dart';
import '../application/inventory_gateway.dart';
import '../domain/inventory_models.dart';
import 'command_host.dart';
import 'inventory_forms.dart';
import 'inventory_input.dart';
import 'inventory_widgets.dart';

const _coins = 'جنيهات';
const _bullion = 'سبائك';
const _scrap = 'كسر';

/// The type list of the old dialog: coins, bullion and scrap, then the items.
/// [states] holds the names the owner added or deleted.
List<String> weightAdjustTypes(
  Iterable<String> itemNames, {
  ItemNameStates states = const {},
}) => [
  _coins,
  _bullion,
  _scrap,
  ...shopJewelryItems(states, alsoKnown: itemNames),
];

/// The form's own summary of a reviewed command, in the owner's words.
class QuickReviewSummary extends StatelessWidget {
  const QuickReviewSummary({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('quick-review'),
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  line,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Text(
              'لم تُحفظ بعد. اضغط «تأكيد العملية» للحفظ.',
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

class WeightAdjustForm extends StatefulWidget {
  const WeightAdjustForm({
    super.key,
    required this.scope,
    this.itemNames = const [],
    this.itemStates = const {},
    this.denominations = const [],
    this.coins = const [],
    this.initialAdd,
    this.initialType,
  });

  final InventoryFormScope scope;

  /// Opens the form on an operation and a type, as after a new item is added.
  final bool? initialAdd;
  final String? initialType;

  /// Items already on the table, so a shop's own item can be chosen.
  final List<String> itemNames;

  /// Names the owner added or deleted with «إضافة أو حذف صنف».
  final ItemNameStates itemStates;
  final List<CatalogDenomination> denominations;
  final List<CatalogCoin> coins;

  @override
  State<WeightAdjustForm> createState() => _WeightAdjustFormState();
}

class _WeightAdjustFormState extends State<WeightAdjustForm>
    with InvalidatesReview {
  bool? _add;
  String? _type;
  String? _denominationId;
  String? _coinId;
  bool _itemMissing = false;
  bool _moreKarats = false;
  final _grams = <int, TextEditingController>{};
  final _counts = <int, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    for (final karat in const [14, 18, 21, 22, 24]) {
      _grams[karat] = TextEditingController();
      _counts[karat] = TextEditingController();
    }
    bindReview([..._grams.values, ..._counts.values]);
    _type = widget.initialType;
    _setOperation(widget.initialAdd);
  }

  /// In «خصم» the count starts at zero by itself and he edits it (owner
  /// answer of 2026-11-25); in «إضافة» it starts empty.
  void _setOperation(bool? add) {
    _add = add;
    for (final controller in _counts.values) {
      final text = controller.text.trim();
      if (add == false && text.isEmpty) controller.text = '0';
      if (add != false && text == '0') controller.clear();
    }
  }

  /// The weight of one piece of the chosen bullion or coin item.
  BigInt? get _pieceWeight {
    final id = _itemId;
    if (id == null) return null;
    if (_type == _bullion) {
      for (final item in widget.denominations) {
        if (item.id == id) return item.nominalMilligrams;
      }
    }
    if (_type == _coins) {
      for (final item in widget.coins) {
        if (item.id == id) return item.nominalMilligrams;
      }
    }
    return null;
  }

  /// Bullion and coins have a known weight: he enters the count and the
  /// weight is the count times the item's weight (owner answers of
  /// 2026-11-25). Only an older coin item saved without a weight is typed.
  bool get _typedWeight =>
      !_needsItem ||
      (_itemId != null && (_pieceWeight ?? BigInt.zero) <= BigInt.zero);

  BigInt? _countOf(int karat) {
    final text = _counts[karat]!.text.trim();
    return readCount(text) ??
        (_add == false && (text.isEmpty || BigInt.tryParse(text) == BigInt.zero)
            ? BigInt.zero
            : null);
  }

  bool _countEntered(int karat) {
    final text = _counts[karat]!.text.trim();
    return text.isNotEmpty && BigInt.tryParse(text) != BigInt.zero;
  }

  BigInt _weightOf(int karat) {
    if (_typedWeight) return readGrams(_grams[karat]!.text) ?? BigInt.zero;
    final unit = _pieceWeight;
    final count = readCount(_counts[karat]!.text);
    if (unit == null || count == null) return BigInt.zero;
    return unit * count;
  }

  @override
  void dispose() {
    revision.dispose();
    for (final controller in [..._grams.values, ..._counts.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  String get _category => switch (_type) {
    _coins => 'coin',
    _bullion => 'bullion',
    _scrap => 'scrap',
    _ => 'worked_jewelry',
  };

  /// Karats the type can hold, in the owner's order: 18 and 21 first.
  List<int> get _allKarats => switch (_category) {
    'coin' => const [21],
    'bullion' => const [24],
    'scrap' => const [18, 21, 14, 22, 24],
    _ => const [18, 21, 14, 22],
  };

  List<int> get _karats =>
      _moreKarats ? _allKarats : _allKarats.take(2).toList();

  /// Bullion and coins are kept by item: he chooses which item the weight
  /// goes to or comes from.
  bool get _needsItem => _type == _bullion || _type == _coins;

  /// The shop's own bullion or coin items for the chosen type.
  List<({String id, String label})> get _pieceItems => switch (_type) {
    _bullion => [
      for (final item in widget.denominations)
        if (item.active) (id: item.id, label: item.label),
    ],
    _coins => [
      for (final item in widget.coins)
        if (item.active) (id: item.id, label: item.label),
    ],
    _ => const [],
  };

  String? get _itemId => switch (_type) {
    _bullion => _denominationId,
    _coins => _coinId,
    _ => null,
  };

  String get _itemName {
    for (final item in _pieceItems) {
      if (item.id == _itemId) return item.label;
    }
    return _type ?? '';
  }

  List<AdditionLine> _lines() {
    final scrap = _category == 'scrap';
    return [
      for (final karat in _karats)
        if ((_typedWeight && _grams[karat]!.text.trim().isNotEmpty) ||
            (!scrap && _countEntered(karat)))
          AdditionLine(
            itemName: _itemName,
            category: _category,
            karat: karat,
            milligrams: _weightOf(karat),
            // A deduction may leave the count at zero.
            count: scrap ? null : _countOf(karat),
            denominationId: _type == _bullion ? _denominationId : null,
            coinTypeId: _type == _coins ? _coinId : null,
          ),
    ];
  }

  InventoryResult<ReviewedCommand> _review(DayAnchor day) {
    final add = _add;
    if (add == null || _type == null) {
      return const InventoryRejected(InventoryIssueCode.emptyCommand);
    }
    if (_needsItem && !_pieceItems.any((item) => item.id == _itemId)) {
      if (!_itemMissing) setState(() => _itemMissing = true);
      return const InventoryRejected(InventoryIssueCode.itemRequired);
    }
    final lines = _lines();
    return add
        ? reviewAddition(day: day, reason: 'إضافة وزنة', lines: lines)
        : reviewItemDeduction(day: day, reason: 'خصم وزنة', lines: lines);
  }

  List<String> _summary() {
    final verb = _add == true ? 'إضافة' : 'خصم';
    return [
      for (final line in _lines())
        '$verb ${displayMilligrams(line.milligrams)} جرام'
            '${line.count != null && line.count! > BigInt.zero ? ' و${line.count} قطعة' : ''}'
            ': ${line.itemName} عيار ${line.karat}',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scrap = _category == 'scrap';
    final hidden = _allKarats.skip(2).toList();
    final pieceItems = _pieceItems;
    // Nothing can be entered for bullion or coins before an item exists.
    final noItem = _needsItem && pieceItems.isEmpty;
    return CommandHost(
      title: 'إضافة أو تعديل وزنة',
      readOnly: widget.scope.readOnly,
      flow: widget.scope.flow,
      userId: widget.scope.userId,
      shopId: widget.scope.shopId,
      day: widget.scope.day,
      reloadDay: widget.scope.reloadDay,
      openDay: widget.scope.openDay,
      onConfirmed: widget.scope.onConfirmed,
      watched: [revision],
      canReview: !noItem,
      reviewBuilder: (_) => QuickReviewSummary(lines: _summary()),
      fields: [
        DropdownButtonFormField<bool>(
          key: const Key('weight-operation'),
          initialValue: _add,
          isExpanded: true,
          decoration: ledgerFieldDecoration(context, label: 'اختيار العملية'),
          items: const [
            DropdownMenuItem(value: true, child: Text('إضافة')),
            DropdownMenuItem(value: false, child: Text('خصم')),
          ],
          onChanged: (value) => setState(() => _setOperation(value)),
        ),
        const SizedBox(height: AppTokens.spaceMd),
        DropdownButtonFormField<String>(
          key: const Key('weight-type'),
          initialValue: _type,
          isExpanded: true,
          decoration: ledgerFieldDecoration(context, label: 'اختيار النوع'),
          items: [
            for (final type in weightAdjustTypes(
              widget.itemNames,
              states: widget.itemStates,
            ))
              DropdownMenuItem(value: type, child: Text(type)),
          ],
          onChanged: (value) => setState(() {
            _type = value;
            _denominationId = null;
            _coinId = null;
            _itemMissing = false;
            _moreKarats = false;
          }),
        ),
        if (_needsItem) ...[
          const SizedBox(height: AppTokens.spaceMd),
          if (noItem)
            Text(
              _type == _bullion
                  ? 'لا توجد أصناف سبائك. أضف الصنف أولًا من «إضافة أو حذف صنف».'
                  : 'لا توجد أصناف جنيهات. أضف الصنف أولًا من «إضافة أو حذف صنف».',
              key: const Key('weight-no-item'),
              style: theme.textTheme.bodyLarge,
            )
          else
            DropdownButtonFormField<String>(
              key: Key(
                _type == _bullion ? 'weight-bullion-item' : 'weight-coin-item',
              ),
              initialValue: _itemId,
              isExpanded: true,
              decoration: ledgerFieldDecoration(
                context,
                label: _type == _bullion ? 'صنف السبائك' : 'صنف الجنيهات',
              ).copyWith(errorText: _itemMissing ? 'اختر الصنف.' : null),
              items: [
                for (final item in pieceItems)
                  DropdownMenuItem(value: item.id, child: Text(item.label)),
              ],
              onChanged: (value) => setState(() {
                if (_type == _bullion) {
                  _denominationId = value;
                } else {
                  _coinId = value;
                }
                _itemMissing = false;
              }),
            ),
        ],
        if (_type != null && !noItem) ...[
          const SizedBox(height: AppTokens.spaceMd),
          for (final karat in _karats) ...[
            Row(
              key: Key('weight-row-$karat'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'عيار $karat',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                Expanded(
                  child: _typedWeight
                      ? inventoryField(
                          context: context,
                          controller: _grams[karat]!,
                          label: 'الوزن',
                          fieldKey: Key('weight-grams-$karat'),
                          keyboard: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        )
                      : ListenableBuilder(
                          listenable: _counts[karat]!,
                          builder: (context, _) => InputDecorator(
                            key: Key('weight-computed-$karat'),
                            decoration: ledgerFieldDecoration(
                              context,
                              label: 'الوزن',
                            ),
                            child: Text(displayMilligrams(_weightOf(karat))),
                          ),
                        ),
                ),
                if (!scrap) ...[
                  const SizedBox(width: AppTokens.spaceSm),
                  Expanded(
                    child: inventoryField(
                      context: context,
                      controller: _counts[karat]!,
                      label: 'الكمية',
                      fieldKey: Key('weight-count-$karat'),
                      keyboard: TextInputType.number,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppTokens.spaceSm),
          ],
          if (hidden.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilterChip(
                key: const Key('weight-more-karats'),
                selected: _moreKarats,
                onSelected: (value) => setState(() => _moreKarats = value),
                label: Text('عيارات أخرى (${hidden.join('، ')})'),
              ),
            ),
        ],
      ],
      onReview: _review,
    );
  }
}

class CashAdjustForm extends StatefulWidget {
  const CashAdjustForm({super.key, required this.scope});

  final InventoryFormScope scope;

  @override
  State<CashAdjustForm> createState() => _CashAdjustFormState();
}

class _CashAdjustFormState extends State<CashAdjustForm>
    with InvalidatesReview {
  final _amount = TextEditingController();
  bool? _add;
  String _method = 'cash';

  @override
  void initState() {
    super.initState();
    bindReview([_amount]);
  }

  @override
  void dispose() {
    revision.dispose();
    _amount.dispose();
    super.dispose();
  }

  BigInt? get _piastres => readPounds(_amount.text);

  InventoryResult<ReviewedCommand> _review(DayAnchor day) {
    final add = _add;
    final amount = _piastres;
    if (add == null) {
      return const InventoryRejected(InventoryIssueCode.emptyCommand);
    }
    if (amount == null) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    return reviewCashAdjustment(
      day: day,
      reason: add ? 'إضافة نقدية' : 'خصم نقدية',
      method: _method,
      piastres: add ? amount : -amount,
    );
  }

  List<String> _summary() {
    final amount = _piastres ?? BigInt.zero;
    final method = CashMethod.byCode(_method);
    return [
      '${_add == true ? 'إضافة' : 'خصم'} '
          '${displayPounds(signedDecimalText(amount, 2))} جنيه'
          ': ${method == null ? _method : cashMethodLabel(method)}',
    ];
  }

  @override
  Widget build(BuildContext context) {
    return CommandHost(
      title: 'إضافة أو تعديل نقدية',
      readOnly: widget.scope.readOnly,
      flow: widget.scope.flow,
      userId: widget.scope.userId,
      shopId: widget.scope.shopId,
      day: widget.scope.day,
      reloadDay: widget.scope.reloadDay,
      openDay: widget.scope.openDay,
      onConfirmed: widget.scope.onConfirmed,
      watched: [revision],
      reviewBuilder: (_) => QuickReviewSummary(lines: _summary()),
      fields: [
        DropdownButtonFormField<bool>(
          key: const Key('cash-operation'),
          initialValue: _add,
          isExpanded: true,
          decoration: ledgerFieldDecoration(context, label: 'اختيار العملية'),
          items: const [
            DropdownMenuItem(value: true, child: Text('إضافة')),
            DropdownMenuItem(value: false, child: Text('خصم')),
          ],
          onChanged: (value) => setState(() => _add = value),
        ),
        const SizedBox(height: AppTokens.spaceMd),
        DropdownButtonFormField<String>(
          key: const Key('cash-method'),
          initialValue: _method,
          isExpanded: true,
          decoration: ledgerFieldDecoration(context, label: 'طريقة الدفع'),
          items: [
            for (final method in CashMethod.canonicalOrder)
              DropdownMenuItem(
                value: method.code,
                child: Text(cashMethodLabel(method)),
              ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _method = value);
          },
        ),
        const SizedBox(height: AppTokens.spaceMd),
        inventoryField(
          context: context,
          controller: _amount,
          cashAmount: true,
          label: 'أدخل المبلغ',
          fieldKey: const Key('cash-amount'),
          action: TextInputAction.done,
        ),
      ],
      onReview: _review,
    );
  }
}

const _items = 'أصناف';

/// «إضافة أو حذف صنف»: a name such as «أقفال», a bullion item by its weight,
/// or a coin item; «حذف» offers the items that exist.
class ItemEditForm extends StatefulWidget {
  const ItemEditForm({
    super.key,
    required this.scope,
    this.itemNames = const [],
    this.itemStates = const {},
    this.stockedNames = const {},
    this.denominations = const [],
    this.coins = const [],
  });

  final InventoryFormScope scope;

  /// Names that hold stock today, shown although the owner did not add them.
  final List<String> itemNames;
  final ItemNameStates itemStates;

  /// Names that still hold weight or pieces: they cannot be deleted yet.
  final Set<String> stockedNames;
  final List<CatalogDenomination> denominations;
  final List<CatalogCoin> coins;

  @override
  State<ItemEditForm> createState() => _ItemEditFormState();
}

class _ItemEditFormState extends State<ItemEditForm> with InvalidatesReview {
  final _name = TextEditingController();
  final _grams = TextEditingController();
  bool? _add;
  String _type = _items;
  String? _chosen;

  @override
  void initState() {
    super.initState();
    bindReview([_name, _grams]);
  }

  @override
  void dispose() {
    revision.dispose();
    _name.dispose();
    _grams.dispose();
    super.dispose();
  }

  String get _kind => switch (_type) {
    _bullion => 'bullion',
    _coins => 'coin',
    _ => 'jewelry',
  };

  /// What «حذف» offers for the chosen type.
  List<String> get _existing => switch (_kind) {
    'bullion' => [
      for (final item in widget.denominations)
        if (item.active) item.label,
    ],
    'coin' => [
      for (final item in widget.coins)
        if (item.active) item.label,
    ],
    _ => shopJewelryItems(widget.itemStates, alsoKnown: widget.itemNames),
  };

  BigInt? get _weight => readGrams(_grams.text);

  /// A bullion item is named by its weight, as the owner says it.
  String get _newName => switch (_kind) {
    'bullion' => _weight == null ? '' : '${displayMilligrams(_weight!)} جرام',
    'coin' => _name.text.trim(),
    _ => canonicalJewelryName(_name.text),
  };

  InventoryResult<ReviewedCommand> _review(DayAnchor day) {
    final add = _add;
    if (add == null) {
      return const InventoryRejected(InventoryIssueCode.emptyCommand);
    }
    if (!add) {
      final chosen = _chosen;
      if (chosen == null || !_existing.contains(chosen)) {
        return const InventoryRejected(InventoryIssueCode.emptyCommand);
      }
      if (_kind == 'jewelry' && widget.stockedNames.contains(chosen)) {
        return const InventoryRejected(InventoryIssueCode.itemHasStock);
      }
      return reviewItemChange(
        day: day,
        add: false,
        itemKind: _kind,
        name: chosen,
      );
    }
    // Say what is missing, not only that something is wrong.
    if (_kind != 'bullion' && _name.text.trim().isEmpty) {
      return const InventoryRejected(InventoryIssueCode.nameRequired);
    }
    if (_kind != 'jewelry' && _grams.text.trim().isEmpty) {
      return const InventoryRejected(InventoryIssueCode.weightRequired);
    }
    if (_kind != 'jewelry' && _weight == null) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    final name = _newName;
    if (name.isEmpty ||
        (_kind == 'jewelry' &&
            (reservedItemNames.contains(name) || isPooledOpeningItem(name)))) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (_existing.contains(name)) {
      return const InventoryRejected(InventoryIssueCode.itemExists);
    }
    return reviewItemChange(
      day: day,
      add: true,
      itemKind: _kind,
      name: name,
      nominalMilligrams: _kind == 'jewelry' ? null : _weight,
    );
  }

  List<String> _summary(ReviewedCommand review) {
    final name = review.payload['name'] as String;
    final verb = review.payload['action'] == 'add' ? 'إضافة' : 'حذف';
    final wire = review.payload['nominal_milligrams'];
    final weight = wire is String ? BigInt.tryParse(wire) : null;
    return [
      switch (review.payload['item_kind']) {
        'bullion' => '$verb صنف سبائك: $name',
        'coin' =>
          '$verb صنف جنيهات: $name'
              '${weight == null ? '' : ' (${displayMilligrams(weight)} جرام)'}',
        _ => '$verb صنف: $name',
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final existing = _existing;
    return CommandHost(
      title: 'إضافة أو حذف صنف',
      readOnly: widget.scope.readOnly,
      flow: widget.scope.flow,
      userId: widget.scope.userId,
      shopId: widget.scope.shopId,
      day: widget.scope.day,
      reloadDay: widget.scope.reloadDay,
      openDay: widget.scope.openDay,
      onConfirmed: widget.scope.onConfirmed,
      watched: [revision],
      reviewBuilder: (review) => QuickReviewSummary(lines: _summary(review)),
      // A new item is entered with its count and karats (owner answer of
      // 2026-11-25): once the name is saved, the weight form opens on it.
      savedBuilder: (review) {
        if (review.payload['action'] != 'add' ||
            review.payload['item_kind'] != 'jewelry') {
          return null;
        }
        final name = review.payload['name'] as String;
        return FilledButton(
          key: const Key('item-add-weight'),
          onPressed: () => Navigator.of(context).pushReplacement<bool, bool>(
            MaterialPageRoute(
              builder: (_) => WeightAdjustForm(
                scope: widget.scope,
                itemNames: widget.itemNames,
                itemStates: {...widget.itemStates, name: true},
                denominations: widget.denominations,
                coins: widget.coins,
                initialAdd: true,
                initialType: name,
              ),
            ),
            result: true,
          ),
          child: Text('إضافة وزنة وعدد «$name»'),
        );
      },
      fields: [
        DropdownButtonFormField<bool>(
          key: const Key('item-operation'),
          initialValue: _add,
          isExpanded: true,
          decoration: ledgerFieldDecoration(context, label: 'اختيار العملية'),
          items: const [
            DropdownMenuItem(value: true, child: Text('إضافة')),
            DropdownMenuItem(value: false, child: Text('حذف')),
          ],
          onChanged: (value) => setState(() {
            _add = value;
            _chosen = null;
          }),
        ),
        const SizedBox(height: AppTokens.spaceMd),
        DropdownButtonFormField<String>(
          key: const Key('item-type'),
          initialValue: _type,
          isExpanded: true,
          decoration: ledgerFieldDecoration(context, label: 'اختيار النوع'),
          items: const [
            DropdownMenuItem(value: _items, child: Text(_items)),
            DropdownMenuItem(value: _bullion, child: Text(_bullion)),
            DropdownMenuItem(value: _coins, child: Text(_coins)),
          ],
          onChanged: (value) => setState(() {
            _type = value ?? _items;
            _chosen = null;
          }),
        ),
        if (_add == true) ...[
          if (_kind != 'bullion') ...[
            const SizedBox(height: AppTokens.spaceMd),
            inventoryField(
              context: context,
              controller: _name,
              label: 'اسم الصنف',
              fieldKey: const Key('item-name'),
              maxLength: 120,
              action: _kind == 'coin'
                  ? TextInputAction.next
                  : TextInputAction.done,
            ),
          ],
          if (_kind != 'jewelry') ...[
            const SizedBox(height: AppTokens.spaceMd),
            inventoryField(
              context: context,
              controller: _grams,
              label: 'الوزن',
              fieldKey: const Key('item-grams'),
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              action: TextInputAction.done,
            ),
          ],
        ],
        if (_add == false) ...[
          const SizedBox(height: AppTokens.spaceMd),
          if (existing.isEmpty)
            Text(
              'لا توجد أصناف للحذف.',
              key: const Key('item-none'),
              style: Theme.of(context).textTheme.bodyLarge,
            )
          else
            DropdownButtonFormField<String>(
              key: Key('item-existing-$_kind'),
              initialValue: _chosen,
              isExpanded: true,
              decoration: ledgerFieldDecoration(context, label: 'اختيار الصنف'),
              items: [
                for (final name in existing)
                  DropdownMenuItem(value: name, child: Text(name)),
              ],
              onChanged: (value) => setState(() => _chosen = value),
            ),
        ],
      ],
      onReview: _review,
    );
  }
}
