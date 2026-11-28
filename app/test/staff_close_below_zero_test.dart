// Owner answer of 2026-11-27 (C6, ADR 0056 decision 1): a count sent by
// «فريق عد التقفيل» is closed by the owner. With a balance below zero he is
// shown the same message; «تخطي» closes, «إلغاء» leaves him on the review.
import 'package:eldafttar/src/features/closing_delegation/presentation/staff_count_review_screen.dart';
import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/closing_below_zero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'closing_delegation_test.dart'
    show delegateShop, delegateTask, delegateHost, delegateTap;
import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'owner_meeting_capture_test.dart' show StaffCaptureGateway;

const _belowWire = <String, Object?>{
  'cash': [
    {'method': 'wallet', 'piastres': '-50000'},
  ],
  'stock': [
    {
      'item_name': 'خواتم',
      'category': 'worked_jewelry',
      'karat': 21,
      'milligrams': '-3000',
      'count': '-1',
    },
  ],
  'scrap': [],
};

/// The employee counted five pieces of 21 and 1.00 g of scrap. The book has
/// four pieces, because «خواتم» is at −1 piece, and the wallet is at −500.
class _DayGateway extends FakeFinancialGateway
    implements ClosingObservationGateway, ClosingBelowZeroGateway {
  ClosingBelowZero? below = ClosingBelowZero.parse(_belowWire);
  FinancialCommandResult skipResult = const FinancialCommitted(
    'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
    replayed: false,
  );
  final closes = <({Map<String, Object?> cash, Map<String, Object?> below})>[];
  bool protectedBeforeSend = false;

  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(
        state: 'open',
        dayId: 'day-1',
        dayVersion: 1,
        counts: {
          'cash': {
            'cash': '100',
            'instant_transfer': '0',
            'wallet': '-50000',
            'card': '0',
          },
          'stock': [
            {
              'category': 'worked_jewelry',
              'karat': 21,
              'count': '4',
              'milligrams': '2000',
            },
          ],
          'scrap': [
            {'karat': 21, 'milligrams': '1000'},
          ],
        },
      );

  @override
  Future<ClosingBelowZero?> closingBelowZero({
    required String callerUserId,
  }) async => below;

  @override
  Future<FinancialCommandResult> closeDaySkipping({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
    required Map<String, Object?> belowZero,
  }) async => throw UnimplementedError();

  @override
  Future<FinancialCommandResult> closeFromStaffCountSkipping({
    required String userId,
    required String key,
    required String taskId,
    required Map<String, Object?> cash,
    required Map<String, Object?> belowZero,
  }) async {
    final pending = await const PendingFinancialCommands().read(
      userId,
      delegateShop,
    );
    protectedBeforeSend =
        pending?.key == key && pending?.body['p_below_zero'] is Map;
    closes.add((cash: cash, below: belowZero));
    return skipResult;
  }
}

class _StaffGateway extends StaffCaptureGateway {
  int oldCloses = 0;

  @override
  Future<FinancialCommandResult> closeFromStaffCount({
    required String userId,
    required String key,
    required String taskId,
    required Map<String, Object?> cash,
  }) async {
    oldCloses++;
    return const FinancialRejected('count_mismatch');
  }
}

Future<bool Function()> _open(
  WidgetTester t,
  _StaffGateway gateway,
  _DayGateway day,
) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  t.view.physicalSize = const Size(700, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  var closed = false;
  await t.pumpWidget(
    delegateHost(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              closed =
                  await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StaffCountReviewScreen(
                        gateway: gateway,
                        dayGateway: day,
                        statusGateway: day,
                        userId: 'owner-1',
                        shopId: delegateShop,
                        taskId: delegateTask,
                        canRead: () => true,
                        canWrite: () => true,
                      ),
                    ),
                  ) ??
                  false;
            },
            child: const Text('فتح'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('فتح'));
  await t.pumpAndSettle();
  // He leaves the wallet empty: nothing below zero can be counted.
  for (final method in ['cash', 'instant_transfer', 'card']) {
    await t.enterText(
      find.byKey(Key('owner-staff-cash-$method')),
      method == 'cash' ? '1' : '0',
    );
  }
  return () => closed;
}

void main() {
  testWidgets('the owner is shown what is below zero; «إلغاء» sends nothing', (
    t,
  ) async {
    final gateway = _StaffGateway(), day = _DayGateway();
    await _open(t, gateway, day);
    await delegateTap(t, find.byKey(const Key('owner-staff-close')));

    expect(find.byKey(const Key('close-below-zero')), findsOneWidget);
    expect(find.text('محفظة: \u2066−500.00\u2069\u00A0جنيه'), findsOneWidget);
    expect(
      find.text('خواتم عيار 21: \u2066−3.00\u2069\u00A0جرام'),
      findsOneWidget,
    );
    await delegateTap(t, find.byKey(const Key('close-below-zero-cancel')));

    expect(find.byKey(const Key('close-below-zero')), findsNothing);
    expect(find.text('تأكيد تقفيل اليومية بصفتي المالك'), findsNothing);
    expect(day.closes, isEmpty);
    expect(gateway.oldCloses, 0);
  });

  testWidgets('«تخطي» reviews, and the confirmation closes with the list', (
    t,
  ) async {
    final gateway = _StaffGateway(), day = _DayGateway();
    final closed = await _open(t, gateway, day);
    await delegateTap(t, find.byKey(const Key('owner-staff-close')));
    await delegateTap(t, find.byKey(const Key('close-below-zero-skip')));

    expect(
      find.byKey(const Key('owner-staff-below-zero-review')),
      findsOneWidget,
    );
    expect(day.closes, isEmpty);
    await delegateTap(t, find.text('تأكيد تقفيل اليومية بصفتي المالك'));

    expect(day.closes, hasLength(1));
    expect(day.closes.single.below, _belowWire);
    expect(day.closes.single.cash, {
      'cash': '100',
      'instant_transfer': '0',
      'wallet': '0',
      'card': '0',
    });
    // The request was kept on the device, with the list, before it was sent.
    expect(day.protectedBeforeSend, isTrue);
    expect(gateway.oldCloses, 0);
    expect(closed(), isTrue);
    expect(
      await const PendingFinancialCommands().read('owner-1', delegateShop),
      isNull,
    );
  });

  testWidgets('a list that changed is not closed and is shown again', (
    t,
  ) async {
    final gateway = _StaffGateway();
    final day = _DayGateway()
      ..skipResult = const FinancialRejected('below_zero_changed');
    final closed = await _open(t, gateway, day);
    await delegateTap(t, find.byKey(const Key('owner-staff-close')));
    await delegateTap(t, find.byKey(const Key('close-below-zero-skip')));
    await delegateTap(t, find.text('تأكيد تقفيل اليومية بصفتي المالك'));

    expect(find.textContaining('تغيّرت الأرصدة التي بالسالب'), findsOneWidget);
    expect(closed(), isFalse);
    await delegateTap(t, find.byKey(const Key('owner-staff-close')));
    expect(find.byKey(const Key('close-below-zero')), findsOneWidget);
  });

  testWidgets('a server that cannot name the list keeps the old refusal', (
    t,
  ) async {
    final gateway = _StaffGateway();
    final day = _DayGateway()..below = null;
    await _open(t, gateway, day);
    await t.enterText(find.byKey(const Key('owner-staff-cash-wallet')), '0');
    await delegateTap(t, find.byKey(const Key('owner-staff-close')));

    expect(find.byKey(const Key('close-below-zero')), findsNothing);
    expect(find.textContaining('يوجد فرق'), findsOneWidget);
    expect(day.closes, isEmpty);
  });
}
