// Owner notes B3 and B4 of 2026-12-07 (plan M2) for «رسالة الفاتورة»: a
// second press of «حفظ» while the reply is out sends nothing; the request is
// stored under the key that was sent before the reply comes; and the stored
// request is gone once the server confirms.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'customer_widget_test.dart' show customerHost, size;
import 'invoice_message_test.dart';
import 'invoice_message_widget_test.dart' show messageSettings, tapMessage;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = await File('assets/fonts/Cairo.ttf').readAsBytes();
    await (FontLoader(
      'Cairo',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  testWidgets('the invoice message: one press, one save', (t) async {
    size(t);
    final gate = Completer<void>();
    final g = MessageFake(), locker = MessageLocker();
    String? storedAtSend;
    g.beforeSend = () {
      storedAtSend = locker.command?.key;
      return gate.future;
    };
    await t.pumpWidget(customerHost(messageSettings(g, locker)));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('message-editor')), 'شكرًا لك');
    await t.pumpAndSettle();
    await tapMessage(t, find.byKey(const Key('message-review')));

    const save = Key('message-save');
    await t.tap(find.byKey(save));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    if (find.byKey(save).evaluate().isNotEmpty) {
      await t.tap(find.byKey(save), warnIfMissed: false);
      await t.pump();
    }
    expect(g.sends, 1, reason: 'the second press sent');
    expect(storedAtSend, messageKey);

    gate.complete();
    await t.pumpAndSettle();
    expect(g.sends, 1);
    expect(locker.command, isNull);
    expect(find.text('تم حفظ نص الرسالة.'), findsOneWidget);
  });
}
