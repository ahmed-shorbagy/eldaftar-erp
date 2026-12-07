// Owner note A2.4 supplied on 2026-12-07 (ADR 0060): «أعمل تعديل لتاريخ
// البدء وتاريخ الانتهاء». A platform admin sets a shop's subscription start
// and end with a reason; one request per change, retried with the same key.
import type { SupabaseClient } from '@supabase/supabase-js'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import {
  SubscriptionDatesError,
  parseSubscriptionDatesResult,
  toLocalDate,
  fromLocalDate,
  type SetSubscriptionDatesInput,
  type SubscriptionDatesGateway,
} from './SubscriptionDatesGateway.ts'
import { SubscriptionDatesEditor } from './SubscriptionDatesEditor.tsx'
import { SupabaseSubscriptionDatesGateway } from './SupabaseSubscriptionDatesGateway.ts'
import { subscriberCopy } from './copy.ts'

const shopId = 'c3100000-0000-4000-8000-000000000001'
const serverResult = {
  ok: true,
  replayed: false,
  shop_id: shopId,
  starts_at: '2026-12-01T08:00:00+00:00',
  expires_at: '2027-01-03T08:00:00+00:00',
  previous_starts_at: '2026-12-01T08:00:00+00:00',
  previous_expires_at: '2026-12-31T08:00:00+00:00',
  changed_at: '2026-12-07T09:00:00+00:00',
}

function session(userId: string) {
  return { access_token: 'token', user: { id: userId }, expires_at: Math.floor(Date.now() / 1000) + 3600 }
}

function recording(answers: Array<() => Promise<unknown>>) {
  const calls: SetSubscriptionDatesInput[] = []
  const gateway: SubscriptionDatesGateway = {
    async setDates(input) {
      calls.push(input)
      const next = answers.shift()
      if (!next) throw new Error('no answer')
      return (await next()) as never
    },
  }
  return { gateway, calls }
}

const ok = () => Promise.resolve(parseSubscriptionDatesResult(serverResult))

function renderEditor(gateway: SubscriptionDatesGateway, onChanged = vi.fn(), onAccessLost = vi.fn()) {
  render(
    <SubscriptionDatesEditor
      shopId={shopId}
      startsAt="2026-12-01T08:00:00Z"
      expiresAt="2026-12-31T08:00:00Z"
      gateway={gateway}
      onChanged={onChanged}
      onAccessLost={onAccessLost}
    />,
  )
  return { onChanged, onAccessLost }
}

async function open(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesEdit }))
}

async function setField(user: ReturnType<typeof userEvent.setup>, label: string, value: string) {
  const field = screen.getByLabelText(label)
  await user.clear(field)
  if (value) await user.type(field, value)
}

test('a date keeps the time of day of the date it replaces', () => {
  const iso = '2026-12-31T08:00:00Z'
  expect(fromLocalDate(toLocalDate(iso), iso)).toBe('2026-12-31T08:00:00.000Z')
  // Three days later at the same hour.
  expect(fromLocalDate(toLocalDate('2027-01-03T08:00:00Z'), iso)).toBe('2027-01-03T08:00:00.000Z')
  expect(toLocalDate(null)).toBe('')
  expect(fromLocalDate('', iso)).toBeNull()
  expect(fromLocalDate('2027-01-03', null)).toBe(new Date(2027, 0, 3).toISOString())
})

test('the server answer is read strictly', () => {
  expect(parseSubscriptionDatesResult(serverResult)).toEqual({
    replayed: false,
    startsAt: '2026-12-01T08:00:00+00:00',
    expiresAt: '2027-01-03T08:00:00+00:00',
    previousStartsAt: '2026-12-01T08:00:00+00:00',
    previousExpiresAt: '2026-12-31T08:00:00+00:00',
  })
  expect(parseSubscriptionDatesResult({ ...serverResult, previous_starts_at: null, previous_expires_at: null }))
    .toMatchObject({ previousStartsAt: null, previousExpiresAt: null })
  expect(() => parseSubscriptionDatesResult({ ...serverResult, ok: false })).toThrow(SubscriptionDatesError)
  expect(() => parseSubscriptionDatesResult({ ...serverResult, expires_at: 'tomorrow' })).toThrow(SubscriptionDatesError)
})

test('the change goes to admin_set_subscription_dates_v1 with the key', async () => {
  const rpc = vi.fn().mockResolvedValue({ data: serverResult, error: null })
  const client = {
    auth: { getSession: vi.fn().mockResolvedValue({ data: { session: session('admin-a') }, error: null }) },
    rpc,
  } as unknown as SupabaseClient
  const result = await new SupabaseSubscriptionDatesGateway(client).setDates({
    shopId,
    startsAt: '2026-12-01T08:00:00.000Z',
    expiresAt: '2027-01-03T08:00:00.000Z',
    reason: 'تمديد ثلاثة أيام',
    requestKey: 'd0000000-0000-4000-8000-000000000001',
  })
  expect(rpc).toHaveBeenCalledWith('admin_set_subscription_dates_v1', {
    p_shop_id: shopId,
    p_starts_at: '2026-12-01T08:00:00.000Z',
    p_expires_at: '2027-01-03T08:00:00.000Z',
    p_reason: 'تمديد ثلاثة أيام',
    p_request_key: 'd0000000-0000-4000-8000-000000000001',
  })
  expect(result.expiresAt).toBe('2027-01-03T08:00:00+00:00')
})

