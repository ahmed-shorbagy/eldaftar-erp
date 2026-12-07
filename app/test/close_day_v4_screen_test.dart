// «تقفيل اليومية» of the owner's notes of 2026-12-07 (ADR 0058; plan M3):
// A4 the scale tolerance, A5 the table of 22 and 14, A6 bars and coins by
// item, B7 «تخطي وتقفيل اليوم», A7 the count given to an employee and
// reviewed by the owner.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_below_zero.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_book.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/jewelry_items.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/member_count.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'financial_trade_screen_test.dart' show FakeFinancialGateway;

const _member = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const _task = 'ffffffff-ffff-4fff-8fff-ffffffffffff';

Map<String, Object?> closeV4BookCounts({bool with22 = false}) => {
  'cash': {
    'cash': '10000',
    'instant_transfer': '0',
    'wallet': '0',
    'card': '0',
  },
  'stock': [
    {
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '3100',
      'count': '2',
    },
    if (with22)
      {
        'category': 'worked_jewelry',
        'karat': 22,
        'milligrams': '2000',
        'count': '1',
      },
    {'category': 'bullion', 'karat': 24, 'milligrams': '16000', 'count': '2'},
  ],
  'scrap': [
    {'karat': 21, 'milligrams': '5000'},
  ],
};

ClosingBook _closing({bool with22 = false}) => ClosingBook.parse({
  'ok': true,
  'pieces': [
    for (final (name, mg) in const [
      ('7.00 جرام', '7000'),
      ('9.00 جرام', '9000'),
    ])
      {
        'item_name': name,
        'category': 'bullion',
        'karat': 24,
        'nominal_milligrams': mg,
        'milligrams': mg,
        'count': '1',
      },
  ],
  'items': [
    {
      'item_name': 'خواتم',
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '1100',
      'count': '1',
    },
    {
      'item_name': 'حلقان',
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '2000',
      'count': '1',
    },
    if (with22)
      {
        'item_name': 'خواتم',
        'category': 'worked_jewelry',
        'karat': 22,
        'milligrams': '2000',
        'count': '1',
      },
  ],
});

class CloseV4Gateway extends FakeFinancialGateway
    implements
        ClosingObservationGateway,
        ClosingBelowZeroGateway,
        ClosingV4Gateway,
        MemberCountGateway {
  CloseV4Gateway({this.with22 = false});

  final bool with22;
  bool bookFails = false;
  int bookReads = 0;
  final closes = <Map<String, Object?>>[];
  Completer<FinancialCommandResult>? held;
  MemberCountBoard? board;
  final changes = <({String action, String? member, String? task})>[];

  @override
  Future<ClosingBook> closingBook({required String callerUserId}) async {
    bookReads++;
    if (bookFails) throw const FormatException('unavailable');
    return _closing(with22: with22);
  }

  @override
  Future<FinancialCommandResult> closeDayV4({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> close,
  }) async {
    closes.add(close);
    keys.add(idempotencyKey);
    return held?.future ?? result;
  }

  @override
  Future<ClosingBelowZero?> closingBelowZero({
    required String callerUserId,
  }) async => ClosingBelowZero.none;

  @override
  Future<FinancialCommandResult> closeDaySkipping({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
    required Map<String, Object?> belowZero,
  }) async => throw StateError('the v4 close is used');

  @override
  Future<FinancialCommandResult> closeFromStaffCountSkipping({
    required String userId,
    required String key,
    required String taskId,
    required Map<String, Object?> cash,
    required Map<String, Object?> belowZero,
  }) async => throw StateError('not used');

  @override
  Future<MemberCountBoard> memberCounts({required String callerUserId}) async =>
      board ??
      MemberCountBoard(
        dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        serverNow: DateTime.utc(2026, 12, 7, 10),
        members: const [
          MemberCountEntry(userId: _member, displayName: 'موظف تجربة'),
        ],
      );

  @override
  Future<MemberCountResult> changeMemberCount({
    required String callerUserId,
    required String idempotencyKey,
    required String action,
    String? memberId,
    String? taskId,
  }) async {
    changes.add((action: action, member: memberId, task: taskId));
    return const MemberCountAccepted(_task);
  }

  @override
  Future<MemberCountForm?> myMemberCount({required String callerUserId}) =>
      throw StateError('owner only');

  @override
  Future<MemberCountResult> submitMemberCount({
    required String callerUserId,
    required String idempotencyKey,
    required String taskId,
    required Map<String, Object?> counts,
  }) => throw StateError('owner only');
}

