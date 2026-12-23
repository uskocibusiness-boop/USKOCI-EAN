import { cyrillic } from '../../supabase/functions/_shared/moderation/normalize.ts'
import type { TerritoryKind } from '../../supabase/functions/_shared/places/territories.ts'
import type { ServicePlan } from '../../supabase/functions/_shared/interview/types.ts'
import { isMarketCode, marketName, type Language } from '../region/index.ts'
import { placeById, placeName } from './index.ts'

export type WorkTerritory = Readonly<{ id: string; name: string; kind: TerritoryKind }>

const area = {
  'sr-Latn':'područje','sr-Cyrl':'подручје',bs:'područje',hr:'područje',
  sl:'območje',mk:'подрачје',sq:'territori',en:'administrative area',
} as const

/** Municipal map anchors also have a plain place name. Keep the territory
 * qualifier so the work profile can distinguish a town from its whole area. */
export function territoryName(item: Pick<WorkTerritory,'id'|'name'>, language: Language) {
  const code = item.id.startsWith('country:') && item.id.slice(8)
  if (isMarketCode(code)) return marketName(code,language)
  const place = item.id.startsWith('gn:') ? placeById(item.id) : null
  if (place) return placeName(place,language)
  const label = item.name.replace(/\(područje\)$/u,'(' + area[language] + ')')
  return language === 'sr-Cyrl' ? cyrillic(label) : label
}

type Offer = Pick<ServicePlan,'modes'|'territoryIds'|'areas'>

// When services have different areas, the profile-level union is a search
// index. It may contain only the country even for a city-only offer.
export function separateAreas(services: readonly Offer[]) {
  return services.some(s => s.modes.includes('ON_SITE') && !!s.territoryIds?.length)
}

export function namedAreas({territoryIds,areas}: Pick<Offer,'territoryIds'|'areas'>,language:Language) {
  if (!territoryIds?.length || territoryIds.length!==areas?.length) return []
  return territoryIds.map((id,i)=>territoryName({id,name:areas[i]!},language))
}