test('server refusals map to their codes', async () => {
  for (const [message, code] of [
    ['invalid_dates', 'invalid_dates'],
    ['invalid_reason', 'invalid_reason'],
    ['request_key_reused', 'conflict'],
    ['not_found', 'not_found'],
    ['forbidden', 'unauthorized'],
    ['boom', 'unavailable'],
  ] as const) {
    const client = {
      auth: { getSession: vi.fn().mockResolvedValue({ data: { session: session('admin-a') }, error: null }) },
      rpc: vi.fn().mockResolvedValue({ data: null, error: { message } }),
    } as unknown as SupabaseClient
    await expect(new SupabaseSubscriptionDatesGateway(client).setDates({
      shopId, startsAt: 'a', expiresAt: 'b', reason: 'سبب', requestKey: 'k',
    })).rejects.toMatchObject({ code })
  }
})

test('he extends the end by three days with a reason: one request, then success', async () => {
  const user = userEvent.setup()
  const { gateway, calls } = recording([ok])
  const { onChanged } = renderEditor(gateway)
  await open(user)
  // The fields start at the current dates.
  expect(screen.getByLabelText(subscriberCopy.datesStart)).toHaveValue(toLocalDate('2026-12-01T08:00:00Z'))
  expect(screen.getByLabelText(subscriberCopy.datesEnd)).toHaveValue(toLocalDate('2026-12-31T08:00:00Z'))
  await setField(user, subscriberCopy.datesEnd, toLocalDate('2027-01-03T08:00:00Z'))
  await setField(user, subscriberCopy.datesReason, 'تمديد ثلاثة أيام')
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesSave }))
  expect(await screen.findByText(subscriberCopy.datesDone)).toBeInTheDocument()
  expect(calls).toHaveLength(1)
  expect(calls[0]).toMatchObject({
    shopId,
    startsAt: '2026-12-01T08:00:00.000Z',
    expiresAt: '2027-01-03T08:00:00.000Z',
    reason: 'تمديد ثلاثة أيام',
  })
  expect(calls[0].requestKey).toMatch(/^[0-9a-f-]{36}$/)
  expect(onChanged).toHaveBeenCalledTimes(1)
})

test('end before start and a short reason are refused before sending', async () => {
  const user = userEvent.setup()
  const { gateway, calls } = recording([])
  renderEditor(gateway)
  await open(user)
  await setField(user, subscriberCopy.datesEnd, toLocalDate('2026-11-30T08:00:00Z'))
  await setField(user, subscriberCopy.datesReason, 'تمديد')
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesSave }))
  expect(screen.getByText(subscriberCopy.datesOrderError)).toBeInTheDocument()
  await setField(user, subscriberCopy.datesEnd, toLocalDate('2027-01-03T08:00:00Z'))
  await setField(user, subscriberCopy.datesReason, 'اا')
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesSave }))
  expect(screen.getByText(subscriberCopy.datesReasonError)).toBeInTheDocument()
  expect(calls).toHaveLength(0)
})

test('a failed request is retried with the same key, and the button waits', async () => {
  const user = userEvent.setup()
  let release!: () => void
  const slow = () => new Promise<never>((_, reject) => {
    release = () => reject(new SubscriptionDatesError('unavailable'))
  })
  const { gateway, calls } = recording([slow, ok])
  renderEditor(gateway)
  await open(user)
  await setField(user, subscriberCopy.datesReason, 'تصحيح البداية')
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesSave }))
  expect(screen.getByRole('button', { name: subscriberCopy.datesSaving })).toBeDisabled()
  release()
  expect(await screen.findByText(subscriberCopy.datesUnavailable)).toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesSave }))
  expect(await screen.findByText(subscriberCopy.datesDone)).toBeInTheDocument()
  expect(calls).toHaveLength(2)
  expect(calls[1].requestKey).toBe(calls[0].requestKey)
})

test('a lost session reports access loss', async () => {
  const user = userEvent.setup()
  const { gateway } = recording([() => Promise.reject(new SubscriptionDatesError('unauthorized'))])
  const { onAccessLost } = renderEditor(gateway)
  await open(user)
  await setField(user, subscriberCopy.datesReason, 'تمديد ثلاثة أيام')
  await user.click(screen.getByRole('button', { name: subscriberCopy.datesSave }))
  await waitFor(() => expect(onAccessLost).toHaveBeenCalled())
})
