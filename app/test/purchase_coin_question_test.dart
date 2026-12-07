import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('yes keeps the coin line as coin stock', (tester) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'جنيهات');
    await tester.tap(find.byKey(const Key('nominal-select-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('purchase-stock-question')), findsOneWidget);
    await keepPurchaseAsStock(tester);
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '7000');
    await reviewTrade(tester);
    expect(find.textContaining('يزيد مخزون الجنيهات'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    final line =
        (gateway.payloads.single['items'] as List).single
            as Map<String, Object?>;
    expect(line['category'], 'coin');
    expect(line['karat'], 21);
    expect(line['count'], isNotNull);
  });

  testWidgets('no books a coin as scrap at 21 without asking the karat', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'جنيهات');
    await tester.tap(find.byKey(const Key('nominal-select-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();
    final grams = tester
        .widget<TextField>(find.byKey(const Key('trade-grams-0')))
        .controller!
        .text;
    expect(
      find.text('ما لا تضع عليه علامة يُحسب كسر عيار 21.'),
      findsOneWidget,
    );
    await bookPurchaseAsScrap(tester);
    expect(find.text('اختر عيار الكسر'), findsNothing);
    expect(find.byKey(const Key('purchase-scrap-karat-21')), findsNothing);
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '7000');
    await reviewTrade(tester);
    expect(find.textContaining('يزيد الكسر عيار 21'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    final line =
        (gateway.payloads.single['items'] as List).single
            as Map<String, Object?>;
    expect(line['category'], 'scrap');
    expect(line['karat'], 21);
    expect(line['item_name'], 'كسر');
    expect(line['count'], isNull);
    expect(line['milligrams'], isNotNull);
    expect(grams.isNotEmpty, isTrue);
  });

  testWidgets('no books a bar as scrap at 24 without asking the karat', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'سبائك');
    await tester.tap(find.byKey(const Key('nominal-select-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();
    expect(
      find.text('ما لا تضع عليه علامة يُحسب كسر عيار 24.'),
      findsOneWidget,
    );
    await bookPurchaseAsScrap(tester);
    expect(find.text('اختر عيار الكسر'), findsNothing);
    // «إجباري كسر عيار ٢٤»: the karat of this line cannot be changed.
    expect(
      tester
          .widget<DropdownButtonFormField<int>>(
            find.byKey(const Key('trade-karat-0-scrap-24')),
          )
          .onChanged,
      isNull,
    );
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '7000');
    await reviewTrade(tester);
    expect(find.textContaining('يزيد الكسر عيار 24'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    final line =
        (gateway.payloads.single['items'] as List).single
            as Map<String, Object?>;
    expect(line['category'], 'scrap');
    expect(line['karat'], 24);
    expect(line['item_name'], 'كسر');
    expect(line['count'], isNull);
  });

  // Owner note A9 of 2026-12-07: «تظهرلي رسالة واحدة وأعمل تشيك ده عاوز يتضاف
  // ولا لأ». Three coins bought together are asked about in one sheet.
  testWidgets('three coins show one sheet and each tick decides its line', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'جنيهات');
    for (final index in const [0, 1, 2]) {
      await tester.tap(find.byKey(Key('nominal-select-$index')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('purchase-stock-question')), findsOneWidget);
    expect(find.text('إضافة إلى مخزون الجنيهات'), findsOneWidget);
    expect(find.textContaining('كسر عيار 21'), findsWidgets);
    final ticks = find.byType(CheckboxListTile);
    expect(ticks, findsNWidgets(3));
    for (final tile in tester.widgetList<CheckboxListTile>(ticks)) {
      expect(tile.value, isTrue);
    }
    final third = tester.widget<CheckboxListTile>(
      find.byKey(const Key('purchase-stock-line-2')),
    );
    final thirdName = (third.title! as Text).data!;
    expect(thirdName, contains('×'));
    await tester.tap(find.byKey(const Key('purchase-stock-line-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('purchase-stock-confirm')));
    await tester.pumpAndSettle();
    // One sheet only: nothing is asked again.
    expect(find.byKey(const Key('purchase-stock-question')), findsNothing);

    await enterTradeField(tester, const Key('trade-tender-amount-0'), '7000');
    await reviewTrade(tester);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    final lines = [
      for (final line in gateway.payloads.single['items'] as List)
        line as Map<String, Object?>,
    ];
    expect(lines.map((line) => line['category']), ['coin', 'coin', 'scrap']);
    expect(lines.last['karat'], 21);
    expect(lines.last['item_name'], 'كسر');
    expect(lines.last['count'], isNull);
  });

  testWidgets('a single bar is still asked once, in the same sheet', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'سبائك');
    await tester.tap(find.byKey(const Key('nominal-select-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();
    expect(find.text('إضافة إلى مخزون السبائك'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    expect(find.byKey(const Key('purchase-stock-confirm')), findsOneWidget);
  });

  testWidgets('sale never asks the stock-or-scrap question', (tester) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'جنيهات');
    await tester.tap(find.byKey(const Key('nominal-select-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('purchase-stock-question')), findsNothing);
  });
}
