# ADR 0055: the owner chooses a partner's pages

Date: 2026-11-25
Status: accepted; implemented in the Flutter client and on development `xchapwvmvoefriqcxtvn` (migration `20261125130000_partner_pages`). Owner acceptance is open, and so are the questions at the end.
Changed by [ADR 0056](0056-owner-answers-2026-11-27.md) on 2026-11-27 (owner voice note C5, approved by the developer): point 4's owner-only entries become pages the owner may give a partner (with guards), editing or deleting an operation in point 2 becomes the grant «تعديل أو مسح العمليات» (notes stay owner-only), and the first «Not covered» point (note images) is closed. Questions 1 to 5 and 7 of the list below were answered by C5.
Source: voice note B8 of 2026-11-25, recorded in [owner-answers-2026-11-25.md](../operations/owner-answers-2026-11-25.md), question 27:

> «بالنسبة للشريك بقى، صاحب المحل هو اللي هيحدد صلاحياته عاوز يظهر له كل الأوبشنز بتاعة الأبلكيشن مفيش مشكلة، عاوز يشيل منه الصفحة دي ما يبصش عليها، يشيل منه كذا صفحة، يعني هو اللي يحدد صلاحياته إيه.»

Changes: [ADR 0033](0033-shop-staff-grants-and-profile.md), which kept «الحسابات», «العملاء», «النوتة», «المرمات» and the daily notes owner-only "in this slice", and the «Not covered» point of [ADR 0053](0053-owner-answers-2026-11-25.md) on a partner's pages. [ADR 0053](0053-owner-answers-2026-11-25.md) decision 12 (an employee holds sale and purchase only) is unchanged.

## Context

Before this decision a partner could hold six grants: `sale`, `purchase`, `inventory`, `expense`, `reports`, `invoice_send`. The pages «الجرد الفوري» (`inventory`) and «التقارير», «الدفاتر», «التحليلات» (`reports`) already followed those grants. Every other page was the owner's alone, on the server and in the app.

The pages and menu entries as they stood, with who could open them and what guards them on the server:

| Entry (as the app names it) | Where | Who could open it | Server guard |
| --- | --- | --- | --- |
| «الدفتر اليومي» | bottom bar / side rail | everyone; an employee sees his own operations and no shop totals | `ledger_read` for partner and employee; sale, purchase, expense, cash transfer and scrap buttons each need their grant (`post_daily_ledger_trade`, `post_daily_ledger_cash_transfer`, `post_daily_ledger_scrap_to_stock`) |
| «تقفيل اليومية» and opening the day | ledger | owner | `close_daily_ledger_day_v2`, `open_daily_ledger_day`: no grant is declared, so only the owner passes `private.opening_require_reader_shop` |
| «الفواتير المعلقة», sending an invoice | ledger | `invoice_send` | `get_pending_invoice_sends`, `confirm_invoice_whatsapp_send` and the presentation reads declare `invoice_send` |
| «الملاحظات» (ملاحظات اليوم) | ledger | owner | `get_daily_note`, `get_daily_note_status`, `list_daily_notes`, `list_daily_notes_date_v1`, `post_daily_note`, `post_daily_note_change_v1`, `note_image_readable_v1`: no grant declared; images through `r2-media`, which accepts owners only |
| Editing or deleting an operation | ledger | owner | `post_ledger_trade_change_v1`, `review_ledger_trade_change_v1`: no grant declared |
| «الجرد الفوري» | bottom bar | `inventory` | `get_inventory_totals_v1`, `get_inventory_item_grid_v1`, `list_inventory_lots_v1`, `save_inventory_item_v1` and the `post_inventory_*` adjustments declare `inventory` |
| «تنبيهات» on «الجرد الفوري» | inventory page | whoever can open «الحسابات» | opens a trader on «الحسابات» |
| «بيانات العملاء» | bottom bar | owner | `get_customer_*`, `post_customer_*` (except `post_customer_return_v1`, which is `sale`): no grant declared |
| «التقارير», «الدفاتر», «التحليلات» | bottom bar / «المزيد» | `reports` | `list_financial_report_days_v1`, `get_financial_week_report_v1`, `get_financial_period_analytics_v1` and the day reports declare `reports` |
| «الحسابات» | «المزيد» | owner | `search_traders_v1`, `get_trader_v1`, `list_trader_activity_v1`, `list_trader_obligations_v1`, `list_inventory_receipts_v1`, `save_trader_v1`, `post_inventory_receipt_v1`, `post_inventory_recognition_v1`, `post_ownership_transfer_v1`, `post_receipt_manual_allocation_v1`, `post_gold_obligation_acquisition_v1`, `post_gold_obligation_settlement_v1`, `settle_purchase_cash_payable`: no grant declared; the page also reads the tables `gold_obligations`, `bullion_denominations`, `coin_types` |
| «المرمات» | «المزيد» | owner | `list_repairs_v1`, `get_repair_*`, `post_repair_*`: no grant declared |
| «النوتة» | «المزيد» | owner | `get_debt_*`, `post_debt_*`, `review_debt_native_v1`: no grant declared |
| «فريق عد التقفيل» | «المزيد» | owner | `list_closing_staff_v1`, `mutate_closing_delegation_v1`, `begin_closing_staff_creation_v1`: owner only |
| «سجل العمليات» | «المزيد» | owner | `list_shop_audit_trail_v1` calls `private.require_shop_owner()` |
| «بيانات المتجر», «لوجو المحل», «وسائل الدفع», «الموظفون والصلاحيات» | «المزيد» › «إعدادات المتجر» | owner | `get_shop_profile_v1`, `update_shop_profile_v1`, `record_shop_image_v1`, `clear_shop_image_v1`, `save_shop_payment_methods_v1`, `list_shop_staff_v1`, `set_shop_staff_grants_v1`, `revoke_shop_staff_v1`, `shop-staff-create`: owner only |
| «مظهر الفاتورة», «رسالة الفاتورة» | «المزيد» › «الفاتورة» | owner | `post_invoice_appearance_v1`, `review_invoice_appearance_v1`, `post_invoice_message_v1`, `review_invoice_message_v1`: no grant declared |
| «الرسائل», «تواصل مع الدعم» | «المزيد» › «الحساب والدعم» | owner | `list_my_broadcasts_v1`, `mark_broadcast_read_v1`, `create_support_inquiry_v1`, `list_my_support_inquiries_v1`: owner only |
| Renewing the subscription | banners | owner | `redeem_subscription_code`: owner only |
| «المساعدة», the theme, «تسجيل الخروج» | «المزيد» | everyone | — |

