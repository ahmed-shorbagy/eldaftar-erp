// No system word reaches a reader of the app.
//
// The developer asked on 2026-12-07 for everyday Arabic in every process:
// no «الخادم», no request or key, no session, no revision number. The plain
// phrases that replaced them, one per state, are listed at the top of
// docs/operations/arabic-copy-pass-2026-12-07.md, with the table of every
// text that changed. The admin panel has its own guard,
// admin/src/systemWords.test.ts, with the same list.
//
// The scan reads every line of Arabic in `app/lib` that is not a comment.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _record = '../docs/operations/arabic-copy-pass-2026-12-07.md';

/// An Arabic letter.
const _letter = r'[ء-ي]';

/// A whole Arabic word with the particles Arabic writes in front of it.
RegExp _word(String forms) =>
    RegExp('(?<!$_letter)[وف]?(?:[بكل]?(?:ال)?|لل)(?:$forms)(?!$_letter)');

class _Banned {
  const _Banned(this.term, this.pattern, this.instead);

  /// The word as the record writes it.
  final String term;
  final Pattern pattern;

  /// What the app says instead.
  final String instead;
}

class _Allowed {
  const _Allowed(this.term, this.file, this.why);

  final String term;

  /// Path from the repository root.
  final String file;
  final String why;
}

final banned = <_Banned>[
  _Banned('الخادم', 'خادم', '«تم الحفظ» or «بانتظار تأكيد الحفظ»'),
  _Banned(
    'المفتاح',
    // «مفتاح الدولة», the dial code beside a phone number, is not it.
    RegExp('مفتاح(?! الدولة)'),
    '«أعد المحاولة دون تغيير البيانات»',
  ),
  _Banned(
    'الطلب',
    // The request in the technical sense: the saved command and its retry.
    // A customer's open order and a request to the administration are
    // business words and stay.
    RegExp(
      'نفس الطلب|الطلب نفسه|الطلب الأصلي|الطلب المحفوظ|الطلب المعل[ّ]?ق|'
      'طلب محفوظ|بيانات الطلب|مفتاح الطلب|متابعة طلب|'
      'طلب (?:مرمة|ديون|عميل|نسخة|مظهر|نص|الحفظ|التسجيل|الإرسال|العد|'
      'التقفيل|التحويل|التسوية|المرتجع|السداد|الانتظار|موعد|دفتر|المتجر)',
    ),
    'the name of the thing: «العملية», «التغيير», «المرمة», «العد»',
  ),
  _Banned(
    'المراجعة المحفوظة',
    RegExp('المراجعة المحفوظة|المراجعة الحالية|رقم المراجعة|مراجعة قديمة'),
    'nothing; a saved state is said in words',
  ),
  _Banned('المزامنة', 'مزامنة', '«تحديث»'),
  _Banned('الجلسة', 'جلسة', '«تسجيل الدخول»'),
  _Banned('الاستجابة', 'استجابة', '«لم نتأكد من الحفظ»'),
  _Banned('مسودة', 'مسود', '«محفوظ على هذا الجهاز» or «تعديل غير محفوظ»'),
  _Banned('مهلة', 'مهلة', '«استغرق وقتًا طويلًا» or «انتهى وقت النموذج»'),
  _Banned('معرّف', _word('معرف|معرفه'), '«كود المتجر» or the name'),
  _Banned('محرف', RegExp('محرف|محارف'), '«حرف»'),
  _Banned('النظام', _word('نظام'), '«الهاتف» or «الجهاز»'),
  _Banned('أوامر', _word('أمر|أوامر'), '«عملية» or «شيء»'),
  _Banned('مؤشر', 'مؤشر', '«وهي كل القائمة»'),
  _Banned('صفوف', 'صفوف', '«سطور» or «أقدم منها»'),
  _Banned('للقراءة فقط', RegExp('قراءة فقط|للقراءة ولا'), '«للعرض فقط»'),
  _Banned('المحلي', _word('محلي'), '«على هذا الجهاز»'),
  _Banned('فهرس', 'فهرس', '«القائمة»'),
  _Banned('عميل التطبيق', RegExp('عميل الإدارة|إنشاء العميل'), 'nothing'),
  _Banned(
    'Supabase',
    // A product name in Arabic text.
    RegExp('$_letter.*(?:Supabase|UUID)|(?:Supabase|UUID).*$_letter'),
    'nothing',
  ),
];

/// Lines that may keep a word, each limited to one file and one word.
const allowed = <_Allowed>[
  _Allowed(
    'المفتاح',
    'app/lib/src/shell/shell_copy.dart',
    'The start-up card of a build made without its Supabase settings. Only '
        'the developer sees it, and he needs the words to fix the build.',
  ),
  _Allowed(
    'Supabase',
    'app/lib/src/shell/shell_copy.dart',
    'The same start-up card.',
  ),
  _Allowed('المحلي', 'app/lib/src/shell/shell_copy.dart', 'The same card.'),
  _Allowed('أوامر', 'app/lib/src/shell/shell_copy.dart', 'The same card.'),
  _Allowed(
    'عميل التطبيق',
    'app/lib/src/shell/shell_copy.dart',
    'The same card.',
  ),
];

class _Line {
  const _Line(this.file, this.number, this.raw, this.text);

  final String file;
  final int number;
  final String raw;

