// Owner notes B3 and B4 of 2026-12-07 (plan M2) for «المرمات» and «النوتة»:
// a second press while the reply is out sends nothing; the command is stored
// under the key that was sent before the reply comes; and the stored command
// is gone once the server confirms.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/debts/application/debt_gateway.dart';
import 'package:eldafttar/src/features/debts/domain/debt_rules.dart';
import 'package:eldafttar/src/features/debts/presentation/debt_screen.dart';
import 'package:eldafttar/src/features/repairs/application/repair_gateway.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'debt_widget_test.dart' as debts;
import 'repair_command_flow_test.dart' as flow show MemoryLocker;
import 'repair_widget_test.dart' as repairs;

class _HeldRepairs extends repairs.FakeRepairs {
  final gate = Completer<RepairRpcResult>();
  final keys = <String>[];
  String? storedAtPost;
  late repairs.MemoryLocker locker;

  @override
  Future<RepairRpcResult> post({
    required String callerUserId,
    required PendingFinancialCommand command,
  }) {
    posts++;
    posted = command;
    keys.add(command.key);
    storedAtPost = locker.stored?.key;
    return gate.future;
  }
}

class _HeldDebts extends debts.FakeDebts {
  final gate = Completer<DebtRpcResult>();
  final keys = <String>[];
  String? storedAtPost;
  String? kind;
  late flow.MemoryLocker locker;

  @override
  Future<DebtRpcResult> submitCommand({
    required String callerUserId,
    required PendingFinancialCommand command,
  }) {
    submits++;
    kind = command.kind;
    keys.add(command.key);
    storedAtPost = locker.stored?.key;
    return gate.future;
  }
}

Future<void> _pressTwice(WidgetTester tester, Key button) async {
  await tester.ensureVisible(find.byKey(button));
  await tester.pump();
  await tester.tap(find.byKey(button));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  if (find.byKey(button).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(button), warnIfMissed: false);
    await tester.pump();
  }
}

void main() {
  testWidgets('a repair intake: one press, one repair', (tester) async {
    final locker = repairs.MemoryLocker();
    final gateway = _HeldRepairs()..locker = locker;
    await repairs.pumpRepair(tester, gateway: gateway, locker: locker);
    await tester.tap(find.byKey(const Key('repair-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('repair-customer-name')),
      'عميل الإصلاح',
    );
    await tester.enterText(find.byKey(const Key('repair-item')), 'خواتم');
    await tester.enterText(find.byKey(const Key('repair-grams')), '1.25');
    await tester.tap(find.byKey(const Key('repair-karat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('21').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('repair-issue')), 'مفصص');
    await tester.enterText(find.byKey(const Key('repair-estimate')), '150');
    await tester.tap(find.byKey(const Key('repair-intake-submit')));
    await tester.pumpAndSettle();

    await _pressTwice(tester, const Key('repair-intake-confirm'));
    expect(gateway.keys, hasLength(1), reason: 'the second press sent');
    expect(gateway.storedAtPost, gateway.keys.single);

    gateway.gate.complete(
      const RepairRpcCommitted(
        repairId: repairs.repairId,
        replayed: false,
        result: {'ok': true},
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.keys, hasLength(1));
    expect(locker.stored, isNull);
  });

  testWidgets('a record of «النوتة»: one press, one record', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final locker = flow.MemoryLocker();
    final gateway = _HeldDebts()..locker = locker;
    await tester.pumpWidget(
      debts.host(
        DebtScreen(
          gateway: gateway,
          store: locker,
          userId: debts.userId,
          shopId: debts.shopId,
          readOnly: false,
          newKey: () => debts.key,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('debt-open-declare')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('debt-party')), 'طرف جديد');
    await tester.enterText(find.byKey(const Key('debt-reason')), 'سبب تاريخي');
    await tester.enterText(find.byKey(const Key('debt-amount')), '10.50');
    await tester.tap(find.byKey(const Key('debt-submit')));
    await tester.pumpAndSettle();

    await _pressTwice(tester, const Key('debt-confirm'));
    expect(gateway.keys, hasLength(1), reason: 'the second press sent');
    expect(gateway.storedAtPost, gateway.keys.single);

    gateway.gate.complete(
      DebtRpcCommitted(
        sourceId: debts.sourceId,
        sourceKind: 'standalone',
        commandKind: gateway.kind!,
        replayed: false,
        effect: DebtEffect.zero,
        displayStatus: 'open',
        original: BigInt.from(1050),
        settled: BigInt.zero,
        remaining: BigInt.from(1050),
        ledgerEffect: 'none',
        operationId: null,
        result: const {},
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.keys, hasLength(1));
    expect(find.byKey(const Key('debt-success')), findsOneWidget);
    expect(locker.stored, isNull);
  });
}
