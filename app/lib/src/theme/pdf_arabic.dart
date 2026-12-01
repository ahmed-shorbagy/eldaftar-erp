import 'package:pdf/widgets.dart' as pw;

/// Letters that connect to the following letter. A yeh after anything else
/// takes its isolated form.
const _dualJoining = 'بتثجحخسشصضطظعغفقكلمنهيئـیپچگک';

/// The stand-alone (isolated) presentation form of each Arabic letter, as the
/// PDF library's own shaper writes it for right-to-left text.
///
/// Yeh and alef maksura are left out: [pdfArabic] already rewrites a
/// stand-alone yeh, and the bundled font draws both from one glyph.
const _isolatedForms = <int, int>{
  0x0621: 0xFE80, // ء
  0x0622: 0xFE81, // آ
  0x0623: 0xFE83, // أ
  0x0624: 0xFE85, // ؤ
  0x0625: 0xFE87, // إ
  0x0626: 0xFE89, // ئ
  0x0627: 0xFE8D, // ا
  0x0628: 0xFE8F, // ب
  0x0629: 0xFE93, // ة
  0x062A: 0xFE95, // ت
  0x062B: 0xFE99, // ث
  0x062C: 0xFE9D, // ج
  0x062D: 0xFEA1, // ح
  0x062E: 0xFEA5, // خ
  0x062F: 0xFEA9, // د
  0x0630: 0xFEAB, // ذ
  0x0631: 0xFEAD, // ر
  0x0632: 0xFEAF, // ز
  0x0633: 0xFEB1, // س
  0x0634: 0xFEB5, // ش
  0x0635: 0xFEB9, // ص
  0x0636: 0xFEBD, // ض
  0x0637: 0xFEC1, // ط
  0x0638: 0xFEC5, // ظ
  0x0639: 0xFEC9, // ع
  0x063A: 0xFECD, // غ
  0x0641: 0xFED1, // ف
  0x0642: 0xFED5, // ق
  0x0643: 0xFED9, // ك
  0x0644: 0xFEDD, // ل
  0x0645: 0xFEE1, // م
  0x0646: 0xFEE5, // ن
  0x0647: 0xFEE9, // ه
  0x0648: 0xFEED, // و
};

/// Prepares Arabic text for the PDF library. Two faults are worked around.
///
/// 1. The bundled Cairo font has no usable isolated yeh glyph, so the PDF
///    library drops it ("نقدي" prints as "نقد"). Isolated yeh is written as
///    the dotless alef maksura, the common Egyptian spelling; joined forms
///    are kept.
/// 2. The library gives each character of a document one slot in the
///    embedded font, and when two different characters share a glyph the
///    second slot receives an unrelated glyph. Left-to-right text is not
///    shaped, so the «م» of «5:55 م» was written as the plain letter while
///    the «م» that ends «جرام» was written as its stand-alone form: the same
///    glyph through two characters, and «جرام» printed as «جراه» (owner,
///    2026-11-30). A letter standing alone is therefore always written as
///    its stand-alone form, whichever direction it is drawn in.
String pdfArabic(String text) {
  if (!text.runes.any(_isArabicRune)) return text;
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    final previous = i == 0 ? '' : text[i - 1];
    final next = i + 1 < text.length ? text[i + 1] : '';
    if (char == 'ي') {
      final joinsBefore =
          previous.isNotEmpty && _dualJoining.contains(previous);
      final joinsAfter = next.isNotEmpty && _isArabicLetter(next);
      if (!joinsBefore && !joinsAfter) {
        out.write('ى');
        continue;
      }
    }
    final isolated = _isolatedForms[char.codeUnitAt(0)];
    if (isolated != null && !_joinable(previous) && !_joinable(next)) {
      out.writeCharCode(isolated);
      continue;
    }
    out.write(char);
  }
  return out.toString();
}

bool _isArabicRune(int rune) => rune >= 0x0621 && rune <= 0x064A;

bool _isArabicLetter(String char) {
  final unit = char.codeUnitAt(0);
  return unit >= 0x0621 && unit <= 0x064A || unit >= 0x0671 && unit <= 0x06D3;
}

/// A neighbour that makes the letter part of a word: another letter, a
/// tatweel, or a vowel mark.
bool _joinable(String char) {
  if (char.isEmpty) return false;
  final unit = char.codeUnitAt(0);
  return _isArabicLetter(char) ||
      unit == 0x0640 ||
      unit >= 0x064B && unit <= 0x065F ||
      unit == 0x0670;
}

pw.Text pdfText(
  String text, {
  pw.TextStyle? style,
  pw.TextAlign? textAlign,
  pw.TextDirection? textDirection,
}) => pw.Text(
  pdfArabic(text),
  style: style,
  textAlign: textAlign,
  textDirection: textDirection,
);
