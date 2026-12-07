// Visual-review harness for ADR 0060 (owner note A2, pieces 4 to 6): the
// subscription dates, the email with the phone, and the place figures; and
// ADR 0059 (M8): account deletion and reset in the panel. Made-up
// data only; nothing here talks to a server.
import { createRoot } from 'react-dom/client'
import '../../src/theme/fonts.css'
import { App } from '../../src/App.tsx'
import type { AdminAccess, AdminAuthGateway } from '../../src/auth/AdminAuthGateway.ts'
import type { OverviewGateway } from '../../src/overview/OverviewGateway.ts'
import { parsePlaceFigures, type PlaceFiguresGateway } from '../../src/overview/PlaceFiguresGateway.ts'
import type { SubscriberContactGateway } from '../../src/subscribers/SubscriberContactGateway.ts'
import { SubscriberDirectoryError, type SubscriberDirectoryGateway } from '../../src/subscribers/SubscriberDirectoryGateway.ts'
import type { SubscriptionDatesGateway } from '../../src/subscribers/SubscriptionDatesGateway.ts'
import { ShopAccountError, type ShopAccountGateway } from '../../src/shopAccounts/ShopAccountGateway.ts'
import type { SubscriberRow } from '../../src/subscribers/subscriptionFormat.ts'
import { ThemeController } from '../../src/theme/themeController.ts'
import { tokens } from '../../src/theme/tokens.ts'

const params = new URLSearchParams(location.search)
const scale = params.get('scale') === '1.3' ? 1.3 : 1
for (const key of ['bodySize', 'detailSize', 'labelSize', 'titleSize', 'figureSize'] as const) {
  Object.assign(tokens, { [key]: tokens[key] * scale })
}
document.documentElement.style.fontSize = String(16 * scale) + 'px'

class SyntheticAuth implements AdminAuthGateway {
  status: AdminAccess = 'admin'
  listeners = new Set<(s: AdminAccess) => void>()
  subscribe(fn: (s: AdminAccess) => void) {
    this.listeners.add(fn)
    return () => { this.listeners.delete(fn) }
  }
  async refresh() {}
  async signIn() {}
  async signOut() {}
}

const snapshotAt = '2026-12-07T08:30:00.000Z'
let shop: SubscriberRow = {
  shopId: 'e7000000-0000-4000-8000-000000000001',
  shopName: 'محل تجريبي للمراجعة',
  registeredAt: '2026-11-01T09:00:00.000Z',
  entitlementStartsAt: '2026-11-01T09:00:00.000Z',
  entitlementExpiresAt: '2026-12-01T09:00:00.000Z',
  subscriptionStatus: 'expired',
}

const directory: SubscriberDirectoryGateway = {
  async list() {
    return {
      snapshotAt,
      counts: { all: '1', active: shop.subscriptionStatus === 'active' ? '1' : '0', pending: '0', expired: shop.subscriptionStatus === 'expired' ? '1' : '0' },
      filteredCount: '1',
      pageSize: 20,
      rows: [shop],
      nextCursor: null,
    }
  },
  async get(id) {
    if (id !== shop.shopId) throw new SubscriberDirectoryError('not_found')
    return { snapshotAt, ...shop }
  },
  async listSubscriptionCodes() {
    return { snapshotAt, shopId: shop.shopId, shopName: shop.shopName, rowCount: '0', pageSize: 20, rows: [], nextCursor: null }
  },
  async issueSubscriptionCode() { throw new Error('not in this review') },
  async revokeSubscriptionCode() { throw new Error('not in this review') },
  async bindSelectedShopSession() { return { id: 'synthetic-lease' } },
  async assertBoundSession() {},
  async authorizeCopy() {},
  watchBoundSession() { return () => {} },
  releaseBoundSession() {},
} as unknown as SubscriberDirectoryGateway

const contact: SubscriberContactGateway = {
  async reveal(shopId) {
    return { shopId, phone: '+201000000000', countryCode: 'EG', locationDisplayAr: 'البحيرة', email: 'shop-owner@example.test' }
  },
}

const dates: SubscriptionDatesGateway = {
  async setDates(input) {
    await new Promise((resolve) => setTimeout(resolve, 600))
    if (params.get('dates') === 'fail') throw new (await import('../../src/subscribers/SubscriptionDatesGateway.ts')).SubscriptionDatesError('unavailable')
    const previous = shop
    shop = { ...shop, entitlementStartsAt: input.startsAt, entitlementExpiresAt: input.expiresAt, subscriptionStatus: Date.parse(input.expiresAt) > Date.now() ? 'active' : 'expired' }
    return { replayed: false, startsAt: input.startsAt, expiresAt: input.expiresAt, previousStartsAt: previous.entitlementStartsAt, previousExpiresAt: previous.entitlementExpiresAt }
  },
}

