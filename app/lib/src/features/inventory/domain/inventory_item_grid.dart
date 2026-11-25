// Item × karat aggregate for «الجرد الفوري» (ADR 0043 / ADR 0044).

import '../../daily_ledger/domain/gold_metrics.dart';
import '../../daily_ledger/domain/jewelry_items.dart';

final class InventoryGridCell {
  const InventoryGridCell({
    required this.count,
    required this.countKnown,
    required this.milligrams,
  });

  final BigInt count;
  final bool countKnown;
  final BigInt milligrams;
}

final class InventoryGridRow {
  const InventoryGridRow({required this.itemName, required this.cells});

  final String itemName;
  final Map<int, InventoryGridCell> cells;
}

final class InventoryItemGrid {
  const InventoryItemGrid({
    required this.rows,
    required this.scrapByKarat,
    required this.totals,
  });

  final List<InventoryGridRow> rows;
  final Map<int, BigInt> scrapByKarat;
  final Map<int, InventoryGridCell> totals;
}

const inventoryDefaultKaratOrder = <int>[18, 21, 22, 14];

List<int> visibleInventoryKarats(List<int> order, {required bool expanded}) {
  if (order.length < 2) return List<int>.from(inventoryDefaultKaratOrder);
  if (expanded) return List<int>.from(order);
  return order.take(2).toList(growable: false);
}

List<int> parseInventoryKaratOrder(List<String>? saved) {
  if (saved == null || saved.length != inventoryDefaultKaratOrder.length) {
    return List<int>.from(inventoryDefaultKaratOrder);
  }
  final parsed = <int>[];
  for (final raw in saved) {
    final value = int.tryParse(raw);
    if (value == null) return List<int>.from(inventoryDefaultKaratOrder);
    parsed.add(value);
  }
  final expected = inventoryDefaultKaratOrder.toSet();
  if (parsed.toSet().length != parsed.length ||
      parsed.toSet().difference(expected).isNotEmpty ||
      expected.difference(parsed.toSet()).isNotEmpty) {
    return List<int>.from(inventoryDefaultKaratOrder);
  }
  return parsed;
}

/// Built-in table order: the 11 jewelry names, zeros allowed. Coins have their
/// own cards since the owner feedback of 2026-11-24.
const inventoryBuiltinRowOrder = <String>[...jewelryBuiltIns];

bool _holdsStock(InventoryGridRow row) => row.cells.values.any(
  (cell) => cell.milligrams != BigInt.zero || cell.count != BigInt.zero,
);

/// The table's rows: the built-in names in the old app's order with zeros
/// allowed, then the shop's own names. [states] holds the names the owner
/// added (shown with zeros before they have stock) and the ones he deleted
/// (left out, unless they still hold weight or pieces).
List<InventoryGridRow> orderInventoryGridRows(
  Iterable<InventoryGridRow> rows, {
  ItemNameStates states = const {},
}) {
  final byName = <String, InventoryGridRow>{};
  for (final row in rows) {
    final name = canonicalJewelryName(row.itemName);
    final existing = byName[name];
    if (existing == null) {
      byName[name] = InventoryGridRow(itemName: name, cells: {...row.cells});
      continue;
    }
    final merged = Map<int, InventoryGridCell>.from(existing.cells);
    for (final entry in row.cells.entries) {
      final prior = merged[entry.key];
      if (prior == null) {
        merged[entry.key] = entry.value;
      } else {
        merged[entry.key] = InventoryGridCell(
          count: prior.count + entry.value.count,
          countKnown: prior.countKnown && entry.value.countKnown,
          milligrams: prior.milligrams + entry.value.milligrams,
        );
      }
    }
    byName[name] = InventoryGridRow(itemName: name, cells: merged);
  }

  final ordered = <InventoryGridRow>[];
  for (final name in inventoryBuiltinRowOrder) {
    final row =
        byName.remove(name) ??
        InventoryGridRow(itemName: name, cells: const {});
    if (states[name] == false && !_holdsStock(row)) continue;
    ordered.add(row);
  }
  final opening = byName.remove(pooledOpeningItemName);
  for (final entry in states.entries) {
    if (entry.value &&
        !isPooledOpeningItem(entry.key) &&
        !reservedItemNames.contains(entry.key)) {
      byName.putIfAbsent(
        entry.key,
        () => InventoryGridRow(itemName: entry.key, cells: const {}),
      );
    }
  }
  final rest = byName.values.toList()
    ..sort((a, b) => a.itemName.compareTo(b.itemName));
  // The shop's own names: those he added, and any that hold stock.
  ordered.addAll(
    rest.where((row) => states[row.itemName] == true || _holdsStock(row)),
  );
  if (opening != null && _holdsStock(opening)) ordered.add(opening);
  return ordered;
}

