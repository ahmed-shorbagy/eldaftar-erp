// Visual review captures for ADR 0056 decisions 4 and 5 (owner voice note C5):
// the staff form with «تعديل أو مسح العمليات» and the owner's pages, the same
// form for a partner holding «الموظفون والصلاحيات», «بيانات المتجر» for a
// partner, and «المزيد» for a partner given some of the owner's pages. Arabic
// RTL, light and dark, at 320 and 1440 px, and at a 130 % font on 320 px.
// Writes PNGs to build/owner-answers-2026-11-27 (prefix c5-).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/shop_profile/application/shop_profile_gateway.dart';
import 'package:eldafttar/src/features/shop_profile/presentation/shop_profile_screen.dart';
import 'package:eldafttar/src/features/shop_staff/application/shop_staff_gateway.dart';
import 'package:eldafttar/src/features/shop_staff/presentation/shop_staff_screen.dart';
import 'package:eldafttar/src/shell/shop_workspace.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_capture_test.dart' show confirmedLedger;
import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'partner_owner_pages_test.dart' show FakeStaff;

const _shopId = 'a1000000-0000-4000-8000-000000000001';

ShopAccount _shop(String role, Set<ShopPermission> grants) => ShopAccount(
  id: _shopId,
  name: 'متجر الاختبار',
  role: role,
  entitlement: ShopEntitlement.active,
  grants: grants,
);

const _manager = {
  ShopPermission.sale,
  ShopPermission.purchase,
  ShopPermission.staff,
  ShopPermission.customers,
  ShopPermission.tradeChange,
};

const _members = [
  ShopStaffMember(
    userId: 'partner-1',
    role: 'partner',
    displayName: 'الشريك المدير',
    phone: '+201000000003',
    grants: _manager,
  ),
  ShopStaffMember(
    userId: 'b1000000-0000-4000-8000-000000000004',
    role: 'employee',
    displayName: 'موظف البيع',
    phone: '+201000000004',
    grants: {ShopPermission.sale, ShopPermission.tradeChange},
  ),
  ShopStaffMember(
    userId: 'b1000000-0000-4000-8000-000000000005',
    role: 'partner',
    displayName: 'شريك النص بالنص',
    phone: '+201000000005',
    grants: {
      ShopPermission.sale,
      ShopPermission.reports,
      ShopPermission.dayClose,
      ShopPermission.shopProfile,
      ShopPermission.subscription,
    },
  ),
];

class _Ledger extends FakeFinancialGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async =>
      confirmedLedger();
}

class _Profile implements ShopProfileGateway {
  @override
  Future<ShopProfile> getProfile({required String userId}) async =>
      const ShopProfile(
        shopId: _shopId,
        name: 'متجر الاختبار',
        ownerDisplayName: 'صاحب المحل',
        phone: '+201000000001',
      );

  @override
  Future<ShopProfile> updateProfile({
    required String userId,
    required String key,
    required String name,
    required String ownerDisplayName,
    required String phone,
  }) => getProfile(userId: userId);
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
    final file = File('build/owner-answers-2026-11-27/c5-$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
    picture.dispose();
  });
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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final shots = <(double width, Brightness brightness, double scale)>[
    for (final width in [320.0, 1440.0])
      for (final brightness in Brightness.values) (width, brightness, 1.0),
    for (final brightness in Brightness.values) (320.0, brightness, 1.3),
  ];

  for (final (width, brightness, scale) in shots) {
    final suffix =
        '${width.toInt()}-${brightness.name}${scale == 1 ? '' : '-130'}';

    testWidgets(
      'staff form, owner, partner $suffix',
      (tester) async {
        tester.view.physicalSize = Size(width, 2600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final capture = GlobalKey();
        await tester.pumpWidget(
          _host(
            ShopStaffScreen(
              gateway: FakeStaff(_members),
              userId: 'owner-1',
              shopId: _shopId,
              canWrite: () => true,
            ),
            brightness,
            capture,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('شريك'));
        await tester.pumpAndSettle();
        await _capture(tester, capture, 'staff-owner-$suffix');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    testWidgets(
      'staff form, partner manager $suffix',
      (tester) async {
        tester.view.physicalSize = Size(width, 2600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final capture = GlobalKey();
        await tester.pumpWidget(
          _host(
            ShopStaffScreen(
              gateway: FakeStaff(_members),
              userId: 'partner-1',
              shopId: _shopId,
              canWrite: () => true,
              viewer: _shop('partner', _manager),
            ),
            brightness,
            capture,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('شريك'));
        await tester.pumpAndSettle();
        await _capture(tester, capture, 'staff-partner-$suffix');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    testWidgets('profile, partner $suffix', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = GlobalKey();
      await tester.pumpWidget(
        _host(
          ShopProfileScreen(
            gateway: _Profile(),
            userId: 'partner-1',
            canWrite: () => true,
            ownerFieldsLocked: true,
          ),
          brightness,
          capture,
          textScale: scale,
        ),
      );
      await _capture(tester, capture, 'profile-partner-$suffix');
    });

    testWidgets(
      'more, partner with owner pages $suffix',
      (tester) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final capture = GlobalKey();
        final shop = _shop('partner', {
          ShopPermission.sale,
          ShopPermission.dayClose,
          ShopPermission.shopProfile,
          ShopPermission.staff,
          ShopPermission.invoiceMessage,
        });
        WidgetBuilder? page(ShopPermission permission) =>
            shop.hasPermission(permission)
            ? (_) => const Scaffold(body: Text('صفحة'))
            : null;
        await tester.pumpWidget(
          _host(
            ShopWorkspace(
              shop: shop,
              gateway: _Ledger(),
              store: MemoryStore(),
              userId: 'partner-1',
              onSignOut: () async {},
              onToggleTheme: (_) async {},
              closingStaffBuilder: page(ShopPermission.dayClose),
              profileBuilder: page(ShopPermission.shopProfile),
              shopImageBuilder: page(ShopPermission.shopLogo),
              paymentMethodsBuilder: page(ShopPermission.paymentMethods),
              staffBuilder: page(ShopPermission.staff),
              appearanceBuilder: page(ShopPermission.invoiceAppearance),
              messageBuilder: page(ShopPermission.invoiceMessage),
            ),
            brightness,
            capture,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        final more =
            find.byKey(const Key('workspace-nav-4')).evaluate().isNotEmpty
            ? find.byKey(const Key('workspace-nav-4'))
            : find.text('المزيد').last;
        if (more.evaluate().isNotEmpty) {
          await tester.tap(more);
          await tester.pumpAndSettle();
        }
        await _capture(tester, capture, 'more-partner-$suffix');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
