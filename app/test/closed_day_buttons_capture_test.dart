// Visual review captures for the three buttons of «الجرد الفوري» on a closed
// day (ADR 0056 decision 8): the page with its notice, and a change reviewed
// before the new day opens. Arabic RTL, light and dark, at 320 and 1440 px,
// and at a 130 % font on the phone width.
// Writes PNGs to build/owner-answers-2026-11-27.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_widget_test.dart'
    show
        MemoryLocker,
        QuietInventory,
        QuietOpening,
        operationId,
        shopId,
        userId;

class _ClosedDay implements FinancialGateway, InventoryDayOpener {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(state: 'closed');

  @override
  Future<FinancialCommandResult> openDayForInventory({
    required String callerUserId,
    required String idempotencyKey,
  }) async => throw StateError('a capture never opens a day');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

Future<void> _choose(WidgetTester tester, Key field, String option) async {
  await tester.ensureVisible(find.byKey(field));
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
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

    testWidgets('closed day buttons $suffix', (tester) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = GlobalKey();
      await tester.pumpWidget(
        _host(
          InventoryScreen(
            gateway: QuietInventory(
              (_) async =>
                  const FinancialCommitted(operationId, replayed: false),
            ),
            statusGateway: QuietOpening(),
            dayGateway: _ClosedDay(),
            userId: userId,
            shopId: shopId,
            shopName: 'متجر',
            readOnly: false,
            store: MemoryLocker(),
          ),
          brightness,
          capture,
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inventory-quick-actions')), findsOneWidget);
      await _capture(tester, capture, 'closed-day-page-$suffix');

      await tester.ensureVisible(
        find.byKey(const Key('inventory-cash-adjust')),
      );
      await tester.tap(find.byKey(const Key('inventory-cash-adjust')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('command-opens-day')), findsOneWidget);
      await _choose(tester, const Key('cash-operation'), 'إضافة');
      await _choose(tester, const Key('cash-method'), 'انستا');
      await tester.enterText(find.byKey(const Key('cash-amount')), '2500');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('command-review')));
      await tester.tap(find.byKey(const Key('command-review')));
      await tester.pumpAndSettle();
      await _capture(tester, capture, 'closed-day-review-$suffix');
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
