import '../../daily_ledger/domain/jewelry_items.dart';
import '../../daily_ledger/domain/opening_catalog.dart';
import '../../daily_ledger/domain/postgres_integer.dart';

/// Bookkeeping stock classes. Pending and trader custody are never saleable.
enum StockClass {
  ownedAvailable('owned_available'),
  ownedPending('owned_pending'),
  traderCustody('trader_custody');

  const StockClass(this.code);
  final String code;

  static StockClass? byCode(String code) {
    for (final value in StockClass.values) {
      if (value.code == code) return value;
    }
    return null;
  }
}

enum InventoryIssueCode {
  invalidInput('invalid_input'),
  overflow('overflow'),
  unsupportedCategoryKarat('unsupported_category_karat'),
  exceedsRemaining('exceeds_remaining'),
  stockPairMismatch('stock_pair_mismatch'),
  mixedObligation('mixed_obligation'),
  karatMismatch('karat_mismatch'),
  tenderMismatch('tender_mismatch'),
  emptyCommand('empty_command'),
  duplicateLine('duplicate_line'),
  custodyRequiresTransfer('custody_requires_transfer'),
  itemExists('item_exists'),
  itemHasStock('item_has_stock'),
  itemRequired('item_required'),
  nameRequired('name_required'),
  weightRequired('weight_required'),
  countRequired('count_required'),
  traderWeightExceeded('trader_weight_exceeded'),
  traderMoneyExceeded('trader_money_exceeded');

  const InventoryIssueCode(this.wire);
  final String wire;
}

sealed class InventoryResult<T> {
  const InventoryResult();
}

final class InventoryAccepted<T> extends InventoryResult<T> {
  const InventoryAccepted(this.value);
  final T value;
}

final class InventoryRejected<T> extends InventoryResult<T> {
  const InventoryRejected(this.code);
  final InventoryIssueCode code;
}

/// Open-day identity copied from the server. The client does not invent it.
final class DayAnchor {
  const DayAnchor._(this.dayId, this.versionWire);

  final String dayId;
  final String versionWire;

  static InventoryResult<DayAnchor> tryCreate(
    String dayId,
    String versionWire,
  ) {
    if (!_uuid.hasMatch(dayId) || !_canonical.hasMatch(versionWire)) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (BigInt.parse(versionWire) < BigInt.one) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    return InventoryAccepted(DayAnchor._(dayId, versionWire));
  }
}

/// Confirmed milligrams split by custody. Saleable stock is the available part.
final class QuantityTriple {
  const QuantityTriple({
    required this.availableMilligrams,
    required this.pendingMilligrams,
    required this.heldMilligrams,
    required this.availableCount,
    required this.pendingCount,
    required this.heldCount,
  });

  final BigInt availableMilligrams;
  final BigInt pendingMilligrams;
  final BigInt heldMilligrams;
  final BigInt? availableCount;
  final BigInt? pendingCount;
  final BigInt? heldCount;

  /// Shop-owned stock that can be sold. Pending and custody stay outside it.
  BigInt get saleableMilligrams => availableMilligrams;

  BigInt? get saleableCount => availableCount;
}

/// Measured weight is the stock quantity. Nominal identity is a catalog label.
final class MeasuredIdentity {
  const MeasuredIdentity({
    required this.actualMilligrams,
    this.nominalMilligrams,
  });

  final BigInt actualMilligrams;
  final BigInt? nominalMilligrams;

  BigInt get stockMilligrams => actualMilligrams;

  bool get nominalDiffers =>
      nominalMilligrams != null && nominalMilligrams != actualMilligrams;
}

enum EffectUnit { milligrams, count, piastres }

final class InventoryEffect {
  const InventoryEffect({
    required this.bucket,
    required this.unit,
    required this.delta,
    this.category,
    this.karat,
    this.method,
  });

  final String bucket;
  final EffectUnit unit;
  final BigInt delta;
  final String? category;
  final int? karat;
  final String? method;

  @override
  bool operator ==(Object other) =>
      other is InventoryEffect &&
      other.bucket == bucket &&
      other.unit == unit &&
      other.delta == delta &&
      other.category == category &&
      other.karat == karat &&
      other.method == method;

  @override
  int get hashCode => Object.hash(bucket, unit, delta, category, karat, method);
}

final class ReviewedCommand {
  const ReviewedCommand({
    required this.kind,
    required this.payload,
    required this.effects,
    this.notes = const [],
    this.partial,
  });

  final String kind;
  final Map<String, Object?> payload;
  final List<InventoryEffect> effects;
  final List<String> notes;

  /// True when a receipt or obligation is only partly closed. Null when unused.
  final bool? partial;

  Map<String, Object?> envelope(String idempotencyKey) => {
    'p_idempotency_key': idempotencyKey,
    'p_payload': payload,
  };
}

final class LotSnapshot {
  const LotSnapshot({
    required this.id,
    required this.productId,
    required this.productName,
    required this.displayName,
    required this.category,
    required this.karat,
    required this.stockClass,
    required this.remainingMilligrams,
    required this.remainingCount,
    required this.originalMilligrams,
    required this.originalCount,
    required this.legacyAggregate,
    this.denominationId,
    this.nominalMilligrams,
    this.coinTypeId,
    this.coinNominalMilligrams,
    this.traderId,
    this.originOperationId,
  });

  final String id;
  final String productId;
  final String productName;
  final String displayName;
  final String category;
  final int karat;
  final StockClass stockClass;
  final BigInt remainingMilligrams;
  final BigInt? remainingCount;
  final BigInt originalMilligrams;
  final BigInt? originalCount;
  final bool legacyAggregate;
  final String? denominationId;
  final BigInt? nominalMilligrams;
  final String? coinTypeId;
  final BigInt? coinNominalMilligrams;
  final String? traderId;
  final String? originOperationId;

