# Owner feedback of 2026-11-24: «الجرد الفوري»

Written 2026-11-24. Source: ten owner voice notes (transcripts and a 14-item summary supplied by the developer) and six screenshots of the old app's «جرد فوري» page and its three dialogs. This is the owner's page review for «الجرد الفوري» that the [2026-11-17 plan](owner-feedback-2026-11-17-plan.md) (M3) was waiting for. Rules stay as in the [handoff](owner-feedback-2026-11-17-handoff.md): build only what he asked, in his words, and ask when something is missing.

The old dialogs in the screenshots: «إضافة أو تعديل وزنة» (اختيار العملية: إضافة / خصم، اختيار النوع، اختيار العيار، الوزن، الكمية، تأكيد / إلغاء), «إضافة أو تعديل نقدية» (اختيار العملية، أدخل المبلغ), «إضافة صنف جديد» (اسم الصنف). The type list reads جنيهات، سبائك، كسر، then the item names.

## 1. What he asked, and where it stands

| # | His request (voice note) | State |
| --- | --- | --- |
| 1 | Sale and purchase go through «حتى لو بالسالب»; remove the «مفيش وزنة» block (1, 10) | **Done** ([ADR 0051](../adr/0051-balances-below-zero.md)); deployed to development. The app's own refusals are removed too (cash transfer, scrap to stock; «تصحيح جرد» left with its form). Closing a day with a balance below zero is reported, not changed: section 6. |
| 2 | Three buttons above the table: «إضافة أو تعديل وزنة», «إضافة أو حذف صنف», «إضافة أو تعديل نقدية» (2) | **Done.** The three buttons sit above the table in his order; the old «صنف جديد» is gone. |
| 3 | Weight dialog as the old picture, plus several karats in one table (18 and 21; 14 and 22 behind an option) (2) | **Done** as a page, not a dialog, with a review step before saving: «اختيار العملية», «اختيار النوع», then a row per karat (18 and 21; «عيارات أخرى» adds 14 and 22, and 24 for scrap) with «الوزن» and «الكمية». Bullion is karat 24 and coins 21. |
| 4 | Item dialog: add a name (أقفال، طقم، نص طقم), or a bullion weight (100 جرام), or a coin item; delete from a list of existing items (2) | **Done** ([ADR 0052](../adr/0052-instant-inventory-page-2026-11-24.md)): «إضافة أو حذف صنف» adds a name, a bullion item by its weight or a coin item, and deletes from the list of existing items; delete is refused while the item holds weight or pieces. Deployed to development. |
| 5 | Cash dialog (2; fields from the old picture) | **Done:** «اختيار العملية», «طريقة الدفع», «أدخل المبلغ», review, save. |
| 6 | Table holds items only: no «جنيهات», no «كسر», no «الإجمالي» (3) | **Done.** |
| 7 | Coins in cards like bullion, count and weight (3) | **Done:** «عدد الجنيهات», «وزن الجنيهات». |
| 8 | Bullion and coin cards open their details by item; the cash card opens the methods as on the daily ledger (4, 5) | **Done.** |
| 9 | Remove everything under the table (6) | **Done.** Nothing but «تنبيهات» is under the table. «استلام ذهب» and «شراء مقابل ذهب» moved to «الحسابات»; the other trader actions were already there. |
| 10 | Cards always present for عيار 14 and 22, and for كسر 14, 22 and 24 (7) | **Done.** |
| 11 | «التحييف» by tapping «الوزنة الأصلية 21», «إجمالي الكسر 21» and «وزنة التجار» (7) | **Done** on «اجمالي الوزنة 21», «اجمالي الكسر 21», «وزنة التجار 21»; see questions 3 to 5. |
| 12 | Order the cards (7) | **Done:** «ترتيب الكروت», saved per shop on the device. |
| 13 | Remove «إجمالي الوزن مع النقدية» (7) | **Done.** |
| 14 | «وزنة التجار» card beside the total, as 21 (7) | **Done**, from the traders' weight the shop holds now; see question 5. |
| 15 | «تنبيهات» under the table, closed, with a red count; each names a trader whose weight was not entered; linked to «الحسابات» (8) | **Done:** closed, a count badge in the error role, one line per trader with a weight not added to stock, each opens «الحسابات». Shown to the owner only. |

