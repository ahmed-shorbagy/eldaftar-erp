import type { SupabaseClient } from '@supabase/supabase-js'
import {
  parseSubscriptionDatesResult,
  SubscriptionDatesError,
  type SetSubscriptionDatesInput,
  type SubscriptionDatesGateway,
  type SubscriptionDatesResult,
} from './SubscriptionDatesGateway.ts'

export class SupabaseSubscriptionDatesGateway implements SubscriptionDatesGateway {
  private readonly client: SupabaseClient

  constructor(client: SupabaseClient) {
    this.client = client
  }

  async setDates(input: SetSubscriptionDatesInput): Promise<SubscriptionDatesResult> {
    const before = await this.client.auth.getSession()
    const userId = before.data.session?.user.id
    if (!userId) throw new SubscriptionDatesError('unauthorized')
    const { data, error } = await this.client.rpc('admin_set_subscription_dates_v1', {
      p_shop_id: input.shopId,
      p_starts_at: input.startsAt,
      p_expires_at: input.expiresAt,
      p_reason: input.reason,
      p_request_key: input.requestKey,
    })
    const after = await this.client.auth.getSession()
    if (after.data.session?.user.id !== userId) throw new SubscriptionDatesError('unauthorized')
    if (error) throw mapSubscriptionDatesError(error.message)
    return parseSubscriptionDatesResult(data)
  }
}

export function mapSubscriptionDatesError(message: string | undefined): SubscriptionDatesError {
  const text = (message ?? '').toLowerCase()
  if (
    text.includes('forbidden')
    || text.includes('unauthenticated')
    || text.includes('session_expired')
    || text.includes('42501')
  ) {
    return new SubscriptionDatesError('unauthorized')
  }
  if (text.includes('invalid_dates')) return new SubscriptionDatesError('invalid_dates')
  if (text.includes('invalid_reason')) return new SubscriptionDatesError('invalid_reason')
  if (text.includes('request_key_reused')) return new SubscriptionDatesError('conflict')
  if (text.includes('not_found')) return new SubscriptionDatesError('not_found')
  return new SubscriptionDatesError('unavailable')
}
