// Owner note A3 of 2026-12-07: «لما أطول شوية في صفحة الدفتر بتقفل لوحدها،
// يعني هو بيقولي في حاول مجدداً». The ledger reads itself again every minute;
// one failed background read must not take the open ledger off the screen.
// Found in M0: a network drop and a 401 «JWT expired» both did; a page left
// on «accessDenied» or «failed» was never read again (the lead of B6).
import 'dart:convert';

import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/http_opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_ledger_controller.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_flow_test.dart' as fixtures;
import 'daily_ledger_http_test.dart' as http_fixtures show confirmedBody;
import 'daily_ledger_widget_test.dart' as screen;
import 'ledger_opens_directly_test.dart' show controllerFor;

/// Throws [failCode] from the ledger read while it is set.
class _CodeGateway extends fixtures.ScriptGateway {
  _CodeGateway({super.ledgerView});
  String? failCode;

  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) {
    final code = failCode;
    if (code != null) {
      ledgerCalls++;
      throw LedgerReadException(code);
    }
    return super.ledger(callerUserId: callerUserId);
  }
}

class _FlakyScreenGateway extends screen.ScriptGateway {
  Object? failWith;

  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) {
    final error = failWith;
    if (error != null) {
      ledgerCalls++;
      throw error;
    }
    return super.ledger(callerUserId: callerUserId);
  }
}

