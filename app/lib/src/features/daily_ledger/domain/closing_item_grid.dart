import 'closing_book.dart';
import 'jewelry_items.dart';
import 'opening_issue.dart';
import 'quantities.dart';

/// One row of the closing grid: an item name, its category, and its columns.
final class ClosingGridRow {
  const ClosingGridRow(
    this.name,
    this.category,
    this.karats, {
    this.weighable = true,
  });

  final String name;
  final String category;
  final List<int> karats;

  /// False for a bar or coin item: it is counted, not weighed (owner note A6
  /// of 2026-12-07).
  final bool weighable;
}

/// Why a closing cell cannot become an observation.
enum ClosingGridIssue { weightWithoutCount, countOutOfRange, invalidWeight }

/// Stock rows produced from the closing grid, or the first cell error.
sealed class ClosingGridDraft {
  const ClosingGridDraft();
}

final class ClosingGridReady extends ClosingGridDraft {
  const ClosingGridReady(this.stock);

  final List<Map<String, Object?>> stock;
}

final class ClosingGridRejected extends ClosingGridDraft {
  const ClosingGridRejected(this.issue);

  final ClosingGridIssue issue;
}

/// Builds the item rows and karat columns for closing.
///
/// [bookStock] is counts['stock'] (list of {category, karat, count, milligrams}).
/// [shopNames] are (name, category, karat) from InventoryGateway.products.
/// [states] are the names the owner added or deleted with «إضافة أو حذف صنف»:
/// a deleted item leaves the count and an added one is listed (owner answer
/// of 2026-11-25: «لما يتحذف هيتشال من تقفيل اليومية … من كل حتة»).
/// [tableNames] are the items on the «الجرد الفوري» table. When given, a shop
/// name outside it is not listed: the name typed for a weight received from
/// a trader is not an item.
final class ClosingItemGrid {
  const ClosingItemGrid({
    required this.jewelryKarats,
    required this.rows,
    this.zeroBuckets = const [],
  });

  static const builtInJewelry = jewelryBuiltIns;
  static const _jewelryOrder = [18, 21, 22, 14];

  /// Owner note A5 of 2026-12-07: «يدوس في يوجد عيار 14 و22 ويظهرله جدول تاني
  /// لكن ما يزحمش الدنيا». The main table is 18 and 21, always.
  static const mainKarats = [18, 21];

  /// The second table, shown by «يوجد عيار 14 و22».
  static const secondKarats = [22, 14];

  /// The count of `close_daily_ledger_day_v4` and of an employee's count:
  /// [jewelryNames] in [karats], then one row per bar and coin item, counted
  /// only. No bucket is filled with zeros: an empty cell is no row, and the
  /// server takes a karat with no row as none counted.
  factory ClosingItemGrid.forCount({
    required List<int> karats,
    required List<String> jewelryNames,
    List<ClosingPieceRow> pieces = const [],
  }) {
    return ClosingItemGrid(
      jewelryKarats: List.unmodifiable(karats),
      rows: [
        for (final name in jewelryNames)
          ClosingGridRow(name, 'worked_jewelry', karats),
        for (final piece in pieces)
          ClosingGridRow(piece.itemName, piece.category, [
            piece.karat,
          ], weighable: false),
      ],
    );
  }

  final List<int> jewelryKarats;
  final List<ClosingGridRow> rows;

  /// Book buckets whose recorded piece count is zero. The server needs a row
  /// for every bucket, so an untouched zero bucket is sent as a zero count.
  final List<(String category, int karat)> zeroBuckets;

