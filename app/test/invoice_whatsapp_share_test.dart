import 'dart:typed_data';

import 'package:eldafttar/src/features/daily_ledger/application/financial_gateway.dart';
import 'package:eldafttar/src/features/daily_ledger/application/invoice_whatsapp_share.dart';
import 'package:eldafttar/src/features/daily_ledger/presentation/invoice_pdf_share_dialog.dart';
import 'package:eldafttar/src/features/invoice_message/application/message_gateway.dart';
import 'package:eldafttar/src/features/invoice_message/data/url_message_launcher.dart';
import 'package:eldafttar/src/features/invoice_message/domain/synthetic_message.dart';
import 'package:eldafttar/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

import 'financial_trade_screen_test.dart' show FakeFinancialGateway;
import 'meeting_ui_completion_test.dart' show completionUser, completionShop;

const shareOperationId = 'a1333333-3333-4333-8333-333333333333';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the launcher tries WhatsApp directly before the web link', () async {
    final seen = <Uri>[];
    final launcher = UrlMessageLauncher(
      open: (uri, {required LaunchMode mode}) async {
        seen.add(uri);
        return seen.length == 2;
      },
    );
    expect(
      await launcher.launch(Uri.parse('https://wa.me/201012345678?text=مرحبا')),
      MessageLaunch.opened,
    );
    expect(seen.first.scheme, 'whatsapp');
    expect(seen.first.queryParameters['phone'], '201012345678');
    expect(seen.last.scheme, 'https');
  });

  test(
    'without a number the launcher lets the owner choose the chat',
    () async {
      final seen = <Uri>[];
      final launcher = UrlMessageLauncher(
        open: (uri, {required LaunchMode mode}) async {
          seen.add(uri);
          return true;
        },
      );
      expect(
        await launcher.launch(Uri.https('wa.me', '/', {'text': 'مرحبا'})),
        MessageLaunch.opened,
      );
      expect(seen.single.scheme, 'whatsapp');
      expect(seen.single.queryParameters.containsKey('phone'), isFalse);
      expect(seen.single.queryParameters['text'], 'مرحبا');
    },
  );

  // Owner, 2026-11-30: «الرسالة اللي بتتبعت مع كل فاتورة ناقصة». WhatsApp
  // dropped the text handed over with the PDF, so the message is its own step.
  testWidgets('the PDF goes first and the message opens on the way back', (
    t,
  ) async {
    final gateway = MessageShareGateway();
    final calls = <ShareCall>[];
    final messages = FakeLauncher();
    await t.pumpWidget(
      _dialog(gateway, whatsapp: FakeWhatsapp(calls), launcher: messages),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('invoice-image-share')), findsNothing);
    expect(find.byKey(const Key('invoice-pdf-share')), findsOneWidget);
    expect(find.byKey(const Key('invoice-whatsapp-message')), findsNothing);
    await t.tap(find.byKey(const Key('invoice-whatsapp-pdf')));
    await t.pumpAndSettle();
    expect(String.fromCharCodes(calls.single.pdf.take(4)), '%PDF');
    expect(calls.single.filename, 'الفاتورة.pdf');
    expect(calls.single.phone, '201012345678');
    expect(messages.opened, isEmpty);
    expect(
      find.text(
        'فُتحت محادثة العميل في واتساب ومعها الفاتورة. أرسلها، ثم ارجع هنا لتُفتح رسالة الفاتورة.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('invoice-whatsapp-message')), findsOneWidget);

    // The owner sends the PDF in WhatsApp and comes back.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(messages.opened.single.host, 'wa.me');
    expect(messages.opened.single.pathSegments.single, '201012345678');
    final text = messages.opened.single.queryParameters['text']!;
    // The owner's default message of 2026-12-07 (ADR 0058 decision 18): the
    // customer and the shop, no number or total; the PDF before it has both.
    expect(
      text,
      'أهلاً عميل تجريبي، يسعدنا التعامل مع متجر تجريبي، وشكراً لتعاملكم معنا.',
    );
    expect(
      find.text(
        'فُتحت محادثة العميل ومعها رسالة الفاتورة. أرسلها ثم أكّد هنا.',
      ),
      findsOneWidget,
    );

    // Coming back again does not open the message a second time by itself.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(messages.opened, hasLength(1));

    // The button sends it again on request.
    await t.tap(find.byKey(const Key('invoice-whatsapp-message')));
    await t.pumpAndSettle();
    expect(messages.opened, hasLength(2));
  });

  testWidgets('after the share sheet the message opens at once', (t) async {
    final calls = <ShareCall>[];
    final messages = FakeLauncher();
    await t.pumpWidget(
      _dialog(
        MessageShareGateway(),
        whatsapp: FakeWhatsapp(calls, result: WhatsappShareResult.sheetOpened),
        launcher: messages,
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('invoice-whatsapp-pdf')));
    await t.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(messages.opened, hasLength(1));
    expect(
      find.text(
        'فُتحت محادثة العميل ومعها رسالة الفاتورة. أرسلها ثم أكّد هنا.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a message that cannot open says so and can be tried again', (
    t,
  ) async {
    final messages = FakeLauncher(result: MessageLaunch.unavailable);
    await t.pumpWidget(
      _dialog(
        MessageShareGateway(),
        whatsapp: FakeWhatsapp(<ShareCall>[]),
        launcher: messages,
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('invoice-whatsapp-pdf')));
    await t.pumpAndSettle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(
      find.textContaining('تعذر فتح واتساب لإرسال رسالة الفاتورة'),
      findsOneWidget,
    );
    messages.result = MessageLaunch.opened;
    await t.tap(find.byKey(const Key('invoice-whatsapp-message')));
    await t.pumpAndSettle();
    expect(messages.opened, hasLength(2));
    expect(
      find.text(
        'فُتحت محادثة العميل ومعها رسالة الفاتورة. أرسلها ثم أكّد هنا.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a message that cannot be prepared is reported, not dropped', (
    t,
  ) async {
    final messages = FakeLauncher();
    await t.pumpWidget(
      _dialog(
        MessageShareGateway()..failSource = true,
        whatsapp: FakeWhatsapp(<ShareCall>[]),
        launcher: messages,
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('invoice-whatsapp-pdf')));
    await t.pumpAndSettle();
    expect(find.textContaining('تعذر تجهيز رسالة الفاتورة'), findsOneWidget);
    expect(find.byKey(const Key('invoice-whatsapp-message')), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(messages.opened, isEmpty);
  });

  testWidgets('a missing WhatsApp app falls back to the share sheet', (
    t,
  ) async {
    final gateway = _DispatchMessageGateway();
    final calls = <ShareCall>[];
    final fallback = <String>[];
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: InvoicePdfShareDialog(
            gateway: gateway,
            userId: completionUser,
            shopId: completionShop,
            operationId: shareOperationId,
            canRead: () => true,
            canWrite: () => true,
            whatsapp: FakeWhatsapp(
              calls,
              result: WhatsappShareResult.notInstalled,
            ),
            share: (bytes, name) async {
              fallback.add(name);
              return true;
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('invoice-whatsapp-pdf')));
    await t.pumpAndSettle();
    expect(fallback.single, 'الفاتورة.pdf');
    expect(find.byKey(const Key('invoice-whatsapp-message')), findsNothing);
    expect(
      find.text('واتساب غير مثبت. اختر تطبيقاً للمشاركة.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('invoice-pdf-confirm')), findsOneWidget);
    expect(gateway.confirms, 0);
  });
}

Widget _dialog(
  FinancialGateway gateway, {
  required InvoiceWhatsappShare whatsapp,
  required MessageLauncher launcher,
}) => MaterialApp(
  theme: AppTheme.dark(),
  home: Scaffold(
    body: InvoicePdfShareDialog(
      gateway: gateway,
      userId: completionUser,
      shopId: completionShop,
      operationId: shareOperationId,
      canRead: () => true,
      canWrite: () => true,
      whatsapp: whatsapp,
      messageLauncher: launcher,
    ),
  ),
);

final class FakeLauncher implements MessageLauncher {
  FakeLauncher({this.result = MessageLaunch.opened});
  MessageLaunch result;
  final opened = <Uri>[];

  @override
  Future<MessageLaunch> launch(Uri uri) async {
    opened.add(uri);
    return result;
  }
}

final class ShareCall {
  const ShareCall(this.pdf, this.filename, this.phone, this.text);
  final Uint8List pdf;
  final String filename;
  final String? phone;
  final String text;
}

final class FakeWhatsapp implements InvoiceWhatsappShare {
  FakeWhatsapp(this.calls, {this.result = WhatsappShareResult.opened});
  final List<ShareCall> calls;
  final WhatsappShareResult result;

  @override
  Future<WhatsappShareResult> sharePdf({
    required Uint8List pdf,
    required String filename,
    required String? phoneDigits,
    required String text,
    Rect? origin,
  }) async {
    calls.add(ShareCall(pdf, filename, phoneDigits, text));
    return result;
  }
}

final class MessageShareGateway extends FakeFinancialGateway
    implements InvoiceMessageGateway {
  var failSource = false;

  Map<String, Object?> get _sale {
    final base = syntheticMessageOperation();
    final payload = Map<String, Object?>.from(base['payload']! as Map);
    payload['customer_phone'] = '01012345678';
    return {
      ...base,
      'operation_id': shareOperationId,
      'shop_id': completionShop,
      'payload': payload,
    };
  }

  MessageProfile get _profile => const MessageProfile(
    shop: completionShop,
    revision: 0,
    template: null,
    canWrite: true,
    zone: 'Africa/Cairo',
  );

  @override
  Object? messageSession(String userId) => 'session';

  @override
  Future<Map<String, Object?>> operation({
    required String callerUserId,
    required String operationId,
  }) async => _sale;

  @override
  Future<MessageProfile> readMessage(String user, String shop) async =>
      _profile;

  @override
  Future<MessageReview> reviewMessage(
    String user,
    String shop,
    Map<String, Object?> payload,
  ) async => const MessageReview('ready', 0, true);

  @override
  Future<MessageTransport> sendMessage(
    String user,
    String shop,
    Map<String, Object?> body,
  ) async => const MessageTransport();

  @override
  Future<MessageTransport> messageStatus(
    String user,
    String shop,
    Map<String, Object?> body,
  ) async => const MessageTransport(absent: true);

  @override
  Future<MessageSource> readMessageSource(
    String user,
    String shop,
    String operation,
  ) async => failSource
      ? throw const MessageGatewayException('unavailable')
      : MessageSource(_profile, _sale);
}

final class _DispatchMessageGateway extends MessageShareGateway
    implements InvoiceDispatchGateway {
  var confirms = 0;

  @override
  Future<PendingInvoicePage> pendingInvoiceSends({
    required String callerUserId,
    int? beforeSequence,
  }) async => const PendingInvoicePage(<PendingInvoice>[], null);

  @override
  Future<InvoiceDispatchState> dispatchState({
    required String callerUserId,
    required String operationId,
  }) async => const InvoiceDispatchState(ownerConfirmed: false);

  @override
  Future<FinancialCommandResult> confirmWhatsappSend({
    required String callerUserId,
    required String operationId,
    required String idempotencyKey,
  }) async {
    confirms++;
    return const FinancialCommitted('sent', replayed: false);
  }
}
