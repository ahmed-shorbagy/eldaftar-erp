// No system word reaches a reader of the admin panel.
//
// The developer asked on 2026-12-07 for everyday Arabic in every process: no
// «الخادم», no request key, no session, no internal id. The plain phrases
// and the table of every text that changed are in
// docs/operations/arabic-copy-pass-2026-12-07.md. The app has the same guard,
// app/test/system_words_guard_test.dart.
//
// The scan reads every line of Arabic in `admin/src` that is not a comment,
// leaving out the tests, which may name an old text to check it is gone.

import { describe, expect, it } from 'vitest'

const sources = import.meta.glob(['./**/*.ts', './**/*.tsx', '!./**/*.test.ts', '!./**/*.test.tsx'], {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>

const letter = '[ء-ي]'

/** A whole Arabic word with the particles Arabic writes in front of it. */
function word(forms: string): RegExp {
  return new RegExp(`(?<!${letter})[وف]?(?:[بكل]?(?:ال)?|لل)(?:${forms})(?!${letter})`)
}

interface Banned {
  term: string
  pattern: RegExp
  instead: string
}

const banned: Banned[] = [
  { term: 'الخادم', pattern: /خادم/, instead: '«تم الحفظ» or «لم نتأكد من الحفظ»' },
  { term: 'المفتاح', pattern: /مفتاح(?! الدولة)/, instead: '«هذه المحاولة تختلف عن…»' },
  {
    term: 'الطلب',
    // The request in the technical sense. A shop owner's request to delete or
    // reset his account is a business word and stays.
    pattern: /نفس الطلب|الطلب نفسه|مفتاح الطلب|مهلة الطلب|لهذا الطلب|الطلب الأصلي|الطلب المحفوظ/,
    instead: '«أعد المحاولة»',
  },
  { term: 'المزامنة', pattern: /مزامنة/, instead: '«تحديث»' },
  { term: 'الجلسة', pattern: /جلسة/, instead: '«تسجيل الدخول»' },
  { term: 'الاستجابة', pattern: /استجابة/, instead: '«لم نتأكد من…»' },
  { term: 'مسودة', pattern: /مسود/, instead: '«غير منشور»' },
  { term: 'مهلة', pattern: /مهلة/, instead: '«استغرق وقتًا طويلًا»' },
  { term: 'معرّف', pattern: word('معرف|معرفه'), instead: '«كود المتجر»' },
  { term: 'محرف', pattern: /محرف|محارف/, instead: '«حرف» or «رموز غير مرئية»' },
  { term: 'النظام', pattern: word('نظام'), instead: '«الهاتف» or «الجهاز»' },
  { term: 'للقراءة فقط', pattern: /قراءة فقط/, instead: '«للعرض فقط»' },
  { term: 'فهرس', pattern: /فهرس/, instead: '«القائمة»' },
  { term: 'المحلي', pattern: word('محلي'), instead: '«على هذا الجهاز»' },
  { term: 'عميل التطبيق', pattern: /عميل الإدارة|إنشاء العميل|عميل Supabase/, instead: 'nothing' },
  {
    term: 'Supabase',
    pattern: new RegExp(`${letter}.*(?:Supabase|UUID)|(?:Supabase|UUID).*${letter}`),
    instead: 'nothing',
  },
]

interface Allowed {
  term: string
  file: string
  why: string
}

/** Words a file may keep, each limited to one file and one word. */
const allowed: Allowed[] = [
  ...['المفتاح', 'Supabase', 'المحلي', 'عميل التطبيق'].map((term) => ({
    term,
    file: './shell/copy.ts',
    why: 'The start-up card of a build made without its Supabase settings. Only the developer sees it.',
  })),
  {
    term: 'مسودة',
    file: './help/copy.ts',
    why: 'The state of an unpublished help article in the admin’s own editor; «مسودة» is the plain word for it.',
  },
]

const arabic = new RegExp(letter)
const comment = /^\s*(?:\/\/|\/\*|\*)/
const marks = /[ً-ْـ]/g

interface Line {
  file: string
  number: number
  text: string
}

const lines: Line[] = Object.entries(sources).flatMap(([file, source]) =>
  source.split('\n').flatMap((raw, index) =>
    arabic.test(raw) && !comment.test(raw)
      ? [{ file, number: index + 1, text: raw.replace(marks, '') }]
      : [],
  ),
)

function rule(term: string): Banned {
  const found = banned.find((entry) => entry.term === term)
  if (!found) throw new Error(`no rule for ${term}`)
  return found
}

function caught(term: string, text: string): boolean {
  return rule(term).pattern.test(text.replace(marks, ''))
}

describe('no system word in the admin panel', () => {
  it('reads the panel', () => {
    expect(lines.length).toBeGreaterThan(400)
  })

  for (const entry of banned) {
    it(`«${entry.term}»`, () => {
      const offenders = lines
        .filter(
          (line) =>
            entry.pattern.test(line.text) &&
            !allowed.some((allow) => allow.term === entry.term && allow.file === line.file),
        )
        .map((line) => `${line.file}:${line.number}: ${line.text.trim()}`)
      expect(offenders, `Say ${entry.instead} instead.`).toEqual([])
    })
  }

  it('every allowed word is still there', () => {
    const stale = allowed
      .filter((allow) => !lines.some((line) => line.file === allow.file && rule(allow.term).pattern.test(line.text)))
      .map((allow) => `${allow.file}: «${allow.term}»`)
    expect(stale).toEqual([])
  })

  it('catches the texts this pass replaced and leaves everyday words alone', () => {
    expect(caught('الخادم', 'تعذر الاتصال بالخادم.')).toBe(true)
    expect(caught('المفتاح', 'تعارض مفتاح الطلب مع إرسال سابق مختلف.')).toBe(true)
    expect(caught('الطلب', 'أعد المحاولة بنفس الطلب؛ لن تُرسل الرسالة مرتين.')).toBe(true)
    expect(caught('مهلة', 'انتهت مهلة الطلب.')).toBe(true)
    expect(caught('معرّف', 'بحث بمعرّف المتجر (UUID كامل)')).toBe(true)
    expect(caught('Supabase', 'بحث بمعرّف المتجر (UUID كامل)')).toBe(true)
    expect(caught('الجلسة', 'جارٍ التحقق من الجلسة…')).toBe(true)
    expect(caught('الطلب', 'طلبات مسح الحسابات وتصفيرها')).toBe(false)
    expect(caught('الطلب', 'رفض الطلب')).toBe(false)
    expect(caught('معرّف', 'لا نعرف إن تمّ الإرسال.')).toBe(false)
  })
})
