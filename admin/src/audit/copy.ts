import { browserDisplayTimeZone } from '../subscribers/subscriptionFormat.ts'
import { supportStatusLabel } from '../support/copy.ts'
import type { AuditAction, AuditDetails, AuditFamilyFilter } from './AuditGateway.ts'

/** Arabic copy for the platform-admin action history (ADR 0046). */
export const auditCopy = {
  navLabel: 'سجل الإدارة',
  title: 'سجل الإدارة',
  intro: 'كل ما نفّذه مسؤولو المنصة، الأحدث أولًا: رموز الاشتراك، وتعديل مدة الاشتراك، وعرض بيانات التواصل، والدعم الفني، وتحديث التطبيق، والمساعدة، والإعلان، والرسائل، ومسح الحسابات وتصفيرها. السجل للعرض فقط ولا يمكن تعديله.',
  familyGroup: 'نوع العملية',
  actorLabel: 'المسؤول',
  actorAll: 'كل المسؤولين',
  snapshot: 'البيانات حتى',
  refresh: 'تحديث',
  loading: 'جارٍ تحميل السجل…',
  loadError: 'تعذّر تحميل السجل. حاول مرة أخرى.',
  retry: 'إعادة المحاولة',
  empty: 'لا توجد عمليات مطابقة.',
  loadMore: 'تحميل المزيد',
  loadingMore: 'جارٍ التحميل…',
  pageError: 'تعذّر تحميل الصفحة التالية.',
  staleReset: 'تغيّر السجل أثناء التصفح، فأُعيد تحميله من البداية.',
  unknownActor: 'غير معروف',
  shopLabel: 'المتجر',
  openShop: (name: string) => `فتح اشتراك ${name}`,
  listLabel: 'العمليات',
} as const

export const auditFamilyLabel: Record<AuditFamilyFilter, string> = {
  all: 'الكل',
  codes: 'رموز الاشتراك',
  contact: 'بيانات التواصل',
  support: 'الدعم الفني',
  app_version: 'تحديث التطبيق',
  help: 'المساعدة',
  announcement: 'الإعلان',
  broadcast: 'الرسائل',
  subscription: 'مدة الاشتراك',
  shop_account: 'مسح الحسابات وتصفيرها',
}

export const auditActionLabel: Record<AuditAction, string> = {
  subscription_code_issued: 'إصدار رمز اشتراك',
  subscription_code_revoked: 'إلغاء رمز اشتراك',
  subscriber_contact_revealed: 'عرض بيانات التواصل',
  support_status_changed: 'تغيير حالة استفسار',
  app_version_set: 'ضبط الحد الأدنى للإصدار',
  app_version_cleared: 'إلغاء إلزام التحديث',
  help_topic_created: 'إضافة موضوع مساعدة',
  help_topic_updated: 'تعديل موضوع مساعدة',
  help_topic_deleted: 'حذف موضوع مساعدة',
  help_article_created: 'إضافة مقال مساعدة',
  help_article_updated: 'تعديل مقال مساعدة',
  help_article_deleted: 'حذف مقال مساعدة',
  announcement_published: 'نشر إعلان المنصة',
  announcement_updated: 'تعديل إعلان المنصة',
  announcement_cleared: 'إلغاء إعلان المنصة',
  broadcast_sent: 'إرسال رسالة للمشتركين',
  broadcast_withdrawn: 'سحب رسالة',
  subscription_dates_changed: 'تعديل تاريخي الاشتراك',
  shop_account_request_rejected: 'رفض طلب مسح أو تصفير',
  shop_deleted: 'مسح حساب متجر',
  shop_reset: 'تصفير حساب متجر',
}

const platformLabel: Record<string, string> = {
  android: 'أندرويد',
  ios: 'آيفون',
  windows: 'ويندوز',
}

function statusLabel(status: string | undefined): string {
  return status !== undefined && status in supportStatusLabel
    ? supportStatusLabel[status as keyof typeof supportStatusLabel]
    : '—'
}