Future<void> _pump(
  WidgetTester tester,
  CloseV4Gateway gateway, {
  ThemeData? theme,
  Size size = const Size(390, 6000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: theme ?? AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: DailyCloseScreen(
          gateway: gateway,
          statusGateway: gateway,
          userId: 'owner-close',
          shopId: 'shop-close',
          day: FinancialDayState(
            state: 'open',
            dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            businessDate: '2026-12-07',
            dayVersion: 9,
            counts: closeV4BookCounts(with22: gateway.with22),
          ),
          drafts: MemoryCloseCountDrafts(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Row index of a jewelry item in the main table: the built-ins first.
int _row(String name) => jewelryBuiltIns.indexOf(name);

/// Bars follow the jewelry rows, lightest first.
int _bar(int index) => jewelryBuiltIns.length + index;

/// The right count: 100 pounds, a ring and an earring of 18, one bar each.
Future<void> _typeCount(WidgetTester tester, {String? ringWeight}) async {
  await tester.enterText(find.byKey(const Key('close-cash-cash')), '100');
  for (final method in const ['instant_transfer', 'wallet', 'card']) {
    await tester.enterText(find.byKey(Key('close-cash-$method')), '0');
  }
  await tester.enterText(
    find.byKey(Key('close-count-${_row('خواتم')}-18')),
    '1',
  );
  await tester.enterText(
    find.byKey(Key('close-count-${_row('حلقان')}-18')),
    '1',
  );
  await tester.enterText(find.byKey(Key('close-count-${_bar(0)}-24')), '1');
  await tester.enterText(find.byKey(Key('close-count-${_bar(1)}-24')), '1');
  await tester.enterText(find.byKey(const Key('close-scrap-21')), '5.00');
  if (ringWeight != null) {
    await tester.tap(find.byKey(const Key('close-weights-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(Key('close-weight-${_row('خواتم')}-18')),
      ringWeight,
    );
  }
  await tester.pump();
}

Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('18 and 21 always; bars by item, counted only', (tester) async {
    final gateway = CloseV4Gateway();
    await _pump(tester, gateway);
    expect(find.text('عيار 18'), findsWidgets);
    expect(find.text('عيار 21'), findsWidgets);
    expect(find.text('عيار 22'), findsNothing);
    expect(find.textContaining('7.00 جرام'), findsOneWidget);
    expect(find.textContaining('9.00 جرام'), findsOneWidget);
    await tester.tap(find.byKey(const Key('close-weights-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('close-weight-${_row('خواتم')}-18')), findsOneWidget);
    // A bar has no weight box.
    expect(find.byKey(Key('close-weight-${_bar(0)}-24')), findsNothing);
  });

  testWidgets('«يوجد عيار 14 و22» shows the second table', (tester) async {
    final gateway = CloseV4Gateway();
    await _pump(tester, gateway);
    expect(find.byKey(const Key('close-second-grid')), findsNothing);
    await _press(tester, 'close-second-table');
    expect(find.byKey(const Key('close-second-grid')), findsOneWidget);
    expect(find.text('عيار 22'), findsOneWidget);
    expect(find.text('عيار 14'), findsOneWidget);
  });

  testWidgets('a failed read of the book waits, with a retry', (tester) async {
    final gateway = CloseV4Gateway()..bookFails = true;
    await _pump(tester, gateway);
    expect(find.byKey(const Key('close-book-failed')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('close-review')))
          .onPressed,
      isNull,
    );
    gateway.bookFails = false;
    await _press(tester, 'close-book-retry');
    expect(find.byKey(const Key('close-book-failed')), findsNothing);
    expect(gateway.bookReads, 2);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('close-review')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('his example: 1.15 against 1.10 closes and is listed', (
    tester,
  ) async {
    final gateway = CloseV4Gateway();
    await _pump(tester, gateway);
    await _typeCount(tester, ringWeight: '1.15');
    await _press(tester, 'close-review');
    expect(find.byKey(const Key('close-accepted-differences')), findsOneWidget);
    expect(find.textContaining('كتبت 1.15 والدفتر 1.10'), findsOneWidget);
    await _press(tester, 'close-confirm');
    final close = gateway.closes.single;
    expect(close['mode'], 'count');
    expect(close['task_id'], isNull);
    expect(close['below_zero'], ClosingBelowZero.none.wire);
    final rows = (close['counts'] as Map)['stock'] as List;
    expect(rows, contains(containsPair('milligrams', '1150')));
    expect(
      rows.where((row) => (row as Map)['category'] == 'bullion'),
      everyElement(containsPair('milligrams', null)),
    );
  });

  testWidgets('1.16 against 1.10 is refused before sending', (tester) async {
    final gateway = CloseV4Gateway();
    await _pump(tester, gateway);
    await _typeCount(tester, ringWeight: '1.16');
    await _press(tester, 'close-review');
    expect(find.textContaining('يوجد فرق بين العد الفعلي'), findsOneWidget);
    expect(find.byKey(const Key('close-confirm')), findsNothing);
    expect(gateway.closes, isEmpty);
  });

  testWidgets('the book holds 22 and the switch is off: he is told so', (
    tester,
  ) async {
    final gateway = CloseV4Gateway(with22: true);
    await _pump(tester, gateway);
    await _typeCount(tester);
    await _press(tester, 'close-review');
    expect(find.textContaining('شغّل «يوجد عيار 14 و22»'), findsOneWidget);
    await _press(tester, 'close-second-table');
    await tester.enterText(
      find.byKey(Key('close-count-${_row('خواتم')}-22')),
      '1',
    );
    await _press(tester, 'close-review');
    expect(find.byKey(const Key('close-confirm')), findsOneWidget);
  });

  testWidgets('«تخطي وتقفيل اليوم» asks once and closes without a count', (
    tester,
  ) async {
    final gateway = CloseV4Gateway()..held = Completer();
    await _pump(tester, gateway);
    await _press(tester, 'close-skip');
    expect(find.text('تقفيل اليوم بدون عدّ؟'), findsOneWidget);
    expect(find.text('تبقى الأرصدة كما هي.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('close-skip-confirm')));
    await tester.pump();
    // The reply is held: the button cannot send a second close.
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('close-skip')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('close-skip')), warnIfMissed: false);
    await tester.pump();
    expect(gateway.closes, [
      {'mode': 'skip', 'counts': null, 'below_zero': null, 'task_id': null},
    ]);
    final pending = await const PendingFinancialCommands().read(
      'owner-close',
      'shop-close',
    );
    expect(pending!.body['p_close'], gateway.closes.single);
    gateway.held!.complete(
      const FinancialCommitted(
        'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
        replayed: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.closes, hasLength(1));
  });

  testWidgets('cancelling the skip sends nothing', (tester) async {
    final gateway = CloseV4Gateway();
    await _pump(tester, gateway);
    await _press(tester, 'close-skip');
    await tester.tap(find.byKey(const Key('close-skip-cancel')));
    await tester.pumpAndSettle();
    expect(gateway.closes, isEmpty);
  });

  testWidgets('he ticks an employee and sends him the count', (tester) async {
    final gateway = CloseV4Gateway();
    await _pump(tester, gateway);
    expect(find.text('موظف تجربة'), findsOneWidget);
    await _press(tester, 'member-count-$_member');
    await _press(tester, 'member-count-send');
    expect(gateway.changes.single.action, 'assign');
    expect(gateway.changes.single.member, _member);
    expect(find.textContaining('يظهر للموظف خلال دقيقة'), findsOneWidget);
  });

  testWidgets('a count in review fills the form and closes with its task', (
    tester,
  ) async {
    final gateway = CloseV4Gateway()
      ..board = MemberCountBoard(
        dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        serverNow: DateTime.utc(2026, 12, 7, 10),
        members: [
          MemberCountEntry(
            userId: _member,
            displayName: 'موظف تجربة',
            task: MemberCountTask(
              taskId: _task,
              state: 'for_review',
              assignedAt: DateTime.utc(2026, 12, 7, 9),
              expiresAt: DateTime.utc(2026, 12, 7, 13),
              observations: const {
                'stock': [
                  {
                    'item_name': 'خواتم',
                    'category': 'worked_jewelry',
                    'karat': 18,
                    'count': '2',
                    'milligrams': null,
                  },
                  {
                    'item_name': '7.00 جرام',
                    'category': 'bullion',
                    'karat': 24,
                    'count': '1',
                    'milligrams': null,
                  },
                  {
                    'item_name': '9.00 جرام',
                    'category': 'bullion',
                    'karat': 24,
                    'count': '1',
                    'milligrams': null,
                  },
                ],
                'scrap': [
                  {'karat': 21, 'milligrams': '5000'},
                ],
              },
            ),
          ),
        ],
      );
    await _pump(tester, gateway);
    await _press(tester, 'member-count-review-$_member');
    expect(find.byKey(const Key('close-member-review')), findsOneWidget);
    final rings = find.byKey(Key('close-count-${_row('خواتم')}-18'));
    expect(tester.widget<TextField>(rings).controller!.text, '2');
    // He counted two rings and the book has a ring and an earring: the
    // owner corrects it, adds the cash, and closes with the task.
    await tester.enterText(rings, '1');
    await tester.enterText(
      find.byKey(Key('close-count-${_row('حلقان')}-18')),
      '1',
    );
    await tester.enterText(find.byKey(const Key('close-cash-cash')), '100');
    for (final method in const ['instant_transfer', 'wallet', 'card']) {
      await tester.enterText(find.byKey(Key('close-cash-$method')), '0');
    }
    await _press(tester, 'close-review');
    await _press(tester, 'close-confirm');
    expect(gateway.closes.single['task_id'], _task);
  });

  for (final width in const [320.0, 390.0, 1440.0]) {
    for (final dark in const [false, true]) {
      testWidgets('fits at $width px, 130% text, ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        final gateway = CloseV4Gateway();
        await _pump(
          tester,
          gateway,
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          size: Size(width, 1400),
          textScale: 1.3,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('close-skip')), findsOneWidget);
        expect(find.byKey(const Key('member-count-panel')), findsOneWidget);
      });
    }
  }
}
