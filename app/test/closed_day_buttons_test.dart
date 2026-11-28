// The three buttons of «الجرد الفوري» on a closed day (ADR 0056 decision 8,
// the developer's decision of 2026-11-28 on owner note C2): they are not
// locked; a change is reviewed first, and a new day opens when the save is
// confirmed and the change is saved on it.

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/presentation/command_host.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_quick_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inventory_widget_test.dart'
    show
        MemoryLocker,
        QuietInventory,
        QuietOpening,
        operationId,
        shopId,
        userId;

const _newDay = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const _buttons = [
  'inventory-weight',
  'inventory-item-edit',
  'inventory-cash-adjust',
];

/// A closed day. With [opens] the server opens a new day when asked.
class _ClosedDay implements FinancialGateway, InventoryDayOpener {
  _ClosedDay({this.opens = true});
  final bool opens;
  bool open = false;
  int openCalls = 0;
  final keys = <String>[];

  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      open
      ? const FinancialDayState(
          state: 'open',
          dayId: _newDay,
          businessDate: '2026-11-28',
          dayVersion: 1,
        )
      : const FinancialDayState(state: 'closed');

  @override
  Future<FinancialCommandResult> openDayForInventory({
    required String callerUserId,
    required String idempotencyKey,
  }) async {
    openCalls++;
    keys.add(idempotencyKey);
    if (!opens) return const FinancialRejected('forbidden');
    open = true;
    return const FinancialCommitted(operationId, replayed: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A closed day on a server, or for a member, that cannot open one this way.
class _ClosedDayOnly implements FinancialGateway {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(state: 'closed');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<List<PendingFinancialCommand>> _pump(
  WidgetTester tester,
  FinancialGateway day, {
  bool readOnly = false,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final sent = <PendingFinancialCommand>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      home: InventoryScreen(
        gateway: QuietInventory((command) async {
          sent.add(command);
          return const FinancialCommitted(operationId, replayed: false);
        }),
        statusGateway: QuietOpening(),
        dayGateway: day,
        userId: userId,
        shopId: shopId,
        shopName: 'متجر',
        readOnly: readOnly,
        store: MemoryLocker(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sent;
}

VoidCallback? _pressed(WidgetTester tester, String key) =>
    tester.widget<FilledButton>(find.byKey(Key(key))).onPressed;

Future<void> _choose(WidgetTester tester, Key field, String option) async {
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _fillCash(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('inventory-cash-adjust')));
  await tester.pumpAndSettle();
  expect(find.byType(CashAdjustForm), findsOneWidget);
  await _choose(tester, const Key('cash-operation'), 'إضافة');
  await _choose(tester, const Key('cash-method'), 'انستا');
  await tester.enterText(find.byKey(const Key('cash-amount')), '2500');
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Map<String, Object?> _payload(PendingFinancialCommand command) =>
    Map<String, Object?>.from(command.body['p_payload'] as Map);

void main() {
  testWidgets('the three buttons are live on a closed day and say what a '
      'change does', (tester) async {
    final day = _ClosedDay();
    await _pump(tester, day);
    for (final key in _buttons) {
      expect(_pressed(tester, key), isNotNull, reason: key);
    }
    expect(
      find.text(
        'اليوم مغلق. أي تعديل من هنا يفتح يوم عمل جديدًا ويُسجَّل عليه.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('اليوم مغلق. افتح اليوم من الدفتر قبل أي تعديل.'),
      findsNothing,
    );
    // Looking at a form opens no day.
    for (final key in _buttons) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('command-opens-day')), findsOneWidget);
      expect(find.text(opensDayCopy), findsOneWidget);
      expect(find.byKey(const Key('command-no-day')), findsNothing);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
    expect(day.openCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a change is reviewed first; the day opens on confirm and the '
      'change is saved on it', (tester) async {
    final day = _ClosedDay();
    final sent = await _pump(tester, day);
    await _fillCash(tester);
    await _tap(tester, 'command-review');
    // Reviewed, nothing saved, no day opened.
    expect(find.text('إضافة 2,500 جنيه: انستا'), findsOneWidget);
    expect(
      find.text('راجع العملية ثم أكد الحفظ. لم تُحفظ بعد.'),
      findsOneWidget,
    );
    expect(find.text(opensDayCopy), findsOneWidget);
    expect(day.openCalls, 0);
    expect(sent, isEmpty);

    await _tap(tester, 'command-submit');
    expect(day.openCalls, 1);
    final payload = _payload(sent.single);
    expect(payload['kind'], 'inventory_correction');
    // The command stands on the day that was opened, never on a placeholder.
    expect(payload['expected_day_id'], _newDay);
    expect(payload['expected_day_version'], '1');
    expect(payload['cash_deltas'], [
      {'method': 'instant_transfer', 'piastres': '250000'},
    ]);
    expect(
      find.text('فُتح يوم عمل جديد وتم حفظ العملية عليه.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('command-opens-day')), findsNothing);

    // Back on the page the day is open and the closed-day notice is gone.
    await _tap(tester, 'command-done');
    expect(find.textContaining('اليوم مغلق'), findsNothing);
    for (final key in _buttons) {
      expect(_pressed(tester, key), isNotNull, reason: key);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('backing out after the review opens no day', (tester) async {
    final day = _ClosedDay();
    final sent = await _pump(tester, day);
    await _fillCash(tester);
    await _tap(tester, 'command-review');
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(day.openCalls, 0);
    expect(sent, isEmpty);
    expect(find.textContaining('اليوم مغلق'), findsOneWidget);
  });

  testWidgets('when the day cannot be opened nothing is sent and he is told', (
    tester,
  ) async {
    final day = _ClosedDay(opens: false);
    final sent = await _pump(tester, day);
    await _fillCash(tester);
    await _tap(tester, 'command-review');
    await _tap(tester, 'command-submit');
    expect(day.openCalls, 1);
    expect(sent, isEmpty);
    expect(find.text(openDayFailedCopy), findsOneWidget);
    expect(find.text('فُتح يوم عمل جديد وتم حفظ العملية عليه.'), findsNothing);
    // The review stays, so he can confirm again; each try has its own key.
    expect(find.text('إضافة 2,500 جنيه: انستا'), findsOneWidget);
    await _tap(tester, 'command-submit');
    expect(day.openCalls, 2);
    expect(day.keys.toSet().length, 2);
    expect(sent, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a field changed after the review asks for a new review, and '
      'the day is not opened', (tester) async {
    final day = _ClosedDay();
    final sent = await _pump(tester, day);
    await _fillCash(tester);
    await _tap(tester, 'command-review');
    await tester.enterText(find.byKey(const Key('cash-amount')), '3000');
    await tester.pumpAndSettle();
    expect(find.text(reviewStaleCopy), findsOneWidget);
    expect(day.openCalls, 0);
    await _tap(tester, 'command-review');
    await _tap(tester, 'command-submit');
    expect(day.openCalls, 1);
    expect(_payload(sent.single)['cash_deltas'], [
      {'method': 'instant_transfer', 'piastres': '300000'},
    ]);
  });

  testWidgets('without a server that opens the day the buttons stay off, as '
      'before', (tester) async {
    await _pump(tester, _ClosedDayOnly());
    for (final key in _buttons) {
      expect(_pressed(tester, key), isNull, reason: key);
    }
    expect(
      find.text('اليوم مغلق. افتح اليوم من الدفتر قبل أي تعديل.'),
      findsOneWidget,
    );
  });

  testWidgets('an expired subscription keeps the buttons off on a closed day', (
    tester,
  ) async {
    final day = _ClosedDay();
    await _pump(tester, day, readOnly: true);
    for (final key in _buttons) {
      expect(_pressed(tester, key), isNull, reason: key);
    }
    expect(day.openCalls, 0);
  });
}
