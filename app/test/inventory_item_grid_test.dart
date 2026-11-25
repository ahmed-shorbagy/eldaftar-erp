// «الجرد الفوري»: item × karat table, karat order and insights (ADR 0043).
import 'package:eldafttar/src/features/daily_ledger/domain/jewelry_items.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:eldafttar/src/features/inventory/data/inventory_codec.dart';
import 'package:eldafttar/src/features/inventory/domain/inventory_models.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_figures.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_widget_test.dart'
    show MemoryLocker, QuietInventory, QuietOpening, shopId, userId;

const _contract = {
  'rows': [
    {
      'item_name': 'سلاسل',
      'karat': 21,
      'count': '2',
      'count_known': true,
      'milligrams': '9500',
    },
    {
      'item_name': 'خواتم',
      'karat': 18,
      'count': '3',
      'count_known': true,
      'milligrams': '4250',
    },
    {
      'item_name': 'خواتم',
      'karat': 21,
      'count': '12',
      'count_known': true,
      'milligrams': '45230',
    },
    {
      'item_name': 'دبل',
      'karat': 22,
      'count': '0',
      'count_known': false,
      'milligrams': '3000',
    },
    {
      'item_name': 'رصيد افتتاحي مجمّع',
      'karat': 14,
      'count': '1',
      'count_known': true,
      'milligrams': '2000',
    },
  ],
  'scrap': [
    {'karat': 21, 'milligrams': '100000'},
  ],
  'karats': [14, 18, 21, 22],
};

QuantityTriple _q(int mg, int? count) => QuantityTriple(
  availableMilligrams: BigInt.from(mg),
  pendingMilligrams: BigInt.zero,
  heldMilligrams: BigInt.zero,
  availableCount: count == null ? null : BigInt.from(count),
  pendingCount: count == null ? null : BigInt.zero,
  heldCount: count == null ? null : BigInt.zero,
);

class _GridInventory extends QuietInventory {
  _GridInventory({this.fail = false}) : super(null);
  final bool fail;
  final lotQueries = <({String? category, int? karat, String? query})>[];

  @override
  Future<InventoryItemGrid> itemGrid({required String callerUserId}) async {
    if (fail) throw const InventoryReadException('unavailable');
    return parseInventoryItemGrid(_contract);
  }

  @override
  Future<InventoryTotals> totals({
    required String callerUserId,
    String? category,
    int? karat,
  }) async => InventoryTotals(
    [
      InventoryBucket(
        category: 'worked_jewelry',
        karat: 21,
        quantities: _q(54730, 14),
      ),
      InventoryBucket(
        category: 'worked_jewelry',
        karat: 18,
        quantities: _q(4250, 3),
      ),
      InventoryBucket(
        category: 'scrap',
        karat: 21,
        quantities: _q(100000, null),
      ),
      InventoryBucket(category: 'bullion', karat: 24, quantities: _q(8000, 1)),
      InventoryBucket(category: 'coin', karat: 21, quantities: _q(16000, 2)),
    ],
    denominationRows: [
      InventoryDenominationRow(
        denominationId: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
        label: 'سبيكة 5 جرام',
        nominalMilligrams: BigInt.from(5000),
        milligrams: BigInt.from(10000),
        count: BigInt.two,
      ),
      InventoryDenominationRow(
        denominationId: null,
        label: 'سبيكة بلا فئة',
        nominalMilligrams: BigInt.zero,
        milligrams: BigInt.from(3000),
        count: BigInt.one,
      ),
    ],
  );

  @override
  Future<LotPage> lots({
    required String callerUserId,
    String? category,
    int? karat,
    String? stockClass,
    String? query,
    String? cursor,
  }) async {
    lotQueries.add((category: category, karat: karat, query: query));
    return const LotPage([], null);
  }
}

