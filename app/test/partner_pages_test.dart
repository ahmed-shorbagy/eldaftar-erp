// The owner chooses a partner's pages (ADR 0055, owner voice note B8 of
// 2026-11-25): the domain rule, the staff form, and what the workspace shows a
// partner with some pages and with all of them.
import 'package:eldafttar/src/features/audit_trail/domain/audit_trail.dart';
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/ledger_control_access.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/shop_staff/application/shop_staff_gateway.dart';
import 'package:eldafttar/src/features/shop_staff/presentation/shop_staff_screen.dart';
import 'package:eldafttar/src/shell/shop_workspace.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_capture_test.dart' show confirmedLedger;
import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'financial_trade_screen_test.dart' show FakeFinancialGateway;

ShopAccount _shop(String role, Set<ShopPermission> grants) => ShopAccount(
  id: 'a1000000-0000-4000-8000-000000000001',
  name: 'متجر الاختبار',
  role: role,
  entitlement: ShopEntitlement.active,
  grants: grants,
);

class _Ledger extends FakeFinancialGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async =>
      confirmedLedger();
}

class _EmptyAudit implements AuditTrailGateway {
  @override
  Future<AuditTrailPage> list({
    AuditTrailFamily? family,
    DateTime? beforeAt,
    String? beforeId,
    int limit = 20,
  }) async => AuditTrailPage(
    entries: const [],
    nextCursorAt: null,
    nextCursorId: null,
    timeZone: 'Africa/Cairo',
    snapshotAt: DateTime.utc(2026, 11, 25),
  );
}

Widget _page(String title) => Scaffold(body: Text(title));

const _pageLinks = {
  ShopPermission.traders: 'workspace-traders',
  ShopPermission.repairs: 'workspace-repairs',
  ShopPermission.debts: 'workspace-debts',
  ShopPermission.auditTrail: 'workspace-audit-trail',
};

