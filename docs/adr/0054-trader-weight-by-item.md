# ADR 0054: «إضافة إلى المخزون» on a trader's account, item by item

Date: 2026-11-25
Status: implemented in the Flutter client and on development `xchapwvmvoefriqcxtvn` (migration `20261125110000_trader_weight_by_item`). Owner acceptance is open; «الحسابات» has not had his page review.
Source: the owner's voice note B7 of 2026-11-25 ([answers](../operations/owner-answers-2026-11-25.md)) and the developer's go-ahead of the same day. It closes the first point [ADR 0053](0053-owner-answers-2026-11-25.md) left open.

## What he said

The alert names a trader whose weight was not added. He opens the trader's account, presses «إضافة إلى المخزون» on his card, and enters the 100 grams «سواء هم 50 جرام خواتم، 30 جرام حلقان … أكني بدخل إضافة أو تعديل وزنة», «عشان يتشيك إن أنا خلصت الإضافة».

## What was there

A weight received from a trader with «استلام ذهب» is one record: one name, one category, one karat, a weight and a count. It stays the trader's until a transfer makes it the shop's stock, under the same name, against money or against a weight owed to the trader. One record could not become several items.

## Decisions

1. **«إضافة إلى المخزون» opens a form that takes the weight by item.** It shows «وزنة <التاجر>» and what is left of it («عيار 21: 100.00 جرام و20 قطعة»). Each line is «اختيار النوع», «الوزن» and «الكمية», the fields of «إضافة أو تعديل وزنة»; «صنف آخر» adds a line. The items are the shop's own list: the built-in names he did not delete, the names he added, and names already in use. With several weights from one trader he first chooses «الوزنة».

2. **The karat is the one the weight was received in.** It is shown beside each line and is not chosen. Stock is kept by category and karat, and what leaves the trader's weight must enter the shop's stock in the same karat; a weight of two karats is two received weights.

3. **A part may be entered, and the alert stays until the whole weight is.** The form shows «يتبقى من الوزنة» as he types. The server already counts a trader's weight as not added while any of its grams are left, so 80 of 100 grams keeps the alert and the last 20 clear it. This answers the question his note left open.

4. **The grams and the pieces end together.** The pieces are the count typed at «استلام ذهب». Entering all the grams with pieces left over, or the reverse, is refused («الوزن والعدد يجب أن ينتهيا معاً أو يبقيا معاً.»), as the existing transfer refuses it. More than the weight is refused.

5. **The trader is owed the weight entered, in its karat, and no money is asked.** The review says «يُسجَّل لحساب <التاجر>: 80.00 جرام عيار 21». This is the existing transfer against a weight owed, with the weight fixed to what was entered. He did not say what his account should show after the addition; the old app's account shows a weight («وزنة 21»), and his «وزنة التجار» is a weight he took from traders, so a weight owed is the reading closest to his words. Buying a trader's weight for money stays where it was: tapping the weight in his account.

6. **It reviews before it saves**, like the other forms: the lines, what is left of the weight, and what is recorded for the trader. The reason recorded is «إضافة إلى المخزون»; the form asks for none.

7. **Server: the existing transfer, with `lines`.** A transfer that carries `lines` goes to `private.post_ownership_transfer_by_item`; one without is the transfer as it was. The new function takes the total from the trader's lot once, creates one stock lot and one allocation row per line under its item name, posts the same stock increase, and records the weight owed. It refuses totals that are not the sum of the lines, a weight owed that is not the weight entered in the received karat, a name that is not an item, and a weight that is not one of items received from a trader. The operation kind, its trail label and every read are unchanged, and a retry with the same key is the same operation.

8. **Other weights open the step they had**: a trader's bullion, coins or scrap, and a weight the shop itself received for later.

## Not covered

- **«استلام ذهب» is unchanged.** It still asks for a name, a category and a count when the weight is received, and that count is what the lines must add up to. He described receiving «100 جرام»; whether he wants to give a count there waits for the review of «الحسابات».
- **A trader's bullion, coins and scrap** are not entered by item. Bullion and coins already carry their item from «استلام ذهب».
- **«سجل العمليات» and the account's activity call the operation «نقل ملكية».** The label belongs to the existing operation; his word for it, and the other terms on «الحسابات», wait for that page's review ([glossary](../owner-glossary.md)).
- **The weight owed is shown on his account in the page's existing lines**, by karat as received, not converted to 21.
- **A deleted item** is not offered by the form; the server does not refuse its name.
- The operation cannot be edited or deleted afterwards, as the existing transfer cannot.
- Seen on the emulator on 2026-11-25, from the alert to the cleared alert, in both themes ([record](../operations/owner-answers-2026-11-25.md), section 5); the fixes that followed were not run there again. Not seen on a phone. The form was looked at from captures at 320 and 1440 px in both themes, and a widget test holds it at 320 px with a 130 % font.

## Checked

- `supabase/tests/trader_weight_by_item_hosted.sql` on development, as one batch that rolls back: once together with the migration before it was applied, and once against the applied function. Both ended `RESULT ok`. It covers the refusals, his example (50 g of «خواتم» and 30 g of «حلقان» out of 100 g), the alert kept by a part and cleared by the rest, the weight owed, a retry, the transfer without lines, a bullion weight, a caller outside the shop, and `private.assert_shop_lots`.
- App: `dart analyze` clean; `flutter test` 2,103 passed. `app/test/trader_stock_form_test.dart` holds the rule and the form in both themes; `app/test/inventory_widget_test.dart` holds the button on the trader's account opening this form; `app/test/inventory_capture_test.dart` captures it.
