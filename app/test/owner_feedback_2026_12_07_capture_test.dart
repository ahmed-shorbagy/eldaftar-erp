// Captures for the visual review of M1 of the owner's notes of 2026-12-07,
// written to build/owner-feedback-2026-12-07/. Arabic RTL, light and dark,
// at 320, 390 and 1440 px and a 130% font. M3, M4 and M5 add theirs.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/account_removal/domain/account_removal.dart';
import 'package:eldafttar/src/features/account_removal/presentation/account_removal_screen.dart';
import 'package:eldafttar/src/features/audit_trail/domain/audit_trail.dart';
import 'package:eldafttar/src/features/audit_trail/presentation/audit_trail_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/jewelry_items.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/member_count_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/scrap_to_stock_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_item_grid.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/closing_item_grid_view.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_ledger_screen.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/invoice_appearance/application/branded_invoice_pdf.dart';
import 'package:eldafttar/src/features/invoice_appearance/domain/appearance_rules.dart';
import 'package:eldafttar/src/features/invoice_appearance/domain/branded_invoice_document.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_removal_test.dart' show FakeRemoval;
import 'audit_trail_screen_test.dart' show FakeAuditTrailGateway;
import 'batch2_trade_support.dart';
import 'close_day_v4_screen_test.dart' show CloseV4Gateway, closeV4BookCounts;
import 'customer_widget_test.dart' show customerHost;
import 'daily_ledger_widget_test.dart' as ledger;
import 'invoice_message_test.dart';
import 'invoice_message_widget_test.dart' show messageSettings;
import 'member_count_employee_test.dart'
    show LedgerWithMemberCount, MemberFormGateway;

