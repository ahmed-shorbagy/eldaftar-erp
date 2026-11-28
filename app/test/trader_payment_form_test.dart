// Owner answer of 2026-11-27 (C4, ADR 0056 decision 6): paying a trader from
// «الحسابات» is «زي إضافة أو تعديل وزنة بس هتكون خصم على طول»: grams from
// «الكسر» by karat, from his items, and cash by method.
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_contract.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_copy.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_payment_form.dart';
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

const _traderId = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const _barId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11';
const _coinId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa12';

/// «الحاج حسين» is owed 100.00 g of 21 and 1,000 pounds.
TraderDetail _trader({
  List<(int, int)> gold = const [(21, 100000)],
  int piastres = 100000,
  int pending = 0,
}) => TraderDetail(
  id: _traderId,
  displayName: 'الحاج حسين',
  phone: '',
  note: '',
  active: true,
  createdAt: '2026-11-27T08:00:00Z',
  originalHeldMilligrams: BigInt.zero,
  currentHeldMilligrams: BigInt.zero,
  pendingReceiptCount: BigInt.from(pending),
  cashPayableRemainingPiastres: BigInt.from(piastres),
  goldRemaining: [
    for (final (karat, milligrams) in gold)
      TraderGoldBalance(
        karat: karat,
        initialMilligrams: BigInt.from(milligrams),
        remainingMilligrams: BigInt.from(milligrams),
      ),
  ],
  buckets: const [],
);

AdditionLine _scrap(int karat, int milligrams) => AdditionLine(
  itemName: 'كسر',
  category: 'scrap',
  karat: karat,
  milligrams: BigInt.from(milligrams),
  count: null,
);

AdditionLine _item(String name, int karat, int milligrams, int count) =>
    AdditionLine(
      itemName: name,
      category: 'worked_jewelry',
      karat: karat,
      milligrams: BigInt.from(milligrams),
      count: BigInt.from(count),
    );

InventoryResult<ReviewedCommand> _review({
  List<AdditionLine> lines = const [],
  List<TraderTender> tenders = const [],
  List<({int karat, BigInt milligrams})>? owed,
  int owedPiastres = 100000,
}) => reviewTraderPayment(
  day: day,
  traderId: _traderId,
  lines: lines,
  tenders: tenders,
  owedGold: owed ?? [(karat: 21, milligrams: BigInt.from(100000))],
  owedPiastres: BigInt.from(owedPiastres),
);

InventoryIssueCode? _refusal(InventoryResult<ReviewedCommand> result) =>
    result is InventoryRejected<ReviewedCommand> ? result.code : null;

