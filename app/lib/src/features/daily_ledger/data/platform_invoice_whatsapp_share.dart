import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/invoice_whatsapp_share.dart';

final class PlatformInvoiceWhatsappShare implements InvoiceWhatsappShare {
  const PlatformInvoiceWhatsappShare();

  static const _channel = MethodChannel('eldafttar/whatsapp_share');

  @override
  Future<WhatsappShareResult> sharePdf({
    required Uint8List pdf,
    required String filename,
    required String? phoneDigits,
    required String text,
    Rect? origin,
  }) async {
    if (Platform.isAndroid) {
      return _android(pdf, filename, phoneDigits);
    }
    if (Platform.isIOS) return _ios(pdf, filename, origin);
    if (Platform.isWindows) return _windows(pdf, filename, phoneDigits, text);
    return WhatsappShareResult.failed;
  }

  Future<WhatsappShareResult> _android(
    Uint8List pdf,
    String filename,
    String? phoneDigits,
  ) async {
    final file = await _freshFile(
      Directory(_join((await getTemporaryDirectory()).path, 'invoices')),
      filename,
      pdf,
      keep: const Duration(days: 1),
    );
    try {
      // WhatsApp keeps only one of a document and a text sent together, so
      // the invoice goes alone; the message follows as its own step.
      final result = await _channel.invokeMethod<String>('sharePdf', {
        'path': file.path,
        'phone': phoneDigits,
      });
      return switch (result) {
        'opened' => WhatsappShareResult.opened,
        'not_installed' => WhatsappShareResult.notInstalled,
        _ => WhatsappShareResult.failed,
      };
    } catch (_) {
      return WhatsappShareResult.failed;
    }
  }

  Future<WhatsappShareResult> _ios(
    Uint8List pdf,
    String filename,
    Rect? origin,
  ) async {
    final file = await _freshFile(
      Directory(_join((await getTemporaryDirectory()).path, 'invoices')),
      filename,
      pdf,
      keep: const Duration(days: 1),
    );
    try {
      // The invoice goes alone, as on Android; the message follows.
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          sharePositionOrigin: origin,
        ),
      );
      return result.status == ShareResultStatus.success
          ? WhatsappShareResult.sheetOpened
          : WhatsappShareResult.failed;
    } catch (_) {
      return WhatsappShareResult.failed;
    }
  }

  Future<WhatsappShareResult> _windows(
    Uint8List pdf,
    String filename,
    String? phoneDigits,
    String text,
  ) async {
    final root = await getApplicationDocumentsDirectory();
    final file = await _freshFile(
      Directory(_join(_join(root.path, 'الدفتر'), 'الفواتير')),
      filename,
      pdf,
    );
    final encoded = Uri.encodeComponent(text);
    final direct = phoneDigits == null
        ? Uri.parse('whatsapp://send?text=$encoded')
        : Uri.parse('whatsapp://send?phone=$phoneDigits&text=$encoded');
    final https = phoneDigits == null
        ? Uri.https('wa.me', '/', {'text': text})
        : Uri.https('wa.me', '/$phoneDigits', {'text': text});
    try {
      final opened = await launchUrl(
        direct,
        mode: LaunchMode.externalNonBrowserApplication,
      );
      if (!opened) {
        await launchUrl(https, mode: LaunchMode.externalApplication);
      }
    } on PlatformException {
      try {
        await launchUrl(https, mode: LaunchMode.externalApplication);
      } catch (_) {
        return WhatsappShareResult.failed;
      }
    }
    await Process.run('explorer.exe', ['/select,', file.path]);
    return WhatsappShareResult.opened;
  }
}

/// Writes [pdf] as [filename] inside a new folder of [root].
///
/// Every invoice file carries the same name, so each handoff gets its own
/// folder and an earlier file is never overwritten while another app is still
/// reading it. [keep] removes temporary folders older than that; the device
/// clock is used for this housekeeping only.
Future<File> _freshFile(
  Directory root,
  String filename,
  Uint8List pdf, {
  Duration? keep,
}) async {
  final now = DateTime.now();
  await root.create(recursive: true);
  if (keep != null) {
    try {
      await for (final entity in root.list()) {
        final modified = (await entity.stat()).modified;
        if (now.difference(modified) > keep) {
          await entity.delete(recursive: true);
        }
      }
    } catch (_) {
      // Housekeeping never blocks a handoff.
    }
  }
  String two(int value) => value.toString().padLeft(2, '0');
  final stamp =
      '${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}.${two(now.minute)}.${two(now.second)}.'
      '${now.millisecond.toString().padLeft(3, '0')}';
  final folder = Directory(_join(root.path, stamp));
  await folder.create(recursive: true);
  final file = File(_join(folder.path, filename));
  await file.writeAsBytes(pdf, flush: true);
  return file;
}

String _join(String directory, String name) {
  final separator = Platform.pathSeparator;
  return directory.endsWith(separator)
      ? '$directory$name'
      : '$directory$separator$name';
}
