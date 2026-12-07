# ADR 0060: subscription dates, the email, and shops by place in the admin panel

Date: 2026-12-07
Status: implemented in the React admin panel and on development `xchapwvmvoefriqcxtvn` (migration `20261207140000_admin_dates_email_places`, hosted version `20261207092701`; [validation](../operations/owner-feedback-2026-12-07-validation.md#m7-admin-panel)). The admin frontend is not published. Owner acceptance is open.
Source: the owner's voice note A2 supplied on 2026-12-07, pieces 4 to 6 of the [plan](../operations/owner-feedback-2026-12-07-plan.md). Pieces 1 to 3 (deletion and reset) are [ADR 0059](0059-account-deletion-and-reset.md).
Changes: [ADR 0032](0032-admin-subscriber-contact-reveal.md) (the email is no longer hidden: it is shown with the phone, behind the same permission). [ADR 0046](0046-platform-admin-audit.md) gains the family «مدة الاشتراك».
Answered by the developer on 2026-12-07 (not the owner's words): the plan's decisions, including amending ADR 0032; the email is in the admin panel, not the app.

## Decisions

### 1. The admin sets a shop's subscription start and end (A2.4)

> «أنا عاوز بقى في خاصية إني أعمل تعديل لتاريخ البدء وتاريخ الانتهاء»

1. On a shop's page in «المشتركون», «مدة الاشتراك» has «تعديل تاريخ البدء وتاريخ الانتهاء». It opens two date fields filled with the current dates and a required reason, «سبب التعديل», 3 to 300 characters. «حفظ التاريخين» saves both.
2. **Reading:** he asked for dates, so the fields are dates. Each keeps the time of day of the date it replaces, so moving the end by three days gives exactly three days. A shop with no period yet starts and ends at midnight in the admin's own time zone.
3. `admin_set_subscription_dates_v1(shop, starts_at, expires_at, reason, request_key)` writes the shop's period directly (`shop_entitlements`): it updates the row, or inserts it for a shop that never had one. It refuses an end that is not after the start (`invalid_dates`), a reason out of bounds (`invalid_reason`), a missing key or date (`invalid_input`), and an unknown shop (`not_found`). Any signed-in platform admin may use it; nobody else may, the shop's owner included.
4. One change per request key. A retry with the same key and the same change returns the first result with `replayed: true`; the same key with another change is refused (`request_key_reused`). The panel keeps the key while a request has no answer and makes a new one when anything is changed.
5. The change is recorded in the admin audit log under the new family «مدة الاشتراك» (`subscription`, action `subscription_dates_changed`), with the shop, the admin, the server's time, the old and the new dates, and the reason. The log names the shop. The record is append-only, like the rest of the log.
6. The shop's app follows at its next sync: the existing trigger on `shop_entitlements` marks the shop changed, and the app reads its period through `list_my_shop_accounts` as before. Nothing in the app changed.
7. **Reading:** «تمديد» is not a separate action. He extends by moving the end date; the panel does not add days for him.

### 2. The email is shown with the phone (A2.5)

> «وفي برضو الإيميل عاوزه يبان»

1. «الهاتف والبريد والموقع» replaces «الهاتف والموقع» on a shop's page. One press of «عرض الهاتف والبريد والموقع» shows the phone, the email, the country and the governorate; the email sits on its own line, left to right. A shop without an email says «غير مسجّل».
2. `admin_get_subscriber_contact_v2(shop)` returns v1's fields and `email`, the shop's stored email. It checks the same permission (`can_view_subscriber_contact`) and records the reveal in the same table, through v1. v1 is unchanged.
3. ADR 0032 kept the email hidden by decision. That decision is amended: the email is contact data like the phone and is shown under the same permission, each reveal recorded. The owner's display name stays hidden. The directory list and the shop read still carry no contact data.

### 3. Shops by place on the overview (A2.6)

> «كام واحد في كل محافظة … ولو بره مصر يظهرلي الدول بس يعني عدد الدول»

1. The overview gains «المتاجر حسب المكان»: «كل المتاجر: N», then «مصر (N)» with each governorate that has shops and its count, most first, then «دول أخرى» with each country by its Arabic name and its count. A shop whose governorate or country cannot be read is counted under «غير محدد» in its list. The figures add up to the number of shops.
2. `admin_get_place_figures_v1()`, platform admins only, returns exact counts as text. Every shop is counted once.
3. Shops store their governorate in three forms: the code (`EG-GZ`), a prefixed English name (`EG:giza`), or an Arabic name. The read brings all three to the app's one list, `egypt_governorates`, through `private.shop_governorate_code`. Several spellings of each English name are accepted. Stored rows are not changed.
4. **Reading:** «عدد الدول» is read as the number of shops in each country, matching «كام واحد في كل محافظة» for Egypt. The number of countries is the length of the list.
5. The block loads on its own; if it fails, the other figures stay and the block says «تعذّر تحميل أرقام الأماكن» with «إعادة المحاولة».

## Not covered

- Not seen by the owner. The admin frontend is not published; the screens were reviewed in a harness with made-up data (`admin/harness/m7-admin-2026-12-07/`).
- The stored governorate forms are not rewritten; a new registration still writes whatever its app version writes.
- A platform admin cannot be limited to reading the dates but not changing them; every platform admin may change them.
- An admin panel build older than this one cannot read a log page that holds a date change (its parser refuses an unknown action) until it is updated. There is one admin panel, and it is deployed from this repository.

## Data and compatibility impact

- One migration, `20261207140000_admin_dates_email_places`. It widens the two checks of `platform_admin_audit_events` to the new family and action, adds a partial unique index on the request key of a date change, and adds `admin_set_subscription_dates_v1`, `admin_get_subscriber_contact_v2`, `admin_get_place_figures_v1` and `private.shop_governorate_code`. Two functions are patched by text, with each anchor checked once: the audit payload names the shop of a date change, and `admin_list_audit_events_v1` accepts the family filter `subscription`.
- No table gains a column; no existing row changes. The app calls none of the new functions and none it calls changed.
- Rollback: the panel can go back to v1 of the reveal and leave out the two new parts; the new functions can be dropped. A changed period stays as written; its old dates are in the audit log.
