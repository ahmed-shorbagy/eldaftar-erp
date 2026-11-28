# Prompt: build the owner's answers of 2026-11-27

Paste everything under the line into a new session opened on `D:\Eldaftar ERP`, branch `owner-feedback-2026-11-17`.

---

You are continuing ElDafttar ERP. The shop owner answered our thirteen questions of 2026-11-25 in eight voice notes (C1 to C8). His answers are recorded, word for word in Arabic, in `docs/operations/owner-answers-2026-11-27.md`. That file is your source. This is critical work for a confused and impatient owner: follow his words strictly, build only what he asked, and ask instead of guessing.

## Rules (read first, all of them)

1. Read `AGENTS.md`, then `docs/operations/owner-answers-2026-11-27.md` twice, sentence by sentence, against his Arabic (not the English summary, which adds two things he did not say). Then read `docs/adr/0051-balances-below-zero.md` through `docs/adr/0055-partner-pages.md`, section 6 of `docs/operations/owner-answers-2026-11-25.md`, `docs/owner-glossary.md` and `docs/design-system.md`.
2. Build only what he asked. Use his words on screen. Where his words do not settle a point, take the reading closest to them and record it with the note it comes from (C1 to C8), as ADR 0053 does. Where no reading is close enough, or a point is a security or money rule he never spoke about, stop and put it in the question list; do not build it.
3. Do not change what he confirmed or did not mention: the two cards «اجمالي الوزنة 21» and «الوزنة الأصلية 21» (C1), the button «إضافة أو حذف صنف» (C1), the card order per device (C2), a partner's page being usable and not only viewable (C5), editing or deleting a **note** (owner-only; he spoke of operations only), and everything on «الجرد الفوري» built on 2026-11-24 and 2026-11-25.
4. `AGENTS.md` says editing or deleting a ledger operation stays owner-only, and that the owner alone confirms the close, manages staff, edits the shop profile and redeems subscription codes. C5 changes both. **Before writing any code for items 4 and 5 below, show me the exact `AGENTS.md` sentences you propose and the guards in item 5, and wait for my yes.** Then change `AGENTS.md`, the ADR and the code in the same change.
5. The Supabase connector may point at another product. Before any SQL, call `list_migrations` with `project_id: xchapwvmvoefriqcxtvn` and check the names are ElDafttar's (latest: `partner_pages`). The standing authorization covers deploying this task's tested migrations to that development project, with a dry run in a block that rolls back first and a hosted check after. Nothing else: no production, no destructive reset, no release build.
6. Every financial change is atomic on the server, idempotent, reviewed before saving, and shows pending, success or failure. Weights stay integer milligrams, shown with two decimals. Balances below zero follow ADR 0051 (the `X-Eldafttar-Signed-Balances` header). An older build must keep working or be refused cleanly; no existing read or payload changes shape.
7. Do not commit or push unless I ask. Do not send anything to the owner.

## What to build, in this order

Write `docs/adr/0056-owner-answers-2026-11-27.md` and a plan with a status table (`docs/operations/owner-feedback-2026-11-27-plan.md`) before the first line of code, one decision per item with its note.

**1. Closing a day with a balance below zero (Q1, C6).** When he closes the day and any cash method, stock line (item and karat) or scrap karat is below zero, a message lists each one with its figure in his words, for example «خواتم عيار 18: -5.00 جرام», «انستا: -1,000.00 جنيه». Two buttons: «تخطي» closes the day normally; «إلغاء» goes back to the count. «تخطي» closes with those balances carried to the next day as they are, with no correction recorded. This needs the server (today a count against a book below zero answers `count_mismatch`) and the app (the count fields take nothing below zero, and the screen refuses any difference). Cover the owner's closing screen and the delegated count form of ADR 0023. Hosted SQL test: a day with balances below zero closes after «تخطي»; the next day opens with the same balances; books and lots match (`private.assert_shop_lots`).

**2. «وزنة التجار» goes down when he pays a trader back (Q2, C7).** 100 g taken from a trader and 50 g paid back leaves 50 g. «الوزنة الأصلية» = total − «وزنة التجار» moves with it (C1). Today the figure is `trader_received`, everything ever received (ADR 0053 decision 3). First map, in the code, every way a trader's weight is received, added to stock (ADR 0054), settled, returned or bought for money, and say which ones reduce the figure. A weight returned or settled reduces it. Buying it for money, a settlement in another karat, and a received weight not yet added to stock are open points: decide them only if his words settle them; otherwise they go into the questions. Keep the old key for older builds and add a new one.

**3. A balance below zero, then an addition (Q8, C3).** −5 g then +10 g is 5 g, and that is what the next sale and the last-piece rule see. Today the table shows 5, but the last-piece rule (ADR 0047 D1) looks at the ordinary lots only and can take the whole 10 g on the last pieces (ADR 0051, «Not covered yet»). Fix it on the server so an addition is counted against the item's balance, pieces too (−1 then +2 is 1). Reproduce the case in a block that rolls back before you change anything. Hosted test with his example.