  bool get tracksCount => category != 'scrap';
}

final class ReceiptSnapshot {
  const ReceiptSnapshot({
    required this.id,
    required this.ownerKind,
    required this.policy,
    required this.counterpartyName,
    required this.productId,
    required this.lotId,
    required this.category,
    required this.karat,
    required this.remainingMilligrams,
    required this.remainingCount,
    this.traderId,
    this.productName = '',
  });

  final String id;
  final String ownerKind;
  final String policy;
  final String? traderId;
  final String counterpartyName;
  final String productId;
  final String lotId;
  final String category;
  final int karat;
  final BigInt remainingMilligrams;
  final BigInt? remainingCount;
  final String productName;
}

final class AdditionLine {
  const AdditionLine({
    required this.itemName,
    required this.category,
    required this.karat,
    required this.milligrams,
    required this.count,
    this.denominationId,
    this.nominalMilligrams,
    this.coinTypeId,
    this.coinNominalMilligrams,
  });

  final String itemName;
  final String category;
  final int karat;
  final BigInt milligrams;
  final BigInt? count;
  final String? denominationId;
  final BigInt? nominalMilligrams;
  final String? coinTypeId;
  final BigInt? coinNominalMilligrams;
}

final class TenderDraft {
  const TenderDraft({required this.method, required this.piastres});

  final String method;
  final BigInt piastres;
}

sealed class TransferObligation {
  const TransferObligation();
}

final class EgpObligation extends TransferObligation {
  const EgpObligation({required this.pricePiastres, required this.tenders});

  final BigInt pricePiastres;
  final List<TenderDraft> tenders;
}

final class GoldObligationDraft extends TransferObligation {
  const GoldObligationDraft({required this.karat, required this.milligrams});

  final int karat;
  final BigInt milligrams;
}

final class DeliveryDraft {
  const DeliveryDraft({
    required this.lot,
    required this.milligrams,
    required this.count,
  });

  final LotSnapshot lot;
  final BigInt milligrams;
  final BigInt? count;
}

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
);
final _canonical = RegExp(r'^(0|[1-9][0-9]*)$');

bool inventoryPairAllowed(String category, int karat) {
  if (category == 'scrap') return ScrapKarats.allowed.contains(karat);
  return StockCategory.byCode(category)?.allowsKarat(karat) ?? false;
}

bool inventoryUuid(String value) => _uuid.hasMatch(value);

String signedWire(BigInt value) =>
    value.isNegative ? '-${value.abs()}' : value.toString();

InventoryResult<BigInt> parseSignedWire(String input) {
  if (input.startsWith('-')) {
    final magnitude = input.substring(1);
    if (magnitude == '9223372036854775808') {
      return InventoryAccepted(PostgresInteger.min);
    }
    if (!_canonical.hasMatch(magnitude)) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    final value = -BigInt.parse(magnitude);
    if (!PostgresInteger.fits(value)) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    return InventoryAccepted(value);
  }
  if (!_canonical.hasMatch(input)) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final value = BigInt.parse(input);
  if (!PostgresInteger.fits(value)) {
    return const InventoryRejected(InventoryIssueCode.overflow);
  }
  return InventoryAccepted(value);
}

InventoryResult<String> _label(String raw, {required int max}) {
  final text = raw.trim();
  if (text.isEmpty || text.length > max) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  return InventoryAccepted(text);
}

InventoryResult<String> _reason(String raw) => _label(raw, max: 1000);

Map<String, Object?> _anchor(String kind, DayAnchor day) => {
  'version': 1,
  'kind': kind,
  'expected_day_id': day.dayId,
  'expected_day_version': day.versionWire,
};

InventoryEffect _mg(String bucket, BigInt delta, String category, int karat) =>
    InventoryEffect(
      bucket: bucket,
      unit: EffectUnit.milligrams,
      delta: delta,
      category: category,
      karat: karat,
    );

InventoryEffect _count(
  String bucket,
  BigInt delta,
  String category,
  int karat,
) => InventoryEffect(
  bucket: bucket,
  unit: EffectUnit.count,
  delta: delta,
  category: category,
  karat: karat,
);

InventoryIssueCode? _take({
  required bool scrap,
  required BigInt remainingMg,
  required BigInt? remainingCount,
  required BigInt milligrams,
  required BigInt? count,
}) {
  if (!PostgresInteger.fits(milligrams) ||
      (count != null && !PostgresInteger.fits(count)) ||
      !PostgresInteger.fits(remainingMg)) {
    return InventoryIssueCode.overflow;
  }
  if (milligrams <= BigInt.zero || milligrams > remainingMg) {
    return milligrams <= BigInt.zero
        ? InventoryIssueCode.invalidInput
        : InventoryIssueCode.exceedsRemaining;
  }
  if (scrap) {
    if (count != null) return InventoryIssueCode.invalidInput;
    return null;
  }
  if (count == null || remainingCount == null || count <= BigInt.zero) {
    return InventoryIssueCode.invalidInput;
  }
  if (count > remainingCount) return InventoryIssueCode.exceedsRemaining;
  final leftMg = remainingMg - milligrams;
  final leftCount = remainingCount - count;
  if ((leftMg == BigInt.zero) != (leftCount == BigInt.zero)) {
    return InventoryIssueCode.stockPairMismatch;
  }
  return null;
}

Map<String, Object?> _quantityKeys(
  String category,
  BigInt milligrams,
  BigInt? count,
) => {
  'milligrams': milligrams.toString(),
  'count': category == 'scrap' ? null : count!.toString(),
};

