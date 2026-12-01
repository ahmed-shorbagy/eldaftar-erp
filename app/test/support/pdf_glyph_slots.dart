import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Pairs of characters in a saved [document] that reach the same font glyph.
///
/// The PDF library gives every character one slot in the embedded font and
/// fills the slot of the second character of such a pair with an unrelated
/// glyph, so any pair here is a letter that prints wrong. Call it after
/// `document.save()`.
List<String> pdfGlyphSlotCollisions(pw.Document document) {
  String hex(int rune) => 'U+${rune.toRadixString(16).toUpperCase()}';
  final collisions = <String>[];
  for (final font in document.document.fonts) {
    if (font is! PdfTtfFont) continue;
    final firstRune = <int, int>{};
    for (final rune in font.unicodeCMap.cmap) {
      final glyph = font.font.charToGlyphIndexMap[rune];
      if (glyph == null || glyph == 0) continue;
      final earlier = firstRune[glyph];
      if (earlier == null) {
        firstRune[glyph] = rune;
      } else if (earlier != rune) {
        collisions.add('${hex(earlier)} and ${hex(rune)} share glyph $glyph');
      }
    }
  }
  return collisions;
}
