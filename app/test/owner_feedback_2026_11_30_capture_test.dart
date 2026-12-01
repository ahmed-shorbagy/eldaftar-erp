// Captures for the visual review of the owner's notes of 2026-11-30, written
// to build/owner-feedback-2026-11-30/. Arabic RTL, light and dark.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_ledger/application/invoice_whatsapp_share.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_ledger_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/invoice_pdf_share_dialog.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';
import 'customer_fixtures.dart';
import 'customer_saved_number_test.dart' show savedPhones;
import 'customer_statistics_fixtures.dart';
import 'customer_widget_test.dart' show customerHost, customerScreen, size;
import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'invoice_whatsapp_share_test.dart'
    show
        FakeLauncher,
        FakeWhatsapp,
        MessageShareGateway,
        ShareCall,
        shareOperationId;
import 'ledger_header_today_test.dart' show OldOpenDayGateway;
import 'meeting_ui_completion_test.dart' show completionShop, completionUser;
import 'repair_command_flow_test.dart' show MemoryLocker;

Future<void> _capture(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  final view = t.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await t.runAsync(() async {
    final image = await layer.toImage(Offset.zero & view.size);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/owner-feedback-2026-11-30/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Widget _app(Widget home, Brightness brightness) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: AppTheme.light(),
  darkTheme: AppTheme.dark(),
  themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  home: home,
);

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
    for (final width in [320.0, 390.0, 1440.0]) {
      final suffix = '${width.toInt()}-${brightness.name}';

      testWidgets('customer card: name, number and group pill $suffix', (
        t,
      ) async {
        size(t, width: width);
        final g = FakeCustomers()
          ..row = {
            ...statisticsCustomerJson(),
            'display_name': 'Nour',
            'in_whatsapp_group': false,
            'phones': savedPhones('saved'),
          };
        await t.pumpWidget(
          customerHost(
            customerScreen(g, MemoryLocker()),
            brightness: brightness,
          ),
        );
        await _capture(t, 'customers-not-in-group-$suffix');
        await t.tap(
          find.byKey(const Key('customer-whatsapp-group-$customerId')),
        );
        await _capture(t, 'customers-in-group-$suffix');
      });
    }

    testWidgets('ledger header shows today ${brightness.name}', (t) async {
      size(t);
      await t.pumpWidget(
        _app(
          Directionality(
            textDirection: TextDirection.rtl,
            child: DailyLedgerScreen(
              shop: const ShopAccount(
                id: 'shop-1',
                name: 'متجر تجريبي',
                role: 'owner',
                entitlement: ShopEntitlement.active,
              ),
              gateway: OldOpenDayGateway(),
              store: MemoryStore(),
              userId: 'owner-1',
            ),
          ),
          brightness,
        ),
      );
      await _capture(t, 'ledger-header-${brightness.name}');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('invoice dialog: PDF then message ${brightness.name}', (
      t,
    ) async {
      size(t);
      final messages = FakeLauncher();
      await t.pumpWidget(
        _app(
          Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: InvoicePdfShareDialog(
                gateway: MessageShareGateway(),
                userId: completionUser,
                shopId: completionShop,
                operationId: shareOperationId,
                canRead: () => true,
                canWrite: () => true,
                whatsapp: FakeWhatsapp(<ShareCall>[]),
                messageLauncher: messages,
              ),
            ),
          ),
          brightness,
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('invoice-whatsapp-pdf')));
      await _capture(t, 'invoice-dialog-pdf-sent-${brightness.name}');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _capture(t, 'invoice-dialog-message-open-${brightness.name}');
      expect(messages.opened, hasLength(1));
    });

    testWidgets('purchase: a bar that is not kept ${brightness.name}', (
      t,
    ) async {
      final gateway = Batch2TradeGateway();
      await pumpTradeScreen(
        t,
        gateway: gateway,
        statusGateway: gateway,
        kind: FinancialKind.purchase,
        theme: brightness == Brightness.dark
            ? AppTheme.dark()
            : AppTheme.light(),
      );
      await chooseTradeItem(t, 'سبائك');
      await t.tap(find.byKey(const Key('nominal-select-0')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('nominal-apply')));
      await _capture(t, 'purchase-bar-question-${brightness.name}');
      await bookPurchaseAsScrap(t);
      await _capture(t, 'purchase-bar-as-scrap-${brightness.name}');
    });
  }

  test('the share interface is still the one the dialog uses', () {
    expect(WhatsappShareResult.values, hasLength(4));
  });
}