InventoryResult<ReviewedCommand> reviewAddition({
  required DayAnchor day,
  required String reason,
  required List<AdditionLine> lines,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (lines.isEmpty || lines.length > 50) {
    return const InventoryRejected(InventoryIssueCode.emptyCommand);
  }
  final payloadLines = <Map<String, Object?>>[];
  final effects = <InventoryEffect>[];
  final notes = <String>[];
  for (final line in lines) {
    final name = _label(line.itemName, max: 120);
    if (name is InventoryRejected<String>) return InventoryRejected(name.code);
    if (!inventoryPairAllowed(line.category, line.karat) ||
        line.milligrams <= BigInt.zero) {
      return InventoryRejected(
        inventoryPairAllowed(line.category, line.karat)
            ? InventoryIssueCode.invalidInput
            : InventoryIssueCode.unsupportedCategoryKarat,
      );
    }
    if (!PostgresInteger.fits(line.milligrams) ||
        (line.count != null && !PostgresInteger.fits(line.count!))) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    if (line.category == 'scrap') {
      if (line.count != null) {
        return const InventoryRejected(InventoryIssueCode.invalidInput);
      }
    } else if (line.count == null || line.count! <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (line.denominationId != null &&
        (line.category != 'bullion' || !inventoryUuid(line.denominationId!))) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (line.coinTypeId != null &&
        (line.category != 'coin' || !inventoryUuid(line.coinTypeId!))) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (line.nominalMilligrams != null &&
        line.nominalMilligrams! <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (line.coinNominalMilligrams != null &&
        line.coinNominalMilligrams! <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    final identity = MeasuredIdentity(
      actualMilligrams: line.milligrams,
      nominalMilligrams: line.nominalMilligrams ?? line.coinNominalMilligrams,
    );
    if (identity.nominalDiffers) notes.add('nominal_not_stock');
    payloadLines.add({
      'item_name': (name as InventoryAccepted<String>).value,
      'category': line.category,
      'karat': line.karat,
      'milligrams': identity.stockMilligrams.toString(),
      'count': line.category == 'scrap' ? null : line.count!.toString(),
      'denomination_id': line.denominationId,
      'coin_type_id': line.coinTypeId,
    });
    effects.add(
      _mg('owned_available', line.milligrams, line.category, line.karat),
    );
    if (line.category != 'scrap') {
      effects.add(
        _count('owned_available', line.count!, line.category, line.karat),
      );
    }
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'inventory_addition',
      payload: {
        ..._anchor('inventory_addition', day),
        'reason': (why as InventoryAccepted<String>).value,
        'lines': payloadLines,
      },
      effects: effects,
      notes: notes,
    ),
  );
}

InventoryResult<ReviewedCommand> reviewReceipt({
  required DayAnchor day,
  required String ownerKind,
  required String? traderId,
  required String counterpartyName,
  required String productName,
  required String category,
  required int karat,
  required BigInt milligrams,
  required BigInt? count,
  required String recognition,
  required String note,
  String? denominationId,
  BigInt? nominalMilligrams,
  String? coinTypeId,
}) {
  final party = _label(counterpartyName, max: 200);
  if (party is InventoryRejected<String>) return InventoryRejected(party.code);
  final product = _label(productName, max: 120);
  if (product is InventoryRejected<String>) {
    return InventoryRejected(product.code);
  }
  final remark = note.trim();
  if (remark.length > 1000) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (!inventoryPairAllowed(category, karat) || milligrams <= BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.unsupportedCategoryKarat);
  }
  if (category == 'scrap') {
    if (count != null) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
  } else if (count == null || count <= BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final shopOwned = ownerKind == 'shop';
  final traderOwned = ownerKind == 'trader';
  if (!shopOwned && !traderOwned) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (traderOwned) {
    if (recognition != 'custody' ||
        traderId == null ||
        !inventoryUuid(traderId)) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
  } else if (traderId != null ||
      (recognition != 'immediate' && recognition != 'deferred')) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (denominationId != null &&
      (category != 'bullion' || !inventoryUuid(denominationId))) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (coinTypeId != null &&
      (category != 'coin' || !inventoryUuid(coinTypeId))) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (nominalMilligrams != null && nominalMilligrams <= BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final bucket = switch (recognition) {
    'immediate' => 'owned_available',
    'deferred' => 'owned_pending',
    _ => 'trader_custody',
  };
  final effects = <InventoryEffect>[_mg(bucket, milligrams, category, karat)];
  if (category != 'scrap') effects.add(_count(bucket, count!, category, karat));
  final notes = <String>[
    if (recognition == 'deferred') 'pending_not_saleable',
    if (recognition == 'custody') 'custody_not_owned',
    if (recognition == 'immediate') 'owned_now',
    if (nominalMilligrams != null && nominalMilligrams != milligrams)
      'nominal_not_stock',
  ];
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'inventory_receipt',
      payload: {
        ..._anchor('inventory_receipt', day),
        'owner_kind': ownerKind,
        'trader_id': traderId,
        'counterparty_name': (party as InventoryAccepted<String>).value,
        'product_name': (product as InventoryAccepted<String>).value,
        'category': category,
        'karat': karat,
        ..._quantityKeys(category, milligrams, count),
        'recognition': recognition,
        'denomination_id': denominationId,
        'coin_type_id': coinTypeId,
        'note': remark,
      },
      effects: effects,
      notes: notes,
    ),
  );
}

InventoryResult<ReviewedCommand> reviewRecognition({
  required DayAnchor day,
  required String reason,
  required ReceiptSnapshot receipt,
  required BigInt milligrams,
  required BigInt? count,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (receipt.policy == 'custody') {
    return const InventoryRejected(InventoryIssueCode.custodyRequiresTransfer);
  }
  if (receipt.policy != 'deferred' || receipt.ownerKind != 'shop') {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final issue = _take(
    scrap: receipt.category == 'scrap',
    remainingMg: receipt.remainingMilligrams,
    remainingCount: receipt.remainingCount,
    milligrams: milligrams,
    count: count,
  );
  if (issue != null) return InventoryRejected(issue);
  final effects = <InventoryEffect>[
    _mg('owned_pending', -milligrams, receipt.category, receipt.karat),
    _mg('owned_available', milligrams, receipt.category, receipt.karat),
  ];
  if (receipt.category != 'scrap') {
    effects
      ..add(_count('owned_pending', -count!, receipt.category, receipt.karat))
      ..add(_count('owned_available', count, receipt.category, receipt.karat));
  }
  final full = milligrams == receipt.remainingMilligrams;
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'inventory_recognition',
      payload: {
        ..._anchor('inventory_recognition', day),
        'receipt_id': receipt.id,
        ..._quantityKeys(receipt.category, milligrams, count),
        'reason': (why as InventoryAccepted<String>).value,
      },
      effects: effects,
      notes: [full ? 'full_quantity' : 'partial_quantity'],
      partial: !full,
    ),
  );
}

InventoryResult<ReviewedCommand> reviewManualLink({
  required DayAnchor day,
  required String reason,
  required ReceiptSnapshot receipt,
  required LotSnapshot lot,
  required String manualOperationId,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (receipt.policy == 'custody') {
    return const InventoryRejected(InventoryIssueCode.custodyRequiresTransfer);
  }
  if (receipt.policy != 'deferred' ||
      receipt.ownerKind != 'shop' ||
      !inventoryUuid(manualOperationId) ||
      lot.originOperationId != manualOperationId ||
      lot.stockClass != StockClass.ownedAvailable ||
      lot.productId != receipt.productId ||
      lot.category != receipt.category ||
      lot.karat != receipt.karat ||
      lot.remainingMilligrams != lot.originalMilligrams ||
      lot.remainingCount != lot.originalCount) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final issue = _take(
    scrap: receipt.category == 'scrap',
    remainingMg: receipt.remainingMilligrams,
    remainingCount: receipt.remainingCount,
    milligrams: lot.originalMilligrams,
    count: lot.originalCount,
  );
  if (issue != null) return InventoryRejected(issue);
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'receipt_manual_allocation',
      payload: {
        ..._anchor('receipt_manual_allocation', day),
        'receipt_id': receipt.id,
        'manual_operation_id': manualOperationId,
        'lot_id': lot.id,
        ..._quantityKeys(
          lot.category,
          lot.originalMilligrams,
          lot.originalCount,
        ),
        'reason': (why as InventoryAccepted<String>).value,
      },
      effects: [
        _mg('owned_pending', -lot.originalMilligrams, lot.category, lot.karat),
        if (lot.tracksCount)
          _count('owned_pending', -lot.originalCount!, lot.category, lot.karat),
      ],
      notes: const ['no_second_stock_posting'],
    ),
  );
}

InventoryResult<ReviewedCommand> reviewOwnershipTransfer({
  required DayAnchor day,
  required String reason,
  required ReceiptSnapshot receipt,
  required BigInt milligrams,
  required BigInt? count,
  required TransferObligation obligation,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (receipt.policy != 'custody' || receipt.ownerKind != 'trader') {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final issue = _take(
    scrap: receipt.category == 'scrap',
    remainingMg: receipt.remainingMilligrams,
    remainingCount: receipt.remainingCount,
    milligrams: milligrams,
    count: count,
  );
  if (issue != null) return InventoryRejected(issue);
  final effects = <InventoryEffect>[
    _mg('trader_custody', -milligrams, receipt.category, receipt.karat),
    _mg('owned_available', milligrams, receipt.category, receipt.karat),
  ];
  if (receipt.category != 'scrap') {
    effects
      ..add(_count('trader_custody', -count!, receipt.category, receipt.karat))
      ..add(_count('owned_available', count, receipt.category, receipt.karat));
  }
  final payload = <String, Object?>{
    ..._anchor('ownership_transfer', day),
    'receipt_id': receipt.id,
    ..._quantityKeys(receipt.category, milligrams, count),
    'reason': (why as InventoryAccepted<String>).value,
  };
  if (obligation is EgpObligation) {
    if (obligation.pricePiastres <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    final tenders = _tenders(obligation.tenders);
    if (tenders is InventoryRejected<List<Map<String, Object?>>>) {
      return InventoryRejected(tenders.code);
    }
    final rows =
        (tenders as InventoryAccepted<List<Map<String, Object?>>>).value;
    final sum = PostgresInteger.checkedSum([
      for (final row in obligation.tenders) row.piastres,
    ]);
    if (sum == null) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    if (sum > obligation.pricePiastres) {
      return const InventoryRejected(InventoryIssueCode.tenderMismatch);
    }
    final payable = obligation.pricePiastres - sum;
    payload['price_piastres'] = obligation.pricePiastres.toString();
    payload['tenders'] = rows;
    if (payable > BigInt.zero) {
      payload['purchase_obligation_piastres'] = payable.toString();
      effects.add(
        InventoryEffect(
          bucket: 'egp_payable',
          unit: EffectUnit.piastres,
          delta: payable,
        ),
      );
    }
    for (final tender in obligation.tenders) {
      effects.add(
        InventoryEffect(
          bucket: 'cash',
          unit: EffectUnit.piastres,
          delta: -tender.piastres,
          method: tender.method,
        ),
      );
    }
  } else if (obligation is GoldObligationDraft) {
    if (obligation.karat != receipt.karat ||
        !ScrapKarats.allowed.contains(obligation.karat) ||
        obligation.milligrams <= BigInt.zero) {
      return InventoryRejected(
        obligation.karat == receipt.karat
            ? InventoryIssueCode.invalidInput
            : InventoryIssueCode.karatMismatch,
      );
    }
    payload['obligation_karat'] = obligation.karat;
    payload['obligation_milligrams'] = obligation.milligrams.toString();
    effects.add(
      InventoryEffect(
        bucket: 'gold_payable',
        unit: EffectUnit.milligrams,
        delta: obligation.milligrams,
        karat: obligation.karat,
      ),
    );
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'ownership_transfer',
      payload: payload,
      effects: effects,
      notes: [
        obligation is EgpObligation
            ? 'egp_obligation_only'
            : 'gold_obligation_only',
        milligrams == receipt.remainingMilligrams
            ? 'full_quantity'
            : 'partial_quantity',
      ],
      partial: milligrams != receipt.remainingMilligrams,
    ),
  );
}

/// One item of a trader's weight on its way into the shop's stock.
final class TraderStockLine {
  const TraderStockLine({
    required this.itemName,
    required this.milligrams,
    required this.count,
  });

  final String itemName;
  final BigInt milligrams;
  final BigInt count;
}

/// The reason recorded with «إضافة إلى المخزون»; the form asks for none.
const traderStockReason = 'إضافة إلى المخزون';

/// «إضافة إلى المخزون» on a trader's account (owner answer of 2026-11-25:
/// «هدخل الـ 100 جرام سواء هم 50 جرام خواتم، 30 جرام حلقان … أكني بدخل إضافة
/// أو تعديل وزنة»). The received weight is entered as items, in the karat it
/// was received in. Each line becomes the shop's stock under its item; the
/// trader is owed the weight entered, in that karat. A part may be entered;
/// what is left keeps his alert. The grams and the pieces of a received
/// weight end together, as on the server.
InventoryResult<ReviewedCommand> reviewTraderStockAddition({
  required DayAnchor day,
  required ReceiptSnapshot receipt,
  required List<TraderStockLine> lines,
}) {
  final remainingCount = receipt.remainingCount;
  if (receipt.policy != 'custody' ||
      receipt.ownerKind != 'trader' ||
      receipt.category != 'worked_jewelry' ||
      remainingCount == null) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (lines.isEmpty || lines.length > 50) {
    return const InventoryRejected(InventoryIssueCode.emptyCommand);
  }
  final payloadLines = <Map<String, Object?>>[];
  for (final line in lines) {
    final name = _label(line.itemName, max: 120);
    if (name is InventoryRejected<String>) {
      return const InventoryRejected(InventoryIssueCode.itemRequired);
    }
    final label = (name as InventoryAccepted<String>).value;
    if (canonicalJewelryName(label) != label ||
        reservedItemNames.contains(label) ||
        isPooledOpeningItem(label)) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (line.milligrams <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.weightRequired);
    }
    if (line.count <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.countRequired);
    }
    if (!PostgresInteger.fits(line.milligrams) ||
        !PostgresInteger.fits(line.count)) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    payloadLines.add({
      'item_name': label,
      'milligrams': line.milligrams.toString(),
      'count': line.count.toString(),
    });
  }
  final milligrams = PostgresInteger.checkedSum([
    for (final line in lines) line.milligrams,
  ]);
  final count = PostgresInteger.checkedSum([
    for (final line in lines) line.count,
  ]);
  if (milligrams == null || count == null) {
    return const InventoryRejected(InventoryIssueCode.overflow);
  }
  if (milligrams > receipt.remainingMilligrams || count > remainingCount) {
    return const InventoryRejected(InventoryIssueCode.exceedsRemaining);
  }
  final full = milligrams == receipt.remainingMilligrams;
  if (full != (count == remainingCount)) {
    return const InventoryRejected(InventoryIssueCode.stockPairMismatch);
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'ownership_transfer',
      payload: {
        ..._anchor('ownership_transfer', day),
        'receipt_id': receipt.id,
        'milligrams': milligrams.toString(),
        'count': count.toString(),
        'reason': traderStockReason,
        'obligation_karat': receipt.karat,
        'obligation_milligrams': milligrams.toString(),
        'lines': payloadLines,
      },
      effects: [
        _mg('trader_custody', -milligrams, receipt.category, receipt.karat),
        _mg('owned_available', milligrams, receipt.category, receipt.karat),
        _count('trader_custody', -count, receipt.category, receipt.karat),
        _count('owned_available', count, receipt.category, receipt.karat),
        InventoryEffect(
          bucket: 'gold_payable',
          unit: EffectUnit.milligrams,
          delta: milligrams,
          karat: receipt.karat,
        ),
      ],
      notes: [
        'gold_obligation_only',
        full ? 'full_quantity' : 'partial_quantity',
      ],
      partial: !full,
    ),
  );
}

