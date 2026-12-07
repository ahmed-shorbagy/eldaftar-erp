import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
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

  testWidgets('fast sale reviews two-decimal gold and exact net grams', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    expect(find.byKey(const Key('trade-next')), findsNothing);
    expect(find.byKey(const Key('trade-line-price-0')), findsNothing);
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
    await chooseTradeItem(tester, 'خواتم');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.255');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('trade-grams-0')))
          .controller!
          .text,
      isEmpty,
    );
    await enterTradeField(tester, const Key('trade-grams-0'), '1.26');
    await enterTradeField(
      tester,
      const Key('trade-tender-amount-0'),
      '4200.25',
    );
    await revealTrade(tester, find.byKey(const Key('trade-paid-total')));
    expect(
      tester.widget<Text>(find.byKey(const Key('trade-paid-total'))).data,
      'الإجمالي: 4,200.25',
    );
    await reviewTrade(tester);
    expect(find.text('4,200.25'), findsWidgets);
    expect(find.textContaining('1.26 جرام'), findsWidgets);
    expect(find.textContaining('ينقص مخزون'), findsOneWidget);
    expect(gateway.keys, isEmpty);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trade-success')), findsOneWidget);
    expect(find.textContaining('1.26 جرام'), findsWidgets);
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
    expect(gateway.keys, hasLength(1));
    expect(gateway.pendingExistedAtPost, isTrue);
    expect(gateway.payloads.single['total_piastres'], '420025');
    expect(
      (gateway.payloads.single['items'] as List).single['milligrams'],
      '1260',
    );
    expect(tester.takeException(), isNull);
  });

  for (final kind in [FinancialKind.sale, FinancialKind.purchase]) {
    testWidgets('simple ${kind.name} omits removed pricing fields', (
      tester,
    ) async {
      final gateway = Batch2TradeGateway();
      await pumpTradeScreen(
        tester,
        gateway: gateway,
        statusGateway: gateway,
        kind: kind,
      );
      await chooseTradeItem(tester, 'خواتم');
      await enterTradeField(tester, const Key('trade-grams-0'), '1.830');
      await enterTradeField(
        tester,
        const Key('trade-tender-amount-0'),
        '1040.02',
      );
      expect(find.byKey(const Key('trade-price-disclosure')), findsNothing);
      expect(find.byKey(const Key('trade-base-price')), findsNothing);
      expect(find.byKey(const Key('trade-workmanship')), findsNothing);
      await reviewTrade(tester);
      expect(gateway.payloads, isEmpty);
      await tester.tap(find.byKey(const Key('trade-confirm')));
      await tester.pumpAndSettle();
      expect(gateway.payloads.single['total_piastres'], '104002');
      expect(gateway.payloads.single['pricing'], isNull);
      expect(gateway.pendingExistedAtPost, isTrue);
    });
  }

  testWidgets('purchase is paid in full and keeps the seller name optional', (
    tester,
  ) async {
    final partial = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: partial,
      statusGateway: partial,
      kind: FinancialKind.purchase,
    );
    expect(find.byKey(const Key('trade-customer-disclosure')), findsNothing);
    expect(find.byKey(const Key('trade-purchase-price')), findsNothing);
    await chooseTradeItem(tester, 'خواتم');
    await enterTradeField(tester, const Key('trade-grams-0'), '10.000');
    await reviewTrade(tester);
    expect(find.text('أدخل مبلغاً صحيحاً أكبر من صفر.'), findsOneWidget);
    expect(partial.payloads, isEmpty);

    final paid = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: paid,
      statusGateway: paid,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'خواتم');
    await enterTradeField(tester, const Key('trade-grams-0'), '10.000');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '60000');
    await reviewTrade(tester);
    expect(find.textContaining('تنتقل الملكية إلى المتجر'), findsOneWidget);
    expect(find.textContaining('يزيد الكسر'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(
      paid.payloads.single.containsKey('purchase_obligation_piastres'),
      isFalse,
    );
    expect(paid.payloads.single['total_piastres'], '6000000');
    expect(paid.payloads.single['customer_name'], '');
  });

  testWidgets(
    'multi-denomination picker uses active shop overrides and paginated additions',
    (tester) async {
      final catalog = Batch2Catalog(
        coinPage: ReadPage.ready([
          tradeCoin(
            id: 'coin-1',
            label: 'جنيه',
            nominalMilligrams: BigInt.from(8500),
          ),
          tradeCoin(
            id: 'coin-old',
            label: 'عملة قديمة',
            nominalMilligrams: BigInt.from(1000),
            active: false,
          ),
        ], 'coins-2'),
      );
      catalog.laterCoins = {
        'coins-2': ReadPage.ready([
          tradeCoin(
            id: 'coin-2',
            label: 'جنيه كبير',
            nominalMilligrams: BigInt.from(15500),
          ),
        ], null),
      };
      final shop = Batch2TradeGateway();
      await pumpTradeScreen(
        tester,
        gateway: shop,
        statusGateway: shop,
        kind: FinancialKind.purchase,
        catalog: catalog,
      );
      await chooseTradeItem(tester, 'جنيهات');
      expect(find.text('عملة قديمة'), findsNothing);
      expect(find.textContaining('8.50 جرام'), findsWidgets);
      // Owner answer of 2026-11-25: only the shop's own items are offered,
      // so the ready list is gone and «جنيه» (8.5 g) is the first choice.
      expect(find.text('ربع جنيه'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('nominal-select-0')));
      await tester.tap(find.byKey(const Key('nominal-select-0')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('nominal-count-0')), '2');
      await tester.tap(find.byKey(const Key('nominal-apply')));
      await tester.pumpAndSettle();
      await keepPurchaseAsStock(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('trade-grams-0')))
            .controller!
            .text,
        // Two decimals, as every weight (ADR 0050 decision 7); seen as «17»
        // on the emulator during the walkthrough of 2026-12-07.
        '17.00',
      );
      // Owner note A10 of 2026-12-07: the picker reads every page of his
      // items when it opens, so the form has no «المزيد» of its own.
      expect(find.byKey(const Key('trade-nominal-more-0')), findsNothing);
      await revealTrade(tester, find.byKey(const Key('trade-nominals-0')));
      await tester.tap(find.byKey(const Key('trade-nominals-0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('nominal-select-1')));
      await tester.tap(find.byKey(const Key('nominal-select-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nominal-apply')));
      await tester.pumpAndSettle();
      await keepPurchaseAsStock(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('trade-grams-0')))
            .controller!
            .text,
        '15.50',
      );
      expect(catalog.coinCursors, contains('coins-2'));
      // Owner answer B5 of 2026-11-25: a coin or bar has a known weight, so
      // the line's weight is the count times the item's weight and is not
      // typed. Tapping it opens the item and count picker again.
      final grams = tester.widget<TextField>(
        find.byKey(const Key('trade-grams-0')),
      );
      expect(grams.readOnly, isTrue);
      expect(find.text('الوزن = العدد × وزن الصنف.'), findsOneWidget);
      expect(find.textContaining('قابل للتعديل'), findsNothing);
      await revealTrade(tester, find.byKey(const Key('trade-grams-0')));
      await tester.tap(find.byKey(const Key('trade-grams-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nominal-apply')), findsOneWidget);
      expect(find.textContaining('قابل للتعديل'), findsNothing);
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('trade-grams-0')))
            .controller!
            .text,
        '15.50',
      );
    },
  );

  testWidgets('coin chips select half pound and two quarters', (tester) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'جنيهات');
    // ثمن=0, ربع=1, نصف=2
    await tester.tap(find.byKey(const Key('nominal-select-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-select-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nominal-count-1-plus')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('nominal-count-1')))
          .controller!
          .text,
      '2',
    );
    expect(find.textContaining('×2'), findsWidgets);
    expect(find.byKey(const Key('nominal-total')), findsOneWidget);
    expect(find.textContaining('8'), findsWidgets);
    await tester.tap(find.byKey(const Key('nominal-apply')));
    await tester.pumpAndSettle();
    expect(find.text('الصنف 1'), findsOneWidget);
    expect(find.text('الصنف 2'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('trade-grams-0')))
          .controller!
          .text,
      '4.00',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('trade-grams-1')))
          .controller!
          .text,
      '4.00',
    );
  });

  testWidgets('other opens built-ins, shop products, and add control', (
    tester,
  ) async {
    final catalog = Batch2Catalog(
      productsPage: ReadPage.ready([
        tradeProduct(id: 'p1', name: 'خاتم ملكي', karat: 21),
      ], 'products-2'),
    );
    catalog.laterProducts = {
      'products-2': ReadPage.ready([
        tradeProduct(id: 'p2', name: 'سلسلة نادرة', karat: 18),
      ], null),
    };
    final gateway = Batch2TradeGateway();
    var openedInventory = false;
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
      catalog: catalog,
      inventoryPage: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () {
              openedInventory = true;
              Navigator.of(context).pop();
            },
            child: const Text('رجوع من المخزون'),
          ),
        ),
      ),
    );
    await chooseTradeItem(tester, 'أخرى');
    expect(find.byKey(const Key('trade-other-grid')), findsOneWidget);
    expect(find.byKey(const Key('trade-catalog-table')), findsNothing);
    expect(find.byKey(const Key('trade-open-inventory')), findsNothing);
    expect(find.byKey(const Key('trade-select-name')), findsNothing);
    expect(find.byKey(const Key('trade-add-other-product')), findsNothing);
    expect(find.byKey(const Key('trade-select-دبل')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-محابس')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-غوايش')), findsOneWidget);
    await revealTrade(tester, find.byKey(const Key('trade-select-غوايش')));
    await tester.tap(find.byKey(const Key('trade-select-غوايش')));
    await tester.pumpAndSettle();
    expect(openedInventory, isFalse);
    await enterTradeField(tester, const Key('trade-grams-0'), '1.000');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '50');
    await reviewTrade(tester);
    expect(find.textContaining('غوايش'), findsWidgets);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(
      (gateway.payloads.single['items'] as List).single['item_name'],
      'غوايش',
    );
    expect(
      (gateway.payloads.single['items'] as List).single['category'],
      'worked_jewelry',
    );
  });

  testWidgets('other grid rejects an empty selection without typing', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'أخرى');
    expect(find.byKey(const Key('trade-other-grid')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-name')), findsNothing);
    expect(find.byKey(const Key('trade-add-other-product')), findsNothing);
    await enterTradeField(tester, const Key('trade-grams-0'), '1.000');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '50');
    await reviewTrade(tester);
    expect(find.text('اختر الصنف.'), findsOneWidget);
    await revealTrade(tester, find.byKey(const Key('trade-select-توينز')));
    await tester.tap(find.byKey(const Key('trade-select-توينز')));
    await tester.pumpAndSettle();
    await reviewTrade(tester);
    expect(find.textContaining('توينز'), findsWidgets);
  });

  testWidgets('other grid saves a shop product then selects it', (
    tester,
  ) async {
    final catalog = Batch2Catalog(
      productsPage: ReadPage.ready([
        tradeProduct(id: 'p1', name: 'خاتم ملكي', karat: 21),
      ], null),
    );
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
      catalog: catalog,
    );
    await chooseTradeItem(tester, 'أخرى');
    expect(find.byKey(const Key('trade-select-دبل')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-خاتم ملكي')), findsOneWidget);
    expect(find.byKey(const Key('trade-add-other-product')), findsNothing);
    await revealTrade(tester, find.byKey(const Key('trade-select-خاتم ملكي')));
    await tester.tap(find.byKey(const Key('trade-select-خاتم ملكي')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('trade-grams-0'), skipOffstage: false),
          )
          .controller,
      isNotNull,
    );
    await enterTradeField(tester, const Key('trade-grams-0'), '2.50');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '100');
    await reviewTrade(tester);
    expect(find.textContaining('خاتم ملكي'), findsWidgets);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(
      (gateway.payloads.single['items'] as List).single['item_name'],
      'خاتم ملكي',
    );
    expect(
      (gateway.payloads.single['items'] as List).single['category'],
      'worked_jewelry',
    );
    expect((gateway.payloads.single['items'] as List).single['karat'], 21);
  });

  testWidgets('add another item opens one picker with others and create', (
    tester,
  ) async {
    final catalog = Batch2Catalog(
      productsPage: ReadPage.ready([
        tradeProduct(id: 'p1', name: 'بروش', karat: 18),
      ], null),
    );
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
      catalog: catalog,
    );
    await chooseTradeItem(tester, 'خواتم');
    await revealTrade(tester, find.byKey(const Key('trade-add-item')));
    await tester.tap(find.byKey(const Key('trade-add-item')));
    await tester.pumpAndSettle();
    expect(find.text('اختر نوع القطعة التالية'), findsOneWidget);
    expect(find.byKey(const Key('trade-new-category-سلاسل')), findsOneWidget);
    expect(find.byKey(const Key('trade-new-category-أخرى')), findsNothing);
    expect(find.byKey(const Key('trade-new-category-غوايش')), findsOneWidget);
    expect(find.byKey(const Key('trade-new-category-بروش')), findsOneWidget);
    expect(find.byKey(const Key('trade-picker-create')), findsNothing);

    await tester.tap(find.byKey(const Key('trade-new-category-غوايش')));
    await tester.pumpAndSettle();
    expect(find.text('اختر نوع القطعة التالية'), findsNothing);
    expect(find.text('الصنف 2'), findsOneWidget);
    expect(catalog.savedProducts, isEmpty);
  });

  testWidgets('other names stay in the sale grid and are not created there', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'أخرى');
    expect(find.byKey(const Key('trade-add-other-product')), findsNothing);
    expect(find.byKey(const Key('trade-select-كوليهات')), findsOneWidget);
  });

  testWidgets('unknown sale keeps one key and ignores a duplicate tap', (
    tester,
  ) async {
    final gate = Completer<FinancialCommandResult>();
    final gateway = Batch2TradeGateway()
      ..result = const FinancialUnknown()
      ..statusResult = const StatusUnknown()
      ..postGate = gate;
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'خواتم');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.000');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '10');
    await reviewTrade(tester);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('جارٍ حفظ العملية…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pump();
    expect(gateway.keys, hasLength(1));
    expect(find.byKey(const Key('trade-success')), findsNothing);
    gate.complete(const FinancialUnknown());
    await tester.pumpAndSettle();
    expect(find.textContaining('حالة العملية غير مؤكدة'), findsOneWidget);
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
    gateway.postGate = null;
    gateway.statusResult = const StatusAbsent();
    await tester.tap(find.byKey(const Key('trade-check-status')));
    await tester.pumpAndSettle();
    expect(find.textContaining('لم نتأكد من حفظ العملية'), findsOneWidget);
    final edit = tester.widget<TextButton>(find.byKey(const Key('trade-edit')));
    expect(edit.onPressed, isNull);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(gateway.keys, hasLength(2));
    expect(gateway.keys[0], gateway.keys[1]);
    expect(gateway.payloads[0], gateway.payloads[1]);
    expect(find.byKey(const Key('trade-success')), findsNothing);
  });

  testWidgets('invoice opens only after a confirmed sale operation', (
    tester,
  ) async {
    final missingTime = Batch2DispatchGateway()
      ..operationBody = confirmedSaleOperation(
        occurredAt: null,
        occurredAtCairo: null,
      );
    await pumpTradeScreen(
      tester,
      gateway: missingTime,
      statusGateway: missingTime,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'حلقان');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.830');
    await enterTradeField(
      tester,
      const Key('trade-tender-amount-0'),
      '4200.25',
    );
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
    await reviewTrade(tester);
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trade-success')), findsOneWidget);
    expect(find.byKey(const Key('trade-invoice-manual')), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-send-invoice')));
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل الفاتورة المؤكدة.'), findsOneWidget);
    expect(find.text('إرسال عبر واتساب'), findsNothing);
    expect(missingTime.operationIds, [tradeOperationId]);

    final ready = Batch2DispatchGateway()
      ..operationBody = confirmedSaleOperation();
    await pumpTradeScreen(
      tester,
      gateway: ready,
      statusGateway: ready,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'حلقان');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.830');
    await enterTradeField(
      tester,
      const Key('trade-tender-amount-0'),
      '4200.25',
    );
    await reviewTrade(tester);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trade-send-invoice')));
    await tester.pumpAndSettle();
    expect(find.text('إرسال الفاتورة'), findsOneWidget);
    expect(find.textContaining('\u20663:04\u2069 م'), findsOneWidget);
    expect(find.textContaining('أكتوبر'), findsNothing);
    expect(find.text('فاتورة رقم 42'), findsOneWidget);
    expect(ready.operationIds, [tradeOperationId, tradeOperationId]);

    final reconciled = Batch2DispatchGateway()
      ..result = const FinancialUnknown()
      ..statusResult = const StatusUnknown()
      ..operationBody = confirmedSaleOperation(operationId: tradeCompletedId);
    await pumpTradeScreen(
      tester,
      gateway: reconciled,
      statusGateway: reconciled,
      kind: FinancialKind.sale,
    );
    await chooseTradeItem(tester, 'حلقان');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.000');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '10');
    await reviewTrade(tester);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
    reconciled.statusResult = const StatusCompleted(tradeCompletedId);
    await tester.tap(find.byKey(const Key('trade-check-status')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trade-success')), findsOneWidget);
    await tester.tap(find.byKey(const Key('trade-send-invoice')));
    await tester.pumpAndSettle();
    expect(reconciled.operationIds, [tradeCompletedId, tradeCompletedId]);
    expect(find.textContaining('\u20663:04\u2069 م'), findsOneWidget);
    expect(find.textContaining('أكتوبر'), findsNothing);
  });

  testWidgets('purchase confirmation does not offer invoice dispatch', (
    tester,
  ) async {
    final gateway = Batch2DispatchGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
    );
    await chooseTradeItem(tester, 'خواتم');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.000');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '100');
    await reviewTrade(tester);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trade-success')), findsOneWidget);
    expect(find.byKey(const Key('trade-send-invoice')), findsNothing);
  });

  testWidgets('expense and scrap keep the stepped flow', (tester) async {
    final expense = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: expense,
      statusGateway: expense,
      kind: FinancialKind.expense,
    );
    expect(find.byKey(const Key('trade-customer-disclosure')), findsNothing);
    // U5: the description comes before the payment section.
    expect(
      tester.getTopLeft(find.byKey(const Key('trade-description'))).dy,
      lessThan(tester.getTopLeft(find.text('طرق الدفع')).dy),
    );
    await enterTradeField(tester, const Key('trade-description'), 'نقل');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '10');
    await reviewTrade(tester);
    expect(find.byKey(const Key('trade-confirm')), findsOneWidget);
    expect(find.textContaining('لا يتغير الذهب'), findsOneWidget);
    // U5: no five-step sale stepper and an explicit description line.
    expect(find.text('الصنف'), findsNothing);
    expect(find.text('البيانات'), findsNothing);
    expect(find.byKey(const Key('trade-review-description')), findsOneWidget);
    expect(find.textContaining('نقل'), findsWidgets);

    final scrap = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: scrap,
      statusGateway: scrap,
      kind: FinancialKind.scrapSale,
    );
    expect(find.byKey(const Key('trade-select-كسر')), findsNothing);
    expect(find.byKey(const Key('trade-line-price-0')), findsOneWidget);
    await enterTradeField(tester, const Key('trade-grams-0'), '0.37');
    await tester.tap(find.byKey(const Key('trade-next')));
    await tester.pumpAndSettle();
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '125.25');
    await reviewTrade(tester);
    expect(find.textContaining('ينقص كسر عيار 18'), findsOneWidget);
    expect(find.textContaining('0.37 جرام'), findsWidgets);
  });

  testWidgets('exchange keeps the stepped sale form', (tester) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
      exchangeReturnPayload: const {'note': 'استبدال'},
    );
    expect(find.text('البديل في الاستبدال'), findsOneWidget);
    expect(find.byKey(const Key('trade-next')), findsOneWidget);
    expect(find.byKey(const Key('trade-customer-disclosure')), findsNothing);
    expect(find.byKey(const Key('trade-line-price-0')), findsNothing);
  });
}
