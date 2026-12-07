# Owner glossary: the terms he rejected and the words he uses

Written 2026-11-18 for the owner feedback of 2026-11-17 ([plan](operations/owner-feedback-2026-11-17-plan.md), [handoff](operations/owner-feedback-2026-11-17-handoff.md) step 3). The shop owner said the app speaks in terms no gold trader uses. This file lists each term he rejected, where the app still shows it, his word for it, where that word comes from, and whether the change is done.

Rules for every screen, PDF and message, in the app and in the admin dashboard:

1. Use the owner's word. If this file has no word of his for something, ask him; do not invent one.
2. Never show a term from the data model.
3. A term goes into the guard only when it is gone from the screens. Until then its row here says what it waits on.

The guard is `app/test/owner_terms_guard_test.dart`. It scans `app/lib` and `admin/src` and fails, naming the file and line, when a banned term appears. It also holds the waiting terms: when the last line showing one is removed, the test fails until the term is moved to the banned list, so a finished rename cannot be left unguarded.

Sources used here: the [old app reference](reference/old-app-2026-11-10/README.md) with its screenshots, the owner's requirement documents at the repository root («متطلبات الابليكشن و كل صفحة», «صفحة الدفتر اليومي», «الاساسيات المطلوبة للدفتر»; not committed), the ADRs that record his answers, and the developer's dated decisions. Items marked FB-nnn are the feedback of 2026-11-17 as the plan and the handoff record it. The voice notes and the 24-item summary are not in the repository, so no row quotes them directly.

Line counts were taken on 2026-11-18 at commit `ae8c6ec`; the rows of handoff step 4 were updated the same day on top of `5dc97bb`. Line numbers move; search for the word.

## 1. Rejected terms

One table, ordered by state:

- **Replaced**: gone from the screens and banned by the guard.
- **Waiting on step 4**: his word is known. The rename is assigned to handoff step 4 and was not done in step 3.
- **Waiting** on a page review or on the owner: still shown, and his word for it is not recorded or the screen that shows it is to be redesigned with him. Each is agreed on that page's sheet (plan, section 5).

The counts in the table were taken on 2026-11-18. On 2026-11-24 the owner's review of «الجرد الفوري» removed everything under its table ([ADR 0052](adr/0052-instant-inventory-page-2026-11-24.md)), and the unused guide text in `inventory_copy.dart` went with it. No waiting term is on «الجرد الفوري» any more. Each one still has lines on «الحسابات» and the forms it opens (`trader_screen.dart`, `inventory_forms.dart`, `inventory_copy.dart`), in the debts screens, or in the sale sheet, so none moved to the banned list; section 1.2 lists where each stands.

