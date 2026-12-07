# Owner notes supplied on 2026-12-07: plan

Status: M0 to M8 built on 2026-12-07 ([validation](owner-feedback-2026-12-07-validation.md); ADRs [0058](../adr/0058-owner-feedback-2026-12-07.md), [0059](../adr/0059-account-deletion-and-reset.md), [0060](../adr/0060-admin-dates-email-places.md)); M0's results change A10, B6, M1, M2 and M4 as marked below. Nine migrations and one Edge Function are on development. The work was committed and pushed on 2026-12-07 on `owner-feedback-2026-11-17` (`b61c46d`) and merged into `main` the same day, which published the admin panel; a release APK was built from that commit for the owner (validation, «Merge, publication and build») and not yet sent, the acceptance walkthrough ran the debug app on the emulator against development on 2026-12-07 (validation, «Acceptance walkthrough»; the employee, panel and registration parts are blocked on sign-ins), and the owner has not seen any of it. Every decision of section 4 and every question of section 5 was **answered by the developer on 2026-12-07** (recorded under each; these are the developer's answers, not the owner's words).
Date: 2026-12-07
Source: nineteen owner voice notes in two batches (A1 to A10 and B1 to B9) and one screenshot, supplied by the developer with Arabic transcripts, English translations and a prepared checklist. The audio was not heard. Every row below is read from the Arabic transcript, which is kept word for word in the appendix; the prepared checklist was used only as an index, and where it differs from the Arabic the Arabic wins (section 2).
Rules that apply: `AGENTS.md`, [the owner glossary](../owner-glossary.md), and the working rules recorded with the notes of 2026-11-17: build only what he asked, in his words, and record each reading as a reading.

## 1. What was checked before writing this

Each note was checked against the code on `owner-feedback-2026-11-17` at `f4a8fee` and against the owner's own rows on the development project `xchapwvmvoefriqcxtvn`, read only.

**When the notes were made.** The owner registered two new shops on 5 and 6 December, each with a new email, and worked in them for about two and a half hours each: stock entered item by item, purchases, sales, a scrap sale, one scrap-to-stock move, and on the 6th a close and a new day. The notes describe exactly that session, so they are treated as notes of 5 and 6 December. The screenshot's file name is dated 2026-11-17 and shows the fault fixed on 2026-11-18 (`cb318d8`); see B-shot in section 3.

**Evidence found in his rows.**

| Note | What his rows show |
| --- | --- |
| A10 | On 5 December his purchase of bars was saved with the names of the app's ready list («سبيكة ربع جرام» … «سبيكة أونصة»). That list has no 50 and no 100. His shop held «50.00 جرام» and «100.00 جرام» twenty-four minutes earlier. On 6 December the same form saved his shop's names («31.10 جرام», «20.00 جرام» …). So on the 5th the form was showing the ready list instead of his items. |
| A1 | On 5 December he bought 50.00 g of scrap 24 and one minute later moved it to stock as «سبائك», 50.00 g, 1 piece. The form asked for a weight and a count and nothing else. |
| A9 | His coin purchases hold three lines each (ربع، نصف، جنيه), so each one showed three question sheets in a row. |
| B7 | On 6 December he closed the day and opened a new one fifty-seven minutes later. A close needs every count to equal the book exactly. His older shop has had one work day open since 17 November. |
| B3 | Forty of his audit entries are «إضافة مخزون». The entry stores only the operation's id, so the line he reads says the sequence number and the date and nothing about the item, the weight or the count. |
| B6 | During the five minutes between registering the shop of 6 December and redeeming its code, the app called the shop-profile read nine times and was refused each time (HTTP 400). Not yet tied to the message he saw. |
| A2 | Shops store a country and a governorate, but the governorate is written in three different forms (`EG-GZ`, `EG:giza`, free text). |

## 2. Where the Arabic differs from the prepared checklist

| Point | Prepared checklist | The Arabic |
| --- | --- | --- |
| A4 tolerance | «Unclear: 0.05 g or 0.005 g?» | He says «5 مللي» and gives the numbers: 1.10 accepts 1.05 and 1.15. Weights are typed with two decimals (ADR 0050), so 0.005 cannot even be typed. It is ±0.05 g. Not a question. |
| A2 email | «App profile, admin panel, or both?» | He says it inside the list of admin-panel requests, between the dates and the insights. It is the admin panel. |
| A7 | «Remove permanent closing access from employee roles» | An employee already never holds «تقفيل اليومية» (ADR 0056, guard 5). What is new is choosing a regular employee by a tick on the closing page. |
| B7 | «Needs clarification: option A or option B?» | He is asking us how it behaves. It is a question to answer, not a rule to choose. The answer is in section 3, B7. |
| B8 | «Invoice #1 created» text in the shared message | The line is on the invoice PDF, under the thanks line: «نسخة رقم 1 · أُنشئت …». |
| B9 | «Block Arabic digits» and «convert the comma» as one rule | Three separate faults with three different causes (section 3, B9). |
| B8 message | «Add a customizable template» | The page and the fields already exist («رسالة الفاتورة», «إدراج حقل متغير»). What is missing is his wording as the default and fields that read as fields. |
| A10 list | 0.25, 0.5, 1, 2.5, 5, 10, 20, 30, ounce, 50, 100 | He says «20 و30 وأونصة». Neither of his two shops has a 30; both have 31.10. See question 1. |
| B3 | Only the audit trail and the double press | He also says a figure was wrong in his first test («كان في رقم حسابات مش مظبوط»). That is a fault report with no number attached. See M0 and question 5. |

## 3. Note by note

State: **fault** = the app does something wrong and the cause is known; **look** = a fault whose cause must be reproduced first; **build** = he asks for a change; **answer** = he asks a question; **none** = nothing to do.

### Batch A

**A1. «تحويل الكسر إلى مخزون», scrap 24 to bars: build.**
His words: he sees only «السبائك» with the weight in grams and the count; «المفروض يظهرلي الأصناف اللي موجودة عندي»; 100 grams «في اتنين في الـ 50».
Now: `scrap_to_stock_screen.dart` offers one tile «سبائك», then a typed weight and a typed count, and sends the name «سبائك». The server then guesses the item from the weight of one piece (ADR 0052 decision 11).
Plan: choosing «سبائك» opens the same item-and-count picker the sale uses, filled with the shop's bar items. He picks items and counts; the weight is the count times the item's weight and is not typed (ADR 0053 decision 5). The page shows the scrap 24 balance and what is left after the move. Several items in one move need one atomic command: a new `post_scrap_to_stock_v2` that takes lines, one operation, one idempotency key. The old command stays for older builds.
Reading: «جنيهات» from scrap 21 gets the same picker. He spoke of bars; the tile, the fault and the rule of ADR 0053 are the same for coins.

