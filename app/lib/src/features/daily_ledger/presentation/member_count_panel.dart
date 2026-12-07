import 'dart:async';

import 'package:flutter/material.dart';

import '../../../theme/app_banner.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/message_tone.dart';
import '../application/financial_gateway.dart';
import '../application/idempotency_key.dart';
import '../domain/member_count.dart';

/// «عدّ الموظفين» on «تقفيل اليومية» (owner note A7 of 2026-12-07: «يظهر
/// أسماء الموظفين … تشيك بوكس … أحمد يظهرله في الموبايل الجدول ده»).
///
/// The owner, or a partner holding the page, ticks employees and sends them
/// the day's count. A count that matches closes the day on the server; one
/// that does not comes back here for review, and [onReview] fills the form
/// with it.
class MemberCountPanel extends StatefulWidget {
  const MemberCountPanel({
    super.key,
    required this.gateway,
    required this.userId,
    required this.onReview,
    this.reviewingTaskId,
    this.locked = false,
    this.refreshEvery = const Duration(seconds: 30),
  });

  final MemberCountGateway gateway;
  final String userId;
  final void Function(MemberCountEntry member) onReview;

  /// The count now in the form, if any.
  final String? reviewingTaskId;

  /// While the close is being sent, nothing here changes.
  final bool locked;
  final Duration refreshEvery;

  @override
  State<MemberCountPanel> createState() => _MemberCountPanelState();
}

class _MemberCountPanelState extends State<MemberCountPanel> {
  MemberCountBoard? _board;
  bool _failed = false;
  bool _busy = false;
  String? _message;
  MessageTone _tone = MessageTone.info;
  final _selected = <String>{};

