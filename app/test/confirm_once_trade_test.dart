// Owner notes B3 and B4 of 2026-12-07 (plan M2): «لو ضغطت على الزرار مرتين»
// and leaving the app right after pressing. For each kind of the trade form: a second
// press while the reply is out sends nothing; the command is already stored
// under the key that was sent, so a phone killed before the reply resumes it
// with the same key; and the stored command is gone once the server confirms.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/data/pending_financial_command.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';

const _confirm = Key('trade-confirm');

/// A return goes through its own command; it is held by the same gate.
class _ReturnTradeGateway extends Batch2TradeGateway
    implements CustomerReturnGateway {
  @override
  Future<FinancialCommandResult> postCustomerReturn({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  }) {
    keys.add(idempotencyKey);
    payloads.add(payload);
    return postGate?.future ?? Future.value(result);
  }
}

Future<void> _fill(WidgetTester tester, FinancialKind kind) async {
  if (kind == FinancialKind.expense) {
    await enterTradeField(tester, const Key('trade-description'), 'نقل');
  } else if (kind == FinancialKind.scrapSale) {
    await enterTradeField(tester, const Key('trade-grams-0'), '0.37');
    await tester.tap(find.byKey(const Key('trade-next')));
    await tester.pumpAndSettle();
  } else {
    await chooseTradeItem(tester, 'خواتم');
    await enterTradeField(tester, const Key('trade-grams-0'), '1.00');
  }
  await enterTradeField(tester, const Key('trade-tender-amount-0'), '10');
  await reviewTrade(tester);
}

Future<String?> _storedKey(WidgetTester tester) async {
  final stored = await tester.runAsync(
    () => const PendingFinancialCommands().read('owner-1', 'shop-1'),
  );
  return stored?.key;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final kind in const [
    FinancialKind.sale,
    FinancialKind.purchase,
    FinancialKind.expense,
    FinancialKind.customerReturn,
    FinancialKind.scrapSale,
  ]) {
    testWidgets('${kind.name}: one press, one operation, stored before the '
        'reply', (tester) async {
      final gate = Completer<FinancialCommandResult>();
      final gateway =
          (kind == FinancialKind.customerReturn
                ? _ReturnTradeGateway()
                : Batch2TradeGateway())
            ..postGate = gate;
      await pumpTradeScreen(
        tester,
        gateway: gateway,
        statusGateway: gateway,
        kind: kind,
      );
      await _fill(tester, kind);

      await tester.tap(find.byKey(_confirm));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // A form that takes the button away while it waits cannot be pressed
      // again at all; one that keeps it must not send.
      if (find.byKey(_confirm).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(_confirm), warnIfMissed: false);
        await tester.pump();
      }
      expect(gateway.keys, hasLength(1), reason: 'the second press sent');
      expect(await _storedKey(tester), gateway.keys.single);

      gate.complete(
        const FinancialCommitted(
          'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
          replayed: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.keys, hasLength(1));
      expect(await _storedKey(tester), isNull);
    });
  }
}
