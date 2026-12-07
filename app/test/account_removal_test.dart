// «مسح الحساب» and «تصفير الحساب» (ADR 0059; owner notes A2.1–A2.3 supplied
// on 2026-12-07): the server's answer read strictly, its refusals, the owner's
// request page, and the entries only the owner sees.
import 'dart:async';

import 'package:eldafttar/src/features/account_removal/data/supabase_account_removal_gateway.dart';
import 'package:eldafttar/src/features/account_removal/domain/account_removal.dart';
import 'package:eldafttar/src/features/account_removal/presentation/account_removal_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/shell/shop_workspace.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'daily_ledger_capture_test.dart' show confirmedLedger;
import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'financial_trade_screen_test.dart' show FakeFinancialGateway;

const _requestId = 'c1000000-0000-4000-8000-000000000001';

Map<String, Object?> _json({
  String kind = 'delete',
  String status = 'pending',
  String? reason,
  String? decidedAt,
  String? finishedAt,
}) => {
  'id': _requestId,
  'kind': kind,
  'origin': 'owner',
  'status': status,
  'requested_at': '2026-12-07T08:30:00Z',
  'decided_at': decidedAt,
  'reject_reason': reason,
  'finished_at': finishedAt,
};

AccountRemovalRequest _request({
  AccountRemovalKind kind = AccountRemovalKind.delete,
  AccountRemovalStatus status = AccountRemovalStatus.pending,
  String? reason,
  DateTime? finishedAt,
}) => AccountRemovalRequest(
  id: _requestId,
  kind: kind,
  status: status,
  requestedAt: DateTime.utc(2026, 12, 7, 8, 30),
  rejectReason: reason,
  finishedAt: finishedAt,
);

class FakeRemoval implements AccountRemovalGateway {
  FakeRemoval({this.current});

  AccountRemovalRequest? current;
  final sent = <(AccountRemovalKind, String)>[];
  final cancelled = <String>[];
  final sendFailures = <AccountRemovalFailure>[];
  AccountRemovalFailure? cancelFailure;
  AccountRemovalFailure? loadFailure;
  Completer<void>? hold;

  @override
  Future<AccountRemovalRequest?> latest() async {
    final failure = loadFailure;
    if (failure != null) throw AccountRemovalException(failure);
    return current;
  }

  @override
  Future<AccountRemovalRequest> request({
    required AccountRemovalKind kind,
    required String requestKey,
  }) async {
    sent.add((kind, requestKey));
    final gate = hold;
    if (gate != null) await gate.future;
    if (sendFailures.isNotEmpty) {
      throw AccountRemovalException(sendFailures.removeAt(0));
    }
    return current = _request(kind: kind);
  }

  @override
  Future<AccountRemovalRequest> cancel(String requestId) async {
    cancelled.add(requestId);
    final failure = cancelFailure;
    if (failure != null) throw AccountRemovalException(failure);
    return current = _request(
      kind: current!.kind,
      status: AccountRemovalStatus.cancelled,
    );
  }
}

