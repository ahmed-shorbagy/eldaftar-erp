import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/purchase_cash_settlement_screen.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_item_grid_view.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_quick_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_screen.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_screen.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_payment_form.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_stock_form.dart';
import 'package:eldafttar/src/features/onboarding/application/onboarding_store.dart';
import 'package:eldafttar/src/features/shop_accounts/application/shop_sync_ticks.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_sync.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const dayId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const operationId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const userId = 'owner-1';
const shopId = 'shop-1';
const traderId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';

DayAnchor get day =>
    (DayAnchor.tryCreate(dayId, '2') as InventoryAccepted<DayAnchor>).value;

class MemoryGuide implements OnboardingStore {
  final steps = <String, int>{};
  final done = <String>{};

  @override
  Future<bool> isComplete(String path) async => done.contains(path);

  @override
  Future<int> readStep(String path) async => steps[path] ?? 0;

  @override
  Future<void> saveStep(String path, int step) async => steps[path] = step;

  @override
  Future<void> markComplete(String path) async => done.add(path);
}

class MemoryLocker implements FinancialCommandLocker {
  PendingFinancialCommand? value;

  @override
  Future<PendingFinancialCommand?> read(String userId, String shopId) async =>
      value;

  @override
  Future<void> save(
    String userId,
    String shopId,
    PendingFinancialCommand command,
  ) async => value = command;

  @override
  Future<void> clear(String userId, String shopId, String key) async {
    if (value?.key == key) value = null;
  }
}

class QuietOpening implements OpeningGateway {
  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async =>
      const DailyLedgerView(
        state: 'confirmed',
        entitlementStatus: 'active',
        canConfirm: false,
        businessDay: null,
        cash: [],
        stock: [],
        scrap: [],
        feed: [],
      );

  @override
  Future<StatusResult> status({
    required String callerUserId,
    required String idempotencyKey,
  }) async => const StatusAbsent();

  @override
  Future<ConfirmResult> confirm({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  }) => Future.error(UnimplementedError());
}

class QuietInventory implements InventoryGateway {
  QuietInventory(this.onPost);
  final Future<FinancialCommandResult> Function(
    PendingFinancialCommand command,
  )?
  onPost;
  int posts = 0;

  @override
  Future<FinancialCommandResult> postStored({
    required String callerUserId,
    required PendingFinancialCommand command,
  }) {
    posts++;
    final post = onPost;
    if (post == null) return Future.value(const FinancialUnknown());
    return post(command);
  }

  @override
  Future<InventoryTotals> totals({
    required String callerUserId,
    String? category,
    int? karat,
  }) async => InventoryTotals(const []);

  @override
  Future<InventoryItemGrid> itemGrid({required String callerUserId}) async =>
      const InventoryItemGrid(rows: [], scrapByKarat: {}, totals: {});

  @override
  Future<LotPage> lots({
    required String callerUserId,
    String? category,
    int? karat,
    String? stockClass,
    String? query,
    String? cursor,
  }) async => const LotPage([], null);

  @override
  Future<MovementPage> movements({
    required String callerUserId,
    required String lotId,
    String? cursor,
  }) async => const MovementPage([], null);

