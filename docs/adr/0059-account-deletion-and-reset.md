# ADR 0059: deleting and resetting a shop's account

Date: 2026-12-07
Status: implemented in the Flutter app, the React admin panel and on development `xchapwvmvoefriqcxtvn` (migration `20261207150000_shop_account_removal`, hosted version `20261207111034`; Edge Function `shop-account-action` version 1; [validation](../operations/owner-feedback-2026-12-07-validation.md#m8-account-deletion-and-reset)). Checked on development in a rolled-back batch on two made-up shops. No build has been sent to the owner. The admin frontend is not published. Owner acceptance is open.
Source: the owner's voice notes A2 (pieces 1 to 3) and B5 supplied on 2026-12-07, and B6's re-registration case; milestone M8 of the [plan](../operations/owner-feedback-2026-12-07-plan.md). Pieces 4 to 6 of A2 are [ADR 0060](0060-admin-dates-email-places.md).
Changes: `AGENTS.md` (decision 1 below). [ADR 0046](0046-platform-admin-audit.md) gains the family «مسح الحسابات وتصفيرها».
Answered by the developer on 2026-12-07 (not the owner's words): the plan's decisions 1 to 3 are approved as recommended, including the `AGENTS.md` amendment; question 2, a reset makes the shop as if newly registered and keeps its personal data; question 3, the «فريق عد التقفيل» accounts are kept.

## Decisions

### 1. One server path may remove a shop's financial records

> «مسح الحساب مش موجود»; «ياخد موافقة من الأدمن بانل … يا إما يتصفر يا إما يتمسح»

1. `AGENTS.md` makes the ledger, the audit trail and the financial tables uneditable by ordinary users. That rule stands. The single exception: deletion and reset run only through `service_run_shop_account_request_v1`. Only the service role may call it, and only the `shop-account-action` Edge Function does, after it checks the platform admin's own password.
2. While the executor runs, it marks its own transaction in `private.active_shop_purges`, a table no client can write. The append-only and guard triggers of the financial, audit, customer, debt, repair, catalog, staff-grant, support and broadcast tables let a `DELETE` through only while `private.shop_purge_active()` is true for that transaction: nineteen trigger functions in all. Every other delete is refused as before. The marker is removed before the executor returns.
3. Each run is recorded in the platform audit (`platform_admin_audit_events`, family `shop_account`) with the shop's name, the request it answered, who asked (owner or admin), how many rows went from each table, how many sign-ins went, and how many media objects were listed. That record is never removed with the shop.

### 2. The owner asks; the panel decides (A2.1, A2.2)

1. In «المزيد» → «الحساب والدعم», the owner, and only the owner, has «تصفير الحساب» and «مسح الحساب». Partners and employees do not see them, whatever pages they hold, and the server refuses them (`forbidden`).
2. Each page says what goes and what stays, and asks the owner to tick «فهمت أن المسح نهائي ولا يمكن التراجع عنه.» (or the reset's line) before «إرسال طلب المسح» / «إرسال طلب التصفير». Sending records a request; nothing is removed. The page then shows «الطلب بانتظار موافقة الإدارة» with the time and «إلغاء الطلب».
3. `request_shop_account_action_v1(kind, request_key)`: one request open per shop (pending or being carried out). A retry with the same key returns the same request; another open request is refused (`request_open`). `cancel_shop_account_request_v1` cancels a pending request only (`request_decided` otherwise). `get_shop_account_request_v1` returns the latest request, which the page reads when it opens.
4. The panel lists the open requests in «المشتركون» under «طلبات مسح الحسابات وتصفيرها»: the shop, the kind, the time and the state. «موافقة» asks for the admin's password and runs the request. «رفض» asks for a reason of 3 to 300 characters; the owner sees «رفضت الإدارة طلب …» with «السبب: …» on his page (`admin_reject_shop_account_request_v1`, recorded in the platform audit).

### 3. The same two actions from a shop's page (A2.3, B5)

> «يكون في زرار أعمل ديليت ليه ويأكد عليا مثلاً بالباسورد … ويتشال من الأبلكيشن كله»

1. A shop's page in the panel ends with «مسح الحساب وتصفيره»: «تصفير الحساب» and «مسح الحساب», each with the same password dialog. The function opens an admin request (`service_open_admin_shop_account_request_v1`) and runs it at once. If the owner already has an open request of the same kind, that request is the one that runs; one of the other kind is refused (`request_open`).
2. The panel makes one request key per action and keeps it until the action finishes, so a retry after a lost answer is the same request.

### 4. The password is checked by the server at the moment of the action (decision 3)

1. The panel sends the admin's password with the action to `shop-account-action`. The function checks, in this order: the apikey, the bearer, the body (exact keys), the signed-in caller, and whether the caller is a platform admin. Only then does it check the password, so it cannot be used to test the password of a shop account. It checks the password with Supabase Auth for that user's email (password grant), compares the user id, and ends the session that the check created at once.
2. A wrong password returns `wrong_password` and changes nothing; Auth throttling returns `throttled`. Nothing is checked in the browser alone.
3. The function then calls the executor with server credentials. These stay in the function's secrets and never reach a client.

### 5. What a deletion removes

1. Every row that carries the shop: 91 tables are listed in `private.shop_data_tables`, each with what a deletion and what a reset does to it. The order is computed from the foreign keys between them (`private.shop_data_delete_order()`, deepest first). The shop row goes last, with the two tables that cascade from it.
2. The sign-ins (`auth.users`) of its owner, partners, employees and «فريق عد التقفيل» accounts, unless the user is a platform admin. A platform admin's sign-in is never removed.
3. Messages sent to that shop alone are removed. Messages sent to many shops keep their text and lose this shop's receipt row.
4. Its media: every R2 key of the shop in `r2_media_objects`, and its legacy notes-bucket objects. They are removed after the rows, by the function, one by one; a missing object counts as removed.
5. After a deletion, no row in `public`, `private` or `auth` holds the shop's id or its owner's id, outside the platform audit's record of the deletion. The owner's email is free to register again (B6).

### 6. What a reset removes and keeps (decision 2, question 2, question 3)

> «ريستارت للحساب إن هو يتصفر كل حاجة»

1. Removed: every operation, balance, stock line, scrap, cash, customer, «النوتة» entry, repair, note and its images, trader account, report and its PDF, the opening, the closes and counts, and the shop's own audit trail.
2. Kept: the shop and its data, the owner's, partners' and employees' sign-ins with their grants and pages, the «فريق عد التقفيل» accounts, the subscription and its codes, the shop picture and the invoice logo, the payment methods, the invoice appearance and message, his item names with the bar and coin items, support messages, and panel messages.
3. **Reading:** the payment methods live as ledger accounts of kind `cash_method`. A reset keeps those rows and removes every other ledger account. `confirm_opening_balances` now reuses a kept method instead of failing on it, so the reset shop opens its ledger again with its own payment methods.
4. The app finds an empty ledger and asks for the opening, as for a newly registered shop. An acknowledgement it kept of the old opening is dropped when the server says the opening is `absent` (validation note, Q6).

### 7. A run that stops half-way is finished by sending it again

1. The rows go in one transaction: all of them, or none. The request then reads «being carried out» (`executing`, stage `media`) and holds the list of media keys.
2. If a media object cannot be removed, the function answers `media_pending` with the number left. The panel keeps the dialog open with «إكمال حذف الملفات». The list shows the request as «نُفذ، والملفات لم تُحذف كلها», with «إكمال التنفيذ». Sending it again runs nothing twice: the executor returns only what is left.
3. When every object is gone, `service_finish_shop_account_request_v1` closes the request. For a deletion, the request rows are removed too, so nothing with the shop's id is left. For a reset, the request is marked done and the owner's page says «تم تصفير الحساب في …».

### 8. The admin audit log

The family «مسح الحسابات وتصفيرها» (`shop_account`) has three actions: «رفض طلب مسح أو تصفير», «مسح حساب متجر» and «تصفير حساب متجر». A deletion's line names the shop as it was, who asked, and how many records, sign-ins, and images and files went; it links to no shop page, since the shop is gone.

## Not covered

- The password check and the R2 deletion live only in the Edge Function. Its handler is covered by unit tests and its gate by a smoke check on development. No admin has yet sent a real password through it, and it has not deleted an R2 object. The hosted batch calls the executor directly, as the function does.
- An app that holds offline drafts for a shop that is then reset keeps them as pending until the server refuses them. Nothing reconciles them against the new, empty ledger.
- A platform admin's own sign-in is never deleted, even if that admin also owns the shop. The shop is removed and the sign-in stays.
- Not seen by the owner. The first real use is his.

## Data and compatibility impact

- One migration, `20261207150000_shop_account_removal`. It adds `shop_account_requests`, `private.active_shop_purges` and `private.shop_data_tables`, the owner, admin and service functions, and two guard functions: `private.shop_scoped_tables_unlisted()` returns every table with a shop column that is not on the list (none today), and the hosted test fails on any. It patches nineteen trigger functions and `confirm_opening_balances` by text, with each anchor checked, and widens the platform audit's checks and the audit list's family filter.
- A new table that holds a shop's rows must be added to `private.shop_data_tables` in the same migration, or the guard test fails.
- Older app builds do not show the two entries and are not affected. An admin panel build older than this one cannot read a log page that holds one of the three new actions, as with ADR 0060.
- Rollback: the entries can be hidden in both clients and the functions revoked. A deletion or a reset that ran cannot be undone; its record stays in the platform audit.
