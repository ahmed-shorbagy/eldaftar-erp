import 'package:flutter/material.dart';

import '../../../theme/amount_format.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/message_tone.dart';
import '../domain/closing_below_zero.dart';
import '../domain/jewelry_items.dart';
import '../domain/opening_catalog.dart';
import '../domain/quantities.dart';
import 'opening_copy.dart';

/// One line for each balance below zero, with its figure, as the owner asked
/// to be told before he closes («خواتم عيار 18: -5.00 جرام»,
/// «انستا: -1,000.00 جنيه»). Cash first, then stock, then scrap.
List<String> belowZeroLines(ClosingBelowZero below) => [
  for (final line in below.cash)
    '${_cashLabel(line.method)}: ${_ltr(_pounds(line.piastres))}\u00A0جنيه',
  for (final line in below.stock)
    '${_stockLabel(line)} عيار ${line.karat}: ${_stockFigure(line)}',
  for (final line in below.scrap)
    'كسر عيار ${line.karat}: ${_ltr(displayMilligrams(line.milligrams))}\u00A0جرام',
];

/// A signed figure keeps its sign in front inside the Arabic line. The unit
/// follows it after a no-break space, so a narrow line never parts them.
String _ltr(String value) => '\u2066$value\u2069';

String _cashLabel(String method) {
  final known = CashMethod.byCode(method);
  return known == null ? method : cashMethodLabel(known);
}

/// Pounds with two decimals, grouped: «−1,000.00».
String _pounds(BigInt piastres) {
  final text = displayPounds(signedDecimalText(piastres, 2));
  return text.contains('.') ? text : '$text.00';
}

String _stockLabel(BelowZeroStock line) {
  final pooled = isPooledOpeningItem(line.itemName);
  return switch (line.category) {
    'bullion' => pooled ? 'سبائك بدون صنف' : 'سبائك ${line.itemName}',
    'coin' => pooled ? 'جنيهات بدون صنف' : line.itemName,
    _ => pooled ? 'رصيد افتتاحي (بدون صنف)' : line.itemName,
  };
}

/// The weight when it is below zero; the pieces when only they are.
String _stockFigure(BelowZeroStock line) => line.milligrams.isNegative
    ? '${_ltr(displayMilligrams(line.milligrams))}\u00A0جرام'
    : '${_ltr(line.count.toString().replaceFirst('-', '−'))}\u00A0قطعة';

/// The message before a day closes with a balance below zero. «تخطي» returns
/// true: the day closes and those balances stay as they are. «إلغاء», Back or
/// a tap outside return false: he is back on the count and nothing was sent.
Future<bool> showBelowZeroDialog(
  BuildContext context,
  ClosingBelowZero below,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => BelowZeroDialog(lines: belowZeroLines(below)),
  );
  return result == true;
}

class BelowZeroDialog extends StatelessWidget {
  const BelowZeroDialog({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = MessageColors.of(scheme, MessageTone.warning);
    return AlertDialog(
      key: const Key('close-below-zero'),
      icon: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.container,
            shape: BoxShape.circle,
            border: Border.all(color: colors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              Icons.warning_amber_rounded,
              color: colors.accent,
              size: 28,
            ),
          ),
        ),
      ),
      title: const Text('يوجد رصيد بالسالب', textAlign: TextAlign.center),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.spaceSm),
                  child: Text(
                    line,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                'اضغط «تخطي» لتقفيل اليومية وهذه الأرصدة كما هي، أو «إلغاء» للرجوع وتعديلها.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowButtonSpacing: AppTokens.spaceSm,
      actions: [
        OutlinedButton(
          key: const Key('close-below-zero-cancel'),
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(96, AppTokens.minControlSize),
          ),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('close-below-zero-skip'),
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            minimumSize: const Size(96, AppTokens.minControlSize),
          ),
          child: const Text('تخطي'),
        ),
      ],
    );
  }
}