**A2. Account deletion, account reset, and four admin-panel requests: build.**
His words: «مسح الحساب مش موجود»; «ريستارت للحساب إن هو يتصفر كل حاجة مش موجود»; «ياخد موافقة من الأدمن بانل … يا إما يتصفر يا إما يتمسح»; in the panel «الحاجتين دول عاوزهم برضو»; «أعمل تعديل لتاريخ البدء وتاريخ الانتهاء»; «الإيميل عاوزه يبان»; «كام واحد في كل محافظة … ولو بره مصر يظهرلي الدول بس».
Now: none of the six exists. The panel shows the phone, the country and the governorate behind a reveal button and keeps the email hidden by decision (ADR 0032). The overview has no place figures.
Plan, six pieces:
1. *Request from the app.* In «المزيد», the owner (never a partner or an employee) opens «مسح الحساب» or «تصفير الحساب», reads what will go, and confirms. The app records a request; nothing is removed. The page then shows «الطلب بانتظار موافقة الإدارة» with the time, and «إلغاء الطلب».
2. *Approval in the panel.* A list of pending requests with the shop, the kind and the time. «موافقة» asks for the admin's password and then runs it; «رفض» asks for a reason the owner sees.
3. *The same two actions started from the panel*, on a shop's page, with the same password step (also B5).
4. *Subscription dates.* On the shop's page, «تعديل تاريخ البدء وتاريخ الانتهاء» with two dates and a required reason. It writes the shop's subscription period directly, records the old and new dates with the admin and the server's time, and the app follows at its next sync. End before start is refused.
5. *Email.* Shown with the phone behind the existing reveal button, under the same permission, and each reveal is recorded as today. ADR 0032 is amended.
6. *Place figures.* A block on the overview: Egypt by governorate with a count each, then the other countries with a count each. The governorate forms are first brought to the one list the app already has; a shop whose place cannot be matched is counted under «غير محدد» and never dropped.
What executing means is in M8. Both actions are destructive and cross the append-only rule of the financial tables, so they need the developer's decisions 1 to 3 in section 4.

**A3. «صفحة الدفتر بتقفل لوحدها … حاول مجدداً»: look, with a strong lead.**
Now, read from the code and not yet reproduced: the ledger reads itself again every minute, on return to the app and at midnight. When one of those reads fails, `_readLedger` answers `OpeningFailed`, the page leaves the ledger, and what is left is one red line, «تعذر إتمام العملية. حاول مجددًا.», over an empty page. That is his «حاول مجدداً». The minute timer skips a page in that state, so it never comes back by itself. A read that fails once in a long session is ordinary on a phone; the page should not go away for it.
Plan: reproduce in a test first (an open ledger, then one read that throws). Then: a failed background read keeps the last ledger on screen, shows one small line «تعذر التحديث. تُعاد المحاولة تلقائيًا.» and retries by itself; only the first read of a session may show the full failure state. Check the sign-in token renewal in the same pass, since an expired token is the other way a read fails after a long stay. Writes stay as they are: nothing is ever shown as saved from stale data.

**A4. Closing: which field is the weight, and a scale difference of ±0.05: fault and build.**
His words: «مش باين إيه اللي بتاع العدد وإيه بتاع الوزن»; 1.10 accepts 1.05 and 1.15, «تتعمله تمام بس متتغيرش من الجرد».
Now: with «إدخال الأوزان» on, each item gets a second row of boxes under the count boxes with no word on either row. A typed weight must equal the book to the hundredth.
Plan: each row is named at its start, «العدد» and «الوزن»; the weight box carries «جم». A typed weight is accepted when it is within 0.05 g of the book weight, above or below; the day closes and no balance moves, so the book keeps 1.10. The close records what he typed beside the book figure.
Readings: the difference is taken per item and karat, because his example is one item («وزن الخواتم»); and it applies to every weight typed in the count, scrap included, because his reason is the scale. Counts of pieces and cash stay exact.

**A5. Closing: karats 14 and 22: build.**
His words: «يدوس في يوجد عيار 14 و22 ويظهرله جدول تاني لكن ما يزحمش الدنيا».
Now: a karat column appears only when the book holds stock in it, so 14 and 22 are usually not there at all.
Plan: the main table is 18 and 21. Under it, a switch «يوجد عيار 14 و22»; on, a second table with the same items and those two karats. Off, nothing of 14 or 22 is counted.
Reading: when the book holds stock in 14 or 22 and the switch is off, the count cannot match. For the owner the refusal names the reason and the switch; the counting employee is told nothing about balances, as today.

**A6. Closing: bars and coins by item: fault.**
His words: «المفروض يظهر الأنواع اللي أنا مدخلها … عشان يدخل الأعداد بتاعتها».
Now: two rows, «جنيهات» and «سبائك», one count each.
Plan: one row per active bar item and per active coin item of the shop, his own included, each with its count. The count is compared item by item, which needs the book by item on the server (the item table already has it). A deleted item with no stock is not listed (ADR 0053 decision 10). More than fifty items are read in full here.

**A7. Closing: tick an employee and he gets the count form: build.**
His words: on the closing page «يظهر أسماء الموظفين … تشيك بوكس … أحمد يظهرله في الموبايل الجدول ده»; not a standing permission, «ممكن يقفل يومية ويبوظ الدنيا»; «الرسالة دي تتوجه من صاحب المحل».
Now: counting is given only to separate «فريق عد التقفيل» accounts, created on their own page, for four hours (ADR 0023). A regular employee cannot be given a count.
Plan: «تقفيل اليومية» lists the shop's employees with a tick each and a button «إرسال نموذج العد». A ticked employee's app shows the count form at its next sync, within a minute, and a notice on his ledger. He types what he counted and sends it; he sees no balance. The task ends when he sends it, when the owner unticks him, when the day changes, or after the existing four hours. The owner sees each sent count on the same page and confirms the close himself.
Readings: the employee's count comes back to the owner to confirm, as `AGENTS.md` requires and as his worry about a wrong close asks; several employees may be ticked at once and each sends his own count; «رسالة» is the form appearing in the app, since the app has no push service. The «فريق عد التقفيل» accounts stay as they are until he says otherwise (question 3).
Needs: decision 4 in section 4, because `AGENTS.md` and ADR 0023 keep count tasks apart from employees.

**A8.** Greeting. None.

**A9. Purchase: three sheets in a row for three coins: fault.**
His words: «تظهرلي رسالة واحدة وأعمل تشيك ده عاوز يتضاف ولا لأ».
Now: `_chooseCategory` asks «هل تريد إضافتها لمخزون الجنيهات؟» once per line, and the sheet does not say which line.
Plan: one sheet after the picker, titled «إضافة إلى مخزون الجنيهات» (or «السبائك»), listing every line by its name and count («ربع جنيه × 2») with a tick each, all ticked. A ticked line stays a coin or a bar; an unticked line becomes «كسر عيار 21» or «كسر عيار 24» with its karat locked (ADR 0057 decision 1). One line says the unticked ones go to scrap and at which karat. One button, «تأكيد».

**A10. Purchase and sale: his bar items, and the base items up to 100: fault and build.**
Now: see the evidence in section 1. When the shop's items cannot be read, the form silently shows the ready list, whose names and weights are not his. The base items seeded for every shop stop at 1.00 g (ADR 0053 decision 7).
Plan:
1. The sale and purchase picker never shows a list that is not the shop's. If the items cannot be read it says so with «إعادة المحاولة». The items are read again each time the picker opens, so an item added a minute ago is there. The ready list leaves these two forms.
2. Every shop, existing and new, gets the base bar items he lists, added once; an item he deleted stays deleted (the rule of ADR 0053 decision 7). The list: 0.25, 0.50, 1.00, 2.50, 5.00, 10.00, 20.00, 31.10 («أونصة»), 50.00, 100.00, named as the form names them. The 30 waits for question 1.
3. The picker lists items from the lightest to the heaviest. Today it is newest first.
Settled in M0: not an older build; the phone added his bar items through a command that exists only from the build of 25 November. The picker showed the ready list because the bar and coin reads had failed or had not finished when it opened. M0 also found that the edit of an operation, the exchange after a partial return and the ledger's fallback branch open the form with no item reader at all, so they always show the ready list; M1 covers them too.

### Batch B