  /// [raw] without vowel marks and the tatweel.
  final String text;

  @override
  String toString() => '$file:$number: ${raw.trim()}';
}

final _marks = RegExp(r'[ً-ْـ]');
final _arabic = RegExp(_letter);
final _comment = RegExp(r'^\s*(?://|/\*|\*)');

List<_Line> _read(String root, String shownAs) {
  final directory = Directory(root);
  expect(directory.existsSync(), isTrue, reason: '$root is missing');
  final lines = <_Line>[];
  for (final file in directory.listSync(recursive: true)) {
    if (file is! File || !file.path.endsWith('.dart')) continue;
    final path = file.path.replaceAll('\\', '/');
    final shown = '$shownAs${path.substring(root.length)}';
    final raw = file.readAsLinesSync();
    for (var index = 0; index < raw.length; index++) {
      final line = raw[index];
      if (!_arabic.hasMatch(line) || _comment.hasMatch(line)) continue;
      lines.add(_Line(shown, index + 1, line, line.replaceAll(_marks, '')));
    }
  }
  return lines;
}

final List<_Line> _app = _read('lib', 'app/lib');

bool _isAllowed(_Banned term, _Line line) =>
    allowed.any((entry) => entry.term == term.term && entry.file == line.file);

_Banned _rule(String term) => banned.singleWhere((rule) => rule.term == term);

bool _caught(String term, String text) =>
    text.replaceAll(_marks, '').contains(_rule(term).pattern);

void main() {
  test('the scan reads the app', () {
    expect(_app.length, greaterThan(3000));
  });

  group('no system word in the app', () {
    for (final term in banned) {
      test('«${term.term}»', () {
        final offenders = [
          for (final line in _app)
            if (line.text.contains(term.pattern) && !_isAllowed(term, line))
              '$line',
        ];
        expect(
          offenders,
          isEmpty,
          reason:
              'Say ${term.instead} instead. The phrase set is at the top of '
              'docs/operations/arabic-copy-pass-2026-12-07.md.',
        );
      });
    }
  });

  test('every allowed word is still there', () {
    final stale = [
      for (final entry in allowed)
        if (!_app.any(
          (line) =>
              line.file == entry.file &&
              line.text.contains(_rule(entry.term).pattern),
        ))
          '${entry.file}: «${entry.term}»',
    ];
    expect(stale, isEmpty, reason: 'Remove an exception nothing uses.');
  });

  test('the record names every banned word', () {
    final record = File(_record).readAsStringSync();
    final missing = [
      for (final term in banned)
        if (!record.contains(term.term)) term.term,
    ];
    expect(missing, isEmpty);
  });

  group('what each rule catches', () {
    test('the texts this pass replaced', () {
      expect(_caught('الخادم', "'بانتظار تأكيد الخادم'"), isTrue);
      expect(_caught('الخادم', "'لم يصل رد الخادم'"), isTrue);
      expect(
        _caught('المفتاح', "'لم يؤكد المرتجع. أعد المحاولة بالمفتاح نفسه.'"),
        isTrue,
      );
      expect(_caught('الطلب', "'إعادة المحاولة بنفس الطلب'"), isTrue);
      expect(_caught('الطلب', "'متابعة طلب النوتة'"), isTrue);
      expect(_caught('الطلب', "'يوجد طلب مرمة محفوظ.'"), isTrue);
      expect(_caught('المراجعة المحفوظة', "'المراجعة المحفوظة: 2'"), isTrue);
      expect(_caught('الجلسة', "'انتهت الجلسة. سجّل الدخول مجددًا.'"), isTrue);
      expect(_caught('مسودة', "'مسودة محفوظة على هذا الجهاز'"), isTrue);
      expect(_caught('مهلة', "'انتهت مهلة النموذج'"), isTrue);
      expect(_caught('معرّف', "'التزامات مربوطة بمعرّف التاجر'"), isTrue);
      expect(_caught('محرف', "'٤٠٠ محرف و٨ فواصل أسطر'"), isTrue);
      expect(_caught('النظام', "'افتح إعدادات النظام'"), isTrue);
      expect(_caught('أوامر', "'هذا النموذج للقراءة ولا يرسل أوامر.'"), isTrue);
      expect(_caught('مؤشر', "'لا يوجد مؤشر لصف أقدم.'"), isTrue);
      expect(
        _caught('للقراءة فقط', "'الاشتراك منتهٍ. العرض للقراءة فقط.'"),
        isTrue,
      );
      expect(_caught('المزامنة', "'تعذرت مزامنة الدفتر.'"), isTrue);
    });

    test('everyday words that look alike are left alone', () {
      expect(_caught('المفتاح', "'رقم الهاتف مع مفتاح الدولة'"), isFalse);
      expect(_caught('الطلب', "'الطلب بانتظار موافقة الإدارة'"), isFalse);
      expect(_caught('الطلب', "'إرسال طلب المسح'"), isFalse);
      expect(_caught('الطلب', "'يوجد طلب مفتوح لهذا العميل.'"), isFalse);
      expect(_caught('الطلب', "'تعذر تحميل حالة الطلب.'"), isFalse);
      expect(_caught('معرّف', "'لا نعرف إن تمّت.'"), isFalse);
      expect(_caught('النظام', "'تم الحفظ.'"), isFalse);
    });
  });
}
