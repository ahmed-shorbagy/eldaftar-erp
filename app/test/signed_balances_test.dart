// Owner feedback of 2026-11-24 (ADR 0051): a sale or a deduction goes through
// when cash or stock is short, so every balance the app reads may be below
// zero. The negative rows below are the ones the development server returned
// in the hosted check of 2026-11-24.
import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/daily_ledger_codec.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/gold_metrics.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/quantities.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/data/inventory_codec.dart';
import 'package:eldafttar/src/theme/amount_format.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'opening_refresh_after_confirm_test.dart' show freshShopHome;

Map<String, Object?> _negativeHome({
  String pounds = '-1234.05',
  String grams = '-99955.000',
  String scrapGrams = '-99965.669',
}) {
  final home = freshShopHome();
  final cash = [
    for (final row in home['cash'] as List)
      Map<String, Object?>.from(row as Map),
  ];
  cash[0] = {...cash[0], 'piastres': '-123405', 'pounds': pounds};
  return {
    ...home,
    'cash': cash,
    'stock': [
      {
        'category': 'worked_jewelry',
        'label_ar': 'مشغولات',
        'karat': 22,
        'milligrams': '-99955000',
        'grams': grams,
        'count': '8',
      },
    ],
    'scrap': [
      {
        'karat': 21,
        'label_ar': 'كسر',
        'milligrams': '-99965669',
        'grams': scrapGrams,
      },
    ],
  };
}