  @override
  Future<TraderPage> traders({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async => const TraderPage([], null);

  @override
  Future<TraderDetail> trader({
    required String callerUserId,
    required String traderId,
  }) => Future.error(const InventoryReadException('not_found'));

  @override
  Future<TraderActivityPage> traderActivity({
    required String callerUserId,
    required String traderId,
    String? cursor,
  }) async => const TraderActivityPage([], null);

  @override
  Future<ReceiptPage> receipts({
    required String callerUserId,
    String? ownerKind,
    String? traderId,
    String? recognition,
    String? cursor,
  }) async => const ReceiptPage.ready([], null);

  @override
  Future<ReadPage<CatalogProduct>> products({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async => const ReadPage.ready([], null);

  @override
  Future<ReadPage<CatalogDenomination>> denominations({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async => const ReadPage.missing();

  @override
  Future<ReadPage<CatalogCoin>> coins({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async => const ReadPage.missing();

  @override
  Future<ReadPage<GoldObligationView>> goldObligations({
    required String callerUserId,
    String? cursor,
  }) async => const ReadPage.ready([], null);

  @override
  Future<ReadPage<TraderObligation>> traderObligations({
    required String callerUserId,
    required String traderId,
    String? unit,
    String? cursor,
  }) async => const ReadPage.ready([], null);

  @override
  Future<StatusResult> catalogStatus({
    required String callerUserId,
    required String idempotencyKey,
  }) async => const StatusAbsent();
}

class _TraderInventory extends QuietInventory {
  _TraderInventory() : super(null);

  @override
  Future<TraderPage> traders({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async => TraderPage([
    TraderSummary(
      id: traderId,
      displayName: 'تاجر الاختبار',
      phone: '',
      active: true,
      createdAt: '2026-10-04T08:00:00Z',
      cursor: '',
      pendingReceiptCount: BigInt.from(2),
    ),
  ], null);

  @override
  Future<TraderDetail> trader({
    required String callerUserId,
    required String traderId,
  }) async => TraderDetail(
    id: traderId,
    displayName: 'تاجر الاختبار',
    phone: '',
    note: '',
    active: true,
    createdAt: '2026-10-04T08:00:00Z',
    originalHeldMilligrams: BigInt.from(5000),
    currentHeldMilligrams: BigInt.from(3000),
    pendingReceiptCount: BigInt.from(2),
    cashPayableRemainingPiastres: BigInt.from(15000),
    goldRemaining: const [],
    buckets: const [],
  );

  @override
  Future<ReceiptPage> receipts({
    required String callerUserId,
    String? ownerKind,
    String? traderId,
    String? recognition,
    String? cursor,
  }) async => ReceiptPage.ready([
    ReceiptSnapshot(
      id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
      ownerKind: 'trader',
      policy: 'custody',
      traderId: traderId,
      counterpartyName: 'تاجر الاختبار',
      productId: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      lotId: 'ffffffff-ffff-4fff-8fff-ffffffffffff',
      category: 'worked_jewelry',
      karat: 21,
      remainingMilligrams: BigInt.from(3000),
      remainingCount: BigInt.one,
      productName: 'سوار',
    ),
  ], null);

  @override
  Future<ReadPage<TraderObligation>> traderObligations({
    required String callerUserId,
    required String traderId,
    String? unit,
    String? cursor,
  }) async => ReadPage.ready([
    TraderObligation(
      operationId: operationId,
      unit: 'egp_piastres',
      karat: null,
      original: BigInt.from(20000),
      remaining: BigInt.from(15000),
      createdAt: '2026-10-04T08:00:00Z',
      cursor: '',
    ),
  ], null);
}

class _CashSettlement implements PurchaseSettlementGateway {
  @override
  Future<FinancialCommandResult> settlePurchaseCash({
    required String callerUserId,
    required String idempotencyKey,
    required String purchaseOperationId,
    required List<Map<String, Object?>> tenders,
  }) async => const FinancialUnknown();
}

class CountingInventory extends QuietInventory {
  CountingInventory() : super(null);
  int loads = 0;

  @override
  Future<InventoryTotals> totals({
    required String callerUserId,
    String? category,
    int? karat,
  }) async {
    loads++;
    return super.totals(
      callerUserId: callerUserId,
      category: category,
      karat: karat,
    );
  }
}

class CountingTraders extends _TraderInventory {
  int loads = 0;

  @override
  Future<TraderPage> traders({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async {
    loads++;
    return super.traders(
      callerUserId: callerUserId,
      query: query,
      cursor: cursor,
    );
  }
}

/// The page [ListView] scrolls vertically and stays in semantics.
/// Text fields also insert [Scrollable]s, so an unfiltered finder matches
/// more than one.
Finder get _pageScroll => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable &&
      widget.axisDirection == AxisDirection.down &&
      !widget.excludeFromSemantics,
);

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  theme: AppTheme.light(),
  home: child,
);

InventoryFormScope _scope({
  required InventoryCommandFlow flow,
  required MemoryLocker store,
  bool readOnly = false,
}) => InventoryFormScope(
  flow: flow,
  userId: userId,
  shopId: shopId,
  readOnly: readOnly,
  day: day,
  reloadDay: () async => day,
);

/// An open day, so the page's buttons are live.
class OpenDay implements FinancialGateway {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(
        state: 'open',
        dayId: dayId,
        businessDate: '2026-10-04',
        dayVersion: 2,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TraderSummary _trader(String id, String name, int pending) => TraderSummary(
  id: id,
  displayName: name,
  phone: '',
  active: true,
  createdAt: '2026-10-04T08:00:00Z',
  cursor: '',
  pendingReceiptCount: BigInt.from(pending),
);

/// Traders on two pages: the alerts must read both.
class _PagedTraders extends QuietInventory {
  _PagedTraders() : super(null);
  int reads = 0;

  @override
  Future<TraderPage> traders({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async {
    reads++;
    if (cursor == null) {
      return TraderPage([
        _trader('cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'محمود', 2),
        _trader('cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'سيد', 0),
      ], '2026-10-04T08:00:00Z|cccccccc-cccc-4ccc-8ccc-ccccccccccc2');
    }
    return TraderPage([
      _trader('cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'حسن', 1),
    ], null);
  }
}

class _NamedItems extends QuietInventory implements ItemNamesGateway {
  _NamedItems() : super(null);

  @override
  Future<ReadPage<ItemNameState>> itemNames({
    required String callerUserId,
  }) async => const ReadPage.ready([
    ItemNameState(name: 'أقفال', active: true),
    ItemNameState(name: 'دبل', active: false),
  ], null);
}

/// «دبل» at 18 below zero, as a sale without stock leaves it.
class _BelowZero extends QuietInventory {
  _BelowZero() : super(null);

  @override
  Future<InventoryItemGrid> itemGrid({required String callerUserId}) async =>
      InventoryItemGrid(
        rows: orderInventoryGridRows([
          InventoryGridRow(
            itemName: 'دبل',
            cells: {
              18: InventoryGridCell(
                count: BigInt.from(-1),
                countKnown: true,
                milligrams: BigInt.from(-3000),
              ),
            },
          ),
        ]),
        scrapByKarat: const {},
        totals: const {},
      );
}

Future<void> _pumpPage(
  WidgetTester tester,
  InventoryGateway gateway, {
  bool readOnly = false,
  bool traders = true,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      home: InventoryScreen(
        gateway: gateway,
        statusGateway: QuietOpening(),
        dayGateway: OpenDay(),
        userId: userId,
        shopId: shopId,
        shopName: 'متجر',
        readOnly: readOnly,
        store: MemoryLocker(),
        traderBuilder: traders
            ? (_, traderId) => Scaffold(body: Text('صفحة الحسابات: $traderId'))
            : null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillCash(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('cash-operation')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('إضافة').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('cash-amount')), '100');
  await tester.pump();
}

Future<void> _tapReview(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('command-review')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('command-review')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a review shows the operation before confirm', (tester) async {
    final locker = MemoryLocker();
    final inventory = QuietInventory(null);
    final flow = InventoryCommandFlow(
      gateway: inventory,
      statusGateway: QuietOpening(),
      store: locker,
    );
    await tester.pumpWidget(
      _host(
        CashAdjustForm(
          scope: _scope(flow: flow, store: locker),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _fillCash(tester);
    await _tapReview(tester);
    expect(find.byKey(const Key('quick-review')), findsOneWidget);
    expect(find.textContaining('إضافة 100 جنيه'), findsOneWidget);
    expect(find.textContaining('تم حفظ العملية بنجاح'), findsNothing);
    expect(inventory.posts, 0);
    expect(locker.value, isNull);
  });

  testWidgets('submit stays disabled until the server commits', (tester) async {
    final completer = Completer<FinancialCommandResult>();
    final locker = MemoryLocker();
    final inventory = QuietInventory((command) => completer.future);
    final flow = InventoryCommandFlow(
      gateway: inventory,
      statusGateway: QuietOpening(),
      store: locker,
    );
    await tester.pumpWidget(
      _host(
        CashAdjustForm(
          scope: _scope(flow: flow, store: locker),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _fillCash(tester);
    await _tapReview(tester);
    await tester.ensureVisible(find.byKey(const Key('command-submit')));
    await tester.tap(find.byKey(const Key('command-submit')));
    await tester.pump();
    final busy = tester.widget<FilledButton>(
      find.byKey(const Key('command-submit')),
    );
    expect(busy.onPressed, isNull);
    expect(find.textContaining('تم حفظ العملية بنجاح'), findsNothing);
    completer.complete(const FinancialCommitted(operationId, replayed: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('تم حفظ العملية بنجاح'), findsOneWidget);
    expect(locker.value, isNull);
  });

  testWidgets('a rejected command is not described as saved', (tester) async {
    final locker = MemoryLocker();
    final inventory = QuietInventory(
      (_) async => const FinancialRejected('insufficient_lot'),
    );
    final flow = InventoryCommandFlow(
      gateway: inventory,
      statusGateway: QuietOpening(),
      store: locker,
    );
    await tester.pumpWidget(
      _host(
        CashAdjustForm(
          scope: _scope(flow: flow, store: locker),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _fillCash(tester);
    await _tapReview(tester);
    await tester.ensureVisible(find.byKey(const Key('command-submit')));
    await tester.tap(find.byKey(const Key('command-submit')));
    await tester.pumpAndSettle();
    expect(find.text('الرصيد المؤكد لا يكفي.'), findsOneWidget);
    expect(find.textContaining('تم حفظ العملية بنجاح'), findsNothing);
    expect(locker.value, isNull);
  });

  testWidgets('an edit after review cannot submit the stale values', (
    tester,
  ) async {
    final locker = MemoryLocker();
    final inventory = QuietInventory(null);
    final flow = InventoryCommandFlow(
      gateway: inventory,
      statusGateway: QuietOpening(),
      store: locker,
    );
    await tester.pumpWidget(
      _host(
        CashAdjustForm(
          scope: _scope(flow: flow, store: locker),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _fillCash(tester);
    await _tapReview(tester);
    await tester.enterText(find.byKey(const Key('cash-amount')), '110');
    await tester.pumpAndSettle();
    final submit = tester.widget<FilledButton>(
      find.byKey(const Key('command-submit')),
    );
    expect(submit.onPressed, isNull);
    expect(inventory.posts, 0);
    expect(locker.value, isNull);
    expect(find.textContaining('تغيّرت البيانات'), findsOneWidget);
  });

  testWidgets('read-only inventory disables writes and saves nothing', (
    tester,
  ) async {
    final inventory = QuietInventory(null);
    await _pumpPage(tester, inventory, readOnly: true);
    for (final key in const [
      'inventory-weight',
      'inventory-item-edit',
      'inventory-cash-adjust',
    ]) {
      expect(
        tester.widget<FilledButton>(find.byKey(Key(key))).onPressed,
        isNull,
      );
    }
    expect(inventory.posts, 0);
    expect(find.textContaining('تم حفظ العملية بنجاح'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'the page holds the cards, three buttons, the table and alerts only '
      '(${brightness.name})',
      (tester) async {
        await _pumpPage(tester, QuietInventory(null), brightness: brightness);
        // The owner's order: weight, item, cash. In Arabic the first is on
        // the right.
        final weight = tester.getCenter(
          find.byKey(const Key('inventory-weight')),
        );
        final item = tester.getCenter(
          find.byKey(const Key('inventory-item-edit')),
        );
        final cash = tester.getCenter(
          find.byKey(const Key('inventory-cash-adjust')),
        );
        expect(weight.dx, greaterThan(item.dx));
        expect(item.dx, greaterThan(cash.dx));
        expect(find.text('إضافة أو تعديل وزنة'), findsOneWidget);
        expect(find.text('إضافة أو حذف صنف'), findsOneWidget);
        expect(find.text('إضافة أو تعديل نقدية'), findsOneWidget);
        final table = tester.getRect(find.byType(InventoryItemGridView));
        final alerts = tester.getRect(
          find.byKey(const Key('inventory-alerts')),
        );
        expect(weight.dy, lessThan(table.top));
        expect(alerts.top, greaterThanOrEqualTo(table.bottom));

        // Everything else that sat under the table is gone.
        for (final key in const [
          'inventory-search',
          'inventory-new-item',
          'inventory-totals',
          'inventory-cash',
          'inventory-held-original',
          'inventory-add',
          'inventory-remove',
          'inventory-correct',
          'inventory-receipt',
          'inventory-catalog-search',
          'inventory-denomination',
        ]) {
          expect(find.byKey(Key(key)), findsNothing, reason: key);
        }
        for (final text in const [
          'العمليات',
          'تعديل المخزون',
          'الكتالوج',
          'النقدية المتاحة',
          'أرصدة الذهب',
          'صنف جديد',
        ]) {
          expect(find.text(text), findsNothing, reason: text);
        }
        expect(find.byType(ExpansionTile), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('each button opens its form', (tester) async {
    await _pumpPage(tester, QuietInventory(null));
    await tester.tap(find.byKey(const Key('inventory-item-edit')));
    await tester.pumpAndSettle();
    expect(find.byType(ItemEditForm), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inventory-weight')));
    await tester.pumpAndSettle();
    expect(find.byType(WeightAdjustForm), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inventory-cash-adjust')));
    await tester.pumpAndSettle();
    expect(find.byType(CashAdjustForm), findsOneWidget);
  });

  testWidgets('an added item is on the table; a deleted one is not', (
    tester,
  ) async {
    await _pumpPage(tester, _NamedItems());
    expect(find.byKey(const Key('inventory-grid-row-أقفال')), findsOneWidget);
    expect(find.byKey(const Key('inventory-grid-row-دبل')), findsNothing);
    expect(find.byKey(const Key('inventory-grid-row-خواتم')), findsOneWidget);
    await tester.tap(find.byKey(const Key('inventory-weight')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('weight-type')));
    await tester.pumpAndSettle();
    expect(find.text('أقفال'), findsWidgets);
    expect(find.text('دبل'), findsNothing);
  });

  testWidgets('a row below zero shows count and weight with one minus sign', (
    tester,
  ) async {
    await _pumpPage(tester, _BelowZero());
    final cell = find.byKey(const Key('inventory-grid-cell-دبل-18'));
    expect(
      find.descendant(of: cell, matching: find.textContaining('−1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.textContaining('−3.00')),
      findsOneWidget,
    );
    expect(find.descendant(of: cell, matching: find.text('-1')), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('«تنبيهات» is closed with a red count and opens «الحسابات» '
        '(${brightness.name})', (tester) async {
      final inventory = _PagedTraders();
      await _pumpPage(tester, inventory, brightness: brightness);
      expect(inventory.reads, 2);
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('inventory-alerts'))),
      ).colorScheme;
      final badge = tester.widget<Container>(
        find.byKey(const Key('inventory-alerts-count')),
      );
      expect((badge.decoration! as BoxDecoration).color, scheme.errorContainer);
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory-alerts-count')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      // Closed until the owner opens it.
      expect(find.textContaining('لم تضاف إلى المخزون'), findsNothing);
      await tester.tap(find.text('تنبيهات'));
      await tester.pumpAndSettle();
      expect(find.text('وزنة محمود لم تضاف إلى المخزون'), findsOneWidget);
      expect(find.text('وزنة حسن لم تضاف إلى المخزون'), findsOneWidget);
      expect(find.textContaining('سيد'), findsNothing);
      await tester.tap(find.text('وزنة حسن لم تضاف إلى المخزون'));
      await tester.pumpAndSettle();
      // The alert opens the account of the trader it names.
      expect(find.textContaining('صفحة الحسابات: '), findsOneWidget);
      expect(
        find.text('صفحة الحسابات: cccccccc-cccc-4ccc-8ccc-ccccccccccc3'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with no alerts the count is zero and not red', (tester) async {
    await _pumpPage(tester, QuietInventory(null));
    final scheme = Theme.of(
      tester.element(find.byKey(const Key('inventory-alerts'))),
    ).colorScheme;
    final badge = tester.widget<Container>(
      find.byKey(const Key('inventory-alerts-count')),
    );
    expect((badge.decoration! as BoxDecoration).color, scheme.primaryContainer);
    await tester.tap(find.text('تنبيهات'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد تنبيهات.'), findsOneWidget);
  });

  testWidgets('opened at the foot of the page, the alerts come into view', (
    tester,
  ) async {
    await _pumpPage(tester, _PagedTraders());
    tester.view.physicalSize = const Size(390, 700);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('تنبيهات'),
      300,
      scrollable: _pageScroll,
    );
    await tester.tap(find.text('تنبيهات'));
    await tester.pumpAndSettle();
    // The page scrolls a moment after the section has opened.
    for (var look = 0; look < 4; look++) {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }
    final last = tester.getRect(find.text('وزنة حسن لم تضاف إلى المخزون'));
    expect(last.bottom, lessThanOrEqualTo(700));
    expect(tester.takeException(), isNull);
  });

  testWidgets('who cannot open «الحسابات» sees no alerts', (tester) async {
    final inventory = _PagedTraders();
    await _pumpPage(tester, inventory, traders: false);
    expect(find.byKey(const Key('inventory-alerts')), findsNothing);
    expect(find.text('تنبيهات'), findsNothing);
    expect(inventory.reads, 0);
  });

  testWidgets('cash settlement opens the existing payable workflow', (
    tester,
  ) async {
    final inventory = _TraderInventory();
    await tester.pumpWidget(
      _host(
        TraderScreen(
          gateway: inventory,
          statusGateway: QuietOpening(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: false,
          store: MemoryLocker(),
          settlementGateway: _CashSettlement(),
          sharePdf: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Owner feedback 2026-11-17: the page is «الحسابات», as in the old app.
    expect(find.text('الحسابات'), findsWidgets);
    expect(find.text('التجار والأمانات'), findsNothing);
    expect(find.byKey(const Key('trader-pending-banner')), findsOneWidget);
    expect(
      find.textContaining('أوزان لم يتم إضافتها إلى المخزون'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('trader-row-$traderId')));
    await tester.pumpAndSettle();
    // Owner answer of 2026-11-25: his account says how many grams were not
    // entered and offers «إضافة إلى المخزون».
    await tester.scrollUntilVisible(
      find.byKey(const Key('trader-add-to-stock')),
      300,
      scrollable: _pageScroll,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('trader-pending-weight')),
        matching: find.textContaining('وزنة لم تضاف إلى المخزون: '),
      ),
      findsOneWidget,
    );
    expect(find.text('إضافة إلى المخزون'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(
        const Key('trader-receipt-dddddddd-dddd-4ddd-8ddd-dddddddddddd'),
      ),
      300,
      scrollable: _pageScroll,
    );
    expect(
      find.byKey(
        const Key('trader-receipt-dddddddd-dddd-4ddd-8ddd-dddddddddddd'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('لم تتم إضافتها للمخزون'), findsWidgets);
    await tester.scrollUntilVisible(
      find.byKey(const Key('trader-obligation-$operationId')),
      300,
      scrollable: _pageScroll,
    );
    await tester.ensureVisible(
      find.byKey(const Key('trader-obligation-$operationId')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trader-obligation-$operationId')));
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseCashSettlementScreen), findsOneWidget);
    expect(find.text('سداد مستحق شراء'), findsOneWidget);
  });

  // Owner answer of 2026-11-25: the alert «هيفتح لي الحساب بتاعه».
  testWidgets('«الحسابات» opens on the trader an alert names', (tester) async {
    await tester.pumpWidget(
      _host(
        TraderScreen(
          gateway: _TraderInventory(),
          statusGateway: QuietOpening(),
          dayGateway: OpenDay(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: false,
          store: MemoryLocker(),
          sharePdf: (_) async {},
          initialTraderId: traderId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // No tap on his row: his account is open with the weight not entered.
    expect(find.byKey(const Key('trader-holding')), findsOneWidget);
    expect(find.byKey(const Key('trader-pending-weight')), findsOneWidget);
    expect(find.text('وزنة لم تضاف إلى المخزون: 3.00 جرام'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('trader-add-to-stock')))
          .onPressed,
      isNotNull,
    );
    // «إضافة إلى المخزون» takes his weight item by item (ADR 0054), not the
    // older transfer step.
    await tester.ensureVisible(find.byKey(const Key('trader-add-to-stock')));
    await tester.tap(find.byKey(const Key('trader-add-to-stock')));
    await tester.pumpAndSettle();
    expect(find.byType(TraderStockForm), findsOneWidget);
    expect(find.byType(OwnershipTransferForm), findsNothing);
    expect(find.text('وزنة تاجر الاختبار'), findsOneWidget);
    expect(find.text('عيار 21: 3.00 جرام و1 قطعة'), findsOneWidget);
    expect(find.byKey(const Key('trader-stock-item-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Owner answer of 2026-11-27: he pays a trader from the trader's account.
  testWidgets('a trader’s account offers «تسديد», which opens its form', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        TraderScreen(
          gateway: _TraderInventory(),
          statusGateway: QuietOpening(),
          dayGateway: OpenDay(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: false,
          store: MemoryLocker(),
          sharePdf: (_) async {},
          initialTraderId: traderId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('trader-pay')),
      300,
      scrollable: _pageScroll,
    );
    expect(find.widgetWithText(FilledButton, 'تسديد'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('trader-pay')));
    await tester.tap(find.byKey(const Key('trader-pay')));
    await tester.pumpAndSettle();
    expect(find.byType(TraderPaymentForm), findsOneWidget);
    expect(find.text('تسديد التاجر'), findsOneWidget);
    expect(find.text('حساب تاجر الاختبار'), findsOneWidget);
    // He is owed 150 pounds and no weight in this reading.
    expect(find.text('نقدية: 150 جنيه'), findsOneWidget);
    expect(find.byKey(const Key('pay-scrap-21')), findsOneWidget);
    expect(find.byKey(const Key('pay-cash-cash')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«تسديد» is off when the page is read-only', (tester) async {
    await tester.pumpWidget(
      _host(
        TraderScreen(
          gateway: _TraderInventory(),
          statusGateway: QuietOpening(),
          dayGateway: OpenDay(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: true,
          store: MemoryLocker(),
          sharePdf: (_) async {},
          initialTraderId: traderId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('trader-pay')),
      300,
      scrollable: _pageScroll,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('trader-pay')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('«الحسابات» holds the trader actions that left «الجرد الفوري»', (
    tester,
  ) async {
    Widget page({FinancialGateway? day}) => _host(
      TraderScreen(
        key: ValueKey(day),
        gateway: _TraderInventory(),
        statusGateway: QuietOpening(),
        dayGateway: day,
        userId: userId,
        shopId: shopId,
        shopName: 'متجر',
        readOnly: false,
        store: MemoryLocker(),
        sharePdf: (_) async {},
      ),
    );
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    // No open day: the actions wait, as every other write does.
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('trader-receipt')))
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(page(day: OpenDay()));
    await tester.pumpAndSettle();
    expect(find.text('استلام ذهب'), findsOneWidget);
    expect(find.text('شراء مقابل ذهب'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trader-receipt')));
    await tester.pumpAndSettle();
    expect(find.byType(InventoryReceiptForm), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trader-gold-buy')));
    await tester.pumpAndSettle();
    expect(find.byType(GoldAcquisitionForm), findsOneWidget);
  });

  testWidgets('inventory and open trader views refresh from shared ticks', (
    tester,
  ) async {
    final inventory = CountingInventory();
    final traders = CountingTraders();
    final ticks = ShopSyncTicks();
    await tester.pumpWidget(
      _host(
        InventoryScreen(
          gateway: inventory,
          statusGateway: QuietOpening(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: false,
          store: MemoryLocker(),
          syncTicks: ticks,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final inventoryLoads = inventory.loads;
    expect(inventoryLoads, greaterThan(0));
    ticks.apply({ShopSyncScope.inventory});
    await tester.pumpAndSettle();
    expect(inventory.loads, greaterThan(inventoryLoads));

    await tester.pumpWidget(
      _host(
        TraderScreen(
          gateway: traders,
          statusGateway: QuietOpening(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: false,
          store: MemoryLocker(),
          sharePdf: (_) async {},
          syncTicks: ticks,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final traderLoads = traders.loads;
    expect(traderLoads, greaterThan(0));
    ticks.apply({ShopSyncScope.trader});
    await tester.pumpAndSettle();
    expect(traders.loads, greaterThan(traderLoads));
    await tester.tap(find.byKey(const Key('trader-row-$traderId')));
    await tester.pumpAndSettle();
    expect(find.text('تاجر الاختبار'), findsWidgets);
    ticks.apply({ShopSyncScope.ledger});
    await tester.pumpAndSettle();
    expect(traders.loads, greaterThan(traderLoads + 1));
    expect(find.text('تاجر الاختبار'), findsWidgets);
  });
}
