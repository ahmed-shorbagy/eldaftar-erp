// Owner note A1 supplied on 2026-12-07 (ADR 0058 decision 17): «المفروض
// يظهرلي الأصناف اللي موجودة عندي»; 100 grams «في اتنين في الـ 50».
//
// Choosing «سبائك» (or «جنيهات») in «تحويل كسر إلى مخزون» opens the shop's
// own items with a count each, the weight is the count times the item's
// weight and is not typed, the review shows what the scrap keeps, and one
// request goes to `post_scrap_to_stock_v2` with the lines.
import 'dart:convert';

import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/data/http_opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/scrap_to_stock_screen.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';

const _day = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _bars = [
  LedgerScrapLine(
    karat: 24,
    labelAr: 'كسر عيار 24',
    milligrams: '120000',
    grams: '120.000',
  ),
];

class _Gateway
    implements ScrapToStockGateway, OpeningGateway, FinancialGateway {
  final payloads = <Map<String, Object?>>[];
  FinancialCommandResult answer = const FinancialCommitted(
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
    replayed: false,
  );

  @override
  Future<FinancialCommandResult> convertScrapToStock({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  }) async {
    payloads.add(payload);
    return answer;
  }

  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(state: 'open', dayId: _day, dayVersion: 7);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Batch2Catalog _catalog() => Batch2Catalog(
  denomPage: ReadPage.ready([
    tradeDenom(
      id: 'd50',
      label: 'سبيكة 50',
      nominalMilligrams: BigInt.from(50000),
    ),
    tradeDenom(
      id: 'd10',
      label: 'سبيكة 10',
      nominalMilligrams: BigInt.from(10000),
    ),
  ], null),
);

Future<void> _pump(
  WidgetTester tester,
  _Gateway gateway, {
  InventoryGateway? catalog,
  Size size = const Size(390, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ScrapToStockScreen(
          gateway: gateway,
          statusGateway: gateway,
          dayGateway: gateway,
          userId: 'owner-a',
          shopId: 'shop-a',
          scrap: _bars,
          catalog: catalog,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Picks [count] of the item at [index] (lightest first) in the open picker.
Future<void> _pick(WidgetTester tester, List<(int, String)> picks) async {
  for (final (index, _) in picks) {
    await tester.ensureVisible(find.byKey(Key('nominal-select-$index')));
    await tester.tap(find.byKey(Key('nominal-select-$index')));
    await tester.pumpAndSettle();
  }
  for (final (index, count) in picks) {
    await tester.ensureVisible(find.byKey(Key('nominal-count-$index')));
    await tester.enterText(find.byKey(Key('nominal-count-$index')), count);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('nominal-apply')));
  await tester.pumpAndSettle();
}

Future<void> _review(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('scrap-stock-review')));
  await tester.tap(find.byKey(const Key('scrap-stock-review')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('100 g into two of 50: his items, a count, no typed weight', (
    tester,
  ) async {
    final gateway = _Gateway();
    await _pump(tester, gateway, catalog: _catalog());
    await tester.tap(find.byKey(const Key('scrap-stock-item-سبائك')));
    await tester.pumpAndSettle();
    // His items, lightest first; never the ready list.
    expect(find.text('سبيكة 10'), findsOneWidget);
    expect(find.text('سبيكة 50'), findsOneWidget);
    await _pick(tester, [(1, '2')]);
    expect(find.byKey(const Key('scrap-stock-grams')), findsNothing);
    expect(find.byKey(const Key('scrap-stock-count')), findsNothing);
    expect(find.byKey(const Key('scrap-stock-line-0')), findsOneWidget);
    await _review(tester);
    expect(
      find.textContaining('ينقص الكسر: 100.00 جرام · عيار 24'),
      findsOneWidget,
    );
    expect(find.textContaining('يتبقى من الكسر: 20.00 جرام'), findsOneWidget);
    expect(find.textContaining('سبيكة 50 × 2'), findsWidgets);
    await tester.tap(find.byKey(const Key('scrap-stock-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scrap-stock-success')), findsOneWidget);
    expect(gateway.payloads.single, {
      'version': 2,
      'kind': 'scrap_to_stock',
      'category': 'bullion',
      'karat': 24,
      'lines': [
        {'item_id': 'd50', 'count': '2', 'milligrams': '100000'},
      ],
      'note': '',
      'expected_day_id': _day,
      'expected_day_version': '7',
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('50 and eight of 10 in one move; below the scrap is allowed', (
    tester,
  ) async {
    final gateway = _Gateway();
    await _pump(tester, gateway, catalog: _catalog());
    await tester.tap(find.byKey(const Key('scrap-stock-item-سبائك')));
    await tester.pumpAndSettle();
    await _pick(tester, [(1, '1'), (0, '8')]);
    await _review(tester);
    expect(find.textContaining('ينقص الكسر: 130.00 جرام'), findsOneWidget);
    expect(find.textContaining('يتبقى من الكسر: −10.00 جرام'), findsOneWidget);
    await tester.tap(find.byKey(const Key('scrap-stock-confirm')));
    await tester.pumpAndSettle();
    expect(gateway.payloads.single['lines'], [
      // Lightest first, as the picker lists them.
      {'item_id': 'd10', 'count': '8', 'milligrams': '80000'},
      {'item_id': 'd50', 'count': '1', 'milligrams': '50000'},
    ]);
  });

  testWidgets('an item that changed is said plainly, nothing is saved', (
    tester,
  ) async {
    final gateway = _Gateway()
      ..answer = const FinancialRejected('item_changed');
    await _pump(tester, gateway, catalog: _catalog());
    await tester.tap(find.byKey(const Key('scrap-stock-item-سبائك')));
    await tester.pumpAndSettle();
    await _pick(tester, [(1, '2')]);
    await _review(tester);
    await tester.tap(find.byKey(const Key('scrap-stock-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scrap-stock-success')), findsNothing);
    expect(find.textContaining('تغيرت أصناف'), findsOneWidget);
  });

  testWidgets('without his items, bars say so and open nothing', (
    tester,
  ) async {
    final gateway = _Gateway();
    await _pump(tester, gateway);
    await tester.tap(find.byKey(const Key('scrap-stock-item-سبائك')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nominal-apply')), findsNothing);
    expect(find.textContaining('تعذر قراءة أصناف'), findsOneWidget);
  });

  test('the request goes to v2, is stored valid, and retried there', () async {
    FlutterSecureStorage.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    final paths = <String>[];
    final gateway = HttpOpeningGateway(
      client: MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(
          jsonEncode({
            'ok': true,
            'operation_id': 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
            'replayed': false,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      supabaseUrl: 'https://example.test',
      publishableKey: 'test',
      accessToken: () => 'token',
      currentUserId: () => 'owner-a',
    );
    const key = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    final payload = <String, Object?>{
      'version': 2,
      'kind': 'scrap_to_stock',
      'category': 'bullion',
      'karat': 24,
      'lines': [
        {'item_id': 'd50', 'count': '2', 'milligrams': '100000'},
      ],
      'note': '',
      'expected_day_id': _day,
      'expected_day_version': '7',
    };
    await gateway.convertScrapToStock(
      callerUserId: 'owner-a',
      idempotencyKey: key,
      payload: payload,
    );
    final command = PendingFinancialCommand(
      key: key,
      kind: 'scrap_to_stock',
      body: {'p_idempotency_key': key, 'p_payload': payload},
    );
    await const PendingFinancialCommands().save('owner-a', 'shop-a', command);
    expect(
      (await const PendingFinancialCommands().read('owner-a', 'shop-a'))?.key,
      key,
    );
    await gateway.retryPending(callerUserId: 'owner-a', command: command);
    expect(paths, [
      '/rest/v1/rpc/post_scrap_to_stock_v2',
      '/rest/v1/rpc/post_scrap_to_stock_v2',
    ]);
  });
}
