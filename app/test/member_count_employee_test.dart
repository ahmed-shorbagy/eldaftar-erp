// Owner note A7 of 2026-12-07, answered by the developer on 2026-12-07: a
// ticked employee finds the count form on his ledger within a minute, types
// what he counted and sends it. He sees no balance, and the answer only says
// whether the day closed or the count went to the owner.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/jewelry_items.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/member_count.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/member_count_screen.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_widget_test.dart'
    show MemoryStore, ScriptGateway, confirmedLedger, pumpScreen, shopId;

const _task = 'ffffffff-ffff-4fff-8fff-ffffffffffff';

final _form = MemberCountForm(
  taskId: _task,
  businessDate: '2026-12-07',
  expiresAt: DateTime.utc(2026, 12, 7, 13),
  serverNow: DateTime.utc(2026, 12, 7, 10),
  itemStates: const {},
  knownItems: const [],
  pieces: const [(itemName: 'جنيه', category: 'coin', karat: 21)],
  scrapKarats: const [21],
);

class MemberFormGateway implements MemberCountGateway {
  MemberCountForm? form = _form;
  MemberCountResult answer = const MemberCountAccepted(_task, closed: true);
  Completer<MemberCountResult>? held;
  final sent = <({String key, Map<String, Object?> counts})>[];
  int reads = 0;

  @override
  Future<MemberCountForm?> myMemberCount({required String callerUserId}) async {
    reads++;
    return form;
  }

  @override
  Future<MemberCountResult> submitMemberCount({
    required String callerUserId,
    required String idempotencyKey,
    required String taskId,
    required Map<String, Object?> counts,
  }) async {
    sent.add((key: idempotencyKey, counts: counts));
    return held?.future ?? answer;
  }

  @override
  Future<MemberCountBoard> memberCounts({required String callerUserId}) =>
      throw StateError('owner only');

  @override
  Future<MemberCountResult> changeMemberCount({
    required String callerUserId,
    required String idempotencyKey,
    required String action,
    String? memberId,
    String? taskId,
  }) => throw StateError('owner only');
}

class LedgerWithMemberCount extends ScriptGateway
    implements MemberCountGateway {
  final member = MemberFormGateway();

  @override
  Future<MemberCountForm?> myMemberCount({required String callerUserId}) =>
      member.myMemberCount(callerUserId: callerUserId);

  @override
  Future<MemberCountResult> submitMemberCount({
    required String callerUserId,
    required String idempotencyKey,
    required String taskId,
    required Map<String, Object?> counts,
  }) => member.submitMemberCount(
    callerUserId: callerUserId,
    idempotencyKey: idempotencyKey,
    taskId: taskId,
    counts: counts,
  );

  @override
  Future<MemberCountBoard> memberCounts({required String callerUserId}) =>
      member.memberCounts(callerUserId: callerUserId);

  @override
  Future<MemberCountResult> changeMemberCount({
    required String callerUserId,
    required String idempotencyKey,
    required String action,
    String? memberId,
    String? taskId,
  }) => member.changeMemberCount(
    callerUserId: callerUserId,
    idempotencyKey: idempotencyKey,
    action: action,
  );
}