## 2. Decisions taken by the developer on 2026-11-24

1. Negative cash and weight are allowed in every operation that deducts (sale, purchase, expense, returns, trade edit and delete, and «خصم» from the weight and cash buttons). The owner named sale and purchase.
2. The cash dialog adds «طريقة الدفع» (default نقدي) to the old dialog's two fields.
3. «حذف صنف» is refused while the item still holds weight or pieces.
4. Server work is tested and deployed on development `xchapwvmvoefriqcxtvn` through its connector.
5. Closing a day while a balance is below zero: the owner is asked first (question 3 of [the questions](owner-questions-2026-11-24.ar.md)). Until he answers, closing stays as it is today (section 6) and nothing is changed.

## 3. What is left

Nothing from the fifteen requests. What remains is outside them:

1. The owner build, and raising the minimum app version with it (an older build cannot read a balance below zero and does not know a deleted item).
2. His answers to [the questions](owner-questions-2026-11-24.ar.md) arrived on 2026-11-25 and are recorded, question by question, in [owner-answers-2026-11-25.md](owner-answers-2026-11-25.md) with the changes they ask for and the points to settle first. Of the three that could change behaviour: closing a day below zero (question 3) was not answered, deleting built-in items (11) is confirmed as built, and a deleted item must leave the closing count (14). What was built from the answers on 2026-11-25, and what was left, is in section 4 of that record and in [ADR 0053](../adr/0053-owner-answers-2026-11-25.md).
3. The last-piece rule beside a shortfall lot ([ADR 0051](../adr/0051-balances-below-zero.md), «Not covered yet»): needs a decision before any change.
4. The page review of «الحسابات»: its forms still carry the terms he rejected ([glossary](../owner-glossary.md)).
5. The hosted check of this day's server work is `supabase/tests/owner_feedback_2026_11_24_hosted.sql`. It runs against development in one batch that rolls back; it is not part of a local suite, because this machine has no local database.
6. What the three fixes of the sixth part leave open: the list at the end of that part (section 5), and questions 34, 41 and 42.

## 4. Questions for the owner

The current list, in his everyday Arabic and numbered for sending, is [owner-questions-2026-11-24.ar.md](owner-questions-2026-11-24.ar.md). It replaces the draft that stood here. Nothing was sent.

## 5. Validation, 2026-11-24

Changed: `inventory_item_grid.dart` (card model, default order, conversion), `inventory_figures.dart` (carousel, details, order sheet), `inventory_item_grid_view.dart` (items-only table), `inventory_screen.dart` (wiring), and their tests.

- `dart analyze`: no issues. `flutter test`: 2,020 passed.
- Covered by tests: the card list and order; coins, scrap 24 and trader weight values; conversion of a total to 18 and 24 with its label; a saved order that names an unknown or repeated card; the conversion dialog; the bullion, coin and cash details; «ترتيب الكروت» saved on the device; the table without coins, scrap and total rows at 375 px in both themes.
- Not done: no device or emulator look at the page in either theme, no 130 % sweep, no admin gates (the admin was not touched), no SQL gates (no server change). Nothing committed, pushed or deployed.

### Second session, 2026-11-24: balances below zero

Development `xchapwvmvoefriqcxtvn`, connector confirmed by its migration list. Applied: `20261124100000_signed_balances`, `20261124100100_signed_balance_text` (recorded on the server as `signed_balances` and `signed_balance_text`). No data was changed; every check ran in a block that ends with an exception and rolls back.

Hosted checks on a test shop with history:

- Without the header: taking stock the shop does not have, and one piastre beyond its cash, are refused with `negative_owned_balance`, as before. The item table hides rows below zero.
- With the header: the same stock take succeeds and one shortfall lot holds the rest (a second take reuses it); cash goes to −1,000.00; the item table, the scrap list and the totals return the negative rows.
- Through `post_daily_ledger_trade`, the entry point the app calls: a sale of 777 g of «خواتم» 14 the shop does not have is refused without the header and saved with it, `assert_shop_lots` passes, and the table shows «خواتم» 14 at −743.00; a paid purchase and an expense with the cash method at zero are saved and leave it at −39,050.00.
- The ledger read: «-1234.05», «-99955.000», «-99965.669» for the three kinds of balance; the non-negative balances of the same shop read as before.

