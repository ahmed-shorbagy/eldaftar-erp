// Owner answer of 2026-11-27 (C8, ADR 0056 decision 7): the daily ledger's
// «إجراءات سريعة» keep everything they have («التحويل من الكسر للمخزون أو
// تعديل النقدية اللي هو أحول من إنستا لكاش، الحاجات دي بتفضل موجودة»), and
// «إضافة أو تعديل وزنة» stays on «الجرد الفوري» only. This holds the list,
// for the owner and for each grant.
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_notes/application/notes_gateway.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/shell/shop_workspace.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'owner_feedback_ledger_review_test.dart' show ReviewGateway;

/// A server that offers every ledger action, on an open day that holds scrap.
class _EveryAction extends ReviewGateway
    implements
        CashTransferGateway,
        ScrapToStockGateway,
        InvoiceDispatchGateway,
        NotesGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async {
    final base = await super.ledger(callerUserId: callerUserId);
    return DailyLedgerView(
      state: base.state,
      entitlementStatus: base.entitlementStatus,
      canConfirm: base.canConfirm,
      businessDay: base.businessDay,
      cash: base.cash,
      stock: base.stock,
      scrap: const [
        LedgerScrapLine(
          karat: 21,
          labelAr: 'كسر',
          milligrams: '5000',
          grams: '5.000',
        ),
      ],
      daySummary: base.daySummary,
      feed: base.feed,
    );
  }

  // Nothing is opened or posted here; only the list of actions is read.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _tiles = <String, String>{
  'ledger-new-expense': 'مصروف',
  'ledger-new-scrap-sale': 'بيع كسر',
  'ledger-new-cash-transfer': 'تحويل نقدية',
  'ledger-new-scrap-to-stock': 'تحويل الكسر إلى مخزون',
  'ledger-daily-notes': 'ملاحظات اليوم',
  'ledger-pending-invoices': 'الفواتير المعلقة',
  'ledger-close-day': 'تقفيل اليومية',
};

/// The buttons of «الجرد الفوري» never belong on the ledger.
const _inventoryButtons = [
  'إضافة أو تعديل وزنة',
  'إضافة أو حذف صنف',
  'إضافة أو تعديل نقدية',
];

ShopAccount _member(String role, [Set<ShopPermission> grants = const {}]) =>
    ShopAccount(
      id: 'shop-1',
      name: 'متجر تجريبي',
      role: role,
      entitlement: ShopEntitlement.active,
      grants: grants,
    );

Future<Set<String>> _openActions(WidgetTester tester, ShopAccount shop) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      home: ShopWorkspace(
        shop: shop,
        gateway: _EveryAction(),
        store: MemoryStore(),
        userId: '${shop.role}-1',
        onSignOut: () async {},
        onToggleTheme: (_) async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
  final quick = find.byKey(const Key('ledger-quick-actions'));
  if (quick.evaluate().isEmpty) return const {};
  await tester.tap(quick);
  await tester.pumpAndSettle();
  expect(find.text('إجراءات سريعة'), findsOneWidget);
  final shown = <String>{};
  for (final entry in _tiles.entries) {
    final tile = find.byKey(Key(entry.key));
    if (tile.evaluate().isEmpty) continue;
    shown.add(entry.key);
    expect(
      find.descendant(of: tile, matching: find.text(entry.value)),
      findsOneWidget,
      reason: entry.key,
    );
  }
  for (final label in _inventoryButtons) {
    expect(find.text(label), findsNothing, reason: label);
  }
  expect(tester.takeException(), isNull);
  return shown;
}

void main() {
  testWidgets('the owner has every quick action, in the same order', (
    tester,
  ) async {
    final shown = await _openActions(tester, _member('owner'));
    expect(shown, _tiles.keys.toSet());
    // The order he knows: the four operations, then the notes.
    double top(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
    double start(String key) => tester.getTopRight(find.byKey(Key(key))).dx;
    final order = [
      'ledger-new-expense',
      'ledger-new-scrap-sale',
      'ledger-new-cash-transfer',
      'ledger-new-scrap-to-stock',
      'ledger-daily-notes',
    ];
    for (var i = 1; i < order.length; i++) {
      final before = order[i - 1], after = order[i];
      final later =
          top(after) > top(before) ||
          (top(after) == top(before) && start(after) < start(before));
      expect(later, isTrue, reason: '$after follows $before');
    }
    expect(
      top('ledger-pending-invoices'),
      greaterThan(top('ledger-daily-notes')),
    );
    expect(
      top('ledger-close-day'),
      greaterThan(top('ledger-pending-invoices')),
    );
  });

  // Since ADR 0056 decision 5 «تقفيل اليومية» is a page the owner may give a
  // partner; with it he has the close too.
  testWidgets('a partner with every grant and page has every quick action', (
    tester,
  ) async {
    final shown = await _openActions(
      tester,
      _member('partner', ShopPermission.values.toSet()),
    );
    expect(shown, _tiles.keys.toSet());
  });

  testWidgets('a partner without «تقفيل اليومية» has all but the close', (
    tester,
  ) async {
    final shown = await _openActions(
      tester,
      _member(
        'partner',
        ShopPermission.values.toSet()..remove(ShopPermission.dayClose),
      ),
    );
    expect(shown, _tiles.keys.toSet()..remove('ledger-close-day'));
  });

  final byGrant = <ShopPermission, Set<String>>{
    ShopPermission.sale: {'ledger-new-scrap-sale'},
    ShopPermission.purchase: {},
    ShopPermission.expense: {'ledger-new-expense', 'ledger-new-cash-transfer'},
    ShopPermission.inventory: {'ledger-new-scrap-to-stock'},
    ShopPermission.invoiceSend: {'ledger-pending-invoices'},
    ShopPermission.dailyNotes: {'ledger-daily-notes'},
  };
  for (final entry in byGrant.entries) {
    testWidgets('a partner with only ${entry.key.name} has its actions', (
      tester,
    ) async {
      final shown = await _openActions(tester, _member('partner', {entry.key}));
      expect(shown, entry.value);
    });
  }

  testWidgets('an employee has only what sale gives him', (tester) async {
    final shown = await _openActions(
      tester,
      _member('employee', kEmployeeShopPermissions),
    );
    // Cash transfer and scrap to stock need the shop's balances.
    expect(shown, {'ledger-new-scrap-sale'});
  });
}
