import 'opening_catalog.dart';
import 'opening_issue.dart';
import 'quantities.dart';
import 'invoice_pricing.dart';

enum FinancialKind { sale, purchase, expense, scrapSale, customerReturn }

enum FinancialIssue {
  invalidTotal,
  invalidTender,
  tenderMismatch,
  invalidItem,
  linePriceMismatch,
  missingDescription,
  invalidCustomer,
  pricingMismatch,
}

final class FinancialItemInput {
  const FinancialItemInput({
    required this.category,
    required this.karat,
    required this.grams,
    required this.count,
    required this.name,
    this.linePricePounds,
    this.recordedMilligrams,
  });

  final String category;
  final int karat;
  final String grams;

  /// The weight already recorded for a line being edited, as wire milligrams.
  /// Entering what the screen shows for it keeps the recorded weight.
  final String? recordedMilligrams;
  final String count;
  final String name;
  final String? linePricePounds;
}

final class FinancialTenderInput {
  const FinancialTenderInput({required this.method, required this.pounds});

  final CashMethod method;
  final String pounds;
}

final class FinancialDraftResult {
  const FinancialDraftResult._(this.draft, this.issue);
  final FinancialDraft? draft;
  final FinancialIssue? issue;

  bool get isValid => draft != null;
}

/// Exact, canonical command data. This layer never depends on Flutter or HTTP.
final class FinancialDraft {
  const FinancialDraft._({
    required this.kind,
    required this.total,
    required this.items,
    required this.tenders,
    required this.description,
    required this.customerName,
    required this.customerPhone,
    required this.note,
    required this.cashPaid,
    this.pricing,
  });

  final FinancialKind kind;
  final Piastres total;
  final List<Map<String, Object?>> items;
  final List<Map<String, Object?>> tenders;
  final String description;
  final String customerName;
  final String customerPhone;
  final String note;
  final Piastres cashPaid;
  final InvoicePricing? pricing;