App: `dart analyze` clean, `flutter test` 2,026 passed before the last two small changes, then the five affected files (72 tests) passed. `app/test/signed_balances_test.dart` uses the rows the server returned. Both HTTP tests assert the header.

Not done: no emulator run, no SQL test file under `supabase/tests` (the hosted checks above are not repeatable from the repository), the paths in point 1(c) and 1(d), the admin gates (untouched). Nothing committed or pushed.

### Third part, 2026-11-24: the weight and cash buttons

Server: `20261124100200_deduct_by_item` applied to development (recorded as `deduct_by_item`). Hosted check, rolled back, through the app's entry points with the header: «خصم» of 30 g and 7 pieces of «أقفال» 21 with none in stock, then one «إضافة» of 50 g / 10 at 21 and 12.34 g / 3 at 18, leaves «أقفال» at 20.00 / 3 and 12.34 / 3 with lots and books matching; «خصم» of scrap 24 and of cash on one method go below zero. Without the header the same deduction is refused.

App: `inventory_quick_forms.dart` (`WeightAdjustForm`, `CashAdjustForm`), `reviewItemDeduction` and `reviewCashAdjustment` in the domain, two buttons above the table. Each form reviews before it saves, through the same pending and retry handling as the other inventory forms; the reason is written by the form («إضافة وزنة», «خصم وزنة», «إضافة نقدية», «خصم نقدية»), as the old dialogs asked for none. `app/test/inventory_quick_forms_test.dart` covers the type list, the payloads, several karats in one operation in both themes, a scrap deduction, a refused addition without a count, and the cash form. `dart analyze` clean; `flutter test` 2,035 passed.

Choices to confirm with the owner: the forms open as pages with «مراجعة العملية» then «تأكيد العملية», not as the old one-step dialog; a deduction may leave «الكمية» empty; payment methods show their default names in the cash form, not a renamed one.

Still not done: «إضافة أو حذف صنف» (and with it the bullion and coin items), «تنبيهات», clearing the area under the table, any emulator or device look, and points 1(a) to 1(e) above. Nothing committed or pushed.

### Fourth part, 2026-11-24: the item button, «تنبيهات», the cleared page, and the rest of the balances below zero

