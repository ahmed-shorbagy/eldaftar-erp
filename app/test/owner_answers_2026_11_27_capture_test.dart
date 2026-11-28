// Visual review captures for the owner's answers of 2026-11-27 (ADR 0056):
// the message before a day closes with a balance below zero, on the owner's
// closing screen, and «تسديد» on a trader's account. Arabic RTL, light and
// dark, at 320 and 1440 px, and at a 130 % font on the phone width.
// Writes PNGs to build/owner-answers-2026-11-27.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_below_zero.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_payment_form.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'inventory_widget_test.dart'
    show
        MemoryLocker,
        QuietInventory,
        QuietOpening,
        day,
        operationId,
        shopId,
        userId;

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
    {
      'item_name': 'ربع جنيه',
      'category': 'coin',
      'karat': 21,
      'milligrams': '0',
      'count': '-2',
    },
  ],
  'scrap': [
    {'karat': 21, 'milligrams': '-3000'},
  ],
};

const _closingDay = FinancialDayState(
  state: 'open',
  dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  businessDate: '2026-11-27',
  dayVersion: 7,
  counts: {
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
  },
);

class _CloseGateway extends FakeFinancialGateway
    implements ClosingObservationGateway, ClosingBelowZeroGateway {
  @override
  Future<ClosingBelowZero?> closingBelowZero({
    required String callerUserId,
  }) async => ClosingBelowZero.parse(_belowWire);

  @override
  Future<FinancialCommandResult> closeDaySkipping({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
    required Map<String, Object?> belowZero,
  }) async => throw StateError('a capture never closes a day');

  @override
  Future<FinancialCommandResult> closeFromStaffCountSkipping({
    required String userId,
    required String key,
    required String taskId,
    required Map<String, Object?> cash,
    required Map<String, Object?> belowZero,
  }) async => throw StateError('a capture never closes a day');
}

TraderDetail _trader() => TraderDetail(
  id: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  displayName: 'الحاج حسين',
  phone: '',
  note: '',
  active: true,
  createdAt: '2026-11-27T08:00:00Z',
  originalHeldMilligrams: BigInt.zero,
  currentHeldMilligrams: BigInt.zero,
  pendingReceiptCount: BigInt.zero,
  cashPayableRemainingPiastres: BigInt.from(100000),
  goldRemaining: [
    TraderGoldBalance(
      karat: 21,
      initialMilligrams: BigInt.from(100000),
      remainingMilligrams: BigInt.from(100000),
    ),
  ],
  buckets: const [],
);

Widget _host(
  Widget child,
  Brightness brightness,
  GlobalKey capture, {
  double textScale = 1,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: brightness == Brightness.light ? AppTheme.light() : AppTheme.dark(),
  home: child,
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: RepaintBoundary(key: capture, child: page),
  ),
);

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: name);
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final picture = await boundary.toImage();
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/owner-answers-2026-11-27/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
    picture.dispose();
  });
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = await File('assets/fonts/Cairo.ttf').readAsBytes();
    await (FontLoader(
      'Cairo',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
    final sdkRoot = Platform.resolvedExecutable
        .split(RegExp(r'[/\\]bin[/\\]cache[/\\]'))
        .first;
    final icons = await File(
      '$sdkRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytes();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(icons)))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  final shots = <(double width, Brightness brightness, double scale)>[
    for (final width in [320.0, 1440.0])
      for (final brightness in Brightness.values) (width, brightness, 1.0),
    for (final brightness in Brightness.values) (320.0, brightness, 1.3),
  ];

  for (final (width, brightness, scale) in shots) {
    final suffix =
        '${width.toInt()}-${brightness.name}${scale == 1 ? '' : '-130'}';

    testWidgets('closing below zero $suffix', (tester) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = GlobalKey();
      final gateway = _CloseGateway();
      await tester.pumpWidget(
        _host(
          DailyCloseScreen(
            gateway: gateway,
            statusGateway: gateway,
            userId: 'owner-close',
            shopId: 'shop-close',
            day: _closingDay,
            drafts: MemoryCloseCountDrafts(),
          ),
          brightness,
          capture,
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('close-cash-cash')), '100');
      await tester.enterText(find.byKey(const Key('close-cash-wallet')), '0');
      await tester.enterText(find.byKey(const Key('close-cash-card')), '0');
      await tester.ensureVisible(find.byKey(const Key('close-count-0-18')));
      await tester.enterText(find.byKey(const Key('close-count-0-18')), '4');
      await _tap(tester, const Key('close-review'));
      expect(find.byKey(const Key('close-below-zero')), findsOneWidget);
      await _capture(tester, capture, 'close-message-$suffix');
      await tester.tap(find.byKey(const Key('close-below-zero-skip')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('close-below-zero-review')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _capture(tester, capture, 'close-review-$suffix');
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets('trader payment $suffix', (tester) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = GlobalKey();
      final flow = InventoryCommandFlow(
        gateway: QuietInventory(
          (PendingFinancialCommand command) async =>
              const FinancialCommitted(operationId, replayed: false),
        ),
        statusGateway: QuietOpening(),
        store: MemoryLocker(),
      );
      await tester.pumpWidget(
        _host(
          TraderPaymentForm(
            scope: InventoryFormScope(
              flow: flow,
              userId: userId,
              shopId: shopId,
              readOnly: false,
              day: day,
              reloadDay: () async => day,
            ),
            trader: _trader(),
            itemNames: const ['أقفال'],
          ),
          brightness,
          capture,
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await _capture(tester, capture, 'pay-empty-$suffix');
      await tester.enterText(find.byKey(const Key('pay-scrap-21')), '30');
      await tester.ensureVisible(find.byKey(const Key('pay-item-type-0')));
      await tester.tap(find.byKey(const Key('pay-item-type-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خواتم').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('pay-item-grams-0-21')),
        '20',
      );
      await tester.enterText(find.byKey(const Key('pay-item-count-0-21')), '4');
      await tester.ensureVisible(
        find.byKey(const Key('pay-cash-instant_transfer')),
      );
      await tester.enterText(
        find.byKey(const Key('pay-cash-instant_transfer')),
        '400',
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('pay-item-type-0')));
      await _capture(tester, capture, 'pay-filled-$suffix');
      await _tap(tester, const Key('command-review'));
      await tester.ensureVisible(find.byKey(const Key('quick-review')));
      await _capture(tester, capture, 'pay-review-$suffix');
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
