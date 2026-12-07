// Owner note B8 supplied on 2026-12-07 (ADR 0058 decision 18): «ألغي …
// الجدول الصغير بتاع مجموع الأوزان»; «الفاتورة رقم واحد أُنشئ … مش عاوزها»;
// the message «أهلاً {اسم العميل}، يسعدنا التعامل مع {اسم المحل}، وشكراً
// لتعاملكم معنا.»; the fields «زي ميتا».
import 'dart:convert';
import 'dart:io';

import 'package:eldafttar/src/features/invoice_appearance/application/branded_invoice_pdf.dart';
import 'package:eldafttar/src/features/invoice_appearance/domain/appearance_rules.dart';
import 'package:eldafttar/src/features/invoice_appearance/domain/branded_invoice_document.dart';
import 'package:eldafttar/src/features/invoice_message/domain/message_template.dart';
import 'package:eldafttar/src/features/invoice_message/domain/synthetic_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'customer_widget_test.dart' show customerHost, size;
import 'invoice_message_test.dart';
import 'invoice_message_widget_test.dart' show messageSettings, tapMessage;

Map<String, Object?> _source(String kind) => {
  'operation_id': 'a1333333-3333-4333-8333-333333333333',
  'kind': kind,
  'shop_name': 'مجوهرات الاختبار',
  'shop_sequence': '44',
  'actor_display_name': 'بائع الاختبار',
  'time_zone': 'Africa/Cairo',
  'occurred_at': '2026-10-17T08:00:00.000000Z',
  'occurred_at_shop': '2026-10-17T10:00:00',
  'payload': {
    'total_piastres': '104002',
    'customer_name': 'طرف معاينة',
    'description': '',
    'note': '',
    'items': [
      {
        'item_name': 'خواتم',
        'category': 'worked_jewelry',
        'karat': 18,
        'milligrams': '1830',
        'count': '1',
        'line_price_piastres': null,
      },
      {
        'item_name': 'كسر عيار 21',
        'category': 'scrap',
        'karat': 21,
        'milligrams': '3000',
        'count': null,
        'line_price_piastres': null,
      },
    ],
    'tenders': [
      {'method': 'cash', 'piastres': '104002'},
    ],
    if (kind == 'purchase') 'purchase_obligation_piastres': '0',
  },
};

