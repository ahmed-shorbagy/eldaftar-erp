import 'closing_below_zero.dart';
import 'jewelry_items.dart';

/// The scale's margin (owner note A4 of 2026-12-07: «يفرق 5 مللي فوق و5
/// مللي تحت عشان حسب الموازين»): 0.05 g, above or below the book.
final closingWeightTolerance = BigInt.from(50);

/// A bar or coin item the close counts, by name. Never a quantity.
typedef ClosingPieceRow = ({String itemName, String category, int karat});

/// A bar or coin item with its book figures.
final class ClosingPiece {
  const ClosingPiece({
    required this.row,
    required this.nominalMilligrams,
    required this.milligrams,
    required this.count,
  });

  final ClosingPieceRow row;
  final BigInt? nominalMilligrams;
  final BigInt milligrams;
  final BigInt count;

  String get itemName => row.itemName;
}

/// A jewelry item of the book, by name and karat.
final class ClosingBookItem {
  const ClosingBookItem({
    required this.itemName,
    required this.karat,
    required this.milligrams,
    required this.count,
  });

  final String itemName;
  final int karat;
  final BigInt milligrams;
  final BigInt count;
}

/// What `get_closing_book_v1` answers: the bars and coins to count, lightest
/// first, and the shop's jewelry by item (owner notes A4 and A6).
final class ClosingBook {
  const ClosingBook({required this.pieces, required this.items});

  final List<ClosingPiece> pieces;
  final List<ClosingBookItem> items;

  /// Whether the book holds jewelry in [karat] (owner note A5: when it does,
  /// the count needs «يوجد عيار 14 و22»).
  bool holdsKarat(int karat) => items.any(
    (item) =>
        item.karat == karat &&
        (item.count != BigInt.zero || item.milligrams != BigInt.zero),
  );

  static const _karats = {14, 18, 21, 22, 24};

  static ClosingBook parse(Object? value) {
    if (value is! Map ||
        value['ok'] != true ||
        value['pieces'] is! List ||
        value['items'] is! List) {
      throw const FormatException('closing_book');
    }
    String name(Object? text) {
      if (text is! String || text.trim().isEmpty) {
        throw const FormatException('closing_book');
      }
      return text;
    }

    BigInt amount(Object? text) {
      if (text is! String ||
          !RegExp(r'^-?(0|[1-9][0-9]{0,18})$').hasMatch(text)) {
        throw const FormatException('closing_book');
      }
      return BigInt.parse(text);
    }

    int karat(Object? value) {
      if (value is! int || !_karats.contains(value)) {
        throw const FormatException('closing_book');
      }
      return value;
    }

    final pieces = <ClosingPiece>[];
    for (final piece in value['pieces'] as List) {
      if (piece is! Map ||
          !const {'bullion', 'coin'}.contains(piece['category'])) {
        throw const FormatException('closing_book');
      }
      pieces.add(
        ClosingPiece(
          row: (
            itemName: name(piece['item_name']),
            category: piece['category'] as String,
            karat: karat(piece['karat']),
          ),
          nominalMilligrams: piece['nominal_milligrams'] == null
              ? null
              : amount(piece['nominal_milligrams']),
          milligrams: amount(piece['milligrams']),
          count: amount(piece['count']),
        ),
      );
    }
    final items = <ClosingBookItem>[];
    for (final item in value['items'] as List) {
      if (item is! Map || item['category'] != 'worked_jewelry') {
        throw const FormatException('closing_book');
      }
      items.add(
        ClosingBookItem(
          itemName: name(item['item_name']),
          karat: karat(item['karat']),
          milligrams: amount(item['milligrams']),
          count: amount(item['count']),
        ),
      );
    }
    return ClosingBook(
      pieces: List.unmodifiable(pieces),
      items: List.unmodifiable(items),
    );
  }
}

/// A typed weight the tolerance accepted: recorded beside the book figure.
final class ClosingAcceptedDifference {
  const ClosingAcceptedDifference({
    required this.category,
    required this.itemName,
    required this.karat,
    required this.typed,
    required this.book,
  });