Future<void> _pumpScreen(
  WidgetTester tester,
  AccountRemovalGateway gateway, {
  AccountRemovalKind kind = AccountRemovalKind.delete,
  Size size = const Size(390, 1200),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  var counter = 0;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: theme ?? AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: AccountRemovalScreen(
            kind: kind,
            gateway: gateway,
            timeZone: 'Africa/Cairo',
            newKey: () => 'key-${++counter}',
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _tickAndSend(WidgetTester tester) async {
  // The list builds lazily; at 320 px the confirmation is below the fold.
  await tester.scrollUntilVisible(
    find.byKey(const Key('account-removal-send')),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.byKey(const Key('account-removal-understood')));
  await _settle(tester);
  await tester.ensureVisible(find.byKey(const Key('account-removal-send')));
  await tester.tap(find.byKey(const Key('account-removal-send')));
  await _settle(tester);
}

// The pending card spins, so the page never settles.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

FilledButton _sendButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('account-removal-send')));

void main() {
  group('the server answer', () {
    test('reads a pending request', () {
      final parsed = AccountRemovalRequest.fromJson(_json())!;
      expect(parsed.id, _requestId);
      expect(parsed.kind, AccountRemovalKind.delete);
      expect(parsed.status, AccountRemovalStatus.pending);
      expect(parsed.requestedAt, DateTime.utc(2026, 12, 7, 8, 30));
      expect(parsed.isOpen, isTrue);
    });

    test('an executing request is still open; a decided one is not', () {
      expect(
        AccountRemovalRequest.fromJson(_json(status: 'executing'))!.isOpen,
        isTrue,
      );
      expect(
        AccountRemovalRequest.fromJson(
          _json(
            kind: 'reset',
            status: 'done',
            decidedAt: '2026-12-07T09:00:00Z',
            finishedAt: '2026-12-07T09:00:05Z',
          ),
        )!.isOpen,
        isFalse,
      );
    });

    test('a rejection carries its reason, and only a rejection does', () {
      final rejected = AccountRemovalRequest.fromJson(
        _json(status: 'rejected', reason: 'الحساب عليه مديونية'),
      )!;
      expect(rejected.rejectReason, 'الحساب عليه مديونية');
      expect(AccountRemovalRequest.fromJson(_json(status: 'rejected')), isNull);
      expect(
        AccountRemovalRequest.fromJson(_json(reason: 'سبب بلا رفض')),
        isNull,
      );
    });

    test('refuses an answer it does not know', () {
      expect(AccountRemovalRequest.fromJson(null), isNull);
      expect(AccountRemovalRequest.fromJson('pending'), isNull);
      expect(AccountRemovalRequest.fromJson(_json(kind: 'wipe')), isNull);
      expect(AccountRemovalRequest.fromJson(_json(status: 'approved')), isNull);
      expect(
        AccountRemovalRequest.fromJson({..._json(), 'requested_at': 'أمس'}),
        isNull,
      );
      expect(
        AccountRemovalRequest.fromJson({..._json(), 'decided_at': 7}),
        isNull,
      );
      expect(AccountRemovalRequest.fromJson({..._json(), 'id': ''}), isNull);
    });

    test('maps the server refusals', () {
      expect(
        mapAccountRemovalError('request_open'),
        AccountRemovalFailure.requestOpen,
      );
      expect(
        mapAccountRemovalError('request_decided'),
        AccountRemovalFailure.decided,
      );
      for (final message in [
        'forbidden',
        'unauthenticated',
        'session_expired',
      ]) {
        expect(
          mapAccountRemovalError(message),
          AccountRemovalFailure.forbidden,
          reason: message,
        );
      }
      expect(
        mapAccountRemovalError('connection reset'),
        AccountRemovalFailure.unavailable,
      );
    });
  });

  group('the owner request page', () {
    testWidgets('says what goes and what stays before anything is sent', (
      tester,
    ) async {
      await _pumpScreen(tester, FakeRemoval(), kind: AccountRemovalKind.reset);
      expect(find.text(AccountRemovalCopy.resetTitle), findsOneWidget);
      expect(find.text(AccountRemovalCopy.intro), findsOneWidget);
      expect(find.text(AccountRemovalCopy.resetGoes), findsOneWidget);
      expect(find.text(AccountRemovalCopy.resetStays), findsOneWidget);
      expect(find.text(AccountRemovalCopy.resetSend), findsOneWidget);
    });

    testWidgets('sends once, only after the owner ticks the confirmation', (
      tester,
    ) async {
      final gateway = FakeRemoval()..hold = Completer<void>();
      await _pumpScreen(tester, gateway);
      expect(_sendButton(tester).onPressed, isNull);

      await tester.tap(find.byKey(const Key('account-removal-understood')));
      await _settle(tester);
      expect(_sendButton(tester).onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('account-removal-send')));
      await tester.pump();
      expect(find.text(AccountRemovalCopy.sending), findsOneWidget);
      expect(_sendButton(tester).onPressed, isNull);
      await tester.tap(find.byKey(const Key('account-removal-send')));
      await tester.pump();
      expect(gateway.sent, [(AccountRemovalKind.delete, 'key-1')]);

      gateway.hold!.complete();
      await _settle(tester);
      expect(find.text(AccountRemovalCopy.sent), findsOneWidget);
      expect(find.byKey(const Key('account-removal-pending')), findsOneWidget);
      expect(find.text(AccountRemovalCopy.pendingTitle), findsOneWidget);
      expect(find.byKey(const Key('account-removal-send')), findsNothing);
    });

    testWidgets('an unanswered send is retried with the same key', (
      tester,
    ) async {
      final gateway = FakeRemoval()
        ..sendFailures.add(AccountRemovalFailure.unavailable);
      await _pumpScreen(tester, gateway);
      await _tickAndSend(tester);
      expect(find.text(AccountRemovalCopy.sendFailed), findsOneWidget);
      expect(find.byKey(const Key('account-removal-pending')), findsNothing);

      await tester.tap(find.byKey(const Key('account-removal-send')));
      await _settle(tester);
      expect(gateway.sent.map((sent) => sent.$2), ['key-1', 'key-1']);
      expect(find.byKey(const Key('account-removal-pending')), findsOneWidget);
    });

    testWidgets('another open request shows that request instead', (
      tester,
    ) async {
      final gateway = FakeRemoval()
        ..sendFailures.add(AccountRemovalFailure.requestOpen);
      await _pumpScreen(tester, gateway);
      gateway.current = _request(kind: AccountRemovalKind.reset);
      await _tickAndSend(tester);
      expect(find.text(AccountRemovalCopy.requestOpen), findsOneWidget);
      expect(find.byKey(const Key('account-removal-pending')), findsOneWidget);
      expect(
        find.textContaining(
          AccountRemovalCopy.kindName(AccountRemovalKind.reset),
        ),
        findsWidgets,
      );
    });

    testWidgets('the owner cancels a pending request', (tester) async {
      final gateway = FakeRemoval(current: _request());
      await _pumpScreen(tester, gateway);
      expect(find.text(AccountRemovalCopy.pendingTitle), findsOneWidget);
      await tester.tap(find.byKey(const Key('account-removal-cancel')));
      await _settle(tester);
      expect(gateway.cancelled, [_requestId]);
      expect(find.text(AccountRemovalCopy.cancelled), findsOneWidget);
      expect(find.byKey(const Key('account-removal-send')), findsOneWidget);
    });

    testWidgets('a request the administration answered is not cancelled', (
      tester,
    ) async {
      final gateway = FakeRemoval(current: _request())
        ..cancelFailure = AccountRemovalFailure.decided;
      await _pumpScreen(tester, gateway);
      gateway.current = _request(
        status: AccountRemovalStatus.rejected,
        reason: 'راجعنا الطلب',
      );
      await tester.tap(find.byKey(const Key('account-removal-cancel')));
      await _settle(tester);
      expect(find.text(AccountRemovalCopy.decided), findsOneWidget);
      expect(find.byKey(const Key('account-removal-rejected')), findsOneWidget);
    });

    testWidgets('an executing request cannot be cancelled', (tester) async {
      await _pumpScreen(
        tester,
        FakeRemoval(current: _request(status: AccountRemovalStatus.executing)),
      );
      expect(find.text(AccountRemovalCopy.executingTitle), findsOneWidget);
      expect(find.text(AccountRemovalCopy.cancel), findsNothing);
    });

    testWidgets('shows the reason of a rejection', (tester) async {
      await _pumpScreen(
        tester,
        FakeRemoval(
          current: _request(
            status: AccountRemovalStatus.rejected,
            reason: 'يوجد اشتراك مدفوع',
          ),
        ),
      );
      expect(
        find.text(AccountRemovalCopy.rejectedTitle(AccountRemovalKind.delete)),
        findsOneWidget,
      );
      expect(
        find.text(AccountRemovalCopy.reason('يوجد اشتراك مدفوع')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('account-removal-send')), findsOneWidget);
    });

    testWidgets('a finished reset is shown on the reset page', (tester) async {
      await _pumpScreen(
        tester,
        FakeRemoval(
          current: _request(
            kind: AccountRemovalKind.reset,
            status: AccountRemovalStatus.done,
            finishedAt: DateTime.utc(2026, 12, 7, 9),
          ),
        ),
        kind: AccountRemovalKind.reset,
      );
      expect(
        find.byKey(const Key('account-removal-reset-done')),
        findsOneWidget,
      );
      expect(find.textContaining('تم تصفير الحساب في'), findsOneWidget);
    });

    testWidgets('a failed load offers a retry', (tester) async {
      final gateway = FakeRemoval()
        ..loadFailure = AccountRemovalFailure.unavailable;
      await _pumpScreen(tester, gateway);
      expect(find.text(AccountRemovalCopy.loadFailed), findsOneWidget);
      expect(find.byKey(const Key('account-removal-send')), findsNothing);
      gateway.loadFailure = null;
      await tester.tap(find.byKey(const Key('account-removal-retry')));
      await _settle(tester);
      expect(find.byKey(const Key('account-removal-send')), findsOneWidget);
    });

    testWidgets('a refused caller is told the page is the owner\'s', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        FakeRemoval()..loadFailure = AccountRemovalFailure.forbidden,
      );
      expect(find.text(AccountRemovalCopy.forbidden), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets('fits 320 px at a 130 % font (${dark ? 'dark' : 'light'})', (
        tester,
      ) async {
        await _pumpScreen(
          tester,
          FakeRemoval(),
          size: const Size(320, 900),
          textScale: 1.3,
          theme: dark ? AppTheme.dark() : AppTheme.light(),
        );
        expect(tester.takeException(), isNull);
        await _tickAndSend(tester);
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('account-removal-pending')),
          findsOneWidget,
        );
      });
    }
  });

  group('workspace entries', () {
    Future<void> pumpWorkspace(WidgetTester tester, ShopAccount shop) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ShopWorkspace(
              shop: shop,
              gateway: _Ledger(),
              store: MemoryStore(),
              userId: 'user-1',
              onSignOut: () async {},
              onToggleTheme: (_) async {},
              accountRemovalGateway: FakeRemoval(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workspace-nav-4')));
      await tester.pumpAndSettle();
    }

    ShopAccount shop(String role, Set<ShopPermission> grants) => ShopAccount(
      id: 'a1000000-0000-4000-8000-000000000001',
      name: 'متجر الاختبار',
      role: role,
      entitlement: ShopEntitlement.active,
      grants: grants,
    );

    testWidgets('the owner sees both and opens the reset page', (tester) async {
      await pumpWorkspace(tester, shop('owner', ShopPermission.values.toSet()));
      expect(find.byKey(const Key('workspace-account-reset')), findsOneWidget);
      expect(find.byKey(const Key('workspace-account-delete')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('workspace-account-reset')),
      );
      await tester.tap(find.byKey(const Key('workspace-account-reset')));
      await tester.pumpAndSettle();
      expect(find.text(AccountRemovalCopy.resetSend), findsOneWidget);
    });

    testWidgets('a partner holding every page sees neither', (tester) async {
      await pumpWorkspace(
        tester,
        shop('partner', ShopPermission.values.toSet()),
      );
      expect(find.byKey(const Key('workspace-account-reset')), findsNothing);
      expect(find.byKey(const Key('workspace-account-delete')), findsNothing);
    });

    testWidgets('an employee sees neither', (tester) async {
      await pumpWorkspace(
        tester,
        shop('employee', {ShopPermission.sale, ShopPermission.purchase}),
      );
      expect(find.byKey(const Key('workspace-account-reset')), findsNothing);
      expect(find.byKey(const Key('workspace-account-delete')), findsNothing);
    });
  });
}

class _Ledger extends FakeFinancialGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async =>
      confirmedLedger();
}
