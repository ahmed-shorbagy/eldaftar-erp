// Owner answer of 2026-11-25 (B7): on a trader's account «إضافة إلى المخزون»
// takes the weight he gave item by item, «أكني بدخل إضافة أو تعديل وزنة», and
// the alert is done once the whole weight is entered (ADR 0054).
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_stock_form.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inventory_widget_test.dart'
    show
        MemoryLocker,
        QuietInventory,
        QuietOpening,
        day,
        operationId,
        shopId,
        userId;

const _receiptId = 'dddddddd-dddd-4ddd-8ddd-dddddddddd01';
const _otherId = 'dddddddd-dddd-4ddd-8ddd-dddddddddd02';
const _traderId = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';

/// 100.00 g and 20 pieces of karat 21, received from a trader.
ReceiptSnapshot _weight({
  String id = _receiptId,
  String policy = 'custody',
  String ownerKind = 'trader',
  String category = 'worked_jewelry',
  int karat = 21,
  int milligrams = 100000,
  int? count = 20,
}) => ReceiptSnapshot(
  id: id,
  ownerKind: ownerKind,
  policy: policy,
  traderId: _traderId,
  counterpartyName: 'محمود',
  productId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa01',
  lotId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb01',
  category: category,
  karat: karat,
  remainingMilligrams: BigInt.from(milligrams),
  remainingCount: count == null ? null : BigInt.from(count),
  productName: 'وزنة',
);

TraderStockLine _line(String name, int milligrams, int count) =>
    TraderStockLine(
      itemName: name,
      milligrams: BigInt.from(milligrams),
      count: BigInt.from(count),
    );

InventoryIssueCode? _refusal(
  List<TraderStockLine> lines, {
  ReceiptSnapshot? receipt,
}) {
  final result = reviewTraderStockAddition(
    day: day,
    receipt: receipt ?? _weight(),
    lines: lines,
  );
  return result is InventoryRejected<ReviewedCommand> ? result.code : null;
}

