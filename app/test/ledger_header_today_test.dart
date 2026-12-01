// Owner, 2026-11-30: «في مشكلة في الـ App Bar في الدفتر اليومي، التاريخ مش
// مظبوط … التاريخ في الفاتورة مظبوط». His work day was opened on 17 November
// and never closed, so the header still read 17 November on the 30th.
import 'package:eldafttar/src/features/daily_ledger/application/daily_ledger_view.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/daily_ledger_codec.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/daily_ledger_screen.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_ledger_http_test.dart' show dayId;
import 'daily_ledger_widget_test.dart' show MemoryStore;
import 'daily_notes_widget_test.dart' show pumpApp;
import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'meeting_calendar_and_count_test.dart' show calendarBody;

LedgerJournalContext _journal(String now, String nextMidnight) =>
    LedgerJournalContext(
      businessDate: '2026-11-17',
      dayIds: const [],
      serverNow: DateTime.parse(now),
      nextMidnightAt: DateTime.parse(nextMidnight),
      returnCount: 0,
      noteCount: 0,
    );

class OldOpenDayGateway extends FakeFinancialGateway {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(
        state: 'open',
        dayId: dayId,
        dayVersion: 1,
        businessDate: '2026-11-17',
      );

  @override
  Future<DailyLedgerView> ledger({required String callerUserId}) async {
    final data = calendarBody();
    (data['business_day'] as Map)['business_date'] = '2026-11-17';
    // 30 November, 5:55 pm in Cairo. The next Cairo midnight is 22:00 UTC.
    data['journal_context'] = {
      'business_date': '2026-11-17',
      'day_ids': <String>[],
      'server_now': '2026-11-30T15:55:03Z',
      'next_midnight_at': '2026-11-30T22:00:00Z',
      'return_count': 0,
      'note_count': 0,
    };
    return parseDailyLedger(data);
  }
}

void main() {
  group('shop today comes from the server midnight', () {
    test('Cairo evening is still the same day', () {
      expect(
        _journal('2026-11-30T15:55:03Z', '2026-11-30T22:00:00Z').shopToday,
        '2026-11-30',
      );
    });

    test('Cairo after midnight is the next day while UTC is behind', () {
      expect(
        _journal('2026-11-30T22:30:00Z', '2026-12-01T22:00:00Z').shopToday,
        '2026-12-01',
      );
    });

    test('a zone behind UTC', () {
      // New York, 30 November 8 pm; its next midnight is 05:00 UTC.
      expect(
        _journal('2026-12-01T01:00:00Z', '2026-12-01T05:00:00Z').shopToday,
        '2026-11-30',
      );
    });

    test('the farthest supported zones', () {
      // UTC+12, 1 December 11 pm.
      expect(
        _journal('2026-12-01T11:00:00Z', '2026-12-01T12:00:00Z').shopToday,
        '2026-12-01',
      );
      // UTC-11, 30 November 11 pm.
      expect(
        _journal('2026-12-01T10:00:00Z', '2026-12-01T11:00:00Z').shopToday,
        '2026-11-30',
      );
    });

    test('month and year ends', () {
      expect(
        _journal('2026-12-31T21:00:00Z', '2026-12-31T22:00:00Z').shopToday,
        '2026-12-31',
      );
      expect(
        _journal('2026-12-31T22:00:00Z', '2027-01-01T22:00:00Z').shopToday,
        '2027-01-01',
      );
    });
  });

  testWidgets('the header shows today, not the day the work day was opened', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await pumpApp(
      t,
      DailyLedgerScreen(
        shop: const ShopAccount(
          id: 'shop-1',
          name: 'متجر تجريبي',
          role: 'owner',
          entitlement: ShopEntitlement.active,
        ),
        gateway: OldOpenDayGateway(),
        store: MemoryStore(),
        userId: 'owner-1',
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('الاثنين 30 نوفمبر 2026'), findsOneWidget);
    expect(find.textContaining('17 نوفمبر'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
