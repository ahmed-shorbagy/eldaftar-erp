# ADR 0057: the owner's notes of 2026-11-30

Date: 2026-12-01
Status: implemented in the Flutter client and on development `xchapwvmvoefriqcxtvn` (migration `20261201100000_customer_names_any_script`). Not seen on a phone; owner acceptance is open. [Notes, findings and validation](../operations/owner-feedback-2026-11-30.md).
Source: five owner voice notes (N1 to N5), a screenshot of an invoice and a recording of the old app, recorded word for word in [owner-feedback-2026-11-30.md](../operations/owner-feedback-2026-11-30.md). The audio was not heard; every decision is read from the Arabic transcript.
Changes: [ADR 0040](0040-owner-feedback-2026-11-06-trade-invoice-whatsapp.md) (the scrap karat of a bought bar or coin; the invoice message is no longer handed over with the PDF; the file name), [ADR 0043](0043-owner-feedback-2026-11-09-customer-data-and-inventory.md) (a captured customer keeps a name written in Latin letters; the «في الجروب» tag on the card), [ADR 0044](0044-owner-answers-2026-11-10.md) C-D9 (where the WhatsApp-group mark is changed).

Each decision names its note. A line marked **reading** is the developer's closest reading of his words, not his words.

## Decisions

### 1. A bought bar is scrap at 24, a bought coin is scrap at 21 (N2)

> «لما أشتري سبيكة، مش عاوزها تسمع في السبايك، ما أنا ما بختارش إن هو يكون في عيار إيه، هي بتكون إجباري كسر عيار ٢٤، لأن السبايك كلها عيار ٢٤. وكذلك برضه الجنيهات … بتروح إجباري في كسر الـ ٢١.»

1. In a purchase, after a bar or a coin is chosen, the question «هل تريد إضافتها لمخزون السبائك؟» (or «الجنيهات») stays.
2. «نعم» keeps the line as a bar or a coin, as before.
3. The other answer books the line as «كسر» at 24 for a bar and at 21 for a coin. The sheet «اختر عيار الكسر» is removed. The button reads «لا، تُحسب كسر عيار 24» or «… عيار 21», so the karat is stated before he presses.
4. **Reading:** «إجباري» also means the karat of that line cannot be changed afterwards, so its «العيار» field is locked. A «كسر» line he adds himself still lets him choose the karat.
5. No server change. The line is sent as scrap at that karat, which the server already accepts; the weight is the one the bar or coin carried.

### 2. The ledger header shows today's date (N3)

> «في مشكلة في الـ App Bar في الدفتر اليومي، التاريخ مش مظبوط يا هندسة، عشان التاريخ مثلاً في الفاتورة مظبوط.»

1. While a work day is open the header reads the weekday and today's date, for example «الاثنين 30 نوفمبر 2026». It no longer reads «يوم العمل» with the date the day was opened on.
2. Today is the shop's calendar date on the server. The ledger read already carries the server's next shop-local midnight (`journal_context.next_midnight_at`); the date is derived from it, never from the device clock. The app already reads the ledger again at that midnight, so the date turns over then.
3. The ledger read is parsed strictly by installed builds, so no field was added to it. The derivation holds for a shop time zone from UTC−11:59 to UTC+12. The shops on the development project are in Egypt, Libya and Saudi Arabia.
4. When no day is open the header still reads «لا يوجد يوم مفتوح · آخر يوم مقفول» with that day's date, as before.
5. **Reading:** he compared the header with the invoice, which carries the date of the sale, so the date he expects in the header is today's. The date the work day was opened on is no longer shown there. Which operations the ledger lists is unchanged: they are still those of the open work day.

### 3. A letter standing alone is written the same way everywhere in a PDF (N3, N4)

> «"١ جراه" … مش متكاملة مع الكونتينر نفسه ولا هي ده خطأ إملائي؟ فيعني راجعها كده وشوفها هي بتحصل كده مع غيرها ولا لا.»

