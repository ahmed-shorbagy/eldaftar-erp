import type { ShopAccountErrorCode, ShopAccountKind } from './ShopAccountGateway.ts'

/** Arabic copy of account deletion and reset in the panel (ADR 0059). */
export const shopAccountCopy = {
  requestsTitle: 'طلبات مسح الحسابات وتصفيرها',
  requestsIntro: 'طلبات أصحاب المحلات بانتظار موافقتك. لا يُمسح شيء قبل الموافقة بكلمة مرورك.',
  requestsEmpty: 'لا توجد طلبات بانتظار الموافقة.',
  requestsLoading: 'جارٍ تحميل الطلبات',
  requestsError: 'تعذّر تحميل الطلبات.',
  retry: 'إعادة المحاولة',
  columnShop: 'المتجر',
  columnKind: 'الطلب',
  columnRequestedAt: 'وقت الطلب',
  columnStatus: 'الحالة',
  columnActions: 'الإجراء',
  statusPending: 'بانتظار الموافقة',
  statusExecuting: 'نُفذ، والملفات لم تُحذف كلها',
  originAdmin: 'من لوحة الإدارة',
  approve: 'موافقة',
  finish: 'إكمال التنفيذ',
  reject: 'رفض',
  rejectTitle: 'رفض الطلب',
  rejectIntro: 'يظهر السبب لصاحب المحل في صفحة الطلب.',
  rejectReason: 'سبب الرفض',
  rejectReasonHelp: 'من 3 إلى 300 حرف.',
  rejectSend: 'إرسال الرفض',
  rejecting: 'جارٍ الإرسال…',
  rejected: 'تم رفض الطلب، ويرى صاحب المحل السبب.',
  cancel: 'إلغاء',
  actionsTitle: 'مسح الحساب وتصفيره',
  actionsIntro: 'إجراءان لا رجعة فيهما، ويُطلب لكل منهما كلمة مرورك.',
  passwordLabel: 'كلمة مرور حسابك في لوحة الإدارة',
  passwordHelp: 'نتحقق من كلمة المرور لحظة التنفيذ.',
  running: 'جارٍ التنفيذ…',
  deleteGoes:
    'يُمسح المحل وكل بياناته نهائياً: الدفتر والعمليات والمخزون والكسر والنقدية والعملاء '
    + 'والنوتة والمرمات والملاحظات والتقارير، وحسابات صاحب المحل والشركاء والموظفين '
    + 'وفريق عد التقفيل، وصورة المحل واللوجو. يبقى في سجل الإدارة اسم المحل وما مُسح.',
  resetGoes:
    'تُمسح كل العمليات والأرصدة والمخزون والكسر والنقدية والعملاء والنوتة والمرمات '
    + 'والملاحظات والتقارير وحسابات التجار. يبقى المحل وبياناته والحسابات والاشتراك '
    + 'وصورة المحل واللوجو ووسائل الدفع ومظهر الفاتورة ورسالتها وأسماء الأصناف.',
  mediaPending: (left: number) =>
    `نُفذ الإجراء، وبقي ${left} من الصور والملفات لم يُحذف. أعد المحاولة لإكمال حذفها.`,
  retryMedia: 'إكمال حذف الملفات',
  deletedMediaLeft: (shop: string) =>
    `تم مسح حساب «${shop}»، وبقيت ملفات لم تُحذف. أكمل حذفها من طلبات مسح الحسابات وتصفيرها.`,
  kindName: (kind: ShopAccountKind) => (kind === 'delete' ? 'مسح الحساب' : 'تصفير الحساب'),
  confirmTitle: (kind: ShopAccountKind, shop: string) =>
    `${kind === 'delete' ? 'مسح حساب' : 'تصفير حساب'} «${shop}»`,
  confirmButton: (kind: ShopAccountKind) =>
    (kind === 'delete' ? 'مسح الحساب نهائياً' : 'تصفير الحساب'),
  done: (kind: ShopAccountKind, shop: string) =>
    `${kind === 'delete' ? 'تم مسح حساب' : 'تم تصفير حساب'} «${shop}».`,
  errors: {
    unauthorized: 'انتهى تسجيل الدخول. سجّل الدخول من جديد.',
    forbidden: 'ليست لديك صلاحية لهذا الإجراء.',
    wrong_password: 'كلمة المرور غير صحيحة. لم يُنفذ شيء.',
    throttled: 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.',
    invalid_reason: 'اكتب سبباً من 3 إلى 300 حرف.',
    not_found: 'لم يعد هذا الطلب أو المتجر موجوداً.',
    request_open: 'يوجد طلب آخر مفتوح لهذا المتجر. راجعه في طلبات مسح الحسابات وتصفيرها.',
    decided: 'تم الرد على هذا الطلب من قبل.',
    conflict: 'هذه المحاولة تختلف عن محاولة سابقة. أغلق النافذة وابدأ من جديد.',
    unavailable: 'تعذّر التأكد من التنفيذ. أعد المحاولة؛ لن يتكرر الإجراء.',
  } satisfies Record<ShopAccountErrorCode, string>,
} as const
