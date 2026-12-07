// Owner notes A2.2, A2.3 and B5 supplied on 2026-12-07 (ADR 0059): the panel
// approves an owner's request to delete or reset his account with the admin's
// password, rejects it with a reason, or starts either action on a shop's page.
import type { SupabaseClient } from '@supabase/supabase-js'
import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import { ShopAccountActions } from './ShopAccountActions.tsx'
import {
  mapShopAccountCode,
  parseActionResult,
  parseOpenRequests,
  ShopAccountError,
  type ShopAccountActionResult,
  type ShopAccountGateway,
} from './ShopAccountGateway.ts'
import { ShopAccountRequestsPanel } from './ShopAccountRequestsPanel.tsx'
import { SupabaseShopAccountGateway } from './SupabaseShopAccountGateway.ts'
import { shopAccountCopy } from './copy.ts'

const shopId = 'c3100000-0000-4000-8000-000000000001'
const requestId = 'c4100000-0000-4000-8000-000000000001'

const listAnswer = {
  snapshot_at: '2026-12-07T09:00:00+00:00',
  rows: [{
    id: requestId,
    kind: 'delete',
    origin: 'owner',
    status: 'pending',
    requested_at: '2026-12-07T08:30:00+00:00',
    decided_at: null,
    reject_reason: null,
    finished_at: null,
    shop_id: shopId,
    shop_name: 'محل تجريبي',
  }],
}

const done = (kind: 'delete' | 'reset'): ShopAccountActionResult =>
  ({ status: 'done', requestId, kind, mediaLeft: 0 })

function fakeGateway(overrides: Partial<ShopAccountGateway> = {}): ShopAccountGateway {
  return {
    listOpen: vi.fn().mockResolvedValue(parseOpenRequests(listAnswer)),
    reject: vi.fn().mockResolvedValue(undefined),
    approve: vi.fn().mockResolvedValue(done('delete')),
    start: vi.fn().mockResolvedValue(done('delete')),
    ...overrides,
  }
}

// ---- contract -------------------------------------------------------------

test('reads the open requests strictly', () => {
  const parsed = parseOpenRequests(listAnswer)
  expect(parsed.rows).toEqual([{
    id: requestId,
    shopId,
    shopName: 'محل تجريبي',
    kind: 'delete',
    origin: 'owner',
    status: 'pending',
    requestedAt: '2026-12-07T08:30:00+00:00',
  }])
  expect(() => parseOpenRequests({ ...listAnswer, rows: [{ ...listAnswer.rows[0], status: 'done' }] }))
    .toThrow(ShopAccountError)
  expect(() => parseOpenRequests({ ...listAnswer, rows: [{ ...listAnswer.rows[0], kind: 'wipe' }] }))
    .toThrow(ShopAccountError)
  expect(() => parseOpenRequests({ rows: 'x' })).toThrow(ShopAccountError)
})

test('reads a finished and a partial run', () => {
  expect(parseActionResult({ status: 'done', request_id: requestId, kind: 'reset', shop_id: shopId }))
    .toEqual(done('reset'))
  expect(parseActionResult({ status: 'media_pending', request_id: requestId, kind: 'delete', media_left: 2 }))
    .toEqual({ status: 'media_pending', requestId, kind: 'delete', mediaLeft: 2 })
  expect(() => parseActionResult({ status: 'media_pending', request_id: requestId, kind: 'delete', media_left: 0 }))
    .toThrow(ShopAccountError)
  expect(() => parseActionResult({ status: 'ok' })).toThrow(ShopAccountError)
})

test('maps the refusals of the function and the database', () => {
  expect(mapShopAccountCode('wrong_password')).toBe('wrong_password')
  expect(mapShopAccountCode('throttled')).toBe('throttled')
  expect(mapShopAccountCode('request_open')).toBe('request_open')
  expect(mapShopAccountCode('request_decided')).toBe('decided')
  expect(mapShopAccountCode('request_key_reused')).toBe('conflict')
  expect(mapShopAccountCode('invalid_reason')).toBe('invalid_reason')
  expect(mapShopAccountCode('not_found')).toBe('not_found')
  expect(mapShopAccountCode('forbidden')).toBe('forbidden')
  expect(mapShopAccountCode('session_expired')).toBe('unauthorized')
  expect(mapShopAccountCode('unauthorized')).toBe('unauthorized')
  expect(mapShopAccountCode('boom')).toBe('unavailable')
})

