// Owner note A4 of 2026-12-07: «مش باين إيه اللي بتاع العدد وإيه بتاع الوزن».
// With «إدخال الأوزان» on, each item's two rows of boxes are named at their
// start, «العدد» and «الوزن», and the weight box keeps «جم» while he types.
import 'package:eldafttar/src/features/daily_ledger/domain/closing_item_grid.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/closing_item_grid_view.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _grid = ClosingItemGrid.build(
  bookStock: const [
    {'category': 'worked_jewelry', 'karat': 18, 'count': '2'},
    {'category': 'worked_jewelry', 'karat': 21, 'count': '2'},
    {'category': 'coin', 'karat': 21, 'count': '1'},
  ],
  shopNames: const [],
);

Map<String, TextEditingController> _controllers() => {
  for (final row in _grid.rows)
    for (final karat in row.karats)
      ClosingItemGridView.cellKey(row.name, karat): TextEditingController(),
};

Future<void> _pump(
  WidgetTester tester, {
  required bool weights,
  double width = 390,
  double textScale = 1,
  bool dark = false,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: SingleChildScrollView(
              child: ClosingItemGridView(
                grid: _grid,
                counts: _controllers(),
                weights: _controllers(),
                showWeights: weights,
                onShowWeights: (_) {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('each row of boxes is named, count and weight', (tester) async {
    await _pump(tester, weights: true);
    for (var index = 0; index < _grid.rows.length; index++) {
      final count = find.byKey(Key('close-count-label-$index'));
      final weight = find.byKey(Key('close-weight-label-$index'));
      expect(tester.widget<Text>(count).data, 'العدد');
      expect(tester.widget<Text>(weight).data, 'الوزن');
      final karat = _grid.rows[index].karats.first;
      // Each name sits on the line of its own boxes, at the row's start.
      final countBox = tester.getRect(
        find.byKey(Key('close-count-$index-$karat')),
      );
      final weightBox = tester.getRect(
        find.byKey(Key('close-weight-$index-$karat')),
      );
      expect(
        tester.getRect(count).center.dy,
        closeTo(countBox.center.dy, countBox.height / 2),
      );
      expect(
        tester.getRect(weight).center.dy,
        closeTo(weightBox.center.dy, weightBox.height / 2),
      );
      expect(tester.getRect(count).left, greaterThan(countBox.right));
    }
  });

  testWidgets('the weight box keeps «جم» once a weight is typed', (
    tester,
  ) async {
    await _pump(tester, weights: true);
    final box = find.byKey(const Key('close-weight-0-21'));
    await tester.enterText(box, '1.10');
    await tester.pump();
    final field = tester.widget<TextField>(box);
    expect(field.decoration!.suffixText, 'جم');
    expect(find.descendant(of: box, matching: find.text('جم')), findsOneWidget);
  });

  testWidgets('without weights the count boxes carry no extra names', (
    tester,
  ) async {
    await _pump(tester, weights: false);
    expect(find.byKey(const Key('close-count-label-0')), findsNothing);
    expect(find.byKey(const Key('close-weight-label-0')), findsNothing);
  });

  for (final width in const [320.0, 390.0, 1440.0]) {
    for (final dark in const [false, true]) {
      testWidgets(
        'named rows fit at $width px, 130% text, ${dark ? 'dark' : 'light'}',
        (tester) async {
          await _pump(
            tester,
            weights: true,
            width: width,
            textScale: 1.3,
            dark: dark,
          );
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('close-weight-label-0')), findsOneWidget);
        },
      );
    }
  }
}
