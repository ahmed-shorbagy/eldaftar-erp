// Editing and deleting an operation as a grant, and the owner's pages a partner
// may hold (ADR 0056 decisions 4 and 5, owner voice note C5 of 2026-11-27):
// the domain rules, the staff form for the owner and for a partner holding
// «الموظفون والصلاحيات», the workspace entries, and the shop profile.
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/ledger_control_access.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/shop_profile/application/shop_profile_gateway.dart';
import 'package:eldafttar/src/features/shop_profile/presentation/shop_profile_screen.dart';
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

const _shopId = 'a1000000-0000-4000-8000-000000000001';

ShopAccount _shop(String role, Set<ShopPermission> grants) => ShopAccount(
  id: _shopId,
  name: 'متجر الاختبار',
  role: role,
  entitlement: ShopEntitlement.active,
  grants: grants,
);

class FakeStaff implements ShopStaffGateway {
  FakeStaff(this.members);

  final List<ShopStaffMember> members;
  final created = <(String, Set<ShopPermission>)>[];
  final grantsSet = <(String, Set<ShopPermission>)>[];
  final pagesSet = <(String, Set<ShopPermission>)>[];
  final revoked = <String>[];
  ShopStaffFailure? failGrants;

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
    created.add((role, grants));
    return 'b1000000-0000-4000-8000-000000000009';
  }

  @override
  Future<void> setGrants({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> grants,
  }) async {
    final failure = failGrants;
    if (failure != null) throw ShopStaffException(failure);
    grantsSet.add((memberUserId, grants));
  }

  @override
  Future<void> setPages({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> pages,
  }) async => pagesSet.add((memberUserId, pages));

  @override
  Future<void> revokeStaff({
    required String userId,
    required String key,
    required String memberUserId,
  }) async => revoked.add(memberUserId);
}

Key _grant(ShopPermission permission) =>
    Key('shop-staff-grant-${shopPermissionToApi(permission)}');

Future<void> pumpStaff(
  WidgetTester tester,
  FakeStaff gateway, {
  ShopAccount? viewer,
  String userId = 'owner-1',
  Size size = const Size(390, 2400),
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
            userId: userId,
            shopId: _shopId,
            canWrite: () => true,
            viewer: viewer,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, ShopPermission permission) =>
    tester.widget<CheckboxListTile>(find.byKey(_grant(permission))).onChanged !=
    null;

class _Ledger extends FakeFinancialGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async =>
      confirmedLedger();
}

class _Profile implements ShopProfileGateway {
  final saved = <(String, String, String)>[];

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
  }) async {
    saved.add((name, ownerDisplayName, phone));
    return ShopProfile(
      shopId: _shopId,
      name: name,
      ownerDisplayName: ownerDisplayName,
      phone: phone,
    );
  }
}