**Server.** `20261124100300_inventory_items` applied to development (recorded as `inventory_items`) after a dry run of the same text in a block that rolls back. Dry-run results on the test shop, as the owner: a name is added and shown active, the same key replays; «خاتم» (not the list's form) and «كسر» are refused; deleting «خواتم», which holds stock, and an item taken below zero is refused with `item_has_stock`; «دبل» is deleted and added back on one row; a bullion item without a weight is refused, with one it is added, a second add is `item_exists`, a delete and a new add restore the same row, and with stock the delete is refused; a coin item is added with and without a weight and deleted, and adding it again with another weight is `item_exists`; a direct update of a label or a delete of a row is refused (`audit_append_only`); nine events were written; a user outside the shop gets `forbidden`. After applying: a member reads the names, a stranger reads none, and a client insert is refused.

**Balances below zero**, each in a block that rolls back, with the header, through the app's entry points: cash transfer, scrap sale, scrap to stock, customer return, a sale edited beyond the stock, a sale deleted after its money left, and a debt payment. All are saved and leave the balance below zero; lots and books match. Without the header the transfer and the debt payment are refused. The old whole-operation return answers `forbidden` (retired earlier). Closing: section 6.

The item command, these operations, the closing answer and the access rules are now one file, `supabase/tests/owner_feedback_2026_11_24_hosted.sql`; it was run against development as written and ended with `RESULT ok`.

One wrong turn worth knowing: `set constraints all deferred` in a check block also defers `inventory_sync_request`, which is immediate in real use, and a last-piece sale then fails with `journal_imbalance`. That was the check, not the server. Name the three conservation triggers instead: `set constraints public.journals_conservation_trg, public.journal_postings_conservation_trg, public.journal_postings_nonnegative_trg immediate;` then the same with `deferred`.

**App.** `inventory_screen.dart` rewritten to the cards, the three buttons, the table and `InventoryAlerts`; `ItemEditForm` and `reviewItemChange`; `inventory_item_names` read behind `ItemNamesGateway` (a server without it, or a failed read, keeps the old list); the table, the weight form, the sale and purchase picker and scrap to stock apply the added and deleted names; «استلام ذهب» and «شراء مقابل ذهب» on `trader_screen.dart`; `shop_accounts_gate.dart` passes the «الحسابات» builder. Removed because nothing opens them: the addition, removal, correction, conversion, lot-sale, product and denomination forms, their review rules, the lot table and lot history, the unused figure strip and guide texts. «تحويل نقدية» and «تحويل كسر إلى مخزون» no longer refuse an amount above the balance.

- `dart format`, `dart analyze`: clean. `flutter test`: 2,062 passed (the last run, after the emulator fixes). `git diff --check`: clean.
- Tests added or rewritten: `inventory_item_edit_test.dart` (the item list, the table with added and deleted names, the command, the read, the form in both themes, the refusals), `inventory_widget_test.dart` (the page holds only the four parts, in both themes; button order; each button opens its form; «تنبيهات» closed with its count across two pages of traders, opening «الحسابات»; no alerts for who cannot open that page; the two actions on «الحسابات»), `signed_balances_test.dart` (closing with cash below zero), `cash_transfer_test.dart` and `scrap_to_stock_test.dart` (beyond the balance).
- Tests removed with their code: the lot table, the cell tap, the figure strip, and the review rules of the removed forms. A stored «بيع دفعة محددة» request from an older build is still sent to its command; its test now holds the stored body.

### Fifth part, 2026-11-24: on the emulator

Debug build on `emulator-5554` (1080x2400), signed in as the owner of the second test shop on development, in Arabic, dark then light.

- **The page**, both themes: the cards, the three buttons in his order, the item table, «تنبيهات» closed with its count, and nothing else under the table.
- **«إضافة أو حذف صنف»**: a name was added through the real server and appeared in the table with zeros and in the weight form's «اختيار النوع»; deleting it while it held −3.00 g was refused with the Arabic message; after its balance was back at zero it was deleted and left the table.
- **«إضافة أو تعديل وزنة»**: «خصم» of 3.00 g and one piece from an item with no stock was saved and the table showed −1 / −3.00; «إضافة» brought it back.
- **«إضافة أو تعديل نقدية»**: reviewed in dark, not saved.
- **A sale with no stock**: 2.00 g of «خواتم» 18 with none in stock was saved from «إضافة بيع» («تم حفظ البيع»); the table and the «عيار 18» card showed −2.00. The balance was then put back to zero.
- **«الحسابات»**: «استلام ذهب» and «شراء مقابل ذهب» are under its search.

Found on the device and fixed: the review card still said «لم تُحفظ بعد» after a confirmed save (it now goes once the save is confirmed); a count below zero used another minus sign than its weight; the delete refusal said «اخصم رصيده», which is wrong for a balance below zero (it now says «اجعل رصيده صفرًا»); «تنبيهات» opened under the edge of the screen (the page now scrolls to it).

Not seen on the device: a «تنبيهات» line with its red count, because the test shop has no trader with a weight not added to stock (widget tests cover it in both themes); the last two fixes above, which were made after the last install and are covered by tests; the 130 % font sweep; a physical phone. The test shop keeps the sale (cash +5,000) and a hidden name «Taqm» from this pass.

The build first failed on 59 incomplete entries in the machine's Gradle cache (`~/.gradle/caches/8.14/transforms`, dated 23 November). They were moved aside, not deleted, and Gradle rebuilt them; nothing in the repository changed for it.

### Sixth part, 2026-11-24: three fixes from a second reading of the voice notes

A second reading of the voice notes against the code found three places that did not match his words. A session was stopped in the middle of them at 19:33; this part says what it left and what was finished after it.

**What the stopped session left.** `20261124100400_piece_items_and_trail_words` was applied to development (recorded as `piece_items_and_trail_words`). The text the server recorded is the file without its header comment and its `begin` / `commit` (same hash), and the live functions carry its patches. No check of it was recorded anywhere. `20261124100500_piece_items_on_reversal` was written and not applied. No app file had been touched, and nothing was in this plan.

**1. A bullion or coin weight needs its item.** He said he chooses «في أنهي صنف فيهم، في أنهي خانة». In «إضافة أو تعديل وزنة», «سبائك» and «جنيهات» now need the item, for «إضافة» and for «خصم». Without it «مراجعة العملية» shows «اختر الصنف.» under the field and «اختر الصنف قبل المراجعة.» above the form, and nothing is reviewed or sent. A shop with no bullion or coin item reads «لا توجد أصناف سبائك. أضف الصنف أولًا من «إضافة أو حذف صنف».» (or «جنيهات»), sees no weight rows, and «مراجعة العملية» is off. A deleted item is not offered. So a line is no longer saved under «سبائك» or «جنيهات» alone, and a deduction always names an item. Changed: `inventory_quick_forms.dart`, `InventoryIssueCode.itemRequired`, `inventory_copy.dart`.

**2. The details behind the bullion and coin cards follow the item.** This came from reading the code, so it was reproduced first, in blocks that roll back, on the test shop after its stock without an item was removed. Two bullion items: A «7.77 جرام» with 2 bars, the older stock, and B «3.33 جرام» with 1.

- On the old path (a request without the header runs the code as it was): «خصم» of 2 bars of B left A at 12.21 g and 1 bar, and B empty; a sale of one 3.33 g bar under a name that is not the item's label (as the ready list's «سبيكة 5 جرام» is not «5.00 جرام») left A at 12.21 g and 1 bar, and B untouched. Both took A's bar.
- With the first migration only: deleting a sale that had taken B put the bar back with no item. B stayed at 3.33 g and 1 bar, and 3.33 g and 1 bar appeared under «سبائك بدون صنف».

