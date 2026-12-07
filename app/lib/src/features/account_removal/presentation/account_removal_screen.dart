import 'package:flutter/material.dart';

import '../../../theme/app_banner.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/message_tone.dart';
import '../../../theme/shop_instant.dart';
import '../../daily_ledger/application/idempotency_key.dart';
import '../domain/account_removal.dart';

/// Arabic copy of «مسح الحساب» and «تصفير الحساب» (ADR 0059).
abstract final class AccountRemovalCopy {
  static const deleteTitle = 'مسح الحساب';
  static const resetTitle = 'تصفير الحساب';
  static const intro = 'يُرسل طلبك إلى الإدارة، ولا يُمسح شيء قبل موافقتها.';
  static const deleteGoes =
      'يُمسح المحل وكل بياناته نهائياً: الدفتر والعمليات والمخزون والكسر '
      'والنقدية والعملاء والنوتة والمرمات والملاحظات والتقارير، وحسابات '
      'الشركاء والموظفين وفريق عد التقفيل، وصورة المحل واللوجو.';
  static const deleteAfter =
      'بعد المسح لا يمكن الدخول بهذا الحساب، ويمكن التسجيل بنفس البريد من جديد.';
  static const resetGoes =
      'يُمسح: كل العمليات والأرصدة والمخزون والكسر والنقدية والعملاء '
      'والنوتة والمرمات والملاحظات والتقارير وحسابات التجار.';
  static const resetStays =
      'يبقى: المحل وبياناته، وحسابك وحسابات الشركاء والموظفين وفريق عد '
      'التقفيل، والاشتراك، وصورة المحل واللوجو، ووسائل الدفع، ومظهر '
      'الفاتورة ورسالتها، وأسماء الأصناف.';
  static const resetAfter =
      'بعد التصفير يبدأ الدفتر من جديد كأن المحل سُجّل الآن.';
  static const goesTitle = 'ما الذي يحدث';
  static const deleteConfirm = 'فهمت أن المسح نهائي ولا يمكن التراجع عنه.';
  static const resetConfirm = 'فهمت أن التصفير لا يمكن التراجع عنه.';
  static const deleteSend = 'إرسال طلب المسح';
  static const resetSend = 'إرسال طلب التصفير';
  static const sending = 'جارٍ الإرسال…';
  static const sent = 'تم إرسال الطلب إلى الإدارة.';
  static const pendingTitle = 'الطلب بانتظار موافقة الإدارة';
  static const executingTitle = 'جارٍ تنفيذ الطلب';
  static const cancel = 'إلغاء الطلب';
  static const cancelling = 'جارٍ الإلغاء…';
  static const cancelled = 'تم إلغاء الطلب.';
  static const loadFailed = 'تعذر تحميل حالة الطلب.';
  static const retry = 'إعادة المحاولة';
  static const sendFailed = 'تعذر إرسال الطلب ولم يُحفظ. حاول مرة أخرى.';
  static const cancelFailed = 'تعذر إلغاء الطلب. حاول مرة أخرى.';
  static const requestOpen = 'يوجد طلب آخر بانتظار الإدارة.';
  static const decided = 'ردّت الإدارة على الطلب قبل إلغائه.';
  static const forbidden = 'هذه الصفحة لصاحب المحل فقط.';

  static String kindName(AccountRemovalKind kind) => switch (kind) {
    AccountRemovalKind.delete => 'مسح الحساب',
    AccountRemovalKind.reset => 'تصفير الحساب',
  };

  static String sentAt(AccountRemovalKind kind, String at) =>
      'طلب ${kindName(kind)}، أُرسل في $at.';
  static String rejectedTitle(AccountRemovalKind kind) =>
      'رفضت الإدارة طلب ${kindName(kind)}';
  static String reason(String text) => 'السبب: $text';
  static String resetDone(String at) => 'تم تصفير الحساب في $at.';
}

enum _Phase { loading, loadFailed, ready }

