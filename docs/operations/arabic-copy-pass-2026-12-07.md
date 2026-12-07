# Arabic copy pass, 2026-12-07: no system words

On 2026-12-07 the developer said that texts shown during or after a process, such as «أكد الخادم العملية», are bad Arabic UX, and asked for friendly, everyday Arabic in every process, across the whole app and the admin panel. He confirmed that this covers every system word, not only «الخادم»: also «المفتاح نفسه» and «الطلب» in «لم يؤكد الخادم المرتجع. أعد المحاولة بالمفتاح نفسه.».

This record holds the phrase set the app now speaks with, what each system word became, what was kept and why, the table of every text that changed, and the checks. It builds on the uncommitted work for the owner's notes of 2026-12-07 ([plan](owner-feedback-2026-12-07-plan.md), [validation](owner-feedback-2026-12-07-validation.md)). Nothing was committed or sent to the owner.

## 1. The phrase set

One line per state. Every screen uses these the same way; the subject is the thing the user did («الحفظ», «التحويل», «المرمة», «العد»), never a server, a request or a key. The meaning of each state did not change: nothing reads as saved before it is confirmed, a pending or unconfirmed operation still reads so, and a failure still says what to do.

| State | Phrase | Example in the app |
| --- | --- | --- |
| saved | «تم الحفظ.» / «تم حفظ <الشيء>.» | «تم حفظ التحويل. النقدية لا تتغير.» |
| in progress | «جارٍ <الفعل>…» | «جارٍ إعداد كشف الحساب…», «جارٍ حفظ النص...» |
| waiting (sent, not confirmed yet) | title «<الشيء> بانتظار تأكيد الحفظ»; body «لم يتأكد حفظه بعد، وهو محفوظ على هذا الجهاز» and the screen's own retry | «عملية في النوتة بانتظار تأكيد الحفظ» with «متابعة النوتة» |
| not confirmed (outcome unknown) | «لم نتأكد من الحفظ. أعد المحاولة دون تغيير البيانات؛ لن تُسجَّل مرتين.» | «لم يتأكد حفظ التسوية. أعد المحاولة دون تغيير البيانات.» |
| failed (not saved) | «تعذر <الفعل>. <ما حدث>. تحقق من الاتصال ثم أعد المحاولة.» | «تعذر حفظ التحويل. راجع أي عملية معلقة.» |
| refused | «لم تُقبل <العملية>. <ما يفعله>.»; for a retry whose data changed: «البيانات تختلف عن المحاولة السابقة.» | «لم تُقبل التسوية. راجع العد والسبب.» |
| another one pending | «توجد عملية أخرى بانتظار التأكيد. أكملها من <المكان> أولاً.» | «توجد عملية أخرى لم يتأكد حفظها. عد إلى الدفتر لإكمالها.» |
| signed out | «انتهى تسجيل الدخول. سجّل الدخول مجددًا.» | |
| view only (subscription ended) | «للعرض فقط» | «الاشتراك منتهٍ. التطبيق للعرض فقط.» |
| no connection | «تعذر الاتصال» | |
| buttons | «إعادة المحاولة», «التحقق من الحالة», «إعادة التحقق», «متابعة <الشيء>», «إكمال الحفظ» | |

## 2. What each system word became

