import 'dart:typed_data';
import 'dart:ui' show Rect;

enum WhatsappShareResult { opened, sheetOpened, notInstalled, failed }

abstract interface class InvoiceWhatsappShare {
  Future<WhatsappShareResult> sharePdf({
    required Uint8List pdf,
    required String filename,
    required String? phoneDigits,

    /// The invoice message. Only Windows uses it here, where the chat
    /// opens with the text and the owner drags the file in. Android and
    /// iOS hand the PDF over alone: WhatsApp keeps only one of a document
    /// and a text sent together, so the dialog sends the message after.
    required String text,

    /// Anchor for the iPad share popover; ignored elsewhere.
    Rect? origin,
  });
}