const _ownerPartner = ShopStaffMember(
  userId: 'partner-1',
  role: 'partner',
  displayName: 'الشريك المدير',
  grants: {
    ShopPermission.sale,
    ShopPermission.purchase,
    ShopPermission.staff,
    ShopPermission.customers,
    ShopPermission.tradeChange,
  },
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('domain', () {
    test('the new grants travel in `pages`, never in `grants`', () {
      expect(kOwnerPagePermissions.length, 10);
      for (final extra in kExtraShopPermissions) {
        // An older build reads `grants` and must never meet these there.
        expect(shopPermissionFromApi(shopPermissionToApi(extra)), isNull);
        expect(shopPageFromApi(shopPermissionToApi(extra)), extra);
      }
      expect(
        kExtraShopPermissions,
        containsAll([ShopPermission.tradeChange, ShopPermission.dayClose]),
      );
      expect(
        kLedgerShopPermissions.intersection(kExtraShopPermissions),
        isEmpty,
      );
    });

    test('an employee holds sale, purchase and the edit grant only', () {
      expect(grantablePermissions('employee'), {
        ShopPermission.sale,
        ShopPermission.purchase,
        ShopPermission.tradeChange,
      });
      final employee = _shop('employee', kAllShopPermissions);
      expect(employee.hasPermission(ShopPermission.tradeChange), isTrue);
      for (final page in kOwnerPagePermissions) {
        expect(employee.hasPermission(page), isFalse, reason: '$page');
      }
      expect(
        grantablePermissions('partner'),
        containsAll(kOwnerPagePermissions),
      );
    });

    test('who may edit or delete an operation (C5)', () {
      final owner = _shop('owner', const {});
      for (final kind in ['sale', 'purchase', 'expense', 'customer_return']) {
        expect(owner.canChangeOperation(kind), isTrue, reason: kind);
      }
      final partnerWithout = _shop('partner', {
        ShopPermission.sale,
        ShopPermission.expense,
      });
      expect(partnerWithout.canChangeOperation('sale'), isFalse);
      final partner = _shop('partner', {
        ShopPermission.sale,
        ShopPermission.tradeChange,
      });
      expect(partner.canChangeOperation('sale'), isTrue);
      expect(partner.canChangeOperation('customer_return'), isTrue);
      expect(partner.canChangeOperation('purchase'), isFalse);
      expect(partner.canChangeOperation('expense'), isFalse);
      expect(partner.canChangeOperation('daily_note'), isFalse);
      final employee = _shop('employee', {
        ShopPermission.sale,
        ShopPermission.purchase,
        ShopPermission.expense,
        ShopPermission.tradeChange,
      });
      expect(employee.canChangeOperation('sale'), isTrue);
      expect(employee.canChangeOperation('purchase'), isTrue);
      expect(employee.canChangeOperation('expense'), isFalse);
      expect(employee.canChangeOperation('customer_return'), isFalse);
      final employeeWithout = _shop('employee', {ShopPermission.sale});
      expect(employeeWithout.canChangeOperation('sale'), isFalse);
      expect(LedgerControlAccess.of(partner).changeOperation('sale'), isTrue);
    });

    test('closing the day follows «تقفيل اليومية»', () {
      final partner = LedgerControlAccess.of(
        _shop('partner', {ShopPermission.sale, ShopPermission.dayClose}),
      );
      expect(partner.closeDay, isTrue);
      expect(partner.openDay, isTrue);
      final without = LedgerControlAccess.of(
        _shop('partner', {ShopPermission.sale}),
      );
      expect(without.closeDay, isFalse);
      final employee = LedgerControlAccess.of(
        _shop('employee', kAllShopPermissions),
      );
      expect(employee.closeDay, isFalse);
    });
  });

  group('staff form for the owner', () {
    testWidgets('offers an employee «تعديل أو مسح العمليات» and no page', (
      tester,
    ) async {
      await pumpStaff(tester, FakeStaff(const []));
      expect(find.text('تعديل أو مسح العمليات'), findsOneWidget);
      expect(find.byKey(_grant(ShopPermission.dayClose)), findsNothing);
      await tester.tap(find.text('شريك'));
      await tester.pumpAndSettle();
      for (final label in [
        'تعديل أو مسح العمليات',
        'تقفيل اليومية وفريق عد التقفيل',
        'الموظفون والصلاحيات',
        'بيانات المتجر',
        'لوجو المحل',
        'وسائل الدفع',
        'مظهر الفاتورة',
        'رسالة الفاتورة',
        'تجديد الاشتراك',
        'الرسائل',
        'تواصل مع الدعم',
      ]) {
        // «الموظفون والصلاحيات» is the page's title too.
        expect(find.text(label), findsWidgets, reason: label);
      }
      for (final page in kOwnerPagePermissions) {
        expect(find.byKey(_grant(page)), findsOneWidget, reason: '$page');
      }
      expect(find.byKey(const Key('shop-staff-partner-note')), findsNothing);
    });

    testWidgets('creates an employee with the edit grant, then saves it', (
      tester,
    ) async {
      final gateway = FakeStaff(const []);
      await pumpStaff(tester, gateway);
      await tester.enterText(find.byType(TextField).at(0), 'موظف');
      await tester.enterText(find.byType(TextField).at(1), '201000000002');
      await tester.enterText(find.byType(TextField).at(2), 'password1');
      await tester.tap(find.byKey(_grant(ShopPermission.tradeChange)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shop-staff-create')));
      await tester.pumpAndSettle();
      expect(gateway.created.single.$1, 'employee');
      expect(gateway.created.single.$2, {ShopPermission.sale});
      expect(gateway.pagesSet.single.$2, {ShopPermission.tradeChange});
      expect(find.text('تم إنشاء حساب الموظف.'), findsOneWidget);
    });

    testWidgets('an employee\'s edit sends the edit grant only when it moves', (
      tester,
    ) async {
      final gateway = FakeStaff(const [
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000002',
          role: 'employee',
          displayName: 'الموظف',
          grants: {ShopPermission.sale},
        ),
      ]);
      await pumpStaff(tester, gateway);
      await tester.ensureVisible(find.byTooltip('الصلاحيات'));
      await tester.tap(find.byTooltip('الصلاحيات'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_grant(ShopPermission.tradeChange)).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shop-staff-grants-save')));
      await tester.pumpAndSettle();
      expect(gateway.grantsSet.single.$2, {ShopPermission.sale});
      expect(gateway.pagesSet.single.$2, {ShopPermission.tradeChange});
      expect(find.textContaining('تعديل أو مسح العمليات'), findsOneWidget);
    });

    testWidgets('a partner\'s edit sends the new pages with the old', (
      tester,
    ) async {
      final gateway = FakeStaff(const [
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000003',
          role: 'partner',
          displayName: 'الشريك',
          grants: {ShopPermission.sale, ShopPermission.customers},
        ),
      ]);
      await pumpStaff(tester, gateway);
      await tester.ensureVisible(find.byTooltip('الصلاحيات'));
      await tester.tap(find.byTooltip('الصلاحيات'));
      await tester.pumpAndSettle();
      for (final page in [ShopPermission.dayClose, ShopPermission.staff]) {
        await tester.ensureVisible(find.byKey(_grant(page)).last);
        await tester.tap(find.byKey(_grant(page)).last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('shop-staff-grants-save')));
      await tester.pumpAndSettle();
      expect(gateway.pagesSet.single.$2, {
        ShopPermission.customers,
        ShopPermission.dayClose,
        ShopPermission.staff,
      });
    });
  });

  group('staff form for a partner holding «الموظفون والصلاحيات»', () {
    final viewer = _shop('partner', _ownerPartner.grants);

    testWidgets('locks what he does not hold and «الموظفون والصلاحيات»', (
      tester,
    ) async {
      await pumpStaff(
        tester,
        FakeStaff(const [_ownerPartner]),
        viewer: viewer,
        userId: 'partner-1',
      );
      expect(find.byKey(const Key('shop-staff-partner-note')), findsOneWidget);
      await tester.tap(find.text('شريك'));
      await tester.pumpAndSettle();
      expect(_enabled(tester, ShopPermission.sale), isTrue);
      expect(_enabled(tester, ShopPermission.customers), isTrue);
      expect(_enabled(tester, ShopPermission.tradeChange), isTrue);
      expect(_enabled(tester, ShopPermission.inventory), isFalse);
      expect(_enabled(tester, ShopPermission.dayClose), isFalse);
      expect(_enabled(tester, ShopPermission.staff), isFalse);
    });

    testWidgets('never edits or revokes himself (guard 2)', (tester) async {
      await pumpStaff(
        tester,
        FakeStaff(const [_ownerPartner]),
        viewer: viewer,
        userId: 'partner-1',
      );
      expect(find.text('الشريك المدير (أنت)'), findsOneWidget);
      final buttons = tester.widgetList<IconButton>(
        find.descendant(
          of: find.byType(Card),
          matching: find.byType(IconButton),
        ),
      );
      expect(buttons.every((button) => button.onPressed == null), isTrue);
    });

    testWidgets('revokes only a member whose grants he all holds', (
      tester,
    ) async {
      final gateway = FakeStaff(const [
        _ownerPartner,
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000004',
          role: 'employee',
          displayName: 'موظف البيع',
          grants: {ShopPermission.sale},
        ),
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000005',
          role: 'partner',
          displayName: 'شريك التقارير',
          grants: {ShopPermission.reports},
        ),
      ]);
      await pumpStaff(tester, gateway, viewer: viewer, userId: 'partner-1');
      IconButton revoke(String name) => tester.widget<IconButton>(
        find.descendant(
          of: find.ancestor(of: find.text(name), matching: find.byType(Card)),
          matching: find.ancestor(
            of: find.byTooltip('إيقاف'),
            matching: find.byType(IconButton),
          ),
        ),
      );
      expect(revoke('موظف البيع').onPressed, isNotNull);
      expect(revoke('شريك التقارير').onPressed, isNull);
    });

    testWidgets('a refusal of the server reads as a grant he does not hold', (
      tester,
    ) async {
      final gateway = FakeStaff(const [
        _ownerPartner,
        ShopStaffMember(
          userId: 'b1000000-0000-4000-8000-000000000004',
          role: 'employee',
          displayName: 'موظف البيع',
          grants: {ShopPermission.sale},
        ),
      ])..failGrants = ShopStaffFailure.notHeld;
      await pumpStaff(tester, gateway, viewer: viewer, userId: 'partner-1');
      final edit = find.descendant(
        of: find.ancestor(
          of: find.text('موظف البيع'),
          matching: find.byType(Card),
        ),
        matching: find.byTooltip('الصلاحيات'),
      );
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shop-staff-grants-save')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'لا يمكنك إعطاء أو سحب صلاحية ليست عندك، ولا «الموظفون والصلاحيات».',
        ),
        findsOneWidget,
      );
    });
  });

  group('workspace for a partner with the owner\'s pages', () {
    Future<void> pumpWorkspace(WidgetTester tester, ShopAccount shop) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // The gate passes a builder only with its page; so does this.
      WidgetBuilder? page(ShopPermission permission) =>
          shop.hasPermission(permission)
          ? (_) => const Scaffold(body: Text('صفحة'))
          : null;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ShopWorkspace(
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workspace-nav-4')));
      await tester.pumpAndSettle();
    }

    const links = {
      ShopPermission.dayClose: 'workspace-closing-staff',
      ShopPermission.shopProfile: 'workspace-shop-profile',
      ShopPermission.shopLogo: 'workspace-shop-image',
      ShopPermission.paymentMethods: 'workspace-payment-methods',
      ShopPermission.staff: 'workspace-shop-staff',
      ShopPermission.invoiceAppearance: 'workspace-invoice-appearance',
      ShopPermission.invoiceMessage: 'workspace-invoice-message',
    };

    testWidgets('shows exactly the pages he was given', (tester) async {
      await pumpWorkspace(
        tester,
        _shop('partner', {
          ShopPermission.sale,
          ShopPermission.dayClose,
          ShopPermission.shopProfile,
          ShopPermission.invoiceMessage,
        }),
      );
      for (final MapEntry(key: permission, value: key) in links.entries) {
        final given = {
          ShopPermission.dayClose,
          ShopPermission.shopProfile,
          ShopPermission.invoiceMessage,
        }.contains(permission);
        expect(
          find.byKey(Key(key)),
          given ? findsOneWidget : findsNothing,
          reason: key,
        );
      }
      expect(find.text('إعدادات المتجر'), findsOneWidget);
      expect(find.text('الفاتورة'), findsOneWidget);
    });

    testWidgets('without them shows no owner setting', (tester) async {
      await pumpWorkspace(tester, _shop('partner', {ShopPermission.sale}));
      for (final key in links.values) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }
      expect(find.text('إعدادات المتجر'), findsNothing);
    });
  });

  group('«بيانات المتجر» for a partner', () {
    Future<void> pumpProfile(
      WidgetTester tester,
      _Profile gateway, {
      required bool locked,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ShopProfileScreen(
              gateway: gateway,
              userId: 'partner-1',
              canWrite: () => true,
              ownerFieldsLocked: locked,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'changes the name; the owner\'s name and phone stay (guard 1)',
      (tester) async {
        final gateway = _Profile();
        await pumpProfile(tester, gateway, locked: true);
        TextField field(String key) =>
            tester.widget<TextField>(find.byKey(Key(key)));
        expect(field('shop-profile-owner').enabled, isFalse);
        expect(field('shop-profile-phone').enabled, isFalse);
        expect(
          find.byKey(const Key('shop-profile-owner-note')),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField).first, 'اسم جديد');
        await tester.tap(find.byKey(const Key('shop-profile-save')));
        await tester.pumpAndSettle();
        expect(gateway.saved.single, (
          'اسم جديد',
          'صاحب المحل',
          '+201000000001',
        ));
      },
    );

    testWidgets('the owner edits every field', (tester) async {
      await pumpProfile(tester, _Profile(), locked: false);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('shop-profile-phone')))
            .enabled,
        isTrue,
      );
      expect(find.byKey(const Key('shop-profile-owner-note')), findsNothing);
    });
  });
}
