// Owner answers of 2026-11-27 (ADR 0056).
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/data/inventory_codec.dart';
import 'package:flutter_test/flutter_test.dart';

InventoryFigure _figure(List<InventoryFigure> figures, String id) =>
    figures.firstWhere((figure) => figure.id == id);

void main() {
  // C7: «أخدت من الحاج حسين 100 جرام وسددتله 50 جرام، المفروض بقى وزنة
  // التجار تقل 50 جرام».
  group('«وزنة التجار» after a trader is paid back', () {
    final json = <String, Object?>{
      'ok': true,
      'buckets': [
        {
          'category': 'worked_jewelry',
          'karat': 21,
          'available_milligrams': '150000',
          'pending_milligrams': '0',
          'held_milligrams': '0',
          'available_count': '30',
          'pending_count': '0',
          'held_count': '0',
        },
      ],
      'original_held_milligrams': '100000',
      // Everything ever received: the old key, for older builds.
      'trader_received': [
        {'karat': 21, 'milligrams': '100000'},
      ],
      // What was taken and not paid back.
      'trader_weight': [
        {'karat': 21, 'milligrams': '50000'},
      ],
    };

    List<InventoryFigure> figuresOf(InventoryTotals totals) => inventoryFigures(
      [
        for (final bucket in totals.buckets)
          (
            category: bucket.category,
            karat: bucket.karat,
            milligrams: bucket.quantities.availableMilligrams,
            count: bucket.quantities.availableCount,
          ),
      ],
      const {},
      traderWeights: totals.traderCardWeights,
    );

    test('100 g taken and 50 g paid back leave 50 g on the card', () {
      final totals = parseInventoryTotals(json);
      expect(totals.traderWeight, [
        (karat: 21, milligrams: BigInt.from(50000)),
      ]);
      // The old key is still read and still says 100 g.
      expect(totals.traderReceived, [
        (karat: 21, milligrams: BigInt.from(100000)),
      ]);
      final figures = figuresOf(totals);
      expect(_figure(figures, 'trader_weight').milligrams, BigInt.from(50000));
    });

    test('«الوزنة الأصلية» moves with it: the total minus what is left', () {
      final figures = figuresOf(parseInventoryTotals(json));
      expect(_figure(figures, 'weight_21').milligrams, BigInt.from(150000));
      expect(
        _figure(figures, 'original_weight').milligrams,
        BigInt.from(100000),
      );
    });

    test(
      'a server without the new key leaves the card on what was received',
      () {
        final totals = parseInventoryTotals({...json}..remove('trader_weight'));
        expect(totals.traderWeight, isNull);
        expect(
          _figure(figuresOf(totals), 'trader_weight').milligrams,
          BigInt.from(100000),
        );
      },
    );

    test('a trader paid back in full leaves nothing', () {
      final totals = parseInventoryTotals({...json, 'trader_weight': const []});
      final figures = figuresOf(totals);
      expect(_figure(figures, 'trader_weight').milligrams, BigInt.zero);
      expect(
        _figure(figures, 'original_weight').milligrams,
        BigInt.from(150000),
      );
    });

    test('a weight owed in another karat keeps the figure as 21 right', () {
      // 100 g of 18 received, owed and paid back as 85.71 g of 21.
      final totals = parseInventoryTotals({
        ...json,
        'trader_weight': [
          {'karat': 18, 'milligrams': '100000'},
          {'karat': 21, 'milligrams': '-85710'},
        ],
      });
      expect(totals.traderWeight!.last.milligrams, BigInt.from(-85710));
      // 100 × 18 ÷ 21 = 85.71, so nothing is left as 21.
      expect(
        _figure(figuresOf(totals), 'trader_weight').milligrams,
        BigInt.zero,
      );
    });
  });
}