Future<_GridInventory> _pump(
  WidgetTester tester, {
  double width = 390,
  Brightness brightness = Brightness.light,
  _GridInventory? gateway,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final inventory = gateway ?? _GridInventory();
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
        gateway: inventory,
        statusGateway: QuietOpening(),
        userId: userId,
        shopId: shopId,
        shopName: 'متجر',
        readOnly: true,
        store: MemoryLocker(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return inventory;
}

/// Jumps the card carousel to the page that holds [id] (four cards a page at
/// desktop width); page snapping makes small test drags spring back.
Future<void> _revealFigure(WidgetTester tester, String id) async {
  final position = tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('inventory-figures-page')),
          matching: find.byType(Scrollable),
        ),
      )
      .position;
  final page = inventoryDefaultFigureOrder.indexOf(id) ~/ 4;
  position.jumpTo(
    (page * position.viewportDimension).clamp(0, position.maxScrollExtent),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('domain', () {
    test('codec reads the contract and orders built-in items first', () {
      final grid = parseInventoryItemGrid(_contract);
      // Owner feedback 2026-11-24: coins left the table for their own cards.
      expect(grid.rows.map((row) => row.itemName).take(11).toList(), [
        'محابس',
        'توينز',
        'غوايش',
        'سلاسل',
        'انسيالات',
        'حلقان',
        'اساور',
        'تعاليق',
        'كوليهات',
        'دبل',
        'خواتم',
      ]);
      expect(grid.rows.last.itemName, 'رصيد افتتاحي مجمّع');
      final rings = grid.rows.singleWhere((row) => row.itemName == 'خواتم');
      expect(rings.cells[21]!.count, BigInt.from(12));
      expect(grid.scrapByKarat[21], BigInt.from(100000));
      expect(grid.totals[21]!.count, BigInt.from(14));
      expect(grid.totals[21]!.milligrams, BigInt.from(54730));
      expect(grid.totals[22]!.countKnown, isFalse);
    });
    test('the legacy pooled name joins the pooled opening row (O2)', () {
      InventoryGridCell cell(int mg, int count) => InventoryGridCell(
        count: BigInt.from(count),
        countKnown: true,
        milligrams: BigInt.from(mg),
      );
      final rows = orderInventoryGridRows([
        InventoryGridRow(
          itemName: 'رصيد سابق مجمّع',
          cells: {21: cell(2000, 2)},
        ),
        InventoryGridRow(
          itemName: pooledOpeningItemName,
          cells: {21: cell(1000, 1)},
        ),
      ]);
      expect(rows.where((row) => row.itemName == 'رصيد سابق مجمّع'), isEmpty);
      final pooled = rows.last;
      expect(pooled.itemName, pooledOpeningItemName);
      expect(pooled.cells[21]!.milligrams, BigInt.from(3000));
      expect(pooled.cells[21]!.count, BigInt.from(3));
      expect(isPooledOpeningItem('رصيد سابق مجمّع'), isTrue);
      expect(isPooledOpeningItem('خاتم'), isFalse);
    });
    test('visible karats: first two, all when expanded', () {
      expect(visibleInventoryKarats([18, 21, 22, 14], expanded: false), [
        18,
        21,
      ]);
      expect(visibleInventoryKarats([18, 21, 22, 14], expanded: true), [
        18,
        21,
        22,
        14,
      ]);
      expect(visibleInventoryKarats([22, 14, 18, 21], expanded: false), [
        22,
        14,
      ]);
    });
    test('a bad saved order gives the default', () {
      expect(parseInventoryKaratOrder(['18', '18', '21', '22']), [
        18,
        21,
        22,
        14,
      ]);
      expect(parseInventoryKaratOrder(['24', '18', '21', '22']), [
        18,
        21,
        22,
        14,
      ]);
      expect(parseInventoryKaratOrder(null), [18, 21, 22, 14]);
      expect(parseInventoryKaratOrder(['22', '14', '18', '21']), [
        22,
        14,
        18,
        21,
      ]);
    });
  });

  testWidgets('default shows 18 and 21; the chip adds 22 and 14 and stays', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('الأصناف حسب العيار'), findsOneWidget);
    expect(find.text('عيار 18'), findsWidgets);
    expect(find.text('عيار 21'), findsWidgets);
    expect(
      find.descendant(
        of: find.byKey(const Key('inventory-grid-header')),
        matching: find.text('عيار 22'),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('inventory-grid-more-karats')));
    await tester.pumpAndSettle();
    for (final karat in [22, 14]) {
      expect(
        find.descendant(
          of: find.byKey(const Key('inventory-grid-header')),
          matching: find.text('عيار $karat'),
        ),
        findsOneWidget,
      );
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('inventory_karat_expanded_$shopId'), isTrue);
    await _pump(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('inventory-grid-header')),
        matching: find.text('عيار 14'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a saved order puts 22 and 14 first', (tester) async {
    SharedPreferences.setMockInitialValues({
      'inventory_karat_order_$shopId': ['22', '14', '18', '21'],
    });
    await _pump(tester);
    final header = find.byKey(const Key('inventory-grid-header'));
    expect(
      find.descendant(of: header, matching: find.text('عيار 22')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: header, matching: find.text('عيار 18')),
      findsNothing,
    );
  });

  testWidgets('the order sheet saves a new order', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('inventory-grid-order')));
    await tester.pumpAndSettle();
    expect(find.text('أول عيارين يظهران دائمًا.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inventory-karat-up-22')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inventory-karat-up-22')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inventory-karat-order-save')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('inventory_karat_order_$shopId'), [
      '22',
      '18',
      '21',
      '14',
    ]);
    expect(
      find.descendant(
        of: find.byKey(const Key('inventory-grid-header')),
        matching: find.text('عيار 22'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('cells, unknown counts, scrap and totals rows', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('inventory-grid-more-karats')));
    await tester.pumpAndSettle();
    final ring21 = find.byKey(const Key('inventory-grid-cell-خواتم-21'));
    await tester.ensureVisible(ring21);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: ring21, matching: find.text('12')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: ring21, matching: find.text('45.23')),
      findsOneWidget,
    );
    final unknown = find.byKey(const Key('inventory-grid-cell-دبل-22'));
    await tester.ensureVisible(unknown);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: unknown, matching: find.text('—')),
      findsOneWidget,
    );
    // Owner feedback 2026-11-24: the table holds items only. Coins and scrap
    // have their cards, and the total row is gone.
    final table = find.byKey(const Key('inventory-grid'));
    expect(find.byKey(const Key('inventory-grid-scrap')), findsNothing);
    expect(find.byKey(const Key('inventory-grid-total')), findsNothing);
    expect(find.byKey(const Key('inventory-grid-row-جنيهات')), findsNothing);
    for (final gone in ['كسر', 'الإجمالي', 'جنيهات']) {
      expect(
        find.descendant(of: table, matching: find.text(gone)),
        findsNothing,
      );
    }
    expect(find.text('رصيد افتتاحي (بدون صنف)'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('inventory-grid')),
        matching: find.textContaining('مشغولات'),
      ),
      findsNothing,
    );
  });

  test('figure values follow the old-app carousel order', () {
    final figures = inventoryFigures(
      [
        (
          category: 'worked_jewelry',
          karat: 21,
          milligrams: BigInt.from(54730),
          count: BigInt.from(14),
        ),
        (
          category: 'worked_jewelry',
          karat: 18,
          milligrams: BigInt.from(4250),
          count: BigInt.from(3),
        ),
        (
          category: 'scrap',
          karat: 21,
          milligrams: BigInt.from(100000),
          count: null,
        ),
        (
          category: 'bullion',
          karat: 24,
          milligrams: BigInt.from(8000),
          count: BigInt.one,
        ),
        (
          category: 'coin',
          karat: 21,
          milligrams: BigInt.from(16000),
          count: BigInt.two,
        ),
      ],
      const {},
      traderWeights: [(karat: 18, milligrams: BigInt.from(7000))],
    );
    // Owner feedback 2026-11-24: 22 and 14 always show, coins have cards,
    // scrap has 22, 14 and 24, «وزنة التجار» follows «اجمالي الوزنة 21», and
    // the cash-to-weight card is gone. Owner answers 2026-11-25: «(مع الكسر)»
    // is gone and «الوزنة الأصلية» follows «وزنة التجار».
    expect(figures.map((figure) => figure.id).toList(), [
      'karat_18',
      'karat_21',
      'karat_22',
      'karat_14',
      'bullion_count',
      'bullion_weight',
      'coin_count',
      'coin_weight',
      'cash',
      'scrap_18',
      'scrap_21',
      'scrap_22',
      'scrap_14',
      'scrap_24',
      'scrap_as_21',
      'weight_21',
      'trader_weight',
      'original_weight',
    ]);
    expect(figures.map((figure) => figure.id), inventoryDefaultFigureOrder);
    expect(
      figures.firstWhere((f) => f.id == 'karat_22').milligrams,
      BigInt.zero,
    );
    expect(figures.firstWhere((f) => f.id == 'scrap_24').label, 'الكسر 24');
    expect(figures.firstWhere((f) => f.id == 'coin_count').count, BigInt.two);
    expect(
      figures.firstWhere((f) => f.id == 'coin_weight').milligrams,
      BigInt.from(16000),
    );
    expect(
      [
        for (final figure in figures)
          if (figure.detail) figure.id,
      ],
      ['bullion_count', 'bullion_weight', 'coin_count', 'coin_weight', 'cash'],
    );
    expect(
      [
        for (final figure in figures)
          if (figure.convertible) figure.id,
      ],
      ['scrap_as_21', 'weight_21', 'trader_weight', 'original_weight'],
    );
    // «التحييف»: 7.00 g of 18 is 6.00 g as 21 and 5.25 g as 24; 100 g of 21
    // scrap is 116.67 g as 18.
    final trader = figures.firstWhere((f) => f.id == 'trader_weight');
    expect(trader.label, 'وزنة التجار 21');
    expect(trader.milligrams, BigInt.from(6000));
    expect(inventoryFigureMilligrams(trader, 24), BigInt.from(5250));
    expect(inventoryFigureLabel(trader, 24), 'وزنة التجار 24');
    final scrapTotal = figures.firstWhere((f) => f.id == 'scrap_as_21');
    expect(inventoryFigureMilligrams(scrapTotal, 21), BigInt.from(100000));
    expect(inventoryFigureMilligrams(scrapTotal, 18), BigInt.from(116670));
    expect(inventoryFigureLabel(scrapTotal, 18), 'اجمالي الكسر 18');
    expect(
      figures.firstWhere((f) => f.id == 'karat_18').milligrams,
      BigInt.from(4250),
    );
    // Jewelry only (C-D5): coins are not part of «عيار 21».
    expect(
      figures.firstWhere((f) => f.id == 'karat_21').milligrams,
      BigInt.from(54730),
    );
    expect(
      figures.firstWhere((f) => f.id == 'bullion_count').count,
      BigInt.one,
    );
    expect(
      figures.firstWhere((f) => f.id == 'bullion_weight').milligrams,
      BigInt.from(8000),
    );
    expect(figures.firstWhere((f) => f.id == 'cash').count, BigInt.zero);
    expect(
      figures.firstWhere((f) => f.id == 'scrap_21').milligrams,
      BigInt.from(100000),
    );
    // Everything in the shop (owner answer of 2026-11-25: «الكسر والمشغولات
    // والسبايك والجنيهات كله على بعضه»), Σ(mg × karat) ÷ 21 rounded half-up
    // to centigrams: (4250×18 + 54730×21 + 8000×24 + 16000×21 + 100000×21)
    // ÷ 21 = 183.5157 g → 183.520.
    final total = figures.firstWhere((f) => f.id == 'weight_21');
    expect(total.label, 'اجمالي الوزنة 21');
    expect(total.milligrams, BigInt.from(183520));
    // «الوزنة الأصلية»: the same without the traders' weight, 7.00 g of 18
    // (6.00 g as 21): 177.5157 g → 177.520.
    final original = figures.firstWhere((f) => f.id == 'original_weight');
    expect(original.label, 'الوزنة الأصلية 21');
    expect(original.milligrams, BigInt.from(177520));
    expect(inventoryFigureLabel(original, 18), 'الوزنة الأصلية 18');
    // 177.5157 g as 21 is 207.1016 g as 18.
    expect(inventoryFigureMilligrams(original, 18), BigInt.from(207100));
    expect(figures.any((f) => f.id == 'weight_21_with_scrap'), isFalse);
    expect(figures.any((f) => f.label.contains('مع الكسر')), isFalse);
    expect(figures.any((f) => f.id == 'weight_21_with_cash'), isFalse);
  });

  test('a saved card order keeps known cards and appends the rest', () {
    expect(parseInventoryFigureOrder(null), inventoryDefaultFigureOrder);
    final saved = parseInventoryFigureOrder([
      'cash',
      'weight_21_with_cash',
      'cash',
      'karat_21',
    ]);
    expect(saved.take(3), ['cash', 'karat_21', 'karat_18']);
    expect(saved.toSet(), inventoryDefaultFigureOrder.toSet());
    expect(saved.length, inventoryDefaultFigureOrder.length);
  });

  testWidgets('a total card converts to the chosen karat («التحييف»)', (
    tester,
  ) async {
    await _pump(tester, width: 1280);
    final card = find.byKey(const Key('inventory-figure-scrap_as_21'));
    await _revealFigure(tester, 'scrap_as_21');
    expect(
      find.descendant(of: card, matching: find.text('اجمالي الكسر 21')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('100.00')),
      findsOneWidget,
    );
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('التحييف إلى عيار'), findsOneWidget);
    for (final karat in [14, 18, 21, 22, 24]) {
      expect(find.byKey(Key('inventory-convert-$karat')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('inventory-convert-18')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.text('اجمالي الكسر 18')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('116.67')),
      findsOneWidget,
    );
  });

  testWidgets('bullion, coin and cash cards open their details', (
    tester,
  ) async {
    await _pump(tester, width: 1280);
    Future<void> open(String id) async {
      final card = find.byKey(Key('inventory-figure-$id'));
      await _revealFigure(tester, id);
      await tester.tap(card);
      await tester.pumpAndSettle();
    }

    await open('bullion_count');
    expect(find.text('سبيكة 5 جرام'), findsOneWidget);
    expect(find.text('2 قطعة'), findsOneWidget);
    expect(find.text('سبائك بدون صنف'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail-close')));
    await tester.pumpAndSettle();

    await open('bullion_weight');
    expect(find.text('10.00 جرام'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail-close')));
    await tester.pumpAndSettle();

    await open('coin_count');
    expect(find.text('لا توجد جنيهات.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail-close')));
    await tester.pumpAndSettle();

    await open('cash');
    expect(find.text('وسائل الدفع'), findsOneWidget);
  });

  testWidgets('«ترتيب الكروت» saves the new order on the device', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('inventory-figures-order')));
    await tester.pumpAndSettle();
    expect(find.text('ترتيب الكروت'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inventory-figure-up-karat_21')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inventory-figure-order-save')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('inventory_figure_order_$shopId')!.take(2), [
      'karat_21',
      'karat_18',
    ]);
    final first = tester.getCenter(
      find.byKey(const Key('inventory-figure-karat_21')),
    );
    final second = tester.getCenter(
      find.byKey(const Key('inventory-figure-karat_18')),
    );
    expect(first.dx, greaterThan(second.dx));
  });

  testWidgets('figure carousel shows the first tiles and cash calculator', (
    tester,
  ) async {
    await _pump(tester, width: 1280);
    expect(find.byKey(const Key('inventory-figures')), findsOneWidget);
    Finder tile(String name, String text) => find.descendant(
      of: find.byKey(Key('inventory-figure-$name')),
      matching: find.text(text),
    );
    expect(tile('karat_18', '4.25'), findsOneWidget);
    expect(tile('karat_21', '54.73'), findsOneWidget);
    await _revealFigure(tester, 'bullion_count');
    expect(tile('bullion_count', '1'), findsOneWidget);
    expect(tile('bullion_weight', '8.00'), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('U11: figure tiles fit their slot at ${scale}x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: InventoryFigureCarousel(
                  figures: [
                    InventoryFigure(
                      id: 'weight_21',
                      label: 'اجمالي الوزنة 21',
                      milligrams: BigInt.from(12345670),
                    ),
                    InventoryFigure(
                      id: 'karat_18',
                      label: 'عيار 18',
                      milligrams: BigInt.from(4250),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final slot = tester.getSize(
        find.byKey(const Key('inventory-figures-page')),
      );
      // No tall empty band under the value (the slot used to be 148 px).
      expect(slot.height, lessThanOrEqualTo(scale == 1 ? 100 : 184));
    });
  }

  // Regression (2026-11-11 device pass): the list was reversed, so in RTL
  // the first figure («عيار 18», ADR 0044 C-D5) sat on the far left.
  testWidgets('the first figure is the rightmost tile in RTL', (tester) async {
    tester.view.physicalSize = const Size(375, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: InventoryFigureCarousel(
              figures: [
                InventoryFigure(
                  id: 'karat_18',
                  label: 'عيار 18',
                  milligrams: BigInt.from(1000),
                ),
                InventoryFigure(
                  id: 'karat_21',
                  label: 'عيار 21',
                  milligrams: BigInt.from(2000),
                ),
                InventoryFigure(
                  id: 'bullion_count',
                  label: 'عدد السبائك',
                  milligrams: BigInt.zero,
                  count: BigInt.one,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final first = tester.getCenter(
      find.byKey(const Key('inventory-figure-karat_18')),
    );
    final second = tester.getCenter(
      find.byKey(const Key('inventory-figure-karat_21')),
    );
    expect(first.dx, greaterThan(second.dx));
    expect(first.dx, greaterThan(375 / 2));
  });

  testWidgets('a failed table read keeps the page and offers a retry', (
    tester,
  ) async {
    await _pump(tester, gateway: _GridInventory(fail: true));
    expect(find.text('تعذر تحميل جدول الأصناف. أعد المحاولة.'), findsOneWidget);
    expect(find.byKey(const Key('inventory-grid-retry')), findsOneWidget);
    // The rest of the page stays: the three buttons above the table.
    expect(find.byKey(const Key('inventory-quick-actions')), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('375 px fits two karats without scroll (${brightness.name})', (
      tester,
    ) async {
      await _pump(tester, width: 375, brightness: brightness);
      expect(find.byKey(const Key('inventory-grid-scroll')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('inventory-grid-more-karats')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a 375 px phone fits four karats without scroll', (tester) async {
    await _pump(tester, width: 375);
    await tester.tap(find.byKey(const Key('inventory-grid-more-karats')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inventory-grid-scroll')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop width shows four karats without scroll', (tester) async {
    await _pump(tester, width: 1280);
    await tester.tap(find.byKey(const Key('inventory-grid-more-karats')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inventory-grid-scroll')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
