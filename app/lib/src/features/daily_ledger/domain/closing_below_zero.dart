import 'closing_count_observation.dart';

/// A cash method whose balance is below zero.
typedef BelowZeroCash = ({String method, BigInt piastres});

/// A stock line, by item and karat, whose weight or count is below zero.
typedef BelowZeroStock = ({
  String itemName,
  String category,
  int karat,
  BigInt milligrams,
  BigInt count,
});

/// A scrap karat whose weight is below zero.
typedef BelowZeroScrap = ({int karat, BigInt milligrams});

/// The balances below zero on the day being closed (owner answer of
/// 2026-11-27: «هتظهرله رسالة إن هو في حاجة كذا كذا بالسالب وهو يدوس تخطي»).
///
/// The server sends the list and takes it back with «تخطي», so it closes
/// the day only for the list he was shown.
final class ClosingBelowZero {
  const ClosingBelowZero._(this.wire, this.cash, this.stock, this.scrap);

  static const none = ClosingBelowZero._(
    {'cash': <Object?>[], 'stock': <Object?>[], 'scrap': <Object?>[]},
    [],
    [],
    [],
  );

  /// The list as the server sent it. It goes back unchanged.
  final Map<String, Object?> wire;
  final List<BelowZeroCash> cash;
  final List<BelowZeroStock> stock;
  final List<BelowZeroScrap> scrap;

  bool get isEmpty => cash.isEmpty && stock.isEmpty && scrap.isEmpty;

  /// Reads `{cash: [...], stock: [...], scrap: [...]}`. Anything else, or a
  /// figure that is not below zero where one must be, is a format error: a
  /// list that cannot be shown is never skipped.
  static ClosingBelowZero parse(Object? value) {
    if (value is! Map ||
        value.length != 3 ||
        value['cash'] is! List ||
        value['stock'] is! List ||
        value['scrap'] is! List) {
      throw const FormatException('below_zero');
    }
    BigInt signed(Object? text) {
      if (text is! String ||
          !RegExp(r'^-?(0|[1-9][0-9]{0,18})$').hasMatch(text)) {
        throw const FormatException('below_zero');
      }
      return BigInt.parse(text);
    }

    int karatOf(Object? karat) {
      if (karat is! int || !const {14, 18, 21, 22, 24}.contains(karat)) {
        throw const FormatException('below_zero');
      }
      return karat;
    }

    final cash = <BelowZeroCash>[];
    for (final row in value['cash'] as List) {
      if (row is! Map || row['method'] is! String) {
        throw const FormatException('below_zero');
      }
      final piastres = signed(row['piastres']);
      if (!piastres.isNegative) throw const FormatException('below_zero');
      cash.add((method: row['method'] as String, piastres: piastres));
    }
    final stock = <BelowZeroStock>[];
    for (final row in value['stock'] as List) {
      if (row is! Map ||
          row['item_name'] is! String ||
          (row['item_name'] as String).trim().isEmpty ||
          !const {
            'worked_jewelry',
            'bullion',
            'coin',
          }.contains(row['category'])) {
        throw const FormatException('below_zero');
      }
      final milligrams = signed(row['milligrams']);
      final count = signed(row['count']);
      if (!milligrams.isNegative && !count.isNegative) {
        throw const FormatException('below_zero');
      }
      stock.add((
        itemName: row['item_name'] as String,
        category: row['category'] as String,
        karat: karatOf(row['karat']),
        milligrams: milligrams,
        count: count,
      ));
    }
    final scrap = <BelowZeroScrap>[];
    for (final row in value['scrap'] as List) {
      if (row is! Map) throw const FormatException('below_zero');
      final milligrams = signed(row['milligrams']);
      if (!milligrams.isNegative) throw const FormatException('below_zero');
      scrap.add((karat: karatOf(row['karat']), milligrams: milligrams));
    }
    return ClosingBelowZero._(
      Map<String, Object?>.from(value),
      List.unmodifiable(cash),
      List.unmodifiable(stock),
      List.unmodifiable(scrap),
    );
  }

  bool skipsCash(String method) => cash.any((line) => line.method == method);

  bool skipsScrap(int karat) => scrap.any((line) => line.karat == karat);
}

/// The count against the book after «تخطي». A balance below zero cannot be
/// counted, so it is left out: a cash method or a scrap karat below zero is
/// not compared, and a stock line below zero is taken out of its category
/// and karat before that bucket is compared. Everything else must equal the
/// book, as [closingObservationsMatch] requires. The server applies the same
/// rule (`private.closing_counts_match_v3`).
bool closingObservationsMatchSkipping(
  Map<String, Object?> observations,
  Map<String, Object?> book,
  ClosingBelowZero below,
) {
  if (below.isEmpty) return closingObservationsMatch(observations, book);
  final cash = observations['cash'];
  final bookCash = book['cash'];
  final scrap = observations['scrap'];
  final bookScrap = book['scrap'];
  final bookStock = book['stock'];
  if (cash is! Map ||
      bookCash is! Map ||
      scrap is! List ||
      bookScrap is! List ||
      bookStock is! List) {
    return false;
  }
  final countedCash = <Object?, Object?>{
    for (final entry in cash.entries)
      entry.key: below.skipsCash('${entry.key}')
          ? bookCash[entry.key]
          : entry.value,
  };
  final countedScrap = <Object?>[];
  for (final row in scrap) {
    if (row is! Map) return false;
    final karat = row['karat'];
    if (karat is int && below.skipsScrap(karat)) {
      final recorded = bookScrap.where(
        (candidate) => candidate is Map && candidate['karat'] == karat,
      );
      if (recorded.isEmpty) return false;
      countedScrap.add(recorded.first);
    } else {
      countedScrap.add(row);
    }
  }
  final stock = stockWithoutBelowZero(bookStock, below);
  if (stock == null) return false;
  return closingObservationsMatch(
    {...observations, 'cash': countedCash, 'scrap': countedScrap},
    {...book, 'stock': stock},
  );
}

/// The book's stock buckets (`{category, karat, milligrams, count}`) without
/// the lines below zero: what a count can be compared with after «تخطي».
/// Null when a bucket cannot be read.
List<Map<String, Object?>>? stockWithoutBelowZero(
  List<Object?> bookStock,
  ClosingBelowZero below,
) {
  final stock = <Map<String, Object?>>[];
  for (final row in bookStock) {
    if (row is! Map) return null;
    var milligrams = BigInt.tryParse('${row['milligrams']}');
    var count = BigInt.tryParse('${row['count']}');
    if (milligrams == null || count == null) return null;
    for (final line in below.stock) {
      if (line.category == row['category'] && line.karat == row['karat']) {
        milligrams = milligrams! - line.milligrams;
        count = count! - line.count;
      }
    }
    stock.add({
      ...Map<String, Object?>.from(row),
      'milligrams': milligrams.toString(),
      'count': count.toString(),
    });
  }
  return stock;
}
