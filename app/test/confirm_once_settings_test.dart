// Owner notes B3 and B4 of 2026-12-07 (plan M2) for two forms outside the
// ledger that keep no command on the device: «إنشاء الحساب» of a member and
// the subscription code. A second press while the reply is out sends nothing.
// Leaving the app before the reply is answered by the server: a member's phone
// is taken once, and a code is redeemed once (see the validation note).
import 'dart:async';

import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/shop_staff/application/shop_staff_gateway.dart';
import 'package:eldafttar/src/features/shop_staff/presentation/shop_staff_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'subscription_activation_test.dart' as subscription;

class _HeldStaff implements ShopStaffGateway {
  final gate = Completer<String>();
  final keys = <String>[];

  @override
  Future<ShopStaffDirectory> listStaff({
    required String userId,
    required String shopId,
  }) async => ShopStaffDirectory(shopId: shopId, members: const []);

  @override
  Future<String> createStaff({
    required String userId,
    required String key,
    required String name,
    required String phone,
    required String password,
    required String role,
    required Set<ShopPermission> grants,
  }) {
    keys.add(key);
    return gate.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
  testWidgets('a member account: one press, one account', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gateway = _HeldStaff();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ShopStaffScreen(
            gateway: gateway,
            userId: 'owner-1',
            shopId: 'a1000000-0000-4000-8000-000000000001',
            canWrite: () => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'موظف المحل');
    await tester.enterText(fields.at(1), '201000000009');
    await tester.enterText(fields.at(2), 'password-9');
    await tester.pumpAndSettle();

    await _pressTwice(tester, const Key('shop-staff-create'));
    expect(gateway.keys, hasLength(1), reason: 'the second press sent');

    gateway.gate.complete('b1000000-0000-4000-8000-000000000009');
    await tester.pumpAndSettle();
    expect(gateway.keys, hasLength(1));
    expect(find.text('تم إنشاء حساب الموظف.'), findsOneWidget);
  });

  testWidgets('a subscription code: one press, one redemption', (tester) async {
    final gate = Completer<SubscriptionActivationResult>();
    final gateway = subscription.ScriptActivation(
      onActivate: (key, code, shopId) => gate.future,
    );
    await subscription.pumpPanel(tester, gateway);
    await tester.enterText(
      find.byKey(const Key('subscription-code')),
      'cccccccccccccccccccccccccccccccc',
    );
    await tester.pump();

    await _pressTwice(tester, const Key('subscription-activate'));
    expect(gateway.keys, hasLength(1), reason: 'the second press sent');

    gate.complete(
      SubscriptionActivationResult(
        shopId: subscription.shop.id,
        startsAt: DateTime.utc(2026, 12, 1),
        expiresAt: DateTime.utc(2027, 1, 1),
        replayed: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.keys, hasLength(1));
  });
}