1. The cause is in the PDF library, not in the name and not in the layout. It gives every character of a document one slot in the embedded font, and when two different characters reach the same glyph the second slot receives an unrelated glyph. Left-to-right text is not shaped, so the «م» of «5:55 م» was the plain letter; the «م» that ends «جرام» was its stand-alone form. Both reach the «م» glyph, and the second was drawn as «ه».
2. `pdfArabic`, through which every PDF of the app writes its text, now writes an Arabic letter with no letter beside it in its stand-alone form, whichever direction it is drawn in. A document then never reaches one glyph through two characters.
3. The answer to «بتحصل كده مع غيرها»: yes, before this change, for any word ending in a stand-alone «م» on an invoice timed «م», and any word ending in a stand-alone «ص» on an invoice timed «ص». Nothing else on the invoice was affected.
4. The font, the sizes and the layout of the invoice are unchanged.
5. `app/test/pdf_glyph_slot_test.dart` builds the invoice of the screenshot, morning and afternoon, branded and original, and fails if any two characters of a document share a glyph. It also shows the library fault on its own, so a later library version that fixes it is noticed.

### 4. The shared file is named «الفاتورة» (N3)

> «عاوز أشيل اللي هي بيبان "الدفتر إنفويس"، أنا عاوز أخليها "الفاتورة" بس، الفاتورة... فاتورة مبيعات، أو نخليها "الفاتورة" عادي.»

1. The invoice file handed to WhatsApp, to the share sheet and to printing is named «الفاتورة.pdf». The name was `eldaftar-invoice-` and the invoice number.
2. **Reading:** «الفاتورة بس» is taken literally, so the invoice number is no longer part of the file name. It is still printed on the invoice.
3. Every invoice file now has the same name, so each handoff writes its file in its own folder and an earlier file is never overwritten while another app reads it. On Android and iOS the folders are temporary and those older than a day are removed. On Windows they are dated folders under «الدفتر\الفواتير» in Documents.
4. From «مظهر الفاتورة», a branded copy is exported as «الفاتورة.pdf» and the fixed original as «المستند الأصلي.pdf».
5. The title printed at the top of the invoice («فاتورة بيع») is unchanged.

### 5. The invoice message is sent as its own step, after the PDF (N3)

> «الرسالة اللي بتتبعت مع كل فاتورة ناقصة، اللي هي الرسالة اللي بتتبعت مع الواتساب … قابلة للتعديل عن طريق الإعدادات … اللي هي الرسالة اللي بتتبعت مع الـ PDF اللي هي غير الـ PDF.»

1. The message and its settings page are the existing ones: «المزيد» → «الفاتورة» → «رسالة الفاتورة», with the saved text or the default text of ADR 0040. Nothing about the text changes.
2. WhatsApp keeps only one of a document and a text handed over together, so the PDF is handed over alone. On Android the text is no longer put in the same intent; on iOS it is no longer put in the same share.
3. «إرسال الفاتورة PDF على واتساب» opens the customer's chat with the PDF, as before. When the owner comes back to the app, the customer's chat opens again with the message typed in, once. On iOS, where the share sheet closes inside the app, the message opens as soon as the sheet has closed.
4. After the PDF step the dialog shows a second button, «إرسال رسالة الفاتورة على واتساب», to open the message again or after a failure.
5. The dialog says what happened at each step: the PDF is open in the chat and the message follows; the message is open in the chat; WhatsApp could not be opened for the message; or the message could not be prepared and the invoice went alone. A message that cannot be prepared is no longer dropped in silence.
6. Without a customer number WhatsApp asks him to choose the chat, once for the PDF and once for the message.
7. Windows is unchanged: the chat opens with the message typed in and the PDF is highlighted for him to drag.
8. «نعم، أُرسلت» stays the owner's own confirmation ([ADR 0006](0006-owner-confirmed-whatsapp-dispatch.md)). Opening either step records nothing.
9. **Reading:** he asks for the message to arrive with every invoice. WhatsApp offers no way to send both in one step, so two sends by him are needed; the app chains them from one press.

