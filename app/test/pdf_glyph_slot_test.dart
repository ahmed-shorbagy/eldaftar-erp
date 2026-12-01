// Owner, 2026-11-30: the invoice printed «1.00 جراه» for a bar named
// «1.00 جرام». The name is stored correctly; the PDF drew the letter «ه» in
// place of the stand-alone «م» because the time «5:55 م» on the same page had
// already taken the «م» glyph through another character.
import 'package:eldafttar/src/features/daily_ledger/application/confirmed_operation_pdf.dart';
import 'package:eldafttar/src/features/invoice_appearance/application/branded_invoice_pdf.dart';
import 'package:eldafttar/src/features/invoice_appearance/domain/appearance_rules.dart';
import 'package:eldafttar/src/features/invoice_appearance/domain/branded_invoice_document.dart';
import 'package:eldafttar/src/theme/pdf_arabic.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'support/pdf_glyph_slots.dart';

const _operation = 'a1333333-3333-4333-8333-333333333333';
final _aloneMeem = String.fromCharCode(0xFEE1);
final _aloneSad = String.fromCharCode(0xFEB9);

Map<String, Object?> _item(String name, String milligrams, String price) => {
  'item_name': name,
  'category': 'bullion',
  'karat': 24,
  'milligrams': milligrams,
  'count': '1',
  'line_price_piastres': price,
};

/// The owner's invoice of 2026-11-30, with a made-up customer.
Map<String, Object?> _ownerSale({required String atUtc, required String at}) =>
    {
      'operation_id': _operation,
      'kind': 'sale',
      'shop_name': 'محل تجريبي',
      'shop_sequence': '5',
      'actor_display_name': 'المالك',
      'time_zone': 'Africa/Cairo',
      'occurred_at': atUtc,
      'occurred_at_shop': at,
      'payload': {
        'total_piastres': '2930000',
        'customer_name': 'عميل تجريبي',
        'customer_phone': '+201000000000',
        'description': 'رقم خاص للمعاينة',
        'note': '',
        'items': [
          _item('1.00 جرام', '1000', '700000'),
          _item('0.50 جرام', '500', '350000'),
          _item('0.25 جرام', '250', '180000'),
          _item('تعليقه ٢٫٥', '2850', '1700000'),
        ],
        'tenders': [
          {'method': 'cash', 'label_ar': 'نقدي', 'piastres': '2930000'},
        ],
      },
    };

BrandedInvoiceDocument _branded(Map<String, Object?> source) =>
    BrandedInvoiceDocument.fromConfirmed(
      source: source,
      edition: 1,
      contentSha256: 'ab' * 32,
      appearanceRevision: 1,
      template: InvoiceTemplate.header,
      accent: InvoiceAccent.brown,
      renderVersion: 2,
      copyCreatedAtUtc: '2026-11-30T15:55:10.000000Z',
      copyCreatedAtShop: '2026-11-30T17:55:10',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a letter standing alone is written as its stand-alone form', () {
    test('the clock letters', () {
      expect(pdfArabic('5:55 م'), '5:55 $_aloneMeem');
      expect(pdfArabic('9:05 ص'), '9:05 $_aloneSad');
      expect(pdfArabic('م'), _aloneMeem);
    });

    test('words keep their letters for the shaper', () {
      expect(pdfArabic('1.00 جرام'), '1.00 جرام');
      expect(pdfArabic('رقم خاص'), 'رقم خاص');
    });

    test('the stand-alone yeh rule is unchanged', () {
      expect(pdfArabic('نقدي'), 'نقدى');
      expect(pdfArabic('يوم'), 'يوم');
    });

    test('text without Arabic is returned as it is', () {
      expect(pdfArabic('2026/11/30 5:55'), '2026/11/30 5:55');
      expect(pdfArabic(''), '');
    });
  });

  test('the library fault is real and the helper removes it', () async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo.ttf'));
    Future<pw.Document> page(pw.Widget Function(String) text) async {
      final document = pw.Document();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a5,
          theme: pw.ThemeData.withFont(base: font, bold: font),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Column(
            children: [
              pw.Directionality(
                textDirection: pw.TextDirection.ltr,
                child: text('2026/11/30 5:55 م'),
              ),
              text('1.00 جرام'),
            ],
          ),
        ),
      );
      await document.save();
      return document;
    }

    // If the first check stops holding after a library upgrade, the fault is
    // fixed upstream and rule 2 of pdfArabic is no longer needed.
    expect(pdfGlyphSlotCollisions(await page(pw.Text.new)), isNotEmpty);
    expect(pdfGlyphSlotCollisions(await page(pdfText)), isEmpty);
  });

  for (final (label, atUtc, at) in const [
    ('afternoon', '2026-11-30T15:55:03.000000Z', '2026-11-30T17:55:03'),
    ('morning', '2026-11-30T07:05:03.000000Z', '2026-11-30T09:05:03'),
  ]) {
    test('the $label invoice draws every letter from its own glyph', () async {
      final source = _ownerSale(atUtc: atUtc, at: at);
      for (final output in BrandedInvoiceOutput.values) {
        final document = await composeBrandedInvoicePdf(
          _branded(source),
          output: output,
        );
        await document.save();
        expect(
          pdfGlyphSlotCollisions(document),
          isEmpty,
          reason: 'branded $output',
        );
      }
      final legacy = await composeConfirmedOperationPdf(source);
      await legacy.save();
      expect(pdfGlyphSlotCollisions(legacy), isEmpty, reason: 'legacy');
    });
  }
}