What the server does now for a request that carries the header (`20261124100400` and `20261124100500`; the second was applied in this part after a dry run of the same text in a block that rolled back, and is recorded as `piece_items_on_reversal`):

- A line names an item when its name is the item's label, or when the weight of one piece is the weight of exactly one item the shop has (`private.resolve_piece_item`). So «سبيكة 5 جرام» from the ready list, at 5.00 g a bar, reaches his item «5.00 جرام».
- A deduction or a sale takes that item's stock only. What the item does not have goes below zero on that item, in a shortfall lot of its own (`private.take_item_shortfall`); no other item pays for it.
- A purchase, a customer return, a scrap-to-stock move, and the reversal behind an edited or deleted sale put the bars under the item the line names (`private.lot_piece_item`).
- A request without the header behaves as before, and the read shapes did not change.

The sale and purchase forms offer what they offered before: the ready list, then the shop's items that have a weight. Whether that list becomes his own items is still question 34.

**3. «سجل العمليات» in his words.** `private.audit_trail_action_label` says «إضافة وزنة» and «خصم وزنة». A correction that only moves cash says «إضافة نقدية» or «خصم نقدية» by its sign (`private.audit_trail_entry_label`, called by `list_shop_audit_trail_v1`); any other correction keeps «تصحيح مخزون». The label is worked out when the trail is read, so earlier rows read the new words too. The keys and the shape of an entry are the same. The app shows the label as sent and compares it with one text only, «عملية مسجّلة»; `admin/src` does not read the trail. An older build therefore reads the trail as before, with the new words.

**Run in this part.**