Future<String> _pdfText(List<int> bytes) async {
  final dir = await Directory.systemTemp.createTemp('eldaftar-pdf-');
  final path = '${dir.path}${Platform.pathSeparator}invoice.pdf';
  await File(path).writeAsBytes(bytes);
  final python = await Process.run(
    'python',
    [
      '-c',
      '''
import sys
import pypdfium2 as pdfium
document = pdfium.PdfDocument(sys.argv[1])
print("\\n".join(page.get_textpage().get_text_bounded() for page in document))
''',
      path,
    ],
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
    environment: const {'PYTHONIOENCODING': 'utf-8'},
  );
  if (python.exitCode != 0) fail('pdf_text_unavailable ${python.stderr}');
  await dir.delete(recursive: true);
  return '${python.stdout}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final template in InvoiceTemplate.values) {
    for (final kind in const ['sale', 'purchase']) {
      test('no weight box and no copy line: ${template.wire} $kind', () async {
        final pdf = await buildBrandedInvoicePdf(
          BrandedInvoiceDocument.fromConfirmed(
            source: _source(kind),
            edition: 3,
            contentSha256: 'ab' * 32,
            appearanceRevision: 1,
            template: template,
            accent: InvoiceAccent.brown,
            // The dark style exists from render version 2.
            renderVersion: template == InvoiceTemplate.dark ? 2 : 1,
            copyCreatedAtUtc: '2026-10-17T10:00:00.000000Z',
            copyCreatedAtShop: '2026-10-17T12:00:00',
          ),
        );
        final text = await _pdfText(pdf);
        expect(text, contains('مجوهرات الاختبار'));
        expect(text, contains(kind == 'sale' ? 'طريقة الدفع' : 'المدفوع'));
        expect(text, isNot(contains('إجمالي الوزن')));
        expect(text, isNot(contains('نسخة رقم')));
        expect(text, isNot(contains('أُنشئت')));
        // The lines keep their own weights.
        expect(text, contains('1.83'));
        // A scrap line of a sale (ADR 0058 decision 16) keeps its space.
        expect(text, contains('كسر عيار 21'));
      });
    }
  }

  group('the default message (B8.3)', () {
    test('his words, with the customer and the shop', () {
      expect(
        defaultInvoiceMessage,
        'أهلاً {customer_name}، يسعدنا التعامل مع {shop_name}، '
        'وشكراً لتعاملكم معنا.',
      );
      expect(
        MessageTemplate.parse(null).render(syntheticMessageOperation()),
        'أهلاً عميل تجريبي، يسعدنا التعامل مع متجر تجريبي، '
        'وشكراً لتعاملكم معنا.',
      );
    });

    test('with no customer name it opens «أهلاً بحضرتك،»', () {
      final source = syntheticMessageOperation();
      (source['payload'] as Map)['customer_name'] = '  ';
      expect(
        MessageTemplate.parse(null).render(source),
        'أهلاً بحضرتك، يسعدنا التعامل مع متجر تجريبي، '
        'وشكراً لتعاملكم معنا.',
      );
      (source['payload'] as Map).remove('customer_name');
      expect(
        MessageTemplate.parse('').render(source),
        startsWith('أهلاً بحضرتك،'),
      );
    });

    test('a saved message renders as before', () {
      final source = syntheticMessageOperation();
      (source['payload'] as Map)['customer_name'] = '';
      expect(
        MessageTemplate.parse(
          'مرحباً {customer_name} من {shop_name}',
        ).render(source),
        'مرحباً  من متجر تجريبي',
      );
    });
  });

  group('fields read as fields (B8.4)', () {
    test('a stored field is shown by its Arabic name and stored back', () {
      const stored = 'أهلاً {customer_name}، {{مرحباً}} من {shop_name} {total}';
      final shown = messageTextForEditor(stored);
      expect(shown, 'أهلاً {اسم العميل}، {{مرحباً}} من {اسم المحل} {الإجمالي}');
      expect(messageTextFromEditor(shown), stored);
      // A key typed as it is stored still works.
      expect(messageTextFromEditor('مرحباً {total}'), 'مرحباً {total}');
    });

    testWidgets('his two fields come first; the text shows Arabic names', (
      t,
    ) async {
      size(t);
      final g = MessageFake()
        ..revision = 1
        ..template = 'أهلاً {customer_name}';
      final locker = MessageLocker();
      await t.pumpWidget(customerHost(messageSettings(g, locker)));
      await t.pumpAndSettle();
      final editor = find.byKey(const Key('message-editor'));
      expect(
        t.widget<TextField>(editor).controller!.text,
        'أهلاً {اسم العميل}',
      );
      // Without opening «حقول أخرى».
      expect(
        find.byKey(const Key('message-field-customer_name')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('message-field-shop_name')), findsOneWidget);
      t.widget<TextField>(editor).controller!.selection =
          const TextSelection.collapsed(offset: 18);
      await tapMessage(t, find.byKey(const Key('message-field-shop_name')));
      expect(
        t.widget<TextField>(editor).controller!.text,
        'أهلاً {اسم العميل}{اسم المحل}',
      );
      expect(
        find.textContaining('أهلاً عميل تجريبيمتجر تجريبي'),
        findsOneWidget,
      );
      await tapMessage(t, find.byKey(const Key('message-review')));
      await tapMessage(t, find.byKey(const Key('message-save')));
      expect(g.template, 'أهلاً {customer_name}{shop_name}');
      expect(t.takeException(), isNull);
    });
  });
}