  /// `worked_jewelry` or `scrap`.
  final String category;
  final String? itemName;
  final int karat;
  final BigInt typed;
  final BigInt book;
}

sealed class ClosingCountCheck {
  const ClosingCountCheck();
}

final class ClosingCountMatches extends ClosingCountCheck {
  const ClosingCountMatches(this.differences);
  final List<ClosingAcceptedDifference> differences;
}

final class ClosingCountDiffers extends ClosingCountCheck {
  const ClosingCountDiffers({this.missingKarats = const {}});

  /// Karats 14 or 22 the book holds and the count left out (owner note A5).
  final Set<int> missingKarats;
}

/// A count the server would refuse as malformed.
final class ClosingCountInvalid extends ClosingCountCheck {
  const ClosingCountInvalid();
}

final _canonical = RegExp(r'^(0|[1-9][0-9]{0,18})$');

/// The count against the book, as `private.closing_counts_match_v4` compares
/// them: cash exact per method; scrap per karat and each jewelry item's
/// weight within [closingWeightTolerance]; jewelry pieces per karat; bars
/// and coins per item, exact. A line below zero is not compared.
ClosingCountCheck closingCountsMatchV4({
  required Map<String, Object?> counts,
  required Map<String, Object?> book,
  required ClosingBook closing,
  required ClosingBelowZero below,
}) {
  final cash = counts['cash'];
  final stock = counts['stock'];
  final scrap = counts['scrap'];
  final bookCash = book['cash'];
  final bookStock = book['stock'];
  final bookScrap = book['scrap'];
  if (cash is! Map ||
      stock is! List ||
      scrap is! List ||
      bookCash is! Map ||
      bookStock is! List ||
      bookScrap is! List ||
      stock.length > 400) {
    return const ClosingCountInvalid();
  }

  if (cash.length != bookCash.length ||
      !cash.keys.every(bookCash.containsKey)) {
    return const ClosingCountInvalid();
  }
  var differs = false;
  for (final entry in cash.entries) {
    final value = entry.value;
    if (value is! String || !_canonical.hasMatch(value)) {
      return const ClosingCountInvalid();
    }
    if (below.skipsCash('${entry.key}')) continue;
    if (value != bookCash[entry.key]) differs = true;
  }

  final differences = <ClosingAcceptedDifference>[];
  if (scrap.length != bookScrap.length) return const ClosingCountInvalid();
  final seenScrap = <Object?>{};
  for (final row in scrap) {
    if (row is! Map ||
        row.length != 2 ||
        row['karat'] is! int ||
        row['milligrams'] is! String ||
        !_canonical.hasMatch(row['milligrams'] as String) ||
        !seenScrap.add(row['karat'])) {
      return const ClosingCountInvalid();
    }
    final karat = row['karat'] as int;
    final recorded = bookScrap.whereType<Map>().where(
      (candidate) => candidate['karat'] == karat,
    );
    if (recorded.isEmpty) return const ClosingCountInvalid();
    if (below.skipsScrap(karat)) continue;
    final bookWeight = BigInt.tryParse('${recorded.first['milligrams']}');
    if (bookWeight == null) return const ClosingCountInvalid();
    final typed = BigInt.parse(row['milligrams'] as String);
    if ((typed - bookWeight).abs() > closingWeightTolerance) {
      differs = true;
    } else if (typed != bookWeight) {
      differences.add(
        ClosingAcceptedDifference(
          category: 'scrap',
          itemName: null,
          karat: karat,
          typed: typed,
          book: bookWeight,
        ),
      );
    }
  }

  final seenRows = <String>{};
  for (final row in stock) {
    if (row is! Map ||
        row.length != 5 ||
        row['item_name'] is! String ||
        (row['item_name'] as String).trim().isEmpty ||
        !const {
          'worked_jewelry',
          'bullion',
          'coin',
        }.contains(row['category']) ||
        !ClosingBook._karats.contains(row['karat']) ||
        row['count'] is! String ||
        !_canonical.hasMatch(row['count'] as String)) {
      return const ClosingCountInvalid();
    }
    final weight = row['milligrams'];
    if (weight != null &&
        (weight is! String ||
            !_canonical.hasMatch(weight) ||
            (row['count'] == '0') != (weight == '0') ||
            row['category'] != 'worked_jewelry')) {
      return const ClosingCountInvalid();
    }
    final name = row['category'] == 'worked_jewelry'
        ? canonicalJewelryName(row['item_name'] as String)
        : (row['item_name'] as String).trim();
    if (!seenRows.add('${row['category']}:${row['karat']}:$name')) {
      return const ClosingCountInvalid();
    }
  }

  bool belowLine(String category, int karat, String name) => below.stock.any(
    (line) =>
        line.category == category &&
        line.karat == karat &&
        (category == 'worked_jewelry'
            ? canonicalJewelryName(line.itemName) == name
            : line.itemName.trim() == name),
  );

  // Jewelry: the pieces of each karat.
  final missing = <int>{};
  final jewelryKarats = <int>{
    for (final row in bookStock)
      if (row is Map && row['category'] == 'worked_jewelry')
        row['karat'] as int,
    for (final row in stock)
      if ((row as Map)['category'] == 'worked_jewelry') row['karat'] as int,
  };
  for (final karat in jewelryKarats) {
    var bookCount = BigInt.zero;
    for (final row in bookStock) {
      if (row is Map &&
          row['category'] == 'worked_jewelry' &&
          row['karat'] == karat) {
        bookCount += BigInt.tryParse('${row['count']}') ?? BigInt.zero;
      }
    }
    for (final line in below.stock) {
      if (line.category == 'worked_jewelry' && line.karat == karat) {
        bookCount -= line.count;
      }
    }
    var counted = BigInt.zero;
    var rows = 0;
    for (final row in stock) {
      if ((row as Map)['category'] == 'worked_jewelry' &&
          row['karat'] == karat) {
        counted += BigInt.parse(row['count'] as String);
        rows++;
      }
    }
    if (counted != bookCount) {
      differs = true;
      if (rows == 0 && (karat == 14 || karat == 22)) missing.add(karat);
    }
  }

  // Jewelry: each weight typed, against that item's book weight.
  for (final row in stock) {
    final map = row as Map;
    if (map['category'] != 'worked_jewelry' || map['milligrams'] == null) {
      continue;
    }
    final name = canonicalJewelryName(map['item_name'] as String);
    final karat = map['karat'] as int;
    if (belowLine('worked_jewelry', karat, name)) continue;
    var bookWeight = BigInt.zero;
    for (final item in closing.items) {
      if (item.karat == karat && canonicalJewelryName(item.itemName) == name) {
        bookWeight += item.milligrams;
      }
    }
    final typed = BigInt.parse(map['milligrams'] as String);
    if ((typed - bookWeight).abs() > closingWeightTolerance) {
      differs = true;
    } else if (typed != bookWeight) {
      differences.add(
        ClosingAcceptedDifference(
          category: 'worked_jewelry',
          itemName: name,
          karat: karat,
          typed: typed,
          book: bookWeight,
        ),
      );
    }
  }

  // Bars and coins: each item's count, exact.
  final pieceKeys = <(String, int, String)>{
    for (final piece in closing.pieces)
      (piece.row.category, piece.row.karat, piece.itemName.trim()),
    for (final row in stock)
      if ((row as Map)['category'] != 'worked_jewelry')
        (
          row['category'] as String,
          row['karat'] as int,
          (row['item_name'] as String).trim(),
        ),
  };
  for (final (category, karat, name) in pieceKeys) {
    if (belowLine(category, karat, name)) continue;
    var bookCount = BigInt.zero;
    for (final piece in closing.pieces) {
      if (piece.row.category == category &&
          piece.row.karat == karat &&
          piece.itemName.trim() == name) {
        bookCount += piece.count;
      }
    }
    var counted = BigInt.zero;
    for (final row in stock) {
      final map = row as Map;
      if (map['category'] == category &&
          map['karat'] == karat &&
          (map['item_name'] as String).trim() == name) {
        counted += BigInt.parse(map['count'] as String);
      }
    }
    if (counted != bookCount) differs = true;
  }

  if (differs) return ClosingCountDiffers(missingKarats: missing);
  return ClosingCountMatches(List.unmodifiable(differences));
}