**B1. Sale: «كسر»: build.**
His words: «لو في خيار الكسر يتضاف عادي ويخصم من الكسر، زيه زي بيع الكسر من الإجراءات السريعة. بس هيكون لعميل عادي».
Now: the sale picker has no «كسر», and the server refuses a scrap line in a sale by an explicit rule.
Plan: «كسر» is a tile in the sale picker. A scrap line takes a karat and a weight, no count, and its price as «بيع كسر» takes it. It is deducted from the scrap of that karat, below zero allowed (ADR 0051). It is printed on the invoice as «كسر عيار 21». One sale may mix items and scrap. Server: the sale accepts a scrap line in the post command, in edit and delete, and in a customer return, which puts the weight back in scrap.
Compatibility to check first: whether an installed older build can still read a day that holds such a sale. If it cannot, the line is sent to those builds in a form they read, the pattern of ADR 0051.
«بيع كسر» in «إجراءات سريعة» stays (ADR 0056 decision 7).

**B2.** Closing remark. None.

**B3. «سجل العمليات» says too little; a second press must not repeat a sale: build and check.**
1. *The audit trail.* Each entry gains a second line with what was done, built on the server from the operation itself: for an addition or a deduction the item, the karat, the weight and the count («سلاسل عيار 21 · 24.75 جم · 3 قطع»); for cash the method and the amount; for a sale, a purchase or a return its lines and total; for scrap the karat and the weight; for a transfer both methods and the amount; for an edit, what it was and what it became; for a close, whether it was counted or skipped. Weights with two decimals, money in pounds, no phone numbers. Delivered as a new read (`…_v2`), so installed builds keep the old one.
2. *The second press.* Every confirm button already disables itself while a request is in flight and sends an idempotency key, so the server answers a repeat with the first result. This is not taken on trust: M2 lists every confirm button in the app, and each gets a test that presses twice and counts one request and one operation.
3. *The wrong figure.* See M0 and question 5.

**B4. Leaving the app right after pressing: check.**
Now: a financial command is written to the device before it is sent. When the reply is lost the app asks the server for the fate of that key and shows «التحقق من الحالة» instead of guessing.
Plan: the same list as B3.2. For each screen, a test that the request is sent, the app is closed before the reply, and on the next launch the operation is shown once as saved or as still pending, never twice and never lost. One run on the emulator for the sale: press, kill the app, reopen.

**B5. Admin panel: delete a shop, with the password: build.** Piece 3 of A2. «يتشال من الأبلكيشن كله».

**B6. Registered with an old email, then «البيانات مش موجودة»: look.**
His words: «نفس المشكلة اللي بعتهالك مرة قبل كده، ما اتحلتش غير لما عملت إيميل جديد».
Known: registration reserves a user id, creates the sign-in, then the shop. The app has no text «البيانات مش موجودة»; the nearest are the shop-load failures. The nine refused profile reads of section 1 happened on a registration that then worked.
Plan: reproduce on development, in order, with made-up emails: an email whose registration was left half-way; an email that already owns a shop; an email of a shop that was removed; an email that belongs to an admin-panel account. For each, record what the app shows after the code. Fix what fails, with a regression test at the registration function and a hosted check. Removing a shop (M8) must leave its email free to register again, and that case is tested there.
Needs question 6: which email and what the screen said.
M0: the old email is the one of the shop of the screenshot. On 5 December he signed in to it at 15:42 UTC, redeemed a code at 15:48, the shop never got its opening, and at 15:50 he registered a new shop with a new email. The text he saw is in no record. Lead: «بيانات المحل غير متاحة» in the ledger's `accessDenied` phase, which is never read again; M2 makes it read again. Question 6 now asks only for the screen.

**B7. «لو ما قفلتش اليومية وفتحت تاني يوم هلاقي إيه؟», and closing without the count: answer and build.**
*Answer.* The work day stays open until he closes it. The next morning he finds the same ledger with yesterday's operations still listed, and what he records is added to that same day; the header shows today's date (ADR 0057 decision 2). Nothing closes or resets by itself (his decision of 2026-10-21, ADR 0023). After «تقفيل اليومية» he presses «فتح يوم جديد». This goes in the reply to him, section 8.
*Build.* On «تقفيل اليومية», a button «تخطي وتقفيل اليوم» beside «مراجعة العد». It asks once, «تقفيل اليوم بدون عدّ؟ تبقى الأرصدة كما هي.», then closes the day. No count is compared, no balance moves, the next day opens with the same figures. Who: the owner, or a partner holding «تقفيل اليومية». The close is recorded as closed without a count, with who and when.
Server: a new close command, shared with A4, A5 and A6 (M3). The older close commands stay for older builds.

**B8. The invoice and its message: build.**
1. *Remove the weight box.* The invoice PDF has a box «إجمالي الوزن» with a line per karat. It goes, in every invoice style. The box beside it takes the freed width.
2. *Remove the last line.* «نسخة رقم 1 · أُنشئت …» under the thanks line goes. The copy's number and time are still stored.
3. *The default message* becomes his: «أهلاً {اسم العميل}، يسعدنا التعامل مع {اسم المحل}، وشكراً لتعاملكم معنا.» With no customer name it opens «أهلاً بحضرتك،».
4. *The fields read as fields.* On «رسالة الفاتورة» the two he names, «اسم العميل» and «اسم المحل», come first as buttons, and a field already in the text is shown by its Arabic name, not as `{customer_name}`. The stored text keeps its form, so saved messages and the server check are untouched. A preview under the editor shows the message with a sample customer.
Reading: the shop's contact lines stay where they are; he named the weight box and the copy line.
The default text lives in the app only (`message_template.dart`); no server change is needed for it.

**B9. The number keyboard: three faults.**
1. *A count accepts a point.* The count formatter lets «5.» through and refuses only the digit after it. Fix: a count accepts digits and nothing else; a point or a comma is not written.
2. *The comma of a Libyan keypad.* In a weight, a Latin comma is not read as the decimal point, so the key does nothing and he cannot type a fraction. In a cash field the comma is the thousands mark, so a typed comma is read as grouping. Fix: in a weight, a typed comma (`,` or `،`) is written as a point. In a cash field, a comma he types is a point; the grouping commas are the ones the field writes itself.
3. *English digits.* The shared formatter already turns Arabic digits into English ones, so a field where he saw Arabic digits is most likely one without it. Which field is not known yet: the app has twenty-two fields with a number keyboard and twenty-three with another keyboard (phone, text), and M1 lists each with the formatter it carries. Fix: one count input and one weight input used by every number field; a test that fails when a number field in `app/lib` has neither. Whether an Arabic digit is turned into an English one or refused is decision 5.

**B-shot. The screenshot.** «تم تأكيد الأرصدة الافتتاحية — تعذر تحديث الدفتر بعد التأكيد.» in the shop of the screenshot. This is the fault of 2026-11-17, fixed in `cb318d8`; that form no longer exists. To do: confirm with the developer that it is the old picture, and open that shop on the current build once (M0).

## 4. Decisions the developer must take before the work starts

