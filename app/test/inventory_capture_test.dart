import 'dart:io';
import 'dart:ui' as ui;

import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/daily_ledger/application/opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_command_flow.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_quick_forms.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_screen.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_screen.dart';
import 'package:eldafttar/src/features/inventory/presentation/trader_stock_form.dart';
import 'package:eldafttar/src/features/onboarding/application/onboarding_store.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const dayId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const traderId = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const userId = 'owner-1';
const shopId = 'shop-1';

DayAnchor get day =>
    (DayAnchor.tryCreate(dayId, '2') as InventoryAccepted<DayAnchor>).value;

class _Guide implements OnboardingStore {
  _Guide({this.complete = false});
  final bool complete;

  @override
  Future<bool> isComplete(String path) async => complete;

  @override
  Future<int> readStep(String path) async => 0;

  @override
  Future<void> saveStep(String path, int step) async {}

  @override
  Future<void> markComplete(String path) async {}
}

class _Locker implements FinancialCommandLocker {
  @override
  Future<void> clear(String userId, String shopId, String key) async {}

  @override
  Future<PendingFinancialCommand?> read(String userId, String shopId) async =>
      null;

  @override
  Future<void> save(
    String userId,
    String shopId,
    PendingFinancialCommand command,
  ) async {}
}

class _Opening implements OpeningGateway {
  @override
  Future<ConfirmResult> confirm({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  }) => Future.error(UnimplementedError());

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
}

class _Day implements FinancialGateway {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(
        state: 'open',
        dayId: dayId,
        businessDate: '2026-10-04',
        dayVersion: 2,
      );

  @override
  Future<FinancialCommandResult> closeDay({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
  }) => Future.error(UnimplementedError());

  @override
  Future<FinancialCommandResult> openDay({
    required String callerUserId,
    required String idempotencyKey,
  }) => Future.error(UnimplementedError());

  @override
  Future<Map<String, Object?>> operation({
    required String callerUserId,
    required String operationId,
  }) => Future.error(UnimplementedError());

  @override
  Future<FinancialCommandResult> postTrade({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDraft draft,
  }) => Future.error(UnimplementedError());

  @override
  Future<FinancialCommandResult> retryPending({
    required String callerUserId,
    required PendingFinancialCommand command,
  }) => Future.error(UnimplementedError());
}

