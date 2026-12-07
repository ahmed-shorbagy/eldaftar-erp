/// «مسح الحساب» and «تصفير الحساب» (ADR 0059; owner note A2.1 supplied on
/// 2026-12-07). The owner asks; nothing is removed until the administration
/// approves. One request is open per shop at a time.
library;

enum AccountRemovalKind { delete, reset }

enum AccountRemovalStatus { pending, cancelled, rejected, executing, done }

AccountRemovalKind? accountRemovalKindFromApi(Object? value) => switch (value) {
  'delete' => AccountRemovalKind.delete,
  'reset' => AccountRemovalKind.reset,
  _ => null,
};

String accountRemovalKindToApi(AccountRemovalKind kind) => switch (kind) {
  AccountRemovalKind.delete => 'delete',
  AccountRemovalKind.reset => 'reset',
};

AccountRemovalStatus? _statusFromApi(Object? value) => switch (value) {
  'pending' => AccountRemovalStatus.pending,
  'cancelled' => AccountRemovalStatus.cancelled,
  'rejected' => AccountRemovalStatus.rejected,
  'executing' => AccountRemovalStatus.executing,
  'done' => AccountRemovalStatus.done,
  _ => null,
};

class AccountRemovalRequest {
  const AccountRemovalRequest({
    required this.id,
    required this.kind,
    required this.status,
    required this.requestedAt,
    this.decidedAt,
    this.rejectReason,
    this.finishedAt,
  });

  final String id;
  final AccountRemovalKind kind;
  final AccountRemovalStatus status;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final String? rejectReason;
  final DateTime? finishedAt;

  /// Waiting for the administration, or being carried out.
  bool get isOpen =>
      status == AccountRemovalStatus.pending ||
      status == AccountRemovalStatus.executing;

  /// The server's answer, read strictly; null when it is not one.
  static AccountRemovalRequest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final kind = accountRemovalKindFromApi(raw['kind']);
    final status = _statusFromApi(raw['status']);
    final requestedAt = _instant(raw['requested_at']);
    final reason = raw['reject_reason'];
    if (id is! String ||
        id.isEmpty ||
        kind == null ||
        status == null ||
        requestedAt == null ||
        (reason != null && reason is! String) ||
        (status == AccountRemovalStatus.rejected) != (reason != null)) {
      return null;
    }
    final decided = raw['decided_at'];
    final finished = raw['finished_at'];
    final decidedAt = _instant(decided);
    final finishedAt = _instant(finished);
    if ((decided != null && decidedAt == null) ||
        (finished != null && finishedAt == null)) {
      return null;
    }
    return AccountRemovalRequest(
      id: id,
      kind: kind,
      status: status,
      requestedAt: requestedAt,
      decidedAt: decidedAt,
      rejectReason: reason as String?,
      finishedAt: finishedAt,
    );
  }

  static DateTime? _instant(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;
}

enum AccountRemovalFailure {
  /// Not the owner, or the session ended.
  forbidden,

  /// Another request is already waiting.
  requestOpen,

  /// The administration already answered this request.
  decided,
  unavailable,
}

class AccountRemovalException implements Exception {
  const AccountRemovalException(this.failure);
  final AccountRemovalFailure failure;
}

abstract interface class AccountRemovalGateway {
  /// The shop's latest request, or null when it never asked.
  Future<AccountRemovalRequest?> latest();

  /// Records a request; the same [requestKey] returns the same request.
  Future<AccountRemovalRequest> request({
    required AccountRemovalKind kind,
    required String requestKey,
  });

  Future<AccountRemovalRequest> cancel(String requestId);
}
