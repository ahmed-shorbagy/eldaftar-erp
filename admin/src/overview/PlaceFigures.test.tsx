// Owner note A2.6 supplied on 2026-12-07 (ADR 0060): «كام واحد في كل محافظة
// … ولو بره مصر يظهرلي الدول». Egypt by governorate, then the other
// countries, each with its number of shops; a shop whose place is not known is
// counted under «غير محدد».
import type { SupabaseClient } from '@supabase/supabase-js'
import { render, screen, within } from '@testing-library/react'
import { expect, test, vi } from 'vitest'
import { PlaceFiguresError, parsePlaceFigures, type PlaceFiguresGateway } from './PlaceFiguresGateway.ts'
import { PlaceFiguresSection } from './PlaceFiguresSection.tsx'
import { SupabasePlaceFiguresGateway } from './SupabasePlaceFiguresGateway.ts'
import { overviewCopy } from './copy.ts'

const raw = {
  snapshot_at: '2026-12-07T09:00:00+00:00',
  total: '18',
  egypt_total: '16',
  egypt: [
    { code: 'EG-BH', name_ar: 'البحيرة', shops: '9' },
    { code: 'EG-GZ', name_ar: 'الجيزة', shops: '6' },
  ],
  egypt_unmatched: '1',
  countries: [
    { country_code: 'LY', shops: '1' },
    { country_code: 'SA', shops: '1' },
  ],
  country_unknown: '0',
}

function session(userId: string) {
  return { access_token: 'token', user: { id: userId }, expires_at: Math.floor(Date.now() / 1000) + 3600 }
}

test('the figures are read strictly', () => {
  const figures = parsePlaceFigures(raw)
  expect(figures.total).toBe('18')
  expect(figures.egypt.map((row) => row.nameAr)).toEqual(['البحيرة', 'الجيزة'])
  expect(figures.countries.map((row) => row.countryCode)).toEqual(['LY', 'SA'])
  expect(() => parsePlaceFigures({ ...raw, extra: 1 })).toThrow(PlaceFiguresError)
  expect(() => parsePlaceFigures({ ...raw, total: 18 })).toThrow(PlaceFiguresError)
  expect(() => parsePlaceFigures({ ...raw, countries: [{ country_code: 'Libya', shops: '1' }] }))
    .toThrow(PlaceFiguresError)
})

test('the read goes to admin_get_place_figures_v1', async () => {
  const rpc = vi.fn().mockResolvedValue({ data: raw, error: null })
  const client = {
    auth: { getSession: vi.fn().mockResolvedValue({ data: { session: session('admin-a') }, error: null }) },
    rpc,
  } as unknown as SupabaseClient
  const figures = await new SupabasePlaceFiguresGateway(client).get()
  expect(rpc).toHaveBeenCalledWith('admin_get_place_figures_v1')
  expect(figures.egyptTotal).toBe('16')
})

test('Egypt by governorate, then the other countries, then «غير محدد»', async () => {
  const gateway: PlaceFiguresGateway = { get: async () => parsePlaceFigures(raw) }
  render(<PlaceFiguresSection gateway={gateway} onAccessLost={vi.fn()} />)
  const egypt = await screen.findByRole('list', { name: overviewCopy.placesEgypt })
  const rows = within(egypt).getAllByRole('listitem')
  expect(rows[0]).toHaveTextContent('البحيرة')
  expect(rows[0]).toHaveTextContent('9')
  expect(rows[1]).toHaveTextContent('الجيزة')
  expect(rows[2]).toHaveTextContent(overviewCopy.placesUnknown)
  expect(rows[2]).toHaveTextContent('1')
  const others = screen.getByRole('list', { name: overviewCopy.placesOtherCountries })
  // Countries by their Arabic name.
  expect(within(others).getByText('ليبيا')).toBeInTheDocument()
  expect(within(others).getByText('المملكة العربية السعودية')).toBeInTheDocument()
  expect(screen.getByText(overviewCopy.placesTotal('18'))).toBeInTheDocument()
})

test('a failed read says so and the access loss is reported', async () => {
  const onAccessLost = vi.fn()
  render(<PlaceFiguresSection
    gateway={{ get: () => Promise.reject(new PlaceFiguresError('unavailable')) }}
    onAccessLost={onAccessLost}
  />)
  expect(await screen.findByText(overviewCopy.placesError)).toBeInTheDocument()
  render(<PlaceFiguresSection
    gateway={{ get: () => Promise.reject(new PlaceFiguresError('unauthorized')) }}
    onAccessLost={onAccessLost}
  />)
  await vi.waitFor(() => expect(onAccessLost).toHaveBeenCalled())
})
