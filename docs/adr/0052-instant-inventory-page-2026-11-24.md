# ADR 0052: «الجرد الفوري» after the owner's page review

Date: 2026-11-24
Status: implemented in the Flutter client and on development `xchapwvmvoefriqcxtvn` (migrations `20261124100300_inventory_items`, `20261124100400_piece_items_and_trail_words` and `20261124100500_piece_items_on_reversal`). Owner acceptance is open; the open points are in [the questions for him](../operations/owner-questions-2026-11-24.ar.md). [Plan and status](../operations/owner-feedback-2026-11-24-plan.md).
Source: ten owner voice notes of 2026-11-24 and the developer's decisions of the same day.
Changed by [ADR 0053](0053-owner-answers-2026-11-25.md) after his answers of 2026-11-25: the coin item's weight (decision 2), the alert's wording and target (8), the trail words (12), and the closing count («Not covered»).
Supersedes: [ADR 0044](0044-owner-answers-2026-11-10.md) C-D4 (the table's «جنيهات», «كسر» and «الإجمالي» rows) and C-D5 (the carousel's card list and the cash-to-weight card), and the «الجرد الفوري» actions of the inventory contract of 2026-10-04 as far as that page shows them. Balances below zero are [ADR 0051](0051-balances-below-zero.md).

## What the owner asked

Above the table, three buttons as in the old app: «إضافة أو تعديل وزنة», «إضافة أو حذف صنف», «إضافة أو تعديل نقدية». The table holds items only. Under it, «تنبيهات»: closed, with a red count, one line for each trader whose weight was not entered, linked to «الحسابات». Everything else under the table goes.

## Decisions

1. **The page is the cards, the three buttons, the item table and «تنبيهات».** The search field, the lot filters, the cash card, «أرصدة الذهب», «وزنة التجار الأصلية», the karat, scrap, bullion and coin sections, the lot list and the «العمليات» groups are removed, with the forms only they opened: «إضافة مخزون», «إزالة من المتاح», «تصحيح جرد», «تحويل فئة», «بيع دفعة محددة», «صنف جديد», «فئة سبيكة اسمية» and «نوع عملة». The server still accepts those commands; a request an older build stored on the device is still sent as it was.

2. **«إضافة أو حذف صنف».** One page: «اختيار العملية» (إضافة / حذف), «اختيار النوع» (أصناف / سبائك / جنيهات), then for «إضافة» the item's name, or the bullion item's weight (its name is that weight, «100.00 جرام»), or the coin item's name and, if he wants, its weight; for «حذف» the list of the existing items of that type. It reviews before it saves, like the other two buttons.

3. **A shop keeps its own decisions about item names** in `inventory_item_names` (`name`, `active`). A name he added is shown in the table with zeros before it has stock. A name he deleted, built-in or his own, leaves the table and every list that offers items: the weight form's «اختيار النوع», the sale and purchase picker, and scrap to stock. A name with no row behaves as before, so a shop that never used the button sees the old list. The built-in list and its order stay in the app.

4. **Delete is refused while the item holds weight or pieces** (`item_has_stock`), in any karat and for any stock class, below zero included. The developer decided this on 2026-11-24; it is question 8 for the owner. A deleted name that later holds stock again, for example from a sale on an older build, shows in the table again: the table never hides a balance.

5. **Bullion and coin items** are the existing `bullion_denominations` and `coin_types`. They were append-only, so an item could never be removed; now `active`, and nothing else, may change on them (`private.catalog_active_only`). Deleting sets `active` to false; adding a deleted item again restores the same row. An item cannot be added twice, or again with another weight (`item_exists`).

6. **One command, `save_inventory_item_v1`.** Payload: `kind: inventory_item`, `action` (`add` / `delete`), `item_kind` (`jewelry` / `bullion` / `coin`), `name`, `nominal_milligrams`. It needs an open day and the shop's write access, is idempotent through `inventory_catalog_requests` like the other catalog commands, records `item_added` / `item_deleted` with the actor in `inventory_catalog_events`, and is open to the owner and to a member with the inventory grant, the same people who may add or deduct a weight. A change bumps the shop's inventory sync scope.

7. **Older builds keep working.** No existing read or payload changed shape. The item names are a new table read; a server without it, or a failed read, leaves the old list. An older build does not know a deleted name and still offers it.

8. **«تنبيهات»** sits under the table in the compact row style of the daily ledger: a count badge (the error-container role when there is at least one alert), closed until tapped. It lists every trader with `pendingReceiptCount` above zero, read across all pages of the trader list, as «<اسم التاجر>: وزنة لم تتم إضافتها للمخزون», the wording «الحسابات» already uses. A line opens «الحسابات». Traders are owner-only ([ADR 0033](0033-shop-staff-grants-and-profile.md)), so a partner or employee with the inventory grant does not see «تنبيهات».

9. **«استلام ذهب» and «شراء مقابل ذهب» moved to «الحسابات».** They were only under the inventory table, and without the first no trader weight could be recorded. They sit under the search of «الحسابات» with their old labels and forms; the other trader actions were already there. «الحسابات» has not had its own page review; these two wait for it like the rest of that page.

10. **Tapping a table cell does nothing now**; it used to filter the lot list. A cell that holds pieces and no weight, which a balance below zero can leave, shows its count.

11. **A bullion or coin weight belongs to an item.** He chooses «في أنهي صنف فيهم»: «إضافة أو تعديل وزنة» does not review a «سبائك» or «جنيهات» line without its item, for «إضافة» and for «خصم», and with no item yet it sends him to «إضافة أو حذف صنف». On the server, for a request that carries the signed-balances header, a line names an item when its name is the item's label or when the weight of one piece is the weight of exactly one active item. A deduction or a sale takes that item's stock only and goes below zero on that item; a purchase, a customer return, a scrap-to-stock move and the reversal behind an edited or deleted sale put the bars under that item. So the details behind «عدد السبائك», «وزن السبائك», «عدد الجنيهات» and «وزن الجنيهات» move on the item the operation names. A request without the header keeps the old order. The sale and purchase forms still offer the ready list; that is question 34.

12. **«سجل العمليات» says «إضافة وزنة», «خصم وزنة», «إضافة نقدية» and «خصم نقدية».** The last two are a correction that only moves cash, by its sign; any other correction keeps «تصحيح مخزون». Only the label text changed; the app reads nothing from it.

## Not covered

- The closing count still lists every built-in name, also one the owner deleted.
- A bullion or coin line that matches no item, stock without an item, a deleted item and the trail's filter: the list under «Left» in the sixth part of [the plan](../operations/owner-feedback-2026-11-24-plan.md).
- A shop with more than fifty bullion or coin items sees the first fifty in the forms.
- The owner's wording for the trader-weight terms on «الحسابات» («أمانة», «اعتراف», «دفعة», «اسمي») is still not recorded; those forms keep them until that page's review ([glossary](../owner-glossary.md)).
- The new command is checked by `supabase/tests/owner_feedback_2026_11_24_hosted.sql`, which runs against development and rolls back. There is no local SQL run for it.
