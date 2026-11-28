# Plan and status: the owner's answers of 2026-11-27

Written 2026-11-27. Source: [owner-answers-2026-11-27.md](owner-answers-2026-11-27.md) (C1 to C8). Decisions: [ADR 0056](../adr/0056-owner-answers-2026-11-27.md). Branch `owner-feedback-2026-11-17`. Nothing is committed, pushed or sent to the owner without the developer's word.

## Status

| # | Item | Note | Decision | Server | App | Tests | State |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Closing a day with a balance below zero: the message, «تخطي», «إلغاء» | C6 | 0056-1 | `20261127100100_close_day_below_zero` | `closing_below_zero.dart`, `closing_below_zero_dialog.dart`, `daily_close_screen.dart`, `staff_count_review_screen.dart`, the gateway | hosted SQL; `closing_below_zero_test.dart`, `closing_below_zero_http_test.dart`, `staff_close_below_zero_test.dart` | built, on development |
| 2 | «وزنة التجار» goes down when a trader is paid back | C7, C1 | 0056-2 | `20261127100200_trader_weight_after_payback` | `inventory_gateway.dart`, `inventory_codec.dart`, `inventory_screen.dart` | hosted SQL; `owner_answers_2026_11_27_test.dart` | built, on development |
| 3 | −5 g then +10 g is 5 g, pieces too, for the next sale and the last-piece rule | C3 | 0056-3 | `20261127100000_addition_fills_shortfall` | none | hosted SQL with his example | built, on development |
| 4 | Editing and deleting an operation as a permission | C5 | 0056-4 | `20261127110000_trade_change_and_staff_page` | `shop_account.dart`, `ledger_control_access.dart`, `daily_ledger_screen.dart`, the staff form and gateway | hosted SQL; `partner_owner_pages_test.dart`; earlier tests updated | built, on development |
| 5 | A partner can hold everything the owner has | C5 | 0056-5 | `20261127110000`, `…110100_partner_owner_pages`, `…110200_closing_correction_page`; `r2-media` v6 | `shop_account.dart`, the account and staff gateways, `shop_staff_screen.dart`, `shop_profile_screen.dart`, `shop_accounts_gate.dart`, `shop_workspace.dart` | hosted SQL; `partner_owner_pages_test.dart`, `partner_owner_pages_capture_test.dart`; `r2-media` handler tests | built, on development; questions 10 to 13 |
| 6 | Paying a trader from «الحسابات» | C4 | 0056-6 | `20261127100300_trader_payment`, `…100400_trader_payment_rounding`, `…100500_trader_payment_rounding_by_karat` | `trader_payment_form.dart`, `trader_screen.dart`, `inventory_models.dart`, `inventory_contract.dart`, `inventory_copy.dart` | hosted SQL; `trader_payment_form_test.dart`, `inventory_widget_test.dart` | built, on development |
| 7 | The ledger's «إجراءات سريعة» stay; check and a test that holds the list | C8 | 0056-7 | none | none | `ledger_quick_actions_list_test.dart` | checked; one finding left for the developer |
| 8 | The three buttons of «الجرد الفوري» are not locked on a closed day | C2; the developer, 2026-11-28 | 0056-8 | `20261128100100_open_day_for_inventory` | `command_host.dart`, `inventory_screen.dart`, `inventory_forms.dart`, `inventory_quick_forms.dart`, the gateway | hosted SQL; `closed_day_buttons_test.dart`, `closed_day_buttons_capture_test.dart` | built, on development |
| 2b | A trader's weight bought for money leaves «وزنة التجار» | C1; the developer, 2026-11-28 | 0056-2 | `20261128100000_trader_weight_bought_for_money` | none | hosted SQL | built, on development |
| Q | Questions for him: Q3 again and the open points of 2 and 6; Q6 and the money purchase were decided by the developer on 2026-11-28 | C8, C2 | — | — | — | — | written, not sent: [owner-questions-2026-11-27.ar.md](owner-questions-2026-11-27.ar.md) |

## Order of work

1. ADR 0056 and this plan (before any code).
2. Item 3 on the server: his case reproduced in a block that rolls back, then the migration, then the hosted test.
3. Item 1: server, then the owner's closing screen and the review of a delegated count.
4. Item 2: server key, then the card.
5. Item 6: server command, then the form.
6. Item 7: check and test.
7. The questions file.
8. Gates: `dart format`, `dart analyze`, the full `flutter test`, this task's hosted SQL file and the four earlier hosted files on development; the screens in Arabic RTL, light and dark, at 320 px and 1440 px and at a 130 % phone font.
9. Records: «Built on …» in the answers file, the design guide, the glossary, ADR 0051 and 0053 pointers.

Items 4 and 5 started after the developer approved the `AGENTS.md` sentences and the six guards («Yes, build both», 2026-11-27).

## Deployment

Development project `xchapwvmvoefriqcxtvn` only, under the standing authorization of 2026-10-20: `list_migrations` checked first (latest `partner_pages`), each migration run in a batch that rolls back, then applied, then the hosted test file run as a batch that rolls back. No production, no reset, no release build.

