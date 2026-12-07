import type { SupabaseClient } from '@supabase/supabase-js'
import { mapOverviewError } from './SupabaseOverviewGateway.ts'
import {
  parsePlaceFigures,
  PlaceFiguresError,
  type PlaceFigures,
  type PlaceFiguresGateway,
} from './PlaceFiguresGateway.ts'

export class SupabasePlaceFiguresGateway implements PlaceFiguresGateway {
  private readonly client: SupabaseClient

  constructor(client: SupabaseClient) {
    this.client = client
  }

  async get(): Promise<PlaceFigures> {
    const before = await this.client.auth.getSession()
    const userId = before.data.session?.user.id
    if (!userId) throw new PlaceFiguresError('unauthorized')
    const { data, error } = await this.client.rpc('admin_get_place_figures_v1')
    const after = await this.client.auth.getSession()
    if (after.data.session?.user.id !== userId) throw new PlaceFiguresError('unauthorized')
    if (error) throw new PlaceFiguresError(mapOverviewError(error.message).code === 'unauthorized' ? 'unauthorized' : 'unavailable')
    return parsePlaceFigures(data)
  }
}