  /// One key per give or untick until the server answers it for sure, so a
  /// retry is the same request.
  final _keys = <String, String>{};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(widget.refreshEvery, (_) {
      if (!_busy) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final board = await widget.gateway.memberCounts(
        callerUserId: widget.userId,
      );
      if (!mounted) return;
      setState(() {
        _board = board;
        _failed = false;
        _selected.removeWhere(
          (id) => !board.members.any((member) => member.userId == id),
        );
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _send() async {
    if (_busy || _selected.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    var sent = 0;
    var unknown = false;
    String? refused;
    for (final memberId in _selected.toList()) {
      final scope = 'assign:$memberId';
      final key = _keys[scope] ??= newIdempotencyKey();
      final result = await widget.gateway.changeMemberCount(
        callerUserId: widget.userId,
        idempotencyKey: key,
        action: 'assign',
        memberId: memberId,
      );
      if (!mounted) return;
      switch (result) {
        case MemberCountAccepted():
          _keys.remove(scope);
          _selected.remove(memberId);
          sent++;
        case MemberCountRejected(:final code):
          _keys.remove(scope);
          refused = code;
        case MemberCountUnknown():
          unknown = true;
      }
    }
    await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (unknown) {
        _tone = MessageTone.warning;
        _message =
            'لم نتأكد من إرسال النموذج لبعض الموظفين. اضغط «إرسال نموذج العد» مرة أخرى.';
      } else if (refused != null) {
        _tone = MessageTone.error;
        _message = refused == 'day_closed'
            ? 'يوم العمل مغلق. لا يُرسل نموذج عدّ.'
            : 'تعذر إرسال نموذج العد. تحقق من الصلاحية ثم أعد المحاولة.';
      } else if (sent > 0) {
        _tone = MessageTone.success;
        _message = 'أُرسل نموذج العد. يظهر للموظف خلال دقيقة.';
      }
    });
  }

  Future<void> _revoke(MemberCountTask task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final scope = 'revoke:${task.taskId}';
    final key = _keys[scope] ??= newIdempotencyKey();
    final result = await widget.gateway.changeMemberCount(
      callerUserId: widget.userId,
      idempotencyKey: key,
      action: 'revoke',
      taskId: task.taskId,
    );
    if (!mounted) return;
    if (result is! MemberCountUnknown) _keys.remove(scope);
    await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (result) {
        case MemberCountAccepted():
          _tone = MessageTone.success;
          _message = 'أُلغي نموذج العد.';
        case MemberCountRejected():
          _tone = MessageTone.info;
          _message = 'انتهى النموذج من قبل.';
        case MemberCountUnknown():
          _tone = MessageTone.warning;
          _message = 'لم نتأكد من إلغاء النموذج. أعد المحاولة.';
      }
    });
  }

  String _remaining(MemberCountTask task) {
    final minutes = task.expiresAt
        .difference(_board!.serverNow)
        .inMinutes
        .clamp(0, 240);
    return 'أُرسل له نموذج العد · ينتهي بعد $minutes دقيقة';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final board = _board;
    final locked = widget.locked || _busy;
    return Column(
      key: const Key('member-count-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('عدّ الموظفين', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppTokens.spaceSm / 2),
        Text(
          'علّم من يعدّ اليوم ثم اضغط «إرسال نموذج العد». يظهر له النموذج خلال دقيقة، ولا يرى أي رصيد. لو طابق عدّه الدفتر تُقفل اليومية، ولو فيه فرق يرجع إليك هنا للمراجعة.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppTokens.spaceSm),
        if (board == null && _failed)
          AppBanner(
            key: const Key('member-count-failed'),
            tone: MessageTone.warning,
            title: 'تعذر تحميل الموظفين',
            actionLabel: 'إعادة المحاولة',
            onAction: _load,
          )
        else if (board == null)
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (board.members.isEmpty)
          const Text('لا يوجد موظفون في المحل.')
        else ...[
          for (final member in board.members) _row(member, locked),
          const SizedBox(height: AppTokens.spaceSm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonal(
              key: const Key('member-count-send'),
              onPressed: locked || _selected.isEmpty || board.dayId == null
                  ? null
                  : _send,
              child: Text(_busy ? 'جارٍ الإرسال' : 'إرسال نموذج العد'),
            ),
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: AppTokens.spaceSm),
          AppBanner(
            key: const Key('member-count-message'),
            tone: _tone,
            title: _message!,
          ),
        ],
      ],
    );
  }

  Widget _row(MemberCountEntry member, bool locked) {
    final task = member.task;
    if (task != null && task.live) {
      return ListTile(
        key: Key('member-count-${member.userId}'),
        contentPadding: EdgeInsets.zero,
        title: Text(member.displayName),
        subtitle: Text(_remaining(task)),
        trailing: TextButton(
          key: Key('member-count-revoke-${member.userId}'),
          onPressed: locked ? null : () => _revoke(task),
          child: const Text('إلغاء النموذج'),
        ),
      );
    }
    if (task != null && task.forReview) {
      final reviewing = widget.reviewingTaskId == task.taskId;
      return ListTile(
        key: Key('member-count-${member.userId}'),
        contentPadding: EdgeInsets.zero,
        title: Text(member.displayName),
        subtitle: Text(
          reviewing
              ? 'عدّه معروض في النموذج للمراجعة'
              : 'أرسل عدّه وفيه فرق عن الدفتر',
        ),
        trailing: TextButton(
          key: Key('member-count-review-${member.userId}'),
          onPressed: locked || reviewing ? null : () => widget.onReview(member),
          child: const Text('مراجعة عدّه'),
        ),
      );
    }
    final note = switch (task?.state) {
      'expired' => 'انتهى وقت النموذج',
      'revoked' => 'أُلغي النموذج',
      'closed' => 'قُفلت اليومية بعدّه',
      _ => null,
    };
    return CheckboxListTile(
      key: Key('member-count-${member.userId}'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(member.displayName),
      subtitle: note == null ? null : Text(note),
      value: _selected.contains(member.userId),
      onChanged: locked
          ? null
          : (value) => setState(() {
              if (value == true) {
                _selected.add(member.userId);
              } else {
                _selected.remove(member.userId);
              }
            }),
    );
  }
}