  static FinancialDraftResult compose({
    required FinancialKind kind,
    required String totalPounds,
    required List<FinancialItemInput> items,
    required List<FinancialTenderInput> tenders,
    String description = '',
    String customerName = '',
    String customerPhone = '',
    String note = '',
    InvoicePricing? pricing,
  }) {
    final parsedTotal = Piastres.parsePounds(totalPounds.trim());
    if (parsedTotal is! Accepted<Piastres> ||
        parsedTotal.value.value == BigInt.zero) {
      return const FinancialDraftResult._(null, FinancialIssue.invalidTotal);
    }
    if (pricing != null &&
        (pricing.total != parsedTotal.value ||
            (kind != FinancialKind.sale && kind != FinancialKind.purchase))) {
      return const FinancialDraftResult._(null, FinancialIssue.pricingMismatch);
    }
    if (description.length > 300 ||
        (kind == FinancialKind.expense && description.trim().isEmpty)) {
      return const FinancialDraftResult._(
        null,
        FinancialIssue.missingDescription,
      );
    }
    if (customerName.length > 200 ||
        customerPhone.length > 20 ||
        note.length > 1000 ||
        (customerPhone.isNotEmpty &&
            !RegExp(r'^\+?[0-9]{7,15}$').hasMatch(customerPhone))) {
      return const FinancialDraftResult._(null, FinancialIssue.invalidCustomer);
    }
    if (tenders.isEmpty || tenders.length > 4) {
      return const FinancialDraftResult._(null, FinancialIssue.invalidTender);
    }
    final tenderRows = <Map<String, Object?>>[];
    final seen = <CashMethod>{};
    var tenderSum = BigInt.zero;
    for (final tender in tenders) {
      final amount = Piastres.parsePounds(tender.pounds.trim());
      if (!seen.add(tender.method) ||
          amount is! Accepted<Piastres> ||
          amount.value.value == BigInt.zero) {
        return const FinancialDraftResult._(null, FinancialIssue.invalidTender);
      }
      tenderSum += amount.value.value;
      tenderRows.add({
        'method': tender.method.code,
        'piastres': amount.value.wire,
      });
    }
    if (tenderSum != parsedTotal.value.value) {
      return const FinancialDraftResult._(null, FinancialIssue.tenderMismatch);
    }
    final parsedCashPaid = Piastres.parseWire(tenderSum.toString());
    if (parsedCashPaid is! Accepted<Piastres>) {
      return const FinancialDraftResult._(null, FinancialIssue.invalidTender);
    }
    if ((kind == FinancialKind.expense && items.isNotEmpty) ||
        (kind != FinancialKind.expense &&
            (items.isEmpty || items.length > 50))) {
      return const FinancialDraftResult._(null, FinancialIssue.invalidItem);
    }
    final itemRows = <Map<String, Object?>>[];
    var linePriceSum = BigInt.zero;
    var pricedLines = 0;
    for (final item in items) {
      final isScrap = item.category == 'scrap';
      final category = StockCategory.byCode(item.category);
      // A sale may hold scrap lines (owner note B1 of 2026-12-07, ADR 0058
      // decision 16); a standalone return may not.
      if ((isScrap && kind == FinancialKind.customerReturn) ||
          (kind == FinancialKind.scrapSale && !isScrap) ||
          (!isScrap &&
              (category == null || !category.allowsKarat(item.karat))) ||
          (isScrap && !ScrapKarats.allowed.contains(item.karat)) ||
          item.name.trim().isEmpty ||
          item.name.length > 120) {
        return const FinancialDraftResult._(null, FinancialIssue.invalidItem);
      }
      var weight = Milligrams.parseGrams(item.grams.trim());
      final recorded = item.recordedMilligrams == null
          ? null
          : Milligrams.parseWire(item.recordedMilligrams!);
      if (weight is Accepted<Milligrams> && recorded is Accepted<Milligrams>) {
        weight = Milligrams.parseWire(
          matchRecordedWeight(
            weight.value.value,
            recorded.value.value,
          ).toString(),
        );
      }
      final pieces = isScrap ? null : PieceCount.parseWire(item.count.trim());
      if (weight is! Accepted<Milligrams> ||
          weight.value.value == BigInt.zero ||
          (!isScrap &&
              (pieces is! Accepted<PieceCount> ||
                  pieces.value.value == BigInt.zero))) {
        return const FinancialDraftResult._(null, FinancialIssue.invalidItem);
      }
      String? linePrice;
      if (item.linePricePounds != null &&
          item.linePricePounds!.trim().isNotEmpty) {
        final parsed = Piastres.parsePounds(item.linePricePounds!.trim());
        if (parsed is! Accepted<Piastres> ||
            parsed.value.value == BigInt.zero) {
          return const FinancialDraftResult._(null, FinancialIssue.invalidItem);
        }
        linePrice = parsed.value.wire;
        linePriceSum += parsed.value.value;
        pricedLines++;
      }
      itemRows.add({
        'category': item.category,
        'karat': item.karat,
        'milligrams': weight.value.wire,
        'count': isScrap ? null : (pieces as Accepted<PieceCount>).value.wire,
        'item_name': item.name.trim(),
        'line_price_piastres': linePrice,
      });
    }
    if (pricedLines != 0 &&
        (pricedLines != items.length ||
            linePriceSum != (pricing?.base.value ?? parsedTotal.value.value))) {
      return const FinancialDraftResult._(
        null,
        FinancialIssue.linePriceMismatch,
      );
    }
    return FinancialDraftResult._(
      FinancialDraft._(
        kind: kind,
        total: parsedTotal.value,
        items: List.unmodifiable(itemRows),
        tenders: List.unmodifiable(tenderRows),
        description: description.trim(),
        customerName: customerName.trim(),
        customerPhone: customerPhone.trim(),
        note: note.trim(),
        cashPaid: parsedCashPaid.value,
        pricing: pricing,
      ),
      null,
    );
  }

  /// A sale that holds a scrap line goes to `post_daily_ledger_trade_v3`.
  bool get holdsScrapLines =>
      kind == FinancialKind.sale && saleHoldsScrapLines(toJson());

  Map<String, Object?> toJson() {
    if (kind == FinancialKind.customerReturn) {
      return {
        'version': 1,
        'kind': 'customer_return',
        'total_piastres': total.wire,
        'tenders': tenders,
        'items': items,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'note': note,
      };
    }
    return {
      'version': pricing == null ? 1 : 2,
      'kind': kind == FinancialKind.scrapSale ? 'scrap_sale' : kind.name,
      'total_piastres': total.wire,
      'tenders': tenders,
      'items': items,
      'description': description,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'note': note,
      if (pricing != null) 'pricing': pricing!.toJson(),
    };
  }
}

/// Whether a sale payload holds a scrap line (ADR 0058 decision 16). Only such
/// a sale needs `post_daily_ledger_trade_v3`; installed builds never send one.
bool saleHoldsScrapLines(Object? payload) =>
    payload is Map &&
    payload['kind'] == 'sale' &&
    payload['items'] is List &&
    (payload['items'] as List).any(
      (item) => item is Map && item['category'] == 'scrap',
    );
