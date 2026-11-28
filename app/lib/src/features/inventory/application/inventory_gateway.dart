import '../../daily_ledger/application/financial_gateway.dart';
import '../../daily_ledger/application/opening_gateway.dart';
import '../../daily_ledger/application/pending_financial_command.dart';
import '../domain/inventory_item_grid.dart';
import '../domain/inventory_models.dart';

export '../domain/inventory_item_grid.dart';

class InventoryReadException implements Exception {
  const InventoryReadException([this.code]);
  final String? code;

  @override
  String toString() => 'InventoryReadException($code)';
}

final class InventoryBucket {
  const InventoryBucket({
    required this.category,
    required this.karat,
    required this.quantities,
  });

  final String category;
  final int karat;
  final QuantityTriple quantities;
}

final class InventoryDenominationRow {
  const InventoryDenominationRow({
    required this.denominationId,
    required this.label,
    required this.nominalMilligrams,
    required this.milligrams,
    required this.count,
  });

  final String? denominationId;
  final String label;
  final BigInt nominalMilligrams;
  final BigInt milligrams;
  final BigInt count;
}

final class InventoryCoinRow {
  const InventoryCoinRow({
    required this.coinTypeId,
    required this.label,
    required this.nominalMilligrams,
    required this.milligrams,
    required this.count,
  });

  final String? coinTypeId;
  final String label;
  final BigInt? nominalMilligrams;
  final BigInt milligrams;
  final BigInt count;
}

final class InventoryTotals {
  InventoryTotals(
    this.buckets, {
    BigInt? originalHeldMilligrams,
    this.traderReceived,
    this.traderWeight,
    this.denominationRows = const [],
    this.coinRows = const [],
  }) : originalHeldMilligrams = originalHeldMilligrams ?? BigInt.zero;

  final List<InventoryBucket> buckets;
  final BigInt originalHeldMilligrams;

  /// The weight received from traders, by karat (owner answer of 2026-11-25:
  /// «الوزنة اللي أنا مستلمها من التجار»). Null from a server that does not
  /// send it yet.
  final List<({int karat, BigInt milligrams})>? traderReceived;

  /// The weight taken from traders and not paid back, by karat (owner answer
  /// of 2026-11-27: «أخدت من الحاج حسين 100 جرام وسددتله 50 جرام، المفروض
  /// بقى وزنة التجار تقل 50 جرام»). The receipts minus what was paid back on
  /// the weight owed for them. Null from a server that does not send it yet.
  final List<({int karat, BigInt milligrams})>? traderWeight;

  /// What the card «وزنة التجار» shows, by karat: what was taken from traders
  /// and not paid back. A server that does not send it yet leaves what was
  /// received, and an older one the weight the shop still holds for them.
  List<({int karat, BigInt milligrams})> get traderCardWeights =>
      traderWeight ??
      traderReceived ??
      [
        for (final bucket in buckets)
          if (bucket.quantities.heldMilligrams > BigInt.zero)
            (karat: bucket.karat, milligrams: bucket.quantities.heldMilligrams),
      ];
  final List<InventoryDenominationRow> denominationRows;
  final List<InventoryCoinRow> coinRows;
}

final class LotPage {
  const LotPage(this.items, this.nextCursor);
  final List<LotSnapshot> items;
  final String? nextCursor;
}

final class MovementLine {
  const MovementLine({
    required this.id,
    required this.deltaMilligrams,
    required this.deltaCount,
    required this.movementKind,
    required this.allocationMode,
    required this.operationId,
    required this.operationKind,
    required this.createdAt,
    required this.cursor,
  });

  final String id;
  final BigInt deltaMilligrams;
  final BigInt deltaCount;
  final String movementKind;
  final String allocationMode;
  final String? operationId;
  final String? operationKind;
  final String createdAt;
  final String cursor;
}