/// The screen is pushed over a page that shows what it returned.
Future<List<MemberCountOutcome?>> _pumpForm(
  WidgetTester tester,
  MemberFormGateway gateway, {
  ThemeData? theme,
  Size size = const Size(390, 4000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final results = <MemberCountOutcome?>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: theme ?? AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const Key('open'),
              onPressed: () async => results.add(
                await Navigator.of(context).push<MemberCountOutcome>(
                  MaterialPageRoute(
                    builder: (_) => MemberCountScreen(
                      gateway: gateway,
                      userId: 'employee-a',
                      form: gateway.form!,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  return results;
}

int _row(String name) => jewelryBuiltIns.indexOf(name);

Future<void> _type(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(Key('close-count-${_row('خواتم')}-18')),
    '2',
  );
  await tester.enterText(
    find.byKey(Key('close-count-${jewelryBuiltIns.length}-21')),
    '1',
  );
  await tester.enterText(
    find.byKey(const Key('member-count-scrap-21')),
    '5.00',
  );
  await tester.pump();
}

Future<void> _send(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('member-count-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('member-count-send-confirm')));
  await tester.pump();
}

void main() {
  testWidgets('the form holds names and boxes, never a figure', (tester) async {
    final gateway = MemberFormGateway();
    await _pumpForm(tester, gateway);
    expect(find.text('نموذج عدّ التقفيل'), findsOneWidget);
    expect(find.text('جنيه'), findsOneWidget);
    expect(find.text('يوجد عيار 14 و22'), findsOneWidget);
    // No cash: he does not count it.
    expect(find.byKey(const Key('close-cash-cash')), findsNothing);
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.controller!.text, isEmpty);
    }
  });

  testWidgets('a count that matches closes the day; he is told so', (
    tester,
  ) async {
    final gateway = MemberFormGateway();
    final results = await _pumpForm(tester, gateway);
    await _type(tester);
    await _send(tester);
    await tester.pumpAndSettle();
    expect(results, [MemberCountOutcome.closed]);
    final counts = gateway.sent.single.counts;
    expect(counts.keys, ['stock', 'scrap']);
    expect(counts['scrap'], [
      {'karat': 21, 'milligrams': '5000'},
    ]);
    expect(
      counts['stock'],
      anyElement(
        equals({
          'item_name': 'جنيه',
          'category': 'coin',
          'karat': 21,
          'count': '1',
          'milligrams': null,
        }),
      ),
    );
  });

  testWidgets('one that does not goes to the owner', (tester) async {
    final gateway = MemberFormGateway()
      ..answer = const MemberCountAccepted(_task, closed: false);
    final results = await _pumpForm(tester, gateway);
    await _type(tester);
    await _send(tester);
    await tester.pumpAndSettle();
    expect(results, [MemberCountOutcome.forReview]);
  });

  testWidgets('a held reply sends once; a lost one resends the same', (
    tester,
  ) async {
    final gateway = MemberFormGateway()..held = Completer();
    await _pumpForm(tester, gateway);
    await _type(tester);
    await _send(tester);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('member-count-submit')))
          .onPressed,
      isNull,
    );
    await tester.tap(
      find.byKey(const Key('member-count-submit')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(gateway.sent, hasLength(1));
    gateway.held!.complete(const MemberCountUnknown());
    await tester.pumpAndSettle();
    expect(find.text('إعادة الإرسال'), findsOneWidget);
    gateway.held = null;
    await tester.tap(find.byKey(const Key('member-count-submit')));
    await tester.pumpAndSettle();
    expect(gateway.sent, hasLength(2));
    expect(gateway.sent.last.key, gateway.sent.first.key);
    expect(gateway.sent.last.counts, gateway.sent.first.counts);
  });

  testWidgets('a form that ended sends nothing and says so', (tester) async {
    final gateway = MemberFormGateway()
      ..answer = const MemberCountRejected('task_unavailable');
    await _pumpForm(tester, gateway);
    await _type(tester);
    await _send(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('انتهى نموذج العد أو أُلغي'), findsOneWidget);
  });

  testWidgets('his ledger shows the notice and opens the form', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const employee = ShopAccount(
      id: shopId,
      name: 'متجر تجريبي',
      role: 'employee',
      entitlement: ShopEntitlement.active,
    );
    final gateway = LedgerWithMemberCount()..ledgerView = confirmedLedger();
    await pumpScreen(
      tester,
      account: employee,
      gateway: gateway,
      store: MemoryStore(),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('member-count-notice')), findsOneWidget);
    await tester.tap(find.byKey(const Key('member-count-open')));
    await tester.pumpAndSettle();
    expect(find.text('نموذج عدّ التقفيل'), findsOneWidget);
  });

  testWidgets('without a form, or for the owner, no notice', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const employee = ShopAccount(
      id: shopId,
      name: 'متجر تجريبي',
      role: 'employee',
      entitlement: ShopEntitlement.active,
    );
    final gateway = LedgerWithMemberCount()..ledgerView = confirmedLedger();
    gateway.member.form = null;
    await pumpScreen(
      tester,
      account: employee,
      gateway: gateway,
      store: MemoryStore(),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('member-count-notice')), findsNothing);

    final owner = LedgerWithMemberCount()..ledgerView = confirmedLedger();
    await pumpScreen(
      tester,
      account: const ShopAccount(
        id: shopId,
        name: 'متجر تجريبي',
        role: 'owner',
        entitlement: ShopEntitlement.active,
      ),
      gateway: owner,
      store: MemoryStore(),
      generation: 1,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('member-count-notice')), findsNothing);
    expect(owner.member.reads, 0);
  });

  for (final width in const [320.0, 390.0, 1440.0]) {
    for (final dark in const [false, true]) {
      testWidgets(
        'the form fits at $width px, 130% text, ${dark ? 'dark' : 'light'}',
        (tester) async {
          await _pumpForm(
            tester,
            MemberFormGateway(),
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            size: Size(width, 1200),
            textScale: 1.3,
          );
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('member-count-submit')), findsOneWidget);
        },
      );
    }
  }
}