test('the Supabase gateway sends the action to the function and reads its refusal', async () => {
  const invoke = vi.fn()
    .mockResolvedValueOnce({ data: { status: 'done', request_id: requestId, kind: 'delete', shop_id: shopId }, error: null })
    .mockResolvedValueOnce({
      data: null,
      error: { context: new Response(JSON.stringify({ code: 'wrong_password' }), { status: 403 }) },
    })
  const rpc = vi.fn()
    .mockResolvedValueOnce({ data: listAnswer, error: null })
    .mockResolvedValueOnce({ data: null, error: { message: 'request_decided' } })
  const client = { functions: { invoke }, rpc } as unknown as SupabaseClient
  const gateway = new SupabaseShopAccountGateway(client)

  await expect(gateway.start({ shopId, kind: 'delete', requestKey: requestId, password: 'secret-pass' }))
    .resolves.toEqual(done('delete'))
  expect(invoke).toHaveBeenLastCalledWith('shop-account-action', {
    body: { action: 'start', shop_id: shopId, kind: 'delete', request_key: requestId, password: 'secret-pass' },
  })
  await expect(gateway.approve(requestId, 'bad')).rejects.toMatchObject({ code: 'wrong_password' })
  expect(invoke).toHaveBeenLastCalledWith('shop-account-action', {
    body: { action: 'approve', request_id: requestId, password: 'bad' },
  })
  expect((await gateway.listOpen()).rows).toHaveLength(1)
  expect(rpc).toHaveBeenLastCalledWith('admin_list_shop_account_requests_v1')
  await expect(gateway.reject(requestId, 'سبب كافٍ')).rejects.toMatchObject({ code: 'decided' })
  expect(rpc).toHaveBeenLastCalledWith('admin_reject_shop_account_request_v1', {
    p_request_id: requestId,
    p_reason: 'سبب كافٍ',
  })
})

// ---- request list ---------------------------------------------------------

test('lists an owner request and approves it with the password', async () => {
  const user = userEvent.setup()
  const gateway = fakeGateway()
  const onChanged = vi.fn()
  render(<ShopAccountRequestsPanel gateway={gateway} onAccessLost={vi.fn()} onChanged={onChanged} timeZone="Africa/Cairo" />)
  const item = await screen.findByRole('listitem', { name: 'مسح الحساب · محل تجريبي' })
  expect(within(item).getByText(shopAccountCopy.statusPending, { exact: false })).toBeTruthy()

  await user.click(within(item).getByRole('button', { name: shopAccountCopy.approve }))
  const dialog = await screen.findByRole('dialog')
  const confirm = within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('delete') })
  expect((confirm as HTMLButtonElement).disabled).toBe(true)
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'admin-pass')
  await user.click(confirm)

  await waitFor(() => expect(gateway.approve).toHaveBeenCalledWith(requestId, 'admin-pass'))
  expect(await screen.findByText(shopAccountCopy.done('delete', 'محل تجريبي'))).toBeTruthy()
  expect(onChanged).toHaveBeenCalled()
  expect(gateway.listOpen).toHaveBeenCalledTimes(2)
})

test('a wrong password does nothing and says so', async () => {
  const user = userEvent.setup()
  const gateway = fakeGateway({ approve: vi.fn().mockRejectedValue(new ShopAccountError('wrong_password')) })
  const onChanged = vi.fn()
  render(<ShopAccountRequestsPanel gateway={gateway} onAccessLost={vi.fn()} onChanged={onChanged} />)
  await user.click(await screen.findByRole('button', { name: shopAccountCopy.approve }))
  const dialog = await screen.findByRole('dialog')
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'nope')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('delete') }))
  expect(await within(dialog).findByText(shopAccountCopy.errors.wrong_password)).toBeTruthy()
  expect(onChanged).not.toHaveBeenCalled()
})

test('one approval is in flight at a time', async () => {
  const user = userEvent.setup()
  let release: (value: ShopAccountActionResult) => void = () => {}
  const gateway = fakeGateway({
    approve: vi.fn().mockImplementation(() => new Promise((resolve) => { release = resolve })),
  })
  render(<ShopAccountRequestsPanel gateway={gateway} onAccessLost={vi.fn()} />)
  await user.click(await screen.findByRole('button', { name: shopAccountCopy.approve }))
  const dialog = await screen.findByRole('dialog')
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'admin-pass')
  await user.keyboard('{Enter}')
  const running = await within(dialog).findByRole('button', { name: shopAccountCopy.running })
  expect((running as HTMLButtonElement).disabled).toBe(true)
  // A second Enter in the field sends nothing while the first is out.
  await user.keyboard('{Enter}')
  expect(gateway.approve).toHaveBeenCalledTimes(1)
  release(done('delete'))
  expect(await screen.findByText(shopAccountCopy.done('delete', 'محل تجريبي'))).toBeTruthy()
})

test('a partial run keeps the dialog open to finish the files', async () => {
  const user = userEvent.setup()
  const approve = vi.fn()
    .mockResolvedValueOnce({ status: 'media_pending', requestId, kind: 'delete', mediaLeft: 2 })
    .mockResolvedValueOnce(done('delete'))
  const gateway = fakeGateway({ approve })
  render(<ShopAccountRequestsPanel gateway={gateway} onAccessLost={vi.fn()} />)
  await user.click(await screen.findByRole('button', { name: shopAccountCopy.approve }))
  const dialog = await screen.findByRole('dialog')
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'admin-pass')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('delete') }))
  expect(await within(dialog).findByText(shopAccountCopy.mediaPending(2))).toBeTruthy()
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.retryMedia }))
  await waitFor(() => expect(approve).toHaveBeenCalledTimes(2))
  expect(approve).toHaveBeenLastCalledWith(requestId, 'admin-pass')
  expect(await screen.findByText(shopAccountCopy.done('delete', 'محل تجريبي'))).toBeTruthy()
})

