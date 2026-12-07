// The requests behind the close of the owner's notes of 2026-12-07 (ADR
// 0058; plan M3): the book is read from `get_closing_book_v1`, the close
// goes to `close_daily_ledger_day_v4` with `p_close`, a stored request is
// retried there, and the employee's count goes through the four member
// functions.
import 'dart:convert';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/data/http_opening_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _task = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _member = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const _day = FinancialDayState(
  state: 'open',
  dayId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  dayVersion: 4,
);
const _skip = <String, Object?>{
  'mode': 'skip',
  'counts': null,
  'below_zero': null,
  'task_id': null,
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

http.Response _json(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('the book is read; a failed read throws, never a guess', () async {
    final gateway = _gateway((request) async {
      expect(request.url.path, '/rest/v1/rpc/get_closing_book_v1');
      return _json({
        'ok': true,
        'pieces': [
          {
            'item_name': 'جنيه',
            'category': 'coin',
            'karat': 21,
            'nominal_milligrams': '8000',
            'milligrams': '16000',
            'count': '2',
          },
        ],
        'items': [],
      });
    });
    final book = await gateway.closingBook(callerUserId: 'owner-a');
    expect(book.pieces.single.count, BigInt.two);

    final refused = _gateway((_) async => _json({'message': 'forbidden'}, 403));
    expect(
      () => refused.closingBook(callerUserId: 'owner-a'),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    '«تخطي وتقفيل اليوم» goes to v4, and a stored one retries there',
    () async {
      final paths = <String>[];
      final bodies = <Map>[];
      final gateway = _gateway((request) async {
        paths.add(request.url.path);
        bodies.add(jsonDecode(request.body) as Map);
        return _json({
          'ok': true,
          'operation_id': 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
          'replayed': paths.length > 1,
          'day_version': 5,
          'count_skipped': true,
        });
      });
      final result = await gateway.closeDayV4(
        callerUserId: 'owner-a',
        idempotencyKey: _key,
        expected: _day,
        close: _skip,
      );
      expect(result, isA<FinancialCommitted>());
      expect(bodies.single, {
        'p_idempotency_key': _key,
        'p_day_id': _day.dayId,
        'p_expected_version': 4,
        'p_close': _skip,
      });

      final stored = PendingFinancialCommand(
        key: _key,
        kind: 'close_day',
        body: Map<String, Object?>.from(bodies.single),
      );
      // The device keeps it: an older build's check would refuse `p_close`.
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      const pending = PendingFinancialCommands();
      await pending.save('owner-a', 'shop-a', stored);
      expect((await pending.read('owner-a', 'shop-a'))!.key, _key);
      final retried = await gateway.retryPending(
        callerUserId: 'owner-a',
        command: stored,
      );
      expect(paths.last, '/rest/v1/rpc/close_daily_ledger_day_v4');
      expect((retried as FinancialCommitted).replayed, isTrue);
    },
  );

  test('a count that differs comes back as a mismatch', () async {
    final gateway = _gateway(
      (_) async => _json({
        'ok': false,
        'reason': 'count_mismatch',
        'day_version': 4,
        'expected_counts': {'cash': {}, 'stock': [], 'scrap': []},
      }),
    );
    final result = await gateway.closeDayV4(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      expected: _day,
      close: const {
        'mode': 'count',
        'counts': {'cash': {}, 'stock': [], 'scrap': []},
        'below_zero': {'cash': [], 'stock': [], 'scrap': []},
        'task_id': null,
      },
    );
    expect(result, isA<FinancialCountMismatch>());
  });

  test('the employee count: give, list, form, send', () async {
    final calls = <String, Map>{};
    final gateway = _gateway((request) async {
      final name = request.url.pathSegments.last;
      calls[name] = jsonDecode(request.body) as Map;
      return switch (name) {
        'mutate_member_count_v1' => _json({
          'ok': true,
          'task_id': _task,
          'state': 'assigned',
          'replayed': false,
        }),
        'list_member_counts_v1' => _json({
          'ok': true,
          'business_day_id': _day.dayId,
          'server_now': '2026-12-07T10:00:00Z',
          'members': [
            {
              'user_id': _member,
              'display_name': 'موظف تجربة',
              'task': {
                'task_id': _task,
                'state': 'for_review',
                'assigned_at': '2026-12-07T09:00:00Z',
                'expires_at': '2026-12-07T13:00:00Z',
                'submitted_at': '2026-12-07T09:30:00Z',
                'observations': {'stock': [], 'scrap': []},
              },
            },
          ],
        }),
        'get_my_member_count_v1' => _json({
          'state': 'assigned',
          'task_id': _task,
          'business_date': '2026-12-07',
          'expires_at': '2026-12-07T13:00:00Z',
          'server_now': '2026-12-07T10:00:00Z',
          'item_states': [
            {'name': 'خواتم', 'active': true},
          ],
          'known_items': ['حلقان'],
          'pieces': [
            {'item_name': 'جنيه', 'category': 'coin', 'karat': 21},
          ],
          'scrap_karats': [21],
        }),
        'submit_member_count_v1' => _json({
          'ok': true,
          'task_id': _task,
          'closed': true,
          'replayed': false,
        }),
        _ => _json({'message': 'forbidden'}, 403),
      };
    });
    final given = await gateway.changeMemberCount(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      action: 'assign',
      memberId: _member,
    );
    expect((given as MemberCountAccepted).taskId, _task);
    expect(calls['mutate_member_count_v1'], {
      'p_key': _key,
      'p_action': 'assign',
      'p_member': _member,
      'p_task': null,
    });
    final board = await gateway.memberCounts(callerUserId: 'owner-a');
    expect(board.members.single.task!.forReview, isTrue);
    final form = await gateway.myMemberCount(callerUserId: 'owner-a');
    expect(form!.pieces.single.itemName, 'جنيه');
    expect(form.scrapKarats, [21]);
    final sent = await gateway.submitMemberCount(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      taskId: _task,
      counts: const {'stock': [], 'scrap': []},
    );
    expect((sent as MemberCountAccepted).closed, isTrue);
  });

  test('a form that is gone reads as none; a refusal keeps its code', () async {
    final gateway = _gateway(
      (request) async =>
          request.url.pathSegments.last == 'get_my_member_count_v1'
          ? _json({'state': 'none'})
          : _json({'message': 'task_unavailable'}, 400),
    );
    expect(await gateway.myMemberCount(callerUserId: 'owner-a'), isNull);
    final sent = await gateway.submitMemberCount(
      callerUserId: 'owner-a',
      idempotencyKey: _key,
      taskId: _task,
      counts: const {'stock': [], 'scrap': []},
    );
    expect((sent as MemberCountRejected).code, 'task_unavailable');
  });
}