InventoryResult<List<Map<String, Object?>>> _tenders(
  List<TenderDraft> tenders,
) {
  if (tenders.length > 4) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final seen = <String>{};
  final rows = <Map<String, Object?>>[];
  for (final tender in tenders) {
    if (CashMethod.byCode(tender.method) == null ||
        !seen.add(tender.method) ||
        tender.piastres <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    rows.add({'method': tender.method, 'piastres': tender.piastres.toString()});
  }
  return InventoryAccepted(rows);
}

InventoryResult<ReviewedCommand> reviewGoldAcquisition({
  required DayAnchor day,
  required String itemName,
  required String category,
  required int karat,
  required BigInt milligrams,
  required BigInt? count,
  required int obligationKarat,
  required BigInt obligationMilligrams,
  required String counterpartyName,
  required String note,
  String? denominationId,
  String? coinTypeId,
  BigInt? nominalMilligrams,
  String? traderId,
}) {
  if (traderId != null && !inventoryUuid(traderId)) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final name = _label(itemName, max: 120);
  if (name is InventoryRejected<String>) return InventoryRejected(name.code);
  final party = _label(counterpartyName, max: 200);
  if (party is InventoryRejected<String>) return InventoryRejected(party.code);
  final remark = note.trim();
  if (remark.length > 1000 ||
      !inventoryPairAllowed(category, karat) ||
      milligrams <= BigInt.zero ||
      !ScrapKarats.allowed.contains(obligationKarat) ||
      obligationMilligrams <= BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (category == 'scrap') {
    if (count != null) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
  } else if (count == null || count <= BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (denominationId != null &&
      (category != 'bullion' || !inventoryUuid(denominationId))) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (coinTypeId != null &&
      (category != 'coin' || !inventoryUuid(coinTypeId))) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final effects = <InventoryEffect>[
    _mg('owned_available', milligrams, category, karat),
    if (category != 'scrap') _count('owned_available', count!, category, karat),
    InventoryEffect(
      bucket: 'gold_payable',
      unit: EffectUnit.milligrams,
      delta: obligationMilligrams,
      karat: obligationKarat,
    ),
  ];
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'gold_obligation_acquisition',
      payload: {
        ..._anchor('gold_obligation_acquisition', day),
        'category': category,
        'karat': karat,
        ..._quantityKeys(category, milligrams, count),
        'item_name': (name as InventoryAccepted<String>).value,
        'obligation_karat': obligationKarat,
        'obligation_milligrams': obligationMilligrams.toString(),
        'counterparty_name': (party as InventoryAccepted<String>).value,
        'note': remark,
        'denomination_id': denominationId,
        'coin_type_id': coinTypeId,
        'trader_id': traderId,
      },
      effects: effects,
      notes: [
        'gold_obligation_only',
        if (nominalMilligrams != null && nominalMilligrams != milligrams)
          'nominal_not_stock',
        if (obligationKarat != karat) 'explicit_obligation_karat',
        if (traderId != null) 'linked_trader',
      ],
    ),
  );
}

InventoryResult<ReviewedCommand> reviewGoldSettlement({
  required DayAnchor day,
  required String reason,
  required String obligationOperationId,
  required int obligationKarat,
  required BigInt remainingMilligrams,
  required List<DeliveryDraft> deliveries,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (!inventoryUuid(obligationOperationId) ||
      deliveries.isEmpty ||
      deliveries.length > 20 ||
      remainingMilligrams <= BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final seen = <String>{};
  final rows = <Map<String, Object?>>[];
  final effects = <InventoryEffect>[];
  var sum = BigInt.zero;
  for (final delivery in deliveries) {
    if (delivery.lot.karat != obligationKarat) {
      return const InventoryRejected(InventoryIssueCode.karatMismatch);
    }
    if (delivery.lot.stockClass != StockClass.ownedAvailable) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (!seen.add(delivery.lot.id)) {
      return const InventoryRejected(InventoryIssueCode.duplicateLine);
    }
    final issue = _take(
      scrap: !delivery.lot.tracksCount,
      remainingMg: delivery.lot.remainingMilligrams,
      remainingCount: delivery.lot.remainingCount,
      milligrams: delivery.milligrams,
      count: delivery.count,
    );
    if (issue != null) return InventoryRejected(issue);
    final next = PostgresInteger.checkedAdd(sum, delivery.milligrams);
    if (next == null) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    sum = next;
    rows.add({
      'lot_id': delivery.lot.id,
      ..._quantityKeys(
        delivery.lot.category,
        delivery.milligrams,
        delivery.count,
      ),
    });
    effects.add(
      _mg(
        'owned_available',
        -delivery.milligrams,
        delivery.lot.category,
        delivery.lot.karat,
      ),
    );
    if (delivery.lot.tracksCount) {
      effects.add(
        _count(
          'owned_available',
          -delivery.count!,
          delivery.lot.category,
          delivery.lot.karat,
        ),
      );
    }
  }
  if (sum > remainingMilligrams) {
    return const InventoryRejected(InventoryIssueCode.exceedsRemaining);
  }
  effects.add(
    InventoryEffect(
      bucket: 'gold_payable',
      unit: EffectUnit.milligrams,
      delta: -sum,
      karat: obligationKarat,
    ),
  );
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'gold_obligation_settlement',
      payload: {
        ..._anchor('gold_obligation_settlement', day),
        'obligation_operation_id': obligationOperationId,
        'deliveries': rows,
        'reason': (why as InventoryAccepted<String>).value,
      },
      effects: effects,
      notes: [
        sum == remainingMilligrams ? 'full_settlement' : 'partial_settlement',
      ],
      partial: sum != remainingMilligrams,
    ),
  );
}

InventoryResult<ReviewedCommand> reviewTraderSave({
  required DayAnchor day,
  required String displayName,
  required String phone,
  required String note,
  required bool active,
}) {
  final name = _label(displayName, max: 200);
  if (name is InventoryRejected<String>) return InventoryRejected(name.code);
  final trimmedPhone = phone.trim();
  final trimmedNote = note.trim();
  if (trimmedPhone.length > 20 ||
      trimmedNote.length > 1000 ||
      (trimmedPhone.isNotEmpty &&
          !RegExp(r'^\+?[0-9]{7,15}$').hasMatch(trimmedPhone))) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'trader',
      payload: {
        ..._anchor('trader', day),
        'display_name': (name as InventoryAccepted<String>).value,
        'phone': trimmedPhone,
        'note': trimmedNote,
        'active': active,
      },
      effects: const [],
      notes: const ['catalog_only'],
    ),
  );
}

