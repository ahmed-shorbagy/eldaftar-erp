// Owner note B1 supplied on 2026-12-07 (ADR 0058 decision 16): «كسر» is a
// tile of the sale. A scrap line takes a karat and a weight, no count, and is
// sent as «كسر عيار N»; one sale may hold an item and scrap together.
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('a sale of scrap: karat and weight, no count, its own name', (
    tester,
  ) async {
    final gateway = Batch2TradeGateway();
    await pumpTradeScreen(
      tester,
      gateway: gateway,
      statusGateway: gateway,
      kind: FinancialKind.sale,
    );
    expect(find.byKey(const Key('trade-select-كسر')), findsOneWidget);
    await chooseTradeItem(tester, 'كسر');
    expect(find.byKey(const Key('trade-count-0')), findsNothing);
    await enterTradeField(tester, const Key('trade-grams-0'), '3.00');
    await enterTradeField(tester, const Key('trade-tender-amount-0'), '9000');
    await reviewTrade(tester);
    expect(find.textContaining('3.00 جرام'), findsWidgets);
    await tester.tap(find.byKey(const Key('trade-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trade-success')), findsOneWidget);
    final payload = gateway.payloads.single;
    expect(payload['kind'], 'sale');
    final line = (payload['items'] as List).single as Map;
    expect(line['category'], 'scrap');
    expect(line['milligrams'], '3000');
    expect(line['count'], isNull);
    expect(line['item_name'], 'كسر عيار ${line['karat']}');
    expect(tester.takeException(), isNull);
  });
}
