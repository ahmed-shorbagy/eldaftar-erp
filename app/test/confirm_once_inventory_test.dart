// Owner notes B3 and B4 of 2026-12-07 (plan M2) for «الجرد الفوري»: the three
// forms (weight, item edit, cash) all confirm through the one command host,
// so the cash form stands for them. A second press while the reply is out
// sends nothing; the command is stored under the key that was sent before the
// reply comes; and the stored command is gone once the server confirms.
import 'dart:async';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/pending_financial_command.dart';
import 'package:eldafttar/src/features/inventory/presentation/inventory_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inventory_widget_test.dart'
    show
        MemoryLocker,
        QuietInventory,
        QuietOpening,
        operationId,
        shopId,
        userId;

class _OpenDay implements FinancialGateway {
  @override
  Future<FinancialDayState> dayState({required String callerUserId}) async =>
      const FinancialDayState(
        state: 'open',
        dayId: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
        businessDate: '2026-12-07',
        dayVersion: 3,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _choose(WidgetTester tester, Key field, String option) async {
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a form of «الجرد الفوري»: one press, one operation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gate = Completer<FinancialCommandResult>();
    final sent = <PendingFinancialCommand>[];
    final locker = MemoryLocker();
    String? storedAtPost;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(),
        home: InventoryScreen(
          gateway: QuietInventory((command) {
            sent.add(command);
            storedAtPost = locker.value?.key;
            return gate.future;
          }),
          statusGateway: QuietOpening(),
          dayGateway: _OpenDay(),
          userId: userId,
          shopId: shopId,
          shopName: 'متجر',
          readOnly: false,
          store: locker,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inventory-cash-adjust')));
    await tester.pumpAndSettle();
    await _choose(tester, const Key('cash-operation'), 'إضافة');
    await _choose(tester, const Key('cash-method'), 'انستا');
    await tester.enterText(find.byKey(const Key('cash-amount')), '2500');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('command-review')));
    await tester.tap(find.byKey(const Key('command-review')));
    await tester.pumpAndSettle();

    const confirm = Key('command-submit');
    await tester.ensureVisible(find.byKey(confirm));
    await tester.tap(find.byKey(confirm));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    if (find.byKey(confirm).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(confirm), warnIfMissed: false);
      await tester.pump();
    }
    expect(sent, hasLength(1), reason: 'the second press sent');
    expect(storedAtPost, sent.single.key);
    expect(locker.value?.key, sent.single.key);

    gate.complete(const FinancialCommitted(operationId, replayed: false));
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(locker.value, isNull);
    expect(tester.takeException(), isNull);
  });
}
