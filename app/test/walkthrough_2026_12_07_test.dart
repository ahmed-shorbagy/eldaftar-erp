// Faults found on the emulator during the acceptance walkthrough of the
// owner's notes supplied on 2026-12-07 (validation note, «Acceptance
// walkthrough»). Each test failed before its fix.
import 'dart:io';

import 'package:eldafttar/src/features/customers/presentation/customer_phone_field.dart';
import 'package:eldafttar/src/features/daily_ledger/domain/financial_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'batch2_trade_support.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  // A new sale whose ledger was taken away under it showed the title of an
  // edit, «تعديل العملية», over «لم تعد بيانات العملية متاحة لهذا الحساب.».
  for (final entry in const {
    FinancialKind.sale: 'إضافة بيع',
    FinancialKind.purchase: 'إضافة شراء',
  }.entries) {
    testWidgets('a closed ${entry.key.name} keeps its own title', (
      tester,
    ) async {
      final gateway = Batch2TradeGateway();
      await pumpTradeScreen(
        tester,
        gateway: gateway,
        statusGateway: gateway,
        kind: entry.key,
        canRead: () => false,
      );
      expect(find.text('لم تعد بيانات العملية متاحة لهذا الحساب.'), findsOne);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.text('تعديل العملية'), findsNothing);
    });
  }

  // B9 on the emulator: Arabic digits pasted into a customer's phone stayed
  // Arabic («١٢»), while every other number field writes them in English
  // («لازم يبقى إنجليزي»).
  testWidgets('a phone field writes Arabic digits in English', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: CustomerPhoneField(
              controller: controller,
              fieldKey: const Key('phone'),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('phone')), '٠١٠٠ ۱۲۳');
    await tester.pump();
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('phone')),
        matching: find.byType(TextField),
      ),
    );
    expect(field.controller!.text, '0100 123');
  });

  test('every phone field in lib writes Arabic digits in English', () {
    final problems = <String>[];
    final fieldPattern = RegExp(r'\b(TextField|TextFormField)\s*\(');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      for (final match in fieldPattern.allMatches(text)) {
        var depth = 1;
        var i = match.end;
        while (i < text.length && depth > 0) {
          if (text[i] == '(') depth++;
          if (text[i] == ')') depth--;
          i++;
        }
        final block = text.substring(match.start, i);
        if (!block.contains('TextInputType.phone')) continue;
        if (!block.contains('EnglishDigitsInputFormatter')) {
          final line = text.substring(0, match.start).split('\n').length;
          problems.add('${file.path}:$line');
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
