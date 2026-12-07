// Owner notes B3 and B4 of 2026-12-07 (plan M2) for the partial return, the
// exchange, the correction and the close: a second press while the reply is
// out sends nothing; the command is stored under the key that was sent before
// the reply comes; and the stored command is gone once the server confirms.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'ledger_compensation_workflow_test.dart' as comp;

const _committed = FinancialCommitted(
  'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
  replayed: false,
);

/// The review gateway, with every reply held until [gate] completes.
class _HeldCompensation extends comp.CompensationReviewGateway {
  final gate = Completer<FinancialCommandResult>();

  @override
  Future<FinancialCommandResult> record(
    String key,
    Map<String, Object?> payload,
  ) async {
    // The parent checks that the command is stored under [key] already.
    await super.record(key, payload);
    return gate.future;
  }
}

class _HeldClose extends FakeFinancialGateway {
  final gate = Completer<FinancialCommandResult>();

  @override
  Future<FinancialCommandResult> closeDay({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
  }) {
    keys.add(idempotencyKey);
    closeCounts.add(counted);
    return gate.future;
  }
}

Future<String?> _storedKey(WidgetTester tester, String user, String shop) =>
    tester
        .runAsync(() => const PendingFinancialCommands().read(user, shop))
        .then((stored) => stored?.key);

/// Presses [confirm] twice with the reply held; checks one key went out and
/// is stored; then lets the server confirm and checks the store is empty.
Future<void> _pressTwice(
  WidgetTester tester, {
  required Key confirm,
  required List<String> keys,
  required Completer<FinancialCommandResult> gate,
  required String user,
  required String shop,
}) async {
  await tester.ensureVisible(find.byKey(confirm));
  await tester.pump();
  await tester.tap(find.byKey(confirm));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  if (find.byKey(confirm).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(confirm), warnIfMissed: false);
    await tester.pump();
  }
  expect(keys, hasLength(1), reason: 'the second press sent');
  expect(await _storedKey(tester, user, shop), keys.single);

  gate.complete(_committed);
  await tester.pumpAndSettle();
  expect(keys, hasLength(1));
  expect(await _storedKey(tester, user, shop), isNull);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('partial return: one press, one operation', (tester) async {
    final gateway = _HeldCompensation();
    await tester.pumpWidget(comp.reviewHost(comp.partial(gateway)));
    await tester.pumpAndSettle();
    await comp.preparePartial(tester);
    await _pressTwice(
      tester,
      confirm: const Key('partial-confirm'),
      keys: gateway.keys,
      gate: gateway.gate,
      user: comp.ownerId,
      shop: comp.shopId,
    );
  });

  testWidgets('exchange: one press, one operation', (tester) async {
    final gateway = _HeldCompensation();
    await tester.pumpWidget(comp.reviewHost(comp.partial(gateway)));
    await tester.pumpAndSettle();
    await comp.prepareExchange(tester);
    await _pressTwice(
      tester,
      confirm: const Key('trade-confirm'),
      keys: gateway.keys,
      gate: gateway.gate,
      user: comp.ownerId,
      shop: comp.shopId,
    );
  });

  testWidgets('correction: one press, one operation', (tester) async {
    final gateway = _HeldCompensation();
    await tester.pumpWidget(comp.reviewHost(comp.correction(gateway)));
    await tester.pumpAndSettle();
    await comp.enter(tester, 'correction-reason', 'فرق العد');
    await comp.tap(tester, 'correction-review');
    expect(find.byKey(const Key('correction-confirm')), findsOneWidget);
    await _pressTwice(
      tester,
      confirm: const Key('correction-confirm'),
      keys: gateway.keys,
      gate: gateway.gate,
      user: comp.ownerId,
      shop: comp.shopId,
    );
  });

  testWidgets('close: one press, one close', (tester) async {
    final gateway = _HeldClose();
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
              businessDate: '2026-11-27',
              dayVersion: 7,
              counts: {
                'cash': {
                  'cash': '10000',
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
    await tester.enterText(find.byKey(const Key('close-cash-cash')), '100');
    for (final method in const ['instant_transfer', 'wallet', 'card']) {
      await tester.enterText(find.byKey(Key('close-cash-$method')), '0');
    }
    await tester.ensureVisible(find.byKey(const Key('close-review')));
    await tester.tap(find.byKey(const Key('close-review')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('close-confirm')), findsOneWidget);
    await _pressTwice(
      tester,
      confirm: const Key('close-confirm'),
      keys: gateway.keys,
      gate: gateway.gate,
      user: 'owner-close',
      shop: 'shop-close',
    );
  });
}
