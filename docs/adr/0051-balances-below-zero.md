# ADR 0051: a balance may go below zero

Date: 2026-11-24
Status: accepted (developer's decision of 2026-11-24 on the owner's voice notes of the same batch). Server deployed to development; see [plan and status](../operations/owner-feedback-2026-11-24-plan.md).

## What the owner asked

Voice notes 1 and 10: he could not test the app because every sale stopped at «مفيش وزنة». «لو عمل عملية يعمل بالنيجاتيف عادي»: a sale adds the cash and takes the weight, a purchase adds the scrap and takes the cash, «حتى لو بالسالب». The developer extended this on 2026-11-24 to every operation that deducts cash or weight.

## Decisions

1. **Cash, stock and scrap balances may be below zero.** The server no longer refuses a sale, purchase, expense, return, debt payment, cash transfer, scrap move or trade edit because a balance is short. Amounts inside an operation stay unsigned.
2. **Only for a build that can read it.** Every balance parser before this ADR was unsigned, so a negative balance made the ledger unreadable. A request allows a balance below zero only when it carries the header `X-Eldafttar-Signed-Balances: 1` (`private.signed_balances_enabled()`). Without it every check behaves as before. An older build therefore cannot take a shop below zero, but it cannot read a shop that a newer build took below zero either: raise the minimum app version ([ADR 0030](0030-app-version-forced-update.md)) when the new build ships.
3. **A named jewelry item is taken from its own stock only**, for a request that carries the header. Before, a sale of «خواتم» with no rings in stock took other items' weight (ADR 0043, B-D14); now «خواتم» goes below zero and the other rows stay. Older builds keep the old order.
4. **Stock that is not there comes from a shortfall lot.** `inventory_lots.allows_negative` marks one lot per item, category and karat that may go below zero and need not end weight and count together (`private.take_shortfall`). The first-in-first-out functions take what the ordinary lots hold and send the rest there. Ordinary lots, pending stock and traders' stock keep their rules. Lot and journal quantities still match per category and karat.
5. **Weight and count of a category no longer have to reach zero together** at the book level, for a request that carries the header. A sale beyond the stock, or a free deduction, cannot keep that rule.
6. **Reads.** The item table and the bullion and coin breakdowns return a row below zero to a build that carries the header. The ledger read's decimal text now carries the sign once («-1234.05»; it used to produce «-1234.-5»). Non-negative values read exactly as before.
7. **App.** Balances are read with `parseSignedBalance`; the stock line no longer requires weight and count to be zero together; totals converted to another karat keep their sign and round half away from zero.

## Checked on development, 2026-11-24

Every check ran in one block that rolls back, on a test shop with history, through the entry points the app calls, with the header.

- A cash transfer of more than the method holds, a scrap sale and a scrap-to-stock move of more than the scrap on hand, and a customer return paid from a method with nothing in it are saved; the balances go below zero. Without the header the same transfer is refused with `negative_owned_balance`.
- A sale is edited to a weight and count beyond the stock, and a sale is deleted after its money left the payment method: both are saved, the item and the method go below zero, and lots and books still match (`private.assert_shop_lots`).
- A debt the shop owes is paid from a method that the payment takes below zero.
- The old whole-operation return (`post_daily_ledger_return`) answers `forbidden`: it was retired with trade edit and delete, so a return today is a customer return or an edit or delete of the operation.

## What closing a day does

**Changed on 2026-11-27 by [ADR 0056](0056-owner-answers-2026-11-27.md) decision 1**, after the owner's answer: a message names each balance below zero, and «تخطي» closes the day with them as they are. What follows is how it stood until then, and still stands for an older build.

Not redesigned; this is what it does today.

- The server closes a day only when the count equals the book. A count of zero against a book below zero answers `count_mismatch` and the day stays open. A count that is itself below zero and equals the book is accepted by the server.
- The app's count fields take no number below zero, and the screen refuses any difference between the count and the book. So while any cash method, stock bucket or scrap karat is below zero, the owner cannot close the day from the app; he first brings the balance back to zero or above, for example with «إضافة» from the buttons of «الجرد الفوري».
- Whether closing should instead go through and carry the balance below zero to the next day is question 3 in [the questions for the owner](../operations/owner-questions-2026-11-24.ar.md).

## Not covered yet

- The older builds' reads are not clamped. See decision 2.
- A deduction by item goes through `inventory_removal` with a line that names the item and karat instead of a lot (migration `20261124100200_deduct_by_item`). A line that names a lot still cannot take more than that lot holds, on the server and in the app (`InventoryIssueCode.exceedsRemaining`); only the trader forms on «الحسابات» name a lot now.
- **The last-piece rule beside a shortfall lot.** [ADR 0047](0047-owner-answers-2026-11-11.md) D1 takes an item's whole recorded weight when its last pieces are sold and records the difference as a stock adjustment. It looks at the item's ordinary lots only. An item can now hold an ordinary lot and a shortfall lot together, for example after a deduction below zero followed by an addition, or after a sale below zero is edited. A sale of exactly the pieces in the ordinary lots is then treated as the last pieces although the item's balance is something else. Seen in the hosted check: a sale of 5.00 g of an item the shop has none of, edited to 9.00 g, leaves the item at −5.00 g and records 4.00 g as a stock adjustment. Books and lots match; the question is which weight the owner expects. Not changed: it needs a decision on whether an addition should first fill the shortfall. **Closed on 2026-11-27 by [ADR 0056](0056-owner-answers-2026-11-27.md) decision 3:** he confirmed that −5 g then +10 g is 5 g, so an addition first fills what the item is missing, and the last-piece rule reads the item's balance. The same edited sale now leaves the item at −9.00 g with no stock adjustment.
- The minimum app version ([ADR 0030](0030-app-version-forced-update.md)) is raised when the build ships, not before.

## App refusals removed, 2026-11-24

- «تصحيح جرد» and its `negativeBalance` refusal left with the form ([ADR 0052](0052-instant-inventory-page-2026-11-24.md)).
- «تحويل نقدية» reads a balance below zero and no longer refuses an amount above the source balance; its review shows the balance after the transfer with its sign.
- «تحويل كسر إلى مخزون» offers every scrap karat and no longer refuses a weight above the scrap on hand.

## Supersedes

The non-negative rule of the stock and cash model (ADR 0004 and the inventory contract of 2026-10-04) for requests that carry the header.