class _Inventory implements InventoryGateway {
  @override
  Future<InventoryTotals> totals({
    required String callerUserId,
    String? category,
    int? karat,
  }) async => InventoryTotals([
    InventoryBucket(
      category: 'worked_jewelry',
      karat: 21,
      quantities: QuantityTriple(
        availableMilligrams: BigInt.from(10000),
        pendingMilligrams: BigInt.from(2500),
        heldMilligrams: BigInt.from(4000),
        availableCount: BigInt.one,
        pendingCount: BigInt.one,
        heldCount: BigInt.one,
      ),
    ),
  ]);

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
  }) async => ReadPage.ready([
    TraderObligation(
      operationId: 'ffffffff-ffff-4fff-8fff-ffffffffffff',
      unit: 'egp_piastres',
      karat: null,
      original: BigInt.from(50000),
      remaining: BigInt.from(15050),
      createdAt: '2026-10-04T00:00:00Z',
      cursor: '2026-10-04T00:00:00Z|ffffffff-ffff-4fff-8fff-ffffffffffff',
    ),
  ], null);

  @override
  Future<StatusResult> catalogStatus({
    required String callerUserId,
    required String idempotencyKey,
  }) async => const StatusAbsent();

  @override
  Future<TraderPage> traders({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async => TraderPage([
    TraderSummary(
      id: traderId,
      displayName: 'تاجر الأمانة',
      phone: '01000000000',
      active: true,
      createdAt: '2026-10-04T00:00:00Z',
      cursor: '2026-10-04T00:00:00Z|$traderId',
    ),
  ], null);

  @override
  Future<TraderDetail> trader({
    required String callerUserId,
    required String traderId,
  }) async => TraderDetail(
    id: traderId,
    displayName: 'تاجر الأمانة',
    phone: '01000000000',
    note: 'أمانة مشغولات',
    active: true,
    createdAt: '2026-10-04T00:00:00Z',
    originalHeldMilligrams: BigInt.from(10000),
    currentHeldMilligrams: BigInt.from(4000),
    pendingReceiptCount: BigInt.zero,
    cashPayableRemainingPiastres: BigInt.from(15050),
    goldRemaining: [
      TraderGoldBalance(
        karat: 21,
        initialMilligrams: BigInt.from(5000),
        remainingMilligrams: BigInt.from(2000),
      ),
    ],
    buckets: [
      TraderHolding(
        category: 'worked_jewelry',
        karat: 21,
        originalMilligrams: BigInt.from(10000),
        originalCount: BigInt.one,
        currentMilligrams: BigInt.from(4000),
        currentCount: BigInt.one,
        pendingReceiptCount: BigInt.zero,
      ),
    ],
  );

  @override
  Future<TraderActivityPage> traderActivity({
    required String callerUserId,
    required String traderId,
    String? cursor,
  }) async => TraderActivityPage([
    TraderActivity(
      operationId: 'ffffffff-ffff-4fff-8fff-ffffffffffff',
      kind: 'inventory_receipt',
      shopSequence: '12',
      receiptId: null,
      createdAt: '2026-10-04T00:00:00Z',
      cursor: '2026-10-04T00:00:00Z|ffffffff-ffff-4fff-8fff-ffffffffffff',
    ),
  ], '2026-10-04T00:00:00Z|ffffffff-ffff-4fff-8fff-ffffffffffff');

  @override
  Future<FinancialCommandResult> postStored({
    required String callerUserId,
    required PendingFinancialCommand command,
  }) async => const FinancialUnknown();
}

/// Page list only. Text fields add their own [Scrollable]s.
Finder get _pageScroll => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable &&
      widget.axisDirection == AxisDirection.down &&
      !widget.excludeFromSemantics,
);

