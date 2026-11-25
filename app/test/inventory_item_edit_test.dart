// Owner feedback of 2026-11-24: «إضافة أو حذف صنف». A name with no stock shows
// in the table with zeros, a deleted name leaves the lists, and delete is
// refused while the item holds weight or pieces.
import 'dart:convert';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/data/http_opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/jewelry_items.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_contract.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_copy.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_quick_forms.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart'
    show Batch2Catalog, Batch2TradeGateway, chooseTradeItem, pumpTradeScreen;
import 'inventory_widget_test.dart'
    show
        MemoryLocker,
        QuietInventory,
        QuietOpening,
        day,
        operationId,
        shopId,
        userId;

/// A sale catalog of a shop that added «أقفال» and deleted «خواتم» and «دبل».
class _ShopItems extends Batch2Catalog implements ItemNamesGateway {
  @override
  Future<ReadPage<ItemNameState>> itemNames({
    required String callerUserId,
  }) async => const ReadPage.ready([
    ItemNameState(name: 'أقفال', active: true),
    ItemNameState(name: 'خواتم', active: false),
    ItemNameState(name: 'دبل', active: false),
  ], null);
}

InventoryGridCell _cell(int milligrams, int count) => InventoryGridCell(
  count: BigInt.from(count),
  countKnown: true,
  milligrams: BigInt.from(milligrams),
);

Future<List<PendingFinancialCommand>> _pump(
  WidgetTester tester,
  Widget Function(InventoryFormScope scope) form, {
  Brightness brightness = Brightness.light,
  FinancialCommandResult result = const FinancialCommitted(
    operationId,
    replayed: false,
  ),
}) async {
  tester.view.physicalSize = const Size(390, 1400);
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
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _review(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('command-review')));
  await tester.tap(find.byKey(const Key('command-review')));
  await tester.pumpAndSettle();
}

Future<void> _confirm(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('command-submit')));
  await tester.tap(find.byKey(const Key('command-submit')));
  await tester.pumpAndSettle();
}

Map<String, Object?> _payload(PendingFinancialCommand command) =>
    Map<String, Object?>.from(command.body['p_payload'] as Map);