let accountRows = [
  { id: 'e8000000-0000-4000-8000-000000000001', shopId: 'e7000000-0000-4000-8000-000000000002', shopName: 'محل تجريبي باسم طويل للمراجعة على الشاشة الضيقة', kind: 'delete' as const, origin: 'owner' as const, status: 'pending' as const, requestedAt: '2026-12-07T07:10:00.000Z' },
  { id: 'e8000000-0000-4000-8000-000000000002', shopId: 'e7000000-0000-4000-8000-000000000003', shopName: 'محل تجريبي ثانٍ', kind: 'reset' as const, origin: 'owner' as const, status: 'pending' as const, requestedAt: '2026-12-07T08:05:00.000Z' },
]
const accounts: ShopAccountGateway = {
  async listOpen() {
    return { snapshotAt, rows: params.get('requests') === 'none' ? [] : accountRows }
  },
  async reject(requestId) {
    accountRows = accountRows.filter((row) => row.id !== requestId)
  },
  async approve(requestId, password) {
    await new Promise((resolve) => setTimeout(resolve, 600))
    if (password !== 'review') throw new ShopAccountError('wrong_password')
    const row = accountRows.find((item) => item.id === requestId)
    if (!row) throw new ShopAccountError('not_found')
    if (params.get('media') === 'left') return { status: 'media_pending', requestId, kind: row.kind, mediaLeft: 2 }
    accountRows = accountRows.filter((item) => item.id !== requestId)
    return { status: 'done', requestId, kind: row.kind, mediaLeft: 0 }
  },
  async start(input) {
    await new Promise((resolve) => setTimeout(resolve, 600))
    if (input.password !== 'review') throw new ShopAccountError('wrong_password')
    return { status: 'done', requestId: input.requestKey, kind: input.kind, mediaLeft: 0 }
  },
}

const overview: OverviewGateway = {
  async get() {
    return {
      snapshotAt,
      subscriptions: { all: '18', active: '12', pending: '4', expired: '2' },
      expiring: { within3Days: '1', within7Days: '2', within30Days: '5' },
      registrations: { last7Days: '3', last30Days: '9' },
      support: { new: '1', inProgress: '0', answered: '4' },
      appVersions: [
        { platform: 'android', minVersion: null },
        { platform: 'ios', minVersion: null },
        { platform: 'windows', minVersion: null },
      ],
      announcementPublished: false,
    }
  },
}

const places: PlaceFiguresGateway = {
  async get() {
    if (params.get('places') === 'fail') throw new Error('synthetic')
    return parsePlaceFigures({
      snapshot_at: snapshotAt,
      total: '18',
      egypt_total: '16',
      egypt: [
        { code: 'EG-BH', name_ar: 'البحيرة', shops: '7' },
        { code: 'EG-GZ', name_ar: 'الجيزة', shops: '4' },
        { code: 'EG-C', name_ar: 'القاهرة', shops: '2' },
        { code: 'EG-KFS', name_ar: 'كفر الشيخ', shops: '1' },
        { code: 'EG-WAD', name_ar: 'الوادي الجديد', shops: '1' },
      ],
      egypt_unmatched: '1',
      countries: [
        { country_code: 'LY', shops: '1' },
        { country_code: 'SA', shops: '1' },
      ],
      country_unknown: '0',
    })
  },
}

const store = {
  value: params.get('theme') === 'light' ? 'light' : 'dark',
  read() { return this.value },
  write(value: string) { this.value = value },
}

if (params.get('page') === 'shop') {
  history.replaceState(null, '', `/subscribers/${shop.shopId}${location.search}`)
} else {
  history.replaceState(null, '', `/${location.search}`)
}

createRoot(document.getElementById('root')!).render(
  <>
    <p style={{ margin: 0, padding: '8px', fontFamily: 'Cairo', textAlign: 'center' }}>
      بيانات تجريبية للتحقق البصري — لا تتصل بالخادم
    </p>
    <App
      supabaseStatus="ready"
      authGateway={new SyntheticAuth()}
      subscriberGateway={directory}
      contactGateway={contact}
      datesGateway={dates}
      accountGateway={accounts}
      overviewGateway={overview}
      placesGateway={places}
      themeController={new ThemeController(store)}
    />
  </>,
)
