// Owner note B3.1 supplied on 2026-12-07 (ADR 0058 decision 19): each entry
// of «سجل العمليات» says what was done, not only that something was done.
// The server writes the line from the operation itself; the app reads it
// through `list_shop_audit_trail_v2` and shows it under the entry's title.
import 'dart:convert';

import 'package:eldafttar/src/features/audit_trail/data/supabase_audit_trail_gateway.dart';
import 'package:eldafttar/src/features/audit_trail/domain/audit_trail.dart';
import 'package:eldafttar/src/features/audit_trail/presentation/audit_trail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'audit_trail_screen_test.dart' show FakeAuditTrailGateway, pumpAudit;

const _detail =
    'سلاسل عيار 21 · 24.75 جم · 3 قطع · الإجمالي 8,000 · نقدي 8,000';

Map<String, Object?> _entry({Object? detail = _detail, bool withKey = true}) =>
    {
      'id': 'a4200000-0000-4000-8000-000000000003',
      'action': 'sale_confirmed',
      'action_label': 'بيع',
      'action_family': 'post',
      'actor_user_id': 'a4000000-0000-4000-8000-0000000000a1',
      'actor_display_name': 'مالك السجل',
      'created_at': '2026-12-07T10:00:00Z',
      'created_at_shop': '2026-12-07 12:00:00',
      'operation_id': 'a4500000-0000-4000-8000-000000000003',
      'shop_sequence': '3',
      'business_date': '2026-12-07',
      'summary': 'تسلسل 3 · 2026-12-07',
      if (withKey) 'detail': detail,
    };

Map<String, Object?> _page(Map<String, Object?> entry) => {
  'entries': [entry],
  'next_cursor_at': null,
  'next_cursor_id': null,
  'time_zone': 'Africa/Cairo',
  'snapshot_at': '2026-12-07T10:05:00Z',
};

AuditTrailEntry _withDetail(String id, String? detail) => AuditTrailEntry(
  id: id,
  action: 'sale_confirmed',
  actionLabel: 'بيع',
  family: AuditTrailFamily.post,
  actorUserId: 'actor',
  actorDisplayName: 'موظف البيع',
  createdAt: DateTime.utc(2026, 12, 7, 10),
  createdAtShop: '2026-12-07 12:00:00',
  operationId: 'op-$id',
  shopSequence: '4',
  businessDate: '2026-12-07',
  summary: 'تسلسل 4 · 2026-12-07',
  detail: detail,
);

void main() {
  test('keeps the detail the server wrote, and none when it wrote none', () {
    expect(
      decodeAuditTrailPage(_page(_entry())).entries.single.detail,
      _detail,
    );
    expect(
      decodeAuditTrailPage(_page(_entry(detail: null))).entries.single.detail,
      isNull,
    );
    // v1 sends no key at all.
    expect(
      decodeAuditTrailPage(_page(_entry(withKey: false))).entries.single.detail,
      isNull,
    );
  });

  test('refuses an empty or a non-text detail', () {
    for (final broken in <Object>[
      '',
      42,
      const ['x'],
    ]) {
      expect(
        () => decodeAuditTrailPage(_page(_entry(detail: broken))),
        throwsA(isA<AuditTrailException>()),
        reason: '$broken',
      );
    }
  });

  test('the read goes to list_shop_audit_trail_v2', () async {
    final paths = <String>[];
    final client = SupabaseClient(
      'https://example.test',
      'unit-test-publishable',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(
          jsonEncode(_page(_entry())),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final page = await SupabaseAuditTrailGateway(client).list();
    expect(paths, ['/rest/v1/rpc/list_shop_audit_trail_v2']);
    expect(page.entries.single.detail, _detail);
  });

  testWidgets('the detail is the second line; an entry without one has none', (
    tester,
  ) async {
    final gateway = FakeAuditTrailGateway(
      first: [_withDetail('row-1', _detail), _withDetail('row-2', null)],
    );
    await pumpAudit(tester, AuditTrailScreen(gateway: gateway));

    final detail = find.byKey(const Key('audit-detail-row-1'));
    expect(detail, findsOneWidget);
    expect(tester.widget<Text>(detail).data, _detail);
    expect(find.byKey(const Key('audit-detail-row-2')), findsNothing);
    // Under the title, above the actor.
    final card = find.byKey(const Key('audit-entry-row-1'));
    final title = find.descendant(of: card, matching: find.text('بيع'));
    final actor = find.descendant(of: card, matching: find.text('موظف البيع'));
    expect(
      tester.getTopLeft(detail).dy,
      greaterThan(tester.getTopLeft(title).dy),
    );
    expect(tester.getTopLeft(detail).dy, lessThan(tester.getTopLeft(actor).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long detail wraps at 320 px and a 130 % font', (tester) async {
    final gateway = FakeAuditTrailGateway(
      first: [
        _withDetail(
          'row-1',
          'كان: خواتم عيار 21 · 5.00 جم · قطعة، كسر عيار 21 · 3.00 جم · '
              'الإجمالي 8,000 · نقدي 8,000 · وصار: خواتم عيار 21 · 5.00 جم · '
              'قطعة، كسر عيار 21 · 2.00 جم · الإجمالي 7,000 · نقدي 7,000',
        ),
      ],
    );
    await pumpAudit(
      tester,
      AuditTrailScreen(gateway: gateway),
      size: const Size(320, 900),
      textScale: 1.3,
    );
    expect(find.byKey(const Key('audit-detail-row-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
