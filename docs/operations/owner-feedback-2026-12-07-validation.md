# Owner notes supplied on 2026-12-07: validation

Plan: [owner-feedback-2026-12-07-plan.md](owner-feedback-2026-12-07-plan.md). One section per milestone, in the order of the plan's section 6.

## M0. Reproduce and record

Run on 2026-12-07 on Windows. No product code was changed. One test file was added, `app/test/ledger_survives_failed_refresh_test.dart`; it is the failing test of M2 and stays red until M2.

Sources: the code at `f4a8fee`, and the development project `xchapwvmvoefriqcxtvn` read only. Before any SQL the project's migration history was matched with the repository (last hosted version `20261201070334`, `customer_names_any_script`). The API and database logs reach back only to 2026-12-06 06:52 UTC, so nothing of 5 December can be read from the logs; what is said of that day comes from stored rows. No write was made to any of the owner's shops; one attempt to run the opening command on his older shop inside a rolled-back block was refused by the session's safety check, and the question was answered from the function's text instead.

The owner's shops are named here by date, not by name: *the shop of 5 December*, *the shop of 6 December*, *the shop of 17 November* (his first, open since that day) and *the shop of the screenshot*, whose name is left out of this record and of the plan.

### A3. The ledger closes by itself

**Reproduced in a test.** `ledger_survives_failed_refresh_test.dart`, first case: an open ledger, then one background read that throws. `controller.phase` becomes `LedgerPhase.failed`. The screen draws nothing for that phase (`daily_ledger_screen.dart`, `LedgerPhase.failed => SizedBox.shrink()`), and the message is `openingFailureCopy('unknown')`, «تعذر إتمام العملية. حاول مجددًا.», his words. The minute timer, the return to the app and the midnight timer all go through `_sync`, which returns at once unless the phase is `confirmed`, `refreshFailed`, `notOpened` or `pending`, so a page in `failed` never reads again. The same holds for `accessDenied`.

Two ways a background read fails, both mapped to the code `unknown` and so to that message:

- the network drops (any exception in `_post`);
- the sign-in token has expired. The gateway takes `currentSession?.accessToken` at the moment of the call; after a stay in the background the app's `_sync` runs on resume, possibly before the client library has renewed the token. PostgREST answers 401 with the message `JWT expired`, which `_errorCode` does not know, so the code is `null` and then `unknown`.

On 6 December the server answered every ledger read of his with 200 (no 4xx or 5xx on `get_daily_ledger_home_v2` that day). So on that day the failure, if it happened, was on the phone's side: a dropped connection, not a server refusal and not an expired token (an expired token would be a 401 in the logs). 5 December cannot be read.

Not done: the emulator run (leave the ledger open, cut the network). The controller test reproduces the path; the emulator run moves to M2, where it checks the fix.

### A10. The ready list instead of his bar items

**Not an older build.** The app sends no build number (`pubspec.yaml` is `1.0.0+1` in every build), so the build was read from what the phone did. On 5 December between 16:41 and 16:43 UTC the shop of 5 December added its bars 2.50 to 100.00 g through `save_inventory_item_v1` («إضافة أو حذف صنف»), which exists only from migration `20261124100300` and the build of 25 November (`0cb4230`). That build is also the one that gives the picker «the shop's items only». The purchase of 17:07 (#28) and a sale of 17:16 (#35) then used the ready list's names. At that time the shop held all ten of its bars in `bullion_denominations`, and four coins in `coin_types`, all active and well formed.

**Cause, from the code.** `financial_trade_screen.dart` reads bars and then coins when the form opens (`_loadCatalogPages`). `_shopItemsLoaded` turns true only when both reads succeed. Until then, and for good if either read fails, `nominalSuggestionsFor(shopItemsOnly: false)` puts the ready list first and adds the shop's items after it, and while the read is still running the shop's items are not there at all. So the ready list appears in two cases: a read that failed, or a picker opened before the two reads finished. The stored rows cannot tell these apart. The fix of M1 covers both.

**A third path found.** The trade form is opened without the item reader (`catalog:` not passed) in three places: the ledger's own fallback branch for kinds other than sale, purchase and return (`daily_ledger_screen.dart`, `_startTrade` `else`), the edit of an operation (`financial_operation_screen.dart`) and the exchange after a partial return (`partial_return_screen.dart`). With no reader the form never loads the shop's items, so an edited sale or purchase of bars, and an exchange, always offer the ready list. This was not in the plan; it is added to M1.

### B6. «البيانات مش موجودة» after an old email

**Narrowed, not reproduced.** What the rows show for 5 December:

- 15:42 UTC: the owner of the shop of the screenshot signs in. That shop was registered on 13 October and had never been entitled.
- 15:48: a code is redeemed for it (entitlement from 15:48 to 2027-01-04; audit `subscription_redeemed`).
- 15:50: he registers the shop of 5 December with a new email and a new phone, redeems its code at 15:51 and works in it for two and a half hours.
- The shop of the screenshot has no operation at all, not even the opening. Read as its owner today, its ledger answers `state: uninitialized`, `entitlement_status: active`, `can_confirm: true`, so the current app would open it on the first visit (ADR 0049).

This is his note: «مسجل بإيميل قديم … عملت الكود … أول ما دخلت بيقولي البيانات مش موجودة … ما اتحلتش غير لما عملت إيميل جديد». The old email is that shop's, and the "registration" was a sign-in. What the screen said and why the opening was not made in those two minutes are not in any record: the logs of that day are gone, and his phone sends no report.

What was ruled out:

- *The nine refused profile reads* (6 December, 11:59 to 12:04) are `get_shop_profile_v1` raising `shop_unavailable` before the code was redeemed: the shop has no entitlement yet, and the read requires one (`private.opening_require_reader_shop`). The caller is `_cacheOwnerPhoneCountry` in `shop_accounts_gate.dart`, which swallows every error. They draw nothing. The registration of 6 December is clean in the logs: registration, code issued in the panel, code redeemed, ledger read 200, opening confirmed, within one second of the code.
- *Registration with a used email.* `begin_owner_registration` refuses any email or phone already held by a reservation, a shop or a sign-in, as its first step (`identifier_already_registered`). So the four cases of the plan (half-way reservation, email that owns a shop, email of a removed shop, email of a panel account) all end before the code with «signupIdentifierTaken». One finding: a registration left half-way blocks its email and phone for good, unless the same device retries with the same request key. No such reservation exists on the project today (every reservation is `completed`). **Open:** recorded only, by the developer's direction of 2026-12-07; no fix is built in this round. It belongs with M8's re-registration case.

The nearest text in the app is «بيانات المحل غير متاحة» (`openingFailureCopy('shop_unavailable')`). It is drawn in the `accessDenied` phase, which, like `failed`, is never read again by `_sync`, and `_applyShopActive` does not leave it when the shop becomes active. So a ledger that read the shop once before its entitlement took effect would keep that line after the code until the app was restarted. That fits his words, but no record shows the ledger read before the code that day, so it stays a lead. M2 makes both phases read again on the next sync and on the shop becoming active, which removes the lead whether it is the cause or not. Question 6 now asks for less: the old email is known; what is still needed is what the screen said.

### B3.3. The wrong figure in the first test

**No stored figure is inconsistent.** For every shop on the project (four of his, every other test shop):

- each cached balance in `ledger_account_balances` equals the sum of its `journal_postings`: 0 mismatches;
- the owned stock by category and karat equals the sum of the lot movements of its lots: 0 mismatches.

For his two shops of 5 and 6 December, every sale, purchase, scrap sale and expense (30 operations) moves the cash accounts by exactly the tenders of its own stored request: 0 mismatches. For the shop of 5 December, «الجرد الفوري»'s read (`get_inventory_totals_v1`, called as its owner in a rolled-back transaction) gives the same totals as the accounts, and its rows by item add up to them: bars 341.20 g in 31 pieces over ten items, coins 78.00 g in 17 pieces over three.

So the figure he saw as wrong is a figure on a screen that is computed from these, or a figure he expected otherwise. Which one stays question 5.

### B1. An older build reading a sale that holds scrap

**Compatible for reads.** Every ledger read on the server already folds a scrap sale into a `sale` bucket of category `scrap` with a count of 0, grouped by karat (`private.ledger_days_summary`, `private.ledger_actor_day_summary`, and the older read versions). Installed builds have accepted that bucket since 30 September (`daily_ledger_codec.dart`: a scrap bucket is valid with an allowed karat and a count of 0). A scrap line inside a sale falls into the same bucket, so no installed build loses its ledger. The line list of an operation (`ledger_line_items.dart`) is read leniently.

Not compatible, and to be designed in M4: the edit and return paths of installed builds. Their exchange check (`ledger_compensation.dart`) refuses a scrap line in a sale replacement, and their edit form was not built for one. M4 keeps the older edit, delete and return commands refusing a sale that holds scrap, so an older build fails closed with a clear refusal and never corrupts it.

### B-shot. The screenshot

It is the fault of 17 November (FB-005, fixed in `cb318d8`): after the opening, the app accepted the read only if the feed held a row named `opening_balances_confirmed`, and the server names it `opening_balances`, so every new shop stayed on «تعذر تحديث الدفتر بعد التأكيد.». The shop in the picture is the shop of the screenshot, the one of B6. On the server it was never opened (no operation), and its owner's ledger read today is an unopened, active shop that the current app opens on first visit. It was not opened on a device: that needs its owner's password.

### Which build was on the phone on 5 December

Answered from his rows (A10): the build of 25 November or later. The question to the developer is no longer needed.

### What M0 changes in the later milestones