/// [grid] with the owner's added and deleted names applied to its rows.
InventoryItemGrid applyItemNameStates(
  InventoryItemGrid grid,
  ItemNameStates states,
) {
  if (states.isEmpty) return grid;
  final rows = orderInventoryGridRows(grid.rows, states: states);
  return InventoryItemGrid(
    rows: rows,
    scrapByKarat: grid.scrapByKarat,
    totals: inventoryGridTotals(rows),
  );
}

Map<int, InventoryGridCell> inventoryGridTotals(
  Iterable<InventoryGridRow> rows,
) {
  final milligrams = <int, BigInt>{};
  final counts = <int, BigInt>{};
  final known = <int, bool>{};
  for (final row in rows) {
    for (final entry in row.cells.entries) {
      milligrams[entry.key] =
          (milligrams[entry.key] ?? BigInt.zero) + entry.value.milligrams;
      counts[entry.key] =
          (counts[entry.key] ?? BigInt.zero) + entry.value.count;
      known[entry.key] = (known[entry.key] ?? true) && entry.value.countKnown;
    }
  }
  return {
    for (final karat in milligrams.keys)
      karat: InventoryGridCell(
        count: counts[karat] ?? BigInt.zero,
        countKnown: known[karat] ?? true,
        milligrams: milligrams[karat] ?? BigInt.zero,
      ),
  };
}

/// One figure in the «الجرد الفوري» carousel (ADR 0044 C-D5, owner feedback
/// of 2026-11-24).
final class InventoryFigure {
  const InventoryFigure({
    required this.id,
    required this.label,
    required this.milligrams,
    this.count,
    this.detail = false,
    this.karatSources,
  });

  final String id;
  final String label;
  final BigInt milligrams;

  /// Pieces for a count figure; piastres for the cash figure.
  final BigInt? count;

  /// Tapping the figure opens the breakdown behind it.
  final bool detail;

  /// The weights behind a total shown in karat 21. Set only on the totals the
  /// owner asked to convert («التحييف») to another karat.
  final List<({int karat, BigInt milligrams})>? karatSources;

  bool get convertible => karatSources != null;
}

/// Karats a convertible total can be shown in.
const inventoryConversionKarats = <int>[14, 18, 21, 22, 24];

/// The label of a convertible total when shown in [karat].
String inventoryFigureLabel(InventoryFigure figure, int karat) =>
    switch (figure.id) {
      'scrap_as_21' => 'اجمالي الكسر $karat',
      'weight_21' => 'اجمالي الوزنة $karat',
      'trader_weight' => 'وزنة التجار $karat',
      'original_weight' => 'الوزنة الأصلية $karat',
      _ => figure.label,
    };

/// A convertible total in [karat]: Σ(mg × source karat) ÷ [karat], rounded
/// once at the displayed second decimal, as on the daily ledger.
BigInt inventoryFigureMilligrams(InventoryFigure figure, int karat) {
  final sources = figure.karatSources;
  if (sources == null) return figure.milligrams;
  return normalizedGoldCentigrams(sources, karat) * BigInt.from(10);
}

/// Default card order: the old app's order with the owner's additions.
const inventoryDefaultFigureOrder = <String>[
  'karat_18',
  'karat_21',
  'karat_22',
  'karat_14',
  'bullion_count',
  'bullion_weight',
  'coin_count',
  'coin_weight',
  'cash',
  'scrap_18',
  'scrap_21',
  'scrap_22',
  'scrap_14',
  'scrap_24',
  'scrap_as_21',
  'weight_21',
  'trader_weight',
  'original_weight',
];

/// A saved order keeps its known cards; cards it does not name follow in the
/// default order, so a new card is never lost.
List<String> parseInventoryFigureOrder(List<String>? saved) {
  final known = inventoryDefaultFigureOrder.toSet();
  final order = <String>[];
  for (final id in saved ?? const <String>[]) {
    if (known.contains(id) && !order.contains(id)) order.add(id);
  }
  for (final id in inventoryDefaultFigureOrder) {
    if (!order.contains(id)) order.add(id);
  }
  return order;
}

List<InventoryFigure> orderInventoryFigures(
  List<InventoryFigure> figures,
  List<String> order,
) {
  final byId = {for (final figure in figures) figure.id: figure};
  return [
    for (final id in parseInventoryFigureOrder(order))
      if (byId[id] != null) byId[id]!,
  ];
}