| # | Decision | Recommendation |
| --- | --- | --- |
| 1 | **Deleting a shop removes financial and audit records** that `AGENTS.md` makes uneditable. | Allow it only through one server path, run only by a platform admin after the password step, recorded in the platform audit with the shop's name, counts of what went and the request it answered. Amend `AGENTS.md` in the same change. New ADR. |
| 2 | **What «تصفير» keeps.** His words are «يتصفر كل حاجة». | Keeps: the shop, its owner and staff sign-ins, the subscription, shop data, logo, payment methods, invoice appearance and message, and his item names. Removes: every operation, balance, stock line, scrap, cash, customer, note, repair, trader account, «النوتة» entry and report. The audit of the shop is removed with them, and the platform audit keeps the reset. Ask him (question 2); build nothing of M8 before he answers. |
| 3 | **The password step in the panel.** | Checked on the server at the moment of the action, by an Edge Function that verifies the admin's own password and then acts with server credentials. A check in the browser alone is not a control. Media of the shop in R2 is deleted by the same function. |
| 4 | **A regular employee may be given a count** (A7). `AGENTS.md` and ADR 0023 keep count tasks for separate accounts. | Allow it: the same task, the same limits, given to an employee by the owner or a partner holding «تقفيل اليومية». Amend `AGENTS.md` and ADR 0023. |
| 5 | **An Arabic digit in a number field** (B9.3). He says «لو اتعمل عربي ما يرضاش يكتب»; today it is written as an English digit. | Keep turning it into the English digit. What he asks for is that the field holds English digits, and it then does, without a dead keyboard for someone whose phone types Arabic digits. Say so in the reply; if he insists on refusal it is a one-line change. **Taken on 2026-12-07 as the developer's call, pending the user: keep converting** (ADR 0058 decision 3). |
| 6 | **The email in the panel** reverses ADR 0032. | Behind the existing reveal and permission, recorded per reveal. |
| 7 | **Size and order.** This is the largest round so far: three new server contracts (close, scrap in a sale, account removal), two client-wide passes (number input, confirm buttons) and admin work. | Deliver in the order of section 6, one build per milestone group, each with its validation note. Do not send one build with everything. |

**Answered by the developer on 2026-12-07:** decisions 1 to 6 are approved as recommended, including the amendments of `AGENTS.md`, ADR 0023 and ADR 0032. Decision 5 stands as taken (keep converting).

## 5. Questions for the owner

Only what changes what is built. The Arabic wording is in section 8.