- **M1** gains the trade form opened without the item reader (edit, exchange, the ledger's fallback branch), and the picker waits for the reads instead of showing a list while they run.
- **M2** treats `accessDenied` like `failed`: a background read that fails keeps the ledger; a page in either phase reads again on the next sync and when the shop becomes active. This also covers the lead of B6.
- **M4** keeps the older edit, delete and return commands refusing a sale that holds scrap.
- **Question 6** asks only for the screen and its words; **question 1 to 5** are unchanged.

### Commands run

- `flutter test` on a copy of the A3 test with the `refreshNotice` lines removed (that getter is M2's): the first case fails with `Expected: LedgerPhase.confirmed, Actual: LedgerPhase.failed`; the two others pass.
- Read-only SQL and log queries on `xchapwvmvoefriqcxtvn`, listed above. Two reads ran as an owner inside a transaction with no write in it (`get_inventory_totals_v1`, `get_daily_ledger_home_v2`; the second ended in an explicit rollback).

## M1. Entry faults

Run on 2026-12-07 on Windows. Decisions in [ADR 0058](../adr/0058-owner-feedback-2026-12-07.md), 1 to 7.

### Tests written first, and what they showed failing

- `app/test/number_input_rules_test.dart` (B9, 15 tests). Before the change: a count took «5.»; «1,05» typed on a weight gave 105; «1234,5» typed on cash gave 12,345; the guard listed every count that used the weight rule. After: all pass.
- `app/test/purchase_coin_question_test.dart` (A9). Before: three coins showed three sheets. After: one sheet, the third line unticked becomes «كسر» at 21; one bar still shows one sheet. The A9 suites (`purchase_coin_question`, `purchase_to_scrap`, `batch2_trade_form`, `owner_feedback_2026_11_30_capture`) pass, 40 tests.
- `app/test/owner_feedback_2026_12_07_items_test.dart` (A10.1, 6 tests). Before: a failed read showed «سبيكة ربع جرام»; a picker opened while the read ran showed the ready list; «50.00 جرام» added while the form was open did not appear on reopening; the guard listed the three constructions of the form with no item reader (`daily_ledger_screen.dart`, `financial_operation_screen.dart`, `partial_return_screen.dart`). After: all pass, including «إضافة الاختيارات» disabled while reading and after a failure.
- `app/test/closing_count_weight_labels_test.dart` (A4 labels, 9 tests). Before: no «العدد» or «الوزن» on the rows, and the weight box lost «جم» once typed in. After: all pass, and the named rows fit at 320, 390 and 1440 px at a 130 % font in both themes.
- `app/test/batch2_trade_form_test.dart`: one case pressed the form's «المزيد من الأوزان الاسمية». That button is removed (ADR 0058 decision 5 point 5), so the case now checks that the picker read the second page on opening.

### Gates

- `dart format --output=none --set-exit-if-changed lib test` from `app/`: no change.
- `dart analyze lib test` from `app/`: the only issues are the two `refreshNotice` errors of M2's red test, `ledger_survives_failed_refresh_test.dart`. `dart analyze lib`: no issues.
- `flutter test`, the whole suite: 2,368 pass; the one failure is M2's red test, which does not compile until M2.
- React admin: not touched; its gates were not run.

### Development project

- `list_migrations` on `xchapwvmvoefriqcxtvn` ended at `customer_names_any_script`, matching the repository.
- Before applying: `supabase/tests/base_bar_items_hosted.sql`'s first check failed with 112 shop and bar pairs missing; no shop held one of the new names at another weight.
- Applied `20261207100000_base_bar_items_to_100` as hosted version `20261207071020`.
- `supabase/tests/base_bar_items_hosted.sql`, run as one batch: `RESULT ok: ten base bars in every shop, named as the form, a deleted one stays deleted, new shops seeded`. It deletes «50.00 جرام» in the test shop «ahmed» through `save_inventory_item_v1`, seeds again, and finds no bar or coin added and the 50 still deleted; it checks the new-shop trigger is on and no client role can call the seed. Everything rolled back.
- The migration added the missing bars to every shop on the project, the owner's included. That is the plan's A10.2; nothing was renamed or reactivated.

### Arabic RTL review

From `app/test/owner_feedback_2026_12_07_capture_test.dart`, written to `app/build/owner-feedback-2026-12-07/` at a 130 % font and looked at:
- the closing grid with weights at 320, 390 and 1440 px, light and dark: each item's name on its own line, «العدد» and «الوزن» at the start of their rows, «1.10جم» in the typed box;
- the bar picker at 320 px (bottom sheet) and 1440 px (dialog), light and dark: his ten bars from 0.25 to 100.00 in order; the failure text in the `error` role with «إعادة المحاولة», and «إضافة الاختيارات» disabled;
- the purchase of three coins at 390 px, light and dark: one sheet, the third line unticked with «كسر عيار 21» under it.
Seen there and changed: the first failure capture showed «إضافة الاختيارات» enabled; it is now disabled. Not changed: each chip repeats the weight under a name that is the weight (ADR 0058, not covered).

### Limits

- Not seen on the emulator: reaching the forms needs a sign-in to a test shop, and no test account is kept in the repository. The keypad cases are covered by the formatter tests, not by a Libyan keypad.
- The whole suite rewrote the dated invoice captures under `docs/reviews/invoice-branding-2026-10-21/pdf/`, as on 2026-12-01. Restoring them with `git checkout` was refused by this session's safety check, so they are still modified in the working tree and must not be committed as they are.

## M2. The ledger stays up; one press, one operation

Run on 2026-12-07 on Windows. Decisions in [ADR 0058](../adr/0058-owner-feedback-2026-12-07.md), 8 and 9. No server change; nothing deployed.

### A3. Tests written first, and what they showed failing

`app/test/ledger_survives_failed_refresh_test.dart`, 11 tests. Run against the controller and the ledger page as they were before M2 (copied back for the run, then restored), 8 of the 11 failed: a failed background read, a 401 «JWT expired» and a token renewed during a read each took the ledger off the screen; no read came after a failure; a page on «failed» or on «shop_unavailable» was never read again; a shop that became active stayed refused. The three that passed then and still pass: the first read that fails still shows the failure, a refusal of access still takes the ledger off, and the read after a failed one brings the ledger back. After the change, all 11 pass.

### B3.2 and B4. Each confirm button

Each new test holds the server's reply, presses the button, presses it again while the reply is out, and checks that one request went out. Where the screen keeps a command on the device, it checks that the command is there under that same key before the reply, so a phone closed then finds it on the next launch, and that it is gone once the server confirms.

| Button (plan M2 list) | Second press sends nothing | Stored under the sent key before the reply, cleared after | Test |
| --- | --- | --- | --- |
| Sale, purchase, expense, customer return, scrap sale | yes | yes | `confirm_once_trade_test.dart` (5) |
| Linked return, cash transfer, scrap to stock, purchase payment | yes | yes | `confirm_once_ledger_test.dart` (4) |
| Open day | yes | yes | `confirm_once_ledger_test.dart` |
| Partial return, exchange, correction, close | yes | yes | `confirm_once_compensation_test.dart` (4) |
| Edit and delete of an operation | yes | yes | `ledger_trade_change_test.dart` (already there) |
| The three forms of «الجرد الفوري», the trader forms and «تسديد» | yes | yes | `confirm_once_inventory_test.dart`: all go through the one command host; the cash form stands for them |
| Repairs (intake) | yes | yes | `confirm_once_records_test.dart` |
| «النوتة» (a record) | yes | yes | `confirm_once_records_test.dart` |
| Invoice message | yes | yes | `confirm_once_invoice_test.dart` |
| Customer changes | yes | yes | `customer_widget_test.dart` «duplicate taps while transport in flight submit once»; `customer_command_flow_test.dart` «absence after restart retries original key and frozen payload» (already there) |
| Daily notes | yes | yes | `daily_notes_restore_test.dart`: locks during the save, ignores duplicate callbacks, cleans the exact key after a restart (already there) |
| Member account | yes | not kept on the device | `confirm_once_settings_test.dart` |
| Subscription code | yes | not kept on the device | `confirm_once_settings_test.dart` |
| Invoice appearance | yes (added in M3, see below) | yes | `confirm_once_invoice_appearance_test.dart`; `invoice_appearance_test.dart` «appearance and presentation commands use the original envelope» |

Not on the list as single tests, but behind the same code: the other repair buttons (collect, handover, cancel, archive) use the repair command flow of the intake; the other records of «النوتة» use its command flow; grants, pages and stopping a member disable the screen while busy, as the account form does.

A phone closed before the reply, where nothing is kept on the device: the member account is created once because the server takes a phone number once, and a subscription code is redeemed once. The app shows the result read from the server on the next launch. This is the server's guarantee, not a device record; it is recorded here, not changed.

### Gates

- `dart format --set-exit-if-changed lib test` from `app/`: one new test file formatted, then clean.
- `dart analyze lib test` from `app/`: no issues.
- `flutter test`, the whole suite: 2,402 pass, none fail. The two test files written after that run (`confirm_once_records_test.dart`, `confirm_once_invoice_test.dart`) were then run with every M2 file: 31 pass.
- React admin: not touched; its gates were not run.
- SQL, RLS and atomicity gates: M2 changes no server code; none were needed.

### Arabic RTL review

From `app/test/owner_feedback_2026_12_07_capture_test.dart` («ledger kept after a failed read»), at 320, 390 and 1440 px, light and dark, at a 130 % font, written to `app/build/owner-feedback-2026-12-07/ledger-refresh-notice-*.png` and looked at: the warning sits under the header and above the totals, its title, text and «إعادة المحاولة» are readable in both themes, the figures under it are the last confirmed ones, and nothing overlaps at 320 px.

### Limits

- Not run on the emulator: A3 with the network cut and B4 with the app killed after a sale both need a sign-in to a test shop, and no test account is kept in the repository.
- Invoice appearance had no held-reply double-press test at the end of M2. It was added during M3: `app/test/confirm_once_invoice_appearance_test.dart` holds the reply to «حفظ المظهر», presses it again, and checks one send, the command stored under the sent key before the reply, and nothing stored after it. It passed on its first run, so it records the behaviour rather than showing a fault.
- The whole suite again rewrote the dated invoice captures under `docs/reviews/invoice-branding-2026-10-21/pdf/`; they stay modified in the working tree and must not be committed as they are.

## M3. «تقفيل اليومية»

Run on 2026-12-07 on Windows. Decisions in [ADR 0058](../adr/0058-owner-feedback-2026-12-07.md), 10 to 15, with the developer's answers of 2026-12-07 to questions 3 and 4 (recorded as the developer's, not the owner's). ADR 0023 and AGENTS.md amended for decision 15.

### What was built

- A4: a weight within 0.05 g of the book, above or below, is accepted for each jewelry item and karat and for scrap by karat. The book is not changed; the close records each accepted difference beside the book figure. Counts and cash have no margin.
- A5: karats 22 and 14 sit in a second table behind «يوجد عيار 14 و22», off by default. A book that holds either and a count that leaves it out is refused with a message that names the karat.
- A6: bars and coins are counted by item (the shop's items, lightest first), each exact. A count right in total and wrong by item is refused.
- B7: «تخطي وتقفيل اليوم» asks once, then closes the day with no count compared and no balance moved, recorded as closed without a count with who and when.
- A7: on «تقفيل اليومية» the owner, or a partner holding the page, ticks employees and sends them the day's form. The employee sees a notice on his ledger within a minute and a form with names and empty boxes. A count that matches closes the day on the server, with him as counter and the giver of the task as authoriser; one that does not closes nothing and comes back to the page for review. The form ends on submission, on «إلغاء النموذج», after four hours, and when the day changes.
- One new close contract, `close_daily_ledger_day_v4`, with its book read `get_closing_book_v1`, and four commands for the employee's count. The older close commands are untouched (below).

### Tests written first, and what they showed failing

- `app/test/closing_book_v4_test.dart` (11): written before `closing_book.dart` existed and failed to compile; after, all pass. Covers his example of 1.10 against 1.05, 1.15, 1.04 and 1.16, scrap ±0.05, bars by item, 22 left out, malformed rows, lines below zero.
- `app/test/close_day_v4_http_test.dart` (5): written before the gateway methods; failed to compile, then pass. Covers the request bodies, the stored pending command with `p_close` and its retry to `close_daily_ledger_day_v4`.
- `app/test/close_day_v4_screen_test.dart` (16) and `app/test/member_count_employee_test.dart` (13): written after the screens, so they record behaviour and did not show a fault first. They cover the review messages, the switch, skip with its question, a held reply that sends once and a lost one that resends the same key and counts, the member panel, the employee's notice (and none for the owner or with no form), and the layouts at 320, 390 and 1440 px at a 130 % font in both themes.

### Development project

Applied to `xchapwvmvoefriqcxtvn` after `list_migrations` confirmed the project:

| File | Hosted version |
| --- | --- |
| `supabase/migrations/20261207110000_close_day_v4.sql` | `20261207080912` |
| `supabase/migrations/20261207110100_member_closing_count.sql` | `20261207081011` |

Hosted checks on the test shop of the repository, each one batch that ends in `raise exception 'RESULT …'` so nothing stays:

- `supabase/tests/close_day_v4_hosted.sql`: «RESULT ok: tolerance 1.10 against 1.05/1.15 accepted and 1.04/1.16 refused, the book unchanged and the difference recorded; scrap ±0.05; 22 counted; bars by item; skip by a partner with the page; access». Inside: 22 left out refused; bars right in total and wrong by item refused; a bar with a weight refused; a refused close leaves the day open and the version where it was; a retry with the same key is the same close and the same key with another count is refused; no correction recorded; the next day opens with the same balances after a close and after a skip; a partner without the page, an employee and a stranger neither read the book nor close. Passed on its first run.
- `supabase/tests/member_closing_count_hosted.sql`: «RESULT ok: the count given to an employee; a count that does not match goes to the owner and is closed after review; a count that matches closes the day with the counter and the authoriser; no figure reaches him; the four endings; access». The first run failed at «the page says it expired: got revoked, wanted expired». The server was right: the page shows the latest task, and the test had moved only the expired task back in time, so the revoked one was newer. The test now moves the revoked task back further; the second run passed.
- The older close commands: not rerun as calls. Both migrations only create new functions, tables and indexes (no `create or replace`, `alter function` or `drop`; their grants and revokes name only new functions), so a name already in use would have failed the migration. A read on dev after deployment shows `close_daily_ledger_day`, `_v2` and `_v3` with the same arguments, executable by `authenticated` and not by `anon`.

Deployment record: the two versions above, applied 2026-12-07; no Edge Function changed; no data changed outside the rolled-back batches.

### Gates

- `dart format` on the touched files: clean.
- `dart analyze lib test` from `app/`: no issues.
- `flutter test`, the whole suite: 2,481 pass, none fail. An earlier run during M3 had one failure, a line of `member_count_employee_test.dart` that still looked for an older label; the test was corrected and the whole suite run again.
- The run rewrote the dated invoice captures under `docs/reviews/invoice-branding-2026-10-21/pdf/` again; they stay modified in the working tree and must not be committed as they are.
- React admin: not touched; its gates were not run.

### Arabic RTL review

From `app/test/owner_feedback_2026_12_07_capture_test.dart` at 320, 390 and 1440 px, light and dark, at a 130 % font, written to `app/build/owner-feedback-2026-12-07/m3-*.png` (30 images) and looked at: the closing page with «عدّ الموظفين», the switch and the bar rows; the review with an accepted difference; the skip question; the employee's notice and form. At 320 px the bar names were cut by «· عيار N»; the rows now show the name only, and the second look found nothing cut or overlapping in either theme.

### Limits

- Not run on a phone or the emulator, for the reason of M1.
- The employee's form keeps no draft on the device: closing the app before sending loses what he typed (nothing was sent, so nothing is half-saved). A sent count whose reply was lost is sent again with the same key.
- The panel reads the list every 30 seconds and the employee's ledger every minute, so a form given or cancelled shows within that time, not at once.

## M4. Sale and stock

Run on 2026-12-07 on Windows. Decisions in [ADR 0058](../adr/0058-owner-feedback-2026-12-07.md), 16 (B1) and 17 (A1).

### What was built

- B1: «كسر» is a tile of the sale. A scrap line takes a karat and a weight, no count, and is named «كسر عيار N». A sale that holds scrap goes to `post_daily_ledger_trade_v3`, a stored one is retried there, and every other sale keeps the command installed builds use. Edit and delete in the app now go through `review_ledger_trade_change_v2` and `post_ledger_trade_change_v2`.
- A1: in «تحويل كسر إلى مخزون», «سبائك» and «جنيهات» open the shop's own items with a count each; the weight is not typed. The page lists the items, what the scrap loses and what is left of it. The move goes to `post_scrap_to_stock_v2` with the lines and the open day, as one operation; a stored one is retried there. Without the shop's items the page says so and opens nothing.

### Tests written first, and what they showed failing

- `app/test/sale_scrap_lines_test.dart` (4): written before the change and failed to compile (`holdsScrapLines` did not exist); after, all pass. Covers a sale with a scrap line, a standalone return still refusing scrap, and the routing of a new and a stored sale to v3.
- `app/test/scrap_to_stock_lines_test.dart` (5): written before the change and failed to compile (`dayGateway` did not exist). After the change, two runs failed on the test itself: the picker's count box is keyed by the item's place in the list, not by the order of choice, and the picker returns the items lightest first. Both expectations were corrected; the screen was right. Covers 100 g into two of 50, 50 and eight of 10 going below the scrap, an item that changed, no items read, and the request to v2 with its stored retry.
- `app/test/sale_scrap_line_form_test.dart` (1): written after the tile, so it records behaviour and did not show a fault first.
- `app/test/ledger_trade_change_test.dart`: its path check now ends with `review_ledger_trade_change_v2`.

### Development project

Applied to `xchapwvmvoefriqcxtvn` after `list_migrations` confirmed the project:

| File | Hosted version |
| --- | --- |
| `supabase/migrations/20261207120000_sale_scrap_lines.sql` | `20261207084033` |
| `supabase/migrations/20261207120100_scrap_to_stock_lines.sql` | `20261207084717` |

Hosted checks on the test shop of the repository, each one batch that ends in `raise exception 'RESULT …'` so nothing stays:

- `supabase/tests/sale_scrap_lines_hosted.sql`: «RESULT ok: a sale with scrap moves each balance once; retry and mismatch; older commands refuse; reads hold; employee; edit through v2 only; linked return puts scrap back; delete through v2 and v1; below zero». Inside: a ring of 5.00 g and 3.00 g of scrap 21 for 8,000 moves the ring, its piece, the scrap and the cash once each; the shop's lots agree with its balances after every step; the three day reads and the operation read of installed builds hold it. The first run failed at «an employee's sale with scrap: ERR forbidden»: the test employee had no sale grant, so the server was right; the test now checks that he is refused without it and gives it. The second run failed at the delete review with `trade_has_followups`: the sale had a return, which the server rightly keeps from deletion; the test now expects that refusal and deletes a fresh sale. A last case, added while writing ADR 0058 decision 16, deletes a fresh sale through the v1 commands installed builds use; it passed on its first run.
- `supabase/tests/scrap_to_stock_lines_hosted.sql`: «RESULT ok: 100 g into two of 50 and into 50 and five of 10, one operation each; lots by item; retry and mismatch; read by installed builds; below zero; item_changed, duplicate, foreign item, zero, stale day, jewelry; partner without the grant; first command unchanged». A helper read a column under a wrong name and was corrected before the first run, which passed.
- The commands installed builds call: `post_daily_ledger_trade` and `review_ledger_trade_change_v1` still refuse a sale with scrap (`invalid_input`) and the setting is off after every new command; `post_daily_ledger_scrap_to_stock` still moves a typed weight (last case of the second file).

Deployment record: the two versions above, applied 2026-12-07; no Edge Function changed; no data changed outside the rolled-back batches.

### Gates

- `dart format` on the touched files: clean.
- `dart analyze lib test` from `app/`: no issues (one unused import in a new test, removed).
- `flutter test`, the whole suite: 2,503 pass, none fail. The run overlapped the first edits of M5 (a label of the message fields and the invoice PDF); the whole suite was run again at the end of M5.
- The run rewrote the dated invoice captures under `docs/reviews/invoice-branding-2026-10-21/pdf/` again; they stay modified in the working tree and must not be committed as they are.
- React admin: not touched; its gates were not run.

### Arabic RTL review

From `app/test/owner_feedback_2026_12_07_capture_test.dart` at 320, 390 and 1440 px, light and dark, at a 130 % font, written to `app/build/owner-feedback-2026-12-07/m4-*.png` (30 images) and looked at: the sale's grid with «كسر», a scrap line with its weight and karat, the bar picker with two of 50 chosen, the page with the chosen lines and what is left, and the review. Nothing cut or overlapping in either theme.

### Limits

- Not run on a phone or the emulator, for the reason of M1.
- An installed build cannot edit a sale that holds scrap: the server refuses it (`invalid_input`) until the build is updated. Its delete and linked return work.
- An exchange whose new sale holds scrap is not offered (ADR 0058, not covered).
- The page names an item by its label; two active items of one shop with the same label are shown once, as the sale's picker shows them, and the first is used.

## M5. Invoice and message

Run on 2026-12-07 on Windows. Decision in [ADR 0058](../adr/0058-owner-feedback-2026-12-07.md), 18. App only: no migration, no Edge Function, nothing deployed.

### What was built

- B8.1 and B8.2: the invoice PDF of every style (`header`, `compact`, `dark`) has no «إجمالي الوزن» box and no «نسخة رقم … · أُنشئت …» line. The older unbranded PDF had neither and is unchanged.
- B8.3: the default message is his wording, and it opens «أهلاً بحضرتك،» when the sale has no customer name. Renderer version 3.
- B8.4: «اسم العميل» and «اسم المحل» come first as buttons; the other fields sit under «حقول أخرى». The editor shows a field as «{اسم العميل}», tinted, and stores `{customer_name}`.
- Found and fixed while checking: «كسر عيار 21» printed as «عيار21» on the invoice. A short name with digits is now set word by word.

### Tests written first, and what they showed failing

- `app/test/invoice_b8_test.dart` (11): written before the change. It first failed to compile (`messageTextForEditor` did not exist). With those two functions added and nothing else, it ran and failed for the expected reasons: all six PDFs (three styles, sale and purchase) still held «إجمالي الوزن», the two default-message tests found the old text, and the editor test found no field buttons. After the change all pass. The assertion «كسر عيار 21» was added once the missing space was seen in a capture; with the fix switched off it fails («عيار21»), with it on it passes. Covers the PDF of every style, the default message with and without a customer name, a saved message rendered as before, the conversion of fields both ways (doubled braces kept), and the editor storing `{customer_name}{shop_name}` after a tap on «اسم المحل».
- `app/test/invoice_message_widget_test.dart`: three expectations follow the change. The editor now shows `{الإجمالي}` where it showed `{total}` (the saved text is still `{total}`, now checked too), and the keyboard test passes the two new buttons before «حقول أخرى».
- The glyph test of ADR 0057 (`pdf_glyph_slot_test.dart`) and the other invoice and message tests pass unchanged.

### Gates

- `dart format` on the touched files: clean.
- `dart analyze lib test` from `app/`: no issues (one unneeded import in a new test, removed).
- `flutter test`, the whole suite: 2,532 pass, none fail. One run after M6 covers M5 and M6 together; the earlier run during M5 had one failure, `invoice_whatsapp_share_test` still expecting the old default message, fixed before this run.
- The run rewrote the dated invoice captures under `docs/reviews/invoice-branding-2026-10-21/pdf/` again; they stay modified in the working tree and must not be committed as they are. They now show the invoice without the box and the line.
- React admin: not touched; its gates were not run.

### Arabic RTL review

- The message page at 320, 390 and 1440 px, light and dark, at a 130 % font (`app/build/owner-feedback-2026-12-07/m5-message-page-*.png`, 6 images). The first look found the editor's label touching the saved-time line above it, an older spacing; 12 px was added and the second look found nothing cut or overlapping.
- The three invoice styles, a sale of a ring and a scrap line, rasterized at 1080 px wide, about a phone screenshot (`m5-invoice-*.png`): the payment box spans the width, the thanks line closes the page, and «كسر عيار 21» reads with its space after the fix.

### Limits

- Not seen on a phone and not sent through WhatsApp.
- Installed builds keep the old invoice and the old default message until they are updated.
- A name with digits longer than 40 characters is still set in one run and may lose a space; none of the shop's own names is that long.

## M6. Audit-trail detail

Run on 2026-12-07 on Windows and on development `xchapwvmvoefriqcxtvn`. Decision in [ADR 0058](../adr/0058-owner-feedback-2026-12-07.md), 19.

### What was built

- Server: `private.audit_trail_detail_v1` writes one line per entry from the operation's stored payload and audit details (items, karat, grams, pieces, total, payment by the shop's own method names, transfers, scrap into stock, edits as «كان: … · وصار: …», debts, repair fees, closes, corrections). `list_shop_audit_trail_v2` returns v1's page with `detail` added to each entry. v1 is unchanged.
- Found on development and fixed: the nine opening entries had no line because an opening stores no payload. The opening's line is now read from its journal postings (stock and scrap in grams, cash in pounds).
- App: the audit trail reads v2, keeps `detail` (null, or a non-empty text; anything else fails the page as a broken answer), and shows it as the card's second line.

### Tests written first, and what they showed failing

- `app/test/audit_trail_detail_test.dart` (5): written before the change; it failed to compile (`AuditTrailEntry` had no `detail`). After the change all pass. Covers a detail kept, a null and a missing key read as none, an empty or non-text detail refused, the read going to `/rest/v1/rpc/list_shop_audit_trail_v2`, the line under the title and above the actor, no line for an entry without one, and a long edit line at 320 px and a 130 % font without overflow. The first run of the gateway case failed in the test itself (the mocked response had no request attached, which the Postgrest client needs); fixed in the test.
- The existing audit-trail tests (decode, screen, capture) pass unchanged.

### Hosted checks

- Migrations applied: `audit_trail_detail` (version `20261207091223`) and `audit_trail_opening_detail` (version `20261207091711`). The first attempt of the second failed to parse (`pg_catalog.overlay … placing` is not valid; `overlay` is SQL syntax) and changed nothing; the file now splices with `substr`.
- `supabase/tests/audit_trail_detail_hosted.sql`, one batch as the owner of «ahmed», rolled back by its final exception: `RESULT ok: formats; a sale, an edit (was and became), a transfer, scrap into two bars, a skipped close; a daily note copies nothing; v2 is v1 plus the detail with the same order, cursor and filter; nothing private; access as v1`. Its first run failed on the test's own expectation for scrap into stock, which repeated the karat; the server says it once, and the expectation was corrected.
- The opening case added to that file afterwards was run on its own as a read: 9 openings on development, 0 whose line differs from its postings. Six openings of all zeros have no postings and no line; three now have one.
- Development-wide, counts only: 247 entries, 228 with a line, none holding a phone-shaped number, the longest 232 characters. Without a line: opened days, the three daily-note actions, and the six zero openings.
- Access: a partner without «سجل العمليات» and an employee are refused (`forbidden`); a partner holding it reads the line.

### Gates

- `dart format` on the touched files: clean.
- `dart analyze lib test` from `app/`: no issues.
- `flutter test`, the whole suite: 2,532 pass, none fail (the same run as M5's).
- React admin: not touched; its gates were not run.

### Arabic RTL review

- The audit trail at 320, 390 and 1440 px, light and dark, at a 130 % font (`app/build/owner-feedback-2026-12-07/m6-audit-detail-*.png`, 6 images): a sale, an edit, scrap into two bars, and a daily note without a line. The line wraps under the title in both themes; nothing is cut or overlaps. Weights and amounts keep their digits together; at 390 px dark the scrap line breaks after «سبيكة 50 ·», which reads correctly right to left.

### Deployment record

- 2026-12-07, development `xchapwvmvoefriqcxtvn` only: `20261207091223 audit_trail_detail`, `20261207091711 audit_trail_opening_detail`. No data written outside rolled-back batches. Nothing deployed elsewhere; no Edge Function.

### Limits

- Not seen on a phone.
- An older operation is described from what it stored; a kind that stored less says less.
- The line is the server's Arabic; the app shows it as sent and reads nothing from it.

## M7. Admin panel

Run on 2026-12-07 on Windows and on development `xchapwvmvoefriqcxtvn`. Decisions in [ADR 0060](../adr/0060-admin-dates-email-places.md), which amends ADR 0032.

### What was built

- A2.4: on a shop's page, «تعديل تاريخ البدء وتاريخ الانتهاء» with two dates and a reason. Server command `admin_set_subscription_dates_v1`, idempotent by its request key, recorded in the admin audit log under the new family «مدة الاشتراك» with the old and new dates.
- A2.5: the email with the phone, through `admin_get_subscriber_contact_v2`, same permission and same reveal record as v1.
- A2.6: «المتاجر حسب المكان» on the overview, from `admin_get_place_figures_v1`. The three stored governorate forms are read as one list.

### Tests written first, and what they showed failing

- Admin, written before the code: `src/subscribers/SubscriptionDates.test.tsx` (8), `src/overview/PlaceFigures.test.tsx` (4), and new cases in `SupabaseSubscriberContactGateway.test.ts`, `SubscriberContactReveal.test.tsx` and `src/audit/AuditGateway.test.ts`. The first run failed 5 of 5 files: the new modules did not exist, the reveal still called v1, a reply without `email` was accepted, and the audit parser refused `subscription_dates_changed`. After the code, two expectations were wrong in the tests themselves and were corrected: the browser names SA «المملكة العربية السعودية», and «غير مسجّل» also matches the location's «غير مسجّلة».
- The visual review then changed two things, each with its test kept green. The date-and-time fields clipped their «ص/م» at 390 px with a 130 % font, so they became date fields that keep each date's time of day (`fromLocalDate`); and the email wrapped at its hyphen beside its label, so it moved to its own left-to-right line.
- Server: `supabase/tests/admin_dates_email_places_hosted.sql`. It was written before the migration was applied but first run after it, so it was not seen failing against the old schema.

### Hosted checks

- Migration applied: `admin_dates_email_places`, hosted version `20261207092701`.
- `supabase/tests/admin_dates_email_places_hosted.sql`, one batch with a throw-away platform admin and a throw-away user, writing only to «ahmed», rolled back by its final exception: `RESULT ok: dates refused to a non-admin and the shop owner; end before start, empty reason, no key and unknown shop refused; changed, recorded with old and new and the reason, seen by the shop's app; a retry replays and another change under the key is refused; in the admin log under subscription with its shop; email shown with the phone, reveal recorded, v1 unchanged, refused without the permission; four forms of a governorate read as one; every shop counted once (18 shops)`.
- Development, counts only: 18 shops; 15 Egyptian shops matched to a governorate, 1 Egyptian shop under «غير محدد» (a hand-typed test region), 2 shops in other countries.

### Gates

- `npm run lint` (oxlint): clean.
- `npx tsc -b`: clean (one type error in a new test was fixed first).
- `npx vitest run`: 32 files, 260 tests, all pass.
- Flutter: not touched in M7; the suite was last run after M6.
- `npm run build` was not run (opt-in, not asked).

### Arabic RTL review

In the browser pane, through `admin/harness/m7-admin-2026-12-07/` with made-up data and no server:

- The overview's «المتاجر حسب المكان» at 1440 px light and 390 px dark with a 130 % font: the two lists sit side by side on a wide screen and stack on a phone; names on the right, counts on the left; «غير محدد» last.
- The shop page at 390 px dark (130 %), 320 px light (130 %) and 1440 px dark: the dates form, its pending state («جارٍ الحفظ…» with the fields disabled), its success («تم تعديل تاريخي الاشتراك.», after which the page shows the new end at the same hour), and its failure («لم يُؤكَّد الحفظ…»). The revealed contact shows the email whole on its own line.
- Not captured to files; the harness reproduces each state (`?theme=`, `&scale=1.3`, `&page=shop`, `&dates=fail`, `&places=fail`).

### Deployment record

- 2026-12-07, development `xchapwvmvoefriqcxtvn` only: `20261207092701 admin_dates_email_places`. No data written outside the rolled-back batch. The admin frontend is not published.

### Limits

- Not seen by the owner; the admin frontend is not published.
- Stored governorate forms are left as they are.
- An older admin build cannot read a log page that holds a date change until it is updated.


## Q6. The card «تم تأكيد الأرصدة الافتتاحية / تعذر تحديث الدفتر بعد التأكيد»

Date: 2026-12-07. Asked by the developer on 2026-12-07 (not the owner's words): before M8, list every path that draws the card and say whether it can appear when the server never confirmed the opening; fix it with a regression test or say plainly that it cannot be reproduced.

### Every path to the card

The card's words were removed on 2026-11-18 (`cb318d8`). The build before that drew it, and the current build draws its successor «تم فتح الدفتر / تعذر تحديث الدفتر. أعد المحاولة.», from one phase only: `LedgerPhase.refreshFailed`, set from one flow result only: `OpeningRefreshFailed`. That result comes only from `OpeningFlowCoordinator._finishCommitted`, which runs only after one of these:

1. `confirm_opening_balances` answered `ok: true` with an operation id, a business-day id and a date (`ConfirmCommitted`), on the first send or on a resend of the same key;
2. `get_opening_status` answered `completed` with an operation id (`StatusCompleted`);
3. the device holds a stored attempt marked `acknowledged`, which is written only after 1 or 2.

On the server, 1 and 2 exist only when `financial_command_requests` holds the request, and that row is written in the same transaction as the opening operation. The same holds in the build of 2026-11-17 (checked from `cb318d8^`).

### What the records show (dev, read-only, counts only)

- Two shops on dev carry the name of the screenshot: one with the Arabic name, created 2026-10-07, and one with the Latin name, created 2026-10-13. M0 joined them; they are two shops with two emails.
- The Arabic-named shop redeemed its code on 2026-11-17 at 15:47 UTC and its opening was committed at 15:49:58, as operation 1. This is the shop of the fault of 2026-11-17 ([its validation record](owner-feedback-2026-11-17-validation.md), which found "the affected shop's opening is committed") and of the screenshot. It has 17 operations, the last on 2026-12-03.
- The Latin-named one is the shop of the old email of B6: its code was redeemed on 2026-12-05 at 15:48. It has never had an opening request, a business day, an operation or a ledger account; nothing was removed (its only rows are its profile, membership, period, code, sync signal, default coins and bars, and two identity events).

So the card did not appear over a shop that had no opening on the server. It appeared in the shop whose opening the server had confirmed, and that is the fault fixed on 2026-11-18. In the Latin-named shop the card cannot be drawn by any build: there is no request for any of the three paths. What he saw there on 5 December is not in any record. The nearest lead is the one M2 fixed (a refused shop read that was never read again), and the server logs of that day are gone.

### The one current path without an opening on the server, fixed

Path 3 trusts the device. A stored `acknowledged` attempt can outlive the server's opening: the app is closed between the acknowledgement and the read, and the shop is then reset (ADR 0059, M8). On the next start the read shows no opening and the card returned on every retry, with no way out.

- Fix, `app/lib/src/features/daily_ledger/application/opening_flow.dart`: when the read after an acknowledgement answers and shows no opening, the app asks `get_opening_status` for the stored key once. Only an explicit `absent` drops the stored attempt; the ledger is then shown as the server holds it (the owner's app opens the day as for a new shop). `completed`, an unknown answer, a failed status call, or a failed read keep the stored attempt and the card with «إعادة المحاولة». Nothing is posted by this check.
- Tests, `app/test/opening_refresh_after_confirm_test.dart` (3 new): a stored acknowledgement the server does not know is dropped and shows the ledger, with no confirm call; `completed` and an unknown status keep the card and the record; a failed read keeps the record and does not ask for the status. The first failed before the fix with `OpeningRefreshFailed`.

No server change; nothing deployed.

### Gates

- `dart format` on the two files: clean. `dart analyze lib test`: no issues.
- `flutter test test/opening_refresh_after_confirm_test.dart test/daily_ledger_flow_test.dart`: 26 passed.
- Full `flutter test --no-pub`: 2,534 passed, 1 failed: the term guard found «UTC» in the M7 admin test `admin/src/audit/AuditGateway.test.ts` (an argument, not copy). That argument is now `Africa/Cairo`; the guard and the file's vitest tests pass on rerun. The full suite was not run again.

## M8. Account deletion and reset

Run on 2026-12-07 on Windows and on development `xchapwvmvoefriqcxtvn`. Decisions in [ADR 0059](../adr/0059-account-deletion-and-reset.md), with the `AGENTS.md` amendment. Built only after the developer's answers of 2026-12-07 to decisions 1 to 3 and questions 2 and 3 (not the owner's words).

### What was built

- Server, migration `20261207150000_shop_account_removal`: the request table `shop_account_requests` (one open request per shop); the owner's commands (request, cancel, read); the panel's list and rejection; the service-only executor, opener and finisher; the written table list `private.shop_data_tables` (91 tables, with what a deletion and a reset do to each); the guard `private.shop_scoped_tables_unlisted()`; the purge marker read by nineteen trigger functions; `confirm_opening_balances` reusing a kept payment method after a reset; the platform audit family `shop_account`.
- Edge Function `shop-account-action`: checks the caller is a platform admin, then the admin's own password with Auth, then runs the executor and removes the R2 and legacy-bucket media, answering `media_pending` when some remain.
- App: «تصفير الحساب» and «مسح الحساب» in «المزيد» → «الحساب والدعم», owner only (`features/account_removal/`).
- Panel: «طلبات مسح الحسابات وتصفيرها» at the top of «المشتركون»; «مسح الحساب وتصفيره» on a shop's page; the password and reject dialogs; the log family «مسح الحسابات وتصفيرها» (`src/shopAccounts/`, `src/audit/`).

### Tests, and what they showed failing

In M8 the server, the function and both clients were written before their tests, not test-first; this is recorded as a departure from the plan's way of working.


- Edge Function, `supabase/functions/shop-account-action/handler_test.ts` (9). Deno is not installed here; the tests ran under Node 24's type stripping with a local shim, and pass.
- App, `app/test/account_removal_test.dart` (21): the strict reading of the server's answer and its refusals; the page says what goes and stays; one send, only after the tick; an unanswered send retried with the same key; another open request shown in its place; cancel, a cancel the panel had already answered, an executing request with no cancel; a rejection's reason; a finished reset; a failed load and its retry; a refused caller; 320 px at a 130 % font in light and dark; the owner sees both entries and opens one, while a partner holding every page and an employee see neither. The first run failed 8: six on `pumpAndSettle` (the pending banner spins) and two on the lazily built list at 320 px. Both were test-side, and were fixed in the test.
- Panel, `admin/src/shopAccounts/ShopAccount.test.tsx` (13) and two cases in `admin/src/audit/AuditGateway.test.ts`: the contract and refusals; the Supabase gateway's calls and the function's refusal body; approval with the password, a wrong password, one approval in flight, a partial run finished in the same dialog, rejection with a reason checked for length, an empty list and a lost session; deletion and reset from the shop page, the reset retried with the same key, and another open request refused. One test first clicked a disabled button (refused by the test library) and was changed to a second Enter.
- Server, `supabase/tests/shop_account_removal_hosted.sql`: written after the migration. Run on 2026-12-07 after the developer's approval; five runs failed, each on the test itself, and the sixth passed (below).

### Hosted checks

- Migration applied: `shop_account_removal`, hosted version `20261207111034`. After applying: no shop-scoped table unlisted; nineteen guarded trigger functions; 91 tables ordered, deepest depth 4; `confirm_opening_balances` patched.
- Edge Function deployed: `shop-account-action` version 1 (`verify_jwt = false`, gated by the apikey and the bearer as `owner-register`). Smoke: POST without an apikey → 401 `unauthorized`; OPTIONS → 204.
- `supabase/tests/shop_account_removal_hosted.sql`, run on 2026-12-07 after the developer's approval, one batch on two made-up shops, rolled back by its final exception: `RESULT ok: deleted and reset two made-up shops; «ahmed» rows 1401 unchanged`. It checked:
  - every shop table is listed, and the executor, opener and finisher and the request table are closed to clients;
  - a partner and a stranger cannot ask, and a bad kind is refused;
  - a retry is the same request; the same key with the other kind and a second open request are refused; asking removes nothing;
  - cancel; the admin's list; a short reason is refused; the rejection is recorded and the owner sees its reason; a rejected request cannot be cancelled;
  - the executor refuses a non-admin; a deletion returns its two media keys and removes the owner's and the partner's sign-ins; a rerun returns the same keys; finishing twice is the same;
  - no uuid column in `public`, `private` or `auth` holds the deleted shop's or its owner's id; the platform audit holds «محل تجريبي», 2 sign-ins and 1 operation; the owner's email registers again;
  - an admin-started reset: the same key is the same request, an unknown shop is refused, and the owner cannot ask while it is open; it returns one media key (the note image); it is recorded with origin `admin`; the ledger reads `uninitialized`, with no operations and no postings; the owner, the period, the four payment methods (the renamed one by its name), the logo and the coins stay; the owner sees the reset done; the ledger opens again and its deferred journal checks pass;
  - «ahmed» unchanged (1,401 rows across the listed tables); no purge marker left; the append-only rule still refuses a delete outside a purge.
- The five failed runs, each fixed in the test: the made-up media rows lacked `verified_at`; every request in one transaction shares one `now()`, so the earlier ones are aged to make «the latest» well defined (in use each request is its own transaction); a jsonb comparison lacked a cast; and the default payment-method names (not empty) were expected wrongly. The fifth, `journal_imbalance` on the reopening, came from the executor's `set constraints all immediate` lasting for the rest of the test's single transaction. In use the opening is its own request with its checks deferred as declared. The test now restores deferred mode, opens, then runs the deferred checks at once.
- Afterwards, on development: no `m8-` test user, no request, no `shop_account` audit row and no purge marker remain.
- No run touched the owner's shops or «ahmed».

### Gates

- `dart format` on every touched Dart file: clean (0 changed). `dart analyze lib test`: no issues.
- Full `flutter test --no-pub`: 2,574 passed, none failed (this also reran the Q6 change and the term guard).
- `npm run lint` (oxlint): clean. `npx tsc -b`: clean. `npx vitest run`: 33 files, 275 tests, all pass. A first run while the Flutter suite was running timed out four tests in untouched panels (help, app version, support); all four pass on the rerun with the machine idle.
- Edge Function handler: 9 tests pass under Node 24 (Deno is not installed here).
- `npm run build` and release builds were not run (opt-in, not asked).

### Arabic RTL review

- App, from captures `build/owner-feedback-2026-12-07/m8-*` (`app/test/owner_feedback_2026_12_07_capture_test.dart`), light and dark at 320, 390 and 1440 px with a 130 % font: the reset page before sending, the deletion page with a rejection above it, and the pending reset. Text wraps inside its card at 320 px; the checkbox sits at the start of its line; the send button is full width in the error colour and greyed until the tick.
- Panel, in the browser pane through `admin/harness/m7-admin-2026-12-07/` with made-up data and no server: the request list at 390 px light (130 %), the approve dialog with a wrong password («كلمة المرور غير صحيحة. لم يُنفذ شيء.») and then success («تم مسح حساب «…».», the request gone from the list); the shop page at 1440 px dark (130 %) with «مسح الحساب وتصفيره» and its dialog. In dark mode the dialog's edge did not show on the shop page's card of the same colour; it now has a `divider` border.

### Deployment record

- 2026-12-07, development `xchapwvmvoefriqcxtvn` only: `20261207111034 shop_account_removal`; Edge Function `shop-account-action` version 1. No data written outside the rolled-back batch. The admin frontend is not published; no app build was made or sent.

### Limits

- No admin has sent a real password through the function and it has deleted no R2 object yet; the R2 DELETE signing reuses `r2-media`'s `presign` with the method widened.
- Offline drafts held by an app for a shop that is then reset stay pending until the server refuses them.
- Not seen by the owner.

## Acceptance walkthrough

Started 2026-12-07. The aim: see on a running app that each thing the owner asked or reported in the notes of 2026-12-07 behaves as he said, and fix what does not. The checklist below is read from the Arabic transcripts in the plan's appendix, not from the plan's summaries; one line per thing he asked or reported. Screenshots go to `app/build/owner-feedback-2026-12-07/walkthrough/` (not in the repository). No credential, customer name, phone or email is written here.

Setup: the debug app (`flutter build apk --debug --dart-define-from-file=config/local.json`, pointed at development `xchapwvmvoefriqcxtvn`) on the Pixel 7 emulator (`emulator-5554`); the admin panel from its dev server in the browser pane. No release build, no `npm run build`, nothing published or sent.

### Checklist

| # | His words | What must be seen |
| --- | --- | --- |
| A1.1 | «مش ظاهرلي غير صنف السبائك … المفروض يظهرلي الأصناف اللي موجودة عندي» | «تحويل كسر إلى مخزون» from scrap 24 → «سبائك» lists the shop's own bar items |
| A1.2 | «مش ظاهرلي غير عدد الوزن بالجرام بس وعدد القطع» | items are chosen with a count; the weight is not typed |
| A1.3 | «هيخصم من الكسر الجرامات اللي أنا عاوز أزودها في الأصناف» | scrap 24 goes down by the chosen items' weight, the items go up |
| A1.4 | «عندي 100 جرام في الكسر … عاوز أخليهم في اتنين في الـ 50» | 100.00 g of scrap 24 becomes two bars of 50.00 in one operation |
| A2.1 | «مسح الحساب مش موجود» | the owner can ask for the deletion of his account from the app |
| A2.2 | «أعمل ريستارت للحساب إن هو يتصفر كل حاجة» | the owner can ask for a reset |
| A2.3 | «ياخد موافقة من الأدمن بانل … يا إما يتصفر يا إما يتمسح» | nothing happens until the panel approves; the panel can approve or reject |
| A2.4 | «بالنسبة للأدمن بانل … الحاجتين دول عاوزهم برضو» | the panel itself can reset or delete a shop |
| A2.5 | «عاوز أمدله تلات أيام كمان … أعمل تعديل لتاريخ البدء وتاريخ الانتهاء» | the panel edits a shop's start and end dates; the app follows |
| A2.6 | «الإيميل عاوزه يبان» | the panel shows the shop's email |
| A2.7 | «كام واحد في كل محافظة … لو ظهرلي محافظة البحيرة يظهرلي في واحد» | the overview counts shops per Egyptian governorate |
| A2.8 | «لو بره مصر يظهرلي الدول بس» | shops outside Egypt are counted by country |
| A3.1 | «لما أطول شوية في صفحة الدفتر بتقفل لوحدها … بيقولي … حاول مجدداً» | a ledger left open through a network cut stays on screen and recovers by itself |
| A3.2 | «معرفش دي من النت ولا في حاجة … تتأكد منها» | the cause is named (recorded in M0 and M2) and seen on the device |
| A4.1 | «مش باين إيه اللي بتاع العدد وإيه بتاع الوزن» | in «تقفيل اليومية» with weights on, the rows read «العدد» and «الوزن» |
| A4.2 | «لو دخل 1.05 يبقى تمام، أو لو دخل 1.15 يبقى تمام … 5 مللي فوق و5 مللي تحت» | against a book of 1.10: 1.05 and 1.15 accepted, 1.04 and 1.16 refused |
| A4.3 | «تتعمله تمام بس متتغيرش من الجرد» | after a close at 1.15 the book still says 1.10 |
| A5.1 | «عيار 14 أو عيار 22 دول مش موجودين في التقفيل اليومية» | 14 and 22 can be counted |
| A5.2 | «يدوس في يوجد … عيار 14 و22 ويظهرله جدول تاني لكن ما يزحمش الدنيا» | a switch «يوجد عيار 14 و22» shows a second table; off, the page shows 18 and 21 only |
| A6.1 | «المفروض يظهر الأنواع اللي أنا مدخلها … بتاعة السيستم أو العميل مدخلها زيادة» | the count lists every bar and coin item, the base ones and his own |
| A6.2 | «عشان يدخل الأعداد بتاعتها» | each item has its own count box |
| A7.1 | «يظهر أسماء الموظفين … تشيك بوكس لموظف» | «تقفيل اليومية» lists the employees with a tick each |
| A7.2 | «فأحمد يظهرله في الموبايل الجدول ده يقفل عليه اليومية» | the ticked employee's phone shows the count form |
| A7.3 | «مش عاوز … أحمد يكون عنده … خاصية تقفيل اليومية … ممكن يقفل يومية ويبوظ الدنيا» | no standing permission: the form is for that day only, and he sees no balance |
| A7.4 | «الرسالة دي تتوجه من صاحب المحل … بيبعت مسدج فتظهرله … الفورم» | the employee is told the owner sent him the form |
| A8 | «في حاجات بسيطة … هقولهالك نقطة نقطة» | greeting; nothing to see |
| A9.1 | «اشتريت … ربع جنيه ونص جنيه وجنيه بيظهرلي … تلات رسايل» | buying three coins shows one sheet, not three |
| A9.2 | «تظهرلي رسالة واحدة وأعمل تشيك … أخلي الربع ماشي والنص ماشي ومش عاوز الجنيه» | each coin has a tick; an unticked one goes to scrap, the ticked ones to coins |
| A9.3 | «هل تريد إضافة الربع في خانة الربع … عشان معرفش هي أصلاً ترتيبها إيه» | the sheet names each line |
| A9.4 | «وكذلك برضو السبائك هتلاقي نفس المشكلة» | the same one sheet for bars |
| A10.1 | «المفروض يظهرلي الأنواع اللي أنا عاملها إضافة في السبائك» | the purchase picker shows the shop's own bar items |
| A10.2 | «عاوز أشتري سبيكة 50 ملقتش خانة الـ 50 مع إني أنا مزودها» | his 50 is there, also when the network is slow or cut while the picker opens (it waits or says it could not read, never the ready list); also on the edit and exchange paths |
| A10.3 | «ربع ونص وجرام و2.5 و5 و10 و20 و30 وأونصة … و50 ولحد 100 … يتضافوا كحاجة أساسية» | the base bars 0.25 to 100 are in every shop |
| A10.4 | «وأعتقد برضو في البيع … ملقتش لحد الـ 100» | the same items in the sale picker |
| B1.1 | «في دفتر البيع … خيار الكسر مش موجود أنا عاوزه برضو يتضاف» | the sale picker has «كسر» |
| B1.2 | «ويخصم من الكسر، زيه زي … بيع الكسر من الإجراءات السريعة» | the scrap of that karat goes down by the weight sold |
| B1.3 | «بس هيكون لعميل عادي» | the scrap line sits in an ordinary sale with its customer and invoice |
| B2 | «دي النقط … اللي أنا لفت انتباهي ليها» | closing remark; nothing to see |
| B3.1 | «كان في رقم حسابات مش مظبوط» | reported without a figure; M0 found nothing stored inconsistent; nothing to see beyond B3.2 |
| B3.2 | «الأوديت تريل كاتب إدخال وزنة … المفروض يبان التفاصيل أنا دخلت إيه والرقم بتاعه» | «سجل العمليات» shows, under each entry, what was entered and its figures |
| B3.3 | «الأوديت تريل عامة المفروض يبين تفاصيل أكتر من كده» | the same for every kind of operation made in this walkthrough |
| B3.4 | «لو ضغطت على الزرار مرتين … ما يعملش عملية مرتين ويخصم مرتين» | confirm pressed twice quickly on a sale: one operation |
| B4.1 | «لو عملت عملية وفجأة طلعت من الأبلكيشن … هيحصل إيه؟» | confirm, kill the app at once, reopen: the operation shown once, saved or pending, never twice |
| B5.1 | «العملاء دول مش حقيقيين … زرار أعمل ديليت ليه» | a shop's page in the panel has a delete button |
| B5.2 | «ويأكد عليا مثلاً بالباسورد» | the delete asks for the admin's password and a wrong one does nothing |
| B5.3 | «يتشال ويتشال من الأبلكيشن كله» | after the delete, the shop's sign-in no longer opens anything |
| B6.1 | «مسجل بإيميل قديم … عملت الكود … أول ما دخلت بيقولي البيانات مش موجودة … ما اتحلتش غير لما عملت إيميل جديد» | signed in before the code is redeemed, then the code redeemed: no screen says the data is missing or stays stuck |
| B7.1 | «لو … ما قفلتش اليومية جيت أفتحه تاني يوم هلاقي الدفتر بتاع اليوم اللي قبليه؟» | an answer: a day left open stays open with its operations (seen on a shop whose day is older than today) |
| B7.2 | «يدوس تخطي ومع قفل اليوم وخلاص من غير ما يتمم العدد أو الأوزان» | «تخطي وتقفيل اليوم» closes the day without a count, balances unchanged |
| B8.1 | «ألغي … الجدول الصغير بتاع مجموع الأوزان … على الجنب على الشمال» | the invoice PDF has no weight box |
| B8.2 | «الفاتورة رقم واحد أُنشئ … مش عاوزها … عاوز لحد شكراً لتعاملكم معنا» | the PDF ends at the thanks line, no copy line |
| B8.3 | «أهلاً أستاذة منى مثلاً اسم العميل ويسعدنا التعامل مع محلات [اسم المحل] وشكراً لتعاملكم معنا» | the default message is his wording, with and without a customer name |
| B8.4 | «ممكن يتعدل عليها يتعمل لها كاستمايزيشن» | the message can be edited and saved |
| B8.5 | «اسم العميل اسم المحل خانة زي مثلاً ميتا» | «اسم العميل» and «اسم المحل» are buttons that insert a field shown by its name |
| B9.1 | «في العدد بيقبل بوينتات … لو داس بوينت أو كومة ما يتقبلش أو ما يتكتبش» | on the keypad, a count writes neither the point nor the comma |
| B9.2 | «الكيبورد لازم يبقى إنجليزي … لو اتعمل عربي ما يرضاش يكتب» | the field holds English digits only (built: an Arabic digit is written as English) |
| B9.3 | «في ليبيا بيظهرله الكومة … ما تنفعش لازم دوت» | with a keypad that offers a comma, the comma in a weight is the decimal point |
| shot | «تم تأكيد الأرصدة الافتتاحية — تعذر تحديث الدفتر بعد التأكيد.» | the old fault of 2026-11-17; nothing to see on the current build beyond A3 and B6 |

### Compared with the plan's section 9

Every line above has a row in section 9, except the two remarks with nothing to do (A8, B2). What the table leaves out or says differently:

- **B9.2.** The table says «English digits … done by conversion». His words ask for refusal: «لو اتعمل عربي ما يرضاش يكتب». Conversion is the developer's decision 5, still marked pending the user. It belongs in the list of readings below, not under «done».
- **A10.3.** The table says «no 30 (question 1)». He says «و20 و30 وأونصة». Question 1 was answered by the developer, not by him; a reading.
- **A4.2.** The table says «±0.05 accepted». He says «5 مللي», with 1.05 and 1.15 against 1.10. The numbers fit 0.05 g; the word «مللي» is read, not his. A reading.
- **A7.2.** The table says «he gets the form». His words go further: «الجدول ده يقفل عليه اليومية», the employee closes the day with it. That is the developer's answer to question 4 (a matching count closes). It agrees with his words, but the table does not say it.
- **B1.3.** «لعميل عادي» — the sale to an ordinary customer, with its invoice — has no row of its own; it is part of B1.
- **B6.** The table counts B6 as settled through Q6. Q6 settled the screenshot's card, which is a different shop. What he saw after the code in the shop of the old email was never reproduced; only its lead (a refused page never read again) was fixed in M2. It stays open until seen on the device.
- **B3.2.** He reads the entry as «إدخال وزنة»; the plan reads the stored title as «إضافة مخزون». Either way the entry said nothing about the item; the detail line is what he asked for.

### How it was run

- The test shop «DirectOpen1118» on development, signed in as its owner from an earlier session on the emulator; no password was typed by the walkthrough. The owner's shops were not opened and not read.
- Every figure below was read back from development read-only (`ledger_account_balances`, `financial_operations`, `business_days`, `invoice_presentation_revisions`). The closing book was read once as the shop's owner inside a transaction that was rolled back.
- Typing was done on the Gboard keypad (English, «العربية (ليبيا)», «العربية (مصر)»). `adb shell input text` drops a typed «.» before Flutter sees it («3.00» arrives as «300»); every weight below was typed on the keypad instead, where «3.00» stays «3.00».
- The emulator was in the dark theme. Key screens were taken again in the light theme («المظهر الفاتح»), then the dark theme was restored.
- What the walkthrough wrote on the test shop: purchases #34, #38 and #41, sales #35 to #37, #46 and #47, the move of scrap to bars #39, one inventory addition #40 (two rings of 21, 10.50 g), the close of the day of 28 November at a count of 1.15 (#42), one new day opened and closed without a count (#43, #44), a day opened after that and left open (#45), and a made-up customer «TestCustomerB13». The invoice message and the invoice address were changed and set back (message revision 2: the default; appearance revision 2: no address).

### Results

| # | Seen | Result |
| --- | --- | --- |
| A1.1 | «تحويل الكسر إلى مخزون» from «إجراءات سريعة», scrap 24 «المتاح: 100.00 جرام»; the tile «سبائك» opens «السبائك والأعداد» with his bars 0.25 … 100.00 | pass |
| A1.2 | 50.00 chosen, «زيادة العدد» to ×2, «الوزن: 100.00 جرام»; no weight typed | pass |
| A1.3 | «ينقص الكسر: 100.00 جرام · عيار 24», «يتبقى من الكسر بعد التحويل: 0.00 جرام»; server: scrap 24 100.00 → 0.00, bars 10 → 12 pieces and 152.00 → 252.00 g, cash unchanged | pass |
| A1.4 | one operation (#39): «تمت إضافة الكسر إلى المخزون / أكد الخادم التحويل. النقدية لا تتغير.» | pass |
| A2.1, A2.2 | «تصفير الحساب» and «مسح الحساب» are in «المزيد» → «الحساب والدعم»; the reset page says what goes and what stays and needs the tick «فهمت أن التصفير لا يمكن التراجع عنه.» before «إرسال طلب التصفير» | entries seen; sending a request not run (needs the user's yes) |
| A2.3 – A2.8 | — | blocked on a platform-admin sign-in in the panel (the user's own) and, for an approval, the user's yes to a made-up shop |
| A3.1 | before the fix: network cut 75 s, or the app held more than a minute in the background, and the ledger was replaced by «خدمة المتاجر غير متاحة الآن. حاول مجددًا.» with «إعادة المحاولة»; an open sale form became a dead page titled «تعديل العملية». After the fix: the ledger stays with «تعذر تحديث الدفتر» and recovers by itself about 25 s after the network returns; a sale form survives 85 s in the background | failed, fixed and seen |
| A3.2 | cause: the shop list read every minute and on return to the app (`ShopAccountsGate`) dropped the open shop on any failed read; Android 16 blocks an app's network while it is in the background, so every return after a minute failed | named and seen |
| A4.1 | «إدخال الأوزان (اختياري)» on: under each item a «العدد» row and a «الوزن» row | pass |
| A4.2 | scrap 24 book 1.10, every other row filled to the book: 1.16 and 1.04 → «يوجد فرق بين العد الفعلي والأرصدة المسجلة في غير الأرصدة التي بالسالب. صحح الفرق قبل التقفيل.»; 1.05 and 1.15 → «الأعداد والنقد والكسر والأوزان المدخلة تطابق الدفتر …» | pass |
| A4.3 | «تأكيد تقفيل اليومية» at 1.15: the day closed; scrap 24 on the server still 1.10 | pass |
| A5.1, A5.2 | «يوجد عيار 14 و22» off: 18 and 21 only; on: a second table «عيار 22 / عيار 14» with «العدد» and «الوزن» | pass |
| A6.1, A6.2 | «جنيهات وسبائك»: ثمن جنيه, ربع جنيه, نصف جنيه, جنيه, 0.25 … 100.00 جرام, one count box each | pass |
| A7.1 | «عدّ الموظفين» lists the shop's employee with a tick and «إرسال نموذج العد» | seen; the rest blocked |
| A7.2 – A7.4 | — | not seen on a device. On 2026-12-07 the developer accepted these as proven by `supabase/tests/member_closing_count_hosted.sql` and `app/test/member_count_employee_test.dart`: the test shop's employee password was never kept, and the owner will see the form on his own phone |
| A9.1 – A9.4 | three coins bought: one sheet «إضافة إلى مخزون الجنيهات», a tick per named line («ربع جنيه × 1» …); the unticked pound became «كسر» 8.00 with karat 21 fixed; bars: one sheet, «كسر عيار 24» | pass |
| A10.1, A10.2 | purchase, sale, edit and customer-return pickers show his bars 0.25 … 100.00 lightest first; network cut while opening → «تعذر قراءة أصناف السبائك. تحقق من الاتصال ثم أعد المحاولة.» with «إعادة المحاولة» and «إضافة الاختيارات» off, then his bars after the retry; slow network → «جارٍ قراءة أصناف المحل…», then his bars | pass |
| A10.2 (exchange) | the exchange after a partial return has no entry in the app: `PartialReturnScreen` is opened by nothing in `lib/` since commit `c38f981`; it runs only in tests | not reachable (older than this work) |
| A10.3, A10.4 | 0.25, 0.50, 1.00, 2.50, 5.00, 10.00, 20.00, 31.10, 50.00, 100.00 in purchase and sale; no 30 | pass; «30» is a reading |
| Two decimals | a weight filled by the picker showed «2», «4», «8»; now «8.00»; after 50.00 × 2 the line reads «100.00» | failed, fixed and seen |
| B1.1 | «كسر» tile in «إضافة بيع» | pass |
| B1.2 | «كسر» 21, 3.00 g: «ينقص كسر عيار 21: 3.00 جرام»; server scrap 21 0.00 → −3.00 | pass |
| B1.3 | one sale to the made-up customer «TestCustomerB13»: «خواتم» 21 4.90 g and «كسر عيار 21» 0.50 g; the invoice PDF names the customer and has both lines | pass |
| B3.2, B3.3 | «سجل العمليات»: «إضافة مخزون / خواتم عيار 21 · 10.50 جم · قطعتان»; «تحويل كسر إلى مخزون / من كسر عيار 24 100.00 جم · إلى 50.00 جرام · 100.00 جم · قطعتان»; «شراء / كسر عيار 24 · 100.00 جم · الإجمالي 15,000 · نقدي 15,000»; «بيع / كسر عيار 21 · 1.10 جم · الإجمالي 4,000 · نقدي 4,000»; «إقفال اليوم / قُفلت اليومية دون عدّ؛ بقيت الأرصدة كما هي» | pass |
| B3.4 | «تأكيد إضافة بيع» pressed twice in one go: one sale (#35), cash +9,000 once | pass |
| B4.1 | confirm, then the app killed 0.1 s later: one sale (#36), shown once. Confirm with the network off: «حالة العملية غير مؤكدة…»; app killed; network on; reopened: «عملية مالية بانتظار تأكيد الحفظ» with «التحقق وإعادة المحاولة», pressed twice: one sale (#37) | pass |
| B5.1 – B5.3 | — | blocked on a platform-admin sign-in and the user's yes to a made-up shop |
| B6.1 | — | blocked on the user's yes to register a made-up shop |
| B7.1 | the day of 28 November stayed open, with its operations, until the close of 7 December | pass |
| B7.2 | «تخطي وتقفيل اليوم» → «تقفيل اليوم بدون عدّ؟ / تبقى الأرصدة كما هي.» → «تم تقفيل اليوم …»; every balance on the server unchanged | pass |
| B8.1, B8.2 | invoice PDF (in the phone's print preview, not printed): no weight box; it ends at «شكراً لتعاملكم معنا» | pass |
| B8.3 | default with a name: «أهلاً {اسم العميل}، يسعدنا التعامل مع {اسم المحل}، وشكراً لتعاملكم معنا.»; without a name: «أهلاً بحضرتك، …» | pass with a name; without a name is a reading |
| B8.4 | a custom text saved («المراجعة المحفوظة: 1 · نص مخصص»), still there after leaving and coming back; the default set back | pass |
| B8.5 | «اسم العميل» and «اسم المحل» insert «{اسم العميل}» and «{اسم المحل}»; the preview fills them | pass |
| B9.1 | a count: «5 . , 2» writes «52»; a pasted «١,٢٥» is refused whole | pass |
| B9.2 | weight «١,٢٥» → «1.25», count «١٢» → «12»; a phone field kept «١٢» | phone failed, fixed and seen («١٢» → «12») |
| B9.3 | «1,05» on the English keypad → «1.05»; «2,50» on the Libyan Arabic keypad → «2.50»; cash «1234,5» → «1,234.5» | pass |
| Light theme | message page, audit, ledger, sale picker, close grid and scrap: readable | pass |

### Faults found on the emulator and fixed

1. **A3: a failed shop-list read closed the open shop.** Fix in `ShopAccountsGate`: a read that fails for a passing reason (no network, the app held in the background, an answer that cannot be read) keeps the open shop; only the first read, or a refusal of the session, leaves it. Regression tests in `app/test/shop_accounts_gate_test.dart` (three failed before the fix). A closed sale or purchase form now keeps its own title instead of «تعديل العملية» (`app/test/walkthrough_2026_12_07_test.dart`).
2. **B9.2: phone fields kept Arabic digits.** `EnglishDigitsInputFormatter` on the four phone fields (customer, shop profile, staff, closing team); a guard test fails if a phone field in `lib/` lacks it. The sign-in phone field already converted.
3. **ADR 0050: weights filled by the picker had no decimals.** The trade form now writes «8.00»; the batch 2 tests expect two decimals.

No server change was needed.

### Readings the owner has not confirmed

Each was shown on the emulator; none was changed.

| Reading | His words | What the app does |
| --- | --- | --- |
| The «30» bar is the ounce | «و20 و30 وأونصة» | no 30; the ounce is 31.10 |
| Arabic digits are converted, not refused | «لو اتعمل عربي ما يرضاش يكتب» | «١٢» becomes «12» in every number and phone field |
| The contact lines stay on the invoice | «عاوز لحد شكراً لتعاملكم معنا» | the invoice address prints under «شكراً لتعاملكم معنا» (seen with a made-up address, then removed); an invoice keeps the look it was first issued with |
| ±0.05 g | «5 مللي فوق و5 مللي تحت» | 1.05 and 1.15 accepted against 1.10; 1.04 and 1.16 refused |
| An employee's matching count closes the day | «الجدول ده يقفل عليه اليومية» | not seen: needs the employee's sign-in |
| What «تصفير» keeps | «ريستارت للحساب إن هو يتصفر كل حاجة» | the page says it keeps the shop and its data, the owner's, partners' and employees' accounts, the count team, the subscription, the picture and logo, the payment methods, the invoice look and message, and the item names |
| The greeting without a customer name | «أهلاً أستاذة منى مثلاً اسم العميل» | «أهلاً بحضرتك، …» |

### Seen in passing, not asked for

- A scrap line reads «كسر عيار 21 · عيار 21» in the review and the operation page: the karat twice.
- «سجل العمليات» mixes «جم» and «جرام» in one line, shows the operation's internal id after «رقم العملية», and dates each entry by its business day («28-11-2026» for operations made on 7 December in a day opened on 28 November).
- The close's refusal does not say which row differs.
- Bar chips repeat their name under it («0.25 جرام / 0.25 جرام»).
- «مظهر الفاتورة» prints its state line twice («لم يُحفظ مظهر بعد», «المراجعة المحفوظة: 2»).
- «رسالة الفاتورة» writes its limit in Arabic digits («٤٠٠ محرف و٨ فواصل أسطر») and shows «المراجعة المحفوظة: 0».
- While the network is off, the ledger also shows «تعذر تحميل حالة يوم العمل. حدّث الدفتر للمحاولة مرة أخرى.»; it clears by itself.

### Blocked

- **A7.2 to A7.4, and the reading that a matching count closes the day:** the employee of the test shop must sign in on the emulator. The user signs in; the walkthrough types no password.
- **A2.3 to A2.8, B5:** a platform-admin sign-in in the panel's browser preview, by the user. An approval or a deletion runs only on a made-up shop made for it, after the user's yes to that run.
- **A2.1, A2.2 (sending):** sending a reset or deletion request from the test shop, even to cancel it at once, waits for the user's yes.
- **B6:** registering a made-up shop with its code, after the user's yes.

The user later declined to supply sign-ins and asked that a test account be used or made. The walkthrough did not type a password into the app or the panel, and made no account: the app sends a sign-in to the development Supabase host, which is not a local or test-named host, so the sign-in stays with a person. The server side of the blocked items is covered by the rolled-back hosted batches run during M3, M7 and M8, with no server change since: `supabase/tests/member_closing_count_hosted.sql` (A7, including a matching count closing the day), `shop_account_removal_hosted.sql` (A2.1 to A2.3, B5, and B6's freed email) and `admin_dates_email_places_hosted.sql` (A2.4 to A2.6). What stays unseen is how these look on the employee's phone and in the panel. The test shop's employee and partner sign-ins already exist; a person can sign them in on the emulator to finish A7.

### The panel, seen live

Date: 2026-12-07, after the walkthrough above. The panel ran from its dev server on this machine against development, in the dark theme at a phone width. The developer typed the platform admin's password himself; nothing else was typed for him. Every write was made on the test shop «FreshTest1118» and set back. No approval, reset or deletion was run.

| # | Seen | Result |
| --- | --- | --- |
| A2.6 | «المتاجر حسب المكان» on the overview: «كل المتاجر: 18»; «مصر (16)» with القاهرة 11, الجيزة 2, الإسكندرية 1, الأقصر 1, غير محدد 1; «دول أخرى» with ليبيا 1 and المملكة العربية السعودية 1. The counts add up to 18 | pass |
| A2.4 | «تعديل تاريخ البدء وتاريخ الانتهاء» on the shop's page: the end moved from 18 to 21 December with a reason; «تم تعديل تاريخي الاشتراك.» and the page showed «21 ديسمبر 2026 في 9:17 ص», the same hour as before. Set back to 18 December the same way; development then held the first dates again | pass |
| A2.4 | «سجل الإدارة» lists both changes as «تعديل تاريخي الاشتراك» with the old and new dates, the reason, the shop and the admin | pass |
| A2.5 | «عرض الهاتف والبريد والموقع» shows the phone, then the email whole on its own left-to-right line, the country and the governorate; the reveal is in «سجل الإدارة» | pass |
| A2.3, B5 | «طلبات مسح الحسابات وتصفيرها» at the top of «المشتركون» reads «لا توجد طلبات بانتظار الموافقة.». On the shop's page, «تصفير الحساب» and «مسح الحساب» each open a dialog that names the shop, says what goes and what stays, and asks for the admin's password; the confirm button stays disabled until a password is typed. Both were cancelled | dialogs seen; no run |
| B5 | a real deletion from a shop's page, after the developer's yes to this one run: a synthetic test shop registered on 6 October and never activated (one owner sign-in, no operation, customer or media). The developer typed the admin's password in the dialog and pressed «مسح الحساب نهائياً». The panel answered «تم مسح حساب «…».» and the list went from 18 shops to 17. On development the shop and its membership are gone, its twin of the same name is untouched, no purge marker and no open request remain, and the platform audit holds `shop_deleted` with the shop's name, origin `admin`, 1 sign-in removed, 0 media objects and the rows removed by table (17 rows over five tables). The first end-to-end run of `shop-account-action` | pass |
| A2.3, B5 | approving or rejecting an owner's request, a real reset, and a deletion that removes media from R2 | not run: needs a request sent from the app, or a made-up shop that holds media |

Seen in passing: the reveal shows the country as its code («الدولة: EG»), not its Arabic name. The date form typed into and left for 78 seconds kept its text; a form opened in the first seconds after the shop's page opens was reset once while the page finished loading.

### Gates

- `dart format` on the eleven touched Dart files: no change.
- `dart analyze lib test` from `app/`: no issues.
- `flutter test` (all, with `INVOICE_PDF_CAPTURE_DIR` pointed outside the repository so the review PNGs are not rewritten): 2,582 passed.
- No admin, server or migration file changed, so no admin lint, `npx tsc -b`, vitest or hosted batch was rerun.
- Documentation: `git diff --check` clean; tables checked for column counts.
- The debug APK was built and installed on the emulator; no release build, no `npm run build`, nothing published or sent to the owner.

## Merge, publication and build

Done on 2026-12-07 at the developer's request ("commit everything and push", then "merge every thing to main and make every thing live", then "make the build").

| What | Result |
| --- | --- |
| Commit | `b61c46d` on `owner-feedback-2026-11-17`, pushed. The invoice review PNGs that the test runs had rewritten were restored first and are not in the commit. |
| Merge | `main` was fast-forwarded from `e938260` to `b61c46d` (six commits, no merge commit, no conflict) and pushed. |
| Admin panel | The push to `main` published the panel to its production address; the deployment of `b61c46d` reached the ready state. |
| Server | The account holds one Supabase project, development `xchapwvmvoefriqcxtvn`, which is the one the owner's shops use. Its migration history ends with the nine migrations of this batch and `shop-account-action` is active at version 1, so nothing was deployed in this step. |
| Android build | `scripts/build.ps1`'s command, `flutter build apk --release --dart-define-from-file=config/local.json`, from a clean tree at `b61c46d`: exit 0, 78.8 MB. Package `com.example.eldafttar`, version 1.0.0 (1), signed with the same debug certificate as the build of 2026-11-29, so it installs over that build. |

Limits:

- The APK was not installed or opened; the walkthrough above ran the debug build of the same code.
- The suites were not rerun for the commit. They last passed on the tree before two documentation edits and one whitespace fix.
- The published panel was opened once after publication and served its sign-in page in Arabic; no one signed in there. Its pages were seen live from the dev server (section «The panel, seen live»).
- No Windows or iOS build was made, nothing was uploaded to a store, and nothing was sent to the owner.