| Rejected term | Where the app shows it today | The owner's word | Source | State |
| --- | --- | --- | --- | --- |
| «مشغولات» | Nowhere. One wire constant stays in `daily_ledger/data/daily_ledger_codec.dart`: the server sends it as the label of jewelry stock rows and older builds expect it. The parser checks the read against it and no screen prints it. | The item's name. A row with a karat and no item name reads «عيار 21». Headings and lists say «أصناف» (see 1.1). | FB-003; validation record, «M1, part 4»; developer's decisions of 2026-11-18 | **Replaced.** Banned as the stem «مشغول», with that one line allowed. |
| «الصيانة» | Nowhere. | «المرمات»; one is «مرمة». | [ADR 0044](adr/0044-owner-answers-2026-11-10.md) C-D7; old app side menu «المرمات» | **Replaced.** Banned as «صيانة». |
| «ملليجرام» and any milligram figure | Nowhere. | Grams with two decimals: «1.83 جرام». | FB-002; [ADR 0050](adr/0050-two-decimal-weights.md); `AGENTS.md` | **Replaced.** Banned in its spellings (ملليجرام، مليجرام، ميليجرام، ملجم). |
| Decimal-places hints: «منازل», «منزلتين», «ثلاث خانات», «ثلاثة أرقام عشرية» | Nowhere. | No hint. The field takes two decimals and says nothing about it. | FB-002; ADR 0050; `AGENTS.md` | **Replaced.** Banned: «منازل», «منزلة», «منزلتين», «ثلاث خانات», and the word «عشري» in any form. «عشرين» (twenty) and «خانات» alone (the ledger's six summary tiles) are left alone. |
| A third decimal printed by code: `toStringAsFixed(3)`, `decimalPlaces: 3`, a three-digit pad before «جرام» | Nowhere. | `displayGrams` and the other formatters in `app/lib/src/theme/amount_format.dart`. | ADR 0050 | **Replaced.** Banned in `app/lib`. |
| A zone name beside a time: «توقيت الخادم», «توقيت المتجر», «التوقيت العالمي», «الوقت العالمي», «توقيت شرق أوروبا» | Nowhere. One admin test line asserts that «التوقيت العالمي» is absent; that line is allowed. | The ordinary clock: twelve hours with ص/م, no seconds, no zone. | FB-001; plan 2.2; validation record, «M1, part 1» | **Replaced.** Banned as those phrases, and as the formatter options that print them: `timeZoneName`, `hourCycle`, `hour12: false`. |
| «UTC» | Nowhere on a screen. It stays in code as a zone id (`'UTC'`, `tz.UTC`) and in comments. | Nothing; the time alone. | FB-001; validation record, «M1, part 1» | **Replaced.** Banned where «UTC» or «GMT» is on a line of Arabic text that is not a comment. Limit: a label built with no Arabic on its line is not caught; `shop_clock_test.dart` and the admin `subscriptionFormat.test.ts` check the formatters' output. |
| «التجار والأمانات» (page name) | Nowhere. Renamed on 2026-11-18 in 3 lines: the «المزيد» link (`shell/shop_workspace.dart`), the page title (`inventory/presentation/trader_screen.dart`), the action group on «الجرد الفوري» (`inventory_screen.dart`). | «الحسابات» | Old app: side menu «حسابات», page «الحسابات»; requirements: «صفحة الحسابات (الابونيهات)»; handoff step 4 | **Replaced** (step 4). Banned as the phrase. |
| «الديون» (page name) | Nowhere. Renamed on 2026-11-18 in 19 lines in 8 files: the page title and its back links (`debts/presentation/debt_screen.dart`), the «المزيد» link, «مواعيد الديون» (page and reminder channel name, `debt_notification_port.dart`; the channel id `debt_reminders_v1` is unchanged), the pending-request lines («متابعة طلب الديون», «تم حفظ طلب الديون»), ledger banners («افتح الديون من المزيد للتحقق منه.»), account-gate messages («افتح الديون لمراجعة المستحقات.»), two debt messages and one line of the customer-delete review. | «النوتة» | Old app side menu and page «النوتة»; requirements: «صفحة النوتة»; handoff step 4 | **Replaced** (step 4). Banned with the article («الديون», «بالديون», «للديون»). «دين» and «ديون» as plain nouns («كشف حساب دين», «لا توجد ديون في هذا العرض.», «يوجد طلب ديون محفوظ.») are not matched and stay (since 2026-12-07 the pending line reads «توجد عملية في النوتة لم يتأكد حفظها…», see [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md)); whether he says «حساب» there, as the old page does («اضافة حساب»), is a question for the «النوتة» page review (section 2, question 7). |
| «العطل» | Nowhere. Renamed on 2026-11-18 in 4 lines of `repairs/presentation/repair_screen.dart`: the field label, the search hint, the review line and the detail line. | «متطلبات التصليح» | Old app repair card; plan M2; handoff step 4 | **Replaced** (step 4). Banned as the word «العطل»; «معطلة» is not it. |
| «وصف القطعة» | Nowhere. The intake field and its review line («القطعة: …») now say «المنتج» and «المنتج: …»; the search hint lists «المنتج». | «المنتج» | Old app repair card («المنتج :»). The plan and the handoff wrote «اسم الصنف»; the requirements do not name the field. The developer chose «المنتج» on 2026-11-18 after both were shown. | **Replaced** (step 4). Banned as the phrase. Which of the two he says is asked in section 2, question 8. |
| «الحيازة» in repairs | Nowhere in `repairs/`. On 2026-11-18: «تبقى القطعة في الحيازة.» dropped from the status confirmation (it now reads «لا يتغير المخزون القابل للبيع ولا النقد.»); «تزيد الحيازة بهذا الوزن مرة واحدة.» and «الحيازة قائمة» / «الحيازة مُحررة» removed (the weight is on the line above; the status already says whether the piece is in the shop); «تحرير الحيازة: …» on the handover review now reads «الوزن: …»; the cancel text reads «يلغي السجل النشط ويرجع القطعة للعميل ولا تُحصّل أجرة.» | No word; these lines go. The handover weight keeps the ordinary label «الوزن», the developer's choice of 2026-11-18. The old page says «ملحوظة: العمليات التي تتم بالصفحة ليس لها علاقة بجرد المحل»; it was not added (section 2, question 9). | Plan M2 («no «الحيازة» wording»); handoff step 4; old app repair page | **Replaced in repairs** (step 4). Banned in `app/lib/src/features/repairs/` only; elsewhere the next row waits. |
| «باقي أرقام الدفتر» | Nowhere. On 2026-11-18 the whole block under «الأرقام والمخزون» left «المزيد»: the heading, the remaining ledger figures, the karat choice, and the «المخزون والكسر» sheet. `ledger_more_balances.dart` is deleted. The other summary figures can still be chosen for the six tiles of «الدفتر اليومي» and show under «المزيد من الملخص» in its dated view; the karat choice stays in the ledger's summary settings; stock and scrap are on «الجرد الفوري». The «المخزون والكسر» sheet has no entry point now. | Nothing; «المزيد» lists pages and settings only. | Plan M2; handoff step 4 | **Replaced** (step 4). Banned as the phrase. |
| «حيازة» outside repairs | 5 lines: the filter chip «الحيازة» on «الجرد الفوري», «ما زال في الحيازة» on the trader screen and its PDF, and two lines of guide text in `inventory_copy.dart` that no screen uses since the guides were removed | Not recorded. | Plan, section 1, point 3; plan M3 (custody classes leave the page) | Waiting on the «الجرد الفوري» and «الحسابات» page reviews. In repairs it is banned (row above). |
| «أمانة» (as custody) | 33 lines in 9 files. Inventory: «أمانة تاجر», «أمانة التجار الحالية», «نقل ملكية الأمانة», «إيصال الأمانة», «ملك تاجر — أمانة». Traders: «استلام أمانة», the PDF footer. Debts: review lines such as «الأثر على النقد والذهب والمخزون والأمانة والفواتير: صفر» and «الأمانة: …». | Not recorded. The requirements speak of «وزنة التجار (الأبونيهات)» and «حساب التاجر». | Plan, section 1, point 3; requirements, «صفحة الجرد الفوري» and «صفحة الحسابات» | Waiting on the «الجرد الفوري», «الحسابات» and «النوتة» page reviews. Matched as the words «أمانة» and «أمانات» with any attached particle («والأمانة»). «بأمان» (safely, in the linked return screen) is not matched. |
| «كشف أمانة», «كشف أمانة محاسبي» | 4 lines: the button on the trader screen, the title of its PDF, and two status messages («أُعد كشف الأمانة من الأرقام المؤكدة.») | Not recorded. The requirement is «إمكانية طبع كل تاجر pdf». | Plan, section 1, point 3 | Waiting on the «الحسابات» page review. |
| «بانتظار الاعتراف» and «اعتراف» | 14 lines in 4 files: «مملوك بانتظار الاعتراف», «اعتراف بكمية معلقة», «اعتراف جزئي أو كامل», «سبب الاعتراف» on the inventory page and forms; «اعتراف بالمخزون» in a trader's activity | Not recorded. For a trader's weight the requirements give «لم تتم إضافتها للمخزون», «تمت إضافتها للمخزون» and «تمت إضافتها يدويًا». That these replace «بانتظار الاعتراف» is an inference, not his statement. | Plan, section 1, point 3; requirements, «صفحة الحسابات» | Waiting on the «الجرد الفوري» and «الحسابات» page reviews. |
| «متاح للبيع» | 7 lines in 3 files: the stock class label, the figure «المتاح للبيع», «فوري إلى المتاح للبيع», and the review line of «إضافة مخزون»: «يزيد المتاح للبيع: 5.25 جرام عيار 21.» | Not recorded. | Handoff step 3 | Waiting on the «الجرد الفوري» page review. He will meet the review line first: «إضافة مخزون» is today the only way to enter the gold a shop starts with (handoff, question 1). |
| «دفعات» | 15 lines in 3 files, all on the inventory page and forms: «الدفعات», «بحث في الدفعات», «تصفية الدفعات», «المزيد من الدفعات», «بيع دفعة محددة», «حركة الدفعة» | Nothing; the lot list leaves the page. He read «تصفية الدفعات» as settling payments (FB-010). | Plan 2.3, FB-010; plan M3 | Waiting on the «الجرد الفوري» page review. Matched as the words «دفعة» and «دفعات»; «الدفع», «طرق الدفع» and «مدفوع» are not matched. |
| «عملة», «عملات» (for coins) | 6 lines in 3 files, all in the coin catalog of the inventory forms and page: «نوع العملة», «نوع عملة», «هوية العملة 3», «— عملة 3». The six plain labels were swapped on 2026-11-18: the category name in debts, inventory, the invoice and the weekly report, and two list nouns, all now «جنيهات». | «جنيهات» | Old app: the table row and the type list «جنيهات، سبائك، كسر»; requirements: «قسم الجنيهات», «صنف سبائك او جنيهات»; ADR 0044 C-D2 and C-D8 («مخزون الجنيهات»); handoff step 3; the developer's word of 2026-11-18 for the six swaps | Waiting on the «الجرد الفوري» page review for the catalog lines: «نوع العملة» has no plain swap, and the requirements call these «أصناف الجنيهات» (ربع جنيه، نصف جنيه، جنيه). The word is banned once they are gone. |
| «فئة سبيكة اسمية» and «اسمي» | 21 lines in 4 files: «فئة السبيكة الاسمية», «الوزن الاسمي بالجرام», «بدون وزن اسمي», «بدون هوية اسمية», «الأوزان الاسمية» in the purchase sheet, and «— اسمي 10.00» in stock rows | Not recorded. The requirements say «تخصيص قسم للسبائك مع الأوزان وعدد كل وزن» and list «أصناف السبائك» by weight (0.25 جرام … 100 جرام). | Handoff step 3; requirements, «صفحة الجرد الفوري»; «صفحة الدفتر اليومي» | Waiting on the «الجرد الفوري» page review. A ban on «اسمي» would also catch «اسمي» meaning “my name”; no screen says that today. |
| «توقيت» | 3 lines. Two reminder messages on the debts page (`debts/presentation/debt_native_screen.dart`): «الوقت غير موجود أو ملتبس بسبب التوقيت الصيفي. اختر وقتًا آخر.» and «تغير الرصيد أو الموعد أو توقيت المحل. أعد القراءة والمراجعة.». One admin hint under a broadcast's start time (`admin/src/broadcasts/copy.ts`): «بتوقيت جهازك، خلال 90 يومًا.» | Not recorded for these. What he rejected is the zone name printed beside a time, and that is replaced (the row «توقيت الخادم» above). He writes «التوقيت» himself for the time of day («التوقيت الساعه كام»). | FB-001; handoff step 3; requirements, «صفحة الدفتر اليومي» | Waiting. The reminder messages go with the «النوتة» page review (handoff, section 6). The admin hint waits on the developer. A ban on the bare word would forbid his own use of it, so only the zone labels are banned. |
| «مؤرشفة», «أرشفة المرمة» (repairs) | 10 lines in `repairs/presentation/repair_copy.dart` and `repair_screen.dart`: the stage «أرشفة المرمة», the button «أرشفة السجل», the filter «المؤرشفة» | Proposed, not confirmed: «مسح» with a confirmation, as in the old app. The requirement is «إظهار Dialog عند الاستلام أو المسح». | FB-019; handoff, question 5 | Waiting on the owner. Not in the guard: customers, debts and payment methods also archive, so the word cannot be banned; only a rule limited to the repairs folder could. |
| «إضافة صف» (FB-004) | Not in the source and not on the emulator. On 2026-11-18 (step 4) «صنف جديد», «إضافة مخزون» and the «الكتالوج» block of «الجرد الفوري» were opened and read. He saw it after pressing «إضافة صنف» on the opening form, which is removed. The only «صف» in those flows is the list line «المعروض 1 منتجات. لا يوجد مؤشر لصف أقدم.» under the catalog and in «إضافة مخزون» (the source also has «توجد صفوف أقدم…» there and on the trader screen). Since 2026-12-07 these read «…، وهي كل القائمة.» and «توجد أقدم منها لم تُعرض.» ([the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md)). | Not established. | Plan 2.3; handoff step 4 | Open. Nothing changed and nothing banned, because what he rejected there is not established. Section 2, question 12. |

### 1.2 Where the waiting terms stand after 2026-11-24

| Term | Lines left in `app/lib` | Where | Waits on |
| --- | --- | --- | --- |
| «حيازة» | 2 | «ما زال في الحيازة» on «الحسابات» and its PDF | «الحسابات» page review |
| «أمانة» | 16 in inventory, 7 in debts | Stock-class labels and notes of the trader forms («أمانة تاجر», «ملك تاجر — أمانة»), the trader PDF, the debt review lines | «الحسابات» and «النوتة» page reviews |
| «كشف أمانة» | 4 | The statement button, PDF title and messages on «الحسابات» | «الحسابات» page review |
| «اعتراف» | 9 | «استلام ذهب» (its «الاعتراف» choice), «اعتراف جزئي أو كامل», the trader activity label | «الحسابات» page review |
| «متاح للبيع» | 5 | Stock-class label and review notes of the trader forms | «الحسابات» page review |
| «دفعة» | 2 | The lot field of the manual-link and gold-settlement forms | «الحسابات» page review |
| «عملة» | 2 | «نوع العملة» in «استلام ذهب», a lot label in the trader forms | «الحسابات» page review |
| «اسمي» | 7 | «فئة السبيكة الاسمية» in «استلام ذهب»; «الأوزان الاسمية» in the sale and purchase sheet | «الحسابات» page review; the «الدفتر اليومي» sheet |

«استلام ذهب» and «شراء مقابل ذهب» moved from «الجرد الفوري» to «الحسابات» on 2026-11-24 with their wording unchanged, which is why those lines are still here.

The new page uses these words, all from the old app or the requirements: «إضافة أو تعديل وزنة», «إضافة أو حذف صنف», «إضافة أو تعديل نقدية», «اختيار العملية», «اختيار النوع», «اسم الصنف», «الوزن», «الكمية», «تنبيهات», «لم تتم إضافتها للمخزون». From his answers of 2026-11-25 ([ADR 0053](adr/0053-owner-answers-2026-11-25.md)): the alert line «وزنة <التاجر> لم تضاف إلى المخزون», the button «إضافة إلى المخزون» on the trader's account, and the card «الوزنة الأصلية 21»; «الوزن (اختياري)» is gone because a coin item's weight is required. The form behind «إضافة إلى المخزون» ([ADR 0054](adr/0054-trader-weight-by-item.md)) uses «اختيار النوع», «الوزن» and «الكمية» from his weight form; «وزنة <التاجر>», «صنف آخر», «يتبقى من الوزنة» and «يُسجَّل لحساب <التاجر>» are the developer's words and wait for his review of «الحسابات». Chosen by the developer and listed for the owner in [the questions of 2026-11-24](operations/owner-questions-2026-11-24.ar.md): «أصناف» as a type beside «سبائك» and «جنيهات», «اختيار الصنف», «الوزن (اختياري)», «لا توجد تنبيهات.».

From his answers of 2026-11-27 ([ADR 0056](adr/0056-owner-answers-2026-11-27.md)). His words: «تخطي» and «إلغاء» on the message before a day closes with a balance below zero, and «بالسالب» for such a balance (C6); «تسديد» for paying a trader (C4, and «سددتله» in C7); «الكسر» and «النقدية» as two of the three places he pays from. He says «المشغولات» for the third in speech; the form says «الأصناف», as every list does since FB-003. The developer's words, waiting for his review of the screens: the message's title «يوجد رصيد بالسالب» and its line «اضغط «تخطي» لتقفيل اليومية وهذه الأرصدة كما هي، أو «إلغاء» للرجوع وتعديلها.»; «أرصدة بالسالب تبقى كما هي لليوم التالي» on the review; on the payment page «تسديد التاجر», «حساب <التاجر>» (the old page says «حسابات» and «اضافة حساب»), «وزنة عيار 21: …» and «نقدية: …» for what he is owed, «يتبقى له بعد التسديد», «وزنة <التاجر> 21 بعد التسديد» (after his card «وزنة التجار 21») and «نقدية <التاجر> بعد التسديد»; «تسديد تاجر» in «سجل العمليات». «صنف آخر» and «عيارات أخرى» come from the forms he already has. «الحسابات» itself still waits for his page review, and its older terms stay as section 1.2 lists them.

For the grants of C5 (ADR 0056 decisions 4 and 5): «تعديل أو مسح العمليات» is his phrase «التعديل أو المسح للعمليات» made a grant; the owner's pages keep the names the app already gives them in «المزيد» («تقفيل اليومية» and «فريق عد التقفيل» shown together as «تقفيل اليومية وفريق عد التقفيل», «الموظفون والصلاحيات», «بيانات المتجر», «لوجو المحل», «وسائل الدفع», «مظهر الفاتورة», «رسالة الفاتورة», «الرسائل», «تواصل مع الدعم»), and the subscription is «تجديد الاشتراك», as its banner says. The developer's words, waiting for his review: «(أنت)» after a partner's own name in the staff list, «الصلاحيات التي ليست عندك، و«الموظفون والصلاحيات»، يغيّرها صاحب المحل فقط.», «لا يمكنك إعطاء أو سحب صلاحية ليست عندك، ولا «الموظفون والصلاحيات».» and, on «بيانات المتجر» for a partner, «اسم صاحب الحساب ورقم الهاتف يغيّرهم صاحب المحل فقط.»

From his notes of 2026-11-30 ([ADR 0057](adr/0057-owner-feedback-2026-11-30.md)). His words: «تم تسجيله في جروب الواتساب» and «لم يتم تسجيله في جروب الواتساب» on the customer card, and «جروب الواتساب» for the place that lists those customers (N3, N5); «الفاتورة» as the name of the invoice file (N3); «كسر عيار ٢٤» and «كسر الـ ٢١» for a bought bar or coin he does not add to «السبايك» or «الجنيهات» (N2). Chosen for him, not his words: «إرسال رسالة الفاتورة على واتساب» on the second button of the invoice dialog, built from the page name «رسالة الفاتورة»; «المستند الأصلي» as the file name of the fixed original document.

From his notes supplied on 2026-12-07 ([ADR 0058](adr/0058-owner-feedback-2026-12-07.md), M1). His words: «العدد» and «الوزن» for the two rows of boxes of the closing count (A4); «أونصة» for the bar of 31.10 grams, which the list names «31.10 جرام» like every other bar (A10). Chosen for him, not his words: «جارٍ قراءة أصناف المحل…», «تعذر قراءة أصناف السبائك. تحقق من الاتصال ثم أعد المحاولة.» (or «الجنيهات») and «إعادة المحاولة» in the bar and coin picker; on the purchase sheet «إضافة إلى مخزون الجنيهات» (or «السبائك»), «ما لا تضع عليه علامة يُحسب كسر عيار 21» (24 for bars) and «تأكيد», after his «أعمل تشيك ده عاوز يتضاف ولا لأ» (A9).
From the same notes, M2 (ADR 0058 decision 8). Chosen for him, not his words, after his «بيقولي في حاول مجدداً» (A3): «تعذر تحديث الدفتر», «المعروض آخر ما أكده الخادم. تُعاد المحاولة تلقائيًا.» (since 2026-12-07 «المعروض آخر ما تم حفظه. تُعاد المحاولة تلقائيًا.», [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md)) and «إعادة المحاولة» on the ledger when a background read fails.
From the same notes, M3 (ADR 0058 decisions 10 to 15). His words: «تخطي وتقفيل اليوم» for closing without a count (B7); «يوجد عيار 14 و22» for the switch that adds the second table (A5). Chosen for him, not his words: «تقفيل اليوم بدون عدّ؟» and «تبقى الأرصدة كما هي.» when he skips; «الوزن يُقبل بفرق 0.05 جرام فوق أو تحت، والعدد والنقدية بلا فرق.» after his «يفرق 5 مللي فوق و5 مللي تحت» (A4); «عدّ الموظفين», «إرسال نموذج العد», «إلغاء النموذج» and «مراجعة عدّه» on «تقفيل اليومية», and «نموذج عدّ التقفيل», «صاحب المحل أرسل لك نموذج عدّ التقفيل» and «فتح نموذج العد» on the employee's phone, after his «تشيك بوكس … يظهرله في الموبايل الجدول ده» (A7).

From the same notes, M4 (ADR 0058 decisions 16 and 17). His words: «كسر» as a tile of the sale (B1); «الأصناف اللي موجودة عندي» for the shop's own bar items in «تحويل كسر إلى مخزون» (A1). Chosen for him, not his words: «كسر عيار N» as the name of a scrap line in a sale; «يتبقى من الكسر» for what the move leaves; «تغيير الأصناف أو العدد»; «تغيرت أصناف المتجر. اختر الأصناف من جديد.» when an item changed; «تغير اليوم منذ المراجعة. راجع التحويل مرة أخرى.» when the day moved on.

From the same notes, M7 ([ADR 0060](adr/0060-admin-dates-email-places.md)), the admin panel. His words: «تاريخ البدء» and «تاريخ الانتهاء»; «الإيميل»; «محافظة» and «الدول». Chosen for him, not his words: «تعديل تاريخ البدء وتاريخ الانتهاء», «مدة الاشتراك», «سبب التعديل», «حفظ التاريخين», «تم تعديل تاريخي الاشتراك.»; «البريد الإلكتروني» and «الهاتف والبريد والموقع»; «المتاجر حسب المكان», «دول أخرى» and «غير محدد».

From the same notes, M8 ([ADR 0059](adr/0059-account-deletion-and-reset.md)), deleting and resetting an account. His words: «مسح الحساب» and «تصفير الحساب» (A2.1); «موافقة» from the panel (A2.2); «الباسورد» for the admin's password (B5). Chosen for him, not his words: «ما الذي يحدث», «فهمت أن المسح نهائي ولا يمكن التراجع عنه.», «فهمت أن التصفير لا يمكن التراجع عنه.», «إرسال طلب المسح», «إرسال طلب التصفير», «الطلب بانتظار موافقة الإدارة», «جارٍ تنفيذ الطلب», «إلغاء الطلب», «رفضت الإدارة طلب …» with «السبب: …», «تم تصفير الحساب في …»; in the panel «طلبات مسح الحسابات وتصفيرها», «رفض», «سبب الرفض», «مسح الحساب وتصفيره», «كلمة مرور حسابك في لوحة الإدارة», «مسح الحساب نهائياً», «إكمال حذف الملفات», «إكمال التنفيذ» and the log family «مسح الحسابات وتصفيرها».

From the same notes, M6 (ADR 0058 decision 19). His words: «التفاصيل», what the line under each entry of «سجل العمليات» gives. Chosen for him, not his words: «كان:» and «وصار:» for an edit; «من … إلى …» for a transfer and for scrap into stock; «مخزون», «كسر» and «نقدية» for the opening balances; «قُفلت اليومية دون عدّ؛ بقيت الأرصدة كما هي» for a skipped count; «، و N أخرى» after four items; «جم» after a weight.

From the same notes, M5 (ADR 0058 decision 18). His words: «أهلاً {اسم العميل}، يسعدنا التعامل مع {اسم المحل}، وشكراً لتعاملكم معنا.» as the default message; «اسم العميل» and «اسم المحل» as the two fields («اسم المتجر» becomes «اسم المحل»). Chosen for him, not his words: «أهلاً بحضرتك،» when there is no customer name (from the plan); «إدراج حقل» and «حقول أخرى» on the message page.

### 1.1 Chosen for him and not yet confirmed

These words replaced a rejected term. They are the developer's choices of 2026-11-18, not the owner's words (handoff, question 7, and question 4).

| Word shown | Where | Chosen by | To confirm |
| --- | --- | --- | --- |
| «أصناف» | Headings and choice lists where «مشغولات» stood: the «الفئة» list, the inventory filter, the sold and bought weight sheets, the ledger stock groups, the weekly report | Developer, 2026-11-18, after «الأصناف حسب العيار» on the inventory page | His word for jewelry as a group. |
| «اجمالي الوزنة 21» | A card on «الجرد الفوري» | Developer, 2026-11-18; the old app's label | His wording. «وزن الأصناف» was on a figure strip that no screen showed; it was removed on 2026-11-24. |
| «عيار 21» for a row with no item name | Stock effect lines, the unnamed day count, trader totals | Developer, 2026-11-18; the old app's «عيار 18» and «عيار 21» figures mean jewelry | That a bare karat reads as jewelry to him. |
| «التقارير» as its own tab beside «التحليلات» | Bottom bar and «المزيد» | Earlier design | Proposal: reports move inside «الدفاتر» and «التحليلات» keeps the charts (FB-020, FB-024). |
| «لم يفتح صاحب المحل الدفتر بعد.» | Staff, before the owner has opened the shop | [ADR 0049](adr/0049-ledger-opens-without-opening-form.md) | Shown to him with the first build. |
| «المنتج» for the repair item field | «استلام قطعة», its review, the repairs search hint | Developer, 2026-11-18, from the old repair card, over the handoff's «اسم الصنف» | Section 2, question 8. |
| «الوزن: …» on the repair handover review | Where «تحرير الحيازة: …» stood | Developer, 2026-11-18 | The same label the repair detail and intake review already use. |
| «طلب النوتة», «مواعيد النوتة» | The pending-request lines («متابعة طلب النوتة», «تم حفظ طلب النوتة») and the reminders page and phone notification channel | Assistant, 2026-11-18, as the plain swap of «الديون» to «النوتة» | His wording for a saved request and for reminders inside «النوتة». Since 2026-12-07 the pending lines say «متابعة النوتة», «عملية في النوتة بانتظار تأكيد الحفظ» and «تم الحفظ في النوتة» ([the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md)); «مواعيد النوتة» is unchanged. |

### 1.3 Plain words for the state of an operation (2026-12-07)

Chosen by the developer's instruction of 2026-12-07 («friendly, everyday Arabic in every process»), not the owner's words, and waiting for his review with the next build. They replace every system word («الخادم», «المفتاح», «الطلب» in the technical sense, «الجلسة», «المسودة», «مهلة», «معرّف», «محرف», «المراجعة المحفوظة», «للقراءة فقط» and others) in the app and the admin panel. The full list, the table of every changed text and what was kept are in [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); `app/test/system_words_guard_test.dart` and `admin/src/systemWords.test.ts` keep the system words out.

| State | Words |
| --- | --- |
| saved | «تم الحفظ.», «تم حفظ <الشيء>.» |
| in progress | «جارٍ <الفعل>…» |
| waiting for confirmation | «<الشيء> بانتظار تأكيد الحفظ», «محفوظ على هذا الجهاز», «متابعة <الشيء>», «إكمال الحفظ» |
| not confirmed | «لم نتأكد من الحفظ. أعد المحاولة دون تغيير البيانات؛ لن تُسجَّل مرتين.» |
| failed | «تعذر <الفعل>. … تحقق من الاتصال ثم أعد المحاولة.» |
| refused | «لم تُقبل <العملية>.», «البيانات تختلف عن المحاولة السابقة.» |
| another one pending | «توجد عملية أخرى بانتظار التأكيد. أكملها … أولاً.» |
| signed out | «انتهى تسجيل الدخول. سجّل الدخول مجددًا.» |
| subscription ended | «للعرض فقط» |
| the phone | «الهاتف», «إعدادات الهاتف» (for «النظام») |
| admin panel | «كود المتجر» (for «معرّف المتجر») |

Lines above that quoted a text this pass changed carry a dated note: the M2 refresh notice, the «الديون» row, the «إضافة صف» row, the «طلب النوتة» row, questions 10 and 12, and the rows of section 3.2 it replaced.

## 2. The open rows as questions for the owner

Drafts by the assistant, for the developer to edit and send. Nothing was sent. Each stands for a row above; the page-review rows are better asked on that page's sheet than one by one.

1. «أصناف» and the two figures: «بعد ما شيلنا كلمة "مشغولات"، العناوين بقى مكتوب فيها "أصناف"، وفي الجرد "وزن الأصناف" و"اجمالي الوزنة 21". دي الكلمات اللي تحبها ولا ليها اسم تاني عندك؟»
2. «أمانة» and «كشف أمانة»: «البضاعة اللي في المحل وهي بتاعة تاجر، بتسميها إيه؟ والورقة اللي بتتطبع بحساب التاجر تحب يتكتب فوقها إيه؟»
3. «بانتظار الاعتراف»: «وزنة التاجر اللي اتسجلت ولسه ما دخلتش المخزون: نكتب عليها "لم تتم إضافتها للمخزون" و"تمت إضافتها للمخزون" زي ما في المتطلبات؟»
4. «متاح للبيع»: «لما تضيف وزنة للمخزون، المراجعة بتقول "يزيد المتاح للبيع". تحب تتكتب إزاي؟»
5. «فئة سبيكة اسمية»: «وزن السبيكة المكتوب عليها (5 جرام، 10 جرام…) بتسميه إيه؟ "أصناف السبائك" زي ما في المتطلبات؟»
6. Repairs archive (handoff, question 5): «في المرمات، نشيل "أرشفة" ونخليها "مسح" برسالة تأكيد زي الأبلكيشن القديم؟»
7. «دين» inside «النوتة»: «جوه النوتة، نقول "حساب" زي القديم ("اضافة حساب") بدل كلمة "دين"؟»
8. The repair item field (step 4, 2026-11-18): «في المرمات، الخانة اللي بتكتب فيها القطعة سميناها "المنتج" زي الأبلكيشن القديم. ولا تحب "اسم الصنف"؟»
9. The repairs note and the stock lines (step 4, 2026-11-18): «الأبلكيشن القديم كان كاتب تحت المرمات: "العمليات التي تتم بالصفحة ليس لها علاقة بجرد المحل". تحب نرجّعها؟ ولو رجعت، نشيل سطر "المخزون القابل للبيع: 0" اللي في مراجعة الاستلام والتسليم؟»
10. «النوتة» in messages (step 4, 2026-11-18): «الرسايل بقت تقول "متابعة طلب النوتة" و"مواعيد النوتة". كده مفهومة ولا تحب تتقال بشكل تاني؟» (Since 2026-12-07 the app says «متابعة النوتة» and «تم الحفظ في النوتة»; ask about those.)
11. Reports and «الدفاتر»: the handoff's question 4 (move «التقارير» inside «الدفاتر», keep «التحليلات» for charts). Not done in step 4; still his decision.
12. «إضافة صف» (FB-004, step 4, 2026-11-18): «كلمة "إضافة صف" مش لاقيينها في الأبلكيشن، والشاشة اللي ظهرت فيها (الأرصدة الافتتاحية) اتشالت. لو شفتها تاني ابعتلنا صورة. وهل تقصد السطر اللي تحت الكتالوج: "لا يوجد مؤشر لصف أقدم"؟» (Since 2026-12-07 that line reads «…، وهي كل القائمة.»; drop the last sentence if this is sent.)

The handoff's own open questions (starting cash and gold, التحييفات, «الكسر», reports against analytics, which page first) stay in its section 3.

## 3. Proposed rows: the assistant's findings, not the owner's

Found on 2026-11-18 by reading every Arabic string in `app/lib` and comparing names with the old app and the requirements. The owner has not rejected any of these. Nothing here is banned or changed. Each needs the developer's word, and most need the owner's, before it moves to section 1.

### 3.1 A word of his exists and the app says something else

| The app says | Lines in `app/lib` | Example | His documents and old app say | Note |
| --- | --- | --- | --- | --- |
| «النقد» | 71 in 32 files | «تعذر… لا يتغير النقد أو الذهب», «وسيلة النقد», «أرصدة النقد والمخزون» | «النقدية»: «اجمالي النقدية» (old app), «النقدية المتاحة», «نقدية الانستا» (requirements) | The app also says «النقدية» in 20 lines. |
| «المتجر» | 53 in 26 files (and 30 lines of the admin) | «بيانات المتجر», «صاحب المتجر», «إعدادات المتجر», «انتهت صلاحية الجلسة. أعد الدخول للمتجر.» | «المحل»: «اسم المحل», «صاحب المحل», «جرد المحل» | The app mixes both: «لوجو المحل» beside «بيانات المتجر». |
| «المصروفات», «مصروف» | 19 in 11 files | The ledger tile «المصروفات», the quick action «مصروف», «وصف المصروف» | «المصاريف اليومية» (old app button), «إضافة مصاريف» (requirements). The requirements say «إضافة المصروفات» once, in the staff permissions. | |
| «وسيلة الدفع», «وسائل الدفع», «وسيلة النقد», «وسيلة القبض» | 37 in 17 files | The «المزيد» link «وسائل الدفع», the sale field «وسيلة الدفع» | «طريقة الدفع» (old sale form), «إضافة طريقة دفع اخري» (requirements) | The app says «طريقة الدفع» / «طرق الدفع» in 8 lines. |
| «استلام قطعة» | 1 | The button that adds a repair | «اضافة مرمة» (old app) | |
| «جرام محيف عيار 21», «عرض الذهب بمحيف عيار» | 2 | The ledger's gold tiles | «وزن متحيفة», «التحييفات» (requirements) | The form of the word differs: «محيف» against «متحيفة». |
| «يوم العمل» | 37 in 16 files | «يوم العمل 18 نوفمبر 2026», «يوم العمل مغلق. افتح اليوم قبل إضافة عملية.» | «اليومية»: «تقفيل اليومية», «إغلاق اليومية», «فتح دفتر جديد» | |
| «الطرف», «اسم الطرف» | 10 in 5 files | The debt form field «الطرف», the statement PDF line | «اسم العميل» (old repair card), «اضافة حساب» (old «النوتة»), «عميل او محل» (requirements) | |
| «الفئة», «فئة», «فئات سبائك» | 20 in 7 files | The «الفئة» list in the inventory forms, «تحويل فئة بنفس العيار», «الفئة: كسر» | «اختيار النوع» (old weight form); «الصنف» everywhere else | |

### 3.2 Words from the data model or from software, with no word of his recorded

| The app says | Lines in `app/lib` | Example | Note |
| --- | --- | --- | --- |
| «الخادم» | 50 in 25 files (and 5 in the admin) | «بانتظار تأكيد الخادم», «رفض الخادم الطلب», «لم يصل رد الخادم» | His requirement: a clear message that the operation succeeded or failed and why, «خصوصًا ضعف الإنترنت». **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |
| «المفتاح» (the retry key) | 5 | «لم يؤكد الخادم المرتجع. أعد المحاولة بالمفتاح نفسه.», «يحتفظ بالمفتاح والموعد الأصليين.» | Not «مفتاح الدولة», the dial code. **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |
| «الجلسة» | 25 in 20 files | «انتهت الجلسة. سجّل الدخول مرة أخرى.» | **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |
| «للقراءة فقط», «قراءة فقط» | 23 in 18 files | «الاشتراك منتهٍ. العرض للقراءة فقط.», «منتهي - للقراءة فقط» | The state of an expired subscription. **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |
| «المستحق», «مستحقات الذهب», «التزام الذهب» | 45 and 14 | «سداد مستحق شراء», «وزن الذهب المستحق بالجرام», «عيار الالتزام» | Money or gold the shop still owes for a purchase or to a trader. Belongs with «الحسابات» and «النوتة». |
| «مملوك», «ملكية», «نقل الملكية» | 27 in 11 files | «نقل ملكية الأمانة», «العملية تجعل رصيداً مملوكاً سالباً.» | Same model as «أمانة» and «بانتظار الاعتراف». |
| «الكتالوج», «هوية» | 13 and 7 | «بحث في هوية الكتالوج», «منتج في الكتالوج», «هوية السبيكة 12», «هوية الدين» | Internal identifiers on a screen and in the debt statement PDF. The plan removes the catalog block in M3. |
| «أمر مخزون», «أوامر» | 2 | «أكملها من الدفتر قبل أي أمر مخزون.», «هذا النموذج للقراءة ولا يرسل أوامر.» | **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |
| «اللقطة», «لقطة محاسبية» | 9 in 6 files | «وقت اللقطة» in reports and the statement PDF | |
| «مساهمة» | 10 in 3 files | «مساهمة صافي المبيعات», «مساهمة المباع بالجرام» in reports | |
| «تسلسل», «مرجع», «رقم عملية المصدر» | 13 | «تسلسل العملية» in «سجل العمليات», «مرجع العملية الأصلية» | |
| «الأثر», «بلا قيد», «القيد الأصلي» | 11 | «الأثر على النقد والذهب والمخزون والأمانة والفواتير: صفر», «سداد بلا قيد» | Accounting phrasing in the debts reviews. |
| «رصيد افتتاحي مجمّع», «رصيد سابق مجمّع» | 5 | Lot rows and the lot picker | The inventory grid already shows «رصيد افتتاحي (بدون صنف)». |
| «محرف», «محارف» | 10 in 3 files | «الحد الأقصى للنص ٤٠٠ محرف و٨ فواصل أسطر.» | The everyday word is «حرف». **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |
| «نسخة موسومة» | 14 in 1 file | `InvoiceCopyPanel` | The panel has no entry point in the app (handoff, section 6). |
| «لوجو» beside «الشعار» | 36 and 20 | «لوجو المحل», «تعذر حفظ الشعار.» | One thing, two words. Which he says is not recorded. |
| Technical wording of the debt reminders | — | «اكتملت مطابقة طلبات الجهاز مع النظام.», «ساعة الجهاز تختلف عن وقت الخادم.», «وقت غير موجود أو ملتبس بعد تغيير التاريخ أو المنطقة الزمنية.» | Already noted in the handoff, section 6; goes with the «النوتة» page. «وقت الخادم» and «المنطقة الزمنية» are why those two phrases are not in the clock ban. **Replaced on 2026-12-07** by [the copy pass of 2026-12-07](operations/arabic-copy-pass-2026-12-07.md); banned by `app/test/system_words_guard_test.dart`. |

### 3.3 Page names against the old app

| Old app | The app today | State |
| --- | --- | --- |
| «الدفتر اليومي» | «الدفتر اليومي» (tab label «الدفتر») | Same. |
| «جرد فوري» | «الجرد الفوري» | The requirements say «الجرد الفوري». |
| «حسابات» / «الحسابات» | «الحسابات» | Done in step 4 (section 1). |
| «المرمات» | «المرمات» | Done (ADR 0044). |
| «تحليلات» | «التحليلات», and a separate «التقارير» | Open (1.1). |
| «الدفاتر» | «الدفاتر» | Same. |
| «النوتة» | «النوتة» | Done in step 4 (section 1). |
| «اضافة موظف» | «الموظفون والصلاحيات» | The requirements say «صفحة إضافة الموظفين والصلاحيات». |
| — | «بيانات العملاء», «سجل العمليات», «فريق عد التقفيل», «المساعدة», «تواصل مع الدعم» | New pages from the requirements. «فريق عد التقفيل» is our name; he describes it as «يبعتها لموظف للتمام علي عدد الأصناف و تمام النقدية». |

## 4. Adding a term

1. Add or update its row here, with the source of his word.
2. If it is still on a screen, add it to `_waiting` in the guard with what it waits on.
3. When its last line is gone, the guard fails and names it. Move it to `_banned` with a one-line reason, and mark the row Replaced.
4. A line that must keep a banned term (a value the server contract requires) goes in `_allowed` with the file and the whole line. Never allow a whole file.
5. If a word is rejected in one sense only, match that sense (see «أمانة», «الديون», «UTC») and say here how. If it cannot be matched precisely, leave it out of the guard and say so, as for the repairs archive.
