// Owner notes B3 and B4 of 2026-12-07 (plan M2, the item left open) for
// «مظهر الفاتورة»: a second press of «حفظ المظهر» while the reply is out
// sends nothing; the request is stored under the key that was sent before
// the reply comes; and the stored request is gone once the server confirms.
import 'dart:async';
import 'dart:io';

import 'package:eldafttar/src/features/invoice_appearance/application/invoice_appearance_gateway.dart';
import 'package:eldafttar/src/features/invoice_appearance/data/logo_upload_store.dart';
import 'package:eldafttar/src/features/invoice_appearance/presentation/invoice_appearance_screen.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'invoice_appearance_screen_test.dart'
    show AppearanceTestGateway, AppearanceTestLocker;

const _key = 'a1777777-7777-4777-8777-777777777777';

class _HeldGateway extends AppearanceTestGateway {
  _HeldGateway(this.locker);

  final AppearanceTestLocker locker;
  final gate = Completer<void>();
  var sends = 0;
  String? storedAtSend;

  @override
  Future<AppearanceTransport> sendAppearance({
    required String userId,
    required String shopId,
    required String key,
    required Map<String, Object?> body,
  }) async {
    sends++;
    storedAtSend = locker.command?.key;
    await gate.future;
    return super.sendAppearance(
      userId: userId,
      shopId: shopId,
      key: key,
      body: body,
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = await File('assets/fonts/Cairo.ttf').readAsBytes();
    await (FontLoader(
      'Cairo',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  testWidgets('the invoice appearance: one press, one save', (t) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final locker = AppearanceTestLocker();
    final gateway = _HeldGateway(locker);
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: InvoiceAppearanceScreen(
            gateway: gateway,
            store: locker,
            userId: 'a1111111-1111-4111-8111-111111111111',
            shopId: 'a1222222-2222-4222-8222-222222222222',
            canRead: () => true,
            canWrite: () => true,
            logoStore: MemoryLogoUploadStore(),
            newKey: () => _key,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('appearance-slogan')), 'شعار تجربة');
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('appearance-review')));
    await t.tap(find.byKey(const Key('appearance-review')));
    await t.pumpAndSettle();

    const save = Key('appearance-save');
    await t.ensureVisible(find.byKey(save));
    await t.tap(find.byKey(save));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<FilledButton>(find.byKey(save)).onPressed, isNull);
    await t.tap(find.byKey(save), warnIfMissed: false);
    await t.pump();
    expect(gateway.sends, 1, reason: 'the second press sent');
    expect(gateway.storedAtSend, _key);

    gateway.gate.complete();
    await t.pumpAndSettle();
    expect(gateway.sends, 1);
    expect(locker.command, isNull);
    expect(find.textContaining('حُفظت المراجعة 1'), findsOneWidget);
  });
}