test('rejects with a reason the owner will see', async () => {
  const user = userEvent.setup()
  const gateway = fakeGateway()
  render(<ShopAccountRequestsPanel gateway={gateway} onAccessLost={vi.fn()} />)
  await user.click(await screen.findByRole('button', { name: shopAccountCopy.reject }))
  const dialog = await screen.findByRole('dialog')
  await user.type(within(dialog).getByLabelText(shopAccountCopy.rejectReason), 'لا')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.rejectSend }))
  expect(within(dialog).getByText(shopAccountCopy.errors.invalid_reason)).toBeTruthy()
  expect(gateway.reject).not.toHaveBeenCalled()

  await user.type(within(dialog).getByLabelText(shopAccountCopy.rejectReason), ' يوجد اشتراك مدفوع')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.rejectSend }))
  await waitFor(() => expect(gateway.reject).toHaveBeenCalledWith(requestId, 'لا يوجد اشتراك مدفوع'))
  expect(await screen.findByText(shopAccountCopy.rejected)).toBeTruthy()
})

test('an empty list says so, and a lost session is reported', async () => {
  const empty = fakeGateway({ listOpen: vi.fn().mockResolvedValue({ snapshotAt: listAnswer.snapshot_at, rows: [] }) })
  const { unmount } = render(<ShopAccountRequestsPanel gateway={empty} onAccessLost={vi.fn()} />)
  expect(await screen.findByText(shopAccountCopy.requestsEmpty)).toBeTruthy()
  unmount()

  const onAccessLost = vi.fn()
  const lost = fakeGateway({ listOpen: vi.fn().mockRejectedValue(new ShopAccountError('unauthorized')) })
  render(<ShopAccountRequestsPanel gateway={lost} onAccessLost={onAccessLost} />)
  await waitFor(() => expect(onAccessLost).toHaveBeenCalled())
})

// ---- shop page ------------------------------------------------------------

function renderActions(gateway: ShopAccountGateway, onDeleted = vi.fn(), onReset = vi.fn()) {
  render(
    <ShopAccountActions
      shopId={shopId}
      shopName="محل تجريبي"
      gateway={gateway}
      onDeleted={onDeleted}
      onReset={onReset}
      onAccessLost={vi.fn()}
    />,
  )
  return { onDeleted, onReset }
}

test('deletes from the shop page after the password, then leaves the page', async () => {
  const user = userEvent.setup()
  const gateway = fakeGateway()
  const { onDeleted } = renderActions(gateway)
  await user.click(screen.getByRole('button', { name: shopAccountCopy.kindName('delete') }))
  const dialog = await screen.findByRole('dialog', { name: shopAccountCopy.confirmTitle('delete', 'محل تجريبي') })
  expect(within(dialog).getByText(shopAccountCopy.deleteGoes)).toBeTruthy()
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'admin-pass')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('delete') }))
  await waitFor(() => expect(onDeleted).toHaveBeenCalledWith(shopAccountCopy.done('delete', 'محل تجريبي')))
  const sent = vi.mocked(gateway.start).mock.calls[0]?.[0]
  expect(sent).toMatchObject({ shopId, kind: 'delete', password: 'admin-pass' })
  expect(sent?.requestKey).toMatch(/^[0-9a-f-]{36}$/)
})

test('an unanswered reset is retried with the same request key', async () => {
  const user = userEvent.setup()
  const start = vi.fn()
    .mockRejectedValueOnce(new ShopAccountError('unavailable'))
    .mockResolvedValueOnce(done('reset'))
  const gateway = fakeGateway({ start })
  const { onReset } = renderActions(gateway)
  await user.click(screen.getByRole('button', { name: shopAccountCopy.kindName('reset') }))
  const dialog = await screen.findByRole('dialog')
  expect(within(dialog).getByText(shopAccountCopy.resetGoes)).toBeTruthy()
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'admin-pass')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('reset') }))
  expect(await within(dialog).findByText(shopAccountCopy.errors.unavailable)).toBeTruthy()
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('reset') }))
  await waitFor(() => expect(onReset).toHaveBeenCalled())
  expect(start.mock.calls[0]?.[0].requestKey).toBe(start.mock.calls[1]?.[0].requestKey)
  expect(await screen.findByText(shopAccountCopy.done('reset', 'محل تجريبي'))).toBeTruthy()
})

test('another open request of the other kind is refused with its words', async () => {
  const user = userEvent.setup()
  const gateway = fakeGateway({ start: vi.fn().mockRejectedValue(new ShopAccountError('request_open')) })
  const { onDeleted } = renderActions(gateway)
  await user.click(screen.getByRole('button', { name: shopAccountCopy.kindName('delete') }))
  const dialog = await screen.findByRole('dialog')
  await user.type(within(dialog).getByLabelText(shopAccountCopy.passwordLabel), 'admin-pass')
  await user.click(within(dialog).getByRole('button', { name: shopAccountCopy.confirmButton('delete') }))
  expect(await within(dialog).findByText(shopAccountCopy.errors.request_open)).toBeTruthy()
  expect(onDeleted).not.toHaveBeenCalled()
})