/// «إضافة أو تعديل وزنة» → «خصم» (owner feedback of 2026-11-24): takes a weight
/// from an item by its name and karat. The server takes the item's stock
/// first in, first out, and the balance may go below zero (ADR 0051), so
/// nothing is compared with what is in stock. A jewelry, bullion or coin line
/// carries a count, which may be zero; a scrap line carries none.
InventoryResult<ReviewedCommand> reviewItemDeduction({
  required DayAnchor day,
  required String reason,
  required List<AdditionLine> lines,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (lines.isEmpty || lines.length > 50) {
    return const InventoryRejected(InventoryIssueCode.emptyCommand);
  }
  final payloadLines = <Map<String, Object?>>[];
  final effects = <InventoryEffect>[];
  for (final line in lines) {
    final name = _label(line.itemName, max: 120);
    if (name is InventoryRejected<String>) return InventoryRejected(name.code);
    if (!inventoryPairAllowed(line.category, line.karat)) {
      return const InventoryRejected(
        InventoryIssueCode.unsupportedCategoryKarat,
      );
    }
    final count = line.count;
    final scrap = line.category == 'scrap';
    if (line.milligrams <= BigInt.zero ||
        (scrap ? count != null : count == null || count.isNegative)) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (!PostgresInteger.fits(line.milligrams) ||
        (count != null && !PostgresInteger.fits(count))) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    payloadLines.add({
      'item_name': (name as InventoryAccepted<String>).value,
      'category': line.category,
      'karat': line.karat,
      'milligrams': line.milligrams.toString(),
      'count': scrap ? null : count!.toString(),
    });
    effects.add(
      _mg('owned_available', -line.milligrams, line.category, line.karat),
    );
    if (count != null && count > BigInt.zero) {
      effects.add(_count('owned_available', -count, line.category, line.karat));
    }
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'inventory_removal',
      payload: {
        ..._anchor('inventory_removal', day),
        'reason': (why as InventoryAccepted<String>).value,
        'lines': payloadLines,
      },
      effects: effects,
    ),
  );
}