**4. Editing and deleting an operation as a permission (Q12, C5). Waits for my yes (rule 4).** A grant the owner gives, also to an employee. An employee edits and deletes only the sale and purchase operations he can see (his own); a partner, operations of the kinds he holds grants for. Notes stay owner-only. The server enforces it in `review_ledger_trade_change_v1` and `post_ledger_trade_change_v1`, the staff form offers it, and the ledger shows the edit and delete controls only with it. RLS and permission tests for owner, partner with and without the grant, and employee with and without it, including another employee's operation.

**5. A partner can hold everything the owner has (Q13, C5). Waits for my yes (rule 4).** The owner may give a partner, as pages in the staff form: closing the day with «فريق عد التقفيل», «الموظفون والصلاحيات», «بيانات المتجر», «لوجو المحل», «وسائل الدفع», «مظهر الفاتورة», «رسالة الفاتورة», the subscription, «الرسائل» and «تواصل مع الدعم». Propose guards he did not speak about, for my approval: a partner never changes or removes the owner, never changes his own grants, and never gives anyone more than he holds. Images go through `r2-media` (ADR 0024), which today signs for the owner only; say what changes there. Server checks on every function behind each page, as ADR 0055 does.

**6. Paying a trader from «الحسابات» (Q10, C4).** A form on the trader's account, like «إضافة أو تعديل وزنة» but always a deduction: grams from «الكسر» per karat (18 and 21 shown, «عيارات أخرى» for 24, 22 and 14), from his items (item, karat, weight, count, as in the weight form), and cash by method (انستا، محفظة، نقدي). It may take any balance below zero (C4: «يتسلب عادي»). It reviews before it saves, and reduces what he owes that trader and «وزنة التجار» (item 2). First read what a trader's account holds today (`gold_obligations`, `post_gold_obligation_settlement_v1`, `settle_purchase_cash_payable`, `trader_screen.dart`) and what it can settle. Open points, settled by his words or put in the questions: paying a weight debt with cash (a price per gram, or a money balance on the account); whether bullion and coins are offered («من أي حتة»); and how 18 or 24 pays a debt in 21 (the cards' conversion, Σ weight × karat ÷ 21). He has not reviewed «الحسابات» yet, so change nothing else on that page.

**7. Check, do not change: the daily ledger's «إجراءات سريعة» (C8).** He wants every quick action kept, naming «تحويل كسر إلى مخزون» and «تحويل نقدية». Confirm each is there for the owner and for whoever holds its grant, that nothing from the weight or cash buttons of «الجرد الفوري» was added there, and add a widget test that holds the list.

## Questions to prepare (do not send)

Write `docs/operations/owner-questions-2026-11-27.ar.md` in the same simple Egyptian Arabic as `owner-questions-2026-11-25.ar.md`: grouped, short, a concrete example in each, and answers he can give as a letter or a yes. It holds:

- **Q3 again (C8).** He does not know which reports we meant. Name the page as the app names it, say in one line what it shows, and ask what he meant by «أي حاجة متسلبة في الدفتر اليومي ما تظهرش في التقارير», or whether to drop the point.
- **Q6 again (C2).** He did not understand. First find out exactly what happens after a close: when the next day opens, and what the three buttons of «الجرد الفوري» do until then. Then ask with that, for example: «بعد ما تقفل اليومية، الزراير التلاتة مش بتشتغل لحد ما يوم جديد يتفتح. تحب تشتغل علطول وتتسجل على اليوم الجديد؟».
- Every open point of items 2 and 6 that his words did not settle.

## Done means

- Every item above is built, or is in the question list with the reason.
- `dart format`, `dart analyze` (no issues), the full `flutter test`, the hosted SQL test files for this task run on development with `RESULT ok`, and the earlier hosted files (`owner_feedback_2026_11_24_hosted.sql`, `owner_answers_2026_11_25_hosted.sql`, `trader_weight_by_item_hosted.sql`, `partner_pages_hosted.sql`) run again with `RESULT ok`. If the admin is touched: `npm run lint`, its tests and `npx tsc -b`.
- Every new or changed screen checked in Arabic RTL, light and dark, at 320 px and 1440 px, and at a 130 % phone font, from captures or the emulator. Say which.
- The full test run rewrites the old invoice images under `docs/reviews/invoice-branding-2026-10-21/pdf/`. Tell me; do not leave them changed.
- `docs/operations/owner-answers-2026-11-27.md` gets a section «Built on …» saying, per question, what the app does now and what is left.
- At the end, tell me plainly: what was built, which readings you took that are not his literal words, what is waiting for him, and what was not run.
