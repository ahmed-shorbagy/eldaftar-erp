import 'package:eldafttar/src/features/daily_ledger/domain/closing_below_zero.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_book.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_item_grid.dart';
import 'package:flutter_test/flutter_test.dart';

// Owner notes of 2026-12-07, A4 to A6 (ADR 0058): the client's check mirrors
// `private.closing_counts_match_v4`, so the owner learns of a difference
// before he sends, and the review lists each weight accepted by the scale
// tolerance.

const _rings = 'خواتم';

Map<String, Object?> _book() => {
  'cash': {'cash': '100000', 'instapay': '0', 'wallet': '0', 'bank': '0'},
  'stock': [
    {
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '3100',
      'count': '2',
    },
    {
      'category': 'worked_jewelry',
      'karat': 22,
      'milligrams': '2000',
      'count': '1',
    },
    {'category': 'bullion', 'karat': 24, 'milligrams': '16000', 'count': '2'},
  ],
  'scrap': [
    {'karat': 21, 'milligrams': '5000'},
  ],
};

ClosingBook _closing() => ClosingBook.parse({
  'ok': true,
  'pieces': [
    {
      'item_name': '7.00 جرام',
      'category': 'bullion',
      'karat': 24,
      'nominal_milligrams': '7000',
      'milligrams': '7000',
      'count': '1',
    },
    {
      'item_name': '9.00 جرام',
      'category': 'bullion',
      'karat': 24,
      'nominal_milligrams': '9000',
      'milligrams': '9000',
      'count': '1',
    },
    {
      'item_name': '8.00 جرام',
      'category': 'bullion',
      'karat': 24,
      'nominal_milligrams': '8000',
      'milligrams': '0',
      'count': '0',
    },
  ],
  'items': [
    {
      'item_name': _rings,
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '1100',
      'count': '1',
    },
    {
      'item_name': 'حلقان',
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '2000',
      'count': '1',
    },
    {
      'item_name': _rings,
      'category': 'worked_jewelry',
      'karat': 22,
      'milligrams': '2000',
      'count': '1',
    },
  ],
});

Map<String, Object?> _row(
  String name,
  int karat,
  String count, [
  String? milligrams,
  String category = 'worked_jewelry',
]) => {
  'item_name': name,
  'category': category,
  'karat': karat,
  'count': count,
  'milligrams': milligrams,
};

Map<String, Object?> _counts({
  String ringsWeight = '1100',
  bool with22 = true,
  String bar7 = '1',
  String bar9 = '1',
  String scrap = '5000',
}) => {
  'cash': {'cash': '100000', 'instapay': '0', 'wallet': '0', 'bank': '0'},
  'stock': [
    _row(_rings, 18, '1', ringsWeight),
    _row('حلقان', 18, '1'),
    if (with22) _row(_rings, 22, '1'),
    _row('7.00 جرام', 24, bar7, null, 'bullion'),
    _row('9.00 جرام', 24, bar9, null, 'bullion'),
  ],
  'scrap': [
    {'karat': 21, 'milligrams': scrap},
  ],
};

ClosingCountCheck _check(Map<String, Object?> counts) => closingCountsMatchV4(
  counts: counts,
  book: _book(),
  closing: _closing(),
  below: ClosingBelowZero.none,
);