The row-level security policies of the tables behind «العملاء», «النوتة», «المرمات», «الحسابات» and the note images (`customers`, `customer_*`, `shop_debts`, `debt_*`, `repairs`, `repair_*`, `traders`, `gold_obligations`, `daily_note_attachments`) admitted any active member of the shop, partner or employee, through `private.opening_financial_visible`. The app does not read those tables directly, but a member could, outside the app.

## Decision

1. **The owner picks a partner's pages one by one** (B8: «يشيل منه الصفحة دي … يشيل منه كذا صفحة»). Six pages become grants a partner can hold, each named as the app's menu names it:

   | Page | Grant |
   | --- | --- |
   | «الحسابات» | `traders` |
   | «بيانات العملاء» | `customers` |
   | «النوتة» | `debts` |
   | «المرمات» | `repairs` |
   | «الملاحظات» | `daily_notes` |
   | «سجل العمليات» | `audit_trail` |

   With the pages that already had a grant («الجرد الفوري» and «التقارير»), and the ledger every partner sees, the owner can give a partner every page of «الصفحات» and the bottom bar: «كل الأوبشنز بتاعة الأبلكيشن», except the owner-only entries in point 4.
2. **A page given to a partner lets him use it, saves included.** This is the developer's reading of «عاوز يظهر له كل الأوبشنز … مفيش مشكلة»: a page is given whole, not to look at. Two rules of the owner's stay as they were, because they are about ledger changes and not about a page: only the owner edits or deletes an operation (2026-11-08), and only the owner edits or deletes a note (`post_daily_note_change_v1`, 2026-11-08). A partner with «الملاحظات» reads and adds notes.
3. **An employee is unchanged** (B8, ADR 0053 decision 12): sale and purchase only. The server refuses to give an employee a page and answers no for any page row he might hold. The staff form does not offer him pages.
4. **These stay with the owner** and are questions for him: closing and opening the day with «فريق عد التقفيل» (its review of the count is part of the close); «الموظفون والصلاحيات»; «بيانات المتجر» with the rest of «إعدادات المتجر» («لوجو المحل», «وسائل الدفع»); the subscription with «الرسائل» and «تواصل مع الدعم» (the platform's channel to the subscriber); and «مظهر الفاتورة» and «رسالة الفاتورة». The first four are owner-only in `AGENTS.md`. The rest are settings, not pages under «الصفحات»; that line is the developer's reading of «الأوبشنز» and goes to him as a question.
5. **The server enforces each page, not the menu.** Every function behind a page now declares that page's grant before `private.opening_require_reader_shop` checks it, as the existing grants do (wrappers that restore the previous grant when they return). `list_shop_audit_trail_v1` reads through the same gate instead of `private.require_shop_owner()`. The table policies listed above also require the page's grant (`private.has_shop_permission`), so an employee or a partner without the page can no longer read those rows outside the app. The reads that «الحسابات» shares with «الجرد الفوري» (`list_inventory_lots_v1`, `get_inventory_item_grid_v1`) accept either grant.
6. **«تنبيهات» on «الجرد الفوري»** follows `traders`, since it opens a trader on «الحسابات».
7. **The app shows a partner exactly what he holds.** Each page link in «المزيد», the «الملاحظات» button on the ledger and the «بيانات العملاء» and «الجرد الفوري» tabs appear only with their grant. A tab without its grant no longer shows a «no permission» page, for a partner and for an employee; that is closer to B8's «الموظف ما بيبانلوش غير صفحة الدفتر اليومي» and changes nothing he can do.
8. **The staff form** shows a partner two lists: the six existing grants as before, and «الصفحات» with the six pages. A member still needs at least one of the six grants, as before.

## Data and compatibility

- `shop_member_grants.permission` accepts the six page values; `shop_member_grant_audits.action` accepts `pages_set`.
- New owner-only command `set_shop_staff_pages_v1(p_key, p_user_id, p_pages)`: replaces a partner's pages, idempotent by key, audited as `pages_set`. A new partner is created with his six grants through `shop-staff-create`, which is unchanged, and the app then sets his pages with this command.
- `set_shop_staff_grants_v1` replaces only the six grants, so an older owner build that saves a partner's grants keeps his pages.
- `list_my_shop_accounts` gains the column `pages`; `list_shop_staff_v1` gains the key `pages` for each member. The existing `grants` keeps the six values only, because an older build refuses a grant it does not know. No existing read or payload changes shape.
- An older partner build keeps showing what ADR 0033 showed: it never sees the new pages, because it reads `grants` only.

## Not covered

- **Note images for a partner.** `r2-media` signs uploads and reads for the owner only, and `record_r2_media_object_v1` records only an owner's image. A partner with «الملاحظات» reads and adds notes without images; the app does not offer him the image buttons and says that images are the owner's. Opening them needs a change to the `r2-media` Edge Function, which was not redeployed in this slice.
- **Report PDFs for a partner with «التقارير»** are saved by `record_report_pdf_object_v1`, which accepts the owner only. That was so before this decision and is unchanged.
- **Direct table reads by an employee outside the app.** The policies of `financial_operations`, `journals`, `journal_postings`, `ledger_accounts`, the `inventory_*` tables and others still admit any member. The app does not read them, but an employee could read the shop's operations and balances outside it. That predates this decision and needs its own review.
- **A member with pages and none of the six grants** cannot be created or saved; the rule that a member holds at least one of the six is kept.

## Questions for the owner

1. «تقفيل اليومية» و«فريق عد التقفيل»: نخليهم ليك انت بس، ولا ينفع الشريك يقفل اليومية؟
2. «الموظفون والصلاحيات»: نخليها ليك انت بس؟
3. «بيانات المتجر» و«لوجو المحل» و«وسائل الدفع»: نخليهم ليك انت بس، ولا تحب تديهم للشريك؟
4. تجديد الاشتراك و«الرسائل» و«تواصل مع الدعم»: نخليهم ليك انت بس؟
5. «مظهر الفاتورة» و«رسالة الفاتورة»: نخليهم ليك انت بس، ولا تحب تديهم للشريك؟
6. الصفحة اللي بتديها للشريك بيشوفها ويشتغل عليها كمان (يضيف ويعدل)، مش بس يتفرج. كده صح؟
7. تعديل أو مسح عملية في الدفتر، وتعديل أو مسح ملاحظة: لسه ليك انت بس زي ما قلت قبل كده. كده تمام؟

## Verification

`supabase/tests/partner_pages_hosted.sql`, run against development as one batch that rolls back. Flutter: the domain rule, the staff form, and the «المزيد» menu and tabs for a partner with some pages and with all. See [the validation record](../reviews/partner-pages-2026-11-25/validation.md).