/// «إضافة أو حذف صنف» (owner feedback of 2026-11-24). [itemKind] is `jewelry`
/// for a name such as «أقفال», `bullion` or `coin`. A new bullion or coin item
/// carries its weight (owner answer of 2026-11-25: «لو سبايك أو جنيهات …
/// الوزن بتاعها إجباري»). Nothing here moves cash or gold; the server refuses
/// a delete while the item holds weight or pieces.
InventoryResult<ReviewedCommand> reviewItemChange({
  required DayAnchor day,
  required bool add,
  required String itemKind,
  required String name,
  BigInt? nominalMilligrams,
}) {
  final label = _label(name, max: 120);
  if (label is InventoryRejected<String>) return InventoryRejected(label.code);
  if (itemKind != 'jewelry' && itemKind != 'bullion' && itemKind != 'coin') {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  final weight = add && itemKind != 'jewelry' ? nominalMilligrams : null;
  if (add && itemKind != 'jewelry' && weight == null) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (weight != null &&
      (weight <= BigInt.zero || !PostgresInteger.fits(weight))) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'inventory_item',
      payload: {
        ..._anchor('inventory_item', day),
        'action': add ? 'add' : 'delete',
        'item_kind': itemKind,
        'name': (label as InventoryAccepted<String>).value,
        'nominal_milligrams': weight?.toString(),
      },
      effects: const [],
      notes: const ['catalog_only'],
    ),
  );
}