Widget _host(Widget child, Brightness brightness, GlobalKey capture) =>
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: child,
      builder: (context, page) => RepaintBoundary(key: capture, child: page),
    );

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final picture = await boundary.toImage();
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/m03-inventory-review/$name.png');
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

  for (final width in [320.0, 1440.0]) {
    for (final brightness in Brightness.values) {
      final suffix = '${width.toInt()}-${brightness.name}';
      testWidgets('inventory page $suffix', (tester) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final capture = GlobalKey();
        await tester.pumpWidget(
          _host(
            InventoryScreen(
              gateway: _Inventory(),
              statusGateway: _Opening(),
              dayGateway: _Day(),
              userId: userId,
              shopId: shopId,
              shopName: 'متجر تجريبي',
              readOnly: false,
              onboardingStore: _Guide(complete: true),
              store: _Locker(),
            ),
            brightness,
            capture,
          ),
        );
        await tester.pumpAndSettle();
        await _capture(tester, capture, 'inventory-$suffix');
        // Owner feedback of 2026-11-24: the three buttons above the table and
        // none of the old blocks under it.
        expect(
          find.byKey(const Key('inventory-quick-actions')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('inventory-available')), findsNothing);
        expect(find.byKey(const Key('inventory-pending')), findsNothing);
        expect(find.byKey(const Key('inventory-held')), findsNothing);
        expect(tester.takeException(), isNull);
      }, timeout: const Timeout(Duration(minutes: 2)));

      testWidgets('trader detail $suffix', (tester) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final capture = GlobalKey();
        await tester.pumpWidget(
          _host(
            TraderScreen(
              gateway: _Inventory(),
              statusGateway: _Opening(),
              dayGateway: _Day(),
              userId: userId,
              shopId: shopId,
              shopName: 'متجر تجريبي',
              readOnly: false,
              onboardingStore: _Guide(complete: true),
              store: _Locker(),
              sharePdf: (_) async {},
            ),
            brightness,
            capture,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('trader-row-$traderId')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('trader-holding')),
          300,
          scrollable: _pageScroll,
        );
        await _capture(tester, capture, 'trader-$suffix');
        expect(find.textContaining('ما زال في الحيازة'), findsOneWidget);
      }, timeout: const Timeout(Duration(minutes: 2)));

      testWidgets('reviewed item $suffix', (tester) async {
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final capture = GlobalKey();
        final flow = InventoryCommandFlow(
          gateway: _Inventory(),
          statusGateway: _Opening(),
          store: _Locker(),
        );
        await tester.pumpWidget(
          _host(
            ItemEditForm(
              scope: InventoryFormScope(
                flow: flow,
                userId: userId,
                shopId: shopId,
                readOnly: false,
                day: day,
                reloadDay: () async => day,
              ),
            ),
            brightness,
            capture,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('item-operation')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('إضافة').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('item-name')), 'نص طقم');
        await tester.ensureVisible(find.byKey(const Key('command-review')));
        await tester.tap(find.byKey(const Key('command-review')));
        await tester.pumpAndSettle();
        await _capture(tester, capture, 'item-review-$suffix');
        expect(find.text('إضافة صنف: نص طقم'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, timeout: const Timeout(Duration(minutes: 2)));

      // Owner answer of 2026-11-25 (B7): «إضافة إلى المخزون» on a trader's
      // account, his weight entered item by item and reviewed.
      testWidgets(
        'trader weight by item $suffix',
        (tester) async {
          tester.view.physicalSize = Size(width, 1100);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final capture = GlobalKey();
          await tester.pumpWidget(
            _host(
              TraderStockForm(
                scope: InventoryFormScope(
                  flow: InventoryCommandFlow(
                    gateway: _Inventory(),
                    statusGateway: _Opening(),
                    store: _Locker(),
                  ),
                  userId: userId,
                  shopId: shopId,
                  readOnly: false,
                  day: day,
                  reloadDay: () async => day,
                ),
                traderName: 'محمود',
                receipts: [
                  ReceiptSnapshot(
                    id: 'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
                    ownerKind: 'trader',
                    policy: 'custody',
                    traderId: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
                    counterpartyName: 'محمود',
                    productId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa01',
                    lotId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb01',
                    category: 'worked_jewelry',
                    karat: 21,
                    remainingMilligrams: BigInt.from(100000),
                    remainingCount: BigInt.from(20),
                    productName: 'وزنة',
                  ),
                ],
              ),
              brightness,
              capture,
            ),
          );
          await tester.pumpAndSettle();
          Future<void> line(int index, String item, String g, String c) async {
            await tester.ensureVisible(
              find.byKey(Key('trader-stock-item-$index')),
            );
            await tester.tap(find.byKey(Key('trader-stock-item-$index')));
            await tester.pumpAndSettle();
            await tester.tap(find.text(item).last);
            await tester.pumpAndSettle();
            await tester.enterText(
              find.byKey(Key('trader-stock-grams-$index')),
              g,
            );
            await tester.enterText(
              find.byKey(Key('trader-stock-count-$index')),
              c,
            );
            await tester.pumpAndSettle();
          }

          await line(0, 'خواتم', '50', '10');
          await tester.ensureVisible(
            find.byKey(const Key('trader-stock-add-line')),
          );
          await tester.tap(find.byKey(const Key('trader-stock-add-line')));
          await tester.pumpAndSettle();
          await line(1, 'حلقان', '30', '6');
          await tester.ensureVisible(find.byKey(const Key('command-review')));
          await tester.tap(find.byKey(const Key('command-review')));
          await tester.pumpAndSettle();
          await _capture(tester, capture, 'trader-stock-$suffix');
          expect(
            find.text('يُسجَّل لحساب محمود: 80.00 جرام عيار 21'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );

      // Owner answers of 2026-11-25: he enters the count of a bullion item
      // and the weight follows; in «خصم» the count starts at zero.
      testWidgets('weight by count $suffix', (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final capture = GlobalKey();
        await tester.pumpWidget(
          _host(
            WeightAdjustForm(
              scope: InventoryFormScope(
                flow: InventoryCommandFlow(
                  gateway: _Inventory(),
                  statusGateway: _Opening(),
                  store: _Locker(),
                ),
                userId: userId,
                shopId: shopId,
                readOnly: false,
                day: day,
                reloadDay: () async => day,
              ),
              denominations: [
                CatalogDenomination(
                  id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
                  label: '0.25 جرام',
                  nominalMilligrams: BigInt.from(250),
                  active: true,
                  createdAt: '2026-11-25T10:00:00Z',
                ),
              ],
            ),
            brightness,
            capture,
          ),
        );
        await tester.pumpAndSettle();
        for (final choice in const [
          (Key('weight-operation'), 'خصم'),
          (Key('weight-type'), 'سبائك'),
          (Key('weight-bullion-item'), '0.25 جرام'),
        ]) {
          await tester.tap(find.byKey(choice.$1));
          await tester.pumpAndSettle();
          await tester.tap(find.text(choice.$2).last);
          await tester.pumpAndSettle();
        }
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('weight-count-24')))
              .controller!
              .text,
          '0',
        );
        await tester.enterText(find.byKey(const Key('weight-count-24')), '4');
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('weight-computed-24')),
            matching: find.text('1.00'),
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byKey(const Key('command-review')));
        await tester.tap(find.byKey(const Key('command-review')));
        await tester.pumpAndSettle();
        await _capture(tester, capture, 'weight-by-count-$suffix');
        expect(
          find.text('خصم 1.00 جرام و4 قطعة: 0.25 جرام عيار 24'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }, timeout: const Timeout(Duration(minutes: 2)));

      // Owner, 2026-11-24: a bullion or coin weight goes to the item he
      // chooses. The two states the form shows when the item is missing.
      for (final withItem in [true, false]) {
        testWidgets('weight needs its item '
            '${withItem ? 'not chosen' : 'none yet'} $suffix', (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final capture = GlobalKey();
          await tester.pumpWidget(
            _host(
              WeightAdjustForm(
                scope: InventoryFormScope(
                  flow: InventoryCommandFlow(
                    gateway: _Inventory(),
                    statusGateway: _Opening(),
                    store: _Locker(),
                  ),
                  userId: userId,
                  shopId: shopId,
                  readOnly: false,
                  day: day,
                  reloadDay: () async => day,
                ),
                denominations: [
                  if (withItem)
                    CatalogDenomination(
                      id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
                      label: '100.00 جرام',
                      nominalMilligrams: BigInt.from(100000),
                      active: true,
                      createdAt: '2026-11-24T10:00:00Z',
                    ),
                ],
              ),
              brightness,
              capture,
            ),
          );
          await tester.pumpAndSettle();
          for (final choice in const [
            (Key('weight-operation'), 'خصم'),
            (Key('weight-type'), 'سبائك'),
          ]) {
            await tester.tap(find.byKey(choice.$1));
            await tester.pumpAndSettle();
            await tester.tap(find.text(choice.$2).last);
            await tester.pumpAndSettle();
          }
          if (withItem) {
            await tester.ensureVisible(find.byKey(const Key('command-review')));
            await tester.tap(find.byKey(const Key('command-review')));
            await tester.pumpAndSettle();
          }
          await _capture(
            tester,
            capture,
            'weight-${withItem ? 'item-missing' : 'no-item'}-$suffix',
          );
          expect(
            find.byKey(const Key('weight-no-item')),
            withItem ? findsNothing : findsOneWidget,
          );
          expect(
            find.text('اختر الصنف.'),
            withItem ? findsOneWidget : findsNothing,
          );
          expect(tester.takeException(), isNull);
        }, timeout: const Timeout(Duration(minutes: 2)));
      }

      testWidgets(
        'inventory without guidance $suffix',
        (tester) async {
          tester.view.physicalSize = Size(width, 1100);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final capture = GlobalKey();
          await tester.pumpWidget(
            _host(
              InventoryScreen(
                gateway: _Inventory(),
                statusGateway: _Opening(),
                dayGateway: _Day(),
                userId: userId,
                shopId: shopId,
                shopName: 'متجر تجريبي',
                readOnly: false,
                onboardingStore: _Guide(),
                store: _Locker(),
              ),
              brightness,
              capture,
            ),
          );
          await _capture(tester, capture, 'guide-$suffix');
          expect(find.byKey(const Key('onboarding-guide')), findsNothing);
          expect(find.byKey(const Key('onboarding-skip')), findsNothing);
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );
    }
  }
}