Applied on 2026-11-27, in this order: `addition_fills_shortfall`, `close_day_below_zero`, `trader_weight_after_payback`, `trader_payment`, `trader_payment_rounding`, `trader_payment_rounding_by_karat`. The fifth is a one-line change of the fourth's function; it was applied on its anchor check without its own batch that rolls back, its bound was then found too loose by the app's tests, and the sixth replaced it after a batch that rolled back.

Items 4 and 5, applied the same day after `list_migrations` showed ElDafttar's history (latest `trader_payment_rounding_by_karat`): `trade_change_and_staff_page` (after a batch that rolled back), `partner_owner_pages` (after a batch that rolled back together with the new hosted test), `closing_correction_page` (after a batch that rolled back with its gate check). `r2-media` was read with the connector (version 4, the same as the repository), changed and deployed as version 5, and checked with two calls. Then `partner_owner_pages_hosted.sql` and the five earlier hosted files, each `RESULT ok`. No test data was left: a query after the runs found no test users, grant rows or traders.

Re-check on 2026-11-28, by the session that built items 1, 2, 3, 6 and 7: `list_migrations` showed the nine migrations of this task and nothing after `closing_correction_page`. `r2-media` was read with the connector (version 5, the same as the repository), changed so a partner holding «إرسال الفواتير» reads the invoice logo, and deployed as version 6 with the same eight files; two calls answered `unauthenticated` and one `invalid_input`. No migration was needed. The reported refusal of a partner's note image by `post_daily_note` was not found: on development a partner holding «الملاحظات» recorded an image, added the note with it and read it back. `partner_owner_pages_hosted.sql` was corrected and extended (see ADR 0056, Checked) and ended `RESULT ok`; the other five hosted files were not run again, the database functions being the ones they were run against on 2026-11-27. The three migrations of items 4 and 5 were read in full; no fault was found in the guards. Full `flutter test`: 2,256 passed; `dart analyze`: no issues; the invoice images were restored.

The developer's two decisions of 2026-11-28, built the same day: `list_migrations` showed ElDafttar's history (latest `closing_correction_page`). `trader_weight_bought_for_money` and `open_day_for_inventory` ran together in one batch that rolled back, with a check of each (a weight bought on credit and for cash; the day opened by a partner holding «الجرد», refused to an employee, to a partner without it and to a stranger, replayed, and refused while a day is open), and were then applied. `owner_answers_2026_11_27_hosted.sql`, changed for both, ended `RESULT ok` on its second run: the first stopped on a check of the test itself, which compared a session setting with empty after an earlier read had set it; the check now compares it with its value before the call. No test data was left. App: `dart analyze` with no issues, full `flutter test` 2,269 passed, invoice images restored. Not run: a phone or the emulator.

Found by the validate workflow on 2026-11-28, outside the owner's answers: since `signed_balance_text` (2026-11-24) a signed-in user who called the first ledger read, `get_daily_ledger`, was refused with «permission denied for function signed_decimal_text», because that read runs with the caller's rights and the new helper was closed to him. The current app reads through `get_daily_ledger_home_v2` and was not affected; a build that calls `get_daily_ledger` itself was. `list_migrations` showed ElDafttar's history (latest `open_day_for_inventory`). On development, in a batch that rolled back, the read was refused before the grant and answered after it (`state` confirmed, `pounds` 1.25, `grams` 1.830). `signed_decimal_text_grant` (`20261128110000`) was then applied: the helper may be run by `authenticated`, not by `anon`; it formats a number and reads no table. No test data was left. Two local test files were brought in line with ADR 0053 and 0055 (`staff_grant_entry_points.sql`, `customer_auto_capture.sql`) after two batches on development that rolled back showed what the server answers: every invoice call of an employee is refused, his own sales included, and a customer saved by an employee's sale is recorded under him and seen by the owner, not by him. The local suite itself runs only in the workflow; this machine has no local database.

## Found while working, left for the developer

- **«تحويل الكسر إلى مخزون» in «إجراءات سريعة».** The tile is offered only while some scrap karat is above zero (`daily_ledger_screen.dart`, `onScrapToStock`). Since 2026-11-24 the move itself may take scrap below zero (ADR 0051), and he says the quick actions «بتفضل موجودة» (C8). Item 7 was «check, do not change», so it is as it was; removing that one condition makes the tile always present for whoever holds the grant.
- **A trader payment is not a line of the daily ledger or of the reports.** It has no ledger label, like the additions and deductions of «الجرد الفوري»: an older build's ledger would fail on a labelled kind it does not know. It shows on the trader's account and in «سجل العمليات». Question 9 asks him.
- **The old invoice images** under `docs/reviews/invoice-branding-2026-10-21/pdf/` were already modified in the working tree when this work started, and the full test run rewrites them again. They were restored to the committed files at the end.

## Readings that are not his literal words