/// «إضافة أو تعديل نقدية» (owner feedback of 2026-11-24): adds to one payment
/// method or deducts from it. [piastres] is signed; the balance may go below
/// zero (ADR 0051).
InventoryResult<ReviewedCommand> reviewCashAdjustment({
  required DayAnchor day,
  required String reason,
  required String method,
  required BigInt piastres,
}) {
  final why = _reason(reason);
  if (why is InventoryRejected<String>) return InventoryRejected(why.code);
  if (CashMethod.byCode(method) == null) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if (piastres == BigInt.zero) {
    return const InventoryRejected(InventoryIssueCode.emptyCommand);
  }
  if (!PostgresInteger.fits(piastres)) {
    return const InventoryRejected(InventoryIssueCode.overflow);
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'inventory_correction',
      payload: {
        ..._anchor('inventory_correction', day),
        'reason': (why as InventoryAccepted<String>).value,
        'cash_deltas': [
          {'method': method, 'piastres': signedWire(piastres)},
        ],
        'metal_deltas': const <Object?>[],
      },
      effects: [
        InventoryEffect(
          bucket: 'cash',
          unit: EffectUnit.piastres,
          delta: piastres,
          method: method,
        ),
      ],
    ),
  );
}

/// A weight as his cards count it: weight × karat. Two weights of any karats
/// are compared, and paid against each other, in these units; dividing by 21
/// gives the figure «وزنة 21».
BigInt traderWeightUnits(Iterable<({int karat, BigInt milligrams})> weights) {
  var units = BigInt.zero;
  for (final weight in weights) {
    units += weight.milligrams * BigInt.from(weight.karat);
  }
  return units;
}