final class MovementPage {
  const MovementPage(this.items, this.nextCursor);
  final List<MovementLine> items;
  final String? nextCursor;
}

final class TraderSummary {
  TraderSummary({
    required this.id,
    required this.displayName,
    required this.phone,
    required this.active,
    required this.createdAt,
    required this.cursor,
    BigInt? pendingReceiptCount,
  }) : pendingReceiptCount = pendingReceiptCount ?? BigInt.zero;

  final String id;
  final String displayName;
  final String phone;
  final bool active;
  final String createdAt;
  final String cursor;
  final BigInt pendingReceiptCount;
}

final class TraderPage {
  const TraderPage(this.items, this.nextCursor);
  final List<TraderSummary> items;
  final String? nextCursor;
}

final class TraderHolding {
  const TraderHolding({
    required this.category,
    required this.karat,
    required this.originalMilligrams,
    required this.originalCount,
    required this.currentMilligrams,
    required this.currentCount,
    required this.pendingReceiptCount,
  });

  final String category;
  final int karat;
  final BigInt originalMilligrams;
  final BigInt? originalCount;
  final BigInt currentMilligrams;
  final BigInt? currentCount;
  final BigInt pendingReceiptCount;
}

final class TraderDetail {
  const TraderDetail({
    required this.id,
    required this.displayName,
    required this.phone,
    required this.note,
    required this.active,
    required this.createdAt,
    required this.originalHeldMilligrams,
    required this.currentHeldMilligrams,
    required this.pendingReceiptCount,
    required this.cashPayableRemainingPiastres,
    required this.goldRemaining,
    required this.buckets,
  });

  final String id;
  final String displayName;
  final String phone;
  final String note;
  final bool active;
  final String createdAt;
  final BigInt originalHeldMilligrams;
  final BigInt currentHeldMilligrams;
  final BigInt pendingReceiptCount;
  final BigInt cashPayableRemainingPiastres;
  final List<TraderGoldBalance> goldRemaining;
  final List<TraderHolding> buckets;
}

final class TraderGoldBalance {
  const TraderGoldBalance({
    required this.karat,
    required this.initialMilligrams,
    required this.remainingMilligrams,
  });

  final int karat;
  final BigInt initialMilligrams;
  final BigInt remainingMilligrams;
}

final class TraderActivity {
  const TraderActivity({
    required this.operationId,
    required this.kind,
    required this.shopSequence,
    required this.receiptId,
    required this.createdAt,
    required this.cursor,
  });

  final String operationId;
  final String kind;
  final String shopSequence;
  final String? receiptId;
  final String createdAt;
  final String cursor;
}

final class TraderActivityPage {
  const TraderActivityPage(this.items, this.nextCursor);
  final List<TraderActivity> items;
  final String? nextCursor;
}

final class CatalogProduct {
  const CatalogProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.karat,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String category;
  final int karat;
  final String createdAt;
}

final class CatalogDenomination {
  const CatalogDenomination({
    required this.id,
    required this.label,
    required this.nominalMilligrams,
    required this.active,
    required this.createdAt,
  });

  final String id;
  final String label;
  final BigInt nominalMilligrams;
  final bool active;
  final String createdAt;
}

final class CatalogCoin {
  const CatalogCoin({
    required this.id,
    required this.label,
    required this.nominalMilligrams,
    required this.active,
    required this.createdAt,
  });

  final String id;
  final String label;
  final BigInt? nominalMilligrams;
  final bool active;
  final String createdAt;
}

final class GoldObligationView {
  const GoldObligationView({
    required this.operationId,
    required this.traderId,
    required this.karat,
    required this.initialMilligrams,
    required this.remainingMilligrams,
    required this.createdAt,
    required this.cursor,
  });

  final String operationId;
  final String? traderId;
  final int karat;
  final BigInt initialMilligrams;
  final BigInt remainingMilligrams;
  final String createdAt;
  final String cursor;
}

