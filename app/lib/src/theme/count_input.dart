import 'package:flutter/services.dart';

/// Turns Arabic-Indic and Persian digits into English digits and leaves every
/// other character as it is.
String englishDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    buffer.writeCharCode(switch (rune) {
      >= 0x0660 && <= 0x0669 => rune - 0x0660 + 0x30,
      >= 0x06f0 && <= 0x06f9 => rune - 0x06f0 + 0x30,
      _ => rune,
    });
  }
  return buffer.toString();
}

/// The one rule for a count of pieces: whole numbers only (owner note B9 of
/// 2026-12-07). Arabic digits are written as English digits; a point, a comma
/// or anything else is not written.
class CountInputFormatter extends TextInputFormatter {
  const CountInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final text = englishDigits(newValue.text);
    if (!RegExp(r'^[0-9]*$').hasMatch(text)) return oldValue;
    return newValue.copyWith(
      text: text,
      selection: TextSelection(
        baseOffset: newValue.selection.baseOffset.clamp(-1, text.length),
        extentOffset: newValue.selection.extentOffset.clamp(-1, text.length),
      ),
    );
  }
}

/// Writes Arabic-Indic and Persian digits as English digits and leaves every
/// other character as it is: the rule of a phone number field (owner note B9
/// of 2026-12-07, «لازم يبقى إنجليزي»; seen on the emulator during the
/// acceptance walkthrough).
class EnglishDigitsInputFormatter extends TextInputFormatter {
  const EnglishDigitsInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final text = englishDigits(newValue.text);
    if (text == newValue.text) return newValue;
    return newValue.copyWith(text: text);
  }
}