### 6. A customer name may be written in Latin letters (N3)

> «اسم العميل مش بيبان فوق الرقم، يعني هو أول سطر المفروض يبان اسم العميل وتاني سطر الرقم بتاعه عادي.»

1. A customer name holds at least one Arabic or Latin letter. The rule was «at least one Arabic letter»: in the table constraint, in the server's name check, in the capture from a sale, and in the app.
2. A customer captured from a sale or a purchase keeps the name typed there. The placeholder «عميل» followed by the phone is used only when no name was typed (or it has no letter).
3. A file that still carries the placeholder takes the name of the next sale to that phone that has one. A file that has a name is never renamed by a sale.
4. Files already created with the placeholder took the name of the sale that created them. Three files on the development project were renamed, two of them the owner's.
5. Every such rename is an «edited» entry in the file's history with the old name, marked as automatic, with the operation it came from.
6. Builds released before this change refuse a customer whose name has no Arabic letter and would fail to open «بيانات العملاء». The app now sends the header `X-Eldafttar-Customer-Names: 1`; a request without it receives such a name as «عميل» followed by the name, which those builds accept. The pattern is the one of [ADR 0051](0051-balances-below-zero.md).
7. The card and the customer's file are unchanged: the name is the first line and the number is under it.

### 7. The WhatsApp-group pill on the customer card (N3, N5, the recording)

> «"تم تسجيله في جروب الواتساب" و"لم يتم تسجيله في جروب الواتساب" … بدل ما يخش جوه كارت العميل … أدوس عليه بس يغير اللون وخلاص.»
> «ولو داس … في خانة كده اللي هي اسمها "جروب الواتساب"، يكون الاسم العميل ده بياناته بقى موجودة فيه.»

1. Each card on «بيانات العملاء» carries a pill like the old app's «تم التصليح»: «لم يتم تسجيله في جروب الواتساب» with a red outline and red text, or «تم تسجيله في جروب الواتساب» in green. Red is the theme's error role and green its success role; no colour was added.
2. One tap switches it. There is no page inside the file and no review step. The pill shows a small progress mark while the server saves, and changes colour when the server has answered. A failure leaves the colour as it was and says why.
3. The mark is the existing `in_whatsapp_group` of ADR 0044, saved through the existing customer status command with its idempotency key. Nothing else about the customer changes with it.
4. The «جروب الواتساب» filter at the top of the page lists the customers whose pill is green. That is the «خانة» of N5; it existed already.
5. The small «في الجروب» tag on the card is replaced by the pill. Inside the file, the «في الجروب» mark and the «إضافة لجروب الواتساب» action stay.
6. Whoever may not change customers sees the pill and cannot press it. An archived file's pill cannot be pressed.

## Not covered

- N1: he is still reviewing the daily ledger, «الجرد» and their weights. Nothing is built from it.
- The default text of the invoice message is unchanged. He quoted «تشرفنا بالتعامل معكم» as an example of such a message, not as its wording; he can write it in «رسالة الفاتورة».
- The invoice file name on Windows keeps no invoice number either. If he wants the number back in the name, decision 4 point 2 is the line to change.
- The other PDFs take the correction of decision 3 through the shared helper but have no glyph test of their own.

## Data and compatibility impact

- One migration, `20261201100000_customer_names_any_script`. It relaxes one check constraint, replaces three functions, patches `private.customer_view`, and renames the placeholder files. No table or column is added.
- Installed builds keep working: they still open «بيانات العملاء» (decision 6 point 6), they still send the PDF, and their purchase form still asks for the scrap karat until they are updated.
- No change to money, weights, stock, or the ledger read.
- Rollback: the client changes are a client rollback. The name rule cannot be tightened again without first renaming the files that now hold a Latin name.
