// Owner answer of 2026-11-27 (C6, ADR 0056 decision 1): when he closes a day
// with a balance below zero, a message names each one with its figure;
// «تخطي» closes the day with those balances as they are, «إلغاء» goes back.
import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_below_zero.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_count_observation.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/closing_below_zero_dialog.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'financial_trade_screen_test.dart' show FakeFinancialGateway;

const _belowWire = <String, Object?>{
  'cash': [
    {'method': 'instant_transfer', 'piastres': '-100000'},
  ],
  'stock': [
    {
      'item_name': 'خواتم',
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '-5000',
      'count': '-1',
    },
  ],
  'scrap': [
    {'karat': 21, 'milligrams': '-3000'},
  ],
};

/// Rings of 18 are at −5 g / −1 piece; the other items of 18 hold 20 g in
/// four pieces, so the book has 15 g in three.
const _book = <String, Object?>{
  'cash': {
    'cash': '10000',
    'instant_transfer': '-100000',
    'wallet': '0',
    'card': '0',
  },
  'stock': [
    {
      'category': 'worked_jewelry',
      'karat': 18,
      'milligrams': '15000',
      'count': '3',
    },
  ],
  'scrap': [
    {'karat': 21, 'milligrams': '-3000'},
  ],
};

const _day = FinancialDayState(
  state: 'open',
  dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  businessDate: '2026-11-27',
  dayVersion: 7,
  counts: _book,
);

Map<String, Object?> _count({
  String cash = '10000',
  String instant = '0',
  String rings = '0',
  String others = '4',
  String scrap = '0',
}) => {
  'version': 2,
  'cash': {
    'cash': cash,
    'instant_transfer': instant,
    'wallet': '0',
    'card': '0',
  },
  'stock': [
    {
      'item_name': 'حلقان',
      'category': 'worked_jewelry',
      'karat': 18,
      'count': others,
      'milligrams': null,
    },
    if (rings != '0')
      {
        'item_name': 'خواتم',
        'category': 'worked_jewelry',
        'karat': 18,
        'count': rings,
        'milligrams': null,
      },
  ],
  'scrap': [
    {'karat': 21, 'milligrams': scrap},
  ],
};

class _Gateway extends FakeFinancialGateway
    implements ClosingObservationGateway, ClosingBelowZeroGateway {
  ClosingBelowZero? below = ClosingBelowZero.parse(_belowWire);
  FinancialCommandResult skipResult = const FinancialCommitted(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    replayed: false,
  );
  final skipped =
      <({Map<String, Object?> counted, Map<String, Object?> below})>[];
  int reads = 0;

  @override
  Future<ClosingBelowZero?> closingBelowZero({
    required String callerUserId,
  }) async {
    reads++;
    return below;
  }

  @override
  Future<FinancialCommandResult> closeDaySkipping({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
    required Map<String, Object?> belowZero,
  }) async {
    skipped.add((counted: counted, below: belowZero));
    return skipResult;
  }

  @override
  Future<FinancialCommandResult> closeFromStaffCountSkipping({
    required String userId,
    required String key,
    required String taskId,
    required Map<String, Object?> cash,
    required Map<String, Object?> belowZero,
  }) async => skipResult;
}

