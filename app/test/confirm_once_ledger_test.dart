// Owner notes B3 and B4 of 2026-12-07 (plan M2) for the ledger screens that
// are not the trade form: a second press while the reply is out sends
// nothing; the command is stored under the key that was sent before the
// reply comes, so a phone killed meanwhile resumes it with the same key; and
// the stored command is gone once the server confirms.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/opening_issue.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/quantities.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/cash_transfer_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_ledger_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/linked_return_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/purchase_cash_settlement_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/scrap_to_stock_screen.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_widget_test.dart' as screen;

const _user = 'owner-a';
const _shop = 'shop-a';

/// A closed day whose «فتح يوم جديد» reply is held until [gate] completes.
class _HeldOpenDay extends screen.ItemCacheGateway {
  _HeldOpenDay() : super(screen.confirmedLedger());
  final gate = Completer<FinancialCommandResult>();
  final keys = <String>[];

  @override
  Future<FinancialCommandResult> openDay({
    required String callerUserId,
    required String idempotencyKey,
  }) {
    keys.add(idempotencyKey);
    return gate.future;
  }
}

/// Holds every command's reply until [gate] completes and records each key.
class _HeldGateway
    implements
        CashTransferGateway,
        ScrapToStockGateway,
        PurchaseSettlementGateway,
        LinkedReturnGateway,
        OpeningGateway {
  final gate = Completer<FinancialCommandResult>();
  final keys = <String>[];

  Future<FinancialCommandResult> _hold(String key) {
    keys.add(key);
    return gate.future;
  }

  @override
  Future<FinancialCommandResult> transferCash({
    required String callerUserId,
    required String idempotencyKey,
    required String fromMethod,
    required String toMethod,
    required String amountPiastres,
    required String note,
  }) => _hold(idempotencyKey);

  @override
  Future<FinancialCommandResult> convertScrapToStock({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  }) => _hold(idempotencyKey);

  @override
  Future<FinancialCommandResult> settlePurchaseCash({
    required String callerUserId,
    required String idempotencyKey,
    required String purchaseOperationId,
    required List<Map<String, Object?>> tenders,
  }) => _hold(idempotencyKey);

  @override
  Future<FinancialCommandResult> returnOperation({
    required String callerUserId,
    required String idempotencyKey,
    required String originalOperationId,
    required String note,
  }) => _hold(idempotencyKey);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host(Widget screen) => MaterialApp(
  locale: const Locale('ar'),
  theme: AppTheme.light(),
  home: Directionality(textDirection: TextDirection.rtl, child: screen),
);

Future<String?> _storedKey(WidgetTester tester) async {
  final stored = await tester.runAsync(
    () => const PendingFinancialCommands().read(_user, _shop),
  );
  return stored?.key;
}

/// Presses [confirm] twice with the reply held, then lets the server answer.
Future<void> _pressTwiceThenConfirm(
  WidgetTester tester,
  _HeldGateway gateway,
  Key confirm,
) async {
  await tester.ensureVisible(find.byKey(confirm));
  await tester.tap(find.byKey(confirm));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  if (find.byKey(confirm).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(confirm), warnIfMissed: false);
    await tester.pump();
  }
  expect(gateway.keys, hasLength(1), reason: 'the second press sent');
  expect(await _storedKey(tester), gateway.keys.single);

  gateway.gate.complete(
    const FinancialCommitted(
      'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
      replayed: false,
    ),
  );
  await tester.pumpAndSettle();
  expect(gateway.keys, hasLength(1));
  expect(await _storedKey(tester), isNull);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('cash transfer: one press, one operation', (tester) async {
    final gateway = _HeldGateway();
    await tester.pumpWidget(
      _host(
        CashTransferScreen(
          gateway: gateway,
          statusGateway: gateway,
          userId: _user,
          shopId: _shop,
          cash: const [
            LedgerCashLine(
              method: 'cash',
              labelAr: 'نقدي',
              piastres: '10000',
              pounds: '100.00',
            ),
            LedgerCashLine(
              method: 'instant_transfer',
              labelAr: 'انستا',
              piastres: '2000',
              pounds: '20.00',
            ),
          ],
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('transfer-amount')), '25');
    await tester.tap(find.byKey(const Key('transfer-review')));
    await tester.pumpAndSettle();
    await _pressTwiceThenConfirm(
      tester,
      gateway,
      const Key('transfer-confirm'),
    );
  });

  testWidgets('scrap to stock: one press, one operation', (tester) async {
    final gateway = _HeldGateway();
    await tester.pumpWidget(
      _host(
        ScrapToStockScreen(
          gateway: gateway,
          statusGateway: gateway,
          userId: _user,
          shopId: _shop,
          scrap: const [
            LedgerScrapLine(
              karat: 21,
              labelAr: 'كسر عيار 21',
              milligrams: '500',
              grams: '0.500',
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('scrap-stock-item-خواتم')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('scrap-stock-grams')), '0.38');
    await tester.enterText(find.byKey(const Key('scrap-stock-count')), '2');
    await tester.ensureVisible(find.byKey(const Key('scrap-stock-review')));
    tester
        .widget<FilledButton>(find.byKey(const Key('scrap-stock-review')))
        .onPressed!();
    await tester.pumpAndSettle();
    await _pressTwiceThenConfirm(
      tester,
      gateway,
      const Key('scrap-stock-confirm'),
    );
  });

  testWidgets('purchase payment: one press, one operation', (tester) async {
    final gateway = _HeldGateway();
    final remaining = Piastres.parsePounds('40000') as Accepted<Piastres>;
    await tester.pumpWidget(
      _host(
        PurchaseCashSettlementScreen(
          gateway: gateway,
          statusGateway: gateway,
          userId: _user,
          shopId: _shop,
          purchaseOperationId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
          remaining: remaining.value,
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('settlement-amount')), '20000');
    await tester.tap(find.byKey(const Key('settlement-review')));
    await tester.pumpAndSettle();
    await _pressTwiceThenConfirm(
      tester,
      gateway,
      const Key('settlement-confirm'),
    );
  });

  testWidgets('linked return: one press, one operation', (tester) async {
    final gateway = _HeldGateway();
    await tester.pumpWidget(
      _host(
        LinkedReturnScreen(
          gateway: gateway,
          statusGateway: gateway,
          userId: _user,
          shopId: _shop,
          operation: const {
            'operation_id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            'shop_id': _shop,
            'shop_sequence': '15',
            'kind': 'purchase',
            'purchase_payable_remaining_piastres': '200000',
            'payload': <String, Object?>{
              'total_piastres': '500000',
              'items': <Object?>[
                <String, Object?>{
                  'category': 'worked_jewelry',
                  'karat': 21,
                  'milligrams': '2500',
                  'count': '1',
                  'item_name': 'سوار',
                },
              ],
            },
          },
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('return-note')), 'إلغاء متفق');
    tester
        .widget<FilledButton>(find.byKey(const Key('return-review')))
        .onPressed!();
    await tester.pumpAndSettle();
    await _pressTwiceThenConfirm(tester, gateway, const Key('return-confirm'));
  });

  testWidgets('open day: one press, one day', (tester) async {
    final gateway = _HeldOpenDay();
    final account = screen.shop(ShopEntitlement.active);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(),
        home: DailyLedgerScreen(
          shop: account,
          gateway: gateway,
          store: screen.MemoryStore(),
          userId: screen.user,
        ),
      ),
    );
    await tester.pumpAndSettle();
    const open = Key('ledger-day-closed-open');
    expect(find.byKey(open), findsOneWidget);
    await tester.tap(find.byKey(open));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فتح اليوم').last);
    await tester.pump();
    // Let the question close; the reply is still held.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('فتح يوم عمل جديد؟'), findsNothing);
    // A second press while the reply is out asks nothing and sends nothing.
    if (find.byKey(open).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(open), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('فتح يوم عمل جديد؟'), findsNothing);
    expect(gateway.keys, hasLength(1), reason: 'the second press sent');
    final stored = await tester.runAsync(
      () => const PendingFinancialCommands().read(screen.user, account.id),
    );
    expect(stored?.key, gateway.keys.single);

    gateway.gate.complete(
      const FinancialCommitted(
        'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
        replayed: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.keys, hasLength(1));
    final after = await tester.runAsync(
      () => const PendingFinancialCommands().read(screen.user, account.id),
    );
    expect(after, isNull);
  });
}
