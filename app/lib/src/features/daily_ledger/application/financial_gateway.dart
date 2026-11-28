import '../domain/closing_below_zero.dart';
import '../domain/financial_draft.dart';
import 'pending_financial_command.dart';

sealed class FinancialCommandResult {
  const FinancialCommandResult();
}

final class FinancialCommitted extends FinancialCommandResult {
  const FinancialCommitted(this.operationId, {required this.replayed});
  final String operationId;
  final bool replayed;
}

final class FinancialRejected extends FinancialCommandResult {
  const FinancialRejected(this.code);
  final String code;
}

final class FinancialUnknown extends FinancialCommandResult {
  const FinancialUnknown();
}

final class FinancialCountMismatch extends FinancialCommandResult {
  const FinancialCountMismatch(this.expectedCounts, this.dayVersion);
  final Map<String, Object?> expectedCounts;
  final int dayVersion;
}

final class FinancialDayState {
  const FinancialDayState({
    required this.state,
    this.dayId,
    this.businessDate,
    this.dayVersion,
    this.counts,
  });

  final String state;
  final String? dayId;
  final String? businessDate;
  final int? dayVersion;
  final Map<String, Object?>? counts;

  bool get isOpen => state == 'open';
  bool get isClosed => state == 'closed';
}

/// Capability for version-two named stock observations with nullable weights.
abstract interface class ClosingObservationGateway {}

/// Opening a new business day from «الجرد الفوري» when a change is confirmed
/// while the day is closed (the developer's decision of 2026-11-28: its three
/// buttons are not locked on a closed day). The server lets the owner, or a
/// partner holding «الجرد» or «تقفيل اليومية», open the day this way.
abstract interface class InventoryDayOpener {
  Future<FinancialCommandResult> openDayForInventory({
    required String callerUserId,
    required String idempotencyKey,
  });
}

/// Closing a day that holds balances below zero (owner answer of 2026-11-27:
/// a message names them, «تخطي» closes the day and they stay as they are).
abstract interface class ClosingBelowZeroGateway {
  /// The balances below zero now. Null when the server cannot say (an older
  /// server, or the read failed): the close then behaves as it did before.
  Future<ClosingBelowZero?> closingBelowZero({required String callerUserId});

  /// Closes the day for the list he was shown. The server answers
  /// `below_zero_changed` when the list is no longer the current one.
  Future<FinancialCommandResult> closeDaySkipping({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
    required Map<String, Object?> belowZero,
  });

  /// The same for a count sent by «فريق عد التقفيل».
  Future<FinancialCommandResult> closeFromStaffCountSkipping({
    required String userId,
    required String key,
    required String taskId,
    required Map<String, Object?> cash,
    required Map<String, Object?> belowZero,
  });
}

abstract class FinancialGateway {
  Future<FinancialCommandResult> retryPending({
    required String callerUserId,
    required PendingFinancialCommand command,
  });
  Future<FinancialCommandResult> postTrade({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDraft draft,
  });

  Future<FinancialDayState> dayState({required String callerUserId});

  Future<FinancialCommandResult> closeDay({
    required String callerUserId,
    required String idempotencyKey,
    required FinancialDayState expected,
    required Map<String, Object?> counted,
  });

  Future<FinancialCommandResult> openDay({
    required String callerUserId,
    required String idempotencyKey,
  });

  Future<Map<String, Object?>> operation({
    required String callerUserId,
    required String operationId,
  });
}

/// Standalone customer return. Separate from a linked sale return.
abstract interface class CustomerReturnGateway {
  Future<FinancialCommandResult> postCustomerReturn({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  });
}

final class InvoiceDispatchState {
  const InvoiceDispatchState({required this.ownerConfirmed, this.confirmedAt});
  final bool ownerConfirmed;
  final DateTime? confirmedAt;
}

final class PendingInvoice {
  const PendingInvoice({
    required this.operationId,
    required this.kind,
    required this.shopSequence,
    required this.occurredAtCairo,
    required this.customerName,
  });
  final String operationId;
  final String kind;
  final String shopSequence;
  final String occurredAtCairo;
  final String customerName;
}

final class PendingInvoicePage {
  const PendingInvoicePage(this.items, this.nextBeforeSequence);
  final List<PendingInvoice> items;
  final int? nextBeforeSequence;
}

abstract class InvoiceDispatchGateway {
  Future<PendingInvoicePage> pendingInvoiceSends({
    required String callerUserId,
    int? beforeSequence,
  });
  Future<InvoiceDispatchState> dispatchState({
    required String callerUserId,
    required String operationId,
  });

  Future<FinancialCommandResult> confirmWhatsappSend({
    required String callerUserId,
    required String operationId,
    required String idempotencyKey,
  });
}

abstract class PurchaseSettlementGateway {
  Future<FinancialCommandResult> settlePurchaseCash({
    required String callerUserId,
    required String idempotencyKey,
    required String purchaseOperationId,
    required List<Map<String, Object?>> tenders,
  });
}

abstract class CashTransferGateway {
  Future<FinancialCommandResult> transferCash({
    required String callerUserId,
    required String idempotencyKey,
    required String fromMethod,
    required String toMethod,
    required String amountPiastres,
    required String note,
  });
}

abstract class ScrapToStockGateway {
  Future<FinancialCommandResult> convertScrapToStock({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  });
}

abstract class LinkedReturnGateway {
  Future<FinancialCommandResult> returnOperation({
    required String callerUserId,
    required String idempotencyKey,
    required String originalOperationId,
    required String note,
  });
}

abstract class LedgerCorrectionGateway {
  Future<FinancialCommandResult> postCorrection({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  });
}

abstract class PartialReturnGateway {
  Future<Map<String, Object?>> remainder({
    required String callerUserId,
    required String operationId,
  });

  Future<FinancialCommandResult> postPartialReturn({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  });
}

abstract class ExchangeGateway {
  Future<FinancialCommandResult> postExchange({
    required String callerUserId,
    required String idempotencyKey,
    required Map<String, Object?> payload,
  });
}