/// [units] as milligrams of 21, rounded half away from zero, as the cards do.
BigInt traderUnitsAs21(BigInt units) {
  final twentyOne = BigInt.from(21);
  final doubled = units.abs() * BigInt.two + twentyOne;
  final magnitude = doubled ~/ (twentyOne * BigInt.two);
  return units.isNegative ? -magnitude : magnitude;
}

/// One cash method of a trader payment.
typedef TraderTender = ({String method, BigInt piastres});

/// What is left of [owedGold] after [paid], in weight × karat units.
///
/// A weight is typed with two decimals, so a payment in another karat than
/// the weight owed cannot land exactly on it: 116.67 g of 18 is a fraction of
/// a hundredth of a gram above 100.00 g of 21. A payment is above what is
/// owed only when one hundredth of a gram less on some line would still pay
/// everything; inside that bound, one hundredth of a gram in the smallest
/// karat paid, it pays the whole weight owed and leaves nothing. The server
/// applies the same bound.
BigInt traderUnitsLeft(
  Iterable<({int karat, BigInt milligrams})> owedGold,
  Iterable<({int karat, BigInt milligrams})> paid,
) {
  final lines = paid.toList(growable: false);
  final left = traderWeightUnits(owedGold) - traderWeightUnits(lines);
  if (!left.isNegative || lines.isEmpty) return left;
  var smallest = lines.first.karat;
  for (final line in lines) {
    if (line.karat < smallest) smallest = line.karat;
  }
  return -left < BigInt.from(10 * smallest) ? BigInt.zero : left;
}

/// «تسديد» on a trader's account (owner answer of 2026-11-27: «زي إضافة أو
/// تعديل وزنة بس هتكون خصم على طول»: from «الكسر», from his items, and cash).
///
/// [lines] leave the shop's stock by item and karat, and [tenders] leave
/// their cash methods; either may go below zero («يتسلب عادي», ADR 0051), so
/// nothing is compared with what the shop holds. The weight comes off
/// [owedGold], what the shop owes the trader in weight, and the money off
/// [owedPiastres]. A weight in another karat counts as weight × karat ÷ 21 on
/// both sides. More than he is owed, in weight or in money, is refused, as
/// the server refuses it. Weight never pays money and money never pays
/// weight: he gave no price per gram.
InventoryResult<ReviewedCommand> reviewTraderPayment({
  required DayAnchor day,
  required String traderId,
  required List<AdditionLine> lines,
  required List<TraderTender> tenders,
  required List<({int karat, BigInt milligrams})> owedGold,
  required BigInt owedPiastres,
}) {
  if (!inventoryUuid(traderId)) {
    return const InventoryRejected(InventoryIssueCode.invalidInput);
  }
  if ((lines.isEmpty && tenders.isEmpty) || lines.length > 50) {
    return const InventoryRejected(InventoryIssueCode.emptyCommand);
  }
  final payloadLines = <Map<String, Object?>>[];
  final effects = <InventoryEffect>[];
  for (final line in lines) {
    final name = _label(line.itemName, max: 120);
    if (name is InventoryRejected<String>) {
      return const InventoryRejected(InventoryIssueCode.itemRequired);
    }
    if (!inventoryPairAllowed(line.category, line.karat)) {
      return const InventoryRejected(
        InventoryIssueCode.unsupportedCategoryKarat,
      );
    }
    final count = line.count;
    final scrap = line.category == 'scrap';
    if (line.milligrams <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.weightRequired);
    }
    if (scrap ? count != null : count == null || count.isNegative) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (!PostgresInteger.fits(line.milligrams) ||
        (count != null && !PostgresInteger.fits(count))) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    payloadLines.add({
      'item_name': (name as InventoryAccepted<String>).value,
      'category': line.category,
      'karat': line.karat,
      'milligrams': line.milligrams.toString(),
      'count': scrap ? null : count!.toString(),
    });
    effects.add(
      _mg('owned_available', -line.milligrams, line.category, line.karat),
    );
    if (count != null && count > BigInt.zero) {
      effects.add(_count('owned_available', -count, line.category, line.karat));
    }
  }
  final payloadTenders = <Map<String, Object?>>[];
  final seen = <String>{};
  var paid = BigInt.zero;
  for (final tender in tenders) {
    if (CashMethod.byCode(tender.method) == null ||
        tender.piastres <= BigInt.zero) {
      return const InventoryRejected(InventoryIssueCode.invalidInput);
    }
    if (!seen.add(tender.method)) {
      return const InventoryRejected(InventoryIssueCode.duplicateLine);
    }
    if (!PostgresInteger.fits(tender.piastres)) {
      return const InventoryRejected(InventoryIssueCode.overflow);
    }
    paid += tender.piastres;
    payloadTenders.add({
      'method': tender.method,
      'piastres': tender.piastres.toString(),
    });
    effects.add(
      InventoryEffect(
        bucket: 'cash',
        unit: EffectUnit.piastres,
        delta: -tender.piastres,
        method: tender.method,
      ),
    );
  }
  if (!PostgresInteger.fits(paid)) {
    return const InventoryRejected(InventoryIssueCode.overflow);
  }
  final left = traderUnitsLeft(owedGold, [
    for (final line in lines) (karat: line.karat, milligrams: line.milligrams),
  ]);
  if (left.isNegative) {
    return const InventoryRejected(InventoryIssueCode.traderWeightExceeded);
  }
  if (paid > owedPiastres) {
    return const InventoryRejected(InventoryIssueCode.traderMoneyExceeded);
  }
  return InventoryAccepted(
    ReviewedCommand(
      kind: 'trader_payment',
      payload: {
        ..._anchor('trader_payment', day),
        'trader_id': traderId,
        'lines': payloadLines,
        'tenders': payloadTenders,
      },
      effects: effects,
    ),
  );
}
