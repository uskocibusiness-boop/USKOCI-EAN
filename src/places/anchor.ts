import { anchorFor as lookup, type PlaceAnchor as SharedAnchor } from '../../supabase/functions/_shared/places/anchor.ts'
import type { MarketCode } from '../region/index.ts'
import { placeById, type Place } from './index.ts'

export { assessPin, neighborhoodAttribution, neighborhoods, type PinAssessment } from '../../supabase/functions/_shared/places/anchor.ts'

export type PlaceAnchor = SharedAnchor & { readonly place: Place }

/** Initial map view only. It is never a user-confirmed pin. */
export function anchorFor(label: string, market: MarketCode): PlaceAnchor | null {
  const anchor = lookup(label,market)
  if (!anchor) return null
  const place = placeById(anchor.placeId)
  return place ? { ...anchor,place } : null
}