Listed in ADR 0056 and marked **reading**: what «تخطي» leaves out of the count (1.4); a payment in another karat counted as weight × karat ÷ 21 (6.4); bullion and coins offered in the payment form (6.5); money pays money and weight pays weight (6.6); a payment above what is owed refused, with the rounding bound of one hundredth of a gram (6.7); a weight bought for money left in «وزنة التجار» until he answers (2.3).

## Items 4 and 5: plan (written before code, 2026-11-27)

The developer approved the `AGENTS.md` sentences and the six guards of ADR 0056 decision 5 in his words «Yes, build both». No guard was dropped.

What the server does today, read on development before any change:

- Editing or deleting an operation: `review_ledger_trade_change_v1` and `post_ledger_trade_change_v1` go through `…_before_tender_label`, which refuses anyone but the owner (`private.shop_member_role(...) = 'owner'`), then through `…_before_owner_check`, which declares `expense` or `sale` for an expense or a customer return. Sale and purchase go on to `…_before_expense_return_change` and `…_before_paid_purchase`. An operation's recorder is `financial_operations.actor_user_id`. Editing or deleting a note is `post_daily_note_change_v1`, owner-only, and stays so.
- Owner-only gates behind the new pages: `private.require_shop_owner()` (staff, shop profile, payment methods), `private.require_owned_shop()` (shop image), `private.broadcast_owner_shop()` («الرسائل»), `private.support_owner_shop()` («تواصل مع الدعم»), an owner row looked up inline (`redeem_subscription_code`, the subscription notices, `record_r2_media_object_v1`, `record_report_pdf_object_v1`, `complete_shop_staff_creation_v1`, `complete_closing_staff_creation_v1`), and `private.opening_require_reader_shop()` with no grant declared (closing and opening the day, the closing-count team, invoice appearance and message, note image reads).
- `r2-media` signs for the owner's row of `list_my_shop_accounts` only. The deployed version 4 was read with the connector and matches the repository copy.

Design:

1. **One store for every grant beyond the six of ADR 0033.** The new grant `trade_change` and the ten new pages are rows of `shop_member_grants`, like the six pages of ADR 0055. They are read in `pages` (`list_my_shop_accounts`, `list_shop_staff_v1`), which an older build reads and ignores when it does not know a value; `grants` keeps the six values, which an older build refuses to extend. An employee's `pages` carries `trade_change` only.
2. **One new command for them**, `set_shop_staff_pages_v2`: the six pages, the ten new pages and `trade_change` for a partner, `trade_change` alone for an employee. `set_shop_staff_pages_v1` still replaces the six pages only, so an older owner build keeps the new ones.
3. **`private.has_shop_permission`** lets an employee hold `trade_change` besides sale and purchase (guard 5 stays: no page for an employee).
4. **Edit and delete:** the owner check of `…_before_tender_label` becomes: the owner, or a member holding `trade_change` and the grant of the operation's kind (sale and customer return `sale`, purchase `purchase`, expense `expense`); an employee only sale and purchase he recorded. The kind's grant is declared for the inner chain, which then runs as before.
5. **Pages:** functions gated by `opening_require_reader_shop` alone get the ADR 0055 wrapper with their page. Functions with an owner gate have that call replaced, by anchor, with a helper that keeps the owner's path exactly and lets a partner holding the page through. The two staff and closing completion functions called by the Edge Functions check the creator by id.
6. **Guards** in the staff commands, for a partner caller: the target is never the owner or himself (1, 2); a grant or page he does not hold, and «الموظفون والصلاحيات» always, must stay as it is on the target (3, 4), or the call is refused `grant_not_held`; he creates members only with grants he holds; he revokes a member only when he holds every grant and page that member holds and the member does not hold «الموظفون والصلاحيات» (reading of guards 3 and 4). Every audit row already takes `auth.uid()` as its actor (6).
7. **Shop profile:** the shop phone is the owner's sign-in. A partner holding «بيانات المتجر» changes the shop name; the phone and the owner's name must stay as they are (reading of guard 1).
8. **Media:** `r2-media` accepts a partner for the kind whose page or grant he holds (shop image `shop_logo`, invoice logo `invoice_appearance`, note image `daily_notes`, report PDF `reports`); `record_r2_media_object_v1` and `record_report_pdf_object_v1` make the same check.
9. **App:** the new grants in the domain model, the staff form (the grant for both roles, the new pages for a partner, what a partner may not change shown and locked), the ledger's edit and delete controls per operation, and each owner-only entry of «المزيد», the banners and the closing screen following its page.

Migrations, in order, each tried first in a batch that rolls back: `20261127110000_trade_change_and_staff_page` (item 4, the shared store and «الموظفون والصلاحيات» with the guards), `20261127110100_partner_owner_pages` (the other nine pages and media). Then `r2-media` is redeployed. Hosted tests: `supabase/tests/partner_owner_pages_hosted.sql` (new), with the earlier files run again. Added while building: `20261127110200_closing_correction_page`, because the closing screen's «مراجعة تسوية فرق الجرد» was still owner-only.