/** One Arabic sentence built only from the safe summary fields. */
function day(value: string, timeZone: string): string {
  try {
    return new Intl.DateTimeFormat('ar-EG', {
      year: 'numeric',
      month: 'long',
      day: 'numeric',
      numberingSystem: 'latn',
      timeZone,
    }).format(new Date(value))
  } catch {
    return value
  }
}

export function auditSummary(
  action: AuditAction,
  details: AuditDetails,
  timeZone: string = browserDisplayTimeZone(),
): string | null {
  switch (action) {
    case 'subscription_code_issued':
      return details.durationDays === undefined ? null : `مدة الاشتراك ${details.durationDays} يومًا`
    case 'subscription_code_revoked':
      return details.reason === undefined ? null : `السبب: ${details.reason}`
    case 'subscriber_contact_revealed':
      return null
    case 'support_status_changed':
      return `من «${statusLabel(details.fromStatus)}» إلى «${statusLabel(details.toStatus)}»`
    case 'app_version_set': {
      const platform = platformLabel[details.platform ?? ''] ?? details.platform ?? ''
      const previous = details.previousMinVersion ? ` (كان ${details.previousMinVersion})` : ''
      return `${platform}: الحد الأدنى ${details.minVersion ?? ''}${previous}`
    }
    case 'app_version_cleared': {
      const platform = platformLabel[details.platform ?? ''] ?? details.platform ?? ''
      return details.previousMinVersion ? `${platform} (كان ${details.previousMinVersion})` : platform
    }
    case 'help_topic_created':
    case 'help_topic_updated':
    case 'help_topic_deleted':
    case 'help_article_created':
    case 'help_article_updated':
    case 'help_article_deleted': {
      if (details.titleAr === undefined) return null
      const state = details.published === undefined ? '' : details.published ? ' — منشور' : ' — غير منشور'
      return `«${details.titleAr}»${state}`
    }
    case 'announcement_published':
    case 'announcement_updated':
      return details.titleAr ? `«${details.titleAr}»` : null
    case 'announcement_cleared':
      return null
    case 'broadcast_sent': {
      if (details.titleAr === undefined) return null
      const count = details.recipientCount === undefined ? '' : ` — إلى ${details.recipientCount} من المتاجر`
      return `«${details.titleAr}»${count}`
    }
    case 'broadcast_withdrawn': {
      if (details.titleAr === undefined) return null
      return details.reason === undefined ? `«${details.titleAr}»` : `«${details.titleAr}» — السبب: ${details.reason}`
    }
    case 'subscription_dates_changed': {
      if (details.startsAt === undefined || details.expiresAt === undefined) return null
      const next = `${day(details.startsAt, timeZone)} – ${day(details.expiresAt, timeZone)}`
      const before = details.previousStartsAt && details.previousExpiresAt
        ? `من ${day(details.previousStartsAt, timeZone)} – ${day(details.previousExpiresAt, timeZone)} إلى ${next}`
        : `لم تكن له مدة؛ صارت ${next}`
      return details.reason === undefined ? before : `${before} — السبب: ${details.reason}`
    }
    case 'shop_account_request_rejected': {
      const kind = details.kind === 'reset' ? 'طلب تصفير الحساب' : 'طلب مسح الحساب'
      return details.reason === undefined ? kind : `${kind} — السبب: ${details.reason}`
    }
    case 'shop_deleted':
    case 'shop_reset': {
      const parts: string[] = []
      if (action === 'shop_deleted' && details.removedShopName !== undefined) {
        parts.push(`«${details.removedShopName}»`)
      }
      if (details.origin !== undefined) {
        parts.push(details.origin === 'owner' ? 'بطلب صاحب المحل' : 'من لوحة الإدارة')
      }
      if (details.rowsRemoved !== undefined) parts.push(`${details.rowsRemoved} سجلًا`)
      if (details.signInsRemoved !== undefined && action === 'shop_deleted') {
        parts.push(`${details.signInsRemoved} حساب دخول`)
      }
      if (details.mediaObjects !== undefined) parts.push(`${details.mediaObjects} من الصور والملفات`)
      return parts.length === 0 ? null : parts.join(' — ')
    }
  }
}