Future<void> _pumpWorkspace(
  WidgetTester tester,
  ShopAccount shop, {
  Size size = const Size(390, 900),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // The gate passes a page's builder only with its grant; so does this.
  WidgetBuilder? page(ShopPermission permission, String title) =>
      shop.hasPermission(permission) ? (_) => _page(title) : null;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ShopWorkspace(
            shop: shop,
            gateway: _Ledger(),
            store: MemoryStore(),
            userId: 'partner-1',
            onSignOut: () async {},
            onToggleTheme: (_) async {},
            traderBuilder: page(ShopPermission.traders, 'صفحة الحسابات'),
            repairBuilder: page(ShopPermission.repairs, 'صفحة المرمات'),
            debtBuilder: page(ShopPermission.debts, 'صفحة النوتة'),
            customerBuilder: page(ShopPermission.customers, 'صفحة العملاء'),
            inventoryBuilder: page(ShopPermission.inventory, 'صفحة الجرد'),
            reportsBuilder: page(ShopPermission.reports, 'صفحة التقارير'),
            // Owner-only builders the gate never passes a partner.
            closingStaffBuilder: shop.isOwner ? (_) => _page('فريق') : null,
            auditTrailGateway: _EmptyAudit(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMore(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('workspace-nav-4')));
  await tester.pumpAndSettle();
}

class _FakeStaff implements ShopStaffGateway {
  _FakeStaff(this.members);

  final List<ShopStaffMember> members;
  final created = <Set<ShopPermission>>[];
  final grantsSet = <Set<ShopPermission>>[];
  final pagesSet = <(String, Set<ShopPermission>)>[];
  bool failPages = false;

  @override
  Future<ShopStaffDirectory> listStaff({
    required String userId,
    required String shopId,
  }) async => ShopStaffDirectory(shopId: shopId, members: members);

  @override
  Future<String> createStaff({
    required String userId,
    required String key,
    required String name,
    required String phone,
    required String password,
    required String role,
    required Set<ShopPermission> grants,
  }) async {
    created.add(grants);
    return 'b1000000-0000-4000-8000-000000000009';
  }

  @override
  Future<void> setGrants({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> grants,
  }) async => grantsSet.add(grants);

  @override
  Future<void> setPages({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> pages,
  }) async {
    if (failPages) throw const ShopStaffException(ShopStaffFailure.unavailable);
    pagesSet.add((memberUserId, pages));
  }

  @override
  Future<void> revokeStaff({
    required String userId,
    required String key,
    required String memberUserId,
  }) async {}
}

Future<void> _pumpStaff(
  WidgetTester tester,
  _FakeStaff gateway, {
  Size size = const Size(390, 2000),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ShopStaffScreen(
            gateway: gateway,
            userId: 'owner-1',
            shopId: 'a1000000-0000-4000-8000-000000000001',
            canWrite: () => true,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Key _grant(ShopPermission permission) =>
    Key('shop-staff-grant-${shopPermissionToApi(permission)}');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('domain', () {
    test('a partner holds a page only when the owner gave it', () {
      final partner = _shop('partner', {
        ShopPermission.sale,
        ShopPermission.traders,
      });
      expect(partner.hasPermission(ShopPermission.traders), isTrue);
      for (final page in kShopPagePermissions.difference({
        ShopPermission.traders,
      })) {
        expect(partner.hasPermission(page), isFalse, reason: '$page');
      }
      final all = _shop('partner', kAllShopPermissions);
      for (final page in kShopPagePermissions) {
        expect(all.hasPermission(page), isTrue, reason: '$page');
      }
    });

    test('an employee holds sale and purchase only, pages included', () {
      final employee = _shop('employee', kAllShopPermissions);
      for (final permission in ShopPermission.values) {
        expect(
          employee.hasPermission(permission),
          kEmployeeShopPermissions.contains(permission),
          reason: '$permission',
        );
      }
      expect(grantablePermissions('employee'), kEmployeeShopPermissions);
      expect(
        grantablePermissions('employee').intersection(kShopPagePermissions),
        isEmpty,
      );
    });

    test('the owner holds every page; a partner may be given every page', () {
      final owner = _shop('owner', const {});
      for (final permission in ShopPermission.values) {
        expect(owner.hasPermission(permission), isTrue);
      }
      expect(
        grantablePermissions('partner'),
        containsAll(kShopPagePermissions),
      );
    });

    test('pages travel apart from the six grants', () {
      expect(kLedgerShopPermissions.length, 6);
      expect(kShopPagePermissions.length, 6);
      expect(
        kLedgerShopPermissions.intersection(kShopPagePermissions),
        isEmpty,
      );
      for (final page in kShopPagePermissions) {
        // An older build reads `grants` and must never meet a page there.
        expect(shopPermissionFromApi(shopPermissionToApi(page)), isNull);
        expect(shopPageFromApi(shopPermissionToApi(page)), page);
      }
      expect(shopPageFromApi('a_later_page'), isNull);
    });

    test('«الملاحظات» follows its page, images too', () {
      final partner = LedgerControlAccess.of(
        _shop('partner', {ShopPermission.sale, ShopPermission.dailyNotes}),
      );
      expect(partner.dailyNotes, isTrue);
      // Since ADR 0056 decision 5 r2-media signs note images for a partner
      // given «الملاحظات».
      expect(partner.noteImages, isTrue);
      expect(partner.closeDay, isFalse);
      final without = LedgerControlAccess.of(
        _shop('partner', {ShopPermission.sale}),
      );
      expect(without.dailyNotes, isFalse);
      final employee = LedgerControlAccess.of(
        _shop('employee', kAllShopPermissions),
      );
      expect(employee.dailyNotes, isFalse);
      final owner = LedgerControlAccess.of(_shop('owner', const {}));
      expect(owner.dailyNotes, isTrue);
      expect(owner.noteImages, isTrue);
    });
  });

  group('workspace for a partner', () {
    testWidgets('with some pages shows exactly those pages', (tester) async {
      await _pumpWorkspace(
        tester,
        _shop('partner', {
          ShopPermission.sale,
          ShopPermission.traders,
          ShopPermission.debts,
        }),
      );
      expect(find.byKey(const Key('workspace-nav-1')), findsNothing);
      expect(find.byKey(const Key('workspace-nav-2')), findsNothing);
      await _openMore(tester);
      expect(find.byKey(const Key('workspace-traders')), findsOneWidget);
      expect(find.byKey(const Key('workspace-debts')), findsOneWidget);
      for (final key in [
        'workspace-repairs',
        'workspace-audit-trail',
        'workspace-reports',
        'workspace-closing-staff',
        'workspace-shop-staff',
        'workspace-shop-profile',
      ]) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }
      await tester.tap(find.byKey(const Key('workspace-traders')));
      await tester.pumpAndSettle();
      expect(find.text('صفحة الحسابات'), findsOneWidget);
    });

    testWidgets('with every page shows every page and no owner setting', (
      tester,
    ) async {
      await _pumpWorkspace(tester, _shop('partner', kAllShopPermissions));
      expect(find.byKey(const Key('workspace-nav-1')), findsOneWidget);
      expect(find.byKey(const Key('workspace-nav-2')), findsOneWidget);
      await tester.tap(find.byKey(const Key('workspace-nav-2')));
      await tester.pumpAndSettle();
      expect(find.text('صفحة العملاء'), findsOneWidget);
      await _openMore(tester);
      for (final key in _pageLinks.values) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      expect(find.byKey(const Key('workspace-reports')), findsOneWidget);
      for (final key in [
        'workspace-closing-staff',
        'workspace-shop-staff',
        'workspace-shop-profile',
        'workspace-payment-methods',
        'workspace-invoice-message',
      ]) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }
    });

    testWidgets('the wide rail lists only the granted tabs', (tester) async {
      await _pumpWorkspace(
        tester,
        _shop('partner', {ShopPermission.sale, ShopPermission.customers}),
        size: const Size(1440, 900),
      );
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations, hasLength(3)); // ledger, customers, more
      expect(find.text('بيانات العملاء'), findsOneWidget);
      expect(find.text('الجرد الفوري'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final brightness in Brightness.values) {
      testWidgets('«المزيد» fits at 320 px and 130% ($brightness)', (
        tester,
      ) async {
        await _pumpWorkspace(
          tester,
          _shop('partner', kAllShopPermissions),
          size: const Size(320, 700),
          brightness: brightness,
          textScale: 1.3,
        );
        await _openMore(tester);
        expect(find.byKey(const Key('workspace-traders')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('staff form', () {
    testWidgets('offers a partner the pages and an employee none', (
      tester,
    ) async {
      await _pumpStaff(tester, _FakeStaff(const []));
      // The form starts on «موظف».
      expect(find.byKey(_grant(ShopPermission.sale)), findsOneWidget);
      expect(find.byKey(_grant(ShopPermission.expense)), findsNothing);
      for (final page in kShopPagePermissions) {
        expect(find.byKey(_grant(page)), findsNothing);
      }
      expect(find.text('الصفحات'), findsNothing);
      await tester.tap(find.text('شريك'));
      await tester.pumpAndSettle();
      expect(find.text('الصفحات'), findsOneWidget);
      for (final label in [
        'الحسابات',
        'بيانات العملاء',
        'النوتة',
        'المرمات',
        'الملاحظات',
        'سجل العمليات',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('creates a partner, then saves his pages', (tester) async {
      final gateway = _FakeStaff(const []);
      await _pumpStaff(tester, gateway);
      await tester.tap(find.text('شريك'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'شريك المحل');
      await tester.enterText(fields.at(1), '201000000009');
      await tester.enterText(fields.at(2), 'password-9');
      await tester.ensureVisible(find.byKey(_grant(ShopPermission.traders)));
      await tester.tap(find.byKey(_grant(ShopPermission.traders)));
      await tester.ensureVisible(find.byKey(_grant(ShopPermission.repairs)));
      await tester.tap(find.byKey(_grant(ShopPermission.repairs)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('shop-staff-create')));
      await tester.tap(find.byKey(const Key('shop-staff-create')));
      await tester.pumpAndSettle();
      expect(gateway.created.single, {ShopPermission.sale});
      expect(
        gateway.pagesSet.single.$1,
        'b1000000-0000-4000-8000-000000000009',
      );
      expect(gateway.pagesSet.single.$2, {
        ShopPermission.traders,
        ShopPermission.repairs,
      });
      // Found on the emulator on 2026-11-28: it said «الموظف» for a partner.
      expect(find.text('تم إنشاء حساب الشريك.'), findsOneWidget);
    });

    // Found on the emulator on 2026-11-28: on a phone the list reloaded from
    // its top after the save, and the message under «إنشاء الحساب» was gone
    // from the screen.
    testWidgets('on a phone the message stays where he pressed', (
      tester,
    ) async {
      final gateway = _FakeStaff(const []);
      await _pumpStaff(tester, gateway, size: const Size(390, 800));
      await tester.tap(find.text('شريك'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'شريك المحل');
      await tester.enterText(fields.at(1), '201000000009');
      await tester.enterText(fields.at(2), 'password-9');
      await tester.scrollUntilVisible(
        find.byKey(const Key('shop-staff-create')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const Key('shop-staff-create')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shop-staff-create')));
      await tester.pumpAndSettle();

      final message = find.text('تم إنشاء حساب الشريك.');
      expect(message, findsOneWidget);
      final rect = tester.getRect(message);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(800));
    });

    testWidgets('says so when the pages of a new partner were not saved', (
      tester,
    ) async {
      final gateway = _FakeStaff(const [])..failPages = true;
      await _pumpStaff(tester, gateway);
      await tester.tap(find.text('شريك'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'شريك المحل');
      await tester.enterText(fields.at(1), '201000000009');
      await tester.enterText(fields.at(2), 'password-9');
      await tester.ensureVisible(find.byKey(_grant(ShopPermission.debts)));
      await tester.tap(find.byKey(_grant(ShopPermission.debts)));
      await tester.ensureVisible(find.byKey(const Key('shop-staff-create')));
      await tester.tap(find.byKey(const Key('shop-staff-create')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'تم إنشاء الحساب، وتعذر حفظ الصفحات. افتح الصلاحيات واحفظها مرة أخرى.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('edits a partner\'s pages apart from his grants', (
      tester,
    ) async {
      final gateway = _FakeStaff(const [
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000001',
          role: 'partner',
          displayName: 'الشريك',
          grants: {ShopPermission.sale, ShopPermission.customers},
        ),
      ]);
      await _pumpStaff(tester, gateway);
      expect(find.textContaining('الصفحات: بيانات العملاء'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('الصلاحيات'));
      await tester.tap(find.byTooltip('الصلاحيات'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.byKey(_grant(ShopPermission.customers)),
        ),
      );
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.byKey(_grant(ShopPermission.auditTrail)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shop-staff-grants-save')));
      await tester.pumpAndSettle();
      expect(gateway.grantsSet.single, {ShopPermission.sale});
      expect(gateway.pagesSet.single.$2, {ShopPermission.auditTrail});
    });

    testWidgets('an employee\'s edit never sends pages', (tester) async {
      final gateway = _FakeStaff(const [
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000002',
          role: 'employee',
          displayName: 'الموظف',
          grants: {ShopPermission.sale},
        ),
      ]);
      await _pumpStaff(tester, gateway);
      await tester.ensureVisible(find.byTooltip('الصلاحيات'));
      await tester.tap(find.byTooltip('الصلاحيات'));
      await tester.pumpAndSettle();
      expect(find.byKey(_grant(ShopPermission.traders)), findsNothing);
      await tester.tap(find.byKey(const Key('shop-staff-grants-save')));
      await tester.pumpAndSettle();
      expect(gateway.grantsSet.single, {ShopPermission.sale});
      expect(gateway.pagesSet, isEmpty);
    });

    for (final brightness in Brightness.values) {
      testWidgets('partner form fits at 320 px and 130% ($brightness)', (
        tester,
      ) async {
        await _pumpStaff(
          tester,
          _FakeStaff(const []),
          size: const Size(320, 700),
          brightness: brightness,
          textScale: 1.3,
        );
        await tester.tap(find.text('شريك'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(_grant(ShopPermission.auditTrail)),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