**Answered by the developer on 2026-12-07** (not the owner's words), in place of asking him:

1. The «30» is the ounce (31.10). No 30 g item is added. Recorded as a reading.
2. «تصفير الحساب» makes the shop as if newly registered and keeps its personal data: decision 2 as written.
3. The «فريق عد التقفيل» accounts stay; they still send their count for review.
4. The ticked employee's count closes the day. A count that matches within the tolerance closes it at once on the server, with the employee recorded as the one who counted and the owner or partner who gave the task as the one who authorised it. A count that does not match closes nothing and goes to the owner for review; the employee never sees a book figure. One day's task, no standing permission.
5. Closed; nothing is asked. He named no figure, M0 found nothing inconsistent, and M6's detail is what he asked for.
6. The owner says «البيانات مش موجودة» is the fault he sent before: the card «تم تأكيد الأرصدة الافتتاحية / تعذر تحديث الدفتر بعد التأكيد.» over an empty ledger in the shop of the screenshot, which M0 found has no opening on the server. Before M8, every path that draws that card is listed and checked for whether it can appear when the server never confirmed the opening (validation note, Q6). Done 2026-12-07: two shops carry that name; the card was in the one whose opening the server confirmed on 2026-11-17, and cannot be drawn in the Latin-named shop, which never sent an opening. The one path that could draw it without a server opening (a stored acknowledgement after a reset) now asks the server and drops the record on `absent`.

The draft reply of section 8 keeps questions 1 to 6 for reference only; none of them is sent.

1. The bar of 30: is there one, or is it the ounce (31.10)? Until he answers the base list has no 30.
2. «تصفير الحساب»: what stays? (decision 2 gives the proposal.)
3. «فريق عد التقفيل» accounts: keep them beside the tick on the closing page, or remove them?
4. The employee's count: it comes back to him to confirm the close. Is that what he wants, or should the employee's count close the day?
5. The figure that was wrong in his first test: which one, what did it show and what did he expect?
6. The old email: which one, and a picture of the message. (M0: the email is known, the shop of the screenshot; only the screen and its words are still needed.)

Not asked, taken as readings and recorded as such in the ADR: the ±0.05 per item and for scrap too (A4); the switch for 14 and 22 starting off (A5); the same picker for coins from scrap (A1); the contact lines staying on the invoice (B8); dates editable for any shop (A2.4).

## 6. Milestones

Each milestone runs the gates of `AGENTS.md` for what it touches, deploys its migrations and functions to development under the standing authorization, runs its hosted check as one batch that rolls back, and adds its part to `owner-feedback-2026-12-07-validation.md`. Installed builds keep working: reads and commands they call keep their shape, and new behaviour goes to new versions (ADR 0044 C-D1). Screens are reviewed in Arabic RTL, light and dark, at 320, 390 and 1440 px and at a 130 % font. Tests are written first and must fail before the change.

**M0. Reproduce and record. No product code.**
- Ask which build was on the phone on 5 December.
- Reproduce A3 in a controller test and on the emulator (leave the ledger open, cut the network for one refresh).
- Reproduce A10: the picker with a failed read of the items.
- Reproduce B6 with the four email cases.
- B3.3: rebuild the figures of his shop of 5 December from its operations and compare them with what «الجرد الفوري» and the ledger show; list every difference. Read only.
- Check B1's compatibility question: an older build reading a sale that holds a scrap line.
- Open the shop of the screenshot on the current build.
Done when each has a written result in the validation note.
Done 2026-12-07: every item has its result in the validation note. The emulator runs of A3 and of the screenshot's shop were not made; A3's moves to M2, where it checks the fix, and the shop cannot be opened without its owner's password.

**M1. Entry faults. Client, plus one seed migration.** B9 (three faults), A9, A10, A4 labels.
- From M0: the picker never shows a list while the shop's items are still being read, and the three paths that open the trade form without an item reader (edit of an operation, exchange after a partial return, the ledger's fallback branch) get it.
- Tests: the count input refuses «.», «,», «،»; the weight input writes a typed comma as a point; the cash input reads a typed comma as a point and still groups thousands; Arabic digits; the guard over every number field. A purchase of three coins shows one sheet, and each tick decides its own line. The picker with a failed read shows the failure and never the ready list; an item added and the picker reopened shows the item. The seed: once per shop, a deleted item stays deleted, a new shop gets the list.
- Done when the three keypad cases and the purchase of quarter, half and pound are seen on the emulator.
Done 2026-12-07 in tests, captures and on development (migration hosted as `20261207071020`); decisions in ADR 0058, 1 to 7; results in [the validation note](owner-feedback-2026-12-07-validation.md#m1-entry-faults). Not seen on the emulator: reaching the forms needs a sign-in to a test shop, and no test account is kept in the repository. Found while building, not his words: the form's own «المزيد من الأوزان الاسمية» became redundant once the picker reads every page, and is removed.

**M2. The ledger stays up; one press, one operation.** A3, B3.2, B4.
- From M0: `accessDenied` is treated like `failed`: both read again on the next sync and when the shop becomes active (the lead of B6). The failing test is `app/test/ledger_survives_failed_refresh_test.dart`.
- The list of confirm buttons, from the code: sale, purchase, customer return (linked and partial), scrap sale, expense, cash transfer, scrap to stock, edit and delete of an operation, purchase payment, close, open day, the three forms of «الجرد الفوري», the trader forms and «تسديد», repairs, «النوتة», notes, customer changes, staff forms, invoice appearance and message, subscription code.
- Done when every button on the list has the two tests of B3.2 and B4, and the ledger survives a failed refresh in the test and on the emulator.
Done 2026-12-07 in tests and captures, with no server change; decisions in ADR 0058, 8 and 9; the button list with its tests in [the validation note](owner-feedback-2026-12-07-validation.md#m2-the-ledger-stays-up-one-press-one-operation). The held-reply double-press test of invoice appearance, open at the end of M2, was added during M3; the member account and the subscription code keep nothing on the device and rely on the server for B4. Not seen on the emulator, for the reason of M1.

**M3. «تقفيل اليومية».** A4 tolerance, A5, A6, B7 skip, A7.
- Server, one new close contract: observations by item for bars and coins; a weight within 0.05 g accepted and stored; `skip_count`; count tasks for an employee. Atomic, day-locked, version-checked and idempotent like the present close. The audit records the counter, the confirmer, a skipped count and each accepted difference.
- Hosted checks: his example (1.10 against 1.05, 1.15, 1.04 and 1.16); a count of bars by item that is right in total and wrong by item is refused; 14 and 22 on and off; a skipped close moves nothing and the next day opens with the same balances; an employee given a count sees no balance, cannot close, and loses the form on each of the four endings; a partner without the page is refused; the older close commands answer as before.
- Order inside: labels and tolerance, then 14/22, then items, then skip, then the employee tick (after decision 4 and questions 3 and 4).

Done 2026-12-07: deployed to development and checked there in rolled-back batches; decisions in ADR 0058, 10 to 15; results in [the validation note](owner-feedback-2026-12-07-validation.md#m3-تقفيل-اليومية). Not seen on a phone or the emulator, for the reason of M1.

**M4. Sale and stock.** B1, A1.
- Server: scrap lines in a sale (post, edit, delete, return, invoice, reports, ledger read); `post_scrap_to_stock_v2` with lines.
- From M0: ledger reads of installed builds already accept such a sale. Their edit and return paths do not, so the older edit, delete and return commands keep refusing a sale that holds scrap.
- Hosted checks: a sale of an item and scrap together moves each balance once; scrap below zero; edit and delete put it back; a return; an older build's read. Scrap to stock: 100 g into two of 50, into 50 and five of 10, more than the scrap holds, a retry with the same key.

Done 2026-12-07: deployed to development and checked there in rolled-back batches; decisions in ADR 0058, 16 and 17; results in [the validation note](owner-feedback-2026-12-07-validation.md#m4-sale-and-stock). Installed builds' delete and linked return of such a sale were found to work, so only their edit is refused. Not seen on a phone or the emulator, for the reason of M1.

**M5. Invoice and message.** B8.
- Tests: the PDF of every style without the box and the line; the glyph test of ADR 0057 still passes; the default message with and without a customer name; a saved custom message is unchanged; the editor shows Arabic field names and stores the same text.
- Captures of the invoice at phone size, as on 2026-12-01.

Done 2026-12-07 in the app only, with no server change; decision in ADR 0058, 18; results in [the validation note](owner-feedback-2026-12-07-validation.md#m5-invoice-and-message). Also fixed: a name with digits lost its space on the invoice. Not seen on a phone.

**M6. «سجل العمليات» detail.** B3.1.
- Hosted checks for every kind of entry against a known operation; no phone number or free text copied; an employee still sees only his own.

Done 2026-12-07 in the app and on development (a new read, `list_shop_audit_trail_v2`; v1 unchanged); decision in ADR 0058, 19; results in [the validation note](owner-feedback-2026-12-07-validation.md#m6-audit-trail-detail). Also fixed: an opening's line read nothing, because an opening keeps no payload; it is read from its postings. An employee is refused the audit trail, as before. Not seen on a phone.

**M7. Admin panel.** A2 pieces 4, 5, 6.
- Server: the dates command with reason, audit and idempotency; the reveal with the email; the place figures with the governorate forms brought to one list.
- Admin: `npm run lint`, `npx vitest run`, `npx tsc -b`. Screens in Arabic RTL, both themes.
- Hosted checks: a non-admin is refused each; the dates change is seen by the shop's app; a reveal is recorded; counts add up to the number of shops.

Done 2026-12-07 in the admin panel and on development; decisions in [ADR 0060](../adr/0060-admin-dates-email-places.md), which amends ADR 0032; results in [the validation note](owner-feedback-2026-12-07-validation.md#m7-admin-panel). The dates are date fields that keep each date's time of day. The admin frontend is not published.

**M8. Account deletion and reset.** A2 pieces 1 to 3, B5, and B6's re-registration case. Starts only after decisions 1 to 3 and question 2.
- Server: the request table and its commands (create, cancel, approve, reject), one request open per shop; the Edge Function that checks the password and executes; a written list of every table that holds a shop's rows (the schema has about ninety tables, most of them such) with what each action does to it, and a test that fails when a new shop-scoped table is not on the list.
- Deletion removes the shop's rows, its members' sign-ins, its counting accounts and its media in R2, in an order that can be resumed if it stops half-way. Reset follows decision 2.
- Hosted checks on a made-up shop: after deletion nothing with its id remains anywhere and its email registers again; after reset the ledger opens empty, the subscription and settings are as before, and a second shop is untouched; a wrong password does nothing; a partner cannot request; the platform audit holds each action.
- No run against the owner's shops. The first real use is his.

Done 2026-12-07 in the app, the admin panel and on development (migration hosted as `20261207111034`, Edge Function `shop-account-action` version 1); decisions in [ADR 0059](../adr/0059-account-deletion-and-reset.md), with the `AGENTS.md` amendment; results in [the validation note](owner-feedback-2026-12-07-validation.md#m8-account-deletion-and-reset). The hosted batch (`supabase/tests/shop_account_removal_hosted.sql`) ran on two made-up shops after the developer's approval and passed, rolled back. No run touched the owner's shops. Not yet exercised: a real admin password through the Edge Function, and a real R2 deletion.

## 7. Documents

- `docs/adr/0058-owner-feedback-2026-12-07.md`: the decisions of M1 to M6, each with its note and its readings.
- `docs/adr/0059-account-deletion-and-reset.md`: M8, with the `AGENTS.md` amendment.
- `docs/adr/0060-admin-subscription-dates-email-and-places.md`: M7, amending ADR 0032.
- `AGENTS.md`: decisions 1 and 4.
- `docs/owner-glossary.md`: every new label, from his words.
- `docs/operations/owner-feedback-2026-12-07-validation.md`: what was run, per milestone.

## 8. Draft reply to the owner

For the developer to send. Nothing was sent. The six questions below were answered by the developer on 2026-12-07 (section 5), so they need not go to the owner as questions; the two answers under them (the open day, the digits) still stand.

> وعليكم السلام يا فندم، كل النقط وصلت وهتتنفذ نقطة نقطة. فيه كام حاجة محتاج ردك فيها:
> ١. سبيكة الـ 30: فيه سبيكة 30 جرام فعلاً ولا تقصد الأونصة (31.10)؟
> ٢. «تصفير الحساب»: هنمسح العمليات والأرصدة والمخزون والعملاء والنوتة والمرمات والحسابات، ونسيب بيانات المحل واللوجو والاشتراك والموظفين وطرق الدفع وشكل الفاتورة. ده المطلوب ولا فيه حاجة تانية تتساب أو تتمسح؟
> ٣. حسابات «فريق عد التقفيل» اللي موجودة دلوقتي: نسيبها مع اختيار الموظف من صفحة التقفيل ولا نشيلها؟
> ٤. لما الموظف يملا العد ويبعته: يرجعلك تراجعه وتقفل انت، ولا العد بتاعه يقفل اليوم على طول؟
> ٥. الرقم اللي كان مش مظبوط في أول اختبار: أنهي رقم، كان ظاهر كام والمفروض كام؟
> ٦. الإيميل القديم اللي طلعلك معاه «البيانات مش موجودة»: أنهي إيميل، ولو تبعتلي صورة الرسالة.
>
> وبخصوص سؤالك عن اليومية: لو ما قفلتش اليومية، تاني يوم هتلاقي نفس الدفتر بعمليات امبارح وأي عملية جديدة بتتسجل عليه، لحد ما تقفل اليومية وتفتح يوم جديد. مفيش حاجة بتتقفل لوحدها. وهنضيف زرار «تخطي وتقفيل اليوم» عشان تقفل من غير عد.
> وبخصوص الأرقام: لو الكيبورد عربي الرقم هيتكتب إنجليزي تلقائي، والكومة هتتحسب علامة عشرية في الوزن، والعدد مش هيقبل علامة خالص.

## 9. Traceability

Every request in the notes, and where it is handled.

| Note | Request | Section 3 | Milestone | Status |
| --- | --- | --- | --- | --- |
| A1 | Bar items and counts when moving scrap 24 to stock | A1 | M4 | done in M4 (ADR 0058 decision 17); walkthrough: seen on the emulator: pass |
| A2 | Delete account from the app | A2.1 | M8 | done in tests, harness and on development, checked on made-up shops ([ADR 0059](../adr/0059-account-deletion-and-reset.md)); walkthrough: the entry seen on the emulator; sending a request blocked on the user's yes |
| A2 | Reset account from the app | A2.1 | M8 | done in tests, harness and on development, checked on made-up shops ([ADR 0059](../adr/0059-account-deletion-and-reset.md)); walkthrough: the entry and its page seen on the emulator; sending a request blocked on the user's yes |
| A2 | Both need the panel's approval | A2.2 | M8 | done in tests, harness and on development, checked on made-up shops ([ADR 0059](../adr/0059-account-deletion-and-reset.md)); walkthrough: blocked on a platform-admin sign-in and the user's yes to a made-up shop |
| A2 | Both available in the panel | A2.3 | M8 | done in tests, harness and on development, checked on made-up shops ([ADR 0059](../adr/0059-account-deletion-and-reset.md)); walkthrough: blocked on a platform-admin sign-in and the user's yes to a made-up shop |
| A2 | Edit subscription start and end dates | A2.4 | M7 | done in M7 (ADR 0060 decision 1); admin frontend not published; walkthrough: blocked on a platform-admin sign-in |
| A2 | Email visible | A2.5 | M7 | done in M7 (ADR 0060 decision 2, amends ADR 0032); walkthrough: blocked on a platform-admin sign-in |
| A2 | Shops per governorate; countries outside Egypt | A2.6 | M7 | done in M7 (ADR 0060 decision 3); walkthrough: blocked on a platform-admin sign-in |
| A3 | Ledger closes by itself | A3 | M0, M2 | done in M2 (ADR 0058 decision 8); walkthrough: failed on the emulator (a failed shop-list read closed the open shop), fixed and seen |
| A4 | Name the weight and the count fields | A4 | M1 | done in M1 (ADR 0058 d7); walkthrough: seen on the emulator: pass |
| A4 | ±0.05 accepted, book unchanged | A4 | M3 | done in M3 and on development (ADR 0058 d10); walkthrough: seen on the emulator: pass (1.05 and 1.15 accepted, 1.04 and 1.16 refused, book unchanged); ±0.05 is a reading |
| A5 | 14 and 22 behind a switch | A5 | M3 | done in M3 and on development (ADR 0058 d11); walkthrough: seen on the emulator: pass |
| A6 | Bars and coins by item in the count | A6 | M3 | done in M3 and on development (ADR 0058 d12); walkthrough: seen on the emulator: pass |
| A7 | Tick an employee, he gets the form; no standing permission | A7 | M3 | done in M3 and on development (ADR 0058 d15; questions 3 and 4 answered by the developer); walkthrough: the employee's tick seen; his form blocked on his sign-in |
| A9 | One sheet with a tick per coin or bar | A9 | M1 | done in M1 (ADR 0058 d4); walkthrough: seen on the emulator: pass |
| A10 | His bar items in purchase and sale | A10.1 | M0, M1 | done in M1 (ADR 0058 d5); walkthrough: seen on the emulator: pass (purchase, sale, edit, customer return; network slow and cut); weights from the picker lacked decimals: fixed and seen; the exchange after a partial return has no entry in the app |
| A10 | Base bar items up to 100 | A10.2 | M1 | done in M1 and on development, no 30 (ADR 0058 d6; question 1); walkthrough: seen on the emulator: pass; no 30 is a reading |
| B1 | «كسر» in a sale | B1 | M0, M4 | done in M4 (ADR 0058 decision 16); older builds' edit refused, delete and return work; walkthrough: seen on the emulator: pass, with an ordinary customer and its invoice |
| B3 | Audit trail detail | B3.1 | M6 | done in M6 (ADR 0058 decision 19); walkthrough: seen on the emulator: pass |
| B3 | A wrong figure in the first test | B3.3 | M0, M6 | M0 done (nothing stored is wrong); question 5 closed by the developer on 2026-12-07: he named no figure, and the detail he wanted is M6; walkthrough: nothing further to see |
| B3 | Double press | B3.2 | M2 | done in M2 (ADR 0058 decision 9); invoice appearance's test added in M3; walkthrough: seen on the emulator: pass |
| B4 | Leaving the app after pressing | B4 | M2 | done in M2 in tests; walkthrough: seen on the emulator: pass (app killed after confirm; killed while offline, then retried) |
| B5 | Delete a shop from the panel with the password | A2.3 | M8 | done in tests, harness and on development, checked on made-up shops ([ADR 0059](../adr/0059-account-deletion-and-reset.md)); walkthrough: blocked on a platform-admin sign-in and the user's yes to a made-up shop |
| B6 | Old email, «البيانات مش موجودة» | B6 | M0, M8 | M0 done (narrowed); lead fixed in M2 (a refused page reads again); question 6 answered: the card was not in this shop (validation, Q6); M8 frees a deleted shop's email to register again, checked on development; walkthrough: blocked on the user's yes to register a made-up shop |
| B7 | What he finds the next day | B7 | reply | answer drafted in section 8; not sent; walkthrough: seen on the emulator (a day open since 28 November kept its operations until it was closed) |
| B7 | Close without the count | B7 | M3 | done in M3 and on development (ADR 0058 d13); walkthrough: seen on the emulator: pass |
| B8 | Remove the weight box | B8.1 | M5 | done in M5 (ADR 0058 decision 18); walkthrough: seen on the emulator: pass |
| B8 | Remove the copy line | B8.2 | M5 | done in M5 (ADR 0058 decision 18); walkthrough: seen on the emulator: pass |
| B8 | The message wording | B8.3 | M5 | done in M5 (ADR 0058 decision 18); walkthrough: seen on the emulator: pass with a name; the wording without a name is a reading |
| B8 | Fields like Meta | B8.4 | M5 | done in M5 (ADR 0058 decision 18); walkthrough: seen on the emulator: pass |
| B9 | Count refuses point and comma | B9.1 | M1 | done in M1 (ADR 0058 d1); walkthrough: seen on the emulator: pass |
| B9 | English digits | B9.3 | M1 | done in M1 by conversion, the developer's call pending the user (ADR 0058 d3); walkthrough: phone fields kept Arabic digits: fixed and seen; conversion is a reading |
| B9 | The Libyan comma | B9.2 | M1 | done in M1 (ADR 0058 d2); walkthrough: seen on the emulator: pass |
| shot | The old opening fault | B-shot | M0, Q6 | Done: the old fault of 2026-11-18, in the other shop of that name; the one path left without a server opening fixed with a test (validation, Q6); walkthrough: nothing to see beyond A3 |

## 10. Risks

- **A wrong reading of a note.** The audio was not heard. Each reading is marked, and the six questions cover the ones that change what is built.
- **M8 cannot be undone.** A deleted shop is gone. The password step, the request record, the table list with its guard test, and a made-up shop for every check are the protection. No development shop with history is used.
- **The new close contract touches the most sensitive command in the app.** It is a new version beside the old ones, tested against the old hosted files of 2026-11-24 to 2026-11-28, which must still answer `RESULT ok`.
- **Scrap in a sale and older builds.** If an older build cannot read such a day, the owner's own older phones would lose the ledger. M0 settles this before M4 is designed.
- **Two decimals and the tolerance.** The book may hold a third decimal from before ADR 0050; the difference is taken on the stored milligrams, so 0.05 g is exactly 50 mg.
- **A10's cause is not proven.** Two explanations fit his rows. The change removes the silent fallback either way, and M0 records which one it was.

## Appendix: the notes, as transcribed

**A1.** «بص يا هندسة مشكلة كمان اللي هو في جزء تحويل الكسر لمخزون في عيار 24 أنا مثلاً عاوز أحول من الكسر عيار 24 للسبائك، هو مش ظاهرلي غير صنف السبائك تمام دي تمام بس هو المفروض يظهرلي الأنواع اللي أنا عاوز، مثلاً أنا عندي 100 جرام في الكسر، فهو مش ظاهرلي غير عدد غير عدد الوزن بالجرام بس وعدد القطع، المفروض يظهرلي الأصناف اللي موجودة عندي وهزودهم في كذا يعني هيخصم من الكسر الجرامات اللي أنا عاوز أزودها في الأصناف اللي هي بتاعة السبائك هو مش ظاهرلي أصناف السبائك، فأنا مثلاً لو زودت 100 جرام بس عاوز أخليهم في اتنين في الـ 50، هو مش ظاهرلي الكلام ده فاهمني؟ دي برضو نقطة.»

**A2.** «بالنسبة لهندسة في موضوع اللي أنا قلتلك عليه مسح الحساب مش موجود، وإني أعمل ريستارت للحساب إن هو يتصفر كل حاجة مش موجود برضو. دي لازم تتضاف، بس أنا في نقطة إن أنا عاوز مثلاً ياخد موافقة من الأدمن بانل اللي هو إيه يا إما يتصفر يا إما يتمسح. دي عاوزها تتضاف. وبالنسبة للأدمن بانل يا هندسة الحاجتين دول عاوزهم برضو، وعاوز برضو في خاصية مهمة إن أنا أقدر أتحكم في يعني مثلاً هو خلاص الحساب سجل وخد الكود شهر وبتاع، أنا مثلاً عاوز أمدله تلات أيام كمان، فأنا مش هعرف أمدله غير لما ياخد كود كمان، أنا عاوز بقى في خاصية إني أعمل تعديل لتاريخ البدء وتاريخ الانتهاء دي، تمام؟ وفي برضو الإيميل عاوزه يبان، وفي إنسايتس كده يا هندسة أنا عاوز مثلاً كام واحد في كل محافظة يظهرلي مثلاً لو ظهرلي محافظة البحيرة يظهرلي في واحد في محافظة البحيرة ولو ده الكلام ده في مصر ولو بره مصر يظهرلي الدول بس يعني عدد الدول، فاهمني؟»

**A3.** «دلوقتي يا هندسة في حاجة لاحظتها إن في عطل لما أطول شوية في صفحة الدفتر بتقفل لوحدها، يعني هو بيقولي في حاول مجدداً وفي عطل حاجة زي كده. دي حصلتلي كذا مرة، معرفش دي من النت ولا في حاجة في الموضوع فياريت بس تتأكد منها عشان لو في حاجة مش مظبوطة لازم تتعمل يعني.»

**A4.** «بص يا هندسة بالنسبة لخاصية تقفيل اليومية، لما آجي مثلاً أزود الأوزان لما أدخل خاصية الأوزان دي، مش باينلي أنهي فيلد بتاع الأوزان وأنهي فيلد بتاع العدد، فاهمني؟ يعني مش باين إيه اللي بتاع العدد وإيه بتاع الوزن، دي برضو حاجة مهمة. دلوقتي يا هندسة لو العميل مثلاً عاوز يعمل بالوزن، عاوزه يفرق يعني هو مثلاً وزن الخواتم 1.100 تمام أو 10 هي هي واحد، عاوزه يفرق يعني يخليه يسمحله إن هو لو دخل 1.05 يبقى تمام، أو لو دخل 1.15 يبقى تمام، يعني يفرق 5 مللي فوق و5 مللي تحت عشان حسب الموازين، الميزان ممكن إيه الميزان بتاع الدهب حساس فممكن يزود لحد 5 مللي لوحده، فأنا عاوز يعني لو 1.15 لو الوزن الأساسية بتاعة الخواتم 1.10 لو دخل هو 1.15 تتعمله تمام بس متتغيرش من الجرد، يعني يسمحله عادي.»

**A5.** «بالنسبة بقى في خانة اللي هو لو في عيار 14 أو عيار 22 دول مش موجودين في التقفيل اليومية دي برضو نسيناها، عاوزين نعمل خاصية لو في اللي هو الإيه العيار 24 و18 والـ 22 قصدي عيار 14 و22 بس ما يزحمش الجدول، لو فيه يدخل عادي، يعني يدوس في يوجد اللي هو عيار 14 و22 ويظهرله جدول تاني لكن ما يزحمش الدنيا على الفاضي.»

**A6.** «دلوقتي يا هندسة في التقفيل اليومية بتاع السبائك والجنيهات، السبائك والجنيهات المفروض يظهر الأنواع اللي أنا مدخلها، الأصناف اللي أنا مدخلها في السبائك والجنيهات بتاعة السيستم أو العميل مدخلها زيادة، المفروض يظهر عشان يدخل الأعداد بتاعتها. فدي حاجة مهمة وناقصة.»

**A7.** «دلوقتي يا هندسة المفروض صاحب المحل في صفحة التقفيل اليومية نفسها دي يعني هو أنا عايزها إن هو يظهر أسماء الموظفين بحيث لو اختار مثلاً في تشيك بوكس لموظف اسمه أحمد يدوس عليه، فأحمد يظهرله في الموبايل الجدول ده يقفل عليه اليومية. يعني أنا مش عاوز خاصية إن هو يعني أحمد يكون عنده مثلاً عاوز أضيف موظف فما أخليه عنده خاصية تقفيل اليومية لا عشان هو ممكن يقفل يومية ويبوظ الدنيا وعادي الصبح، لا أنا عاوز الرسالة دي تتوجه من صاحب المحل كده بيبعت مسدج فتظهرله الفيلد ده اللي هو الفورم اللي يملاه ده بتاع التقفيل اليومية.»

**A8.** «السلام عليكم يا هندسة عامل إيه؟ الحمد لله في حاجات بسيطة يعني مش كبيرة اللي هي تاخد وقت، بس هو أنا هقولهالك نقطة نقطة تمام؟»

**A9.** «بص يا هندسة في خانة الشراء لما مثلاً في دفتر الشراء لما آجي أشتري مثلاً من زبون، اشتريت مثلاً ربع جنيه ونص جنيه وجنيه بيظهرلي بعديها كذا رسالة إن أنا يعني مثلاً بيظهرلي بعديها تلات رسايل إن أنا أضيفهم في الكسر ولا لأ، المفروض مثلاً عشان أنا ما أتلخبطش المفروض هل تريد إضافة الربع في خانة الربع في الجنيهات ولا لأ، أو النص في الجنيهات ولا لأ، والجنيه في الجنيهات ولا لأ، يعني ما تظهرليش كذا مرة الرسالة عشان معرفش هي أصلاً ترتيبها إيه، أو تظهرلي رسالة واحدة وأعمل تشيك ده عاوز يتضاف ولا لأ يعني كذا اللي هو علامة الصح يعني أخلي الربع ماشي والنص ماشي ومش عاوز الجنيه فاهمني؟ لكن ما تظهرليش الرسالة كذا مرة عشان ممكن آه معرفش ده لاج مثلاً أو ممكن مثلاً أتلخبط وأخليها في الكسر مع إن أنا اخترتها في أول رسالة في أول مرة إن أنا أضيفها في الجنيهات، وكذلك برضو السبائك هتلاقي نفس المشكلة برضو.»

**A10.** «بالنسبة برضو لدفتر الشراء وأعتقد موجودة في دفتر البيع بس أنا مجربتهاش، في دفتر الشراء مثلاً لما آجي أشتري السبائك المفروض يظهرلي الأنواع اللي أنا عاملها إضافة في السبائك يعني مثلاً ضفت مثلاً ربع ونص وجرام و2.5 و5 و10 و20 و30 وأونصة اللي هي الأونصة و50 ولحد 100، هما دول أصلاً المفروض يا هندسة إن هما يتضافوا كحاجة أساسية لحد الـ 100 تمام؟ بس أنا في لما جيت أجرب مثلاً عاوز أشتري سبيكة 50 ملقتش خانة الـ 50 مع إني أنا مزودها في خانة الأصناف أصلاً. فدي مشكلة برضو إن هي مش موجودة في خانة الأصناف، وأعتقد برضو في البيع مثلاً أنا لو زودت لحد 100 ملقتش لحد الـ 100 دي.»

**B1.** «دلوقتي في دفتر البيع، دلوقتي في خيار الكسر مش موجود أنا عاوزه برضو يتضاف عادي، لو في خيار الكسر يتضاف عادي ويخصم من الكسر، زيه زي اللي هو إيه بيع الكسر من الإجراءات السريعة. بس هيكون لعميل عادي عشان في كسر ممكن يتباع للعملاء عادي. فأنا عاوز الكسر دي برضو تبقى موجودة.»

**B2.** «بس كده يا هندسة دي النقط يعني اللي أنا لفت انتباهي ليها وجربتها.»

**B3.** «بقولك يا هندسة ونسيت حاجتين، بالنسبة لأول اختبار أنا مثلاً كان في رقم حسابات مش مظبوط تمام؟ فحبيت أخش على الأوديت تريل أبص خطواتي اللي أنا عملتها قبل كده يعني دخلت في سلاسل قد إيه مثلاً، لقيت إن الأوديت تريل كاتب إدخال وزنة فأنا المفروض يبان التفاصيل أنا دخلت إيه والرقم بتاعه عشان أعرف أنا أفتكر، لكن إدخال وزنة دي أنا ما استفدتش بيها أي حاجة، فكذلك برضو الأوديت تريل عامة المفروض يبين تفاصيل أكتر من كده. بالنسبة لحاجة تانية أنا عاوز أكد عليها بالنسبة مثلاً لو تممت بيعة لو ضغطت على الزرار مرتين عايزك برضو تهندل الحتة دي مظبوط بحيث ما يدوسش مرتين ما يعملش عملية مرتين ويخصم مرتين أو في حاجات تبوظ.»

**B4.** «أو مثلاً لو عملت عملية وفجأة طلعت من الأبلكيشن على طول يعني دوست زرار يعني خرجت من الأبلكيشن بقى، ففي الحالة دي هيحصل إيه؟ فدي برضو بأكد عليها لازم تتهندل برضو. أنا معرفش هي اتعملت ولا لأ بس يعني بأكدلك عليها عشان ما جربتهاش بصراحة.»

**B5.** «وبرضو في الأدمن بانل يا هندسة في يعني مثلاً في كذا عملاء بس العملاء دول مش حقيقيين، في اختبارات مثلاً الحاجات المكتوبة دي، أنا مثلاً لو عوزت أشيلها المفروض يكون في زرار أعمل ديليت ليه ويأكد عليا مثلاً بالباسورد أو أي حاجة بس هو إيه يتشال ويتشال من الأبلكيشن كله فاهمني؟ فالخاصية دي برضو مهمة إن أنا أقدر أشيله في حالة لو عوزت مثلاً أشيل بيانات مش مهمة أو عميل خلاص مش موجود أو ما اشتركش أشيله إزاي فاهمني؟ فأنا عاوز برضو الخاصية دي موجودة.»

**B6.** «وفي برضو يا هندسة مشكلة حصلت إن أنا مثلاً لو كنت مسجل بإيميل قديم وقت التسجيل، فخلصت البيانات وعملت الكود وكل حاجة، في وقت مثلاً أول ما دخلت بيقولي البيانات مش موجودة، نفس المشكلة اللي بعتهالك مرة قبل كده، ما اتحلتش غير لما عملت إيميل جديد. فبالنسبة للمشكلة دي برضو مش فاهمها بصراحة.»

**B7.** «معلش يا هندسة كنت عاوز أسأل على حاجة، هو أنا لو سبت الدفتر اليومي وما قفلتش اليومية جيت أفتحه تاني يوم هلاقي الدفتر بتاع اليوم اللي قبليه ولا بيكون عامل إزاي؟ تاني حاجة عاوز خاصية إن هو يقفل اليومية من غير ما يدوس التمام يعني يدوس تخطي ومع قفل اليوم وخلاص من غير ما يتمم العدد أو الأوزان.»

**B8.** «دلوقتي لما آجي أبعت فاتورة للعميل أنا عاوز ألغي اللي هو الجدول الصغير بتاع مجموع الأوزان دي اللي بيكون على الجنب على الشمال ده ملوش يعني ملوش أهمية أوي بصراحة. واللي هو الفاتورة رقم واحد أُنشئ والكلام والحاجة دي أنا مش عاوزها برضو أنا عاوز لحد شكراً لتعاملكم معنا وكده. وكذلك برضو الرسالة بأكد عليها تاني الرسالة اللي بتتبعت اللي هو إيه أهلاً أستاذة منى مثلاً اسم العميل ويسعدنا التعامل مع محلات [اسم المحل] وشكراً لتعاملكم معنا واللي هو إيه رسالة اللي بتتبعت مع الفاتورة دي عاوزها إيه كويسة، وبرضو ممكن يتعدل عليها يتعمل لها كاستمايزيشن للعميل نفسه، بس هيكون مثلاً اسم العميل اسم المحل خانة زي مثلاً ميتا لو شوفتها بيكون في لما تبعت رسالة لبيدج معين أو يعني لو أنت بيدج معين وعاوز تكلم العميل فبيكون في اسم المحل واسم العميل وأنت تعمل كاستمايزيشن للرسالة بتاعتك فاهمني؟»

**B9.** «بالنسبة للكيبورد بتاع الأرقام يا هندسة، أنا مثلاً في العدد بيقبل بوينتات عادي ودي حاجة غلط جداً أنا مش عاوزه يقبل بوينتات لأن هي أرقام صحيحة مش أرقام عشرية، فأنا عاوز اللي هو لو داس بوينت أو كومة ما يتقبلش أو ما يتكتبش. وكذلك برضو في الكيبورد لازم يبقى إنجليزي اللي هو لو اتعمل زي الإنستاباي كده لو اتعمل عربي ما يرضاش يكتب، فهو لازم يبقى إنجليزي. وفي حتة يا هندسة إن هو مثلاً كذا عميل جرب من بره فهو بيظهرله ما يظهرلوش يعني أنا عندي في مصر العملاء هنا بيظهرلهم الدوت عادي، لكن مثلاً في ليبيا بيظهرله الكومة دي وهو اللي بيستعملها لكن هي ما تنفعش لازم دوت، فأنا عاوز أأكد على الحتة دي تظبطهالي بعد إذنك.»

**The screenshot.** «WhatsApp Image 2026-11-17 at 6.44.55 PM». The daily ledger of one of the owner's shops (its name is left out here): «أهلاً [اسم المحل]», «الدفتر اليومي», and one banner, «تم تأكيد الأرصدة الافتتاحية — تعذر تحديث الدفتر بعد التأكيد.», with nothing under it. Not seen in this session; described from the prepared summary.
