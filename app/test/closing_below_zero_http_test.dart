// The requests behind closing a day below zero (ADR 0056 decision 1): the
// list is read from `get_closing_below_zero_v1`, the close that skips goes to
// `close_daily_ledger_day_v3` with the list he saw, and a stored request is
// retried on the same function.
import 'dart:convert';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/data/http_opening_gateway.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _key = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _task = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _day = FinancialDayState(
  state: 'open',
  dayId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  dayVersion: 4,
);
const _below = <String, Object?>{
  'cash': [
    {'method': 'instant_transfer', 'piastres': '-100000'},
  ],
  'stock': [],
  'scrap': [],
};
const _counted = <String, Object?>{
  'version': 2,
  'cash': {'cash': '100', 'instant_transfer': '0', 'wallet': '0', 'card': '0'},
  'stock': [],
  'scrap': [],
};
const _cash = <String, Object?>{
  'cash': '100',
  'instant_transfer': '0',
  'wallet': '0',
  'card': '0',
};

HttpOpeningGateway _gateway(
  Future<http.Response> Function(http.Request request) handler,
) => HttpOpeningGateway(
  client: MockClient(handler),
  supabaseUrl: 'https://example.test',
  publishableKey: 'test',
  accessToken: () => 'token',
  currentUserId: () => 'owner-a',
);

http.Response _committed() => http.Response(
  jsonEncode({
    'ok': true,
    'operation_id': 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
    'replayed': false,
    'day_version': 5,
  }),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('the list is read and carries the header of a current build', () async {
    final gateway = _gateway((request) async {
      expect(request.url.path, '/rest/v1/rpc/get_closing_below_zero_v1');
      expect(request.headers[signedBalancesHeader], '1');
      return http.Response(
        jsonEncode({'ok': true, 'below_zero': _below}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final below = await gateway.closingBelowZero(callerUserId: 'owner-a');
    expect(below!.wire, _below);
    expect(below.cash.single.piastres, BigInt.from(-100000));
  });

  test(
    'a server without the function, or a bad list, reads as unknown',
    () async {
      final missing = _gateway(
        (_) async => http.Response(
          jsonEncode({'code': 'PGRST202', 'message': 'not found'}),
          404,
        ),
      );
      expect(await missing.closingBelowZero(callerUserId: 'owner-a'), isNull);
      final refused = _gateway(
        (_) async => http.Response(jsonEncode({'message': 'forbidden'}), 400),
      );
      expect(await refused.closingBelowZero(callerUserId: 'owner-a'), isNull);
      final malformed = _gateway(
        (_) async => http.Response(
          jsonEncode({
            'ok': true,
            'below_zero': {'cash': 'x'},
          }),
          200,
        ),
      );
      expect(await malformed.closingBelowZero(callerUserId: 'owner-a'), isNull);
    },
  );

  test('«تخطي» closes through v3 with the list, and retries there', () async {
    final bodies = <Object?>[];
    final gateway = _gateway((request) async {
      expect(request.url.path, '/rest/v1/rpc/close_daily_ledger_day_v3');
      bodies.add(jsonDecode(request.body));
      return _committed();
    });
    final expected = {
      'p_idempotency_key': _key,
      'p_day_id': _day.dayId,
      'p_expected_version': 4,
      'p_counts': _counted,
      'p_below_zero': _below,
    };
    final result = await gateway.closeDaySkipping(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      expected: _day,
      counted: _counted,
      belowZero: _below,
    );
    expect(result, isA<FinancialCommitted>());
    final retried = await gateway.retryPending(
      callerUserId: 'owner-a',
      command: PendingFinancialCommand(
        key: _key,
        kind: 'close_day',
        body: expected,
      ),
    );
    expect(retried, isA<FinancialCommitted>());
    expect(bodies, [expected, expected]);
  });

  test('a close without the list still goes to v2', () async {
    final gateway = _gateway((request) async {
      expect(request.url.path, '/rest/v1/rpc/close_daily_ledger_day_v2');
      return _committed();
    });
    final retried = await gateway.retryPending(
      callerUserId: 'owner-a',
      command: PendingFinancialCommand(
        key: _key,
        kind: 'close_day',
        body: {
          'p_idempotency_key': _key,
          'p_day_id': _day.dayId,
          'p_expected_version': 4,
          'p_counts': _counted,
        },
      ),
    );
    expect(retried, isA<FinancialCommitted>());
  });

  test('a list that changed is a refusal, not an unknown result', () async {
    final gateway = _gateway(
      (_) async =>
          http.Response(jsonEncode({'message': 'below_zero_changed'}), 400),
    );
    final result = await gateway.closeDaySkipping(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      expected: _day,
      counted: _counted,
      belowZero: _below,
    );
    expect(result, isA<FinancialRejected>());
    expect((result as FinancialRejected).code, 'below_zero_changed');
  });

  test(
    'a sent count closes through the staff v2 call, and retries there',
    () async {
      final paths = <String>[];
      final gateway = _gateway((request) async {
        paths.add(request.url.path);
        expect(jsonDecode(request.body), {
          'p_key': _key,
          'p_task_id': _task,
          'p_cash': _cash,
          'p_below_zero': _below,
        });
        return _committed();
      });
      expect(
        await gateway.closeFromStaffCountSkipping(
          userId: 'owner-a',
          key: _key,
          taskId: _task,
          cash: _cash,
          belowZero: _below,
        ),
        isA<FinancialCommitted>(),
      );
      expect(
        await gateway.retryPending(
          callerUserId: 'owner-a',
          command: const PendingFinancialCommand(
            key: _key,
            kind: 'staff_close',
            body: {
              'p_key': _key,
              'p_task_id': _task,
              'p_cash': _cash,
              'p_below_zero': _below,
            },
          ),
        ),
        isA<FinancialCommitted>(),
      );
      expect(paths, [
        '/rest/v1/rpc/close_daily_ledger_from_staff_v2',
        '/rest/v1/rpc/close_daily_ledger_from_staff_v2',
      ]);
    },
  );
}