void main() {
  test('a balance parses with its sign; an amount shape is still strict', () {
    expect(parseSignedBalance('-123405'), BigInt.from(-123405));
    expect(parseSignedBalance('0'), BigInt.zero);
    expect(parseSignedBalance('37837200'), BigInt.from(37837200));
    for (final bad in ['-0', '01', '', '-', '--1', '1.5', '+1', ' 1']) {
      expect(parseSignedBalance(bad), isNull, reason: bad);
    }
    expect(parseSignedBalance('9223372036854775808'), isNull);
  });

  test('balance text carries the sign once', () {
    expect(signedDecimalText(BigInt.from(-123405), 2), '-1234.05');
    expect(signedDecimalText(BigInt.from(-5), 2), '-0.05');
    expect(signedDecimalText(BigInt.zero, 2), '0.00');
    expect(signedDecimalText(BigInt.from(20000), 3), '20.000');
    expect(signedDecimalText(BigInt.from(-99965669), 3), '-99965.669');
  });

  test('the ledger opens when cash, stock and scrap are below zero', () {
    final ledger = parseDailyLedger(_negativeHome());
    expect(ledger.cash.first.piastres, '-123405');
    expect(ledger.totalCashPounds, '-1234.05');
    expect(displayPounds(ledger.totalCashPounds!), '−1,234.05');
    // Weight below zero with pieces left: the two no longer end together.
    final stock = ledger.stock.single;
    expect(stock.milligrams, '-99955000');
    expect(stock.count, '8');
    expect(displayGrams(stock.grams), '−99,955.00');
    expect(displayGrams(ledger.scrap.single.grams), '−99,965.67');
  });

  test('a balance whose text does not match its integer is refused', () {
    // What the server wrote before the fix of 2026-11-24.
    expect(
      () => parseDailyLedger(_negativeHome(pounds: '-1234.-5')),
      throwsFormatException,
    );
    expect(
      () => parseDailyLedger(_negativeHome(grams: '99955.000')),
      throwsFormatException,
    );
    expect(
      () => parseDailyLedger(_negativeHome(scrapGrams: '-99965.-66')),
      throwsFormatException,
    );
  });

  test('a total in another karat keeps its sign and rounds away from zero', () {
    ({int karat, BigInt milligrams}) w(int karat, int mg) =>
        (karat: karat, milligrams: BigInt.from(mg));
    expect(normalizedGoldCentigrams([w(21, -1500)], 21), BigInt.from(-150));
    // 7.00 g of 18 owed is 6.00 g as 21; stock of 2.00 g of 21 leaves −4.00.
    expect(
      normalizedGoldCentigrams([w(18, -7000), w(21, 2000)], 21),
      BigInt.from(-400),
    );
    for (final mg in [1001, 1005, 1234, 999]) {
      expect(
        normalizedGoldCentigrams([w(18, -mg)], 21),
        -normalizedGoldCentigrams([w(18, mg)], 21),
        reason: '$mg',
      );
    }
  });

  test('the item table and the totals read balances below zero', () {
    final grid = parseInventoryItemGrid({
      'rows': [
        {
          'item_name': 'خواتم',
          'karat': 18,
          'count': '-1',
          'count_known': true,
          'milligrams': '-1500',
        },
        {
          'item_name': 'جنيهات',
          'karat': 21,
          'count': '2',
          'count_known': true,
          'milligrams': '16000',
          'category': 'coin',
        },
      ],
      'scrap': [
        {'karat': 21, 'milligrams': '-2500'},
      ],
      'karats': [18],
    });
    // The server's coin row is not an item row: coins have their cards.
    expect(grid.rows.where((row) => row.itemName == 'جنيهات'), isEmpty);
    final rings = grid.rows.singleWhere((row) => row.itemName == 'خواتم');
    expect(rings.cells[18]!.milligrams, BigInt.from(-1500));
    expect(rings.cells[18]!.count, BigInt.from(-1));

    final totals = parseInventoryTotals({
      'ok': true,
      'buckets': [
        {
          'category': 'worked_jewelry',
          'karat': 18,
          'available_milligrams': '-1500',
          'available_count': '-1',
          'pending_milligrams': '0',
          'pending_count': '0',
          'held_milligrams': '0',
          'held_count': '0',
        },
        {
          'category': 'scrap',
          'karat': 21,
          'available_milligrams': '-2500',
          'available_count': null,
          'pending_milligrams': '0',
          'pending_count': null,
          'held_milligrams': '0',
          'held_count': null,
        },
      ],
      'original_held_milligrams': '0',
      'denomination_rows': <Object?>[],
      'coin_rows': <Object?>[],
    });
    final figures = inventoryFigures(
      [
        for (final bucket in totals.buckets)
          (
            category: bucket.category,
            karat: bucket.karat,
            milligrams: bucket.quantities.availableMilligrams,
            count: bucket.quantities.availableCount,
          ),
      ],
      {'cash': BigInt.from(-123405)},
    );
    InventoryFigure figure(String id) => figures.firstWhere((f) => f.id == id);
    expect(figure('karat_18').milligrams, BigInt.from(-1500));
    expect(figure('scrap_21').milligrams, BigInt.from(-2500));
    expect(figure('cash').count, BigInt.from(-123405));
    // The total holds the scrap too (owner answer of 2026-11-25): −1.50 g of
    // 18 is −1.2857 g as 21, and −2.50 g of 21 scrap makes −3.79 g.
    expect(figure('weight_21').milligrams, BigInt.from(-3790));
    expect(displayGrams(figure('weight_21').milligrams.toString()), '−3.79');
    // No trader weight: «الوزنة الأصلية» is the same total.
    expect(figure('original_weight').milligrams, BigInt.from(-3790));
  });

  // What closing does today when a balance is below zero (hosted check of
  // 2026-11-24): the server closes only when the count equals the book, and
  // the count fields take no number below zero. So the day stays open until
  // the balance is back at zero or above. Whether that is what the owner
  // wants is question 3 for him; nothing here was redesigned.
  testWidgets('a day whose cash is below zero cannot be closed by a count', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gateway = FakeFinancialGateway();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DailyCloseScreen(
            gateway: gateway,
            statusGateway: gateway,
            userId: 'owner-close',
            shopId: 'shop-close',
            day: const FinancialDayState(
              state: 'open',
              dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
              businessDate: '2026-11-24',
              dayVersion: 3,
              counts: {
                'cash': {
                  'cash': '-5000',
                  'instant_transfer': '0',
                  'wallet': '0',
                  'card': '0',
                },
                'stock': [],
                'scrap': [],
              },
            ),
            drafts: MemoryCloseCountDrafts(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // A minus sign cannot be typed into a count.
    await tester.enterText(find.byKey(const Key('close-cash-cash')), '-50');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('close-cash-cash')))
          .controller!
          .text,
      isNot(contains('-')),
    );
    for (final method in const ['cash', 'instant_transfer', 'wallet', 'card']) {
      await tester.enterText(find.byKey(Key('close-cash-$method')), '0');
    }
    await tester.tap(find.byKey(const Key('close-review')));
    await tester.pumpAndSettle();
    expect(find.textContaining('يوجد فرق بين العد الفعلي'), findsOneWidget);
    expect(find.byKey(const Key('close-confirm')), findsNothing);
  });
}
