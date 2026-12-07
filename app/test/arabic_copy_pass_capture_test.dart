// Captures for the Arabic copy pass of 2026-12-07, written to
// build/arabic-copy-pass-2026-12-07/. The screens whose texts changed most,
// in Arabic RTL, light and dark, at 320 and 390 px and a 130% font. A text
// that no longer fits fails the test with an overflow.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_ledger/application/close_count_drafts.dart';
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_close_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_ledger_screen.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'customer_widget_test.dart' show customerHost;
import 'daily_ledger_widget_test.dart' as fixtures;
import 'debt_widget_test.dart' show shopId, userId;
import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'invoice_message_test.dart';
import 'invoice_message_widget_test.dart' show messageSettings;

const _key = 'd3000000-0000-4000-8000-000000000909';

Future<void> _capture(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  final view = t.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await t.runAsync(() async {
    final image = await layer.toImage(Offset.zero & view.size);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/arabic-copy-pass-2026-12-07/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Widget _app(Widget home, Brightness brightness) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: child!,
  ),
  home: home,
);

class _Ledger extends FakeFinancialGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async =>
      fixtures.confirmedLedger();

  @override
  Future<StatusResult> status({
    required String callerUserId,
    required String idempotencyKey,
  }) async => const StatusAbsent();
}

/// Counts kept on this phone from an earlier visit, for any day.
final class _Kept implements CloseCountDrafts {
  @override
  Future<Map<String, String>?> read(DraftScope scope) async => {
    'cash:cash': '75',
  };

  @override
  Future<void> write(DraftScope scope, Map<String, String> fields) async {}

  @override
  Future<void> clear(DraftScope scope) async {}
}

const _day = FinancialDayState(
  state: 'open',
  dayId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  businessDate: '2026-11-11',
  dayVersion: 3,
  counts: {
    'cash': {
      'cash': '100',
      'instant_transfer': '0',
      'wallet': '0',
      'card': '0',
    },
    'stock': [],
    'scrap': [],
  },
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
    final mode = brightness.name;
    for (final width in const [320.0, 390.0]) {
      final w = width.toInt();

      void size(WidgetTester t, double height) {
        t.view.physicalSize = Size(width, height);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
      }

      testWidgets('ledger: a «النوتة» entry not yet confirmed $w $mode', (
        t,
      ) async {
        size(t, 900);
        await const PendingFinancialCommands().save(
          userId,
          shopId,
          PendingFinancialCommand(
            key: _key,
            kind: 'debt_declare',
            body: {
              'p_idempotency_key': _key,
              'p_payload': {
                'version': 1,
                'kind': 'debt_declare',
                'direction': 'shop_owes',
                'unit': 'money',
                'karat': null,
                'amount': '1500',
                'party_name': 'طرف',
                'contact_phone': '',
                'reason': 'سبب',
                'external_reference': null,
              },
            },
          ),
        );
        await t.pumpWidget(
          _app(
            DailyLedgerScreen(
              shop: const ShopAccount(
                id: shopId,
                name: 'متجر اختبار',
                role: 'owner',
                entitlement: ShopEntitlement.active,
              ),
              gateway: _Ledger(),
              store: fixtures.MemoryStore(),
              userId: userId,
              onOpenDebts: () async {},
            ),
            brightness,
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text('عملية في النوتة بانتظار تأكيد الحفظ'),
          findsOneWidget,
        );
        expect(find.text('متابعة النوتة'), findsOneWidget);
        await _capture(t, 'ledger-pending-debt-$w-$mode');
      });

      testWidgets('close: counts kept on this phone $w $mode', (t) async {
        size(t, 900);
        await t.pumpWidget(
          _app(
            DailyCloseScreen(
              gateway: FakeFinancialGateway(),
              statusGateway: FakeFinancialGateway(),
              userId: 'owner-close',
              shopId: 'shop-close',
              day: _day,
              drafts: _Kept(),
            ),
            brightness,
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text('استُعيدت الأعداد المحفوظة على هذا الجهاز'),
          findsOneWidget,
        );
        expect(find.text('مسح الأعداد'), findsOneWidget);
        await _capture(t, 'close-counts-kept-$w-$mode');
      });

      testWidgets('message page: what is saved now $w $mode', (t) async {
        size(t, 1100);
        final g = MessageFake()
          ..revision = 2
          ..template = 'أهلاً {customer_name}، يسعدنا التعامل مع {shop_name}.';
        await t.pumpWidget(
          customerHost(
            messageSettings(g, MessageLocker()),
            brightness: brightness,
            scale: 1.3,
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('المحفوظ الآن: نص مخصص'), findsOneWidget);
        expect(find.textContaining('المراجعة'), findsNothing);
        await _capture(t, 'message-saved-now-$w-$mode');
      });
    }
  }
}
