import type { SupabaseClient } from '@supabase/supabase-js'
import {
  mapShopAccountCode,
  parseActionResult,
  parseOpenRequests,
  ShopAccountError,
  type OpenShopAccountRequests,
  type ShopAccountActionResult,
  type ShopAccountGateway,
  type ShopAccountKind,
} from './ShopAccountGateway.ts'

export const shopAccountFunction = 'shop-account-action'

export class SupabaseShopAccountGateway implements ShopAccountGateway {
  private readonly client: SupabaseClient

  constructor(client: SupabaseClient) {
    this.client = client
  }

  async listOpen(): Promise<OpenShopAccountRequests> {
    const { data, error } = await this.client.rpc('admin_list_shop_account_requests_v1')
    if (error) throw new ShopAccountError(mapShopAccountCode(error.message))
    return parseOpenRequests(data)
  }

  async reject(requestId: string, reason: string): Promise<void> {
    const { error } = await this.client.rpc('admin_reject_shop_account_request_v1', {
      p_request_id: requestId,
      p_reason: reason,
    })
    if (error) throw new ShopAccountError(mapShopAccountCode(error.message))
  }

  approve(requestId: string, password: string): Promise<ShopAccountActionResult> {
    return this.invoke({ action: 'approve', request_id: requestId, password })
  }

  start(input: {
    shopId: string
    kind: ShopAccountKind
    requestKey: string
    password: string
  }): Promise<ShopAccountActionResult> {
    return this.invoke({
      action: 'start',
      shop_id: input.shopId,
      kind: input.kind,
      request_key: input.requestKey,
      password: input.password,
    })
  }

  private async invoke(body: Record<string, string>): Promise<ShopAccountActionResult> {
    let answer: { data: unknown; error: unknown }
    try {
      answer = await this.client.functions.invoke(shopAccountFunction, { body })
    } catch {
      throw new ShopAccountError('unavailable')
    }
    if (answer.error) throw new ShopAccountError(await refusalCode(answer.error))
    return parseActionResult(answer.data)
  }
}

/** The function's `{code}` of a non-2xx answer; anything else is unavailable. */
async function refusalCode(error: unknown): Promise<ShopAccountError['code']> {
  const context = (error as { context?: unknown }).context
  if (!(context instanceof Response)) return 'unavailable'
  try {
    const body = await context.clone().json() as { code?: unknown }
    return typeof body.code === 'string' ? mapShopAccountCode(body.code) : 'unavailable'
  } catch {
    return context.status === 401 ? 'unauthorized' : 'unavailable'
  }
}
