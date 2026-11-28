import '../../../theme/amount_format.dart';
import '../../daily_ledger/domain/opening_catalog.dart';
import '../../daily_ledger/domain/opening_issue.dart';
import '../../daily_ledger/domain/quantities.dart';
import '../../daily_ledger/presentation/opening_copy.dart';
import '../domain/inventory_models.dart';

String inventoryCategoryLabel(String category) => switch (category) {
  'worked_jewelry' => 'أصناف',
  'bullion' => 'سبائك',
  'coin' => 'جنيهات',
  'scrap' => 'كسر',
  _ => category,
};

String stockClassLabel(StockClass value) => switch (value) {
  StockClass.ownedAvailable => 'متاح للبيع',
  StockClass.ownedPending => 'مملوك بانتظار الاعتراف',
  StockClass.traderCustody => 'أمانة تاجر',
};

String inventoryIssueCopy(InventoryIssueCode code) => switch (code) {
  InventoryIssueCode.invalidInput => 'البيانات المدخلة غير صالحة.',
  InventoryIssueCode.overflow => 'القيمة تتجاوز حد الأرقام الصحيح.',
  InventoryIssueCode.unsupportedCategoryKarat => 'الفئة أو العيار غير مسموح.',
  InventoryIssueCode.exceedsRemaining => 'الكمية أكبر من المتبقي.',
  InventoryIssueCode.stockPairMismatch =>
    'الوزن والعدد يجب أن ينتهيا معاً أو يبقيا معاً.',
  InventoryIssueCode.mixedObligation =>
    'لا يمكن الجمع بين مستحق نقدي ومستحق بالذهب في السطر نفسه.',
  InventoryIssueCode.karatMismatch =>
    'التزام الذهب يجب أن يكون من عيار القطعة نفسه.',
  InventoryIssueCode.tenderMismatch => 'المدفوع أكبر من السعر المتفق عليه.',
  InventoryIssueCode.emptyCommand => 'حدّد التغيير المطلوب قبل المراجعة.',
  InventoryIssueCode.duplicateLine => 'تكرر السطر أو وسيلة الدفع.',
  InventoryIssueCode.custodyRequiresTransfer =>
    'قطع الأمانة تحتاج إلى نقل الملكية أولًا قبل إضافتها أو ربطها بالمخزون.',
  InventoryIssueCode.itemExists => 'الصنف موجود بالفعل.',
  InventoryIssueCode.itemHasStock =>
    'الصنف فيه وزنة أو عدد. اجعل رصيده صفرًا أولًا ثم احذفه.',
  InventoryIssueCode.itemRequired => 'اختر الصنف قبل المراجعة.',
  InventoryIssueCode.nameRequired => 'اكتب اسم الصنف قبل المراجعة.',
  InventoryIssueCode.weightRequired => 'اكتب الوزن قبل المراجعة.',
  InventoryIssueCode.countRequired => 'اكتب الكمية قبل المراجعة.',
  InventoryIssueCode.traderWeightExceeded =>
    'الوزن المُدخل أكبر من وزنة التاجر المتبقية له.',
  InventoryIssueCode.traderMoneyExceeded =>
    'المبلغ المُدخل أكبر من النقدية المتبقية للتاجر.',
};

String inventoryFailureCopy(String code) {
  if (code == 'stale_day') {
    return 'تغيّر يوم العمل. راجع العملية من جديد قبل التأكيد.';
  }
  if (code == 'shop_not_active') {
    return 'الاشتراك غير نشط. العرض للقراءة فقط ولم تُرسل العملية.';
  }
  if (code == 'not_found') return 'السجل المطلوب غير موجود.';
  if (code == 'already_allocated') return 'هذه الكمية خُصصت من قبل.';
  if (code == 'custody_requires_transfer') {
    return inventoryIssueCopy(InventoryIssueCode.custodyRequiresTransfer);
  }
  if (code == 'insufficient_lot' || code == 'insufficient_stock') {
    return 'الرصيد المؤكد لا يكفي.';
  }
  if (code == 'negative_owned_balance' || code == 'negative_balance') {
    return 'العملية تجعل رصيداً مملوكاً سالباً.';
  }
  if (code == 'item_exists') {
    return inventoryIssueCopy(InventoryIssueCode.itemExists);
  }
  if (code == 'item_has_stock') {
    return inventoryIssueCopy(InventoryIssueCode.itemHasStock);
  }
  if (code == 'trader_weight_exceeded') {
    return inventoryIssueCopy(InventoryIssueCode.traderWeightExceeded);
  }
  if (code == 'trader_money_exceeded') {
    return inventoryIssueCopy(InventoryIssueCode.traderMoneyExceeded);
  }
  if (code == 'other_pending') {
    return 'توجد عملية مالية معلّقة. أكمل التحقق قبل عملية جديدة.';
  }
  if (code == 'storage') {
    return 'تعذر حفظ الطلب على هذا الجهاز. لم يُرسل شيء.';
  }
  if (code == 'discarded') {
    return 'تغيّرت الجلسة أو المتجر. أُهملت القراءة المتأخرة.';
  }
  return openingFailureCopy(code);
}