final class TraderObligation {
  const TraderObligation({
    required this.operationId,
    required this.unit,
    required this.karat,
    required this.original,
    required this.remaining,
    required this.createdAt,
    required this.cursor,
  });

  final String operationId;
  final String unit;
  final int? karat;
  final BigInt original;
  final BigInt remaining;
  final String createdAt;
  final String cursor;
}

/// A page that says whether the source exists. A full page keeps [nextCursor].
final class ReadPage<T> {
  const ReadPage.missing() : items = null, nextCursor = null;
  const ReadPage.ready(List<T> this.items, this.nextCursor);

  final List<T>? items;
  final String? nextCursor;
  bool get available => items != null;
}

final class ReceiptPage {
  const ReceiptPage.missing() : items = null, nextCursor = null;
  const ReceiptPage.ready(List<ReceiptSnapshot> this.items, this.nextCursor);

  final List<ReceiptSnapshot>? items;
  final String? nextCursor;
  bool get available => items != null;
}

/// A jewelry item name the shop added (active) or deleted (not active).
final class ItemNameState {
  const ItemNameState({required this.name, required this.active});

  final String name;
  final bool active;
}

/// The shop's added and deleted item names («إضافة أو حذف صنف»). Kept apart
/// from [InventoryGateway] so a screen can ask for it only where it exists.
abstract interface class ItemNamesGateway {
  /// Missing when the server has no item list yet.
  Future<ReadPage<ItemNameState>> itemNames({required String callerUserId});
}

/// The names as a map, or an empty one when the list cannot be read: the
/// built-in names then show as they always did.
Future<Map<String, bool>> readItemNameStates(
  Object? gateway,
  String callerUserId,
) async {
  if (gateway is! ItemNamesGateway) return const {};
  try {
    final page = await gateway.itemNames(callerUserId: callerUserId);
    return {for (final item in page.items ?? const []) item.name: item.active};
  } catch (_) {
    return const {};
  }
}

abstract class InventoryGateway {
  Future<InventoryTotals> totals({
    required String callerUserId,
    String? category,
    int? karat,
  });

  Future<InventoryItemGrid> itemGrid({required String callerUserId});

  Future<LotPage> lots({
    required String callerUserId,
    String? category,
    int? karat,
    String? stockClass,
    String? query,
    String? cursor,
  });

  Future<MovementPage> movements({
    required String callerUserId,
    required String lotId,
    String? cursor,
  });

  Future<TraderPage> traders({
    required String callerUserId,
    String? query,
    String? cursor,
  });

  Future<TraderDetail> trader({
    required String callerUserId,
    required String traderId,
  });

  Future<TraderActivityPage> traderActivity({
    required String callerUserId,
    required String traderId,
    String? cursor,
  });

  Future<ReceiptPage> receipts({
    required String callerUserId,
    String? ownerKind,
    String? traderId,
    String? recognition,
    String? cursor,
  });

  Future<ReadPage<CatalogProduct>> products({
    required String callerUserId,
    String? query,
    String? cursor,
  });

  Future<ReadPage<CatalogDenomination>> denominations({
    required String callerUserId,
    String? query,
    String? cursor,
  });

  Future<ReadPage<CatalogCoin>> coins({
    required String callerUserId,
    String? query,
    String? cursor,
  });

  Future<ReadPage<GoldObligationView>> goldObligations({
    required String callerUserId,
    String? cursor,
  });

  Future<ReadPage<TraderObligation>> traderObligations({
    required String callerUserId,
    required String traderId,
    String? unit,
    String? cursor,
  });

  /// Catalog idempotency lives in inventory_catalog_requests, not opening status.
  Future<StatusResult> catalogStatus({
    required String callerUserId,
    required String idempotencyKey,
  });

  /// Posts the stored envelope unchanged.
  Future<FinancialCommandResult> postStored({
    required String callerUserId,
    required PendingFinancialCommand command,
  });
}
