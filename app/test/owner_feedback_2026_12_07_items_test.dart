// Owner note A10 of 2026-12-07: «عاوز أشتري سبيكة 50 ملقتش خانة الـ 50 مع إني
// أنا مزودها في خانة الأصناف». The sale and purchase picker offers the shop's
// own items only, read each time it opens, lightest first; when they cannot be
// read it says so and never falls back to the app's ready list. M0 found the
// edit, exchange and fallback paths opening the form with no item reader.
import 'dart:async';
import 'dart:io';

import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/nominal_weight_suggestions.dart';
import 'package:eldafttar/src/features/inventory/application/inventory_gateway.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';

const _readyListBar = 'سبيكة ربع جرام';

List<CatalogDenomination> _hisBars() => [
  // Newest first, as the server returns them.
  tradeDenom(
    id: '00000000-0000-4000-8000-000000000003',
    label: '100.00 جرام',
    nominalMilligrams: BigInt.from(100000),
  ),
  tradeDenom(
    id: '00000000-0000-4000-8000-000000000002',
    label: '50.00 جرام',
    nominalMilligrams: BigInt.from(50000),
  ),
  tradeDenom(
    id: '00000000-0000-4000-8000-000000000001',
    label: '0.25 جرام',
    nominalMilligrams: BigInt.from(250),
  ),
];

class _GatedCatalog extends Batch2Catalog {
  _GatedCatalog() : super(denomPage: ReadPage.ready(_hisBars(), null));
  final gate = Completer<void>();

  @override
  Future<ReadPage<CatalogDenomination>> denominations({
    required String callerUserId,
    String? query,
    String? cursor,
  }) async {
    await gate.future;
    return super.denominations(callerUserId: callerUserId, cursor: cursor);
  }
}

Future<void> _openBars(WidgetTester tester) async {
  await chooseTradeItem(tester, 'سبائك');
}

List<String> _chipLabels(WidgetTester tester) {
  final labels = <String>[];
  for (
    var i = 0;
    find.byKey(Key('nominal-select-$i')).evaluate().isNotEmpty;
    i++
  ) {
    labels.add(
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(Key('nominal-select-$i')),
              matching: find.byType(Text),
            ),
          )
          .first
          .data!,
    );
  }
  return labels;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('his items are listed from the lightest to the heaviest', () {
    final listed = nominalSuggestionsFor(
      category: 'bullion',
      shopItemsOnly: true,
      catalog: const [
        CatalogNominalChoice(
          label: '100.00 جرام',
          grams: '100.000',
          active: true,
        ),
        CatalogNominalChoice(label: '0.25 جرام', grams: '0.250', active: true),
        CatalogNominalChoice(
          label: '31.10 جرام',
          grams: '31.100',
          active: true,
        ),
      ],
    );
    expect(listed.map((item) => item.label), [
      '0.25 جرام',
      '31.10 جرام',
      '100.00 جرام',
    ]);
  });

  for (final kind in const [FinancialKind.purchase, FinancialKind.sale]) {
    testWidgets('${kind.name}: a failed read never shows the ready list', (
      tester,
    ) async {
      final gateway = Batch2TradeGateway();
      final catalog = Batch2Catalog(denomPage: ReadPage.ready(_hisBars(), null))
        ..nominalFailures = 100;
      await pumpTradeScreen(
        tester,
        gateway: gateway,
        statusGateway: gateway,
        kind: kind,
        catalog: catalog,
      );
      await _openBars(tester);

      expect(find.byKey(const Key('nominal-load-failed')), findsOneWidget);
      expect(find.byKey(const Key('nominal-retry')), findsOneWidget);
      expect(find.text(_readyListBar), findsNothing);
      expect(find.byKey(const Key('nominal-select-0')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('nominal-apply')))
            .onPressed,
        isNull,
        reason: 'nothing can be added while his items are not read',
      );

      catalog.nominalFailures = 0;
      await tester.tap(find.byKey(const Key('nominal-retry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nominal-load-failed')), findsNothing);
      expect(find.text('50.00 جرام'), findsWidgets);
      expect(find.text(_readyListBar), findsNothing);
    });
  }

  testWidgets('a picker opened before the read ends waits for his items', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    final catalog = _GatedCatalog();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
      catalog: catalog,
    );
    // The spinner never settles while the read waits, so open with pumps.
    final bars = find.byKey(const Key('trade-select-سبائك'));
    await revealTrade(tester, bars);
    await tester.tap(bars);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('nominal-loading')), findsOneWidget);
    expect(find.text(_readyListBar), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('nominal-apply')))
          .onPressed,
      isNull,
    );
    catalog.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('0.25 جرام'), findsWidgets);
    expect(find.text(_readyListBar), findsNothing);
  });

  testWidgets('his items are read again each time the picker opens', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    final catalog = Batch2Catalog(
      denomPage: ReadPage.ready([_hisBars().last], null),
    );
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.purchase,
      catalog: catalog,
    );
    await _openBars(tester);
    expect(find.text('50.00 جرام'), findsNothing);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();

    // He adds «50.00 جرام» in «الجرد الفوري» while the form is open.
    catalog.denomPage = ReadPage.ready(_hisBars(), null);
    await _openBars(tester);
    expect(find.text('50.00 جرام'), findsWidgets);
    final labels = _chipLabels(tester);
    expect(labels, ['0.25 جرام', '50.00 جرام', '100.00 جرام']);
  });

  test('every trade form in the app is given the item reader', () {
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      for (final match in RegExp(
        r'\bFinancialTradeScreen\(',
      ).allMatches(text)) {
        if (text.substring(0, match.start).endsWith('const ')) continue;
        var depth = 1;
        var i = match.end;
        while (i < text.length && depth > 0) {
          if (text[i] == '(') depth++;
          if (text[i] == ')') depth--;
          i++;
        }
        final block = text.substring(match.start, i);
        if (block.contains('super.key')) continue; // the constructor itself
        if (!block.contains('catalog:')) {
          final line = text.substring(0, match.start).split('\n').length;
          missing.add('${file.path}:$line');
        }
      }
    }
    expect(missing, isEmpty, reason: missing.join('\n'));
  });
}
