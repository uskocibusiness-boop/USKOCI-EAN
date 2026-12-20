import { cyrillic } from '../../supabase/functions/_shared/moderation/normalize.ts'
import type { TerritoryKind } from '../../supabase/functions/_shared/places/territories.ts'
import { isMarketCode, marketName, type Language } from '../region/index.ts'
import { placeById, placeName } from './index.ts'

export type WorkTerritory = Readonly<{ id: string; name: string; kind: TerritoryKind }>

const area = {
  'sr-Latn':'područje','sr-Cyrl':'подручје',bs:'područje',hr:'područje',
  sl:'območje',mk:'подрачје',sq:'territori',en:'administrative area',
} as const

/** Labels are server-owned. No national settlement directory is bundled
 * with the app just to display the user's selected territories. */
export function territoryName(item: Pick<WorkTerritory,'id'|'name'>, language: Language) {
  const code = item.id.startsWith('country:') && item.id.slice(8)
  if (isMarketCode(code)) return marketName(code,language)
  const place = placeById(item.id)
  if (place) return placeName(place,language)
  const label = item.name.replace(/\(područje\)$/u,'(' + area[language] + ')')
  return language === 'sr-Cyrl' ? cyrillic(label) : label
}
