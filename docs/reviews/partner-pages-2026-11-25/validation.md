# A partner's pages: validation and deployment, 2026-11-25

Decision: [ADR 0055](../../adr/0055-partner-pages.md). Source: owner voice note B8 of 2026-11-25 ([owner answers](../../operations/owner-answers-2026-11-25.md), question 27).

## Deployment

Only the development project `xchapwvmvoefriqcxtvn` was used, under the standing development-deployment authorization in [AGENTS.md](../../../AGENTS.md). Before any SQL, `list_migrations` on the connector that takes `project_id` showed ElDafttar's history (latest `20261125083036 / count_task_item_names`). No other project, reset, Edge Function deployment, paid resource, release build or publishing was used.

- The migration `supabase/migrations/20261125130000_partner_pages.sql` was dry-run first in one transaction that ended in `raise exception`: `DRYRUN ok wrappers 66 policies 26`. A read afterwards found none of its objects, so it rolled back.
- It was then applied with `apply_migration` as `partner_pages`. Hosted version: `20261125085939`. The local file keeps its planned name, as the other migrations of 2026-11-25 do.
- What it changed on the server: the check constraints of `shop_member_grants` (six page values) and `shop_member_grant_audits` (`pages_set`); `private.allow_member_permission` (the six pages); new `private.partner_page_grants`, `private.ledger_grants`, `private.first_held_permission`, `public.set_shop_staff_pages_v1`; `set_shop_staff_grants_v1` now deletes the six ledger grants only; `list_my_shop_accounts` recreated with the extra column `pages` (execute granted to `authenticated` again); `list_shop_staff_v1` adds `pages` and keeps `grants` to the six; `list_shop_audit_trail_v1` reads through `private.opening_require_reader_shop`; 66 page functions renamed to `<name>_before_page_grant` (no execute for `authenticated`) behind wrappers of the same signature; `list_inventory_lots_v1` and `get_inventory_item_grid_v1` accept `inventory` or `traders`; 26 `SELECT` policies now also require the page's grant.
- Existing data: no row was changed or deleted. Grant rows already stored keep their meaning.

## Checks run

| Check | Result |
| --- | --- |
| `supabase/tests/partner_pages_hosted.sql`, one batch on development, rolled back | `RESULT ok partner pages: employee refused, partner per page, every page, removal` |
| `supabase/tests/trader_weight_by_item_hosted.sql` (its commands are now wrapped) | `RESULT ok` |
| `supabase/tests/owner_answers_2026_11_25_hosted.sql` (employee grants, `set_shop_staff_grants_v1`) | `RESULT ok` |
| `dart format --set-exit-if-changed lib test` | no change |
| `dart analyze` | No issues found |
| `flutter test` (whole suite, before the capture file was added) | 2129 passed |
| `flutter test test/partner_pages_test.dart test/partner_pages_capture_test.dart` | 17 and 12 passed |

The hosted partner check covers, for one probe read and one probe command of each page: the owner passes; an employee is refused all six pages even with page rows written directly into `shop_member_grants`, sees no rows of `customers` and `traders` through row level security, has `pages = {}` and only ledger values in `grants`, and the owner's `set_shop_staff_pages_v1` for him answers `invalid_input`; the same person as a partner without pages is refused every page; with «الحسابات» and «بيانات العملاء» those two open and the other four stay `forbidden`, and he reads the rows of `customers` and `traders`; the shared item grid opens with «الحسابات» while the inventory totals stay with the inventory grant; `set_shop_staff_pages_v1` replays by key, refuses a reused key with other pages (`payload_mismatch`) and an unknown page (`invalid_input`); `set_shop_staff_grants_v1` (an older owner build) keeps his pages; `list_my_shop_accounts` and `list_shop_staff_v1` show the six grants and the pages apart; with every page all probes pass, while editing an operation, editing a note, closing the day and the staff list stay `forbidden`; taking the pages away closes them again. A wrapper leaves no declared grant behind.

The command probes send a payload the function refuses after its gate, so "accepted" there means "not refused by the grant gate"; nothing was saved, and the batch rolls back.

## Flutter tests added or changed

- `app/test/partner_pages_test.dart`: the domain rule (a partner holds a page only when given; an employee never; the owner always; pages never travel in `grants`), `LedgerControlAccess` for «الملاحظات» and note images, the workspace for a partner with some pages and with every page (tabs, «المزيد» links, no owner settings), the side rail at 1440 px, «المزيد» at 320 px and 130% in both themes, and the staff form (pages offered to a partner and not to an employee, creation then pages, a failed pages save says so, editing pages apart from grants, an employee's edit sends no pages, the partner form at 320 px and 130% in both themes).
- `app/test/partner_pages_capture_test.dart`: captures in `tmp/partner-pages/` (not committed).
- `more_tab_test.dart`: an employee no longer has the «الجرد الفوري» and «بيانات العملاء» tabs. `employee_ledger_test.dart`: a partner with every grant now has «الملاحظات». `shop_account_grants_test.dart`: pages round-trip through `pages`.

## Visual review

Captured and looked at: the staff form for a partner, the members list, the grants dialog, the partner's «المزيد», the ledger home and «ملاحظات اليوم» without images, in Arabic RTL, light and dark, at 320 px with a 130% font and at 1440 px. Text, checkboxes and the «الصفحات» heading wrap without overflow; the palette and tokens are the existing ones. The phone number in the members list breaks across two lines at 320 px; that was so before this change.

## Changed on the way

The staff screen cleared its own success and failure message when it reloaded the list, so «تم إنشاء حساب الموظف.» was never seen. The new failure message («تم إنشاء الحساب، وتعذر حفظ الصفحات…») depends on that message staying, so the reload now keeps it.

## Not run or not verified

- No app run on a device or emulator, and no sign-in as a real partner against development. The partner checks are the hosted SQL batch and the widget tests.
- An older app build was not run. Compatibility rests on the reads: `grants` keeps the six values an older build accepts, and `pages` is a new key it ignores.
- `r2-media` was not changed or deployed, so a partner's note images are not available (ADR 0055, «Not covered»).
- The Supabase security advisor was not run.
- Release builds and the React dashboard were not touched.
