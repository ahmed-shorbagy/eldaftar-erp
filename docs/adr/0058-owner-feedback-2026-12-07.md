# ADR 0058: the owner's notes supplied on 2026-12-07

Date: 2026-12-07
Status: M1 implemented in the Flutter client and on development `xchapwvmvoefriqcxtvn` (migration `20261207100000_base_bar_items_to_100`, hosted version `20261207071020`). M2 implemented in the Flutter client, with no server change (decisions 8 and 9). M3 implemented in the Flutter client and on development (migrations `20261207110000_close_day_v4` and `20261207110100_member_closing_count`, hosted versions `20261207080912` and `20261207081011`; decisions 10 to 15). M4 (decisions 16 and 17) and M5 (decision 18) implemented; M6 implemented in the Flutter client and on development (migrations `20261207130000_audit_trail_detail` and `20261207130100_audit_trail_opening_detail`, hosted versions `20261207091223` and `20261207091711`; decision 19). Not seen on a phone; owner acceptance is open. [Plan](../operations/owner-feedback-2026-12-07-plan.md), [validation](../operations/owner-feedback-2026-12-07-validation.md).
Source: nineteen owner voice notes (A1 to A10, B1 to B9) and one screenshot, recorded word for word in the plan's appendix. The audio was not heard; every decision is read from the Arabic transcript.
Changes: [ADR 0053](0053-owner-answers-2026-11-25.md) decision 7 (the base items now go up to 100 grams), [ADR 0057](0057-owner-feedback-2026-11-30.md) decision 1 (one sheet for every bought bar or coin instead of one per line), [ADR 0023](0023-owner-meeting-calendar-pdf-and-closing-counts.md) and `AGENTS.md` (an employee may be given one day's count, decision 15).
Answered by the developer on 2026-12-07 (not the owner's words): plan decisions 1 to 6 and questions 1 to 6. Decision 15 rests on decision 4 and questions 3 and 4.

Each decision names its note. A line marked **reading** is the developer's closest reading of his words, not his words. A line marked **found in M0** is what reproducing the fault showed, not his words.

## Decisions

### 1. A count takes whole numbers only (B9.1)

> «في العدد بيقبل بوينتات … لو داس بوينت أو كومة ما يتقبلش أو ما يتكتبش»

1. Every field that takes a count of pieces uses one input rule, `CountInputFormatter` (`app/lib/src/theme/count_input.dart`): digits only. A point, a comma or any other character is not written; the digits typed after it still go in.
2. The counts in the trade form, the closing count, the debt forms, the correction form and «الجرد الفوري» use it. A count used to borrow the weight rule with no decimals, which let «5.» through.
3. `app/test/number_input_rules_test.dart` fails when a field in `app/lib` with a number keyboard carries none of the three rules (count, weight, cash), or when an integer keyboard carries anything but the count rule.

### 2. A comma typed on a weight or a cash amount is the decimal point (B9.2)

> «لازم دوت»

1. A weight has no thousands mark, so every comma a keypad offers (`,`, `،`, `٫`, `٬`) is written as the point. «1,05» is 1.05 g; before, it was read as 105.
2. A cash field still writes its own thousands commas. A single comma he types at the cursor is read as the point: «1234,5» is 1,234.50; before, it was 12,345. A pasted amount keeps its grouping.
3. Weights still take two decimals at most (ADR 0050).

### 3. An Arabic digit is written as the English digit (B9.3, plan decision 5)

> «لو اتعمل عربي ما يرضاش يكتب … لازم يبقى إنجليزي»

1. Every number field writes an Arabic-Indic or Persian digit as the English digit, as most of them already did. None refuses it.
2. **Developer's call, pending the user (plan decision 5):** what he asks for is that the field holds English digits, and it does; refusing the key would leave a dead keyboard on a phone that types Arabic digits. If he wants the key refused, it is one line in each rule.

### 4. One sheet for the bars or coins of a purchase (A9)

> «تظهرلي رسالة واحدة وأعمل تشيك ده عاوز يتضاف ولا لأ … أخلي الربع ماشي والنص ماشي ومش عاوز الجنيه»

1. After the picker adds several bars or coins to a purchase, one sheet asks the question for all of them: «إضافة إلى مخزون الجنيهات» (or «السبائك»), a line per item with its count and a tick, and «ما لا تضع عليه علامة يُحسب كسر عيار 21» (24 for bars). Every line starts ticked.
2. «تأكيد» keeps each ticked line as a bar or a coin and books each unticked line as «كسر» at 24 for a bar or 21 for a coin, with its karat locked, as ADR 0057 decision 1 does for one line.
3. **Reading:** closing the sheet without «تأكيد» keeps every line as a bar or a coin, as closing the single question did before.

### 5. The picker offers his own items only, read each time it opens (A10.1)

> «عاوز أشتري سبيكة 50 ملقتش خانة الـ 50 مع إني أنا مزودها في خانة الأصناف»

1. **Found in M0:** the picker fell back to the app's ready list when his bar or coin items had not been read yet or could not be read, and the edit of an operation, the exchange after a partial return and the ledger's fallback branch opened the form with no item reader at all.
2. The sale and purchase picker reads his bars or coins, every page of them, each time it opens. While it reads it says «جارٍ قراءة أصناف المحل…»; when it cannot read it says «تعذر قراءة أصناف السبائك. تحقق من الاتصال ثم أعد المحاولة.» (or «الجنيهات») with «إعادة المحاولة». In both states «إضافة الاختيارات» is disabled. It never shows a list that is not his.
3. His items are listed from the lightest to the heaviest.
4. Every path that opens the trade form passes the item reader. `app/test/owner_feedback_2026_12_07_items_test.dart` fails when a construction of the form in `app/lib` does not.
5. The form's own «المزيد من الأوزان الاسمية» and «تعذر تحميل الأوزان الاسمية. إعادة المحاولة» are removed: the picker reads every page and has its own retry.
6. A form built with no item reader at all, which only tests do, keeps the ready list.

### 6. The base bar items go up to 100 grams (A10.2)

> «ربع ونص وجرام و2.5 و5 و10 و20 و30 وأونصة … و50 ولحد 100، هما دول أصلاً المفروض … يتضافوا كحاجة أساسية»

1. Every shop, existing and new, has the bars «0.25 جرام», «0.50 جرام», «1.00 جرام», «2.50 جرام», «5.00 جرام», «10.00 جرام», «20.00 جرام», «31.10 جرام» (the ounce), «50.00 جرام» and «100.00 جرام». The names are the ones the form already gives a bar.
2. A bar is added only when the shop has no item of that name or weight, active or deleted, so an item he deleted stays deleted and nothing he named is renamed (ADR 0053 decision 7).
3. There is no 30: neither of his shops has one, both have 31.10, and plan question 1 asks whether he means the ounce. The coins are unchanged.

### 7. The closing count names its two rows of boxes (A4, the labels)

> «مش باين إيه اللي بتاع العدد وإيه بتاع الوزن»

1. With «إدخال الأوزان» on, each item shows its name on a line of its own, then a row of boxes that starts with «العدد» and a row that starts with «الوزن».
2. A weight box keeps «جم» beside the number once he types; it used to show «جم» only while empty.
3. **Reading:** with weights off there is one row of boxes and the page already says «اكتب عدد القطع لكل صنف وعيار», so that row keeps the item's name at its start.
4. The ±0.05 g tolerance of the same note is M3.

### 8. The ledger stays on the screen when a background read fails (A3)

> «لما أطول شوية في صفحة الدفتر بتقفل لوحدها، يعني هو بيقولي في حاول مجدداً»

1. **Found in M0:** the page reads the ledger again every minute, and one failed read replaced the ledger he was looking at with «تعذر إتمام العملية. حاول مجددًا.». A network drop did it, and so did a 401 «JWT expired» while the session renewed its token. A page left on «بيانات المحل غير متاحة» or on a failure was never read again.
2. When a confirmed ledger is on the screen and a background read fails for any reason other than a refusal of access, the ledger stays as it was, and a warning above it says «تعذر تحديث الدفتر» with «المعروض آخر ما أكده الخادم. تُعاد المحاولة تلقائيًا.» and the action «إعادة المحاولة».
3. The page reads again by itself after 5, 15, 30 and then every 60 seconds, besides the minute's sync. The first read that succeeds takes the warning away.
4. A refusal of access (forbidden, a shop that is not available, a session that has ended, no sign-in) still takes the ledger off the screen, as before: what he may not see is not kept.
5. A page on that refusal or on a failure reads again on the next sync and when the shop becomes active, so a shop whose subscription starts is shown without leaving the page (the lead of B6).
6. **Reading:** the figures he sees are always the last ones the server confirmed; nothing on the page is computed while the read fails, and no operation can be saved without the server's answer.

### 9. One press, one operation, also when the app is left (B3.2, B4)

> «لو ضغطت على الزرار مرتين عايزك برضو تهندل الحتة دي مظبوط بحيث ما يدوسش مرتين ما يعملش عملية مرتين»
> «لو عملت عملية وفجأة طلعت من الأبلكيشن على طول … هيحصل إيه؟»

1. No change of behaviour: each confirm button already stops answering while its request is out, and each financial command is written to the device under its key before it is sent, then removed once the server answers. M2 proves it in tests, button by button; the list and its tests are in [the validation note](../operations/owner-feedback-2026-12-07-validation.md#m2-the-ledger-stays-up-one-press-one-operation).
2. A phone closed before the reply finds the command on the next launch under the same key; the app asks the server for the fate of that key and shows it once, as saved or as still pending. The server answers a repeat of a key with its first result.
3. The member account and the subscription code keep no command on the device. A second press sends nothing; a phone closed before the reply relies on the server: a member's phone number is taken once, and a code is redeemed once.

### 10. A weight within 0.05 g of the book is accepted (A4, the tolerance)

> «يفرق 5 مللي فوق و5 مللي تحت عشان حسب الموازين … تتعمله تمام بس متتغيرش من الجرد»

1. A weight typed in the count is accepted when it is within 0.05 g (50 mg) of the book, above or below. His example holds: against 1.10, 1.05 and 1.15 close the day; 1.04 and 1.16 do not.
2. Nothing moves: the book keeps 1.10. The close records each accepted weight beside the book figure (`accepted_differences` in the audit of the close), and the review lists it, «فرق ميزان مقبول، يُسجَّل ولا يتغير الجرد».
3. **Reading:** the margin is per item and karat for jewelry, because his example is one item («وزن الخواتم»), and per karat for scrap, because his reason is the scale. Counts of pieces and cash stay exact.
4. **Reading:** the pieces of jewelry are still compared per karat, as before; only the weights are compared per item.

### 11. Karats 22 and 14 have their own table (A5)

> «يدوس في يوجد عيار 14 و22 ويظهرله جدول تاني لكن ما يزحمش الدنيا»

1. The main table is 18 and 21, always, whether or not the book holds stock there. Under it, the switch «يوجد عيار 14 و22» shows a second table with the same items in 22 and 14.
2. Off, nothing of 22 or 14 is counted. When the book holds stock there and the switch is off, the owner is told «الدفتر فيه ذهب عيار 22. شغّل «يوجد عيار 14 و22» واكتب عدده.»; the employee is told nothing about balances.
3. **Reading:** the switch starts off. The server takes a row of 22 or 14 even when the book holds nothing there.

### 12. Bars and coins are counted by item (A6)

> «المفروض يظهر الأنواع اللي أنا مدخلها … عشان يدخل الأعداد بتاعتها»

1. The two rows «جنيهات» and «سبائك» are replaced by one row per active coin item and per active bar item of the shop, his own included, coins first and then from the lightest, plus any other item that still holds stock. A deleted item with no stock is not listed (ADR 0053 decision 10).
2. Each is counted, not weighed: it has no weight box, and the server refuses a weight on it. Its count is compared item by item, so a count that is right in total and wrong by item is refused.

### 13. «تخطي وتقفيل اليوم» closes without a count (B7)

> «يدوس تخطي ومع قفل اليوم»

1. Beside «مراجعة العد», «تخطي وتقفيل اليوم» asks once, «تقفيل اليوم بدون عدّ؟» with «تبقى الأرصدة كما هي.», then closes the day.
2. No count is compared and no balance moves; the next day opens with the same figures. The close is recorded with `count_skipped: true`, who closed it and when.
3. Who: the owner, or a partner holding «تقفيل اليومية», as for any close.

### 14. One new close contract; the older ones stay

1. `get_closing_book_v1()` gives the bars and coins to count and the shop's jewelry by item. `close_daily_ledger_day_v4(key, day, version, close)` takes `close` as `{mode, counts, below_zero, task_id}`: `mode` is `count` or `skip`; a count carries the list below zero as it is now (empty lists when nothing is) and, for the review of an employee's count, its task.
2. Atomic, day-locked, version-checked and idempotent like the present close. A retry with the same key and the same close returns the first result; with another close it is refused (`payload_mismatch`).
3. The older close commands (`close_daily_ledger_day`, `_v2`, `_v3` and both staff closes) are untouched; installed builds use them as before. The app keeps a close request on the device as before; one stored with `p_close` is retried on v4.
4. The app checks the count as the server does before sending, so a difference is shown before the request goes out; the server decides.

### 15. A ticked employee counts the day (A7; plan decision 4, questions 3 and 4)

> «يظهر أسماء الموظفين … تشيك بوكس … أحمد يظهرله في الموبايل الجدول ده»; «ممكن يقفل يومية ويبوظ الدنيا»

1. «تقفيل اليومية» lists the shop's employees under «عدّ الموظفين», each with a tick, and «إرسال نموذج العد». The owner, or a partner holding «تقفيل اليومية», gives the form.
2. The employee's ledger shows «صاحب المحل أرسل لك نموذج عدّ التقفيل» at the next sync, within a minute, with «فتح نموذج العد». The form holds item names only, never a quantity; he does not count cash.
3. **Answered by the developer (question 4):** a count that matches within the tolerance closes the day at once on the server. The close records the employee as the one who counted and the owner or partner who gave the task as the one who authorised it, with `cash_counted: false`: the cash is taken as the book has it. A count that does not match closes nothing and goes to the owner, who sees it on the same page, puts it in the form with «مراجعة عدّه», adds the cash, and closes; the close names the task.
4. He is told only «أُرسل العد وقُفلت اليومية.» or «أُرسل العد إلى صاحب المحل للمراجعة.», never a figure.
5. One day's task, no standing permission: it ends when he sends it, when it is unticked, when the day closes, or after four hours. He can send it once.
6. **Answered by the developer (question 3):** the «فريق عد التقفيل» accounts stay as they are and still send their count for review.
7. `AGENTS.md` and ADR 0023 are amended to allow this (plan decision 4).

### 16. «كسر» is a tile of the sale (B1)

> «لو في خيار الكسر يتضاف عادي ويخصم من الكسر … بس هيكون لعميل عادي»

1. The sale picker has a «كسر» tile. A scrap line takes a karat and a weight, no count, and is named «كسر عيار N» on the operation and the invoice. One sale may hold items and scrap together; its price is the sale's, as for any line.
2. The weight comes out of the scrap of that karat, once, below zero allowed (ADR 0051). Cash and every other balance move as for any sale.
3. A sale that holds scrap goes to `post_daily_ledger_trade_v3(key, payload)`, which takes only a sale. Its edit goes through `review_ledger_trade_change_v2` and `post_ledger_trade_change_v2`; the app now uses these two for every edit and delete. Each sets a setting local to the transaction that lifts the one rule refusing scrap in a sale, and clears it after; the older commands keep refusing.
4. **Reading:** what installed builds do with such a sale, checked on development. Their reads of the day and of the operation hold it. Their delete (`review_ledger_trade_change_v1`, `post_ledger_trade_change_v1`) and their linked return (`post_linked_return_v1`) are computed on the server and put the scrap back correctly, so they are left open. Their edit is refused (`invalid_input`), because they send the whole sale back through the older check: it fails closed until they are updated. The plan had expected the delete and the return to refuse too; they do not need to.
5. A linked return of a scrap line puts its weight back in the scrap of that karat. A standalone customer return still refuses scrap.
6. «بيع كسر» in «إجراءات سريعة» stays (ADR 0056 decision 7).

### 17. Scrap into the shop's own bars and coins (A1)

> «المفروض يظهرلي الأصناف اللي موجودة عندي»; 100 grams «في اتنين في الـ 50»

1. In «تحويل كسر إلى مخزون», «سبائك» and «جنيهات» open the same item-and-count picker the sale uses, filled with the shop's own active items from the lightest. The weight is the count times the item's weight and is not typed (ADR 0053 decision 5). The page lists the chosen items, the scrap this takes, and what is left of it, «يتبقى من الكسر», below zero allowed.
2. Without the shop's items the page says «تعذر قراءة أصناف المتجر. حاول مرة أخرى.» and opens nothing; it never offers the ready list (decision 9 of this ADR, A10).
3. One move of several items is one operation: `post_scrap_to_stock_v2(key, payload)` takes `{version: 2, kind, category, karat, lines: [{item_id, count, milligrams}], note, expected_day_id, expected_day_version}`, 1 to 30 lines, each item once. The server refuses an item that is not the shop's or not active (`item_unavailable`), a weight that is not the count times the item's weight (`item_changed`), and a day that moved on (`stale_day`). The app then asks him to choose again or review again. It needs the inventory grant, as the first command does.
4. Each line becomes a lot of its own item. The stored payload keeps the first command's totals (`milligrams`, `count`, `item_name`, one item's name or «سبائك» / «جنيهات»), with the lines beside them, so installed builds read the operation as before.
5. Atomic and idempotent like the first command: the same key with the same move returns the first result; with another, `payload_mismatch`.
6. **Reading:** «جنيهات» from scrap 21 gets the same picker. He spoke of bars; the tile, the fault and the rule are the same for coins.
7. Jewelry and «أخرى» keep the typed weight and count and the first command, `post_daily_ledger_scrap_to_stock`, which installed builds still call.

### 18. The invoice and its message (B8)

> «ألغي … الجدول الصغير بتاع مجموع الأوزان»; «الفاتورة رقم واحد أُنشئ … مش عاوزها … عاوز لحد شكراً لتعاملكم معنا»; «اسم العميل اسم المحل خانة زي مثلاً ميتا»

1. The box «إجمالي الوزن» goes from the invoice PDF in all three styles; the payment box takes the full width. Each line keeps its own weight.
2. The line «نسخة رقم … · أُنشئت …» goes; the invoice ends at «شكراً لتعاملكم معنا» and the shop's contact lines. The copy's number and time are still stored with the copy.
3. The default message is his: «أهلاً {اسم العميل}، يسعدنا التعامل مع {اسم المحل}، وشكراً لتعاملكم معنا.» With no customer name it opens «أهلاً بحضرتك،». The default lives in the app only; a saved message is rendered as before, and the stored text and the server's check are unchanged. The renderer version goes from 2 to 3.
4. On «نص رسالة الفاتورة», «اسم العميل» and «اسم المحل» come first as buttons under «إدراج حقل»; the other fields sit under «حقول أخرى». In the text a field shows by its Arabic name in braces, tinted, «{اسم العميل}», and is stored as `{customer_name}`. A key typed as it is stored still works. The preview under the editor shows the message with a sample customer. The field «اسم المتجر» is renamed «اسم المحل», his word.
5. **Reading:** the shop's contact lines stay where they are; he named the weight box and the copy line.
6. Found while checking: a name that holds digits, «كسر عيار 21», printed without its space («عيار21») because the PDF library drops the space where an Arabic run meets digits. Short names with digits are now set word by word, as the invoice already sets its other mixed cells.

### 19. Each entry of «سجل العمليات» says what was done (B3.1)

> «المفروض يبان التفاصيل أنا دخلت إيه والرقم بتاعه عشان أعرف أنا أفتكر»

1. Each entry gains a line under its title that says what was done, written on the server from the operation itself: the items with their karat, weight in grams with two decimals and pieces; the total and how it was paid, each method by the shop's own name; for a transfer, the two methods and the amount; for scrap into stock, the scrap taken and the items made; for an edit, «كان: …» and «وصار: …»; for a debt, the gold or the money; for a close, whether it was counted or skipped («قُفلت اليومية دون عدّ؛ بقيت الأرصدة كما هي»), who counted, and the differences accepted; for the opening balances, the stock, the scrap and the cash. At most four items are named, then «، و N أخرى»; the line is cut at 320 characters.
2. The line never copies the customer's name or phone, a note or a description. A daily note's entry and an opened day have no line; the entry shows as before.
3. Delivered as a new read, `list_shop_audit_trail_v2`: the same entries, order, cursor, filter and access as `list_shop_audit_trail_v1`, each with `detail` (text or null). Installed builds keep calling v1, which is unchanged. Only the owner and a partner holding «سجل العمليات» read it; an employee is refused, as before.
4. **Found on development:** an opening keeps no payload of its own, so its line read nothing. Its figures are read from the opening's journal postings instead (migration `20261207130100_audit_trail_opening_detail`). An opening of all zeros has no postings and no line.
5. **Reading:** «الرقم بتاعه» is read as the weight, the count and the money of the operation, not the operation's number, which the entry already shows.

## Not covered

- M7 (ADR 0060) and M8 (ADR 0059) are not decided here.
- M6 was not run on a phone or the emulator, for the reason of M1. Older entries get their line from what their operation stored; an operation stored before its kind kept a payload says less.
- M5 was not run on a phone or sent through WhatsApp; the PDF was checked by its text and by images at a phone's width.
- M4 was not run on a phone or the emulator, for the reason of M1.
- An exchange whose new sale holds scrap is not offered: the exchange page has no «كسر» tile, and its check still refuses scrap in the replacement. Unchanged.
- M3 was not run on a phone or the emulator, for the reason of M1.
- The employee's form keeps no draft on the device; leaving it loses what he typed. His count is sent with one key until the server answers, so a lost reply is resent without a second effect.
- A3 and B4 were not run on a phone or the emulator (no test account is kept in the repository).
- The chips of the picker repeat the weight under a name that is itself the weight («0.25 جرام» over «0.25 جرام»). Unchanged.

## Data and compatibility impact

- One migration, `20261207100000_base_bar_items_to_100`. It replaces `private.seed_base_piece_items` with the longer bar list and runs it once for every shop. It only inserts rows; no row is updated or deleted, and no command or read changes shape.
- Installed builds read the new bars as they read any item of the shop. Their picker still falls back to the ready list when a read fails, until they are updated.
- No change to money, weights, stock or the ledger.
- M2 changes no command, read or table. Installed builds keep the old behaviour of A3 until they are updated.
- M3 adds two migrations. `20261207110000_close_day_v4` adds the book read and the v4 close; `20261207110100_member_closing_count` adds the tables `member_count_tasks` and `member_count_task_events` (row level security on, no client access) and four functions. Both only create; no existing function, table or row is changed.
- Installed builds close the day with the older commands and do not see the employee count. An employee on an installed build is not shown the form.
- M4 adds two migrations. `20261207120000_sale_scrap_lines` replaces the text of two functions so that their one refusal of scrap in a sale is lifted only under the setting, and adds three commands; `20261207120100_scrap_to_stock_lines` adds a branch to the lot function for a move with lines and adds `post_scrap_to_stock_v2`. No table or row changes, and no command installed builds call changes what it accepts.
- M5 changes no command, read or table. Installed builds keep the weight box, the copy line and the old default message until they are updated; a message saved on either is read by both.
- M6 adds two migrations. `20261207130000_audit_trail_detail` adds private formatting functions, `private.audit_trail_detail_v1` and the read `list_shop_audit_trail_v2`; `20261207130100_audit_trail_opening_detail` replaces the opening branch of that private function, added the same day. No table, row, command or older read changes. The helpers are not granted to clients; v2 is granted to signed-in users and checks access as v1.
- Rollback: the client changes are a client rollback. The added bars are ordinary items he can delete in «الجرد الفوري»; the function can be replaced by its 2026-11-25 text for new shops.
