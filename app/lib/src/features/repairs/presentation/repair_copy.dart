import '../../daily_ledger/domain/opening_issue.dart';
import '../../daily_ledger/domain/quantities.dart';
import '../../../theme/amount_format.dart';
import '../domain/repair_rules.dart';

const repairStatusLabels = <String, String>{
  'received': 'مستلم',
  'in_progress': 'قيد العمل',
  'ready': 'جاهز للتسليم',
  'delivered': 'تم التسليم',
  'cancelled': 'ملغى',
  'archived': 'مؤرشف',
};

const repairFilterLabels = <String, String>{
  'open': 'المفتوحة',
  'delivered': 'تم التسليم',
  'cancelled': 'الملغاة',
  'archived': 'المؤرشفة',
  'outstanding': 'المتبقي',
};

const repairMethodLabels = <String, String>{
  'cash': 'نقدي',
  'instant_transfer': 'انستا',
  'wallet': 'محفظة',
  'card': 'فيزا',
};

const repairCollectionLabels = <RepairCollectionMode, String>{
  RepairCollectionMode.all: 'تحصيل الكل',
  RepairCollectionMode.part: 'تحصيل جزء',
  RepairCollectionMode.none: 'بدون تحصيل',
};

String repairStatusLabel(String status) =>
    repairStatusLabels[status] ?? 'حالة غير متاحة';

String repairEventLabel(String kind) => switch (kind) {
  'repair_intake' => 'استلام القطعة',
  'repair_status' => 'تحديث الحالة',
  'repair_handover' => 'تسليم القطعة',
  'repair_cancel' => 'إلغاء وإعادة القطعة',
  'repair_archive' => 'أرشفة السجل',
  'repair_collect' => 'تحصيل المتبقي',
  _ => 'تحديث السجل',
};

String repairIssueText(RepairIssue issue) => switch (issue) {
  RepairIssue.invalidInput => 'راجع الحقول المطلوبة.',
  RepairIssue.unsupportedKarat =>
    'العيار يجب أن يكون 14 أو 18 أو 21 أو 22 أو 24.',
  RepairIssue.weightRequired => 'أدخل وزنًا أكبر من صفر.',
  RepairIssue.feeRequired => 'أدخل أجرة التسليم.',
  RepairIssue.collectedExceedsFee => 'المحصّل لا يتجاوز الأجرة النهائية.',
  RepairIssue.exceedsOutstanding => 'المبلغ أكبر من المتبقي.',
  RepairIssue.collectionMismatch => 'طريقة التحصيل لا تطابق المبلغ.',
  RepairIssue.overflow => 'القيمة أكبر من الحد المسموح.',
};

String repairFailureText(String code) => switch (code) {
  'stale_repair' => 'تغيّر السجل. أعد التحميل ثم أعد المحاولة.',
  'repair_not_ready' => 'التسليم متاح فقط من حالة جاهز للتسليم.',
  'repair_not_delivered' => 'التحصيل متاح بعد تسليم القطعة فقط.',
  'repair_not_active' => 'الإلغاء متاح للسجلات النشطة فقط.',
  'repair_not_terminal' => 'الأرشفة للسجلات المسلّمة أو الملغاة فقط.',
  'shop_not_active' => 'الاشتراك منتهٍ. التطبيق للعرض فقط.',
  'rpc_unavailable' => 'المرمات غير متاحة في هذا الاتصال حاليًا.',
  'shop_unavailable' => 'المرمات غير متاحة قبل تفعيل الاشتراك.',
  'day_closed' => 'اليوم مغلق. لا يمكن تحصيل الأجرة.',
  'stale_day' => 'تغيّر اليوم. أعد التحميل ثم أعد المحاولة.',
  'payload_mismatch' => 'البيانات تختلف عن المحاولة المحفوظة.',
  'other_pending' => 'توجد عملية معلقة. أعد المحاولة دون تغيير البيانات.',
  'storage' => 'تعذّر الحفظ على هذا الجهاز. لم يُرسل شيء.',
  'invalid_input' => 'البيانات غير مقبولة.',
  'tender_mismatch' => 'طرق الدفع لا تساوي المبلغ المحصّل.',
  'unauthenticated' ||
  'session_expired' => 'انتهى تسجيل الدخول. سجّل الدخول مجددًا.',
  'forbidden' => 'لا يمكن تنفيذ هذه العملية.',
  'not_found' => 'السجل غير موجود.',
  'negative_owned_balance' => 'رصيد الطريقة لا يكفي.',
  _ => 'تعذّر إكمال العملية. تحقق من الاتصال وأعد المحاولة.',
};

String repairMoney(BigInt? piastres) {
  if (piastres == null) return 'بدون تقدير';
  final parsed = Piastres.parseWire(piastres.toString());
  if (parsed is! Accepted<Piastres>) return piastres.toString();
  return '\u2066${displayPounds(parsed.value.poundsText)}\u2069';
}

/// The repair's weight with its unit.
String repairWeight(BigInt milligrams) => displayGoldEffect(milligrams);
