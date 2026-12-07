import '../../../theme/cash_input.dart';
import '../../../theme/gram_input.dart';
import 'package:flutter/material.dart';

import '../../../theme/app_banner.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/message_tone.dart';
import '../../daily_ledger/presentation/ledger_form_fields.dart';
import '../../onboarding/presentation/guide_card.dart';
import '../domain/inventory_models.dart';
import 'inventory_copy.dart';
import '../../../theme/count_input.dart';

class InventoryPage extends StatelessWidget {
  const InventoryPage({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.scrollController,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.contentMaxWidth,
            ),
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                AppTokens.spaceMd,
                AppTokens.spaceMd,
                AppTokens.spaceXl,
              ),
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class InventoryNotice extends StatelessWidget {
  const InventoryNotice({
    super.key,
    required this.message,
    this.error = false,
    this.tone,
    this.messageKey = const Key('inventory-status'),
  });

  final String message;
  final bool error;

  /// Overrides the tone derived from [error] (info or error).
  final MessageTone? tone;
  final Key messageKey;

  @override
  Widget build(BuildContext context) {
    return AppBanner(
      tone: tone ?? (error ? MessageTone.error : MessageTone.info),
      title: message,
      titleKey: messageKey,
    );
  }
}

class EffectList extends StatelessWidget {
  const EffectList(this.command, {super.key});
  final ReviewedCommand command;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('command-effects'),
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'مراجعة العملية',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 8),
            for (final effect in command.effects)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  effectCopy(effect),
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    height: 1.45,
                  ),
                ),
              ),
            if (command.effects.isEmpty)
              Text(
                'لا تغيّر هذه العملية النقدية أو الذهب.',
                style: TextStyle(color: scheme.onPrimaryContainer),
              ),
            for (final note in command.notes)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  inventoryNoteCopy(note),
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    height: 1.45,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'ستُحدّث الأرصدة بعد تأكيد الحفظ.',
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

class CommandActions extends StatelessWidget {
  const CommandActions({
    super.key,
    required this.busy,
    required this.readOnly,
    required this.canReview,
    required this.canSubmit,
    required this.unconfirmed,
    required this.onReview,
    required this.onSubmit,
    required this.onRetry,
  });

  final bool busy;
  final bool readOnly;
  final bool canReview;
  final bool canSubmit;
  final bool unconfirmed;
  final VoidCallback onReview;
  final VoidCallback onSubmit;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          key: const Key('command-review'),
          onPressed: busy || readOnly || unconfirmed || !canReview
              ? null
              : onReview,
          child: const Text('مراجعة العملية'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('command-submit'),
          onPressed: busy || readOnly || unconfirmed || !canSubmit
              ? null
              : onSubmit,
          child: Text(busy ? 'جارٍ الإرسال' : 'تأكيد العملية'),
        ),
        if (unconfirmed) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('command-retry'),
            onPressed: busy ? null : onRetry,
            child: const Text('التحقق وإعادة المحاولة'),
          ),
        ],
      ],
    );
  }
}

Widget inventoryField({
  required BuildContext context,
  required TextEditingController controller,
  required String label,
  required Key fieldKey,
  FocusNode? focusNode,
  TextInputType keyboard = TextInputType.text,
  TextInputAction action = TextInputAction.next,
  String? hint,
  bool enabled = true,
  bool cashAmount = false,
  int maxLength = 200,
}) {
  final numeric =
      cashAmount ||
      keyboard == TextInputType.number ||
      keyboard.decimal == true ||
      keyboard.signed == true;
  final resolvedKeyboard = cashAmount && keyboard == TextInputType.text
      ? const TextInputType.numberWithOptions(decimal: true)
      : keyboard;
  return TextField(
    key: fieldKey,
    controller: controller,
    focusNode: focusNode,
    enabled: enabled,
    maxLength: maxLength,
    keyboardType: resolvedKeyboard,
    textDirection: cashAmount || numeric ? TextDirection.ltr : null,
    textAlign: TextAlign.right,
    autocorrect: numeric ? false : true,
    enableSuggestions: numeric ? false : true,
    // Every decimal field that is not cash is a weight.
    inputFormatters: cashAmount
        ? [CashInputFormatter(signed: resolvedKeyboard.signed == true)]
        : resolvedKeyboard.decimal == true
        ? const [GramInputFormatter()]
        : numeric
        ? const [CountInputFormatter()]
        : null,
    textInputAction: action,
    // A number or a short name needs no «0/200» under it; the count only
    // helps on long free text such as a reason. Hiding it also keeps the
    // space between fields even.
    decoration: ledgerFieldDecoration(
      context,
      label: label,
      hint: hint,
    ).copyWith(counterText: numeric || maxLength <= 200 ? '' : null),
  );
}

class InventoryGuide extends StatelessWidget {
  const InventoryGuide({
    super.key,
    required this.steps,
    required this.step,
    required this.onAction,
    required this.onSkip,
  });

  final List<({String title, String description, String action})> steps;
  final int step;
  final VoidCallback onAction;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final current = steps[step.clamp(0, steps.length - 1)];
    return GuideCard(
      title: current.title,
      description: current.description,
      progress: '${step + 1} / ${steps.length}',
      actionLabel: current.action,
      onAction: onAction,
      onSkip: onSkip,
    );
  }
}
