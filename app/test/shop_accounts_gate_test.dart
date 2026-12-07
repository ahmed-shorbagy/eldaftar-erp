import 'dart:async';

import 'package:eldafttar/src/config/supabase_startup.dart';
import 'package:eldafttar/src/features/auth/domain/auth_gateway.dart';
import 'package:eldafttar/src/features/auth/presentation/auth_gate.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account_gateway.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_sync.dart';
import 'package:eldafttar/src/features/shop_accounts/presentation/shop_accounts_gate.dart';
import 'package:eldafttar/src/shell/shell_copy.dart';
import 'package:eldafttar/src/shell/shop_workspace.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const shopId = '11111111-1111-4111-8111-111111111111';
ShopAccount account(ShopEntitlement entitlement) => ShopAccount(
  id: shopId,
  name: 'متجر تجريبي',
  role: 'owner',
  entitlement: entitlement,
);

class FakeShops implements ShopAccountGateway {
  List<ShopAccount> accounts = [];
  List<SubscriptionNotice> notices = [];
  bool failList = false;
  ShopAccountFailure listFailure = ShopAccountFailure.unavailable;
  Object? listThrows;
  bool failDismiss = false;
  Completer<List<ShopAccount>>? listCompletion;
  int dismissCalls = 0;

  @override
  Future<List<ShopAccount>> listMyShopAccounts() async {
    if (listCompletion != null) return listCompletion!.future;
    if (listThrows != null) throw listThrows!;
    if (failList) throw ShopAccountException(listFailure);
    return accounts;
  }

  @override
  Future<List<SubscriptionNotice>> listMySubscriptionNotices() async => notices;

  @override
  Future<void> dismissSubscriptionNotice({
    required String shopId,
    required SubscriptionNoticeKind kind,
    required DateTime expiresAt,
  }) async {
    dismissCalls++;
    if (failDismiss) {
      throw const SubscriptionNoticeException(
        SubscriptionNoticeFailure.unavailable,
      );
    }
    notices = [
      for (final notice in notices)
        if (notice.shopId != shopId ||
            notice.kind != kind ||
            notice.expiresAt != expiresAt)
          notice,
    ];
  }

  @override
  Future<SubscriptionActivationResult> activateSubscription({
    required String requestKey,
    required String code,
    required String shopId,
  }) async {
    throw const SubscriptionActivationException(
      SubscriptionActivationFailure.unavailable,
    );
  }
}

class FakeAuth implements AuthGateway {
  AuthStatus current = AuthStatus.signedIn;
  final controller = StreamController<AuthStatus>.broadcast();

  @override
  AuthStatus get status => current;
  @override
  Stream<AuthStatus> get changes => controller.stream;
  @override
  Future<void> signIn(SignInRequest request) async {
    current = AuthStatus.signedIn;
    controller.add(current);
  }

  @override
  Future<OwnerRegistrationResult> registerOwner(
    OwnerRegistration registration,
  ) {
    throw UnimplementedError();
  }

  @override
  Future<List<Governorate>> loadGovernorates() async => const [];

  @override
  Future<void> signOut() async {
    current = AuthStatus.signedOut;
    controller.add(current);
  }

  void expire() {
    current = AuthStatus.signedOut;
    controller.add(current);
  }
}

class FakeSync implements ShopSyncGateway {
  final events = StreamController<ShopSyncSnapshot>.broadcast();
  ShopSyncSnapshot? latest = const ShopSyncSnapshot(
    shopId: shopId,
    revision: 1,
  );

  @override
  Stream<ShopSyncSnapshot> watch({
    required String shopId,
    required String userId,
  }) => events.stream;

  @override
  Future<ShopSyncSnapshot?> read({required String shopId}) async => latest;

  @override
  Future<void> close() async {
    if (!events.isClosed) await events.close();
  }
}

Future<void> replayAppLifecycle(WidgetTester tester) async {
  const sequence = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];
  for (final state in sequence) {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }
}