Future<void> _pump(
  WidgetTester tester,
  _Gateway gateway, {
  ThemeData? theme,
  Size size = const Size(390, 1600),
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
          day: _day,
          drafts: MemoryCloseCountDrafts(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Types the count he would really make: 100 pounds of cash, four pieces of
/// the first item of 18, and nothing for what is below zero.
Future<void> _typeCount(WidgetTester tester, {String cash = '100'}) async {
  await tester.enterText(find.byKey(const Key('close-cash-cash')), cash);
  await tester.enterText(find.byKey(const Key('close-cash-wallet')), '0');
  await tester.enterText(find.byKey(const Key('close-cash-card')), '0');
  await tester.enterText(find.byKey(const Key('close-count-0-18')), '4');
  await tester.pump();
}

/// The review card is at the end of a long, lazily built list.
Future<void> _showSkippedReview(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('close-below-zero-review')),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _pressReview(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('close-review')));
  await tester.tap(find.byKey(const Key('close-review')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('the list', () {
    test('reads cash, stock lines and scrap with their figures', () {
      final below = ClosingBelowZero.parse(_belowWire);
      expect(below.isEmpty, isFalse);
      expect(below.cash.single.piastres, BigInt.from(-100000));
      expect(below.stock.single.itemName, 'خواتم');
      expect(below.stock.single.count, BigInt.from(-1));
      expect(below.scrap.single.karat, 21);
      expect(below.skipsCash('instant_transfer'), isTrue);
      expect(below.skipsCash('cash'), isFalse);
      // It goes back to the server exactly as it came.
      expect(below.wire, _belowWire);
    });

    test('nothing below zero is an empty list', () {
      final below = ClosingBelowZero.parse(const {
        'cash': [],
        'stock': [],
        'scrap': [],
      });
      expect(below.isEmpty, isTrue);
      expect(ClosingBelowZero.none.isEmpty, isTrue);
    });

    test('a list that cannot be shown is never skipped', () {
      for (final bad in <Object?>[
        null,
        const {'cash': []},
        const {
          'cash': [
            {'method': 'cash', 'piastres': '500'},
          ],
          'stock': [],
          'scrap': [],
        },
        const {
          'cash': [],
          'stock': [
            {
              'item_name': 'خواتم',
              'category': 'worked_jewelry',
              'karat': 18,
              'milligrams': '5000',
              'count': '1',
            },
          ],
          'scrap': [],
        },
        const {
          'cash': [],
          'stock': [],
          'scrap': [
            {'karat': 20, 'milligrams': '-1'},
          ],
        },
      ]) {
        expect(
          () => ClosingBelowZero.parse(bad),
          throwsFormatException,
          reason: '$bad',
        );
      }
    });

    test('each line reads in his words, two decimals, the sign in front', () {
      final lines = belowZeroLines(ClosingBelowZero.parse(_belowWire));
      expect(lines, [
        'انستا: \u2066−1,000.00\u2069\u00A0جنيه',
        'خواتم عيار 18: \u2066−5.00\u2069\u00A0جرام',
        'كسر عيار 21: \u2066−3.00\u2069\u00A0جرام',
      ]);
    });

    test('a line below zero by its pieces only shows the pieces', () {
      final lines = belowZeroLines(
        ClosingBelowZero.parse(const {
          'cash': [],
          'stock': [
            {
              'item_name': 'ربع جنيه',
              'category': 'coin',
              'karat': 21,
              'milligrams': '0',
              'count': '-2',
            },
            {
              'item_name': '1.00 جرام',
              'category': 'bullion',
              'karat': 24,
              'milligrams': '-2000',
              'count': '-2',
            },
            {
              'item_name': 'رصيد افتتاحي مجمّع',
              'category': 'worked_jewelry',
              'karat': 21,
              'milligrams': '-1250',
              'count': '0',
            },
          ],
          'scrap': [],
        }),
      );
      expect(lines, [
        'ربع جنيه عيار 21: \u2066−2\u2069\u00A0قطعة',
        'سبائك 1.00 جرام عيار 24: \u2066−2.00\u2069\u00A0جرام',
        'رصيد افتتاحي (بدون صنف) عيار 21: \u2066−1.25\u2069\u00A0جرام',
      ]);
    });
  });

  group('the count after «تخطي»', () {
    final below = ClosingBelowZero.parse(_belowWire);

    test('without «تخطي» a book below zero never matches', () {
      expect(closingObservationsMatch(_count(), _book), isFalse);
    });

    test('what is below zero is left out, the rest equals the book', () {
      expect(closingObservationsMatchSkipping(_count(), _book, below), isTrue);
    });

    test('whatever he typed for a balance below zero is not compared', () {
      expect(
        closingObservationsMatchSkipping(
          _count(instant: '5000', scrap: '700'),
          _book,
          below,
        ),
        isTrue,
      );
    });

    test('a difference in cash that is not below zero still stops it', () {
      expect(
        closingObservationsMatchSkipping(_count(cash: '9900'), _book, below),
        isFalse,
      );
    });

    test('a difference in the stock that is left still stops it', () {
      expect(
        closingObservationsMatchSkipping(_count(others: '3'), _book, below),
        isFalse,
      );
      // A ring found on the shelf is a difference too: the book has none.
      expect(
        closingObservationsMatchSkipping(_count(rings: '1'), _book, below),
        isFalse,
      );
    });

    test('an empty list is the old comparison', () {
      const book = <String, Object?>{
        'cash': {
          'cash': '10000',
          'instant_transfer': '0',
          'wallet': '0',
          'card': '0',
        },
        'stock': [],
        'scrap': [],
      };
      final counted = <String, Object?>{
        'version': 2,
        'cash': book['cash'],
        'stock': const [],
        'scrap': const [],
      };
      expect(
        closingObservationsMatchSkipping(counted, book, ClosingBelowZero.none),
        isTrue,
      );
    });

    test('the buckets he counts are the book without the lines below zero', () {
      expect(stockWithoutBelowZero(_book['stock']! as List, below), [
        {
          'category': 'worked_jewelry',
          'karat': 18,
          'milligrams': '20000',
          'count': '4',
        },
      ]);
    });
  });

  group('the closing screen', () {
    testWidgets('«مراجعة العد» shows the message with each balance', (
      tester,
    ) async {
      final gateway = _Gateway();
      await _pump(tester, gateway);
      await _typeCount(tester);
      await _pressReview(tester);

      expect(find.byKey(const Key('close-below-zero')), findsOneWidget);
      expect(find.text('يوجد رصيد بالسالب'), findsOneWidget);
      for (final line in belowZeroLines(gateway.below!)) {
        expect(find.text(line), findsOneWidget);
      }
      expect(find.widgetWithText(FilledButton, 'تخطي'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'إلغاء'), findsOneWidget);
      // Nothing is sent by showing it.
      expect(gateway.skipped, isEmpty);
      expect(gateway.closeCounts, isEmpty);
    });

    testWidgets('«إلغاء» goes back to the count and sends nothing', (
      tester,
    ) async {
      final gateway = _Gateway();
      await _pump(tester, gateway);
      await _typeCount(tester);
      await _pressReview(tester);
      await tester.tap(find.byKey(const Key('close-below-zero-cancel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('close-below-zero')), findsNothing);
      expect(find.byKey(const Key('close-review')), findsOneWidget);
      expect(find.byKey(const Key('close-confirm')), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('close-cash-cash')))
            .readOnly,
        isFalse,
      );
      expect(gateway.skipped, isEmpty);
      expect(gateway.closeCounts, isEmpty);
    });

    testWidgets('«تخطي» reviews, then the confirmation closes the day', (
      tester,
    ) async {
      final gateway = _Gateway();
      var closed = false;
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  key: const Key('open-close'),
                  onPressed: () async {
                    closed =
                        await Navigator.of(context).push<bool>(
                          MaterialPageRoute(
                            builder: (_) => DailyCloseScreen(
                              gateway: gateway,
                              statusGateway: gateway,
                              userId: 'owner-close',
                              shopId: 'shop-close',
                              day: _day,
                              drafts: MemoryCloseCountDrafts(),
                            ),
                          ),
                        ) ??
                        false;
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open-close')));
      await tester.pumpAndSettle();
      await _typeCount(tester);
      await _pressReview(tester);
      await tester.tap(find.byKey(const Key('close-below-zero-skip')));
      await tester.pumpAndSettle();

      // The existing review, with what stays below zero named on it.
      expect(find.byKey(const Key('close-confirm')), findsOneWidget);
      await _showSkippedReview(tester);
      expect(find.byKey(const Key('close-below-zero-review')), findsOneWidget);
      expect(
        find.text('أرصدة بالسالب تبقى كما هي لليوم التالي'),
        findsOneWidget,
      );
      expect(gateway.skipped, isEmpty);

      await tester.tap(find.byKey(const Key('close-confirm')));
      await tester.pumpAndSettle();
      expect(gateway.skipped, hasLength(1));
      expect(gateway.closeCounts, isEmpty);
      // The list he saw goes back unchanged, with the count he typed.
      expect(gateway.skipped.single.below, _belowWire);
      final counted = gateway.skipped.single.counted;
      expect(counted['version'], 2);
      expect((counted['cash']! as Map)['cash'], '10000');
      // A field he left empty for a balance below zero is sent as zero.
      expect((counted['cash']! as Map)['instant_transfer'], '0');
      expect(counted['scrap'], [
        {'karat': 21, 'milligrams': '0'},
      ]);
      expect(closed, isTrue);
    });

    // Found on the emulator on 2026-11-28: on a phone the count is longer
    // than the screen, «مراجعة العد» is pinned below it, and the error and
    // the review are at the end of the count. Pressed from the top, the
    // button seemed to do nothing.
    group('on a phone, what «مراجعة العد» answers is on screen', () {
      const phone = Size(390, 800);

      void expectOnScreen(WidgetTester tester, Finder what, Key button) {
        expect(what, findsOneWidget);
        final rect = tester.getRect(what);
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(
          rect.bottom,
          lessThanOrEqualTo(tester.getRect(find.byKey(button)).top),
        );
      }

      testWidgets('the error when nothing was typed', (tester) async {
        await _pump(tester, _Gateway(), size: phone);
        await tester.tap(find.byKey(const Key('close-review')));
        await tester.pumpAndSettle();

        expectOnScreen(
          tester,
          find.text('أدخل النقد الفعلي لكل وسيلة.'),
          const Key('close-review'),
        );
      });

      testWidgets('the review after «تخطي»', (tester) async {
        await _pump(tester, _Gateway(), size: phone);
        await _typeCount(tester);
        await _pressReview(tester);
        await tester.tap(find.byKey(const Key('close-below-zero-skip')));
        await tester.pumpAndSettle();

        expectOnScreen(
          tester,
          find.textContaining('تطابق الدفتر'),
          const Key('close-confirm'),
        );
      });
    });

    testWidgets('a difference elsewhere still stops the close after «تخطي»', (
      tester,
    ) async {
      final gateway = _Gateway();
      await _pump(tester, gateway);
      await _typeCount(tester, cash: '99');
      await _pressReview(tester);
      await tester.tap(find.byKey(const Key('close-below-zero-skip')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('close-confirm')), findsNothing);
      expect(
        find.textContaining('في غير الأرصدة التي بالسالب'),
        findsOneWidget,
      );
      expect(gateway.skipped, isEmpty);
    });

    testWidgets('a list that changed is shown again before anything closes', (
      tester,
    ) async {
      final gateway = _Gateway()
        ..skipResult = const FinancialRejected('below_zero_changed');
      await _pump(tester, gateway);
      await _typeCount(tester);
      await _pressReview(tester);
      await tester.tap(find.byKey(const Key('close-below-zero-skip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close-confirm')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('تغيّرت الأرصدة التي بالسالب'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('close-confirm')), findsNothing);
      expect(find.byKey(const Key('close-review')), findsOneWidget);
      // The next review reads the list again.
      final reads = gateway.reads;
      await _pressReview(tester);
      expect(gateway.reads, reads + 1);
      expect(find.byKey(const Key('close-below-zero')), findsOneWidget);
    });

    testWidgets('with nothing below zero there is no message', (tester) async {
      final gateway = _Gateway()..below = ClosingBelowZero.none;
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
      await _pressReview(tester);
      expect(find.byKey(const Key('close-below-zero')), findsNothing);
      expect(find.byKey(const Key('close-confirm')), findsOneWidget);
      await tester.tap(find.byKey(const Key('close-confirm')));
      await tester.pumpAndSettle();
      // The ordinary close, not the one that skips.
      expect(gateway.closeCounts, hasLength(1));
      expect(gateway.skipped, isEmpty);
    });

    testWidgets('a server that cannot name the list keeps the old refusal', (
      tester,
    ) async {
      final gateway = _Gateway()..below = null;
      await _pump(tester, gateway);
      await _typeCount(tester);
      await tester.enterText(
        find.byKey(const Key('close-cash-instant_transfer')),
        '0',
      );
      await tester.enterText(find.byKey(const Key('close-scrap-21')), '0');
      await _pressReview(tester);
      expect(find.byKey(const Key('close-below-zero')), findsNothing);
      expect(find.textContaining('يوجد فرق بين العد الفعلي'), findsOneWidget);
      expect(find.byKey(const Key('close-confirm')), findsNothing);
    });

    for (final (name, theme) in [
      ('light', AppTheme.light()),
      ('dark', AppTheme.dark()),
    ]) {
      testWidgets('the message fits a 320 px phone at a 130 % font ($name)', (
        tester,
      ) async {
        final gateway = _Gateway();
        await _pump(
          tester,
          gateway,
          theme: theme,
          size: const Size(320, 1800),
          textScale: 1.3,
        );
        await _typeCount(tester);
        await _pressReview(tester);
        expect(find.byKey(const Key('close-below-zero')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('close-below-zero-skip')));
        await tester.pumpAndSettle();
        await _showSkippedReview(tester);
        expect(
          find.byKey(const Key('close-below-zero-review')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
