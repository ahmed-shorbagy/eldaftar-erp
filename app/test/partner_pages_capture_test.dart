// Visual review captures for a partner's pages (ADR 0055): the staff form
// with «الصفحات», «المزيد» for a partner with some pages, and «ملاحظات اليوم»
// for a partner (no images). Arabic RTL, light and dark, 320 px at 130% and
// 1440 px. Writes PNGs to tmp/partner-pages.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_notes/presentation/daily_notes_screen.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/shop_staff/application/shop_staff_gateway.dart';
import 'package:eldafttar/src/features/shop_staff/presentation/shop_staff_screen.dart';
import 'package:eldafttar/src/shell/shop_workspace.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'daily_notes_widget_test.dart'
    show MemoryDrafts, MemoryFiles, NoteScript, ScriptImages;
import 'owner_feedback_ledger_review_test.dart' show ReviewGateway;

class _Staff implements ShopStaffGateway {
  @override
  Future<ShopStaffDirectory> listStaff({
    required String userId,
    required String shopId,
  }) async => ShopStaffDirectory(
    shopId: shopId,
    members: const [
      ShopStaffMember(
        userId: 'b1000000-0000-4000-8000-000000000001',
        role: 'partner',
        displayName: 'محمود الشريك',
        phone: '+201000000001',
        grants: {
          ShopPermission.sale,
          ShopPermission.purchase,
          ShopPermission.traders,
          ShopPermission.debts,
        },
      ),
      ShopStaffMember(
        userId: 'b1000000-0000-4000-8000-000000000002',
        role: 'employee',
        displayName: 'سامي',
        grants: {ShopPermission.sale},
      ),
    ],
  );

  @override
  Future<String> createStaff({
    required String userId,
    required String key,
    required String name,
    required String phone,
    required String password,
    required String role,
    required Set<ShopPermission> grants,
  }) async => 'b1000000-0000-4000-8000-000000000009';

  @override
  Future<void> setGrants({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> grants,
  }) async {}

  @override
  Future<void> setPages({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> pages,
  }) async {}

  @override
  Future<void> revokeStaff({
    required String userId,
    required String key,
    required String memberUserId,
  }) async {}
}

const _partner = ShopAccount(
  id: 'shop-1',
  name: 'متجر تجريبي',
  role: 'partner',
  entitlement: ShopEntitlement.active,
  grants: {
    ShopPermission.sale,
    ShopPermission.purchase,
    ShopPermission.traders,
    ShopPermission.debts,
    ShopPermission.auditTrail,
  },
);

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: name);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('partner-pages-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('../tmp/partner-pages/$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required double width,
  required bool dark,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = Size(width, width < 400 ? 1400 : 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const Key('partner-pages-capture'),
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(width < 400 ? 1.3 : 1)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  for (final width in [320.0, 1440.0]) {
    for (final dark in [false, true]) {
      final label = '${dark ? 'dark' : 'light'}-${width.toInt()}';

      testWidgets('staff form for a partner $label', (tester) async {
        await _pump(
          tester,
          ShopStaffScreen(
            gateway: _Staff(),
            userId: 'owner-1',
            shopId: 'shop-1',
            canWrite: () => true,
          ),
          width: width,
          dark: dark,
        );
        await tester.tap(find.text('شريك'));
        await tester.pumpAndSettle();
        await _capture(tester, 'staff-form-$label');
        await tester.scrollUntilVisible(
          find.text('محمود الشريك'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await _capture(tester, 'staff-list-$label');
        await tester.tap(find.byTooltip('الصلاحيات').first);
        await _capture(tester, 'staff-dialog-$label');
      });

      testWidgets('المزيد for a partner $label', (tester) async {
        await _pump(
          tester,
          ShopWorkspace(
            shop: _partner,
            gateway: ReviewGateway(),
            store: MemoryStore(),
            userId: 'partner-1',
            onSignOut: () async {},
            onToggleTheme: (_) async {},
            traderBuilder: (_) => const Scaffold(),
            debtBuilder: (_) => const Scaffold(),
          ),
          width: width,
          dark: dark,
        );
        await _capture(tester, 'ledger-$label');
        await tester.tap(
          width < 400
              ? find.byKey(const Key('workspace-nav-4'))
              : find.descendant(
                  of: find.byType(NavigationRail),
                  matching: find.text('المزيد'),
                ),
        );
        await _capture(tester, 'more-$label');
      });

      testWidgets('notes for a partner $label', (tester) async {
        await _pump(
          tester,
          DailyNotesScreen(
            gateway: NoteScript(),
            userId: 'partner-1',
            shopId: '22222222-2222-4222-8222-222222222222',
            businessDayId: '33333333-3333-4333-8333-333333333333',
            drafts: MemoryDrafts(),
            files: MemoryFiles(),
            images: ScriptImages(),
            canManageNotes: false,
            allowImages: false,
          ),
          width: width,
          dark: dark,
        );
        expect(find.byKey(const Key('daily-note-attach')), findsNothing);
        expect(
          find.byKey(const Key('daily-note-images-owner-only')),
          findsOneWidget,
        );
        await _capture(tester, 'notes-$label');
      });
    }
  }
}