Future<List<PendingFinancialCommand>> _pump(
  WidgetTester tester,
  Widget Function(InventoryFormScope scope) form, {
  Brightness brightness = Brightness.light,
  double width = 390,
  double height = 2400,
  FinancialCommandResult result = const FinancialCommitted(
    operationId,
    replayed: false,
  ),
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final sent = <PendingFinancialCommand>[];
  final flow = InventoryCommandFlow(
    gateway: QuietInventory((command) async {
      sent.add(command);
      return result;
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

Future<void> _type(WidgetTester tester, Key field, String text) async {
  await tester.ensureVisible(find.byKey(field));
  await tester.enterText(find.byKey(field), text);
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
  group('the rule', () {
    test('scrap, an item and cash leave together in one command', () {
      final review =
          (_review(
                    lines: [_scrap(21, 30000), _item('خواتم', 21, 20000, 4)],
                    tenders: [
                      (
                        method: 'instant_transfer',
                        piastres: BigInt.from(40000),
                      ),
                    ],
                  )
                  as InventoryAccepted<ReviewedCommand>)
              .value;
      expect(review.kind, 'trader_payment');
      expect(inventoryRpcs[review.kind], 'post_trader_payment_v1');
      expect(review.payload, {
        'version': 1,
        'kind': 'trader_payment',
        'expected_day_id': day.dayId,
        'expected_day_version': day.versionWire,
        'trader_id': _traderId,
        'lines': [
          {
            'item_name': 'كسر',
            'category': 'scrap',
            'karat': 21,
            'milligrams': '30000',
            'count': null,
          },
          {
            'item_name': 'خواتم',
            'category': 'worked_jewelry',
            'karat': 21,
            'milligrams': '20000',
            'count': '4',
          },
        ],
        'tenders': [
          {'method': 'instant_transfer', 'piastres': '40000'},
        ],
      });
      // Always a deduction: every effect takes from the shop.
      expect(review.effects, isNotEmpty);
      expect(review.effects.every((effect) => effect.delta.isNegative), isTrue);
    });

    test('nothing is compared with what the shop holds («يتسلب عادي»)', () {
      // No stock is passed in at all: the rule only knows what he is owed.
      expect(_refusal(_review(lines: [_item('خواتم', 21, 100000, 0)])), isNull);
    });

    test('a weight in another karat counts as weight × karat ÷ 21', () {
      // 10.00 g of 18 is 8.57 g of 21.
      expect(
        traderUnitsAs21(
          traderWeightUnits([(karat: 18, milligrams: BigInt.from(10000))]),
        ),
        BigInt.from(8571),
      );
      expect(
        _refusal(
          _review(
            lines: [_scrap(18, 10000)],
            owed: [(karat: 21, milligrams: BigInt.from(8580))],
          ),
        ),
        isNull,
      );
      // 24 counts for more than 21: 87.50 g of 24 pays 100.00 g of 21.
      expect(_refusal(_review(lines: [_scrap(24, 87500)])), isNull);
      expect(
        _refusal(_review(lines: [_scrap(24, 88000)])),
        InventoryIssueCode.traderWeightExceeded,
      );
    });

    test('a hair above what is owed is the rounding of a conversion', () {
      // 116.67 g of 18 is 100.003 g of 21: it pays the whole 100.00 g.
      expect(_refusal(_review(lines: [_scrap(18, 116670)])), isNull);
      expect(
        traderUnitsLeft(
          [(karat: 21, milligrams: BigInt.from(100000))],
          [(karat: 18, milligrams: BigInt.from(116670))],
        ),
        BigInt.zero,
      );
      // One hundredth of a gram more in the same karat is an overpayment.
      expect(
        _refusal(_review(lines: [_scrap(21, 100010)])),
        InventoryIssueCode.traderWeightExceeded,
      );
      expect(
        _refusal(_review(lines: [_scrap(18, 116680)])),
        InventoryIssueCode.traderWeightExceeded,
      );
    });

    test('more than he is owed is refused, weight and money apart', () {
      expect(
        _refusal(_review(lines: [_scrap(21, 100010)])),
        InventoryIssueCode.traderWeightExceeded,
      );
      expect(
        _refusal(
          _review(tenders: [(method: 'cash', piastres: BigInt.from(100001))]),
        ),
        InventoryIssueCode.traderMoneyExceeded,
      );
      // Money never pays weight: no weight owed means no weight is taken.
      expect(
        _refusal(_review(lines: [_scrap(21, 1000)], owed: const [])),
        InventoryIssueCode.traderWeightExceeded,
      );
      // And weight never pays money.
      expect(
        _refusal(
          _review(
            tenders: [(method: 'cash', piastres: BigInt.from(100))],
            owedPiastres: 0,
          ),
        ),
        InventoryIssueCode.traderMoneyExceeded,
      );
      expect(
        inventoryIssueCopy(InventoryIssueCode.traderWeightExceeded),
        'الوزن المُدخل أكبر من وزنة التاجر المتبقية له.',
      );
      expect(
        inventoryFailureCopy('trader_money_exceeded'),
        'المبلغ المُدخل أكبر من النقدية المتبقية للتاجر.',
      );
    });

    test('what cannot be a payment is refused', () {
      expect(_refusal(_review()), InventoryIssueCode.emptyCommand);
      expect(
        _refusal(_review(lines: [_scrap(21, 0)])),
        InventoryIssueCode.weightRequired,
      );
      expect(
        _refusal(_review(lines: [_item('', 21, 1000, 1)])),
        InventoryIssueCode.itemRequired,
      );
      expect(
        _refusal(
          _review(
            lines: [
              AdditionLine(
                itemName: 'سبائك',
                category: 'bullion',
                karat: 21,
                milligrams: BigInt.from(1000),
                count: BigInt.one,
              ),
            ],
          ),
        ),
        InventoryIssueCode.unsupportedCategoryKarat,
      );
      expect(
        _refusal(_review(tenders: [(method: 'cash', piastres: BigInt.zero)])),
        InventoryIssueCode.invalidInput,
      );
      expect(
        _refusal(
          _review(
            tenders: [
              (method: 'cash', piastres: BigInt.from(100)),
              (method: 'cash', piastres: BigInt.from(100)),
            ],
          ),
        ),
        InventoryIssueCode.duplicateLine,
      );
      expect(
        _refusal(
          _review(tenders: [(method: 'cheque', piastres: BigInt.from(100))]),
        ),
        InventoryIssueCode.invalidInput,
      );
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('scrap, an item and cash are entered, reviewed, then saved '
        '(${brightness.name})', (tester) async {
      final sent = await _pump(
        tester,
        (scope) => TraderPaymentForm(
          scope: scope,
          trader: _trader(),
          itemNames: const ['أقفال'],
          itemStates: const {'دبل': false},
        ),
        brightness: brightness,
      );
      expect(find.text('تسديد التاجر'), findsOneWidget);
      expect(find.text('حساب الحاج حسين'), findsOneWidget);
      expect(find.text('وزنة عيار 21: 100.00 جرام'), findsOneWidget);
      expect(find.text('نقدية: 1,000 جنيه'), findsOneWidget);
      // His three places to pay from, in his order.
      expect(find.text('الكسر'), findsOneWidget);
      expect(find.text('الأصناف'), findsOneWidget);
      expect(find.text('النقدية'), findsOneWidget);
      // «الكسر»: 18 and 21 shown, the other karats behind the chip.
      expect(find.byKey(const Key('pay-scrap-18')), findsOneWidget);
      expect(find.byKey(const Key('pay-scrap-21')), findsOneWidget);
      expect(find.byKey(const Key('pay-scrap-24')), findsNothing);
      expect(find.text('عيارات أخرى (24، 22، 14)'), findsOneWidget);
      await _tap(tester, const Key('pay-more-scrap'));
      for (final karat in const [24, 22, 14]) {
        expect(find.byKey(Key('pay-scrap-$karat')), findsOneWidget);
      }
      // Cash by method, and no operation to choose: it is always a deduction.
      for (final method in const ['cash', 'instant_transfer', 'wallet']) {
        expect(find.byKey(Key('pay-cash-$method')), findsOneWidget);
      }
      expect(find.text('اختيار العملية'), findsNothing);

      await _type(tester, const Key('pay-scrap-21'), '30');
      // The shop's items: his own name is offered, a deleted one and scrap
      // are not.
      await tester.ensureVisible(find.byKey(const Key('pay-item-type-0')));
      await tester.tap(find.byKey(const Key('pay-item-type-0')));
      await tester.pumpAndSettle();
      expect(find.text('أقفال'), findsWidgets);
      expect(find.text('دبل'), findsNothing);
      expect(find.text('كسر'), findsNothing);
      await tester.tap(find.text('خواتم').last);
      await tester.pumpAndSettle();
      // As in «خصم», the count starts at zero.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('pay-item-count-0-21')))
            .controller!
            .text,
        '0',
      );
      await _type(tester, const Key('pay-item-grams-0-21'), '20');
      await _type(tester, const Key('pay-item-count-0-21'), '4');
      await _type(tester, const Key('pay-cash-instant_transfer'), '400');
      expect(
        find.text('يتبقى له بعد التسديد\nوزنة 21: 50.00 جرام\nنقدية: 600 جنيه'),
        findsOneWidget,
      );

      await _tap(tester, const Key('command-review'));
      expect(sent, isEmpty);
      expect(find.text('خصم 30.00 جرام: كسر عيار 21'), findsOneWidget);
      expect(
        find.text('خصم 20.00 جرام و4 قطعة: خواتم عيار 21'),
        findsOneWidget,
      );
      expect(find.text('خصم 400 جنيه: انستا'), findsOneWidget);
      expect(
        find.text('وزنة الحاج حسين 21 بعد التسديد: 50.00 جرام'),
        findsOneWidget,
      );
      expect(
        find.text('نقدية الحاج حسين بعد التسديد: 600 جنيه'),
        findsOneWidget,
      );
      expect(
        find.text('لم تُحفظ بعد. اضغط «تأكيد العملية» للحفظ.'),
        findsOneWidget,
      );

      await _tap(tester, const Key('command-submit'));
      expect(sent, hasLength(1));
      expect(sent.single.kind, 'trader_payment');
      final payload = _payload(sent.single);
      expect(payload['trader_id'], _traderId);
      expect(payload['lines'], [
        {
          'item_name': 'كسر',
          'category': 'scrap',
          'karat': 21,
          'milligrams': '30000',
          'count': null,
        },
        {
          'item_name': 'خواتم',
          'category': 'worked_jewelry',
          'karat': 21,
          'milligrams': '20000',
          'count': '4',
        },
      ]);
      expect(payload['tenders'], [
        {'method': 'instant_transfer', 'piastres': '40000'},
      ]);
      // Saved: the page says what is left for him.
      expect(find.byKey(const Key('pay-left-saved')), findsOneWidget);
      expect(
        find.text('المتبقي له\nوزنة 21: 50.00 جرام\nنقدية: 600 جنيه'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('18 against a weight owed in 21 shows what it pays', (
    tester,
  ) async {
    final sent = await _pump(
      tester,
      (scope) => TraderPaymentForm(scope: scope, trader: _trader()),
    );
    await _type(tester, const Key('pay-scrap-18'), '10');
    // 10.00 g of 18 is 8.57 g of 21.
    expect(
      find.text('يتبقى له بعد التسديد\nوزنة 21: 91.43 جرام\nنقدية: 1,000 جنيه'),
      findsOneWidget,
    );
    await _tap(tester, const Key('command-review'));
    expect(find.text('خصم 10.00 جرام: كسر عيار 18'), findsOneWidget);
    expect(
      find.text('وزنة الحاج حسين 21 بعد التسديد: 91.43 جرام'),
      findsOneWidget,
    );
    expect(find.textContaining('نقدية الحاج حسين'), findsNothing);
    await _tap(tester, const Key('command-submit'));
    expect(_payload(sent.single)['tenders'], isEmpty);
  });

  // Found on the emulator on 2026-11-28: on a phone the status line is at the
  // top of the form and the buttons that change it are at the bottom.
  group('on a phone, the status is scrolled into view', () {
    void expectOnScreen(WidgetTester tester, String text) {
      final what = find.text(text);
      expect(what, findsOneWidget);
      final rect = tester.getRect(what);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(800));
    }

    testWidgets('the success once the server confirms it', (tester) async {
      await _pump(
        tester,
        (scope) => TraderPaymentForm(scope: scope, trader: _trader()),
        height: 800,
      );
      // The buttons are below the fold; he scrolls down to each.
      Future<void> scrollAndTap(Key key) async {
        await tester.scrollUntilVisible(
          find.byKey(key),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await _tap(tester, key);
      }

      await _type(tester, const Key('pay-scrap-18'), '10');
      await scrollAndTap(const Key('command-review'));
      await scrollAndTap(const Key('command-submit'));
      expectOnScreen(tester, 'تم حفظ العملية بنجاح.');
    });

    testWidgets('a refusal of the review', (tester) async {
      await _pump(
        tester,
        (scope) => TraderPaymentForm(scope: scope, trader: _trader()),
        height: 800,
      );
      await _type(tester, const Key('pay-cash-cash'), '1000.01');
      await _tap(tester, const Key('command-review'));
      expectOnScreen(tester, 'المبلغ المُدخل أكبر من النقدية المتبقية للتاجر.');
    });
  });

  testWidgets('more than he is owed is refused before anything is sent', (
    tester,
  ) async {
    final sent = await _pump(
      tester,
      (scope) => TraderPaymentForm(scope: scope, trader: _trader()),
    );
    await _type(tester, const Key('pay-scrap-21'), '100.01');
    expect(find.text('المُدخل أكبر من حساب التاجر.'), findsOneWidget);
    await _tap(tester, const Key('command-review'));
    expect(
      find.text('الوزن المُدخل أكبر من وزنة التاجر المتبقية له.'),
      findsOneWidget,
    );
    // Nothing to confirm: «تأكيد العملية» stays off.
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('command-submit')))
          .onPressed,
      isNull,
    );
    await _type(tester, const Key('pay-scrap-21'), '');
    await _type(tester, const Key('pay-cash-cash'), '1000.01');
    await _tap(tester, const Key('command-review'));
    expect(
      find.text('المبلغ المُدخل أكبر من النقدية المتبقية للتاجر.'),
      findsOneWidget,
    );
    expect(sent, isEmpty);
  });

  testWidgets('the server refusing it says why and saves nothing', (
    tester,
  ) async {
    final sent = await _pump(
      tester,
      (scope) => TraderPaymentForm(scope: scope, trader: _trader()),
      result: const FinancialRejected('trader_weight_exceeded'),
    );
    await _type(tester, const Key('pay-scrap-21'), '50');
    await _tap(tester, const Key('command-review'));
    await _tap(tester, const Key('command-submit'));
    expect(sent, hasLength(1));
    expect(
      find.text('الوزن المُدخل أكبر من وزنة التاجر المتبقية له.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('pay-left-saved')), findsNothing);
  });

  testWidgets('bullion and coins are paid by count from the shop’s items', (
    tester,
  ) async {
    final sent = await _pump(
      tester,
      (scope) => TraderPaymentForm(
        scope: scope,
        trader: _trader(),
        denominations: [
          CatalogDenomination(
            id: _barId,
            label: '1.00 جرام',
            nominalMilligrams: BigInt.from(1000),
            active: true,
            createdAt: '2026-11-25T08:00:00Z',
          ),
        ],
        coins: [
          CatalogCoin(
            id: _coinId,
            label: 'ربع جنيه',
            nominalMilligrams: BigInt.from(2000),
            active: true,
            createdAt: '2026-11-25T08:00:00Z',
          ),
        ],
      ),
    );
    await _choose(tester, const Key('pay-item-type-0'), 'سبائك');
    // Bullion is 24 only, and its weight is not typed.
    expect(find.byKey(const Key('pay-item-row-0-24')), findsOneWidget);
    expect(find.byKey(const Key('pay-item-row-0-21')), findsNothing);
    await _choose(tester, const Key('pay-item-piece-0'), '1.00 جرام');
    expect(find.byKey(const Key('pay-item-grams-0-24')), findsNothing);
    await _type(tester, const Key('pay-item-count-0-24'), '3');
    expect(
      find.descendant(
        of: find.byKey(const Key('pay-item-computed-0-24')),
        matching: find.text('3.00'),
      ),
      findsOneWidget,
    );
    await _tap(tester, const Key('pay-add-item'));
    await _choose(tester, const Key('pay-item-type-1'), 'جنيهات');
    await _choose(tester, const Key('pay-item-piece-1'), 'ربع جنيه');
    await _type(tester, const Key('pay-item-count-1-21'), '2');
    await _tap(tester, const Key('command-review'));
    expect(
      find.text('خصم 3.00 جرام و3 قطعة: 1.00 جرام عيار 24'),
      findsOneWidget,
    );
    expect(
      find.text('خصم 4.00 جرام و2 قطعة: ربع جنيه عيار 21'),
      findsOneWidget,
    );
    await _tap(tester, const Key('command-submit'));
    expect(_payload(sent.single)['lines'], [
      {
        'item_name': '1.00 جرام',
        'category': 'bullion',
        'karat': 24,
        'milligrams': '3000',
        'count': '3',
      },
      {
        'item_name': 'ربع جنيه',
        'category': 'coin',
        'karat': 21,
        'milligrams': '4000',
        'count': '2',
      },
    ]);
  });

  testWidgets('a trader who is owed nothing cannot be paid', (tester) async {
    await _pump(
      tester,
      (scope) => TraderPaymentForm(
        scope: scope,
        trader: _trader(gold: const [], piastres: 0, pending: 1),
      ),
    );
    expect(find.byKey(const Key('pay-nothing-owed')), findsOneWidget);
    expect(find.textContaining('إضافة إلى المخزون'), findsOneWidget);
    expect(find.byKey(const Key('pay-scrap-21')), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('command-review')))
          .onPressed,
      isNull,
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets('the form fits a 320 px phone at a 130 % font '
        '(${brightness.name})', (tester) async {
      await _pump(
        tester,
        (scope) => MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 2800),
            textScaler: TextScaler.linear(1.3),
          ),
          child: TraderPaymentForm(
            scope: scope,
            trader: _trader(
              gold: const [(18, 12340), (21, 100000), (24, 5000)],
            ),
            itemNames: const ['انسيالات'],
          ),
        ),
        brightness: brightness,
        width: 320,
        height: 2800,
      );
      await _tap(tester, const Key('pay-more-scrap'));
      await _choose(tester, const Key('pay-item-type-0'), 'انسيالات');
      await _tap(tester, const Key('pay-item-more-0'));
      await _type(tester, const Key('pay-item-grams-0-18'), '12.34');
      await _type(tester, const Key('pay-item-count-0-18'), '3');
      await _type(tester, const Key('pay-cash-wallet'), '250.50');
      await _tap(tester, const Key('command-review'));
      expect(find.byKey(const Key('quick-review')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
