// Owner feedback of 2026-11-24: «إضافة أو تعديل وزنة» and «إضافة أو تعديل
// نقدية» above the «الجرد الفوري» table, with the old app's fields.
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_quick_forms.dart';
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

Future<List<PendingFinancialCommand>> _pump(
  WidgetTester tester,
  Widget Function(InventoryFormScope scope) form, {
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final sent = <PendingFinancialCommand>[];
  final locker = MemoryLocker();
  final flow = InventoryCommandFlow(
    gateway: QuietInventory((command) async {
      sent.add(command);
      return const FinancialCommitted(operationId, replayed: false);
    }),
    statusGateway: QuietOpening(),
    store: locker,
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
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _reviewAndConfirm(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('command-review')));
  await tester.tap(find.byKey(const Key('command-review')));
  await tester.pumpAndSettle();
}

Map<String, Object?> _payload(PendingFinancialCommand command) =>
    Map<String, Object?>.from(command.body['p_payload'] as Map);

AdditionLine _line(
  String category,
  int karat,
  int milligrams,
  int? count, {
  String name = 'خواتم',
}) => AdditionLine(
  itemName: name,
  category: category,
  karat: karat,
  milligrams: BigInt.from(milligrams),
  count: count == null ? null : BigInt.from(count),
);

const _barId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _coinId = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';

/// The shop's bullion items: one he can choose and one he deleted.
final _bars = [
  CatalogDenomination(
    id: _barId,
    label: '100.00 جرام',
    nominalMilligrams: BigInt.from(100000),
    active: true,
    createdAt: '2026-11-24T10:00:00Z',
  ),
  CatalogDenomination(
    id: 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    label: '50.00 جرام',
    nominalMilligrams: BigInt.from(50000),
    active: false,
    createdAt: '2026-11-24T10:00:00Z',
  ),
];

final _coinItems = [
  CatalogCoin(
    id: _coinId,
    label: 'ربع جنيه',
    nominalMilligrams: BigInt.from(2000),
    active: true,
    createdAt: '2026-11-24T10:00:00Z',
  ),
];

void main() {
  group('domain', () {
    test('the type list is the old one: coins, bullion, scrap, the items', () {
      final types = weightAdjustTypes(['أقفال', 'خواتم', 'رصيد افتتاحي مجمّع']);
      expect(types.take(4), ['جنيهات', 'سبائك', 'كسر', 'محابس']);
      expect(types.last, 'أقفال');
      expect(types.where((type) => type == 'خواتم'), hasLength(1));
      expect(types, isNot(contains('رصيد افتتاحي مجمّع')));
    });

    test('a deduction names the item and karat, not a lot', () {
      final result = reviewItemDeduction(
        day: day,
        reason: 'خصم وزنة',
        lines: [
          _line('worked_jewelry', 18, 1500, 1),
          _line('worked_jewelry', 21, 2000, 0),
          _line('scrap', 24, 500, null, name: 'كسر'),
        ],
      );
      final command = (result as InventoryAccepted<ReviewedCommand>).value;
      expect(command.kind, 'inventory_removal');
      expect(command.payload['reason'], 'خصم وزنة');
      expect(command.payload['lines'], [
        {
          'item_name': 'خواتم',
          'category': 'worked_jewelry',
          'karat': 18,
          'milligrams': '1500',
          'count': '1',
        },
        {
          'item_name': 'خواتم',
          'category': 'worked_jewelry',
          'karat': 21,
          'milligrams': '2000',
          'count': '0',
        },
        {
          'item_name': 'كسر',
          'category': 'scrap',
          'karat': 24,
          'milligrams': '500',
          'count': null,
        },
      ]);
    });

    test('a deduction needs a weight, and scrap carries no count', () {
      InventoryIssueCode code(AdditionLine line) =>
          (reviewItemDeduction(day: day, reason: 'خصم وزنة', lines: [line])
                  as InventoryRejected<ReviewedCommand>)
              .code;
      expect(
        code(_line('worked_jewelry', 18, 0, 1)),
        InventoryIssueCode.invalidInput,
      );
      expect(
        code(_line('worked_jewelry', 18, 1000, null)),
        InventoryIssueCode.invalidInput,
      );
      expect(
        code(_line('scrap', 21, 1000, 1, name: 'كسر')),
        InventoryIssueCode.invalidInput,
      );
      expect(
        code(_line('worked_jewelry', 24, 1000, 1)),
        InventoryIssueCode.unsupportedCategoryKarat,
      );
      expect(
        (reviewItemDeduction(day: day, reason: 'خصم وزنة', lines: const [])
                as InventoryRejected<ReviewedCommand>)
            .code,
        InventoryIssueCode.emptyCommand,
      );
    });

    test('a cash deduction is signed and is not held to the balance', () {
      final result = reviewCashAdjustment(
        day: day,
        reason: 'خصم نقدية',
        method: 'instant_transfer',
        piastres: BigInt.from(-99999900),
      );
      final command = (result as InventoryAccepted<ReviewedCommand>).value;
      expect(command.kind, 'inventory_correction');
      expect(command.payload['cash_deltas'], [
        {'method': 'instant_transfer', 'piastres': '-99999900'},
      ]);
      expect(command.payload['metal_deltas'], isEmpty);
      expect(
        (reviewCashAdjustment(
                  day: day,
                  reason: 'إضافة نقدية',
                  method: 'cash',
                  piastres: BigInt.zero,
                )
                as InventoryRejected<ReviewedCommand>)
            .code,
        InventoryIssueCode.emptyCommand,
      );
      expect(
        (reviewCashAdjustment(
                  day: day,
                  reason: 'إضافة نقدية',
                  method: 'cheque',
                  piastres: BigInt.one,
                )
                as InventoryRejected<ReviewedCommand>)
            .code,
        InventoryIssueCode.invalidInput,
      );
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('weight: several karats of one item in one operation '
        '(${brightness.name})', (tester) async {
      final sent = await _pump(
        tester,
        (scope) => WeightAdjustForm(scope: scope, itemNames: const ['أقفال']),
        brightness: brightness,
      );
      expect(find.text('إضافة أو تعديل وزنة'), findsOneWidget);
      // Nothing to fill until the type is chosen.
      expect(find.byKey(const Key('weight-row-18')), findsNothing);
      await _choose(tester, const Key('weight-operation'), 'إضافة');
      await _choose(tester, const Key('weight-type'), 'خواتم');
      // 18 and 21 first; 14 and 22 behind the option, as he asked.
      expect(find.byKey(const Key('weight-row-18')), findsOneWidget);
      expect(find.byKey(const Key('weight-row-21')), findsOneWidget);
      expect(find.byKey(const Key('weight-row-14')), findsNothing);
      expect(find.text('عيارات أخرى (14، 22)'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('weight-grams-18')), '30');
      await tester.enterText(find.byKey(const Key('weight-count-18')), '7');
      await tester.enterText(find.byKey(const Key('weight-grams-21')), '12.5');
      await tester.enterText(find.byKey(const Key('weight-count-21')), '3');
      await tester.tap(find.byKey(const Key('weight-more-karats')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('weight-grams-22')), '4');
      await tester.enterText(find.byKey(const Key('weight-count-22')), '1');
      await _reviewAndConfirm(tester);
      expect(find.text('إضافة 30.00 جرام و7 قطعة: خواتم عيار 18'), findsOne);
      expect(find.text('إضافة 12.50 جرام و3 قطعة: خواتم عيار 21'), findsOne);
      expect(find.text('إضافة 4.00 جرام و1 قطعة: خواتم عيار 22'), findsOne);
      expect(sent, isEmpty);
      await tester.ensureVisible(find.byKey(const Key('command-submit')));
      await tester.tap(find.byKey(const Key('command-submit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final payload = _payload(sent.single);
      expect(payload['kind'], 'inventory_addition');
      expect(payload['reason'], 'إضافة وزنة');
      expect(
        [
          for (final line in payload['lines'] as List)
            '${(line as Map)['item_name']}/${line['karat']}/'
                '${line['milligrams']}/${line['count']}',
        ],
        ['خواتم/18/30000/7', 'خواتم/21/12500/3', 'خواتم/22/4000/1'],
      );
    });
  }

  testWidgets('weight: a deduction may leave the count, scrap has no count', (
    tester,
  ) async {
    final sent = await _pump(tester, (scope) => WeightAdjustForm(scope: scope));
    await _choose(tester, const Key('weight-operation'), 'خصم');
    await _choose(tester, const Key('weight-type'), 'كسر');
    expect(find.byKey(const Key('weight-count-18')), findsNothing);
    expect(find.text('عيارات أخرى (14، 22، 24)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('weight-more-karats')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('weight-grams-24')), '5');
    await _reviewAndConfirm(tester);
    expect(find.text('خصم 5.00 جرام: كسر عيار 24'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('command-submit')));
    await tester.tap(find.byKey(const Key('command-submit')));
    await tester.pumpAndSettle();
    final payload = _payload(sent.single);
    expect(payload['kind'], 'inventory_removal');
    expect(payload['lines'], [
      {
        'item_name': 'كسر',
        'category': 'scrap',
        'karat': 24,
        'milligrams': '5000',
        'count': null,
      },
    ]);
  });

  testWidgets('weight: an addition without a count is not sent', (
    tester,
  ) async {
    final sent = await _pump(tester, (scope) => WeightAdjustForm(scope: scope));
    await _choose(tester, const Key('weight-operation'), 'إضافة');
    await _choose(tester, const Key('weight-type'), 'خواتم');
    await tester.enterText(find.byKey(const Key('weight-grams-18')), '100');
    await _reviewAndConfirm(tester);
    expect(find.byKey(const Key('quick-review')), findsNothing);
    expect(find.text('البيانات المدخلة غير صالحة.'), findsOneWidget);
    expect(sent, isEmpty);
  });

  // Owner answers of 2026-11-25: «4 في ربع بجرام» and «مش هتزيد أو هتقل عن
  // كدا». He enters the count; the weight is the count times the item's.
  testWidgets('weight: a bullion weight is the count times the item', (
    tester,
  ) async {
    final sent = await _pump(
      tester,
      (scope) => WeightAdjustForm(scope: scope, denominations: _bars),
    );
    await _choose(tester, const Key('weight-operation'), 'إضافة');
    await _choose(tester, const Key('weight-type'), 'سبائك');
    await _choose(tester, const Key('weight-bullion-item'), '100.00 جرام');
    // Bullion is karat 24 only, and its weight is not typed.
    expect(find.byKey(const Key('weight-row-24')), findsOneWidget);
    expect(find.byKey(const Key('weight-row-18')), findsNothing);
    expect(find.byKey(const Key('weight-grams-24')), findsNothing);
    final computed = find.byKey(const Key('weight-computed-24'));
    expect(
      find.descendant(of: computed, matching: find.text('0.00')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('weight-count-24')), '3');
    await tester.pump();
    expect(
      find.descendant(of: computed, matching: find.text('300.00')),
      findsOneWidget,
    );
    await _reviewAndConfirm(tester);
    expect(
      find.text('إضافة 300.00 جرام و3 قطعة: 100.00 جرام عيار 24'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const Key('command-submit')));
    await tester.tap(find.byKey(const Key('command-submit')));
    await tester.pumpAndSettle();
    final line = (_payload(sent.single)['lines'] as List).single as Map;
    expect(line['milligrams'], '300000');
    expect(line['count'], '3');
  });

  // A coin item saved before its weight became required has none to
  // multiply, so its weight is still typed.
  testWidgets('weight: an older coin item without a weight is typed', (
    tester,
  ) async {
    await _pump(
      tester,
      (scope) => WeightAdjustForm(
        scope: scope,
        coins: const [
          CatalogCoin(
            id: _coinId,
            label: 'عملة قديمة',
            nominalMilligrams: null,
            active: true,
            createdAt: '2026-11-24T10:00:00Z',
          ),
        ],
      ),
    );
    await _choose(tester, const Key('weight-operation'), 'إضافة');
    await _choose(tester, const Key('weight-type'), 'جنيهات');
    expect(find.byKey(const Key('weight-grams-21')), findsNothing);
    await _choose(tester, const Key('weight-coin-item'), 'عملة قديمة');
    expect(find.byKey(const Key('weight-grams-21')), findsOneWidget);
    expect(find.byKey(const Key('weight-computed-21')), findsNothing);
  });

  // Owner answer of 2026-11-25: in «خصم» the count is «تلقائياً زيرو» and he
  // edits it.
  testWidgets('weight: the count starts at zero in «خصم» only', (tester) async {
    final sent = await _pump(tester, (scope) => WeightAdjustForm(scope: scope));
    String count() => tester
        .widget<TextField>(find.byKey(const Key('weight-count-18')))
        .controller!
        .text;
    await _choose(tester, const Key('weight-operation'), 'خصم');
    await _choose(tester, const Key('weight-type'), 'خواتم');
    expect(count(), '0');
    await _choose(tester, const Key('weight-operation'), 'إضافة');
    expect(count(), '');
    await _choose(tester, const Key('weight-operation'), 'خصم');
    expect(count(), '0');
    // A zero count alone is not an operation.
    await _reviewAndConfirm(tester);
    expect(find.byKey(const Key('quick-review')), findsNothing);
    expect(sent, isEmpty);
    // The weight with the count left at zero is.
    await tester.enterText(find.byKey(const Key('weight-grams-18')), '4.5');
    await _reviewAndConfirm(tester);
    expect(find.text('خصم 4.50 جرام: خواتم عيار 18'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('command-submit')));
    await tester.tap(find.byKey(const Key('command-submit')));
    await tester.pumpAndSettle();
    final line = (_payload(sent.single)['lines'] as List).single as Map;
    expect(line['milligrams'], '4500');
    expect(line['count'], '0');
  });

  // Owner, 2026-11-24: he chooses «في أنهي صنف فيهم، في أنهي خانة». A bullion
  // or coin weight is never saved under the type name alone.
  for (final add in [true, false]) {
    final verb = add ? 'إضافة' : 'خصم';
    testWidgets('weight: bullion needs its item ($verb)', (tester) async {
      final sent = await _pump(
        tester,
        (scope) => WeightAdjustForm(scope: scope, denominations: _bars),
      );
      await _choose(tester, const Key('weight-operation'), verb);
      await _choose(tester, const Key('weight-type'), 'سبائك');
      // The deleted item is not offered.
      await tester.tap(find.byKey(const Key('weight-bullion-item')));
      await tester.pumpAndSettle();
      expect(find.text('50.00 جرام'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weight-grams-24')), findsNothing);
      await tester.enterText(find.byKey(const Key('weight-count-24')), '2');
      expect(find.text('اختر الصنف.'), findsNothing);
      await _reviewAndConfirm(tester);
      expect(find.text('اختر الصنف.'), findsOneWidget);
      expect(find.text('اختر الصنف قبل المراجعة.'), findsOneWidget);
      expect(find.byKey(const Key('quick-review')), findsNothing);
      expect(sent, isEmpty);

      await _choose(tester, const Key('weight-bullion-item'), '100.00 جرام');
      expect(find.text('اختر الصنف.'), findsNothing);
      await _reviewAndConfirm(tester);
      expect(
        find.text('$verb 200.00 جرام و2 قطعة: 100.00 جرام عيار 24'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('command-submit')));
      await tester.tap(find.byKey(const Key('command-submit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final payload = _payload(sent.single);
      expect(payload['kind'], add ? 'inventory_addition' : 'inventory_removal');
      expect(payload['lines'], [
        {
          'item_name': '100.00 جرام',
          'category': 'bullion',
          'karat': 24,
          'milligrams': '200000',
          'count': '2',
          // An addition carries the item itself; a deduction names it, and
          // the server takes that item's stock only.
          if (add) 'denomination_id': _barId,
          if (add) 'coin_type_id': null,
        },
      ]);
    });

    testWidgets('weight: coins need their item ($verb)', (tester) async {
      final sent = await _pump(
        tester,
        (scope) => WeightAdjustForm(scope: scope, coins: _coinItems),
      );
      await _choose(tester, const Key('weight-operation'), verb);
      await _choose(tester, const Key('weight-type'), 'جنيهات');
      await tester.enterText(find.byKey(const Key('weight-count-21')), '2');
      await _reviewAndConfirm(tester);
      expect(find.text('اختر الصنف.'), findsOneWidget);
      expect(find.byKey(const Key('quick-review')), findsNothing);
      expect(sent, isEmpty);

      await _choose(tester, const Key('weight-coin-item'), 'ربع جنيه');
      await _reviewAndConfirm(tester);
      await tester.ensureVisible(find.byKey(const Key('command-submit')));
      await tester.tap(find.byKey(const Key('command-submit')));
      await tester.pumpAndSettle();
      final payload = _payload(sent.single);
      expect(payload['kind'], add ? 'inventory_addition' : 'inventory_removal');
      expect(payload['lines'], [
        {
          'item_name': 'ربع جنيه',
          'category': 'coin',
          'karat': 21,
          'milligrams': '4000',
          'count': '2',
          if (add) 'denomination_id': null,
          if (add) 'coin_type_id': _coinId,
        },
      ]);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('weight: with no bullion or coin item he is sent to '
        '«إضافة أو حذف صنف» (${brightness.name})', (tester) async {
      final sent = await _pump(
        tester,
        // A deleted item is the same as none.
        (scope) => WeightAdjustForm(scope: scope, denominations: [_bars.last]),
        brightness: brightness,
      );
      await _choose(tester, const Key('weight-operation'), 'إضافة');
      await _choose(tester, const Key('weight-type'), 'سبائك');
      expect(
        find.text(
          'لا توجد أصناف سبائك. أضف الصنف أولًا من «إضافة أو حذف صنف».',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('weight-bullion-item')), findsNothing);
      expect(find.byKey(const Key('weight-row-24')), findsNothing);
      // Nothing to review until an item exists.
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('command-review')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const Key('quick-review')), findsNothing);

      await _choose(tester, const Key('weight-type'), 'جنيهات');
      expect(
        find.text(
          'لا توجد أصناف جنيهات. أضف الصنف أولًا من «إضافة أو حذف صنف».',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('weight-row-21')), findsNothing);
      // Items and scrap are not held to an item.
      await _choose(tester, const Key('weight-type'), 'كسر');
      expect(find.byKey(const Key('weight-no-item')), findsNothing);
      expect(find.byKey(const Key('weight-row-21')), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('command-review')))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
      expect(sent, isEmpty);
    });
  }

  testWidgets('cash: operation, payment method and amount', (tester) async {
    final sent = await _pump(tester, (scope) => CashAdjustForm(scope: scope));
    expect(find.text('إضافة أو تعديل نقدية'), findsOneWidget);
    expect(find.text('اختيار العملية'), findsOneWidget);
    expect(find.text('طريقة الدفع'), findsOneWidget);
    expect(find.text('أدخل المبلغ'), findsOneWidget);
    await _choose(tester, const Key('cash-operation'), 'خصم');
    await _choose(tester, const Key('cash-method'), 'انستا');
    await tester.enterText(find.byKey(const Key('cash-amount')), '2500');
    await _reviewAndConfirm(tester);
    expect(find.text('خصم 2,500 جنيه: انستا'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('command-submit')));
    await tester.tap(find.byKey(const Key('command-submit')));
    await tester.pumpAndSettle();
    final payload = _payload(sent.single);
    expect(payload['kind'], 'inventory_correction');
    expect(payload['reason'], 'خصم نقدية');
    expect(payload['cash_deltas'], [
      {'method': 'instant_transfer', 'piastres': '-250000'},
    ]);
  });
}
