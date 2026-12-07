import { parseExactCount } from '../subscribers/subscriptionFormat.ts'

/**
 * Shops by place (ADR 0060, the owner's note A2.6 supplied on 2026-12-07).
 * Every count is an exact decimal string from the server. The server reads
 * every stored form of a governorate as the one list; a shop it cannot match
 * is counted in `egyptUnmatched` or `countryUnknown`, never dropped.
 */
export interface PlaceFigures {
  snapshotAt: string
  total: string
  egyptTotal: string
  egypt: Array<{ code: string; nameAr: string; shops: string }>
  egyptUnmatched: string
  countries: Array<{ countryCode: string; shops: string }>
  countryUnknown: string
}

export interface PlaceFiguresGateway {
  get(): Promise<PlaceFigures>
}

export type PlaceFiguresErrorCode = 'unauthorized' | 'invalid' | 'unavailable'

export class PlaceFiguresError extends Error {
  readonly code: PlaceFiguresErrorCode

  constructor(code: PlaceFiguresErrorCode) {
    super(code)
    this.name = 'PlaceFiguresError'
    this.code = code
  }
}

function record(value: unknown, keys: readonly string[]): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new PlaceFiguresError('invalid')
  }
  const actual = Object.keys(value).sort()
  const expected = [...keys].sort()
  if (actual.length !== expected.length || actual.some((key, index) => key !== expected[index])) {
    throw new PlaceFiguresError('invalid')
  }
  return value as Record<string, unknown>
}

function count(value: unknown): string {
  if (typeof value !== 'string') throw new PlaceFiguresError('invalid')
  try {
    parseExactCount(value)
  } catch {
    throw new PlaceFiguresError('invalid')
  }
  return value
}

function text(value: unknown, pattern?: RegExp): string {
  if (typeof value !== 'string' || value.length === 0 || (pattern && !pattern.test(value))) {
    throw new PlaceFiguresError('invalid')
  }
  return value
}

/** Strict parser: unknown keys, missing keys or malformed values are rejected. */
export function parsePlaceFigures(input: unknown): PlaceFigures {
  const top = record(input, [
    'snapshot_at', 'total', 'egypt_total', 'egypt', 'egypt_unmatched', 'countries', 'country_unknown',
  ])
  if (typeof top.snapshot_at !== 'string' || Number.isNaN(Date.parse(top.snapshot_at))) {
    throw new PlaceFiguresError('invalid')
  }
  if (!Array.isArray(top.egypt) || !Array.isArray(top.countries)) throw new PlaceFiguresError('invalid')
  return {
    snapshotAt: top.snapshot_at,
    total: count(top.total),
    egyptTotal: count(top.egypt_total),
    egypt: top.egypt.map((entry) => {
      const row = record(entry, ['code', 'name_ar', 'shops'])
      return { code: text(row.code, /^EG-[A-Z]+$/), nameAr: text(row.name_ar), shops: count(row.shops) }
    }),
    egyptUnmatched: count(top.egypt_unmatched),
    countries: top.countries.map((entry) => {
      const row = record(entry, ['country_code', 'shops'])
      return { countryCode: text(row.country_code, /^[A-Z]{2}$/), shops: count(row.shops) }
    }),
    countryUnknown: count(top.country_unknown),
  }
}

/** A country's Arabic name, or its code when the browser has none. */
export function countryNameAr(code: string): string {
  try {
    return new Intl.DisplayNames(['ar'], { type: 'region' }).of(code) ?? code
  } catch {
    return code
  }
}
