// Owner note B1 supplied on 2026-12-07 (ADR 0058 decision 16): «كسر» in a
// sale. A sale may hold scrap lines beside its items; such a sale goes to
// `post_daily_ledger_trade_v3`, a stored one is retried there, and every
// other sale keeps the command installed builds use. The edit of a sale goes
// through the v2 change commands, which accept a scrap line.
import 'dart:convert';

import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/data/http_opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/opening_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _key = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

const _ring = FinancialItemInput(
  category: 'worked_jewelry',
  karat: 21,
  grams: '5.00',
  count: '1',
  name: 'خواتم',
);
const _scrap = FinancialItemInput(
  category: 'scrap',
  karat: 21,
  grams: '3.00',
  count: '',
  name: 'كسر عيار 21',
);

FinancialDraft _sale(List<FinancialItemInput> items) => FinancialDraft.compose(
  kind: FinancialKind.sale,
  totalPounds: '8000',
  items: items,
  tenders: const [
    FinancialTenderInput(method: CashMethod.cash, pounds: '8000'),
  ],
).draft!;

HttpOpeningGateway _gateway(List<String> paths) => HttpOpeningGateway(
  client: MockClient((request) async {
    paths.add(request.url.path);
    return http.Response(
      jsonEncode({
        'ok': true,
        'operation_id': 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
        'business_day_id': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
        'day_version': 5,
        'replayed': false,
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
  supabaseUrl: 'https://example.test',
  publishableKey: 'test',
  accessToken: () => 'token',
  currentUserId: () => 'owner-a',
);

void main() {
  test('a sale may hold a scrap line: karat and weight, no count', () {
    final result = FinancialDraft.compose(
      kind: FinancialKind.sale,
      totalPounds: '8000',
      items: const [_ring, _scrap],
      tenders: const [
        FinancialTenderInput(method: CashMethod.cash, pounds: '8000'),
      ],
    );
    expect(result.isValid, isTrue);
    expect(result.draft!.holdsScrapLines, isTrue);
    expect(result.draft!.items.last, {
      'category': 'scrap',
      'karat': 21,
      'milligrams': '3000',
      'count': null,
      'item_name': 'كسر عيار 21',
      'line_price_piastres': null,
    });
    expect(_sale(const [_ring]).holdsScrapLines, isFalse);
  });

  test('a standalone return still refuses scrap', () {
    final result = FinancialDraft.compose(
      kind: FinancialKind.customerReturn,
      totalPounds: '8000',
      items: const [_scrap],
      tenders: const [
        FinancialTenderInput(method: CashMethod.cash, pounds: '8000'),
      ],
    );
    expect(result.issue, FinancialIssue.invalidItem);
  });

  test('a sale with scrap goes to v3; any other sale as before', () async {
    final paths = <String>[];
    final gateway = _gateway(paths);
    await gateway.postTrade(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      draft: _sale(const [_ring, _scrap]),
    );
    await gateway.postTrade(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      draft: _sale(const [_ring]),
    );
    expect(paths, [
      '/rest/v1/rpc/post_daily_ledger_trade_v3',
      '/rest/v1/rpc/post_daily_ledger_trade',
    ]);
  });

  test('a stored sale with scrap is retried on v3', () async {
    final paths = <String>[];
    final gateway = _gateway(paths);
    for (final items in const [
      [_ring, _scrap],
      [_ring],
    ]) {
      await gateway.retryPending(
        callerUserId: 'owner-a',
        command: PendingFinancialCommand(
          key: _key,
          kind: 'sale',
          body: {'p_idempotency_key': _key, 'p_payload': _sale(items).toJson()},
        ),
      );
    }
    expect(paths, [
      '/rest/v1/rpc/post_daily_ledger_trade_v3',
      '/rest/v1/rpc/post_daily_ledger_trade',
    ]);
  });
}
