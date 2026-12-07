// Owner note B9 of 2026-12-07: «في العدد بيقبل بوينتات … لو داس بوينت أو كومة
// ما يتقبلش أو ما يتكتبش»; «لازم يبقى إنجليزي»; and a Libyan keypad types a
// comma where the point is expected: «لازم دوت». ADR 0058.
import 'dart:io';

import 'package:eldafttar/src/features/inventory/presentation/inventory_widgets.dart';
import 'package:eldafttar/src/theme/cash_input.dart';
import 'package:eldafttar/src/theme/count_input.dart';
import 'package:eldafttar/src/theme/gram_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _type(
  TextInputFormatter formatter,
  String before,
  String typed,
) {
  final old = TextEditingValue(
    text: before,
    selection: TextSelection.collapsed(offset: before.length),
  );
  final next = TextEditingValue(
    text: before + typed,
    selection: TextSelection.collapsed(offset: before.length + typed.length),
  );
  return formatter.formatEditUpdate(old, next);
}

String _typeAll(TextInputFormatter formatter, String keys) {
  var text = '';
  for (final key in keys.split('')) {
    text = _type(formatter, text, key).text;
  }
  return text;
}

void main() {
  group('a count accepts digits and nothing else', () {
    const count = CountInputFormatter();

    test('a point or a comma is not written', () {
      for (final mark in const ['.', ',', '،', '٫', '٬']) {
        expect(_type(count, '5', mark).text, '5', reason: mark);
      }
    });

    test('digits after a refused point still go in', () {
      expect(_typeAll(count, '5.2'), '52');
    });

    test('Arabic digits are written as English digits', () {
      expect(_typeAll(count, '١٢'), '12');
      expect(_typeAll(count, '۳۴'), '34');
    });

    test('a pasted fraction is refused', () {
      expect(_type(count, '', '1.5').text, '');
    });
  });

  group('a weight reads a comma as the point', () {
    const gram = GramInputFormatter();

    test('a Latin, Arabic or thousands comma becomes the point', () {
      for (final mark in const [',', '،', '٬']) {
        expect(_typeAll(gram, '1${mark}05'), '1.05', reason: mark);
      }
    });

    test('Arabic digits and the Arabic comma together', () {
      expect(_typeAll(gram, '١،٥'), '1.5');
    });

    test('still two decimals at most, and one point', () {
      expect(_typeAll(gram, '1,055'), '1.05');
      expect(_typeAll(gram, '1,0,5'), '1.05');
    });

    test('a typed comma parses as the point', () {
      expect(canonicalNumericEntry('1,05', decimalPlaces: 2), '1.05');
      expect(canonicalNumericEntry('١٫١٠', decimalPlaces: 2), '1.10');
    });
  });

  group('cash reads a typed comma as the point', () {
    const cash = CashInputFormatter();

    test('the field still groups thousands itself', () {
      expect(_typeAll(cash, '1234567'), '1,234,567');
    });

    test('a comma typed after the pounds starts the piastres', () {
      expect(_typeAll(cash, '1234,5'), '1,234.5');
      expect(_typeAll(cash, '12،50'), '12.50');
    });

    test('a second separator is refused', () {
      expect(_typeAll(cash, '12.5,'), '12.5');
    });

    test('Arabic digits are written as English digits', () {
      expect(_typeAll(cash, '١٢٣٤'), '1,234');
    });

    test('a pasted grouped amount keeps its grouping', () {
      final pasted = _type(cash, '', '1,234.50');
      expect(pasted.text, '1,234.50');
      expect(cashInputValue(pasted.text), '1234.50');
    });
  });

  testWidgets('an inventory count field takes the count rule', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Builder(
            builder: (context) => inventoryField(
              context: context,
              controller: controller,
              label: 'العدد',
              fieldKey: const Key('count'),
              keyboard: TextInputType.number,
            ),
          ),
        ),
      ),
    );
    final field = tester.widget<TextField>(find.byKey(const Key('count')));
    expect(field.inputFormatters, contains(isA<CountInputFormatter>()));
  });

  test('every number field in lib carries one of the three rules', () {
    final problems = <String>[];
    final fieldPattern = RegExp(r'\b(TextField|TextFormField)\s*\(');
    final numeric = RegExp(
      r'keyboardType:\s*(const\s+)?(TextInputType\.number|'
      r'TextInputType\.numberWithOptions|ledgerDecimalKeyboard|'
      r'ledgerIntegerKeyboard|ledgerSignedDecimalKeyboard)',
    );
    final integer = RegExp(
      r'keyboardType:\s*(TextInputType\.number\b(?!WithOptions)|'
      r'ledgerIntegerKeyboard)',
    );
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      final rel = file.path.replaceAll('\\', '/');
      if (text.contains('GramInputFormatter(decimalPlaces: 0)')) {
        problems.add('$rel: a count uses the weight rule');
      }
      for (final match in fieldPattern.allMatches(text)) {
        var depth = 1;
        var i = match.end;
        while (i < text.length && depth > 0) {
          if (text[i] == '(') depth++;
          if (text[i] == ')') depth--;
          i++;
        }
        final block = text.substring(match.start, i);
        if (!numeric.hasMatch(block)) continue;
        final line = text.substring(0, match.start).split('\n').length;
        final rules = [
          'CountInputFormatter',
          'GramInputFormatter',
          'CashInputFormatter',
        ].where(block.contains);
        if (rules.isEmpty &&
            !block.contains('inputFormatters: inputFormatters')) {
          problems.add('$rel:$line has no number rule');
        }
        if (integer.hasMatch(block) &&
            !block.contains('CountInputFormatter') &&
            !block.contains('inputFormatters: inputFormatters')) {
          problems.add('$rel:$line is a count without the count rule');
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