Future<List<PendingFinancialCommand>> _pump(
  WidgetTester tester,
  Widget Function(InventoryFormScope scope) form, {
  Brightness brightness = Brightness.light,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final sent = <PendingFinancialCommand>[];
  final flow = InventoryCommandFlow(
    gateway: QuietInventory((command) async {
      sent.add(command);
      return const FinancialCommitted(operationId, replayed: false);
    }),
    statusGateway: QuietOpening(),
    store: MemoryLocker(),
  );
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      home: form(
        InventoryFormScope(
          flow: flow,
          userId: userId,
          shopId: shopId,
          readOnly: false,
          day: day,
          reloadDay: () async => day,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sent;
}

Future<void> _choose(WidgetTester tester, Key field, String option) async {
  await tester.ensureVisible(find.byKey(field));
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _enterLine(
  WidgetTester tester,
  int line,
  String item,
  String grams,
  String count,
) async {
  await _choose(tester, Key('trader-stock-item-$line'), item);
  await tester.enterText(find.byKey(Key('trader-stock-grams-$line')), grams);
  await tester.enterText(find.byKey(Key('trader-stock-count-$line')), count);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Map<String, Object?> _payload(PendingFinancialCommand command) =>
    Map<String, Object?>.from(command.body['p_payload'] as Map);

void main() {
  group('domain', () {
    test('his example: 50 g of «خواتم» and 30 g of «حلقان» out of 100 g', () {
      final review =
          (reviewTraderStockAddition(
                    day: day,
                    receipt: _weight(),
                    lines: [
                      _line('خواتم', 50000, 10),
                      _line('حلقان', 30000, 6),
                    ],
                  )
                  as InventoryAccepted<ReviewedCommand>)
              .value;
      expect(review.kind, 'ownership_transfer');
      expect(review.payload['receipt_id'], _receiptId);
      expect(review.payload['milligrams'], '80000');
      expect(review.payload['count'], '16');
      expect(review.payload['reason'], 'إضافة إلى المخزون');
      // The trader is owed what was entered, in the karat he gave it in.
      expect(review.payload['obligation_karat'], 21);
      expect(review.payload['obligation_milligrams'], '80000');
      expect(review.payload['lines'], [
        {'item_name': 'خواتم', 'milligrams': '50000', 'count': '10'},
        {'item_name': 'حلقان', 'milligrams': '30000', 'count': '6'},
      ]);
      // A part of the weight: his alert stays until the rest is entered.
      expect(review.partial, isTrue);
      expect(review.notes, ['gold_obligation_only', 'partial_quantity']);
      // No money moves.
      expect(review.payload.containsKey('price_piastres'), isFalse);
      expect(review.payload.containsKey('tenders'), isFalse);
    });

    test('the whole weight entered is not partial', () {
      final review =
          (reviewTraderStockAddition(
                    day: day,
                    receipt: _weight(),
                    lines: [
                      _line('خواتم', 50000, 10),
                      _line('حلقان', 30000, 6),
                      _line('سلاسل', 20000, 4),
                    ],
                  )
                  as InventoryAccepted<ReviewedCommand>)
              .value;
      expect(review.partial, isFalse);
      expect(review.notes, contains('full_quantity'));
      expect(review.payload['milligrams'], '100000');
      expect(review.payload['count'], '20');
    });

    test('what cannot be entered', () {
      expect(_refusal(const []), InventoryIssueCode.emptyCommand);
      expect(_refusal([_line('', 1000, 1)]), InventoryIssueCode.itemRequired);
      // What is missing is named.
      expect(
        _refusal([_line('خواتم', 0, 1)]),
        InventoryIssueCode.weightRequired,
      );
      expect(
        _refusal([_line('خواتم', 1000, 0)]),
        InventoryIssueCode.countRequired,
      );
      expect(
        _refusal([_line('كسر', 1000, 1)]),
        InventoryIssueCode.invalidInput,
      );
      // More grams, or more pieces, than he gave.
      expect(
        _refusal([_line('خواتم', 100010, 20)]),
        InventoryIssueCode.exceedsRemaining,
      );
      expect(
        _refusal([_line('خواتم', 50000, 21)]),
        InventoryIssueCode.exceedsRemaining,
      );
      // The grams and the pieces of a weight end together.
      expect(
        _refusal([_line('خواتم', 100000, 19)]),
        InventoryIssueCode.stockPairMismatch,
      );
      expect(
        _refusal([_line('خواتم', 90000, 20)]),
        InventoryIssueCode.stockPairMismatch,
      );
    });

    test('only a trader\'s weight of items is entered by item', () {
      final line = [_line('خواتم', 1000, 1)];
      for (final receipt in [
        _weight(policy: 'deferred', ownerKind: 'shop'),
        _weight(category: 'bullion', karat: 24),
        _weight(category: 'scrap', count: null),
      ]) {
        expect(
          _refusal(line, receipt: receipt),
          InventoryIssueCode.invalidInput,
        );
        expect(traderWeightByItem(receipt), isFalse);
      }
      expect(traderWeightByItem(_weight()), isTrue);
      expect(traderWeightByItem(_weight(milligrams: 0, count: 0)), isFalse);
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('the weight is entered item by item, reviewed, then saved '
        '(${brightness.name})', (tester) async {
      final sent = await _pump(
        tester,
        (scope) => TraderStockForm(
          scope: scope,
          traderName: 'محمود',
          receipts: [_weight()],
          itemNames: const ['أقفال'],
          itemStates: const {'دبل': false},
        ),
        brightness: brightness,
      );
      expect(find.text('إضافة إلى المخزون'), findsOneWidget);
      expect(find.text('وزنة محمود'), findsOneWidget);
      expect(find.text('عيار 21: 100.00 جرام و20 قطعة'), findsOneWidget);
      expect(
        find.text('يتبقى من الوزنة: 100.00 جرام و20 قطعة'),
        findsOneWidget,
      );
      // One weight: nothing to choose between.
      expect(find.byKey(const Key('trader-stock-weight')), findsNothing);
      // The shop's items: his own name is offered, a deleted one is not.
      await tester.tap(find.byKey(const Key('trader-stock-item-0')));
      await tester.pumpAndSettle();
      expect(find.text('أقفال'), findsWidgets);
      expect(find.text('دبل'), findsNothing);
      await tester.tap(find.text('خواتم').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('trader-stock-grams-0')),
        '50',
      );
      await tester.enterText(
        find.byKey(const Key('trader-stock-count-0')),
        '10',
      );
      await tester.pump();
      expect(find.text('يتبقى من الوزنة: 50.00 جرام و10 قطعة'), findsOneWidget);
      await _tap(tester, const Key('trader-stock-add-line'));
      await _enterLine(tester, 1, 'حلقان', '30', '6');
      expect(find.text('يتبقى من الوزنة: 20.00 جرام و4 قطعة'), findsOneWidget);

      await _tap(tester, const Key('command-review'));
      expect(sent, isEmpty);
      expect(
        find.text('إضافة 50.00 جرام و10 قطعة: خواتم عيار 21'),
        findsOneWidget,
      );
      expect(
        find.text('إضافة 30.00 جرام و6 قطعة: حلقان عيار 21'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('quick-review')),
          matching: find.text('يتبقى من الوزنة: 20.00 جرام و4 قطعة'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('يُسجَّل لحساب محمود: 80.00 جرام عيار 21'),
        findsOneWidget,
      );
      await _tap(tester, const Key('command-submit'));
      expect(tester.takeException(), isNull);
      expect(sent.single.kind, 'ownership_transfer');
      final payload = _payload(sent.single);
      expect(payload['receipt_id'], _receiptId);
      expect(payload['milligrams'], '80000');
      expect(payload['count'], '16');
      expect(payload['obligation_karat'], 21);
      expect(payload['obligation_milligrams'], '80000');
      expect(payload['lines'], [
        {'item_name': 'خواتم', 'milligrams': '50000', 'count': '10'},
        {'item_name': 'حلقان', 'milligrams': '30000', 'count': '6'},
      ]);
      expect(find.textContaining('تم حفظ العملية بنجاح'), findsOneWidget);
      expect(find.textContaining('لم تُحفظ بعد'), findsNothing);
      // Emulator check of 2026-11-25: once saved, the page no longer shows
      // the weight as it was before this entry; it says what is left.
      expect(find.text('عيار 21: 100.00 جرام و20 قطعة'), findsNothing);
      expect(find.text('يتبقى من الوزنة: 20.00 جرام و4 قطعة'), findsOneWidget);
      // And a saved page is finished: its fields no longer open.
      await tester.tap(
        find.byKey(const Key('trader-stock-item-0')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('سلاسل'), findsNothing);
    });
  }

  testWidgets('more than the weight is not reviewed or sent', (tester) async {
    final sent = await _pump(
      tester,
      (scope) => TraderStockForm(
        scope: scope,
        traderName: 'محمود',
        receipts: [_weight()],
      ),
    );
    await _enterLine(tester, 0, 'خواتم', '120', '20');
    expect(find.text('المُدخل أكبر من الوزنة.'), findsOneWidget);
    await _tap(tester, const Key('command-review'));
    expect(find.byKey(const Key('quick-review')), findsNothing);
    expect(find.text('الكمية أكبر من المتبقي.'), findsOneWidget);
    // All the grams but not all the pieces.
    await tester.enterText(
      find.byKey(const Key('trader-stock-grams-0')),
      '100',
    );
    await tester.enterText(find.byKey(const Key('trader-stock-count-0')), '19');
    await tester.pump();
    await _tap(tester, const Key('command-review'));
    expect(
      find.text('الوزن والعدد يجب أن ينتهيا معاً أو يبقيا معاً.'),
      findsOneWidget,
    );
    // A weight with no item chosen.
    await _tap(tester, const Key('trader-stock-add-line'));
    await tester.enterText(find.byKey(const Key('trader-stock-grams-1')), '1');
    await tester.enterText(find.byKey(const Key('trader-stock-count-1')), '1');
    await tester.enterText(find.byKey(const Key('trader-stock-grams-0')), '50');
    await tester.enterText(find.byKey(const Key('trader-stock-count-0')), '10');
    await tester.pump();
    await _tap(tester, const Key('command-review'));
    expect(find.text('اختر الصنف قبل المراجعة.'), findsOneWidget);
    // The line is removed and the rest is reviewed.
    await _tap(tester, const Key('trader-stock-remove-1'));
    expect(find.byKey(const Key('trader-stock-grams-1')), findsNothing);
    await _tap(tester, const Key('command-review'));
    expect(
      find.text('إضافة 50.00 جرام و10 قطعة: خواتم عيار 21'),
      findsOneWidget,
    );
    expect(sent, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('two weights from one trader: he chooses which, and the whole '
      'of one is entered', (tester) async {
    final sent = await _pump(
      tester,
      (scope) => TraderStockForm(
        scope: scope,
        traderName: 'محمود',
        receipts: [
          _weight(),
          _weight(id: _otherId, karat: 18, milligrams: 12340, count: 3),
          // A bullion weight is not entered by item and is not offered.
          _weight(
            id: 'dddddddd-dddd-4ddd-8ddd-dddddddddd03',
            category: 'bullion',
            karat: 24,
          ),
        ],
      ),
    );
    await tester.tap(find.byKey(const Key('trader-stock-weight')));
    await tester.pumpAndSettle();
    expect(find.textContaining('عيار 24'), findsNothing);
    await tester.tap(find.text('عيار 18: 12.34 جرام و3 قطعة').last);
    await tester.pumpAndSettle();
    expect(find.text('يتبقى من الوزنة: 12.34 جرام و3 قطعة'), findsOneWidget);
    await _enterLine(tester, 0, 'سلاسل', '12.34', '3');
    expect(find.text('يتبقى من الوزنة: 0.00 جرام و0 قطعة'), findsOneWidget);
    await _tap(tester, const Key('command-review'));
    expect(
      find.text('إضافة 12.34 جرام و3 قطعة: سلاسل عيار 18'),
      findsOneWidget,
    );
    expect(find.text('لا يتبقى من وزنة محمود شيء لم يُضف.'), findsOneWidget);
    expect(
      find.text('يُسجَّل لحساب محمود: 12.34 جرام عيار 18'),
      findsOneWidget,
    );
    await _tap(tester, const Key('command-submit'));
    // Saved, with nothing of this weight left to enter.
    expect(find.text('لا يتبقى من وزنة محمود شيء لم يُضف.'), findsOneWidget);
    expect(find.byKey(const Key('trader-stock-weight')), findsNothing);
    final payload = _payload(sent.single);
    expect(payload['receipt_id'], _otherId);
    expect(payload['obligation_karat'], 18);
    expect(payload['obligation_milligrams'], '12340');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the form fits a 320 px phone at a large font', (tester) async {
    await _pump(
      tester,
      (scope) => MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 1400),
          textScaler: TextScaler.linear(1.3),
        ),
        child: TraderStockForm(
          scope: scope,
          traderName: 'محمود عبد الرحمن السيد',
          receipts: [_weight()],
        ),
      ),
      width: 320,
    );
    await _tap(tester, const Key('trader-stock-add-line'));
    await _enterLine(tester, 0, 'انسيالات', '50', '10');
    await _tap(tester, const Key('command-review'));
    expect(tester.takeException(), isNull);
  });
}
