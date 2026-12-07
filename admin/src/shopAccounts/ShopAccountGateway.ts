/**
 * Deleting and resetting a shop's account from the panel (ADR 0059; owner
 * notes A2.2, A2.3 and B5 supplied on 2026-12-07). The owner asks from the
 * app; the panel lists the open requests, approves one with the admin's own
 * password, rejects one with a reason the owner sees, or starts either action
 * on a shop's page with the same password step. The password is checked by
 * the `shop-account-action` Edge Function at the moment of the action.
 */

export type ShopAccountKind = 'delete' | 'reset'

export interface OpenShopAccountRequest {
  id: string
  shopId: string
  shopName: string
  kind: ShopAccountKind
  origin: 'owner' | 'admin'
  /** `executing`: the rows are gone and the media are still being removed. */
  status: 'pending' | 'executing'
  requestedAt: string
}

export interface OpenShopAccountRequests {
  snapshotAt: string
  rows: OpenShopAccountRequest[]
}

export interface ShopAccountActionResult {
  /** `media_pending`: the rows are gone; sending the same request again removes the rest. */
  status: 'done' | 'media_pending'
  requestId: string
  kind: ShopAccountKind
  mediaLeft: number
}

export type ShopAccountErrorCode =
  | 'unauthorized'
  | 'forbidden'
  | 'wrong_password'
  | 'throttled'
  | 'invalid_reason'
  | 'not_found'
  | 'request_open'
  | 'decided'
  | 'conflict'
  | 'unavailable'

export class ShopAccountError extends Error {
  readonly code: ShopAccountErrorCode

  constructor(code: ShopAccountErrorCode) {
    super(code)
    this.name = 'ShopAccountError'
    this.code = code
  }
}

export interface ShopAccountGateway {
  listOpen(): Promise<OpenShopAccountRequests>
  reject(requestId: string, reason: string): Promise<void>
  approve(requestId: string, password: string): Promise<ShopAccountActionResult>
  start(input: {
    shopId: string
    kind: ShopAccountKind
    requestKey: string
    password: string
  }): Promise<ShopAccountActionResult>
}

function text(value: unknown): string {
  if (typeof value !== 'string' || value.length === 0) throw new ShopAccountError('unavailable')
  return value
}

function instant(value: unknown): string {
  const raw = text(value)
  if (Number.isNaN(Date.parse(raw))) throw new ShopAccountError('unavailable')
  return raw
}

function kind(value: unknown): ShopAccountKind {
  if (value === 'delete' || value === 'reset') return value
  throw new ShopAccountError('unavailable')
}

/** The answer of `admin_list_shop_account_requests_v1`, read strictly. */
export function parseOpenRequests(input: unknown): OpenShopAccountRequests {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) {
    throw new ShopAccountError('unavailable')
  }
  const body = input as Record<string, unknown>
  if (!Array.isArray(body.rows)) throw new ShopAccountError('unavailable')
  return {
    snapshotAt: instant(body.snapshot_at),
    rows: body.rows.map((item): OpenShopAccountRequest => {
      if (typeof item !== 'object' || item === null || Array.isArray(item)) {
        throw new ShopAccountError('unavailable')
      }
      const row = item as Record<string, unknown>
      if (row.origin !== 'owner' && row.origin !== 'admin') throw new ShopAccountError('unavailable')
      if (row.status !== 'pending' && row.status !== 'executing') throw new ShopAccountError('unavailable')
      return {
        id: text(row.id),
        shopId: text(row.shop_id),
        shopName: typeof row.shop_name === 'string' ? row.shop_name : '',
        kind: kind(row.kind),
        origin: row.origin,
        status: row.status,
        requestedAt: instant(row.requested_at),
      }
    }),
  }
}

/** The 200 or 202 answer of `shop-account-action`, read strictly. */
export function parseActionResult(input: unknown): ShopAccountActionResult {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) {
    throw new ShopAccountError('unavailable')
  }
  const body = input as Record<string, unknown>
  if (body.status === 'done') {
    return { status: 'done', requestId: text(body.request_id), kind: kind(body.kind), mediaLeft: 0 }
  }
  if (
    body.status === 'media_pending'
    && typeof body.media_left === 'number'
    && Number.isInteger(body.media_left)
    && body.media_left > 0
  ) {
    return {
      status: 'media_pending',
      requestId: text(body.request_id),
      kind: kind(body.kind),
      mediaLeft: body.media_left,
    }
  }
  throw new ShopAccountError('unavailable')
}

/** A refusal by its code, from the function's body or a database message. */
export function mapShopAccountCode(code: string | undefined): ShopAccountErrorCode {
  const value = (code ?? '').toLowerCase()
  if (value.includes('wrong_password')) return 'wrong_password'
  if (value.includes('throttled')) return 'throttled'
  if (value.includes('invalid_reason')) return 'invalid_reason'
  if (value.includes('not_found')) return 'not_found'
  if (value.includes('request_open')) return 'request_open'
  if (value.includes('request_decided')) return 'decided'
  if (value.includes('request_key_reused')) return 'conflict'
  if (value.includes('forbidden')) return 'forbidden'
  if (
    value.includes('unauthorized')
    || value.includes('unauthenticated')
    || value.includes('session_expired')
    || value.includes('42501')
  ) {
    return 'unauthorized'
  }
  return 'unavailable'
}