| System word | Now | Banned by the guard as |
| --- | --- | --- |
| «الخادم» («أكد الخادم», «بانتظار تأكيد الخادم», «رد الخادم», «من الخادم») | The thing itself: «تم الحفظ», «بانتظار تأكيد الحفظ», «لم نتأكد من الحفظ», or nothing («جارٍ تحميل الأسبوع…») | «خادم» |
| «المفتاح» («بالمفتاح نفسه», «تعارض مفتاح الطلب», «المفتاح والموعد الأصليين») | «دون تغيير البيانات», «هذه المحاولة تختلف عن…», «كما كتبته» | «مفتاح», except «مفتاح الدولة» (the dial code) |
| «الطلب» in the technical sense («نفس الطلب», «الطلب الأصلي», «الطلب المحفوظ», «طلب مرمة محفوظ», «متابعة طلب النوتة») | «العملية», «التغيير», or the thing's name: «مرمة», «العد», «التقفيل», «النوتة» | those phrases; the business «طلب» stays (section 3) |
| «المراجعة المحفوظة» and the revision number, «المراجعة الحالية», «مراجعة قديمة» | «يوجد مظهر محفوظ», «المحفوظ الآن: نص مخصص», «النص الحالي», «تغيّر المظهر المحفوظ» | those phrases |
| «المزامنة» | «تحديث» | «مزامنة» |
| «الجلسة» | «تسجيل الدخول»; «يسري اختيارك حتى تغلق التطبيق.» | «جلسة» |
| «الاستجابة» / «الرد» of the server | «لم نتأكد من الحفظ» | «استجابة» (and «رد الخادم» through «خادم») |
| «المسودة» for a queued command or unsaved edits | «محفوظة على هذا الجهاز ولم تُرسل», «تعديلاتك», «تعديل غير محفوظ», «الأعداد المحفوظة على هذا الجهاز» | «مسود» |
| «مهلة» | «استغرق … وقتًا طويلًا ولم نتأكد منه», «انتهى وقت النموذج» | «مهلة» |
| «معرّف» (internal ids) | «كود المتجر» in the admin panel; «التزامات هذا التاجر» in the app | «معرف» as a word |
| «محرف», «محارف التحكم» | «حرف», «الرموز غير المرئية» | «محرف», «محارف» |
| «النظام» (the phone's OS) | «الهاتف», «إعدادات الهاتف» | «نظام» |
| «أمر», «أوامر» (commands) | «عملية», «شيء» | «أمر», «أوامر» |
| «مؤشر لصف أقدم», «صفوف» (paging cursors) | «وهي كل القائمة», «توجد أقدم منها لم تُعرض», «سطور» | «مؤشر», «صفوف» |
| «للقراءة فقط» | «للعرض فقط» | «قراءة فقط» |
| «المحلي» («الاسترداد المحلي») | «هذا الجهاز» | «محلي» |
| «فهرس الصفحات» | «القائمة» | «فهرس» |
| «عميل الإدارة», «إنشاء العميل» (the software client) | «لوحة الإدارة» | those phrases (as «عميل التطبيق») |
| «UUID», «Supabase» in Arabic text | nothing | Supabase and UUID on an Arabic line |
| «مطابقة طلبات الجهاز», «جدولة» (reminders) | «ضبط التذكيرات على هذا الهاتف» | through «طلب»/«نظام» |
| «القراءة» meaning a reload | «التحميل», «آخر تحديث» | not banned: «قراءة» is also ordinary reading |

## 3. Kept, and why

- The owner's words and the words chosen for him in [the glossary](../owner-glossary.md) and ADRs 0040–0060 are unchanged, except the few lines this pass had to change because they held a system word; section 1.3 of the glossary lists them.
- «طلب» as a business request stays: deleting or resetting an account («إرسال طلب المسح», «الطلب بانتظار موافقة الإدارة», ADR 0059, chosen for him), a customer's open order («طلب مفتوح», «إنهاء الطلب»), and the admin panel's «طلبات مسح الحسابات وتصفيرها».
- «مفتاح الدولة» (the dial code), «الإصدار» for the app version and for issuing an invoice or a subscription code, «تحميل» and «تحديث», «مراجعة» in the sense of reviewing before confirming, «رد الدعم» and «تم الرد» for support's human reply, «مطابقة» for search results that match.
- Two short allow-lists, both for text no shop user reads:
  - `app/lib/src/shell/shell_copy.dart` and `admin/src/shell/copy.ts`: the start-up card of a build made without its Supabase settings («إعداد Supabase غير مكتمل», «المفتاح العام», «ملف البيئة المحلي»). Only the developer sees it, and he needs those words to fix the build.
  - `admin/src/help/copy.ts`: «مسودة», the state of an unpublished help article in the admin's own editor, where it is the plain word.
- Arabic-Indic digits in «٤٠٠ حرف و٨ فواصل أسطر» and the reminder limits were kept; the walkthrough's note on them is recorded in section 7, not fixed.

## 4. Server text

Nothing changed. The functions under `supabase/functions` return no Arabic to users (their Arabic is in comments). The migrations hold 204 Arabic literals; all are labels (item names, karats, governorates, operation names such as «تحويل كسر إلى مخزون», audit pieces such as « · عدّها موظف» and « جم»). None holds a system word, so no migration and no new RPC version were needed, and nothing was deployed.

## 5. Counts

| Area | Texts changed | Files |
| --- | --- | --- |
| App (`app/lib`) | 333 occurrences | 58 |
| Admin panel (`admin/src`) | 44 occurrences | 7 |
| Server | 0 | 0 |

By feature in the app: daily ledger 71, debts and «النوتة» 57, invoice message 36, invoice appearance 30, closing delegation 28, daily notes 22, inventory and «الحسابات» 22, repairs 17, customers 13, shop accounts 11, theme feedback 7, sign-up 5, and 11 across analytics, payment methods, shop profile, reports, staff, audit trail and support. Tests that asserted the old texts were updated with them (28 replacements in `app/test`, 9 fragments by hand); no test asserting a state's meaning was weakened.

## 6. Checks

- Guards: `app/test/system_words_guard_test.dart` reads every non-comment Arabic line in `app/lib` (more than 3,000) and fails, naming file and line, on any word of section 2; `admin/src/systemWords.test.ts` does the same for `admin/src` outside its tests. Each also checks that every allow-list entry is still needed and holds examples of what its rules catch and leave alone. The app guard checks that this record names every banned word.
- Fit: `app/test/arabic_copy_pass_capture_test.dart` renders the ledger with a «النوتة» entry waiting for confirmation, the close page with counts kept on the phone, and «رسالة الفاتورة» with «المحفوظ الآن», at 320 and 390 px, a 130 % font, light and dark, with the Cairo font. No overflow; captures in `app/build/arabic-copy-pass-2026-12-07/` (not committed). «استُعيدت الأعداد المحفوظة على هذا الجهاز» wraps to three lines beside «مسح الأعداد» at 320 px and 130 %, and fits. The existing capture test `app/test/owner_feedback_2026_12_07_capture_test.dart` covers «المعروض آخر ما تم حفظه» and the message page and passes. Every other changed text sits in a wrapping `Text`, and most buttons got shorter («إعادة المحاولة» for «إعادة المحاولة بالطلب نفسه»).
- Gates: see section 8.

## 7. Seen in passing, recorded and not fixed

From the emulator walkthrough ([validation](owner-feedback-2026-12-07-validation.md), «Seen in passing, not asked for»). None is a system word except the last, which this pass fixed.

| Seen | State |
| --- | --- |
| A scrap line reads «كسر عيار 21 · عيار 21»: the karat twice | Recorded. Not a system word. |
| «سجل العمليات» mixes «جم» and «جرام» in one line | Recorded. Both are units; «جم» was chosen for the audit line (ADR 0058 decision 19). |
| «سجل العمليات» shows the operation's internal id after «رقم العملية» | Recorded. It is a value, not a word; whether a shop owner needs it is a question for the page. |
| «رسالة الفاتورة» writes its limit in Arabic-Indic digits («٤٠٠ حرف و٨ فواصل أسطر») | Recorded; «محرف» in the same line became «حرف». The rest of the app writes Western digits. |
| «مظهر الفاتورة» prints its state line twice («لم يُحفظ مظهر بعد», «المراجعة المحفوظة: 2»), and «رسالة الفاتورة» shows «المراجعة المحفوظة: 0» | Fixed for the revision number, a system word: the saved state is now said once, «يوجد مظهر محفوظ», and the message page says «المحفوظ الآن: نص مخصص». Before anything is saved, «لم يُحفظ مظهر بعد» still shows on both lines; recorded. |

## 8. Gates

Run on 2026-12-07 on the uncommitted tree.

| Gate | Result |
| --- | --- |
| `dart format` on the touched Dart files | 18 files reflowed; only the lines whose text changed moved |
| `dart analyze lib test` from `app/` | No issues |
| `flutter test` (all of `app/test`) | 2,619 passed, none failed |
| Admin `npm run lint` | Exit 0 |
| Admin `npx tsc -b` | Exit 0 |
| Admin `npx vitest run` | 34 files, 294 tests passed |
| `git diff --check`, and a trailing-space check on the four new files | Clean |

Not run: release builds, `npm run build`, and anything on the hosted project. This pass changed no server text, so nothing was deployed.

A slip, recorded: `app/test/invoice_branding_pdf_capture_test.dart` reads `INVOICE_PDF_CAPTURE_DIR` with `String.fromEnvironment`. That value is fixed when the test is compiled, so it has to be passed as `--dart-define`; an environment variable does nothing. This pass exported it as an environment variable, so its two full `flutter test` runs wrote the PNGs under `docs/reviews/invoice-branding-2026-10-21/pdf/` again, the last time at 15:47. Those files were already changed before this pass: `karats-page-2.png` is dated 11:00 that day, and git listed the same PNGs as modified. They were not restored from git, because that would undo the earlier change too. Whoever commits should decide whether they belong in the commit. A later full run should pass `--dart-define=INVOICE_PDF_CAPTURE_DIR=<a folder outside the repository>`.

## 9. The table

Every text that changed. Where a piece of a longer line changed, only that piece is shown. Paths are under `app/lib/src/` unless marked «admin:». A number after a path is how many times the text was there.

| File | Text before | Text now | State |
| --- | --- | --- | --- |
| features/analytics/presentation/analytics_screen.dart | «انتهت صلاحية الجلسة. أعد الدخول للمتجر.» | «انتهى تسجيل الدخول. سجّل الدخول مجددًا.» | signed out |
| features/analytics/presentation/analytics_screen.dart | «انتهت صلاحية الجلسة. لم» | «انتهى تسجيل الدخول. لم» | signed out |
| features/shop_accounts/presentation/shop_accounts_gate.dart | «انتهت الجلسة أو لم يعد لديك وصول.» | «انتهى تسجيل الدخول أو لم يعد لديك وصول.» | signed out |
| theme/failure_feedback.dart | «انتهت الجلسة أو تغيّرت الصلاحية» | «انتهى تسجيل الدخول أو تغيّرت الصلاحية» | signed out |
| admin: shopAccounts/copy.ts<br>features/debts/presentation/debt_copy.dart<br>features/payment_methods/presentation/payment_methods_screen.dart (2)<br>features/repairs/presentation/repair_copy.dart<br>features/shop_accounts/presentation/shop_image_copy.dart<br>features/shop_accounts/presentation/subscription_activation.dart<br>features/shop_profile/presentation/shop_profile_screen.dart (2)<br>features/shop_staff/presentation/shop_staff_screen.dart | «انتهت الجلسة. سجّل الدخول» | «انتهى تسجيل الدخول. سجّل الدخول» | signed out |
| features/daily_ledger/presentation/opening_copy.dart<br>features/daily_notes/application/daily_note_submission.dart | «انتهت الجلسة» | «انتهى تسجيل الدخول» | signed out |
| features/debts/presentation/debt_due_screen.dart | «تغيرت الجلسة. أعد تحميل البيانات.» | «تغيّر تسجيل الدخول. أعد تحميل البيانات.» | signed out |
| features/debts/presentation/debt_statement_screen.dart | «تغيّرت البيانات أو الجلسة.» | «تغيّرت البيانات أو تسجيل الدخول.» | signed out |
| features/debts/presentation/debt_statement_screen.dart | «تغيّر الكشف أو فقدت الجلسة صلاحيتها.» | «تغيّر الكشف أو انتهى تسجيل الدخول.» | signed out |
| features/invoice_message/presentation/message_handoff_dialog.dart (2) | «تغيّرت جلسة الحساب أو صلاحية الوصول.» | «تغيّر تسجيل الدخول أو الصلاحية.» | signed out |
| features/inventory/presentation/inventory_copy.dart | «تغيّرت الجلسة أو المتجر. أُهملت القراءة المتأخرة.» | «تغيّر الحساب أو المتجر. لم تُعرض البيانات القديمة.» | refused |
| features/auth/presentation/auth_copy.dart | «تعذر ربط الجلسة بالحساب بعد التسجيل. لم يُفتح المتجر.» | «تعذر الدخول إلى الحساب بعد التسجيل. لم يُفتح المتجر.» | failed |
| features/auth/presentation/recovery_copy.dart | «لا توجد جلسة استعادة صالحة. اطلب رابطًا جديدًا.» | «لم يُفتح رابط الاستعادة. اطلب رابطًا جديدًا.» | failed |
| theme/feedback_copy.dart | «يسري اختيارك في هذه الجلسة فقط.» | «يسري اختيارك حتى تغلق التطبيق.» | label |
| theme/failure_feedback.dart | «لا يوجد اتصال بالخادم» | «تعذر الاتصال» | failed |
| theme/failure_feedback.dart | «رفض الخادم الطلب» | «لم تُقبل العملية» | refused |
| theme/feedback_copy.dart | «لم يصل رد الخادم» | «لم نتأكد من الحفظ» | not confirmed |
| theme/feedback_copy.dart | «لا تكرر العملية. أعد المحاولة بنفس الطلب للتحقق من حفظه.» | «لا تكرر العملية. أعد المحاولة للتحقق من حفظها؛ لن تُسجَّل مرتين.» | refused |
| theme/failure_feedback.dart | «الاشتراك للقراءة فقط» | «الاشتراك للعرض فقط» | view only |
| features/shop_accounts/presentation/subscription_activation.dart | «العرض الحالي للقراءة فقط.» | «العرض الحالي للعرض فقط.» | view only |
| features/shop_accounts/presentation/subscription_notice_banner.dart | «العرض يبقى للقراءة فقط حتى التجديد.» | «يبقى التطبيق للعرض فقط حتى التجديد.» | view only |
| features/inventory/presentation/inventory_copy.dart | «العرض للقراءة فقط ولم تُرسل العملية.» | «التطبيق للعرض فقط ولم تُرسل العملية.» | view only |
| features/daily_ledger/presentation/daily_ledger_screen.dart (2)<br>features/daily_ledger/presentation/ledger_correction_screen.dart<br>features/daily_ledger/presentation/partial_return_screen.dart<br>features/repairs/presentation/repair_copy.dart | «الاشتراك منتهٍ. العرض للقراءة فقط.» | «الاشتراك منتهٍ. التطبيق للعرض فقط.» | view only |
| features/daily_ledger/presentation/daily_ledger_screen.dart<br>features/shop_accounts/presentation/shop_accounts_gate.dart | «الوصول الحالي للقراءة فقط،» | «التطبيق الآن للعرض فقط،» | view only |
| features/daily_ledger/presentation/daily_ledger_screen.dart<br>features/shop_accounts/presentation/shop_accounts_gate.dart | «منتهي - للقراءة فقط» | «منتهي - للعرض فقط» | view only |
| features/customers/presentation/customer_screen.dart | «الملفات متاحة للقراءة فقط.» | «الملفات للعرض فقط.» | view only |
| features/customers/presentation/customer_screen.dart | «ملفات العملاء للقراءة فقط.» | «ملفات العملاء للعرض فقط.» | view only |
| features/debts/presentation/debt_due_screen.dart | «الحساب للقراءة فقط. يمكن قراءة المواعيد ومراجعة الطلب المؤكد.» | «الحساب للعرض فقط. يمكن عرض المواعيد ومراجعة ما تم حفظه.» | view only |
| features/debts/presentation/debt_native_screen.dart<br>features/debts/presentation/debt_screen.dart | «الحساب للقراءة فقط.» | «الحساب للعرض فقط.» | view only |
| features/debts/presentation/debt_copy.dart | «الحساب منتهٍ. يمكن قراءة النوتة فقط.» | «الحساب منتهٍ. يمكن عرض النوتة فقط.» | label |
| features/audit_trail/presentation/audit_trail_screen.dart | «صفحة السجل للقراءة فقط.» | «صفحة السجل للعرض فقط.» | view only |
| features/inventory/presentation/command_host.dart | «الاشتراك منتهٍ. هذا النموذج للقراءة ولا يرسل أوامر.» | «الاشتراك منتهٍ. هذا النموذج للعرض فقط ولا يحفظ شيئًا.» | view only |
| features/inventory/presentation/inventory_screen.dart | «الاشتراك منتهٍ. المخزون للقراءة ولم يُرسل أمر.» | «الاشتراك منتهٍ. المخزون للعرض فقط ولم يُرسل شيء.» | view only |
| features/inventory/presentation/trader_screen.dart | «الاشتراك منتهٍ. بيانات التجار للقراءة.» | «الاشتراك منتهٍ. بيانات التجار للعرض فقط.» | view only |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart (2) | «يمكن قراءة المظهر دون حفظ جديد.» | «يمكن عرض المظهر دون حفظ جديد.» | label |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «_AppearancePhase.expired => 'قراءة فقط» | «_AppearancePhase.expired => 'للعرض فقط» | view only |
| features/inventory/presentation/inventory_screen.dart<br>features/inventory/presentation/trader_screen.dart | «تعذر قراءة يوم العمل. لم يُرسل أمر.» | «تعذر قراءة يوم العمل. لم يُرسل شيء.» | failed |
| features/inventory/presentation/inventory_screen.dart | «قبل أي أمر مخزون.» | «قبل أي عملية مخزون.» | label |
| features/auth/presentation/auth_copy.dart | «جارٍ إرسال طلب التسجيل…» | «جارٍ إنشاء الحساب…» | in progress |
| features/auth/presentation/auth_copy.dart<br>features/shop_accounts/presentation/subscription_activation.dart | «لا تعتبر الطلب مكتملًا.» | «لا تعتبره مكتملًا.» | refused |
| features/auth/presentation/auth_copy.dart | «هذا الطلب استُخدم ببيانات مختلفة. أعد المحاولة بنفس البيانات أو سجّل الدخول.» | «تغيّرت البيانات عن المحاولة السابقة. أعد المحاولة بنفس البيانات أو سجّل الدخول.» | refused |
| features/closing_delegation/presentation/closing_staff_screen.dart | «title: 'مراجعة الطلب',» | «title: 'مراجعة التغيير',» | label |
| features/closing_delegation/presentation/closing_staff_screen.dart | «أعد إدخال كلمة المرور الأصلية المقبولة لإكمال الطلب نفسه.» | «أعد إدخال كلمة المرور نفسها التي كتبتها أول مرة لإكمال إنشاء الحساب.» | label |
| features/closing_delegation/presentation/closing_staff_screen.dart | «تم تأكيد الطلب على الخادم.» | «تم حفظ التغيير.» | saved |
| features/closing_delegation/presentation/closing_staff_screen.dart | «الطلب بانتظار التأكيد. تحقق من حالته.» | «التغيير بانتظار تأكيد الحفظ. تحقق من الحالة.» | waiting |
| features/closing_delegation/presentation/closing_staff_screen.dart | «تعذر حفظ الطلب أو تأكيده. تحقق من الحالة قبل إنشاء طلب آخر.» | «تعذر حفظ التغيير أو تأكيده. تحقق من الحالة قبل أي تغيير آخر.» | failed |
| features/closing_delegation/presentation/closing_staff_screen.dart | «تأكد تنفيذ الطلب على الخادم.» | «تم حفظ التغيير.» | saved |
| features/closing_delegation/presentation/closing_staff_screen.dart | «احتفظنا بالطلب الأصلي. أعد التحقق أو المحاولة إذا لم يُسجّل.» | «لم يتأكد الحفظ بعد، والتغيير محفوظ على هذا الجهاز. أعد التحقق أو المحاولة.» | not confirmed |
| features/closing_delegation/presentation/closing_staff_screen.dart | «تعذر التحقق. الطلب الأصلي محفوظ.» | «تعذر التحقق. التغيير محفوظ على هذا الجهاز.» | waiting |
| features/closing_delegation/presentation/closing_staff_screen.dart | «بيانات الطلب لا تطابق المحاولة الأصلية. تحقق من كلمة المرور الأصلية.» | «البيانات تختلف عن المحاولة الأولى. اكتب كلمة المرور نفسها التي كتبتها أول مرة.» | refused |
| features/closing_delegation/presentation/closing_staff_screen.dart | «لم يُقبل الطلب. راجع البيانات والصلاحية وحاول مجدداً.» | «لم يُقبل التغيير. راجع البيانات والصلاحية وحاول مجدداً.» | refused |
| features/closing_delegation/presentation/closing_staff_screen.dart | «تعذر استعادة الطلب المعلّق. يلزم التحقق قبل طلب جديد.» | «تعذر قراءة التغيير المحفوظ على هذا الجهاز. تحقق منه قبل أي تغيير جديد.» | waiting |
| features/closing_delegation/presentation/closing_staff_screen.dart | «طلب بانتظار التأكيد. بياناته ثابتة حتى تتضح النتيجة.» | «تغيير بانتظار تأكيد الحفظ. لا يمكن تعديله حتى يتأكد.» | waiting |
| features/closing_delegation/presentation/closing_staff_screen.dart | «التحقق من حالة الطلب» | «التحقق من الحالة» | button |
| features/closing_delegation/presentation/closing_staff_screen.dart | «كلمة المرور الأصلية لإكمال الطلب» | «كلمة المرور نفسها لإكمال إنشاء الحساب» | label |
| features/closing_delegation/presentation/closing_staff_screen.dart | «إعادة الطلب نفسه» | «إعادة المحاولة» | button |
| features/closing_delegation/presentation/staff_count_portal.dart | «طلب الإرسال بانتظار التأكيد. تحقق من حالته قبل أي محاولة جديدة.» | «إرسال العد بانتظار التأكيد. تحقق من الحالة قبل أي محاولة جديدة.» | waiting |
| features/closing_delegation/presentation/staff_count_portal.dart | «تعذر حفظ طلب العد أو تأكيده. تحقق من الحالة؛ لم نعرضه كمحفوظ.» | «تعذر إرسال العد أو تأكيده. تحقق من الحالة؛ لا تعتبره محفوظًا.» | refused |
| features/closing_delegation/presentation/staff_count_portal.dart | «تعذر التحقق. احتفظنا بالطلب الأصلي.» | «تعذر التحقق. العد محفوظ على هذا الجهاز.» | waiting |
| features/closing_delegation/presentation/staff_count_portal.dart | «تعذر استعادة الطلب المعلّق. يلزم التحقق قبل إرسال عد جديد.» | «تعذر قراءة العد المحفوظ على هذا الجهاز. تحقق منه قبل إرسال عد جديد.» | waiting |
| features/closing_delegation/presentation/closing_staff_screen.dart<br>features/closing_delegation/presentation/staff_count_portal.dart | «إعادة التحقق من الطلب» | «إعادة التحقق» | button |
| features/closing_delegation/presentation/staff_count_portal.dart | «عد بانتظار التأكيد. بيانات هذا الطلب ثابتة حتى نعرف نتيجته.» | «العد بانتظار التأكيد. لا يمكن تغييره حتى يتأكد حفظه.» | waiting |
| features/closing_delegation/presentation/staff_count_portal.dart | «إعادة إرسال الطلب نفسه» | «إعادة إرسال العد» | button |
| features/closing_delegation/presentation/staff_count_review_screen.dart | «طلب التقفيل بانتظار التأكيد. تحقق قبل أي محاولة جديدة.» | «التقفيل بانتظار التأكيد. تحقق قبل أي محاولة جديدة.» | waiting |
| features/closing_delegation/presentation/staff_count_review_screen.dart | «تعذر حفظ الطلب أو تأكيده. تحقق من الحالة؛ لم نعرض اليومية كمغلقة.» | «تعذر حفظ التقفيل أو تأكيده. تحقق من الحالة؛ لا تعتبر اليومية مقفلة.» | failed |
| features/closing_delegation/presentation/staff_count_review_screen.dart | «لم يُسجل الطلب. يمكنك إعادة الطلب نفسه.» | «لم يُسجَّل التقفيل. يمكنك إعادة المحاولة.» | label |
| features/closing_delegation/presentation/staff_count_review_screen.dart | «يوجد طلب مالي آخر بانتظار التأكيد. أكمله من الدفتر أولاً.» | «توجد عملية مالية أخرى بانتظار التأكيد. أكملها من الدفتر أولاً.» | waiting |
| features/closing_delegation/presentation/staff_count_review_screen.dart | «إعادة طلب التقفيل نفسه» | «إعادة محاولة التقفيل» | button |
| features/debts/presentation/debt_screen.dart | «يوجد طلب آخر بانتظار التأكيد. عد إلى الدفتر لمتابعته.» | «توجد عملية أخرى بانتظار التأكيد. عد إلى الدفتر لإكمالها.» | waiting |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «يوجد طلب آخر بانتظار التأكيد. أكمله قبل حفظ المظهر.» | «توجد عملية أخرى بانتظار التأكيد. أكملها قبل حفظ المظهر.» | waiting |
| features/invoice_appearance/presentation/invoice_copy_panel.dart (2) | «يوجد طلب آخر بانتظار التأكيد. أكمله قبل إصدار نسخة جديدة.» | «توجد عملية أخرى بانتظار التأكيد. أكملها قبل إصدار نسخة جديدة.» | waiting |
| features/customers/presentation/customer_screen.dart<br>features/debts/presentation/debt_copy.dart | «يوجد طلب آخر بانتظار التأكيد.» | «توجد عملية أخرى بانتظار التأكيد.» | waiting |
| features/customers/presentation/customer_screen.dart | «تعذر تحديث الطلب المحفوظ على الجهاز؛ أعد التحقق قبل أي تغيير جديد.» | «تعذر تحديث ما حُفظ على هذا الجهاز؛ أعد التحقق قبل أي تغيير جديد.» | failed |
| features/customers/presentation/customer_screen.dart<br>features/debts/presentation/debt_copy.dart | «تعذر إتمام الطلب. تحقق من الاتصال وأعد المحاولة.» | «تعذر إتمام العملية. تحقق من الاتصال وأعد المحاولة.» | failed |
| features/customers/presentation/customer_screen.dart | «تم تسليم طلب فتح محادثة واتساب. لم يُؤكد إرسال أي رسالة.» | «تم تحويلك إلى واتساب. لم يتأكد إرسال أي رسالة.» | not confirmed |
| features/customers/presentation/customer_screen.dart | «أُلغي طلب الفتح قبل تسليمه.» | «أُلغي الفتح.» | failed |
| features/customers/presentation/customer_screen.dart | «رفض النظام فتح جهة الاتصال. راجع إعدادات الجهاز.» | «رفض الهاتف فتح جهة الاتصال. راجع إعدادات الهاتف.» | refused |
| features/customers/presentation/customer_screen.dart | «منع النظام فتح جهة الاتصال. راجع الأذونات في إعدادات الجهاز.» | «منع الهاتف فتح جهة الاتصال. راجع الأذونات في إعدادات الهاتف.» | refused |
| features/customers/presentation/customer_screen.dart | «طلب فتح آخر قيد التجهيز.» | «جارٍ فتح جهة اتصال أخرى.» | in progress |
| features/customers/presentation/customer_screen.dart | «طلب محفوظ بانتظار التحقق من الخادم. لا تنشئ طلبًا آخر.» | «تغيير محفوظ على هذا الجهاز بانتظار تأكيد الحفظ. لا تكرره.» | refused |
| features/customers/presentation/customer_screen.dart | «يوجد طلب محفوظ في قسم آخر. افتح القسم المختص للتحقق منه.» | «توجد عملية لم يتأكد حفظها في قسم آخر. افتح ذلك القسم لإكمالها.» | waiting |
| features/customers/presentation/customer_screen.dart | «لم تُحفظ المسودة.» | «لم تُحفظ التعديلات.» | failed |
| features/daily_ledger/application/ledger_trade_change.dart | «استخدم التعديل أو المسح بعد التحقق من الطلب السابق.» | «استخدم التعديل أو المسح بعد التحقق من العملية السابقة.» | label |
| features/daily_ledger/presentation/cash_transfer_screen.dart | «تعذر حفظ طلب التحويل.» | «تعذر حفظ التحويل.» | failed |
| features/daily_ledger/presentation/daily_close_screen.dart | «تبقى الأعداد المدخلة مسودة على هذا الجهاز» | «تبقى الأعداد المدخلة محفوظة على هذا الجهاز» | waiting |
| features/daily_ledger/presentation/daily_close_screen.dart | «تعذر حفظ طلب التقفيل أو تأكيده.» | «تعذر حفظ التقفيل أو تأكيده.» | failed |
| features/daily_ledger/presentation/daily_close_screen.dart | «استُعيدت مسودة العدّ من هذا الجهاز» | «استُعيدت الأعداد المحفوظة على هذا الجهاز» | waiting |
| features/daily_ledger/presentation/daily_close_screen.dart | «actionLabel: 'مسح المسودة',» | «actionLabel: 'مسح الأعداد',» | label |
| features/daily_ledger/presentation/daily_ledger_controller.dart | «المعروض آخر ما أكده الخادم. تُعاد المحاولة تلقائيًا.» | «المعروض آخر ما تم حفظه. تُعاد المحاولة تلقائيًا.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «تعذرت مزامنة الدفتر. ستُعاد المحاولة تلقائيًا.» | «تعذر تحديث الدفتر. ستُعاد المحاولة تلقائيًا.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «يوجد طلب مظهر فاتورة محفوظ. افتح مظهر الفاتورة من المزيد للتحقق منه.» | «يوجد تغيير في مظهر الفاتورة لم يتأكد حفظه. افتح مظهر الفاتورة من المزيد لإكماله.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «يوجد طلب نسخة عرض محفوظ. افتح العملية المؤكدة للتحقق منه.» | «توجد نسخة فاتورة لم يتأكد حفظها. افتح العملية لإكمالها.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «يوجد طلب عميل محفوظ. افتح العملاء للتحقق منه.» | «يوجد تغيير في بيانات عميل لم يتأكد حفظه. افتح العملاء لإكماله.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «يوجد طلب ديون محفوظ. افتح النوتة من المزيد للتحقق منه.» | «توجد عملية في النوتة لم يتأكد حفظها. افتح النوتة من المزيد لإكمالها.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «يوجد طلب مرمة محفوظ. افتح المرمات من المزيد للتحقق منه.» | «توجد مرمة لم يتأكد حفظها. افتح المرمات من المزيد لإكمالها.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «تعذر حفظ طلب فتح اليوم أو تأكيده.» | «تعذر حفظ فتح اليوم أو تأكيده.» | failed |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «طلب نص رسالة بانتظار التأكيد» | «نص الرسالة بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «طلب مظهر فاتورة بانتظار التأكيد» | «مظهر الفاتورة بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «طلب نسخة عرض بانتظار التأكيد» | «نسخة الفاتورة بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «طلب مرمة بانتظار تأكيد الحفظ» | «مرمة بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart<br>features/debts/presentation/debt_screen.dart | «طلب ديون بانتظار تأكيد الحفظ» | «عملية في النوتة بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «طلب عميل بانتظار تأكيد الحفظ» | «بيانات عميل بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «متابعة طلب نص الرسالة» | «متابعة نص الرسالة» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «متابعة طلب النسخة» | «متابعة النسخة» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «متابعة طلب المرمة» | «متابعة المرمة» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart<br>features/debts/presentation/debt_screen.dart | «متابعة طلب النوتة» | «متابعة النوتة» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart | «متابعة طلب العميل» | «متابعة العميل» | waiting |
| features/daily_notes/application/daily_note_submission.dart (2) | «بانتظار تأكيد الخادم. المسودة محفوظة وسيُعاد نفس الطلب.» | «بانتظار تأكيد الحفظ. الملاحظة محفوظة على هذا الجهاز وستُعاد المحاولة دون تكرارها.» | waiting |
| features/daily_ledger/presentation/ledger_correction_screen.dart<br>features/daily_ledger/presentation/partial_return_screen.dart | «عملية مالية أخرى بانتظار تأكيد الخادم.» | «عملية مالية أخرى بانتظار تأكيد الحفظ.» | waiting |
| features/daily_ledger/presentation/daily_ledger_screen.dart<br>features/daily_ledger/presentation/invoice_pdf_share_dialog.dart<br>features/daily_ledger/presentation/ledger_correction_screen.dart (2)<br>features/daily_ledger/presentation/partial_return_screen.dart (2)<br>features/daily_notes/presentation/daily_note_copy.dart<br>features/debts/presentation/debt_due_screen.dart<br>features/debts/presentation/debt_native_screen.dart | «بانتظار تأكيد الخادم» | «بانتظار تأكيد الحفظ» | waiting |
| features/daily_ledger/presentation/exchange_effect_review.dart | «يُحفظ المرتجع والبديل معًا بعد تأكيد الخادم.» | «يُحفظ المرتجع والبديل معًا بعد التأكيد.» | waiting |
| features/daily_ledger/presentation/financial_trade_screen.dart | «تعذر حفظ طلب الانتظار. راجع أي عملية معلقة وحاول مجدداً.» | «تعذر حفظ العملية على هذا الجهاز. راجع أي عملية معلقة وحاول مجدداً.» | waiting |
| features/daily_ledger/presentation/financial_trade_screen.dart | «مسودة تدريب فقط — لن يُحفظ» | «تدريب فقط — لن يُحفظ» | waiting |
| features/daily_ledger/presentation/financial_trade_screen.dart | «أكد الخادم الحفظ وتحدّثت الأرصدة.» | «تم الحفظ وتحدّثت الأرصدة.» | saved |
| features/daily_ledger/presentation/invoice_pdf_share_dialog.dart | «إصدار نسخة الفاتورة بانتظار تأكيد الحفظ. اضغط» | «نسخة الفاتورة بانتظار تأكيد الحفظ. اضغط» | waiting |
| features/daily_ledger/presentation/invoice_pdf_share_dialog.dart | «الإصدار بانتظار التأكيد؛ احتفظنا بالطلب الأصلي.» | «النسخة بانتظار تأكيد الحفظ، وهي محفوظة على هذا الجهاز.» | waiting |
| features/daily_ledger/presentation/invoice_pdf_share_dialog.dart (2) | «لم نتأكد من حفظ التأكيد. أعد المحاولة بنفس الطلب.» | «لم نتأكد من حفظ التأكيد. أعد المحاولة؛ لن يُسجَّل مرتين.» | not confirmed |
| features/daily_ledger/presentation/ledger_correction_screen.dart<br>features/daily_ledger/presentation/partial_return_screen.dart | «طلب محفوظ. تحقق من حالته قبل إعادة الإرسال.» | «توجد عملية لم يتأكد حفظها. تحقق من حالتها قبل إعادة الإرسال.» | not confirmed |
| features/daily_ledger/presentation/ledger_correction_screen.dart<br>features/daily_ledger/presentation/partial_return_screen.dart | «تعذر قراءة الطلب المحفوظ. ارجع إلى الدفتر وأعد التحقق.» | «تعذر قراءة العملية المحفوظة على هذا الجهاز. ارجع إلى الدفتر وأعد التحقق.» | waiting |
| features/daily_ledger/presentation/ledger_correction_screen.dart | «تعذر حفظ طلب التسوية.» | «تعذر حفظ التسوية.» | failed |
| features/daily_ledger/presentation/ledger_correction_screen.dart | «لم يؤكد الخادم التسوية. أعد المحاولة بالمفتاح نفسه.» | «لم يتأكد حفظ التسوية. أعد المحاولة دون تغيير البيانات.» | not confirmed |
| features/daily_ledger/presentation/ledger_correction_screen.dart | «رفض الخادم التسوية. راجع العد والسبب.» | «لم تُقبل التسوية. راجع العد والسبب.» | refused |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «يوجد طلب مالي محفوظ. تحقق منه في الدفتر قبل تسجيل تغيير جديد.» | «توجد عملية مالية لم يتأكد حفظها. تحقق منها في الدفتر قبل تسجيل تغيير جديد.» | not confirmed |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «تعذر التحقق من الطلب. يبقى محفوظًا حتى تتأكد النتيجة.» | «تعذر التحقق. يبقى التغيير محفوظًا على هذا الجهاز حتى يتأكد.» | failed |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «لم نتأكد من الحفظ. الطلب محفوظ قيد المتابعة. لا تعِد إدخاله.» | «لم نتأكد من الحفظ. التغيير محفوظ على هذا الجهاز. لا تعِد إدخاله.» | waiting |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «تعذر التأكد من الحفظ. تحقق أو أعد المحاولة بالطلب نفسه.» | «تعذر التأكد من الحفظ. تحقق أو أعد المحاولة دون تغيير البيانات.» | not confirmed |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «تعذر حفظ الطلب على الجهاز. لم يُرسل التغيير.» | «تعذر الحفظ على هذا الجهاز. لم يُرسل التغيير.» | failed |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «إعادة المحاولة بالطلب نفسه» | «إعادة المحاولة» | button |
| features/daily_ledger/presentation/ledger_trade_change_screen.dart | «العودة مع بقاء الطلب قيد المتابعة» | «العودة مع بقاء التغيير محفوظًا» | waiting |
| features/daily_ledger/presentation/linked_return_screen.dart<br>features/daily_ledger/presentation/partial_return_screen.dart | «تعذر حفظ طلب المرتجع.» | «تعذر حفظ المرتجع.» | failed |
| features/daily_ledger/presentation/member_count_panel.dart | «انتهت مهلة النموذج» | «انتهى وقت النموذج» | failed |
| features/daily_ledger/presentation/opening_copy.dart | «تعذر قراءة أو حفظ الطلب على هذا الجهاز. لم يُرسل طلب جديد.» | «تعذر الحفظ على هذا الجهاز. لم يُرسل شيء.» | failed |
| features/daily_ledger/presentation/opening_copy.dart | «بيانات الطلب تختلف عن العملية المحفوظة» | «البيانات تختلف عن العملية المحفوظة» | refused |
| features/daily_ledger/presentation/partial_return_screen.dart | «لم يؤكد الخادم المرتجع. أعد المحاولة بالمفتاح نفسه.» | «لم يتأكد حفظ المرتجع. أعد المحاولة دون تغيير البيانات.» | not confirmed |
| features/daily_ledger/presentation/purchase_cash_settlement_screen.dart | «تعذر حفظ طلب السداد.» | «تعذر حفظ السداد.» | failed |
| features/daily_ledger/presentation/scrap_to_stock_screen.dart | «تعذر حفظ الطلب. راجع أي عملية معلقة.» | «تعذر حفظ التحويل. راجع أي عملية معلقة.» | waiting |
| features/daily_ledger/presentation/scrap_to_stock_screen.dart | «أكد الخادم التحويل. النقدية لا تتغير.» | «تم حفظ التحويل. النقدية لا تتغير.» | saved |
| features/daily_notes/application/daily_note_submission.dart | «تعذر رفع الصورة. المسودة محفوظة على هذا الجهاز.» | «تعذر رفع الصورة. الملاحظة محفوظة على هذا الجهاز.» | waiting |
| features/daily_notes/application/daily_note_submission.dart | «الاشتراك غير نشط. المسودة محفوظة.» | «الاشتراك غير نشط. الملاحظة محفوظة على هذا الجهاز.» | waiting |
| features/daily_notes/application/daily_note_submission.dart | «المفتاح لا يطابق الملاحظة المحفوظة» | «الملاحظة تختلف عن المحاولة السابقة» | refused |
| features/daily_notes/application/daily_note_submission.dart | «الصورة غير موجودة على الخادم. المسودة محفوظة.» | «لم تصل الصورة. الملاحظة محفوظة على هذا الجهاز.» | waiting |
| features/daily_notes/application/daily_note_submission.dart | «الصورة غير مقبولة. المسودة محفوظة.» | «الصورة غير مقبولة. الملاحظة محفوظة على هذا الجهاز.» | refused |
| features/daily_notes/application/daily_note_submission.dart | «اليوم المفتوح تغيّر. المسودة ما زالت هنا.» | «اليوم المفتوح تغيّر. الملاحظة ما زالت هنا.» | refused |
| features/daily_notes/application/daily_note_submission.dart | «تعذر حفظ المسودة على هذا الجهاز. النص والصورة ما زالا هنا.» | «تعذر الحفظ على هذا الجهاز. النص والصورة ما زالا هنا.» | failed |
| features/daily_notes/application/daily_note_submission.dart | «تعذر حفظ الملاحظة. المسودة ما زالت على هذا الجهاز.» | «تعذر حفظ الملاحظة. ما زالت على هذا الجهاز.» | failed |
| features/daily_notes/presentation/daily_notes_screen.dart | «حُذفت مسودة لم تُرسل من يوم سابق» | «حُذفت ملاحظة لم تُرسل من يوم سابق» | failed |
| features/daily_notes/presentation/daily_notes_screen.dart | «رفض الخادم التغيير ولم يُحفظ شيء.» | «لم يُقبل التغيير ولم يُحفظ شيء.» | refused |
| features/daily_notes/presentation/daily_notes_screen.dart | «لم نتأكد من حفظ تغيير الملاحظة. أعد المحاولة بنفس الطلب.» | «لم نتأكد من حفظ تغيير الملاحظة. أعد المحاولة؛ لن يُسجَّل مرتين.» | not confirmed |
| features/daily_notes/presentation/daily_note_copy.dart | «إذا انقطع الاتصال يُعاد نفس الطلب دون إنشاء ملاحظة ثانية.» | «إذا انقطع الاتصال تُعاد المحاولة دون إنشاء ملاحظة ثانية.» | waiting |
| features/daily_notes/presentation/daily_note_copy.dart | «مسودة محفوظة على هذا الجهاز» | «ملاحظة محفوظة على هذا الجهاز ولم تُرسل» | waiting |
| features/daily_notes/presentation/daily_note_copy.dart | «جارٍ استعادة المسودة والتحقق من حفظها» | «جارٍ التحقق من حفظ الملاحظة» | in progress |
| features/daily_notes/presentation/daily_note_copy.dart | «تعذر قراءة المسودة على هذا الجهاز. أعد المحاولة قبل تعديل الملاحظة.» | «تعذر قراءة الملاحظة المحفوظة على هذا الجهاز. أعد المحاولة قبل تعديلها.» | waiting |
| features/daily_notes/presentation/daily_note_copy.dart | «إعادة محاولة استعادة المسودة» | «إعادة قراءة الملاحظة» | button |
| admin: broadcasts/copy.ts<br>admin: subscribers/copy.ts<br>features/daily_notes/presentation/daily_note_copy.dart | «إعادة المحاولة بنفس الطلب» | «إعادة المحاولة» | button |
| features/daily_notes/presentation/daily_note_copy.dart | «لم تتأكد حالة الطلب. النص والصورة محفوظان دون تغيير حتى يؤكد الخادم حالته.» | «لم يتأكد الحفظ بعد. النص والصورة محفوظان دون تغيير حتى يتأكد.» | not confirmed |
| features/debts/presentation/debt_copy.dart | «طلب الحفظ لا يطابق المحاولة السابقة.» | «البيانات تختلف عن المحاولة السابقة.» | refused |
| features/debts/presentation/debt_copy.dart | «تعذر حفظ الطلب على هذا الجهاز.» | «تعذر الحفظ على هذا الجهاز.» | failed |
| features/debts/presentation/debt_copy.dart<br>features/repairs/presentation/repair_copy.dart | «لا يمكن تنفيذ هذا الطلب.» | «لا يمكن تنفيذ هذه العملية.» | refused |
| features/debts/presentation/debt_due_screen.dart | «تعذر تحديث الطلب المحفوظ على الجهاز. يبقى الطلب للمراجعة.» | «تعذر تحديث ما حُفظ على هذا الجهاز. يبقى محفوظًا للمراجعة.» | failed |
| features/debts/presentation/debt_due_screen.dart | «تم حفظ الموعد بعد تأكيد الخادم.» | «تم حفظ الموعد.» | saved |
| features/debts/presentation/debt_due_screen.dart | «أُعيدت نتيجة الطلب السابق.» | «كان محفوظًا من قبل ولم يتكرر.» | saved |
| features/debts/presentation/debt_due_screen.dart<br>features/debts/presentation/debt_native_screen.dart | «يوجد طلب آخر محفوظ. عد إلى الدفتر لمتابعته.» | «توجد عملية أخرى لم يتأكد حفظها. عد إلى الدفتر لإكمالها.» | waiting |
| features/debts/presentation/debt_due_screen.dart | «طلب موعد بانتظار تأكيد الحفظ. يحتفظ بالمفتاح والموعد الأصليين.» | «الموعد بانتظار تأكيد الحفظ، وهو محفوظ على هذا الجهاز كما كتبته.» | waiting |
| features/debts/presentation/debt_due_screen.dart<br>features/debts/presentation/debt_native_screen.dart | «متابعة الطلب الأصلي» | «إكمال الحفظ» | waiting |
| features/debts/presentation/debt_native_screen.dart | «اكتملت مطابقة طلبات الجهاز مع النظام. لا يثبت ذلك عرض التنبيه أو قراءته.» | «تم ضبط التذكيرات على هذا الهاتف. هذا لا يضمن ظهور التنبيه أو قراءته.» | saved |
| features/debts/presentation/debt_native_screen.dart | «جدولة الجهاز معلقة؛ لم يؤكدها النظام.» | «لم يتأكد ضبط التذكير على هذا الهاتف بعد.» | not confirmed |
| features/debts/presentation/debt_native_screen.dart | «تعذرت مطابقة طلبات الجهاز. الإلغاء أو الجدولة ما زال بحاجة إلى إعادة المحاولة.» | «تعذر ضبط التذكيرات على هذا الهاتف. أعد المحاولة.» | failed |
| features/debts/presentation/debt_native_screen.dart | «الإشعارات محظورة أو معطلة في إعدادات النظام.» | «الإشعارات محظورة أو معطلة في إعدادات الهاتف.» | failed |
| features/debts/presentation/debt_native_screen.dart | «يحتاج الجهاز إلى فتح التطبيق لاحقًا للمطابقة.» | «افتح التطبيق لاحقًا ليُضبط التذكير.» | waiting |
| features/debts/presentation/debt_native_screen.dart | «تجاوز سعة ٣٢ طلبًا على الجهاز. لم يُجدول هذا الموعد.» | «وصل الهاتف إلى حد ٣٢ تذكيرًا. لم يُضبط تذكير هذا الموعد.» | failed |
| features/debts/presentation/debt_native_screen.dart | «قد تبقى تذكيرات قديمة حتى المطابقة.» | «قد تبقى تذكيرات قديمة حتى يُعاد ضبطها.» | waiting |
| features/debts/presentation/debt_native_screen.dart | «ساعة الجهاز تختلف عن وقت الخادم. صحح ساعة النظام ثم أعد المطابقة.» | «ساعة الهاتف غير مضبوطة. اضبط الساعة ثم أعد ضبط التذكيرات.» | failed |
| features/debts/presentation/debt_native_screen.dart | «حُفظ وقت التذكير بعد تأكيد الخادم. جدولة الجهاز مرحلة مستقلة.» | «تم حفظ وقت التذكير. ضبطه على هذا الهاتف خطوة منفصلة.» | saved |
| features/debts/presentation/debt_native_screen.dart | «وقت التذكير بانتظار تأكيد الحفظ. يبقى الطلب الأصلي محفوظًا.» | «وقت التذكير بانتظار تأكيد الحفظ، وهو محفوظ على هذا الجهاز.» | waiting |
| features/debts/presentation/debt_native_screen.dart | «تنبيهات نظام اختيارية لمرة واحدة خلال ٣٠ يومًا وبحد أقصى ٣٢ طلبًا. الإذن لا يعني الجدولة، والجدولة لا تثبت العرض. قد يؤخر النظام التنبيه، ويعتمد الصوت على إعداداته وساعة الجهاز.» | «تنبيهات اختيارية على الهاتف لمرة واحدة خلال ٣٠ يومًا وبحد أقصى ٣٢ تذكيرًا. السماح بالإشعارات لا يعني ضبط التذكير، وضبطه لا يضمن ظهوره. قد يؤخر الهاتف التنبيه، ويعتمد الصوت على إعداداته وساعته.» | label |
| features/debts/presentation/debt_native_screen.dart | «إعادة مطابقة طلبات الجهاز» | «إعادة ضبط التذكيرات» | button |
| features/debts/presentation/debt_native_screen.dart | «فتح إعدادات إشعارات النظام» | «فتح إعدادات الإشعارات في الهاتف» | button |
| features/debts/presentation/debt_native_screen.dart | «افتح إعدادات النظام ثم إشعارات الدفتر.» | «افتح إعدادات الهاتف ثم إشعارات الدفتر.» | button |
| features/debts/presentation/debt_screen.dart | «تعذر تحميل البيانات أو الطلب المحفوظ. أعد التحميل قبل أي تغيير.» | «تعذر تحميل البيانات أو ما حُفظ على هذا الجهاز. أعد التحميل قبل أي تغيير.» | failed |
| features/debts/presentation/debt_screen.dart | «لن يُحفظ السداد قبل رد الخادم.» | «لن يُحفظ السداد قبل التأكيد.» | waiting |
| features/debts/presentation/debt_screen.dart | «تم حفظ طلب النوتة» | «تم الحفظ في النوتة» | saved |
| features/debts/presentation/debt_screen.dart (2) | «أكد الخادم الحفظ.» | «تم الحفظ.» | saved |
| features/debts/presentation/debt_screen.dart | «هذا الطلب محفوظ سابقًا ولم يتكرر.» | «كان محفوظًا من قبل ولم يتكرر.» | saved |
| features/debts/presentation/debt_screen.dart | «طلب ديون محفوظ ولم يُؤكد بعد» | «عملية في النوتة محفوظة على هذا الجهاز ولم يتأكد حفظها بعد» | waiting |
| features/debts/presentation/debt_statement_screen.dart (2) | «جارٍ إعداد كشف الحساب من الخادم…» | «جارٍ إعداد كشف الحساب…» | in progress |
| features/debts/presentation/debt_statement_screen.dart | «جرت محاولة تسليم الملف للنظام؛ النتيجة الخارجية غير مؤكدة. لا يمكن تأكيد المشاركة أو الطباعة الفعلية.» | «أُرسل الملف إلى الهاتف للمشاركة أو الطباعة، ولا نعرف إن تمّت. لا يمكن تأكيد المشاركة أو الطباعة الفعلية.» | label |
| features/debts/presentation/debt_statement_screen.dart | «أُلغي اختيار النظام. لم» | «أُلغيت نافذة الحفظ أو الطباعة. لم» | failed |
| features/debts/presentation/debt_statement_screen.dart | «جارٍ تنفيذ طلب سابق.» | «جارٍ تنفيذ عملية سابقة.» | in progress |
| features/debts/presentation/debt_statement_screen.dart | «طباعة النظام» | «طباعة» | button |
| features/inventory/presentation/command_host.dart<br>features/inventory/presentation/inventory_screen.dart | «لم يتأكد الحفظ. الطلب محفوظ على الجهاز ولم يُحتسب في الأرصدة.» | «لم يتأكد الحفظ. العملية محفوظة على هذا الجهاز ولم تُحتسب في الأرصدة.» | waiting |
| features/inventory/presentation/inventory_copy.dart | «تعذر حفظ الطلب على هذا الجهاز. لم يُرسل شيء.» | «تعذر الحفظ على هذا الجهاز. لم يُرسل شيء.» | failed |
| features/inventory/presentation/inventory_forms.dart | «توجد صفوف أقدم ولم تُعرض القائمة كلها.» | «توجد أقدم منها لم تُعرض.» | label |
| features/inventory/presentation/inventory_forms.dart | «المعروض $count $noun. لا يوجد مؤشر لصف أقدم.» | «المعروض $count $noun، وهي كل القائمة.» | label |
| features/inventory/presentation/trader_screen.dart | «لا يوجد مؤشر لصفحة أقدم، وهذا ليس ادّعاءً بأن السجلات التاريخية خارج الصفحة صُفّرت.» | «وهي كل الحركات المسجلة.» | label |
| features/inventory/presentation/trader_screen.dart | «النشاط المحمّل ${_activity.length} حركة. وهي» | «النشاط المعروض ${_activity.length} حركة، وهي» | label |
| features/inventory/presentation/trader_statement_pdf.dart | «حركة. لا يوجد مؤشر لصفحة أقدم.» | «حركة، وهي كل الحركات المسجلة.» | label |
| features/inventory/presentation/trader_statement_pdf.dart | «النشاط المحمّل» | «النشاط المعروض» | label |
| features/inventory/presentation/trader_screen.dart | «. لا يوجد مؤشر لصف أقدم.» | «، وهي كل القائمة.» | label |
| features/inventory/presentation/trader_screen.dart | «. توجد صفوف أقدم.» | «. توجد أقدم منها لم تُعرض.» | label |
| features/inventory/presentation/trader_screen.dart | «التزامات مربوطة بمعرّف التاجر» | «التزامات هذا التاجر» | label |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «طلب مظهر فاتورة بانتظار التأكيد. أعد التحقق دون تغيير البيانات.» | «مظهر الفاتورة بانتظار تأكيد الحفظ. أعد التحقق دون تغيير البيانات.» | waiting |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart (3) | «تغيّرت المراجعة المحفوظة. راجع الحقول ثم احفظ من جديد.» | «تغيّر المظهر المحفوظ منذ فتحت الصفحة. راجع الحقول ثم احفظ من جديد.» | refused |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart (2) | «رُفع الملف ولم يؤكد الخادم الشعار بعد.» | «رُفع الشعار ولم يتأكد حفظه بعد.» | waiting |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «تعذر مراجعة المظهر. المسودة ما زالت هنا.» | «تعذر مراجعة المظهر. تعديلاتك ما زالت هنا.» | failed |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «تعذر تأكيد الحفظ. أعد التحقق من الطلب نفسه.» | «تعذر تأكيد الحفظ. أعد التحقق.» | failed |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «أُلغي عرض هذه المسودة.» | «أُلغي عرض هذه التعديلات.» | failed |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «مسودة الشعار غير متاحة على هذا الجهاز.» | «صورة الشعار غير متاحة على هذا الجهاز.» | failed |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «لم نتأكد من رفع الشعار. أعد المحاولة من المسودة المحفوظة.» | «لم نتأكد من رفع الشعار. أعد المحاولة؛ الصورة محفوظة على هذا الجهاز.» | not confirmed |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «_AppearancePhase.draft => 'مسودة» | «_AppearancePhase.draft => 'يمكنك التعديل» | label |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «_AppearancePhase.unknown => 'النتيجة غير معروفة» | «_AppearancePhase.unknown => 'لم نتأكد من الحفظ» | not confirmed |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «_AppearancePhase.stale => 'مراجعة قديمة» | «_AppearancePhase.stale => 'تغيّر المظهر المحفوظ» | refused |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart<br>features/invoice_appearance/presentation/invoice_copy_panel.dart | «الطلب المحفوظ لا يطابق هذه البيانات. لا تُرسل نسخة أخرى.» | «البيانات تختلف عن المحاولة المحفوظة. لا ترسلها مرة أخرى.» | refused |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «الشعار غير مؤكد على الخادم.» | «لم يتأكد حفظ الشعار بعد.» | waiting |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «تعذر إكمال الطلب. أعد المحاولة.» | «تعذر إكمال الحفظ. أعد المحاولة.» | waiting |
| features/invoice_appearance/presentation/invoice_copy_panel.dart (3) | «طلب نسخة عرض بانتظار التأكيد. أعد التحقق دون تغيير البيانات.» | «نسخة الفاتورة بانتظار تأكيد الحفظ. أعد التحقق دون تغيير البيانات.» | waiting |
| features/invoice_appearance/presentation/invoice_copy_panel.dart | «إعادة التحقق من طلب النسخة» | «إعادة التحقق من النسخة» | button |
| features/invoice_appearance/presentation/invoice_copy_panel.dart | «حُفظت النسخة الموسومة على الخادم. هذا ليس إرسالًا.» | «تم حفظ النسخة الموسومة. هذا ليس إرسالًا.» | saved |
| features/invoice_message/domain/message_template.dart (2) | «يحتوي النص على محرف غير صالح.» | «يحتوي النص على حرف غير مقبول.» | refused |
| features/invoice_message/domain/message_template.dart | «احذف محارف التحكم من النص؛ يُسمح بسطر جديد فقط.» | «احذف الرموز غير المرئية من النص؛ يُسمح بسطر جديد فقط.» | refused |
| features/invoice_message/domain/message_template.dart | «احذف محرف الرجوع؛ استخدم سطراً جديداً.» | «احذف رمز الرجوع غير المرئي؛ استخدم سطراً جديداً.» | refused |
| features/invoice_message/domain/message_template.dart<br>features/invoice_message/presentation/message_settings_screen.dart | «٤٠٠ محرف و٨ فواصل أسطر» | «٤٠٠ حرف و٨ فواصل أسطر» | label |
| features/invoice_message/domain/message_template.dart (2) | «تتجاوز ٥٠٠ محرف» | «تتجاوز ٥٠٠ حرف» | refused |
| features/invoice_message/domain/message_template.dart | «إصدار العملية غير مدعوم.» | «تعذر تجهيز الرسالة لهذه العملية.» | failed |
| features/invoice_message/domain/message_template.dart | «الرابط المشفّر يتجاوز ١٨٠٠ محرف. اختصر النص ثم راجعه.» | «رابط الرسالة طويل جدًا. اختصر النص ثم راجعه.» | refused |
| features/invoice_message/presentation/message_settings_screen.dart | «لم نتأكد من حفظ الطلب الأصلي. تحقّق منه قبل إنشاء طلب آخر.» | «لم نتأكد من حفظ النص. تحقّق منه قبل أي تعديل آخر.» | not confirmed |
| features/invoice_message/presentation/message_settings_screen.dart | «يوجد طلب آخر محفوظ. أكمله من مساره قبل حفظ نص الرسالة.» | «توجد عملية أخرى لم يتأكد حفظها. أكملها من صفحتها قبل حفظ نص الرسالة.» | waiting |
| features/invoice_message/presentation/message_settings_screen.dart | «تغيّرت المراجعة المحفوظة في جلسة أخرى. مسودتك محفوظة هنا؛ راجعها مع المراجعة الحالية.» | «تغيّر النص المحفوظ من جهاز أو نافذة أخرى. تعديلك ما زال هنا؛ راجعه مع النص الحالي.» | refused |
| features/invoice_message/presentation/message_settings_screen.dart | «أصبح الحفظ متاحاً. راجع المسودة قبل الحفظ.» | «أصبح الحفظ متاحاً. راجع تعديلك قبل الحفظ.» | label |
| features/invoice_message/presentation/message_settings_screen.dart | «تعذر تحميل النص من الخادم. أعد المحاولة؛ لم يُحفظ تعديل.» | «تعذر تحميل النص. أعد المحاولة؛ لم يُحفظ تعديل.» | failed |
| features/invoice_message/presentation/message_settings_screen.dart | «تعذر قراءة النص أو الطلب المحفوظ. أعد المحاولة دون حذف الطلب.» | «تعذر قراءة النص أو ما حُفظ على هذا الجهاز. أعد المحاولة؛ لم يُحذف شيء.» | failed |
| features/invoice_message/presentation/message_settings_screen.dart | «مسودة غير محفوظة» | «تعديل غير محفوظ» | label |
| features/invoice_message/presentation/message_settings_screen.dart | «جارٍ التحقق من الطلب الأصلي...» | «جارٍ التحقق من الحفظ...» | in progress |
| features/invoice_message/presentation/message_settings_screen.dart | «جارٍ حفظ النص على الخادم...» | «جارٍ حفظ النص...» | in progress |
| features/invoice_message/presentation/message_settings_screen.dart | «أكد الخادم الحفظ، وتعذر إنهاء الاسترداد المحلي. أعد التحقق من الطلب الأصلي.» | «تم الحفظ، وتعذر تحديث هذا الجهاز. أعد التحقق.» | saved |
| features/invoice_message/presentation/message_settings_screen.dart | «نتيجة الحفظ غير مؤكدة. تحقّق من الطلب الأصلي أو أعد إرساله بالمفتاح والبيانات نفسيهما.» | «لم نتأكد من الحفظ. تحقّق أو أعد المحاولة دون تغيير النص.» | not confirmed |
| features/invoice_message/presentation/message_settings_screen.dart | «أكد الخادم حفظ نص الرسالة.» | «تم حفظ نص الرسالة.» | saved |
| features/invoice_message/presentation/message_settings_screen.dart | «التحقق من الطلب الأصلي» | «التحقق من الحفظ» | button |
| features/invoice_message/presentation/message_settings_screen.dart | «إعادة إرسال الطلب الأصلي» | «إعادة المحاولة» | button |
| features/invoice_message/presentation/message_settings_screen.dart | «إعادة التحقق من الخادم» | «إعادة التحقق» | button |
| features/invoice_message/presentation/message_settings_screen.dart | «يوجد طلب آخر محفوظ؛ أكمله من مساره أولاً.» | «توجد عملية أخرى لم يتأكد حفظها؛ أكملها من صفحتها أولاً.» | waiting |
| features/invoice_message/presentation/message_settings_screen.dart | «تعارضت بيانات الطلب الأصلي. احتُفظ به للتحقق الآمن.» | «النص يختلف عن المحاولة السابقة. بقيت المحاولة السابقة محفوظة للتحقق.» | label |
| features/invoice_message/presentation/message_settings_screen.dart | «تعذر حفظ النص. مسودتك لم تُحفظ على الخادم.» | «تعذر حفظ النص. تعديلك لم يُحفظ.» | failed |
| features/support/presentation/support_screen.dart | «ولا يقبل محارف تحكم غير السطر الجديد.» | «ولا يقبل رموزًا غير مرئية غير السطر الجديد.» | refused |
| features/repairs/presentation/repair_copy.dart | «الطلب المحفوظ لا يطابق الخادم.» | «البيانات تختلف عن المحاولة المحفوظة.» | refused |
| features/repairs/presentation/repair_copy.dart | «يوجد طلب معلّق. أعد المحاولة بنفس الطلب.» | «توجد عملية معلقة. أعد المحاولة دون تغيير البيانات.» | waiting |
| features/repairs/presentation/repair_copy.dart | «تعذّر حفظ الطلب على الجهاز. لم يُرسل.» | «تعذّر الحفظ على هذا الجهاز. لم يُرسل شيء.» | failed |
| features/repairs/presentation/repair_copy.dart | «تعذّر إكمال الطلب. تحقق من الاتصال وأعد المحاولة.» | «تعذّر إكمال العملية. تحقق من الاتصال وأعد المحاولة.» | failed |
| features/repairs/presentation/repair_screen.dart | «_ => 'تم حفظ الطلب',» | «_ => 'تم الحفظ',» | saved |
| features/repairs/presentation/repair_screen.dart | «النتيجة غير مؤكدة. أعد المحاولة بنفس الطلب.» | «لم نتأكد من الحفظ. أعد المحاولة دون تغيير البيانات.» | not confirmed |
| features/repairs/presentation/repair_screen.dart | «الطلب محفوظ على الجهاز ولم يُؤكد بعد.» | «المرمة محفوظة على هذا الجهاز ولم يتأكد حفظها بعد.» | waiting |
| features/repairs/presentation/repair_screen.dart | «تم التأكد من حفظ الطلب» | «تم الحفظ» | saved |
| features/repairs/presentation/repair_screen.dart | «يوجد طلب دفتر محفوظ. افتح الدفتر للتحقق منه قبل تسجيل مرمة جديدة.» | «توجد عملية في الدفتر لم يتأكد حفظها. افتح الدفتر لإكمالها قبل تسجيل مرمة جديدة.» | waiting |
| features/repairs/presentation/repair_screen.dart | «تعذّر قراءة الطلب المحفوظ. تبقى الكتابة متوقفة حتى استعادة الطلب.» | «تعذّر قراءة ما حُفظ على هذا الجهاز. لا يمكن تسجيل جديد حتى يُقرأ.» | failed |
| features/repairs/presentation/repair_screen.dart | «إعادة قراءة الطلب المحفوظ» | «إعادة المحاولة» | button |
| features/repairs/presentation/repair_screen.dart | «نتيجة طلب المرمة غير مؤكدة. أعد التحقق من الطلب المحفوظ.» | «لم نتأكد من حفظ المرمة. أعد التحقق.» | not confirmed |
| features/repairs/presentation/repair_screen.dart | «طلب مرمة محفوظ بانتظار التأكيد.» | «مرمة بانتظار تأكيد الحفظ.» | waiting |
| features/repairs/presentation/repair_screen.dart | «إعادة المحاولة تتابع الطلب المحفوظ دون تكرار أثره.» | «إعادة المحاولة لا تسجّل المرمة مرتين.» | button |
| features/reports/presentation/reports_screen.dart | «تعذر تحميل التقرير من الخادم.» | «تعذر تحميل التقرير.» | failed |
| features/reports/presentation/weekly_reports_screen.dart | «جارٍ تحميل الأسبوع من الخادم…» | «جارٍ تحميل الأسبوع…» | in progress |
| features/shop_accounts/presentation/shop_accounts_gate.dart | «تعذر قبول طلب المتجر. حاول مجددًا.» | «تعذر إتمام العملية. حاول مجددًا.» | failed |
| features/shop_accounts/presentation/subscription_activation.dart | «تم تأكيد التفعيل السابق بنفس الطلب.» | «كان التفعيل قد تم من قبل.» | saved |
| features/shop_accounts/presentation/subscription_activation.dart | «هذا الطلب استُخدم برمز مختلف. أعد المحاولة.» | «تغيّر الرمز عن المحاولة السابقة. أعد المحاولة.» | refused |
| admin: auth/AdminAuthScreen.tsx | «جارٍ التحقق من الجلسة…» | «جارٍ التحقق من تسجيل الدخول…» | signed out |
| admin: auth/signInFailureCopy.ts | «تعذر الاتصال بالخادم. تحقق من الاتصال وحاول مجددًا.» | «تعذر الاتصال. تحقق من الإنترنت وحاول مجددًا.» | failed |
| admin: broadcasts/copy.ts | «المعرّف الكامل للمتجر كما يظهر في صفحة المشترك.» | «الكود الكامل للمتجر كما يظهر في صفحة المشترك.» | label |
| admin: broadcasts/copy.ts | «أدخل معرّف متجر كاملًا وصحيحًا.» | «أدخل كود متجر كاملًا وصحيحًا.» | refused |
| admin: broadcasts/copy.ts | «أُكّد إرسال سابق لهذا الطلب. لم تُرسل نسخة جديدة.» | «كانت هذه الرسالة قد أُرسلت من قبل. لم تُرسل مرة ثانية.» | saved |
| admin: broadcasts/copy.ts | «انتهت مهلة الطلب. أعد المحاولة بنفس الطلب؛ لن تُرسل الرسالة مرتين.» | «استغرق الإرسال وقتًا طويلًا ولم نتأكد منه. أعد المحاولة؛ لن تُرسل الرسالة مرتين.» | not confirmed |
| admin: broadcasts/copy.ts | «لم تُؤكَّد نتيجة الإرسال. أعد المحاولة بنفس الطلب؛ لن تُرسل الرسالة مرتين.» | «لم نتأكد من الإرسال. أعد المحاولة؛ لن تُرسل الرسالة مرتين.» | not confirmed |
| admin: broadcasts/copy.ts | «تعارض مفتاح الطلب مع إرسال سابق مختلف. أغلق النافذة وابدأ من جديد.» | «هذه المحاولة تختلف عن إرسال سابق. أغلق النافذة وابدأ من جديد.» | refused |
| admin: broadcasts/copy.ts | «رفض الخادم بعض القيم. عدّل الرسالة ثم راجعها مرة أخرى.» | «بعض القيم غير مقبولة. عدّل الرسالة ثم راجعها مرة أخرى.» | refused |
| admin: shopAccounts/copy.ts | «تُتحقق من كلمة المرور على الخادم لحظة التنفيذ.» | «نتحقق من كلمة المرور لحظة التنفيذ.» | label |
| admin: shopAccounts/copy.ts | «تعارض مفتاح الطلب مع طلب سابق. أغلق النافذة وابدأ من جديد.» | «هذه المحاولة تختلف عن محاولة سابقة. أغلق النافذة وابدأ من جديد.» | refused |
| admin: subscribers/copy.ts | «اسم المتجر أو معرّفه الكامل» | «اسم المتجر أو كوده الكامل» | label |
| admin: subscribers/copy.ts | «ويظهران في تطبيقه عند المزامنة التالية.» | «ويظهران في تطبيقه عند تحديثه التالي.» | label |
| admin: subscribers/copy.ts | «تعارض مفتاح الطلب مع تعديل سابق. أغلق النموذج وابدأ من جديد.» | «هذه المحاولة تختلف عن تعديل سابق. أغلق النموذج وابدأ من جديد.» | refused |
| admin: subscribers/copy.ts | «لم يُؤكَّد الحفظ. أعد المحاولة بنفس الطلب؛ لن يُسجَّل التعديل مرتين.» | «لم نتأكد من الحفظ. أعد المحاولة؛ لن يُسجَّل التعديل مرتين.» | not confirmed |
| admin: subscribers/copy.ts | «انتهت صلاحية الإدارة أو الجلسة. أُزيلت البيانات المعروضة.» | «انتهت صلاحية الإدارة أو تسجيل الدخول. أُزيلت البيانات المعروضة.» | signed out |
| admin: subscribers/copy.ts | «أُكّد الإلغاء السابق لهذا الطلب.» | «كان الرمز قد أُلغي من قبل.» | saved |
| admin: subscribers/copy.ts | «انتهت مهلة الطلب. أعد المحاولة بنفس الطلب؛ لن يُلغى الرمز مرتين.» | «استغرق الإلغاء وقتًا طويلًا ولم نتأكد منه. أعد المحاولة؛ لن يُلغى الرمز مرتين.» | not confirmed |
| admin: subscribers/copy.ts | «لم تُؤكَّد نتيجة الإلغاء. أعد المحاولة بنفس الطلب.» | «لم نتأكد من الإلغاء. أعد المحاولة؛ لن يُلغى الرمز مرتين.» | not confirmed |
| admin: subscribers/copy.ts | «تعارض مفتاح الطلب مع إلغاء سابق. أغلق النافذة وابدأ من جديد.» | «هذه المحاولة تختلف عن إلغاء سابق. أغلق النافذة وابدأ من جديد.» | refused |
| admin: subscribers/copy.ts | «وقت الانتهاء المعتمد يُرجع من الخادم بعد الإصدار.» | «يظهر وقت الانتهاء المعتمد بعد الإصدار.» | label |
| admin: subscribers/copy.ts | «يظهر هذا الرمز مرة واحدة في هذه الجلسة. انسخه الآن.» | «يظهر هذا الرمز مرة واحدة فقط. انسخه الآن.» | label |
| admin: subscribers/copy.ts | «تعذّر النسخ لأن صلاحية الإدارة أو الجلسة انتهت. أُزيل الرمز.» | «تعذّر النسخ لأن صلاحية الإدارة أو تسجيل الدخول انتهى. أُزيل الرمز.» | signed out |
| admin: subscribers/copy.ts | «انتهاء صلاحية الرمز من الخادم» | «انتهاء صلاحية الرمز» | label |
| admin: subscribers/copy.ts | «أُكّد الإصدار السابق لهذا الطلب. لا يمكن استرجاع الرمز الأصلي. لن يُصدر رمز جديد تلقائياً.» | «كان الرمز قد صدر من قبل، ولا يمكن عرضه مرة أخرى. لن يُصدر رمز جديد تلقائياً.» | saved |
| admin: subscribers/copy.ts | «انتهت مهلة الطلب. يمكنك إعادة المحاولة بنفس الطلب دون إصدار رمز جديد.» | «استغرق الإصدار وقتًا طويلًا ولم نتأكد منه. يمكنك إعادة المحاولة دون إصدار رمز جديد.» | not confirmed |
| admin: subscribers/copy.ts | «لم يُؤكد نتيجة الإصدار. يمكنك إعادة المحاولة بنفس الطلب. لن يُصدر رمز جديد تلقائياً.» | «لم نتأكد من الإصدار. يمكنك إعادة المحاولة؛ لن يُصدر رمز جديد تلقائياً.» | not confirmed |
| admin: subscribers/copy.ts | «تعارض مفتاح الطلب مع إصدار سابق بقيم مختلفة.» | «هذه المحاولة تختلف عن إصدار سابق بقيم مختلفة.» | refused |
| admin: subscribers/copy.ts | «تعذّر تأكيد الإصدار حالياً. يمكنك إعادة المحاولة بنفس الطلب.» | «تعذّر تأكيد الإصدار حالياً. يمكنك إعادة المحاولة.» | failed |
| admin: subscribers/copy.ts | «صلاحية الرمز، وحالته من الخادم.» | «صلاحية الرمز، وحالته.» | label |
| admin: subscribers/copy.ts | «جارٍ ربط جلسة الإدارة لهذا المتجر» | «جارٍ تجهيز صفحة هذا المتجر» | in progress |
| admin: subscribers/copy.ts | «تعذّر ربط جلسة الإدارة. أعد المحاولة قبل الإصدار.» | «تعذّر تجهيز صفحة المتجر. أعد المحاولة قبل الإصدار.» | failed |
| admin: subscribers/copy.ts | «تغيّر فهرس الصفحات، وأُعيد التحميل من البداية.» | «تغيّرت القائمة، وأُعيد تحميلها من البداية.» | refused |
| admin: support/copy.ts | «تُظهر القائمة معرّف المتجر واسمه» | «تُظهر القائمة كود المتجر واسمه» | label |
| admin: support/copy.ts | «بحث بمعرّف المتجر (UUID كامل)» | «بحث بكود المتجر الكامل» | label |
| admin: support/copy.ts | «الصق معرّف المتجر الكامل؛» | «الصق كود المتجر الكامل؛» | label |
| admin: support/copy.ts | «ولا يقبل محارف تحكم.» | «ولا يقبل رموزًا غير مرئية.» | refused |
| admin: support/copy.ts | «أدخل معرّف متجر كاملًا ليصبح البحث مفعّلًا.» | «أدخل كود متجر كاملًا ليعمل البحث.» | refused |
| admin: broadcasts/copy.ts<br>admin: subscribers/copy.ts | «معرّف المتجر» | «كود المتجر» | label |
| admin: subscribers/DirectoryUnavailable.tsx | «عميل الإدارة غير جاهز. أعد تحميل الصفحة.» | «لوحة الإدارة غير جاهزة. أعد تحميل الصفحة.» | failed |
| features/debts/presentation/debt_due_screen.dart | «nوقت القراءة:» | «nآخر تحديث:» | label |
| features/debts/presentation/debt_native_screen.dart | «أعد القراءة والمراجعة.» | «أعد التحميل والمراجعة.» | label |
| features/debts/presentation/debt_native_screen.dart | «_button('إعادة القراءة',» | «_button('إعادة التحميل',» | label |
| features/debts/presentation/debt_native_time_row.dart | «افتح التفاصيل لإعادة القراءة.» | «افتح التفاصيل لإعادة التحميل.» | button |
| features/inventory/presentation/trader_screen.dart | «لهذا التاجر في هذه القراءة.» | «لهذا التاجر في البيانات المعروضة.» | label |
| features/invoice_message/presentation/message_settings_screen.dart | «تغيّر النص المحفوظ. حدّث المراجعة مع الاحتفاظ بمسودتك.» | «تغيّر النص المحفوظ. اعرض النص الحالي مع الاحتفاظ بتعديلك.» | refused |
| features/invoice_message/presentation/message_settings_screen.dart (2) | «تعذر التحقق؛ مسودتك لم تُحفظ.» | «تعذر التحقق؛ تعديلك لم يُحفظ.» | failed |
| features/invoice_message/presentation/message_settings_screen.dart | «احتُفظ بمسودتك مع المراجعة الحالية. راجعها قبل الحفظ.» | «احتُفظ بتعديلك مع النص الحالي. راجعه قبل الحفظ.» | label |
| features/invoice_message/presentation/message_settings_screen.dart | «مراجعة مسودتي مع المراجعة الحالية» | «مراجعة تعديلي مع النص الحالي» | button |
| features/invoice_message/presentation/message_settings_screen.dart | «تغيّر النص المحفوظ؛ راجع مسودتك مع المراجعة الحالية.» | «تغيّر النص المحفوظ؛ راجع تعديلك مع النص الحالي.» | refused |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «مراجعة على المراجعة الحالية» | «مراجعة مع المظهر الحالي» | button |
| features/inventory/presentation/command_host.dart | «افتح اليوم من الدفتر قبل أي أمر.» | «افتح اليوم من الدفتر قبل أي عملية.» | button |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «المراجعة المحفوظة: ${snapshot.value.revision}» | «(no line; the saved state is said once, by the line below)» | saved |
| features/invoice_appearance/presentation/invoice_appearance_screen.dart | «المراجعة المحفوظة: $_savedRevision» | «يوجد مظهر محفوظ» | saved |
| features/invoice_message/presentation/message_settings_screen.dart | «المراجعة المحفوظة: ⁦N⁩ · النص الافتراضي / نص مخصص» | «المحفوظ الآن: النص الافتراضي / نص مخصص» | saved |