void main() {
  group('the item list', () {
    test('built-ins he did not delete, then his names, then stocked ones', () {
      final items = shopJewelryItems(
        {'أقفال': true, 'دبل': false, 'طقم': false},
        alsoKnown: ['خاتم', 'نص طقم', 'طقم', 'رصيد افتتاحي مجمّع', 'كسر'],
      );
      expect(items.first, 'محابس');
      expect(items, isNot(contains('دبل')));
      expect(items, isNot(contains('طقم')));
      expect(items, isNot(contains('رصيد افتتاحي مجمّع')));
      expect(items, isNot(contains('كسر')));
      expect(items.where((name) => name == 'خواتم'), hasLength(1));
      expect(items.sublist(items.length - 2), ['أقفال', 'نص طقم']);
    });

    test('the weight form offers an added name and drops a deleted one', () {
      final types = weightAdjustTypes(
        const [],
        states: {'أقفال': true, 'خواتم': false},
      );
      expect(types.take(3), ['جنيهات', 'سبائك', 'كسر']);
      expect(types, contains('أقفال'));
      expect(types, isNot(contains('خواتم')));
    });

    test('an added name shows with zeros; a deleted one leaves the table', () {
      final rows = orderInventoryGridRows(
        [
          InventoryGridRow(itemName: 'خواتم', cells: {21: _cell(5000, 2)}),
        ],
        states: {'أقفال': true, 'دبل': false},
      );
      final names = [for (final row in rows) row.itemName];
      expect(names, contains('أقفال'));
      expect(names, isNot(contains('دبل')));
      expect(rows.firstWhere((row) => row.itemName == 'أقفال').cells, isEmpty);
      expect(names.indexOf('أقفال'), greaterThan(names.indexOf('خواتم')));
    });

    test('a deleted name that holds weight stays on the table', () {
      final rows = orderInventoryGridRows(
        [
          InventoryGridRow(itemName: 'دبل', cells: {18: _cell(-2000, 0)}),
          InventoryGridRow(itemName: 'طقم', cells: {21: _cell(0, -1)}),
        ],
        states: {'دبل': false, 'طقم': false},
      );
      final names = [for (final row in rows) row.itemName];
      expect(names, containsAll(['دبل', 'طقم']));
    });

    test('with no decisions the table is the old one', () {
      final grid = InventoryItemGrid(
        rows: orderInventoryGridRows(const []),
        scrapByKarat: const {},
        totals: const {},
      );
      expect(identical(applyItemNameStates(grid, const {}), grid), isTrue);
      expect(grid.rows, hasLength(jewelryBuiltIns.length));
      final changed = applyItemNameStates(grid, {'محابس': false});
      expect(changed.rows, hasLength(jewelryBuiltIns.length - 1));
    });
  });

  group('the command', () {
    test('a name is saved as an item with no weight', () {
      final result = reviewItemChange(
        day: day,
        add: true,
        itemKind: 'jewelry',
        name: ' نص طقم ',
        nominalMilligrams: BigInt.from(5000),
      );
      final command = (result as InventoryAccepted<ReviewedCommand>).value;
      expect(command.kind, 'inventory_item');
      expect(command.effects, isEmpty);
      expect(command.payload['action'], 'add');
      expect(command.payload['item_kind'], 'jewelry');
      expect(command.payload['name'], 'نص طقم');
      expect(command.payload['nominal_milligrams'], isNull);
      expect(command.payload.containsKey('nominal_milligrams'), isTrue);
      final envelope = command.envelope('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
      expect(
        matchesInventoryEnvelope(
          'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
          command.kind,
          envelope,
        ),
        isTrue,
      );
      expect(inventoryRpcs[command.kind], 'save_inventory_item_v1');
      expect(catalogCommandKinds, contains(command.kind));
    });

    test('a bullion or coin item needs its weight; a delete carries none', () {
      expect(
        reviewItemChange(
          day: day,
          add: true,
          itemKind: 'bullion',
          name: '100.00 جرام',
        ),
        isA<InventoryRejected<ReviewedCommand>>(),
      );
      // Owner answer of 2026-11-25: «لو سبايك أو جنيهات … الوزن بتاعها
      // إجباري».
      expect(
        reviewItemChange(
          day: day,
          add: true,
          itemKind: 'coin',
          name: 'ربع جنيه',
        ),
        isA<InventoryRejected<ReviewedCommand>>(),
      );
      final removed =
          (reviewItemChange(
                    day: day,
                    add: false,
                    itemKind: 'bullion',
                    name: '100.00 جرام',
                    nominalMilligrams: BigInt.from(100000),
                  )
                  as InventoryAccepted<ReviewedCommand>)
              .value;
      expect(removed.payload['action'], 'delete');
      expect(removed.payload['nominal_milligrams'], isNull);
    });

    test('the refusals read in Arabic', () {
      expect(inventoryFailureCopy('item_exists'), 'الصنف موجود بالفعل.');
      expect(
        inventoryFailureCopy('item_has_stock'),
        'الصنف فيه وزنة أو عدد. اجعل رصيده صفرًا أولًا ثم احذفه.',
      );
    });
  });

  group('the read', () {
    HttpOpeningGateway gateway(http.Client client) => HttpOpeningGateway(
      client: client,
      supabaseUrl: 'https://example.test/',
      publishableKey: 'publishable-key',
      accessToken: () => 'access-token',
      currentUserId: () => 'owner-a',
    );

    test('reads the added and deleted names', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode([
            {'name': 'أقفال', 'active': true},
            {'name': 'دبل', 'active': false},
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final states = await readItemNameStates(gateway(client), 'owner-a');
      expect(states, {'أقفال': true, 'دبل': false});
      expect(seen.method, 'GET');
      expect(seen.url.path, '/rest/v1/inventory_item_names');
      expect(seen.url.queryParameters['select'], 'name,active');
    });

    test('a server without the list keeps the old names', () async {
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({'code': 'PGRST205', 'message': 'missing'}),
          404,
        ),
      );
      final page = await gateway(client).itemNames(callerUserId: 'owner-a');
      expect(page.available, isFalse);
      expect(await readItemNameStates(gateway(client), 'owner-a'), isEmpty);
      expect(await readItemNameStates(QuietInventory(null), userId), isEmpty);
    });

    test('the save goes to its own command', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({'ok': true, 'id': operationId, 'replayed': false}),
          200,
        );
      });
      final command =
          (reviewItemChange(
                    day: day,
                    add: true,
                    itemKind: 'coin',
                    name: 'جنيه',
                    nominalMilligrams: BigInt.from(8000),
                  )
                  as InventoryAccepted<ReviewedCommand>)
              .value;
      const key = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
      final result = await gateway(client).postStored(
        callerUserId: 'owner-a',
        command: PendingFinancialCommand(
          key: key,
          kind: command.kind,
          body: command.envelope(key),
        ),
      );
      expect(result, isA<FinancialCommitted>());
      expect(seen.url.path, '/rest/v1/rpc/save_inventory_item_v1');
      final payload =
          (jsonDecode(seen.body) as Map<String, dynamic>)['p_payload'] as Map;
      expect(payload['item_kind'], 'coin');
      expect(payload['name'], 'جنيه');
      expect(payload['nominal_milligrams'], '8000');
    });
  });

  group('the form', () {
    for (final brightness in Brightness.values) {
      testWidgets('adds an item by its name (${brightness.name})', (
        tester,
      ) async {
        final sent = await _pump(
          tester,
          (scope) => ItemEditForm(scope: scope),
          brightness: brightness,
        );
        expect(find.text('إضافة أو حذف صنف'), findsOneWidget);
        expect(find.byKey(const Key('item-name')), findsNothing);
        await _choose(tester, const Key('item-operation'), 'إضافة');
        expect(find.text('اسم الصنف'), findsOneWidget);
        expect(find.byKey(const Key('item-grams')), findsNothing);
        await tester.enterText(find.byKey(const Key('item-name')), 'أقفال');
        await _review(tester);
        expect(find.text('إضافة صنف: أقفال'), findsOneWidget);
        expect(sent, isEmpty);
        await _confirm(tester);
        expect(sent, hasLength(1));
        expect(sent.single.kind, 'inventory_item');
        final payload = _payload(sent.single);
        expect(payload['action'], 'add');
        expect(payload['item_kind'], 'jewelry');
        expect(payload['name'], 'أقفال');
        expect(payload['nominal_milligrams'], isNull);
        expect(find.textContaining('تم حفظ العملية بنجاح'), findsOneWidget);
        // Once saved, nothing on the page still says «لم تُحفظ بعد».
        expect(find.byKey(const Key('quick-review')), findsNothing);
        expect(find.textContaining('لم تُحفظ بعد'), findsNothing);
        expect(tester.takeException(), isNull);
        // A saved page is finished (emulator check of 2026-11-25): «حذف»
        // cannot be chosen under the success message of the addition.
        await tester.tap(
          find.byKey(const Key('item-operation')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.text('حذف'), findsNothing);
        // Owner answer of 2026-11-25: a new item is entered «بالعدد بتاعه
        // والعيارات بتاعته». The saved name leads to its weight and count.
        await tester.ensureVisible(find.byKey(const Key('item-add-weight')));
        expect(find.text('إضافة وزنة وعدد «أقفال»'), findsOneWidget);
        await tester.tap(find.byKey(const Key('item-add-weight')));
        await tester.pumpAndSettle();
        expect(find.text('إضافة أو تعديل وزنة'), findsOneWidget);
        expect(find.text('إضافة أو حذف صنف'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('weight-operation')),
            matching: find.text('إضافة'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('weight-type')),
            matching: find.text('أقفال'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('weight-row-18')), findsOneWidget);
        expect(find.byKey(const Key('weight-row-21')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('weight-grams-21')),
          '12.5',
        );
        await tester.enterText(find.byKey(const Key('weight-count-21')), '3');
        await _review(tester);
        expect(
          find.text('إضافة 12.50 جرام و3 قطعة: أقفال عيار 21'),
          findsOneWidget,
        );
        await _confirm(tester);
        expect(sent, hasLength(2));
        expect(sent.last.kind, 'inventory_addition');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a name already on the table is not added twice', (
      tester,
    ) async {
      final sent = await _pump(
        tester,
        (scope) => ItemEditForm(scope: scope, itemStates: const {'طقم': true}),
      );
      await _choose(tester, const Key('item-operation'), 'إضافة');
      for (final name in ['خاتم', 'طقم']) {
        await tester.enterText(find.byKey(const Key('item-name')), name);
        await _review(tester);
        expect(find.text('الصنف موجود بالفعل.'), findsOneWidget);
        expect(find.byKey(const Key('quick-review')), findsNothing);
      }
      await tester.enterText(find.byKey(const Key('item-name')), 'كسر');
      await _review(tester);
      expect(find.text('البيانات المدخلة غير صالحة.'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('a bullion item is defined by its weight', (tester) async {
      final sent = await _pump(tester, (scope) => ItemEditForm(scope: scope));
      await _choose(tester, const Key('item-operation'), 'إضافة');
      await _choose(tester, const Key('item-type'), 'سبائك');
      expect(find.byKey(const Key('item-name')), findsNothing);
      await _review(tester);
      expect(find.text('اكتب الوزن قبل المراجعة.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('item-grams')), '100');
      await _review(tester);
      expect(find.text('إضافة صنف سبائك: 100.00 جرام'), findsOneWidget);
      await _confirm(tester);
      final payload = _payload(sent.single);
      expect(payload['item_kind'], 'bullion');
      expect(payload['name'], '100.00 جرام');
      expect(payload['nominal_milligrams'], '100000');
    });

    testWidgets('a coin item has a name and needs its weight', (tester) async {
      final sent = await _pump(tester, (scope) => ItemEditForm(scope: scope));
      await _choose(tester, const Key('item-operation'), 'إضافة');
      await _choose(tester, const Key('item-type'), 'جنيهات');
      expect(find.text('الوزن'), findsOneWidget);
      expect(find.textContaining('اختياري'), findsNothing);
      await tester.enterText(find.byKey(const Key('item-name')), 'ربع جنيه');
      // Without the weight nothing is reviewed or sent, and the message
      // says what is missing (emulator check of 2026-11-25).
      await _review(tester);
      expect(find.byKey(const Key('quick-review')), findsNothing);
      expect(find.text('اكتب الوزن قبل المراجعة.'), findsOneWidget);
      expect(find.text('البيانات المدخلة غير صالحة.'), findsNothing);
      expect(sent, isEmpty);
      // The same for a weight with no name.
      await tester.enterText(find.byKey(const Key('item-name')), '');
      await tester.enterText(find.byKey(const Key('item-grams')), '2');
      await _review(tester);
      expect(find.text('اكتب اسم الصنف قبل المراجعة.'), findsOneWidget);
      expect(sent, isEmpty);
      await tester.enterText(find.byKey(const Key('item-name')), 'ربع جنيه');
      await tester.enterText(find.byKey(const Key('item-grams')), '');
      await tester.enterText(find.byKey(const Key('item-grams')), '2');
      await _review(tester);
      expect(
        find.text('إضافة صنف جنيهات: ربع جنيه (2.00 جرام)'),
        findsOneWidget,
      );
      await _confirm(tester);
      final payload = _payload(sent.single);
      expect(payload['item_kind'], 'coin');
      expect(payload['name'], 'ربع جنيه');
      expect(payload['nominal_milligrams'], '2000');
    });

    testWidgets('«حذف» lists the existing items and saves the chosen one', (
      tester,
    ) async {
      final sent = await _pump(
        tester,
        (scope) => ItemEditForm(
          scope: scope,
          itemStates: const {'أقفال': true, 'دبل': false},
          itemNames: const ['خواتم'],
          stockedNames: const {'خواتم'},
        ),
      );
      await _choose(tester, const Key('item-operation'), 'حذف');
      expect(find.byKey(const Key('item-name')), findsNothing);
      await tester.tap(find.byKey(const Key('item-existing-jewelry')));
      await tester.pumpAndSettle();
      expect(find.text('محابس'), findsWidgets);
      expect(find.text('أقفال'), findsWidgets);
      expect(find.text('دبل'), findsNothing);
      await tester.tap(find.text('خواتم').last);
      await tester.pumpAndSettle();
      await _review(tester);
      expect(
        find.text('الصنف فيه وزنة أو عدد. اجعل رصيده صفرًا أولًا ثم احذفه.'),
        findsOneWidget,
      );
      expect(sent, isEmpty);
      await _choose(tester, const Key('item-existing-jewelry'), 'أقفال');
      await _review(tester);
      expect(find.text('حذف صنف: أقفال'), findsOneWidget);
      await _confirm(tester);
      final payload = _payload(sent.single);
      expect(payload['action'], 'delete');
      expect(payload['item_kind'], 'jewelry');
      expect(payload['name'], 'أقفال');
    });

    testWidgets('a bullion item is deleted from the shop\'s own list', (
      tester,
    ) async {
      final sent = await _pump(
        tester,
        (scope) => ItemEditForm(
          scope: scope,
          denominations: [
            CatalogDenomination(
              id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
              label: '100.00 جرام',
              nominalMilligrams: BigInt.from(100000),
              active: true,
              createdAt: '2026-11-24T10:00:00Z',
            ),
            CatalogDenomination(
              id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccd',
              label: '50.00 جرام',
              nominalMilligrams: BigInt.from(50000),
              active: false,
              createdAt: '2026-11-24T10:00:00Z',
            ),
          ],
        ),
      );
      await _choose(tester, const Key('item-operation'), 'حذف');
      await _choose(tester, const Key('item-type'), 'جنيهات');
      expect(find.text('لا توجد أصناف للحذف.'), findsOneWidget);
      await _choose(tester, const Key('item-type'), 'سبائك');
      await tester.tap(find.byKey(const Key('item-existing-bullion')));
      await tester.pumpAndSettle();
      expect(find.text('50.00 جرام'), findsNothing);
      await tester.tap(find.text('100.00 جرام').last);
      await tester.pumpAndSettle();
      await _review(tester);
      expect(find.text('حذف صنف سبائك: 100.00 جرام'), findsOneWidget);
      await _confirm(tester);
      final payload = _payload(sent.single);
      expect(payload['action'], 'delete');
      expect(payload['item_kind'], 'bullion');
      expect(payload['name'], '100.00 جرام');
    });

    testWidgets('the server\'s refusal of a delete is shown', (tester) async {
      await _pump(
        tester,
        (scope) => ItemEditForm(scope: scope),
        result: const FinancialRejected('item_has_stock'),
      );
      await _choose(tester, const Key('item-operation'), 'حذف');
      await _choose(tester, const Key('item-existing-jewelry'), 'خواتم');
      await _review(tester);
      await _confirm(tester);
      expect(
        find.text('الصنف فيه وزنة أو عدد. اجعل رصيده صفرًا أولًا ثم احذفه.'),
        findsOneWidget,
      );
      expect(find.textContaining('تم حفظ العملية بنجاح'), findsNothing);
    });
  });

  testWidgets('the sale picker follows the added and deleted items', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
      catalog: _ShopItems(),
    );
    // A deleted item loses its main tile; the others stay.
    expect(find.byKey(const Key('trade-select-خواتم')), findsNothing);
    expect(find.byKey(const Key('trade-select-حلقان')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-جنيهات')), findsOneWidget);
    await chooseTradeItem(tester, 'أخرى');
    expect(find.byKey(const Key('trade-select-أقفال')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-محابس')), findsOneWidget);
    expect(find.byKey(const Key('trade-select-دبل')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