void main() {
  test('reads the bars and coins to count and the book by item', () {
    final book = _closing();
    expect(book.pieces.map((piece) => piece.itemName), [
      '7.00 جرام',
      '9.00 جرام',
      '8.00 جرام',
    ]);
    expect(book.pieces.first.count, BigInt.one);
    expect(book.items.first.milligrams, BigInt.from(1100));
    expect(book.holdsKarat(22), isTrue);
    expect(book.holdsKarat(14), isFalse);
  });

  test('a book that cannot be read is a format error', () {
    expect(
      () => ClosingBook.parse({'ok': true, 'pieces': 'x', 'items': []}),
      throwsFormatException,
    );
    expect(
      () => ClosingBook.parse({
        'ok': true,
        'pieces': [
          {
            'item_name': 'سبيكة',
            'category': 'bullion',
            'karat': 24,
            'nominal_milligrams': '1000',
            'milligrams': '1.5',
            'count': '1',
          },
        ],
        'items': [],
      }),
      throwsFormatException,
    );
  });

  test('his example: 1.10 accepts 1.05 and 1.15, refuses 1.04 and 1.16', () {
    for (final typed in ['1050', '1150']) {
      final check = _check(_counts(ringsWeight: typed));
      expect(check, isA<ClosingCountMatches>(), reason: typed);
      final differences = (check as ClosingCountMatches).differences;
      expect(differences.single.itemName, _rings);
      expect(differences.single.typed, BigInt.parse(typed));
      expect(differences.single.book, BigInt.from(1100));
    }
    for (final typed in ['1040', '1160']) {
      expect(
        _check(_counts(ringsWeight: typed)),
        isA<ClosingCountDiffers>(),
        reason: typed,
      );
    }
    final exact = _check(_counts()) as ClosingCountMatches;
    expect(exact.differences, isEmpty);
  });

  test('scrap is within 0.05 g too; counts and cash stay exact', () {
    final scrap = _check(_counts(scrap: '5050')) as ClosingCountMatches;
    expect(scrap.differences.single.category, 'scrap');
    expect(_check(_counts(scrap: '5051')), isA<ClosingCountDiffers>());
    final cash = _counts();
    (cash['cash'] as Map)['cash'] = '100001';
    expect(_check(cash), isA<ClosingCountDiffers>());
  });

  test('22 left out while the book holds one is refused and says why', () {
    final check = _check(_counts(with22: false));
    expect(check, isA<ClosingCountDiffers>());
    expect((check as ClosingCountDiffers).missingKarats, {22});
  });

  test('bars right in total, wrong by item, are refused', () {
    expect(_check(_counts(bar7: '2', bar9: '0')), isA<ClosingCountDiffers>());
  });

  test('a bar or coin with a weight is not a count the server takes', () {
    final counts = _counts();
    (counts['stock'] as List).add(_row('سبيكة', 24, '1', '1000', 'bullion'));
    expect(_check(counts), isA<ClosingCountInvalid>());
  });

  test('a line below zero is not compared', () {
    final below = ClosingBelowZero.parse({
      'cash': [
        {'method': 'cash', 'piastres': '-100'},
      ],
      'stock': [
        {
          'item_name': '9.00 جرام',
          'category': 'bullion',
          'karat': 24,
          'milligrams': '-9000',
          'count': '-1',
        },
      ],
      'scrap': [],
    });
    final counts = _counts(bar9: '5');
    (counts['cash'] as Map)['cash'] = '0';
    expect(
      closingCountsMatchV4(
        counts: counts,
        book: _book(),
        closing: _closing(),
        below: below,
      ),
      isA<ClosingCountMatches>(),
    );
  });

  group('the count grid', () {
    test('18 and 21 always; 22 and 14 only in the second table', () {
      final main = ClosingItemGrid.forCount(
        karats: ClosingItemGrid.mainKarats,
        jewelryNames: const [_rings, 'حلقان'],
        pieces: _closing().pieces.map((piece) => piece.row).toList(),
      );
      expect(main.jewelryKarats, [18, 21]);
      expect(main.rows.where((row) => row.category == 'bullion').length, 3);
      expect(
        main.rows.where((row) => !row.weighable).map((row) => row.category),
        everyElement('bullion'),
      );
      final second = ClosingItemGrid.forCount(
        karats: ClosingItemGrid.secondKarats,
        jewelryNames: const [_rings],
      );
      expect(second.jewelryKarats, [22, 14]);
      expect(second.rows.single.karats, [22, 14]);
    });

    test('a bar row never sends a weight, and an empty cell is no row', () {
      final grid = ClosingItemGrid.forCount(
        karats: ClosingItemGrid.mainKarats,
        jewelryNames: const [_rings],
        pieces: const [(itemName: '7.00 جرام', category: 'bullion', karat: 24)],
      );
      final draft =
          grid.toObservations({
                (_rings, 18): ('1', '1.15'),
                (_rings, 21): ('', ''),
                ('7.00 جرام', 24): ('2', '14.00'),
              })
              as ClosingGridReady;
      expect(draft.stock, [
        _row(_rings, 18, '1', '1150'),
        _row('7.00 جرام', 24, '2', null, 'bullion'),
      ]);
    });

    test('a weight against a count of zero is refused before sending', () {
      final grid = ClosingItemGrid.forCount(
        karats: ClosingItemGrid.mainKarats,
        jewelryNames: const [_rings],
      );
      expect(
        grid.toObservations({(_rings, 18): ('0', '1.00')}),
        isA<ClosingGridRejected>(),
      );
      expect(
        grid.toObservations({(_rings, 18): ('1', '0.00')}),
        isA<ClosingGridRejected>(),
      );
    });
  });
}