Future<void> _capture(WidgetTester t, String name, {bool settle = true}) async {
  if (settle) {
    await t.pumpAndSettle();
  } else {
    await t.pump(const Duration(milliseconds: 400));
  }
  expect(t.takeException(), isNull);
  final view = t.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await t.runAsync(() async {
    final image = await layer.toImage(Offset.zero & view.size);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/owner-feedback-2026-12-07/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

ThemeData _theme(Brightness brightness) =>
    brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();

void _textScale(WidgetTester t) {
  t.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

List<CatalogDenomination> _bars() => [
  for (final (index, mg) in const [
    100000,
    50000,
    31100,
    20000,
    10000,
    5000,
    2500,
    1000,
    500,
    250,
  ].indexed)
    tradeDenom(
      id: '00000000-0000-4000-8000-00000000000$index',
      label: '${(mg / 1000).toStringAsFixed(2)} جرام',
      nominalMilligrams: BigInt.from(mg),
    ),
];

/// Fails the ledger read while [failing] is set (owner note A3, M2).
class _FlakyLedger extends ledger.ScriptGateway {
  bool failing = false;

  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) {
    if (failing) {
      ledgerCalls++;
      throw const LedgerReadException();
    }
    return super.ledger(callerUserId: callerUserId);
  }
}

/// Answers the scrap-to-stock screen for the M4 captures (owner note A1).
class _ScrapStockGateway
    implements ScrapToStockGateway, OpeningGateway, FinancialGateway {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(
        state: 'open',
        dayId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
        dayVersion: 3,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cairo = await File('assets/fonts/Cairo.ttf').readAsBytes();
    await (FontLoader(
      'Cairo',
    )..addFont(Future.value(ByteData.sublistView(cairo)))).load();
    final sdk = Platform.resolvedExecutable
        .split(RegExp(r'[/\\]bin[/\\]cache[/\\]'))
        .first;
    final icons = await File(
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytes();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(icons)))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      testWidgets('closing grid with weights $w $mode', (t) async {
        _textScale(t);
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final grid = ClosingItemGrid.build(
          bookStock: const [
            {'category': 'worked_jewelry', 'karat': 18, 'count': '2'},
            {'category': 'worked_jewelry', 'karat': 21, 'count': '2'},
            {'category': 'coin', 'karat': 21, 'count': '1'},
          ],
          shopNames: const [],
        );
        Map<String, TextEditingController> controllers() => {
          for (final row in grid.rows)
            for (final karat in row.karats)
              ClosingItemGridView.cellKey(row.name, karat):
                  TextEditingController(),
        };
        final weights = controllers();
        weights[ClosingItemGridView.cellKey(grid.rows.first.name, 21)]!.text =
            '1.10';
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            theme: _theme(brightness),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ClosingItemGridView(
                    grid: grid,
                    counts: controllers(),
                    weights: weights,
                    showWeights: true,
                    onShowWeights: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await _capture(t, 'closing-grid-weights-$w-$mode');
      });
    }

    for (final width in const [320.0, 1440.0]) {
      final w = width.toInt();
      testWidgets('purchase bars: his items, wait, failure $w $mode', (
        t,
      ) async {
        _textScale(t);
        final gateway = Batch2TradeGateway();
        final catalog = Batch2Catalog(denomPage: ReadPage.ready(_bars(), null));
        await pumpTradeScreen(
          t,
          gateway: gateway,
          statusGateway: gateway,
          kind: FinancialKind.purchase,
          catalog: catalog,
          size: Size(width, 900),
          theme: _theme(brightness),
        );
        await chooseTradeItem(t, 'سبائك');
        await _capture(t, 'purchase-bars-his-items-$w-$mode');
        await t.tap(find.byTooltip('إغلاق'));
        await t.pumpAndSettle();
        catalog.nominalFailures = 100;
        await chooseTradeItem(t, 'سبائك');
        await _capture(t, 'purchase-bars-read-failed-$w-$mode');
      });
    }

    testWidgets('purchase: three coins, one sheet 390 $mode', (t) async {
      _textScale(t);
      final gateway = Batch2TradeGateway();
      await pumpTradeScreen(
        t,
        gateway: gateway,
        statusGateway: gateway,
        kind: FinancialKind.purchase,
        theme: _theme(brightness),
      );
      await chooseTradeItem(t, 'جنيهات');
      for (final index in const [0, 1, 2]) {
        await t.ensureVisible(find.byKey(Key('nominal-select-$index')));
        await t.tap(find.byKey(Key('nominal-select-$index')));
        await t.pumpAndSettle();
      }
      await t.tap(find.byKey(const Key('nominal-apply')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('purchase-stock-line-2')));
      await _capture(t, 'purchase-coins-one-sheet-390-$mode');
    });
  }

  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      testWidgets('ledger kept after a failed read $w $mode', (t) async {
        _textScale(t);
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final gateway = _FlakyLedger()..ledgerView = ledger.confirmedLedger();
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: _theme(brightness),
            home: DailyLedgerScreen(
              shop: ledger.shop(ShopEntitlement.active),
              gateway: gateway,
              store: ledger.MemoryStore(),
              userId: ledger.user,
            ),
          ),
        );
        await t.pumpAndSettle();
        gateway.failing = true;
        await t.pump(const Duration(minutes: 1));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('ledger-refresh-notice')), findsOneWidget);
        await _capture(t, 'ledger-refresh-notice-$w-$mode');
        gateway.failing = false;
        await t.pump(const Duration(seconds: 10));
        await t.pumpAndSettle();
      });
    }
  }

  // M3, «تقفيل اليومية»: the close page with the employees, the 14/22 switch
  // and «تخطي وتقفيل اليوم»; the review with a scale difference; the
  // employee's form and the notice on his ledger.
  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      Future<void> closePage(WidgetTester t, CloseV4Gateway gateway) async {
        _textScale(t);
        t.view.physicalSize = Size(width, 2400);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            theme: _theme(brightness),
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
                  counts: closeV4BookCounts(),
                ),
                drafts: MemoryCloseCountDrafts(),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      testWidgets('close page: employees, 14/22, skip $w $mode', (t) async {
        final gateway = CloseV4Gateway();
        await closePage(t, gateway);
        await t.tap(find.byKey(const Key('close-second-table')));
        await t.pumpAndSettle();
        await _capture(t, 'm3-close-page-$w-$mode');
      });

      testWidgets('close review: a scale difference accepted $w $mode', (
        t,
      ) async {
        final gateway = CloseV4Gateway();
        await closePage(t, gateway);
        await t.enterText(find.byKey(const Key('close-cash-cash')), '100');
        for (final method in const ['instant_transfer', 'wallet', 'card']) {
          await t.enterText(find.byKey(Key('close-cash-$method')), '0');
        }
        final rings = jewelryBuiltIns.indexOf('خواتم');
        final earrings = jewelryBuiltIns.indexOf('حلقان');
        final bars = jewelryBuiltIns.length;
        await t.enterText(find.byKey(Key('close-count-$rings-18')), '1');
        await t.enterText(find.byKey(Key('close-count-$earrings-18')), '1');
        await t.enterText(find.byKey(Key('close-count-$bars-24')), '1');
        await t.enterText(find.byKey(Key('close-count-${bars + 1}-24')), '1');
        await t.enterText(find.byKey(const Key('close-scrap-21')), '5.00');
        await t.ensureVisible(find.byKey(const Key('close-weights-toggle')));
        await t.tap(find.byKey(const Key('close-weights-toggle')));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(Key('close-weight-$rings-18')), '1.15');
        await t.ensureVisible(find.byKey(const Key('close-review')));
        await t.tap(find.byKey(const Key('close-review')));
        await t.pumpAndSettle();
        await t.ensureVisible(
          find.byKey(const Key('close-accepted-differences')),
        );
        await _capture(t, 'm3-close-review-tolerance-$w-$mode');
      });

      testWidgets('close: «تخطي وتقفيل اليوم» asks $w $mode', (t) async {
        final gateway = CloseV4Gateway();
        await closePage(t, gateway);
        await t.tap(find.byKey(const Key('close-skip')));
        await t.pumpAndSettle();
        await _capture(t, 'm3-close-skip-ask-$w-$mode');
      });

      testWidgets('employee count form $w $mode', (t) async {
        _textScale(t);
        t.view.physicalSize = Size(width, 1600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final gateway = MemberFormGateway();
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            theme: _theme(brightness),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: MemberCountScreen(
                gateway: gateway,
                userId: 'employee-a',
                form: gateway.form!,
              ),
            ),
          ),
        );
        await _capture(t, 'm3-employee-form-$w-$mode');
      });

      testWidgets('employee ledger notice $w $mode', (t) async {
        _textScale(t);
        t.view.physicalSize = Size(width, 1400);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final gateway = LedgerWithMemberCount()
          ..ledgerView = ledger.confirmedLedger();
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: _theme(brightness),
            home: DailyLedgerScreen(
              shop: const ShopAccount(
                id: ledger.shopId,
                name: 'متجر تجريبي',
                role: 'employee',
                entitlement: ShopEntitlement.active,
              ),
              gateway: gateway,
              store: ledger.MemoryStore(),
              userId: ledger.user,
              newKey: () => '99999999-9999-4999-8999-999999999999',
            ),
          ),
        );
        await _capture(t, 'm3-employee-notice-$w-$mode');
      });
    }
  }

  // M4: «كسر» in a sale (B1) and scrap into his own bars (A1).
  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      testWidgets('m4 sale with a scrap line $w $mode', (t) async {
        _textScale(t);
        final gateway = Batch2TradeGateway();
        await pumpTradeScreen(
          t,
          gateway: gateway,
          statusGateway: gateway,
          kind: FinancialKind.sale,
          size: Size(width, 900),
          theme: _theme(brightness),
        );
        await _capture(t, 'm4-sale-scrap-tile-$w-$mode');
        await chooseTradeItem(t, 'كسر');
        await enterTradeField(t, const Key('trade-grams-0'), '3.00');
        await _capture(t, 'm4-sale-scrap-line-$w-$mode');
      });

      testWidgets('m4 scrap into his bars $w $mode', (t) async {
        _textScale(t);
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final gateway = _ScrapStockGateway();
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: _theme(brightness),
            home: ScrapToStockScreen(
              gateway: gateway,
              statusGateway: gateway,
              dayGateway: gateway,
              userId: 'owner-1',
              shopId: 'shop-1',
              scrap: const [
                LedgerScrapLine(
                  karat: 24,
                  labelAr: 'كسر عيار 24',
                  milligrams: '120000',
                  grams: '120.000',
                ),
              ],
              catalog: Batch2Catalog(denomPage: ReadPage.ready(_bars(), null)),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('scrap-stock-item-سبائك')));
        await t.pumpAndSettle();
        // The 50.00 bar is the ninth lightest of the ten.
        for (final (index, count) in const [(8, '2')]) {
          await t.ensureVisible(find.byKey(Key('nominal-select-$index')));
          await t.tap(find.byKey(Key('nominal-select-$index')));
          await t.pumpAndSettle();
          await t.enterText(find.byKey(Key('nominal-count-$index')), count);
          await t.pumpAndSettle();
        }
        await _capture(t, 'm4-scrap-stock-picker-$w-$mode');
        await t.tap(find.byKey(const Key('nominal-apply')));
        await t.pumpAndSettle();
        await _capture(t, 'm4-scrap-stock-lines-$w-$mode');
        await t.ensureVisible(find.byKey(const Key('scrap-stock-review')));
        await t.tap(find.byKey(const Key('scrap-stock-review')));
        await t.pumpAndSettle();
        expect(
          find.textContaining('يتبقى من الكسر: 20.00 جرام'),
          findsOneWidget,
        );
        await _capture(t, 'm4-scrap-stock-review-$w-$mode');
      });
    }
  }

  // M5: the invoice without the weight box and the copy line (B8), as a
  // phone shows it, and the message page with his two fields first.
  test('m5 invoice of each style', () async {
    for (final template in InvoiceTemplate.values) {
      final pdf = await buildBrandedInvoicePdf(
        BrandedInvoiceDocument.fromConfirmed(
          source: {
            'operation_id': 'a1333333-3333-4333-8333-333333333333',
            'kind': 'sale',
            'shop_name': 'متجر المعاينة',
            'shop_sequence': '44',
            'actor_display_name': 'بائع المعاينة',
            'time_zone': 'Africa/Cairo',
            'occurred_at': '2026-12-07T08:00:00.000000Z',
            'occurred_at_shop': '2026-12-07T10:00:00',
            'payload': {
              'total_piastres': '1250000',
              'customer_name': 'طرف معاينة',
              'description': '',
              'note': '',
              'items': [
                {
                  'item_name': 'خواتم',
                  'category': 'worked_jewelry',
                  'karat': 21,
                  'milligrams': '5000',
                  'count': '1',
                  'line_price_piastres': null,
                },
                {
                  'item_name': 'كسر عيار 21',
                  'category': 'scrap',
                  'karat': 21,
                  'milligrams': '3000',
                  'count': null,
                  'line_price_piastres': null,
                },
              ],
              'tenders': [
                {'method': 'cash', 'piastres': '1250000'},
              ],
            },
          },
          edition: 1,
          contentSha256: 'ab' * 32,
          appearanceRevision: 1,
          template: template,
          accent: InvoiceAccent.brown,
          renderVersion: template == InvoiceTemplate.dark ? 2 : 1,
          copyCreatedAtUtc: '2026-12-07T08:00:00.000000Z',
          copyCreatedAtShop: '2026-12-07T10:00:00',
        ),
      );
      final dir = Directory('build/owner-feedback-2026-12-07');
      await dir.create(recursive: true);
      final path = '${dir.path}/m5-invoice-${template.wire}.pdf';
      await File(path).writeAsBytes(pdf);
      // About the width of a phone screenshot (1080 px).
      final python = await Process.run('python', [
        '-c',
        'import sys\nimport pypdfium2 as pdfium\n'
            'page = pdfium.PdfDocument(sys.argv[1])[0]\n'
            'page.render(scale=1080 / page.get_width()).to_pil()'
            '.save(sys.argv[2])',
        path,
        path.replaceFirst('.pdf', '.png'),
      ]);
      expect(python.exitCode, 0, reason: '${python.stderr}');
    }
  });

  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      testWidgets('m5 message page $w $mode', (t) async {
        t.view.physicalSize = Size(width, 1100);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final g = MessageFake()
          ..revision = 1
          ..template = 'أهلاً {customer_name}، يسعدنا التعامل مع {shop_name}.';
        await t.pumpWidget(
          customerHost(
            messageSettings(g, MessageLocker()),
            brightness: brightness,
            scale: 1.3,
          ),
        );
        await t.pumpAndSettle();
        await _capture(t, 'm5-message-page-$w-$mode');
      });
    }
  }

  // M6, owner note B3.1: each entry says what was done.
  AuditTrailEntry auditEntry(String id, String label, String? detail) =>
      AuditTrailEntry(
        id: id,
        action: 'sale_confirmed',
        actionLabel: label,
        family: AuditTrailFamily.post,
        actorUserId: 'actor',
        actorDisplayName: 'موظف البيع',
        createdAt: DateTime.utc(2026, 12, 7, 10),
        createdAtShop: '2026-12-07 12:00:00',
        operationId: 'a4500000-0000-4000-8000-00000000000$id',
        shopSequence: id,
        businessDate: '2026-12-07',
        summary: 'تسلسل $id · 2026-12-07',
        detail: detail,
      );
  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      testWidgets('m6 audit trail detail $w $mode', (t) async {
        t.view.physicalSize = Size(width, 1600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        _textScale(t);
        final gateway = FakeAuditTrailGateway(
          first: [
            auditEntry(
              '1',
              'بيع',
              'سلاسل عيار 21 · 24.75 جم · 3 قطع · الإجمالي 85,000 · نقدي 85,000',
            ),
            auditEntry(
              '2',
              'تعديل عملية',
              'كان: خواتم عيار 21 · 5.00 جم · قطعة · الإجمالي 8,000 · نقدي 8,000'
                  ' · وصار: خواتم عيار 21 · 4.50 جم · قطعة · الإجمالي 7,200'
                  ' · نقدي 7,200',
            ),
            auditEntry(
              '3',
              'تحويل كسر إلى مخزون',
              'من كسر عيار 24 100.00 جم · إلى سبيكة 50 · 100.00 جم · قطعتان',
            ),
            auditEntry('4', 'ملاحظة يومية', null),
          ],
        );
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: _theme(brightness),
            home: AuditTrailScreen(gateway: gateway),
          ),
        );
        await _capture(t, 'm6-audit-detail-$w-$mode');
      });
    }
  }
  // M8, owner notes A2.1–A2.3: the owner's request pages.
  for (final brightness in Brightness.values) {
    final mode = brightness.name;
    for (final width in const [320.0, 390.0, 1440.0]) {
      final w = width.toInt();
      for (final (name, kind, current) in [
        (
          'delete-rejected',
          AccountRemovalKind.delete,
          AccountRemovalStatus.rejected,
        ),
        ('reset-page', AccountRemovalKind.reset, null),
        (
          'reset-pending',
          AccountRemovalKind.reset,
          AccountRemovalStatus.pending,
        ),
      ]) {
        testWidgets('m8 $name $w $mode', (t) async {
          t.view.physicalSize = Size(width, 1300);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          _textScale(t);
          final gateway = FakeRemoval(
            current: current == null
                ? null
                : AccountRemovalRequest(
                    id: 'c1000000-0000-4000-8000-000000000001',
                    kind: kind,
                    status: current,
                    requestedAt: DateTime.utc(2026, 12, 7, 8, 30),
                    decidedAt: current == AccountRemovalStatus.rejected
                        ? DateTime.utc(2026, 12, 7, 9)
                        : null,
                    rejectReason: current == AccountRemovalStatus.rejected
                        ? 'يوجد اشتراك مدفوع لم ينتهِ بعد'
                        : null,
                  ),
          );
          await t.pumpWidget(
            MaterialApp(
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: _theme(brightness),
              home: AccountRemovalScreen(
                kind: kind,
                gateway: gateway,
                timeZone: 'Africa/Cairo',
              ),
            ),
          );
          await _capture(
            t,
            'm8-$name-$w-$mode',
            settle: current != AccountRemovalStatus.pending,
          );
        });
      }
    }
  }
}