http.Response _json(Object body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a failed background read keeps the open ledger on screen', () async {
    final gateway = fixtures.ScriptGateway(ledgerView: fixtures.sampleLedger());
    final controller = controllerFor(gateway, fixtures.MemoryStore());

    await controller.start();
    expect(controller.phase, LedgerPhase.confirmed);
    final shown = controller.ledger;

    gateway.ledgerThrows = true;
    await controller.refresh();

    expect(controller.ledger, same(shown));
    expect(controller.phase, LedgerPhase.confirmed);
    expect(controller.refreshNotice, isNotNull);
  });

  test('the next read after a failed one brings the ledger back', () async {
    final gateway = fixtures.ScriptGateway(ledgerView: fixtures.sampleLedger());
    final controller = controllerFor(gateway, fixtures.MemoryStore());

    await controller.start();
    gateway.ledgerThrows = true;
    await controller.refresh();
    gateway.ledgerThrows = false;
    await controller.refresh();

    expect(controller.phase, LedgerPhase.confirmed);
    expect(controller.refreshNotice, isNull);
  });

  test('a first read that fails still shows the failure', () async {
    final gateway = fixtures.ScriptGateway(ledgerView: fixtures.sampleLedger())
      ..ledgerThrows = true;
    final controller = controllerFor(gateway, fixtures.MemoryStore());

    await controller.start();

    expect(controller.phase, LedgerPhase.failed);
    expect(controller.ledger, isNull);
  });

  testWidgets('after a failed read the ledger reads itself again shortly', (
    tester,
  ) async {
    final gateway = fixtures.ScriptGateway(ledgerView: fixtures.sampleLedger());
    final controller = controllerFor(gateway, fixtures.MemoryStore());
    await controller.start();
    gateway.ledgerThrows = true;
    await controller.refresh();
    expect(controller.refreshNotice, isNotNull);

    gateway.ledgerThrows = false;
    final reads = gateway.ledgerCalls;
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(gateway.ledgerCalls, greaterThan(reads));
    expect(controller.refreshNotice, isNull);
    expect(controller.phase, LedgerPhase.confirmed);
  });

  test('a refusal of access still takes the ledger off the screen', () async {
    final gateway = _CodeGateway(ledgerView: fixtures.sampleLedger());
    final controller = controllerFor(gateway, fixtures.MemoryStore());
    await controller.start();

    gateway.failCode = 'forbidden';
    await controller.refresh();

    expect(controller.phase, LedgerPhase.accessDenied);
    expect(controller.ledger, isNull);
    expect(controller.refreshNotice, isNull);
  });

  test(
    'a ledger refused before the code reads again once it is active',
    () async {
      final gateway = _CodeGateway(ledgerView: fixtures.sampleLedger())
        ..failCode = 'shop_unavailable';
      final controller = controllerFor(
        gateway,
        fixtures.MemoryStore(),
        shopIsActive: false,
      );
      await controller.start();
      expect(controller.phase, LedgerPhase.accessDenied);

      gateway.failCode = null;
      controller.shopIsActive = true;
      await pumpEventQueue();

      expect(controller.phase, LedgerPhase.confirmed);
      expect(controller.ledger, isNotNull);
    },
  );

  group('through the HTTP gateway', () {
    DailyLedgerController controllerOver(HttpOpeningGateway gateway) {
      final controller = DailyLedgerController(
        gateway: gateway,
        store: fixtures.MemoryStore(),
        userId: fixtures.userId,
        shopId: fixtures.shopId,
        shopIsActive: true,
      );
      addTearDown(controller.dispose);
      return controller;
    }

    test('a 401 «JWT expired» keeps the ledger and the renewed token reads '
        'it again', () async {
      var token = 'first-token';
      final sent = <String?>[];
      var calls = 0;
      final client = MockClient((request) async {
        sent.add(request.headers['authorization']);
        calls++;
        if (calls == 2) {
          return _json({
            'code': 'PGRST301',
            'details': null,
            'hint': null,
            'message': 'JWT expired',
          }, 401);
        }
        return _json(http_fixtures.confirmedBody(), 200);
      });
      final controller = controllerOver(
        HttpOpeningGateway(
          client: client,
          supabaseUrl: 'https://example.test/',
          publishableKey: 'publishable-key',
          accessToken: () => token,
          currentUserId: () => fixtures.userId,
        ),
      );

      await controller.start();
      expect(controller.phase, LedgerPhase.confirmed);
      final shown = controller.ledger;

      await controller.refresh();
      expect(controller.phase, LedgerPhase.confirmed);
      expect(controller.ledger, same(shown));
      expect(controller.refreshNotice, isNotNull);

      token = 'renewed-token';
      await controller.refresh();
      expect(controller.refreshNotice, isNull);
      expect(sent.last, 'Bearer renewed-token');
    });

    test(
      'a token renewed while the read is in flight keeps the ledger',
      () async {
        var token = 'first-token';
        var calls = 0;
        final client = MockClient((request) async {
          calls++;
          // The session renews its token while the second read is answered.
          if (calls == 2) token = 'renewed-token';
          return _json(http_fixtures.confirmedBody(), 200);
        });
        final controller = controllerOver(
          HttpOpeningGateway(
            client: client,
            supabaseUrl: 'https://example.test/',
            publishableKey: 'publishable-key',
            accessToken: () => token,
            currentUserId: () => fixtures.userId,
          ),
        );
        await controller.start();
        final shown = controller.ledger;

        await controller.refresh();

        expect(controller.phase, LedgerPhase.confirmed);
        expect(controller.ledger, same(shown));
      },
    );
  });

  group('on the ledger page', () {
    testWidgets('a failed background read shows a notice over the ledger', (
      tester,
    ) async {
      final gateway = _FlakyScreenGateway()
        ..ledgerView = screen.confirmedLedger();
      await screen.pumpScreen(
        tester,
        account: screen.shop(ShopEntitlement.active),
        gateway: gateway,
        store: screen.MemoryStore(),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ledger-refresh-notice')), findsNothing);

      gateway.failWith = const LedgerReadException();
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ledger-refresh-notice')), findsOneWidget);
      expect(find.text('تعذر إتمام العملية. حاول مجددًا.'), findsNothing);
      expect(find.byKey(const Key('ledger-scroll')), findsOneWidget);

      gateway.failWith = null;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ledger-refresh-notice')), findsNothing);
    });

    for (final failure in const [
      LedgerReadException(),
      LedgerReadException('shop_unavailable'),
    ]) {
      testWidgets('a page left on «${failure.code ?? 'failed'}» reads again on '
          'the next sync', (tester) async {
        final gateway = _FlakyScreenGateway()
          ..ledgerView = screen.confirmedLedger()
          ..failWith = failure;
        await screen.pumpScreen(
          tester,
          account: screen.shop(ShopEntitlement.active),
          gateway: gateway,
          store: screen.MemoryStore(),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ledger-message')), findsOneWidget);

        gateway.failWith = null;
        await tester.pump(const Duration(minutes: 1));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ledger-message')), findsNothing);
      });
    }
  });
}
