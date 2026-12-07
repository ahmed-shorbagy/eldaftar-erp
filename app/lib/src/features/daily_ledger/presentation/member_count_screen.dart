import 'package:flutter/material.dart';

import '../../../theme/app_banner.dart';
import '../../../theme/app_confirm.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/gram_input.dart';
import '../../../theme/keyboard_dismiss.dart';
import '../../../theme/message_tone.dart';
import '../application/financial_gateway.dart';
import '../application/idempotency_key.dart';
import '../domain/closing_item_grid.dart';
import '../domain/jewelry_items.dart';
import '../domain/member_count.dart';
import '../domain/opening_catalog.dart';
import '../domain/opening_issue.dart';
import '../domain/quantities.dart';
import 'closing_item_grid_view.dart';
import 'ledger_form_fields.dart';
import 'opening_copy.dart';

/// What happened to the count he sent.
enum MemberCountOutcome { closed, forReview }

/// The count form an employee was given (owner note A7 of 2026-12-07). He
/// types what he counted and sends it. He sees no balance: the form holds
/// item names only, and the answer says whether the day closed or the count
/// went to the owner, never a figure.
class MemberCountScreen extends StatefulWidget {
  const MemberCountScreen({
    super.key,
    required this.gateway,
    required this.userId,
    required this.form,
  });

  final MemberCountGateway gateway;
  final String userId;
  final MemberCountForm form;

  @override
  State<MemberCountScreen> createState() => _MemberCountScreenState();
}

class _MemberCountScreenState extends State<MemberCountScreen> {
  late final ClosingItemGrid _main;
  late final ClosingItemGrid _second;
  final _counts = <String, TextEditingController>{};
  final _weights = <String, TextEditingController>{};
  final _scrap = <int, TextEditingController>{};
  bool _showWeights = false;
  bool _secondTable = false;
  bool _busy = false;

  /// Kept until the server answers for sure; a retry sends the same count.
  String? _key;
  Map<String, Object?>? _sent;
  String? _error;
  bool _unknown = false;

  bool get _locked => _busy || _key != null;

