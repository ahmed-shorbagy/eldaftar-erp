import type { SupabaseClient } from '@supabase/supabase-js'
import { expect, test, vi } from 'vitest'
import { SubscriberContactError } from './SubscriberContactGateway.ts'
import { SupabaseSubscriberContactGateway } from './SupabaseSubscriberContactGateway.ts'

function session(userId: string) {
  return {
    access_token: 'token',
    user: { id: userId },
    expires_at: Math.floor(Date.now() / 1000) + 3600,
  }
}

// Owner note A2.5 supplied on 2026-12-07 (ADR 0060): the email is shown with
// the phone, through v2.
test('reveal calls admin_get_subscriber_contact_v2 and parses row', async () => {
  const rpc = vi.fn().mockResolvedValue({
    data: {
      shop_id: 'c3100000-0000-4000-8000-000000000001',
      phone: '+201099988877',
      country_code: 'EG',
      location_display_ar: 'الجيزة',
      email: 'shop-owner@example.test',
    },
    error: null,
  })
  const client = {
    auth: {
      getSession: vi.fn().mockResolvedValue({ data: { session: session('admin-a') }, error: null }),
    },
    rpc,
  } as unknown as SupabaseClient
  const row = await new SupabaseSubscriberContactGateway(client).reveal(
    'c3100000-0000-4000-8000-000000000001',
  )
  expect(rpc).toHaveBeenCalledWith('admin_get_subscriber_contact_v2', {
    p_shop_id: 'c3100000-0000-4000-8000-000000000001',
  })
  expect(row).toEqual({
    shopId: 'c3100000-0000-4000-8000-000000000001',
    phone: '+201099988877',
    countryCode: 'EG',
    locationDisplayAr: 'الجيزة',
    email: 'shop-owner@example.test',
  })
})

test('a reply without the email key is refused; a null email is kept', async () => {
  const { parseSubscriberContact } = await import('./SubscriberContactGateway.ts')
  const base = { shop_id: 's', phone: 'p', country_code: 'EG', location_display_ar: null }
  expect(() => parseSubscriberContact(base)).toThrow(SubscriberContactError)
  expect(parseSubscriberContact({ ...base, email: null }).email).toBeNull()
  expect(() => parseSubscriberContact({ ...base, email: 7 })).toThrow(SubscriberContactError)
})

test('forbidden rpc maps to forbidden', async () => {
  const client = {
    auth: {
      getSession: vi.fn().mockResolvedValue({ data: { session: session('admin-a') }, error: null }),
    },
    rpc: vi.fn().mockResolvedValue({ data: null, error: { message: 'forbidden' } }),
  } as unknown as SupabaseClient
  await expect(
    new SupabaseSubscriberContactGateway(client).reveal('c3100000-0000-4000-8000-000000000001'),
  ).rejects.toMatchObject({ code: 'forbidden' })
})

test('missing session is unauthorized', async () => {
  const client = {
    auth: {
      getSession: vi.fn().mockResolvedValue({ data: { session: null }, error: null }),
    },
    rpc: vi.fn(),
  } as unknown as SupabaseClient
  await expect(
    new SupabaseSubscriberContactGateway(client).reveal('c3100000-0000-4000-8000-000000000001'),
  ).rejects.toBeInstanceOf(SubscriberContactError)
  expect(client.rpc).not.toHaveBeenCalled()
})
