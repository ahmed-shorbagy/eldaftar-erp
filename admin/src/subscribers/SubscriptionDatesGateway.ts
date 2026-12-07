/**
 * Setting a shop's subscription start and end from the panel (ADR 0060, the
 * owner's note A2.4 supplied on 2026-12-07). The server writes the period,
 * records the old and new dates with the reason, and answers a retry of the
 * same request key with the first change.
 */

export interface SetSubscriptionDatesInput {
  shopId: string
  /** ISO instants. */
  startsAt: string
  expiresAt: string
  reason: string
  requestKey: string
}

export interface SubscriptionDatesResult {
  replayed: boolean
  startsAt: string
  expiresAt: string
  previousStartsAt: string | null
  previousExpiresAt: string | null
}

export type SubscriptionDatesErrorCode =
  | 'unauthorized'
  | 'invalid_dates'
  | 'invalid_reason'
  | 'not_found'
  | 'conflict'
  | 'unavailable'

export class SubscriptionDatesError extends Error {
  readonly code: SubscriptionDatesErrorCode

  constructor(code: SubscriptionDatesErrorCode) {
    super(code)
    this.name = 'SubscriptionDatesError'
    this.code = code
  }
}

export interface SubscriptionDatesGateway {
  setDates(input: SetSubscriptionDatesInput): Promise<SubscriptionDatesResult>
}

function instant(value: unknown): string {
  if (typeof value !== 'string' || Number.isNaN(Date.parse(value))) {
    throw new SubscriptionDatesError('unavailable')
  }
  return value
}

function nullableInstant(value: unknown): string | null {
  return value === null ? null : instant(value)
}

export function parseSubscriptionDatesResult(input: unknown): SubscriptionDatesResult {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) {
    throw new SubscriptionDatesError('unavailable')
  }
  const row = input as Record<string, unknown>
  if (row.ok !== true || typeof row.replayed !== 'boolean') {
    throw new SubscriptionDatesError('unavailable')
  }
  return {
    replayed: row.replayed,
    startsAt: instant(row.starts_at),
    expiresAt: instant(row.expires_at),
    previousStartsAt: nullableInstant(row.previous_starts_at),
    previousExpiresAt: nullableInstant(row.previous_expires_at),
  }
}

function pad(value: number): string {
  return String(value).padStart(2, '0')
}

/** An instant as the value of a `date` field, in the viewer's zone. */
export function toLocalDate(value: string | null): string {
  if (value === null) return ''
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return ''
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

/**
 * The value of a `date` field as an ISO instant, or null. The time of day is
 * kept from [keepTimeOf] (the current start or end), so moving the end by
 * three days is exactly three days; with none it is the start of the day.
 */
export function fromLocalDate(value: string, keepTimeOf: string | null): string | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value)
  if (!match) return null
  const keep = keepTimeOf === null ? null : new Date(keepTimeOf)
  const time = keep !== null && !Number.isNaN(keep.getTime()) ? keep : null
  const date = new Date(
    Number(match[1]), Number(match[2]) - 1, Number(match[3]),
    time?.getHours() ?? 0, time?.getMinutes() ?? 0, time?.getSeconds() ?? 0,
  )
  return Number.isNaN(date.getTime()) ? null : date.toISOString()
}