  factory ClosingItemGrid.build({
    required List<Map<String, Object?>> bookStock,
    required List<({String name, String category, int karat})> shopNames,
    ItemNameStates states = const {},
    Set<String>? tableNames,
  }) {
    final jewelryKarats = [
      for (final karat in _jewelryOrder)
        if (bookStock.any(
          (row) => row['category'] == 'worked_jewelry' && row['karat'] == karat,
        ))
          karat,
    ];
    final rows = <ClosingGridRow>[];
    if (jewelryKarats.isNotEmpty) {
      final known = [
        for (final product in shopNames)
          if (product.category == 'worked_jewelry' &&
              jewelryKarats.contains(product.karat) &&
              (tableNames?.contains(canonicalJewelryName(product.name)) ??
                  true))
            product.name,
      ];
      for (final name in shopJewelryItems(states, alsoKnown: known)) {
        rows.add(ClosingGridRow(name, 'worked_jewelry', jewelryKarats));
      }
    }
    final coin = bookStock.where((row) => row['category'] == 'coin');
    if (coin.isNotEmpty) {
      rows.add(ClosingGridRow('جنيهات', 'coin', [coin.first['karat']! as int]));
    }
    if (bookStock.any((row) => row['category'] == 'bullion')) {
      rows.add(const ClosingGridRow('سبائك', 'bullion', [24]));
    }
    final zeroBuckets = [
      for (final row in bookStock)
        if (row['category'] is String &&
            row['karat'] is int &&
            BigInt.tryParse('${row['count']}') == BigInt.zero)
          (row['category']! as String, row['karat']! as int),
    ];
    return ClosingItemGrid(
      jewelryKarats: jewelryKarats,
      rows: rows,
      zeroBuckets: zeroBuckets,
    );
  }

  /// One stock observation per non-empty cell. An empty count is omitted.
  ClosingGridDraft toObservations(Map<(String, int), (String, String)> cells) {
    final stock = <Map<String, Object?>>[];
    for (final row in rows) {
      for (final karat in row.karats) {
        final cell = cells[(row.name, karat)];
        if (cell == null) continue;
        final countText = cell.$1.trim();
        final gramsText = row.weighable ? cell.$2.trim() : '';
        if (countText.isEmpty) {
          if (gramsText.isNotEmpty) {
            return const ClosingGridRejected(
              ClosingGridIssue.weightWithoutCount,
            );
          }
          continue;
        }
        if (!RegExp(r'^[0-9]{1,4}$').hasMatch(countText)) {
          return const ClosingGridRejected(ClosingGridIssue.countOutOfRange);
        }
        // «05» is read as 5.
        final canonical = BigInt.parse(countText).toString();
        final count = PieceCount.parseWire(canonical);
        if (count is! Accepted<PieceCount> || count.value.wire != canonical) {
          return const ClosingGridRejected(ClosingGridIssue.countOutOfRange);
        }
        final pieces = count.value;
        String? milligrams;
        if (gramsText.isNotEmpty) {
          final weight = Milligrams.parseGrams(gramsText);
          if (weight is! Accepted<Milligrams>) {
            return const ClosingGridRejected(ClosingGridIssue.invalidWeight);
          }
          milligrams = weight.value.wire;
          // The server takes a count of zero only with no weight, and a
          // weight of zero only with no pieces.
          if ((pieces.wire == '0') != (milligrams == '0')) {
            return ClosingGridRejected(
              pieces.wire == '0'
                  ? ClosingGridIssue.weightWithoutCount
                  : ClosingGridIssue.invalidWeight,
            );
          }
        }
        stock.add({
          'item_name': row.name,
          'category': row.category,
          'karat': karat,
          'count': pieces.wire,
          'milligrams': milligrams,
        });
      }
    }
    for (final (category, karat) in zeroBuckets) {
      final counted = stock.any(
        (row) => row['category'] == category && row['karat'] == karat,
      );
      if (counted) continue;
      final ClosingGridRow? named = rows
          .where(
            (row) => row.category == category && row.karats.contains(karat),
          )
          .firstOrNull;
      if (named == null) continue;
      stock.add({
        'item_name': named.name,
        'category': category,
        'karat': karat,
        'count': '0',
        'milligrams': null,
      });
    }
    return ClosingGridReady(stock);
  }
}