Future<void> pumpGate(
  WidgetTester tester,
  FakeShops shops, {
  Size size = const Size(390, 844),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: ShopAccountsGate(
        gateway: shops,
        onSignOut: () async {},
        onToggleTheme: (_) async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty account list explains there are no memberships', (
    tester,
  ) async {
    final shops = FakeShops();
    await pumpGate(tester, shops);
    expect(find.byKey(const Key('shop-empty')), findsOneWidget);
    expect(find.byKey(const Key('shop-empty-sign-out')), findsOneWidget);
    expect(find.byTooltip('تسجيل الخروج'), findsOneWidget);
    expect(find.text('إنشاء المتجر'), findsNothing);
    expect(find.byKey(const Key('shop-name')), findsNothing);
    expect(find.text('اختر المتجر'), findsNothing);
    expect(
      Directionality.of(tester.element(find.byKey(const Key('shop-empty')))),
      TextDirection.rtl,
    );
  });

  for (final entry in [
    (ShopEntitlement.pending, 'قيد التفعيل'),
    (ShopEntitlement.expired, 'منتهي - للعرض فقط'),
  ]) {
    testWidgets('${entry.$1.name} account opens without a selection step', (
      tester,
    ) async {
      final shops = FakeShops()..accounts = [account(entry.$1)];
      await pumpGate(tester, shops);
      expect(find.text(entry.$2), findsOneWidget);
      expect(find.text('اختر المتجر'), findsNothing);
      expect(find.text(ShellCopy.prototypeLabel), findsNothing);
    });
  }

  testWidgets('active account opens the daily ledger directly', (tester) async {
    final shops = FakeShops()..accounts = [account(ShopEntitlement.active)];
    await pumpGate(tester, shops);
    expect(find.text(ShellCopy.prototypeLabel), findsNothing);
    expect(find.text('اختر المتجر'), findsNothing);
    expect(find.text('الدفتر اليومي'), findsOneWidget);
    expect(find.text(ShellCopy.prototypeLabel), findsNothing);
  });

  testWidgets('list RPC failure hides accounts and supports retry', (
    tester,
  ) async {
    final shops = FakeShops()..failList = true;
    await pumpGate(tester, shops);
    expect(find.byKey(const Key('shop-error')), findsOneWidget);
    expect(find.byKey(const Key('shop-empty')), findsNothing);
    shops.failList = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop-empty')), findsOneWidget);
    expect(find.text('إنشاء المتجر'), findsNothing);
  });

  // A3 on the emulator, 2026-12-07: with the network cut for a minute, the
  // minute's read of the shop list failed and the gate replaced the whole
  // ledger, and any form open over it, with «خدمة المتاجر غير متاحة الآن.
  // حاول مجددًا.». The same happened while the app sat in the background.
  for (final failure in <Object>[
    const ShopAccountException(ShopAccountFailure.unavailable),
    const ShopAccountException(ShopAccountFailure.invalidResponse),
    TimeoutException('network'),
  ]) {
    testWidgets('a failed background read keeps the shop open: $failure', (
      tester,
    ) async {
      final shops = FakeShops()..accounts = [account(ShopEntitlement.active)];
      await pumpGate(tester, shops);
      expect(find.text('الدفتر اليومي'), findsOneWidget);
      final workspace = tester.state(find.byType(ShopWorkspace));
      final pushed = GlobalKey();
      Navigator.of(
        tester.element(find.text('الدفتر اليومي')),
      ).push(MaterialPageRoute<void>(builder: (_) => SizedBox(key: pushed)));
      await tester.pumpAndSettle();
      shops.listThrows = failure;
      await replayAppLifecycle(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shop-error')), findsNothing);
      expect(find.byKey(pushed), findsOneWidget);
      Navigator.of(pushed.currentContext!).pop();
      await tester.pumpAndSettle();
      expect(find.text('الدفتر اليومي'), findsOneWidget);
      expect(tester.state(find.byType(ShopWorkspace)), same(workspace));
      shops.listThrows = null;
      await replayAppLifecycle(tester);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(ShopWorkspace)), same(workspace));
    });
  }

  testWidgets('a refused session still closes the open shop', (tester) async {
    final shops = FakeShops()..accounts = [account(ShopEntitlement.active)];
    await pumpGate(tester, shops);
    expect(find.text('الدفتر اليومي'), findsOneWidget);
    shops
      ..failList = true
      ..listFailure = ShopAccountFailure.unauthorized;
    await replayAppLifecycle(tester);
    await tester.pumpAndSettle();
    expect(find.text('الدفتر اليومي'), findsNothing);
    expect(find.byKey(const Key('shop-error')), findsOneWidget);
  });

  testWidgets('revocation closes the ledger on shop refresh', (tester) async {
    final shops = FakeShops()..accounts = [account(ShopEntitlement.active)];
    await pumpGate(tester, shops);
    expect(find.text('الدفتر اليومي'), findsOneWidget);
    shops.accounts = [];
    await replayAppLifecycle(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('لم يعد لديك وصول'), findsOneWidget);
    expect(find.text(ShellCopy.prototypeLabel), findsNothing);
  });

  testWidgets('session expiry removes the shop view', (tester) async {
    final shops = FakeShops()..accounts = [account(ShopEntitlement.active)];
    final auth = FakeAuth();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        home: AuthGate(
          supabaseStatus: SupabaseStartupStatus.ready,
          authGateway: auth,
          shopAccountGateway: shops,
          onToggleTheme: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الدفتر اليومي'), findsOneWidget);
    expect(find.text(ShellCopy.prototypeLabel), findsNothing);
    auth.expire();
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text(ShellCopy.prototypeLabel), findsNothing);
    await auth.controller.close();
  });

  testWidgets('late shop response cannot cross an owner switch', (
    tester,
  ) async {
    final oldRequest = Completer<List<ShopAccount>>();
    final oldShops = FakeShops()..listCompletion = oldRequest;
    final newShops = FakeShops();
    var userId = 'owner-a';

    Widget gate(FakeShops shops) => MaterialApp(
      locale: const Locale('ar'),
      home: ShopAccountsGate(
        gateway: shops,
        currentUserId: () => userId,
        onSignOut: () async {},
        onToggleTheme: (_) async {},
      ),
    );

    await tester.pumpWidget(gate(oldShops));
    await tester.pump();
    userId = 'owner-b';
    await tester.pumpWidget(gate(newShops));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop-empty')), findsOneWidget);

    oldRequest.complete([account(ShopEntitlement.active)]);
    await tester.pump();
    expect(find.byKey(const Key('shop-empty')), findsOneWidget);
    expect(find.byKey(const Key('shop-$shopId')), findsNothing);
  });

  testWidgets('pending and expired shops open the activation dialog once', (
    tester,
  ) async {
    for (final entitlement in [
      ShopEntitlement.pending,
      ShopEntitlement.expired,
    ]) {
      final shops = FakeShops()..accounts = [account(entitlement)];
      await pumpGate(tester, shops);
      expect(find.byKey(const Key('subscription-activation')), findsWidgets);
      expect(find.byKey(const Key('subscription-code')), findsWidgets);
      await tester.tap(find.byKey(const Key('subscription-dismiss')).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('subscription-open')), findsOneWidget);
      shops.accounts = [account(entitlement)];
      await replayAppLifecycle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'pending shop follows a remote activation without reopening the dialog',
    (tester) async {
      final shops = FakeShops()..accounts = [account(ShopEntitlement.pending)];
      final sync = FakeSync();
      addTearDown(sync.close);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light(),
          home: ShopAccountsGate(
            gateway: shops,
            syncGateway: sync,
            currentUserId: () => 'owner-a',
            onSignOut: () async {},
            onToggleTheme: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('subscription-activation')), findsWidgets);
      await tester.tap(find.byKey(const Key('subscription-dismiss')).last);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      shops.accounts = [account(ShopEntitlement.active)];
      sync.latest = const ShopSyncSnapshot(
        shopId: shopId,
        revision: 2,
        subscriptionRevision: 1,
      );
      sync.events.add(sync.latest!);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('الدفتر اليومي'), findsOneWidget);
      expect(find.text('قيد التفعيل'), findsNothing);
    },
  );

  testWidgets('pending status fits narrow and desktop in both themes', (
    tester,
  ) async {
    for (final size in [const Size(320, 640), const Size(1440, 900)]) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final shops = FakeShops()
          ..accounts = [account(ShopEntitlement.pending)];
        await pumpGate(tester, shops, size: size, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.text('قيد التفعيل'), findsOneWidget);
        expect(find.text('اختر المتجر'), findsNothing);
      }
    }
  });

  testWidgets('renewal notice follows the server payload and can dismiss', (
    tester,
  ) async {
    final expires = DateTime.utc(2026, 10, 28, 12);
    final shops = FakeShops()
      ..accounts = [account(ShopEntitlement.active)]
      ..notices = [
        SubscriptionNotice(
          shopId: shopId,
          kind: SubscriptionNoticeKind.renewalDue,
          expiresAt: expires,
        ),
      ];
    await pumpGate(tester, shops);
    expect(find.byKey(const Key('subscription-notice-banner')), findsOneWidget);
    expect(find.text('تذكير بتجديد الاشتراك'), findsOneWidget);
    expect(find.byKey(const Key('subscription-notice-renew')), findsOneWidget);
    await tester.tap(find.byKey(const Key('subscription-notice-dismiss')));
    await tester.pumpAndSettle();
    expect(shops.dismissCalls, 1);
    expect(find.byKey(const Key('subscription-notice-banner')), findsNothing);
  });

  testWidgets('failed dismiss keeps the notice visible with retry copy', (
    tester,
  ) async {
    final expires = DateTime.utc(2026, 10, 28, 12);
    final shops = FakeShops()
      ..failDismiss = true
      ..accounts = [account(ShopEntitlement.active)]
      ..notices = [
        SubscriptionNotice(
          shopId: shopId,
          kind: SubscriptionNoticeKind.renewalDue,
          expiresAt: expires,
        ),
      ];
    await pumpGate(tester, shops);
    await tester.tap(find.byKey(const Key('subscription-notice-dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('subscription-notice-banner')), findsOneWidget);
    expect(
      find.byKey(const Key('subscription-notice-dismiss-error')),
      findsOneWidget,
    );
  });

  testWidgets(
    'expired notice dismiss leaves the read-only access banner and renew',
    (tester) async {
      final expires = DateTime.utc(2026, 10, 20, 12);
      final shops = FakeShops()
        ..accounts = [account(ShopEntitlement.expired)]
        ..notices = [
          SubscriptionNotice(
            shopId: shopId,
            kind: SubscriptionNoticeKind.expired,
            expiresAt: expires,
          ),
        ];
      await pumpGate(tester, shops);
      expect(find.byType(AlertDialog), findsWidgets);
      await tester.tap(find.byKey(const Key('subscription-dismiss')).last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('subscription-notice-banner')),
        findsOneWidget,
      );
      expect(find.text('انتهى الاشتراك'), findsWidgets);
      await tester.tap(find.byKey(const Key('subscription-notice-dismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('subscription-notice-banner')), findsNothing);
      expect(find.text('منتهي - للعرض فقط'), findsWidgets);
      expect(find.byKey(const Key('subscription-open')), findsWidgets);
    },
  );

  testWidgets('subscription notice fits phone and desktop in both themes', (
    tester,
  ) async {
    final expires = DateTime.utc(2026, 10, 28, 12);
    for (final size in [const Size(320, 640), const Size(1440, 900)]) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final shops = FakeShops()
          ..accounts = [account(ShopEntitlement.active)]
          ..notices = [
            SubscriptionNotice(
              shopId: shopId,
              kind: SubscriptionNoticeKind.renewalDue,
              expiresAt: expires,
            ),
          ];
        await pumpGate(tester, shops, size: size, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('subscription-notice-banner')),
          findsOneWidget,
        );
        expect(
          Directionality.of(
            tester.element(find.byKey(const Key('subscription-notice-banner'))),
          ),
          TextDirection.rtl,
        );
      }
    }
  });

  testWidgets('retention warning names the shop date and dismisses once', (
    tester,
  ) async {
    final expires = DateTime.utc(2026, 6, 16, 21);
    final shops = FakeShops()
      ..accounts = [account(ShopEntitlement.expired)]
      ..notices = [
        SubscriptionNotice(
          shopId: shopId,
          kind: SubscriptionNoticeKind.retentionEnding,
          expiresAt: expires,
          retentionEndsOn: '2026-10-16',
        ),
      ];
    await pumpGate(tester, shops, size: const Size(320, 700));
    expect(tester.takeException(), isNull);
    final dialog = find.byType(AlertDialog);
    if (dialog.evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('subscription-dismiss')).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('اقتراب نهاية مدة الاحتفاظ'), findsOneWidget);
    await pumpGate(
      tester,
      shops,
      size: const Size(1440, 900),
      brightness: Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    final darkDialog = find.byType(AlertDialog);
    if (darkDialog.evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('subscription-dismiss')).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('اقتراب نهاية مدة الاحتفاظ'), findsOneWidget);
    expect(find.textContaining('2026-10-16'), findsOneWidget);
    expect(find.textContaining('لا يحذفها'), findsOneWidget);
    expect(find.byKey(const Key('subscription-notice-renew')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('subscription-notice-dismiss')));
    await tester.pumpAndSettle();
    expect(shops.dismissCalls, 1);
    expect(find.byKey(const Key('subscription-notice-banner')), findsNothing);
    expect(find.text('منتهي - للعرض فقط'), findsWidgets);
  });
}