String inventoryNoteCopy(String note) => switch (note) {
  'nominal_not_stock' =>
    'الوزن الاسمي هوية في الكتالوج فقط. المخزون يُسجل بالوزن الفعلي.',
  'pending_not_saleable' =>
    'الكمية مملوكة وبانتظار الاعتراف، وليست ضمن المتاح للبيع.',
  'custody_not_owned' =>
    'الكمية أمانة لدى المحل. لا تدخل المخزون المملوك ولا تحرك النقد ولا تفتح مستحقاً.',
  'owned_now' => 'تنتقل الملكية الآن إلى المتاح للبيع.',
  'no_second_stock_posting' =>
    'الربط يطابق استلاماً بإضافة مؤكدة ولا يضيف مخزوناً مرة ثانية.',
  'egp_obligation_only' => 'المستحق نقدي فقط، دون مستحق بالذهب للثمن نفسه.',
  'gold_obligation_only' => 'المستحق بذهب من عيار واحد فقط، دون مستحق نقدي.',
  'partial_quantity' => 'حركة جزئية من الكمية المتبقية.',
  'full_quantity' => 'كامل الكمية المتبقية.',
  'partial_settlement' => 'تسوية جزئية للمستحق.',
  'full_settlement' => 'تسوية كاملة للمستحق.',
  'catalog_only' => 'حفظ في الكتالوج بلا أثر على النقد أو الذهب.',
  'explicit_obligation_karat' =>
    'عيار المستحق مكتوب صراحة وليس تحويلاً لوزن القطعة.',
  'linked_trader' => 'المستحق مربوط بتاجر محدد، لا باسم معروض.',
  _ => note,
};

String effectCopy(InventoryEffect effect) {
  final direction = effect.delta.isNegative ? 'ينقص' : 'يزيد';
  final amount = effect.delta.abs();
  final where = _bucketLabel(effect.bucket);
  if (effect.unit == EffectUnit.piastres) {
    final parsed = Piastres.parseWire(amount.toString());
    final pounds = parsed is Accepted<Piastres>
        ? displayPounds(parsed.value.poundsText)
        : amount.toString();
    if (effect.bucket == 'cash') {
      final method = CashMethod.byCode(effect.method ?? '');
      final label = method == null
          ? effect.method ?? ''
          : cashMethodLabel(method);
      return '$direction النقد ($label): $pounds.';
    }
    if (effect.bucket == 'egp_payable') {
      return effect.delta.isNegative
          ? 'ينقص المستحق : $pounds، دون حركة ذهب.'
          : 'يفتح مستحقاً : $pounds، دون مستحق ذهبي.';
    }
  }
  if (effect.unit == EffectUnit.count) {
    final category = inventoryCategoryLabel(effect.category ?? '');
    return '$direction عدد $where (${karatRowLabel(category, effect.category, effect.karat)}): $amount.';
  }
  final grams = gramsOf(amount);
  if (effect.bucket == 'gold_payable') {
    return effect.delta.isNegative
        ? 'ينقص المستحق بالذهب عيار ${effect.karat}: $grams جرام، دون حركة نقد.'
        : 'يفتح مستحقاً بالذهب عيار ${effect.karat}: $grams جرام، دون مستحق .';
  }
  final category = inventoryCategoryLabel(effect.category ?? '');
  return '$direction $where: $grams جرام ${karatRowLabel(category, effect.category, effect.karat)}.';
}

String _bucketLabel(String bucket) => switch (bucket) {
  'owned_available' => 'المتاح للبيع',
  'owned_pending' => 'المملوك بانتظار الاعتراف',
  'trader_custody' => 'أمانة التاجر',
  'cash' => 'النقد',
  'egp_payable' => 'المستحق ',
  'gold_payable' => 'المستحق بالذهب',
  _ => bucket,
};

/// Inventory weights go through the shared two-decimal rule.
String gramsOf(BigInt milligrams) => displayMilligrams(milligrams, minus: '-');

String poundsOf(BigInt piastres) {
  final parsed = Piastres.parseWire(piastres.toString());
  return parsed is Accepted<Piastres>
      ? displayPounds(parsed.value.poundsText)
      : piastres.toString();
}

String receiptOptionLabel(ReceiptSnapshot item) {
  final name = item.productName.isEmpty
      ? item.counterpartyName
      : item.productName;
  final count = item.remainingCount == null
      ? ''
      : ' — ${item.remainingCount} قطعة';
  return '${item.id} — $name — المتبقي ${gramsOf(item.remainingMilligrams)} جرام$count';
}