- Development `xchapwvmvoefriqcxtvn`, connector confirmed by its migration list. Both migration files were compared by hash with the text the server recorded for them: equal.
- `supabase/tests/owner_feedback_2026_11_24_hosted.sql`, with two new sections, sent as one batch with the text of the file: `RESULT ok`, everything rolled back. Section 3 holds the two older-build results above as expectations, then with the header: a deduction takes B below zero and leaves A; a sale under a name that is not the item's, matched by the bar's weight, takes B; its delete restores B and leaves nothing without an item; a sale named by the item, edited beyond the stock, takes B below zero, and its delete restores B; a purchase matched by the bar's weight adds to B, also after an edit, and its delete takes that bar back; a customer return adds to B and its delete takes it back; an older build still cannot go beyond the stock; a coin item goes below zero; A never moves; `private.assert_shop_lots` passes. Section 4: «إضافة نقدية», «خصم نقدية», «إضافة وزنة», «خصم وزنة», read once with the header and once without, and the twelve keys of an entry.
- One more check outside the file, rolled back: scrap to stock into «سبائك» under a name that is not the item's lands on the item with that bar weight.
- The file's order changed for a reason worth knowing: while any balance is below zero, a request without the header is refused whatever it asks. The older-build checks therefore run before the section that takes balances below zero.
- App: `dart format`, `dart analyze` clean, `flutter test` 2,077 passed, the regenerated invoice images restored, `git diff --check` clean.
- Tests added or changed: `inventory_quick_forms_test.dart` (bullion and coins need their item, for «إضافة» and «خصم»: the field message, nothing sent, then the payload with the item; no item yet, in both themes; a deleted item is not offered), `inventory_capture_test.dart` (the two new states at 320 and 1440 px, dark and light; the captures were looked at), `audit_trail_decode_test.dart`, `audit_trail_screen_test.dart` and `audit_trail_capture_test.dart` (the new words; a cash correction's label is shown as sent).

**Read, not run.**

- `post_exchange_v1` and the trader forms on «الحسابات» were not exercised for bullion or coins.
- A sale that names a lot (an older build's «بيع دفعة محددة») takes that lot and was not touched.
- The purchase reversal takes the lots the purchase created, and the server refuses to change a purchase or a customer return whose stock was already used (`trade_has_followups`); the second half of that was read in `private.trade_change_assert_followups`, not run.
- A line that names a deleted item: read from the code only (point 4 below).

**Left.**

1. **A line that matches no item.** A ledger sale of a bar or coin whose name is not an item's label and whose piece weight is not the weight of exactly one item still takes the oldest bars of any item; a purchase like that is stock without an item (the purchase half is read from the code). The hosted file holds the sale as an expectation («a line that matches no item takes the oldest bar»). It happens when he types a weight that is not the item's (a 5 g bar entered as 5.01), when two items share one piece weight, and for a coin item without a weight sold under another name. Question 41; question 34 would remove it at the source.
2. **Stock without an item cannot be deducted from the form any more**, because the item is now required. Such stock comes from point 1, from an older build, or from before this fix. It can still be sold from the ledger. Question 42.
3. **Stock without an item whose name is an item's label** (for example «ربع جنيه» bought before the coin item «ربع جنيه» was added): a sale or a deduction of that item uses it first, but the details show it under «جنيهات بدون صنف», not under the item. The total is right; the line it sits on is not his item's. Read from the code, not run.
4. **A deleted item.** A sale that names it by its label takes it below zero although it is deleted; a purchase, a return or a reversal that names it becomes stock without an item, because new stock goes to items the shop has now. Read from the code, not run.
5. **A reversal looks the item up again**, by the same name and weight, among the items the shop has at that moment. If the items changed between the sale and its edit or delete, the bar can come back without an item. Read from the code, not run.
6. **A closing-count difference** (`ledger_correction`) is taken from the oldest bars of the category, whatever their item. It is counted per category, so no item is named. Read from the code, not run.
7. **The trail's filter.** «إضافة نقدية» and «خصم نقدية» are under the filter «تعديل», not «تسجيل» and «خصم», because the filter goes by the kind of operation and both are a correction. Not changed.
8. Not seen on a device or the emulator: the two new states of the weight form (the captures and widget tests cover them), and «سجل العمليات» with the new words.
9. Nothing committed or pushed. Nothing was sent to the owner.

## 6. What closing a day does when a balance is below zero

Asked for as a report; nothing was redesigned. The server closes a day only when the count equals the book: a count of zero against a book below zero answers `count_mismatch`, and a count that is itself below zero and equals the book is accepted. The app's count fields take no number below zero and the screen refuses any difference. So with any cash method, stock or scrap below zero the owner cannot close the day from the app until the balance is back at zero or above. `signed_balances_test.dart` holds this. Question 3 asks him whether it should stay.