/// The owner's page for one of the two actions. The owner opens it from
/// «المزيد»; partners and employees never see the entry, and the server
/// refuses them.
class AccountRemovalScreen extends StatefulWidget {
  const AccountRemovalScreen({
    super.key,
    required this.kind,
    required this.gateway,
    this.timeZone,
    this.newKey = newIdempotencyKey,
  });

  final AccountRemovalKind kind;
  final AccountRemovalGateway gateway;
  final String? timeZone;
  final String Function() newKey;

  @override
  State<AccountRemovalScreen> createState() => _AccountRemovalScreenState();
}

class _AccountRemovalScreenState extends State<AccountRemovalScreen> {
  _Phase _phase = _Phase.loading;
  AccountRemovalRequest? _latest;
  bool _understood = false;
  bool _busy = false;
  ({MessageTone tone, String text})? _outcome;
  // Kept while a send has no answer, so a retry is the same request.
  String? _pendingKey;

  bool get _isDelete => widget.kind == AccountRemovalKind.delete;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _phase = _Phase.loading);
    try {
      final latest = await widget.gateway.latest();
      if (!mounted) return;
      setState(() {
        _latest = latest;
        _phase = _Phase.ready;
      });
    } on AccountRemovalException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.loadFailed;
        _outcome = error.failure == AccountRemovalFailure.forbidden
            ? (tone: MessageTone.error, text: AccountRemovalCopy.forbidden)
            : null;
      });
    }
  }

  Future<void> _send() async {
    if (_busy || !_understood) return;
    final key = _pendingKey ??= widget.newKey();
    setState(() {
      _busy = true;
      _outcome = null;
    });
    try {
      final saved = await widget.gateway.request(
        kind: widget.kind,
        requestKey: key,
      );
      if (!mounted) return;
      setState(() {
        _pendingKey = null;
        _latest = saved;
        _understood = false;
        _outcome = (tone: MessageTone.success, text: AccountRemovalCopy.sent);
      });
    } on AccountRemovalException catch (error) {
      if (!mounted) return;
      // Only an unanswered send keeps its key for the retry.
      if (error.failure != AccountRemovalFailure.unavailable) {
        _pendingKey = null;
      }
      setState(() {
        _outcome = (
          tone: MessageTone.error,
          text: switch (error.failure) {
            AccountRemovalFailure.requestOpen => AccountRemovalCopy.requestOpen,
            AccountRemovalFailure.forbidden => AccountRemovalCopy.forbidden,
            _ => AccountRemovalCopy.sendFailed,
          },
        );
      });
      if (error.failure == AccountRemovalFailure.requestOpen) {
        await _reloadQuietly();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(AccountRemovalRequest request) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _outcome = null;
    });
    try {
      final saved = await widget.gateway.cancel(request.id);
      if (!mounted) return;
      setState(() {
        _latest = saved;
        _outcome = (
          tone: MessageTone.success,
          text: AccountRemovalCopy.cancelled,
        );
      });
    } on AccountRemovalException catch (error) {
      if (!mounted) return;
      setState(() {
        _outcome = (
          tone: MessageTone.error,
          text: switch (error.failure) {
            AccountRemovalFailure.decided => AccountRemovalCopy.decided,
            AccountRemovalFailure.forbidden => AccountRemovalCopy.forbidden,
            _ => AccountRemovalCopy.cancelFailed,
          },
        );
      });
      if (error.failure == AccountRemovalFailure.decided) {
        await _reloadQuietly();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reloadQuietly() async {
    try {
      final latest = await widget.gateway.latest();
      if (mounted) setState(() => _latest = latest);
    } on AccountRemovalException {
      // The outcome already says what failed.
    }
  }

  String _at(DateTime instant) => shopInstantText(instant, widget.timeZone);

  @override
  Widget build(BuildContext context) {
    final title = _isDelete
        ? AccountRemovalCopy.deleteTitle
        : AccountRemovalCopy.resetTitle;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppTokens.contentMaxWidth,
          ),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_outcome case final outcome?) ...[
                AppBanner(
                  key: const Key('account-removal-outcome'),
                  tone: outcome.tone,
                  title: outcome.text,
                ),
                const SizedBox(height: AppTokens.spaceMd),
              ],
              ...switch (_phase) {
                _Phase.loading => [
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ],
                _Phase.loadFailed => [
                  AppBanner(
                    tone: MessageTone.error,
                    title: AccountRemovalCopy.loadFailed,
                    actionLabel: AccountRemovalCopy.retry,
                    actionKey: const Key('account-removal-retry'),
                    onAction: _load,
                  ),
                ],
                _Phase.ready => _ready(context),
              },
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _ready(BuildContext context) {
    final latest = _latest;
    if (latest != null && latest.isOpen) return [_openCard(latest)];
    return [
      if (latest != null && latest.status == AccountRemovalStatus.rejected) ...[
        AppBanner(
          key: const Key('account-removal-rejected'),
          tone: MessageTone.warning,
          title: AccountRemovalCopy.rejectedTitle(latest.kind),
          message: AccountRemovalCopy.reason(latest.rejectReason ?? ''),
        ),
        const SizedBox(height: AppTokens.spaceMd),
      ],
      if (latest != null &&
          latest.status == AccountRemovalStatus.done &&
          latest.kind == AccountRemovalKind.reset &&
          !_isDelete) ...[
        AppBanner(
          key: const Key('account-removal-reset-done'),
          tone: MessageTone.info,
          title: AccountRemovalCopy.resetDone(
            _at(latest.finishedAt ?? latest.decidedAt ?? latest.requestedAt),
          ),
        ),
        const SizedBox(height: AppTokens.spaceMd),
      ],
      _explanation(context),
      const SizedBox(height: AppTokens.spaceMd),
      CheckboxListTile(
        key: const Key('account-removal-understood'),
        value: _understood,
        onChanged: _busy
            ? null
            : (value) => setState(() => _understood = value ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: Text(
          _isDelete
              ? AccountRemovalCopy.deleteConfirm
              : AccountRemovalCopy.resetConfirm,
        ),
      ),
      const SizedBox(height: AppTokens.spaceSm),
      FilledButton(
        key: const Key('account-removal-send'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppTokens.minControlSize),
          backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError,
        ),
        onPressed: _busy || !_understood ? null : _send,
        child: Text(
          _busy
              ? AccountRemovalCopy.sending
              : _isDelete
              ? AccountRemovalCopy.deleteSend
              : AccountRemovalCopy.resetSend,
        ),
      ),
    ];
  }

  Widget _explanation(BuildContext context) {
    final theme = Theme.of(context);
    final lines = _isDelete
        ? const [AccountRemovalCopy.deleteGoes, AccountRemovalCopy.deleteAfter]
        : const [
            AccountRemovalCopy.resetGoes,
            AccountRemovalCopy.resetStays,
            AccountRemovalCopy.resetAfter,
          ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AccountRemovalCopy.goesTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Text(AccountRemovalCopy.intro, style: theme.textTheme.bodyMedium),
            for (final line in lines) ...[
              const SizedBox(height: AppTokens.spaceSm),
              Text(line, style: theme.textTheme.bodyLarge),
            ],
          ],
        ),
      ),
    );
  }

  Widget _openCard(AccountRemovalRequest request) {
    final executing = request.status == AccountRemovalStatus.executing;
    return AppBanner(
      key: const Key('account-removal-pending'),
      tone: MessageTone.pending,
      title: executing
          ? AccountRemovalCopy.executingTitle
          : AccountRemovalCopy.pendingTitle,
      message: AccountRemovalCopy.sentAt(
        request.kind,
        _at(request.requestedAt),
      ),
      actionLabel: executing
          ? null
          : _busy
          ? AccountRemovalCopy.cancelling
          : AccountRemovalCopy.cancel,
      actionKey: const Key('account-removal-cancel'),
      onAction: executing || _busy ? null : () => _cancel(request),
    );
  }
}
