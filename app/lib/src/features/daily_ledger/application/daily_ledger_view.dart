import '../domain/postgres_integer.dart';
import '../domain/quantities.dart';

/// Server read model. Quantities stay the strings the server sent.
final class DailyLedgerView {
  const DailyLedgerView({
    required this.state,
    required this.entitlementStatus,
    required this.canConfirm,
    required this.businessDay,
    required this.cash,
    required this.stock,
    required this.scrap,
    required this.feed,
    this.daySummary,
    this.feedCursor,
    this.tradeChangeSequence,
    this.journalContext,
    this.dayReset = false,
    this.lastClosedBusinessDate,
  });

  final String state;
  final String entitlementStatus;
  final bool canConfirm;
  final LedgerBusinessDay? businessDay;
  final List<LedgerCashLine> cash;
  final List<LedgerStockLine> stock;
  final List<LedgerScrapLine> scrap;
  final List<LedgerFeedLine> feed;
  final LedgerDaySummary? daySummary;
  final LedgerFeedCursor? feedCursor;

  /// Server sequence of the latest edit/delete; invalidates cached older pages.
  final String? tradeChangeSequence;
  final LedgerJournalContext? journalContext;

  /// True when no financial day is open and the home flows were zeroed.
  final bool dayReset;

  /// Newest closed business date, `YYYY-MM-DD`, when the server sent one.
  final String? lastClosedBusinessDate;

  bool get isConfirmed => state == 'confirmed';
  bool get isUninitialized => state == 'uninitialized';

  /// Overall confirmed cash, calculated exactly from the four server balances.
  String? get totalCashPounds {
    if (!isConfirmed) return null;
    final values = <BigInt>[];
    for (final line in cash) {
      final parsed = parseSignedBalance(line.piastres);
      if (parsed == null) return null;
      values.add(parsed);
    }
    final total = PostgresInteger.checkedSum(values);
    return total == null ? null : signedDecimalText(total, 2);
  }
}

/// Journal identity and rollover timing are supplied by the server.
/// While a financial day is open, home journal follows that day until close.
final class LedgerJournalContext {
  const LedgerJournalContext({
    required this.businessDate,
    required this.dayIds,
    required this.serverNow,
    required this.nextMidnightAt,
    required this.returnCount,
    required this.noteCount,
  });
  final String businessDate;
  final List<String> dayIds;
  final DateTime serverNow, nextMidnightAt;
  final int returnCount, noteCount;

  Duration get untilNextMidnight => nextMidnightAt.difference(serverNow);

  /// The shop's calendar date at [serverNow], as `YYYY-MM-DD`.
  ///
  /// [businessDate] is the day the open work day was opened, which is days
  /// old when a day is left open; this is today. It comes from the server's
  /// next shop-local midnight and never from the device clock. A local
  /// midnight lies within twelve hours of a UTC midnight for every zone from
  /// UTC-11:59 to UTC+12, so twelve hours later is always inside the UTC date
  /// that the next shop day carries, and today is the day before it.
  String get shopToday {
    final next = nextMidnightAt.toUtc().add(const Duration(hours: 12));
    final today = DateTime.utc(next.year, next.month, next.day - 1);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${today.year.toString().padLeft(4, '0')}-'
        '${two(today.month)}-${two(today.day)}';
  }
}

final class LedgerDaySummary {
  const LedgerDaySummary({
    required this.salePiastres,
    required this.purchasePiastres,
    required this.expensePiastres,
    required this.saleCount,
    required this.purchaseCount,
    required this.expenseCount,
    this.goldByBucket = const [],
    this.repairPiastres = '0',
    this.repairCount = 0,
  });

  final String salePiastres;
  final String purchasePiastres;
  final String expensePiastres;
  final int saleCount;
  final int purchaseCount;
  final int expenseCount;
  final List<LedgerGoldMovement> goldByBucket;
  final String repairPiastres;
  final int repairCount;

  BigInt goldMilligrams({required String kind, required int karat}) =>
      goldByBucket
          .where((line) => line.kind == kind && line.karat == karat)
          .fold(
            BigInt.zero,
            (sum, line) => sum + BigInt.parse(line.milligrams),
          );
}

final class LedgerGoldMovement {
  const LedgerGoldMovement({
    required this.kind,
    required this.category,
    required this.karat,
    required this.milligrams,
    required this.count,
  });
  final String kind;
  final String category;
  final int karat;
  final String milligrams;
  final String count;
}

final class LedgerBusinessDay {
  const LedgerBusinessDay({
    required this.id,
    required this.businessDate,
    required this.openedAt,
  });

  final String id;
  final String businessDate;
  final String openedAt;
}

final class LedgerCashLine {
  const LedgerCashLine({
    required this.method,
    required this.labelAr,
    required this.piastres,
    required this.pounds,
    this.archived = false,
  });

  final String method;
  final String labelAr;
  final String piastres;
  final String pounds;
  final bool archived;
}

final class LedgerStockLine {
  const LedgerStockLine({
    required this.category,
    required this.labelAr,
    required this.karat,
    required this.milligrams,
    required this.grams,
    required this.count,
  });

  final String category;
  final String labelAr;
  final int karat;
  final String milligrams;
  final String grams;
  final String count;
}

final class LedgerScrapLine {
  const LedgerScrapLine({
    required this.karat,
    required this.labelAr,
    required this.milligrams,
    required this.grams,
  });

  final int karat;
  final String labelAr;
  final String milligrams;
  final String grams;
}

final class LedgerFeedCursor {
  const LedgerFeedCursor({
    required this.limit,
    required this.hasMore,
    required this.direction,
    required this.serverSequence,
    required this.snapshotSequence,
    this.nextBeforeSequence,
  });

  final int limit;
  final bool hasMore;
  final String direction;
  final String serverSequence;
  final String snapshotSequence;
  final String? nextBeforeSequence;
}

final class LedgerFeedLine {
  const LedgerFeedLine({
    required this.kind,
    required this.labelAr,
    required this.operationId,
    required this.actorDisplayName,
    required this.occurredAt,
    required this.occurredAtCairo,
    this.occurredAtShop,
    this.hasNote = false,
    this.shopSequence,
    this.isDailyNote = false,
    this.isReturn = false,
    this.partyName,
    this.partyPhone,
    this.totalPounds,
    this.weightGrams,
    this.karat,
    this.paymentLabel,
    this.itemSummary,
    this.pieceCount,
  });

  final String kind;
  final String labelAr;
  final String operationId;
  final String actorDisplayName;
  final String occurredAt;
  final String occurredAtCairo;
  final String? occurredAtShop;
  final bool hasNote;
  final String? shopSequence;
  final bool isDailyNote;
  final bool isReturn;
  final String? partyName;

  /// Optional customer mobile from the trade payload when the owner recorded one.
  final String? partyPhone;
  final String? totalPounds;
  final String? weightGrams;
  final int? karat;
  final String? paymentLabel;
  final String? itemSummary;
  final String? pieceCount;

  String get displayTime => occurredAtShop ?? occurredAtCairo;
}