  @override
  void initState() {
    super.initState();
    final names = shopJewelryItems(
      widget.form.itemStates,
      alsoKnown: widget.form.knownItems,
    );
    _main = ClosingItemGrid.forCount(
      karats: ClosingItemGrid.mainKarats,
      jewelryNames: names,
      pieces: widget.form.pieces,
    );
    _second = ClosingItemGrid.forCount(
      karats: ClosingItemGrid.secondKarats,
      jewelryNames: names,
    );
    for (final grid in [_main, _second]) {
      for (final row in grid.rows) {
        for (final karat in row.karats) {
          final key = ClosingItemGridView.cellKey(row.name, karat);
          _counts[key] = TextEditingController();
          _weights[key] = TextEditingController();
        }
      }
    }
    for (final karat in widget.form.scrapKarats) {
      _scrap[karat] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final field in [
      ..._counts.values,
      ..._weights.values,
      ..._scrap.values,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  Map<String, Object?>? _readCount() {
    String normalized(String text, int places) =>
        canonicalNumericEntry(text, decimalPlaces: places) ?? text;
    final cells = <(String, int), (String, String)>{};
    for (final grid in [_main, if (_secondTable) _second]) {
      for (final row in grid.rows) {
        for (final karat in row.karats) {
          final key = ClosingItemGridView.cellKey(row.name, karat);
          cells[(row.name, karat)] = (
            normalized(_counts[key]!.text, 0),
            _showWeights
                ? normalized(_weights[key]!.text, gramDecimalPlaces)
                : '',
          );
        }
      }
    }
    final stock = <Map<String, Object?>>[];
    for (final grid in [_main, if (_secondTable) _second]) {
      final draft = grid.toObservations(cells);
      if (draft is ClosingGridRejected) {
        setState(
          () => _error = draft.issue == ClosingGridIssue.weightWithoutCount
              ? 'اكتب العدد قبل الوزن.'
              : 'أدخل عدداً صحيحاً لكل خانة.',
        );
        return null;
      }
      stock.addAll((draft as ClosingGridReady).stock);
    }
    final scrap = <Map<String, Object?>>[];
    for (final entry in _scrap.entries) {
      final text = normalized(entry.value.text, gramDecimalPlaces);
      final grams = Milligrams.parseGrams(text);
      if (text.isEmpty || grams is! Accepted<Milligrams>) {
        setState(() => _error = 'أدخل وزن الكسر الفعلي لكل عيار.');
        return null;
      }
      scrap.add({'karat': entry.key, 'milligrams': grams.value.wire});
    }
    return {'stock': stock, 'scrap': scrap};
  }

  Future<void> _send() async {
    if (_busy) return;
    final counts = _sent ?? _readCount();
    if (counts == null) return;
    if (_key == null) {
      final go = await showAppConfirm(
        context,
        title: 'إرسال العد؟',
        message: 'بعد الإرسال لا يمكن تعديله.',
        confirmLabel: 'إرسال',
        confirmKey: const Key('member-count-send-confirm'),
        cancelKey: const Key('member-count-send-cancel'),
      );
      if (!mounted || !go) return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _sent = counts;
      _key ??= newIdempotencyKey();
    });
    final result = await widget.gateway.submitMemberCount(
      callerUserId: widget.userId,
      idempotencyKey: _key!,
      taskId: widget.form.taskId,
      counts: counts,
    );
    if (!mounted) return;
    switch (result) {
      case MemberCountAccepted(:final closed):
        Navigator.of(context).pop(
          closed ? MemberCountOutcome.closed : MemberCountOutcome.forReview,
        );
      case MemberCountRejected(:final code):
        setState(() {
          _busy = false;
          _unknown = false;
          _key = null;
          _sent = null;
          _error = code == 'task_unavailable'
              ? 'انتهى نموذج العد أو أُلغي. لم يُرسل شيء.'
              : 'تعذر إرسال العد. تحقق من الاتصال ثم أعد المحاولة.';
        });
      case MemberCountUnknown():
        setState(() {
          _busy = false;
          _unknown = true;
          _error = 'لم نتأكد من وصول العد. أعد الإرسال؛ لن يُحسب مرتين.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('نموذج عدّ التقفيل')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(AppTokens.spaceMd),
              children: [
                Text(
                  'عدّ يوم ${formatServerDate(widget.form.businessDate)}',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppTokens.spaceSm),
                const Text(
                  'اكتب ما عددته فعلاً ثم أرسله لصاحب المحل. النقدية لا تُعدّ هنا.',
                ),
                const SizedBox(height: AppTokens.spaceMd),
                Text('المخزون', style: theme.textTheme.titleMedium),
                ClosingItemGridView(
                  grid: _main,
                  counts: _counts,
                  weights: _weights,
                  showWeights: _showWeights,
                  readOnly: _locked,
                  onShowWeights: (value) =>
                      setState(() => _showWeights = value),
                ),
                SwitchListTile(
                  key: const Key('member-count-second-table'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('يوجد عيار 14 و22'),
                  value: _secondTable,
                  onChanged: _locked
                      ? null
                      : (value) => setState(() => _secondTable = value),
                ),
                if (_secondTable)
                  ClosingItemGridView(
                    grid: _second,
                    counts: _counts,
                    weights: _weights,
                    showWeights: _showWeights,
                    readOnly: _locked,
                    onShowWeights: (value) =>
                        setState(() => _showWeights = value),
                    controls: false,
                  ),
                if (_scrap.isNotEmpty) ...[
                  const SizedBox(height: AppTokens.spaceMd),
                  Text('الكسر', style: theme.textTheme.titleMedium),
                  for (final karat in orderedKarats(_scrap.keys.toList())) ...[
                    const SizedBox(height: AppTokens.spaceSm),
                    TextField(
                      key: Key('member-count-scrap-$karat'),
                      controller: _scrap[karat],
                      readOnly: _locked,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => dismissKeyboard(),
                      onTapOutside: dismissKeyboardOnTapOutside,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: const [GramInputFormatter()],
                      decoration: ledgerFieldDecoration(
                        context,
                        label: 'كسر عيار $karat بالجرام',
                      ),
                    ),
                  ],
                ],
                if (_error != null) ...[
                  const SizedBox(height: AppTokens.spaceMd),
                  AppBanner(
                    key: const Key('member-count-error'),
                    tone: _unknown ? MessageTone.warning : MessageTone.error,
                    title: _error!,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            key: const Key('member-count-submit'),
            onPressed: _busy ? null : _send,
            child: Text(
              _busy
                  ? 'بانتظار تأكيد الإرسال'
                  : _unknown
                  ? 'إعادة الإرسال'
                  : 'إرسال العد',
            ),
          ),
        ),
      ),
    );
  }
}