BigInt _mgFor(
  Iterable<({String category, int karat, BigInt milligrams, BigInt? count})>
  buckets, {
  required String category,
  int? karat,
}) {
  var total = BigInt.zero;
  for (final bucket in buckets) {
    if (bucket.category == category &&
        (karat == null || bucket.karat == karat)) {
      total += bucket.milligrams;
    }
  }
  return total;
}

BigInt _countFor(
  Iterable<({String category, int karat, BigInt milligrams, BigInt? count})>
  buckets, {
  required String category,
}) {
  var total = BigInt.zero;
  for (final bucket in buckets) {
    if (bucket.category == category) {
      total += bucket.count ?? BigInt.zero;
    }
  }
  return total;
}

BigInt _to21(Iterable<({int karat, BigInt milligrams})> weights) =>
    normalizedGoldCentigrams(weights, 21) * BigInt.from(10);

/// The cards of «الجرد الفوري» (owner answers of 2026-11-25).
///
/// «اجمالي الوزنة» is everything in the shop: items, bullion, coins and scrap.
/// [traderWeights] is the weight received from traders, by karat. «الوزنة
/// الأصلية» is the total without the traders' weight.
List<InventoryFigure> inventoryFigures(
  Iterable<({String category, int karat, BigInt milligrams, BigInt? count})>
  buckets,
  Map<String, BigInt> cash, {
  Iterable<({int karat, BigInt milligrams})> traderWeights = const [],
}) {
  final list = buckets.toList(growable: false);
  var cashTotal = BigInt.zero;
  for (final value in cash.values) {
    cashTotal += value;
  }

  final shopSources = [
    for (final b in list)
      if (b.category == 'worked_jewelry' ||
          b.category == 'bullion' ||
          b.category == 'coin' ||
          b.category == 'scrap')
        (
          karat: b.category == 'bullion' ? 24 : b.karat,
          milligrams: b.milligrams,
        ),
  ];
  final scrapSources = [
    for (final b in list)
      if (b.category == 'scrap') (karat: b.karat, milligrams: b.milligrams),
  ];
  final traderSources = traderWeights.toList(growable: false);
  final originalSources = [
    ...shopSources,
    for (final t in traderSources) (karat: t.karat, milligrams: -t.milligrams),
  ];

  InventoryFigure karat(int value) => InventoryFigure(
    id: 'karat_$value',
    label: 'عيار $value',
    milligrams: _mgFor(list, category: 'worked_jewelry', karat: value),
  );
  InventoryFigure scrap(int value) => InventoryFigure(
    id: 'scrap_$value',
    label: 'الكسر $value',
    milligrams: _mgFor(list, category: 'scrap', karat: value),
  );

  return <InventoryFigure>[
    karat(18),
    karat(21),
    karat(22),
    karat(14),
    InventoryFigure(
      id: 'bullion_count',
      label: 'عدد السبائك',
      milligrams: BigInt.zero,
      count: _countFor(list, category: 'bullion'),
      detail: true,
    ),
    InventoryFigure(
      id: 'bullion_weight',
      label: 'وزن السبائك',
      milligrams: _mgFor(list, category: 'bullion'),
      detail: true,
    ),
    InventoryFigure(
      id: 'coin_count',
      label: 'عدد الجنيهات',
      milligrams: BigInt.zero,
      count: _countFor(list, category: 'coin'),
      detail: true,
    ),
    InventoryFigure(
      id: 'coin_weight',
      label: 'وزن الجنيهات',
      milligrams: _mgFor(list, category: 'coin'),
      detail: true,
    ),
    InventoryFigure(
      id: 'cash',
      label: 'اجمالي النقدية',
      milligrams: BigInt.zero,
      count: cashTotal,
      detail: true,
    ),
    scrap(18),
    scrap(21),
    scrap(22),
    scrap(14),
    scrap(24),
    InventoryFigure(
      id: 'scrap_as_21',
      label: 'اجمالي الكسر 21',
      milligrams: _to21(scrapSources),
      karatSources: scrapSources,
    ),
    InventoryFigure(
      id: 'weight_21',
      label: 'اجمالي الوزنة 21',
      milligrams: _to21(shopSources),
      karatSources: shopSources,
    ),
    InventoryFigure(
      id: 'trader_weight',
      label: 'وزنة التجار 21',
      milligrams: _to21(traderSources),
      karatSources: traderSources,
    ),
    InventoryFigure(
      id: 'original_weight',
      label: 'الوزنة الأصلية 21',
      milligrams: _to21(originalSources),
      karatSources: originalSources,
    ),
  ];
}
