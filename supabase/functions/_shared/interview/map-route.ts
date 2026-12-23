import { anchorFor } from '../places/anchor.ts'
import { territoryById, territoryChoices, territoryContains } from '../places/territories.ts'
import { isMarketCode } from '../region/markets.ts'
import { cleanPlace, fields, requireValue as check } from './services.ts'
import { key } from './text.ts'
import type { InterviewFacts } from './types.ts'

function cityArea(label:string) {
  const anchor=anchorFor(label,'RS')
  if (anchor?.kind!=='city') return
  const [place,other]=territoryChoices(label,'RS')
  if (!place || other || place.kind!=='PLACE' || place.id!==anchor.placeId) return
  const parent=place.parentId ? territoryById(place.parentId,'RS') : null
  return parent?.kind==='MUNICIPALITY' ? parent.id : place.id
}

// A verified provider hit can belong to a different city. Veto only a
// definite contradiction, never infer the intended town from a distance,
// a neighborhood, a village, an ambiguous name or a user's own moved pin.
export function conflictingCities(expected:string|undefined, hit:{city:string;placeId:string}) {
  if (!expected || expected===hit.city) return false
  const before=cityArea(expected), found=cityArea(hit.city)
  return !!before && !!found && before!==found && territoryContains(found,hit.placeId)
    && !territoryContains(before,found) && !territoryContains(found,before)
}

function stopLabel(value:unknown) {
  if (typeof value==='string') return cleanPlace(value)
  fields(value,['city','area'])
  const city=cleanPlace(value.city)
  if (value.area==null || value.area==='') return city
  const area=cleanPlace(value.area)
  return key(area)===key(city) ? city : cleanPlace(area+', '+city)
}

// An open question about one stop must neither renumber the others nor
// transfer the previous route's point proofs to an unfinished replacement.
export function saveRoute(facts:InterviewFacts, stops:unknown[], market:string) {
  // Dropping a visit requires an explicit reset. A correction in the same
  // slot or an additional destination never needs one.
  check(!facts.partialRoute || stops.length>=facts.partialRoute.length,'mapStops')
  if (!stops.includes(null)) {
    facts.locations=stops.map(stopLabel)
    delete facts.partialRoute
    return
  }
  check(stops.length>=2 && isMarketCode(market),'mapStops')
  facts.partialRoute=stops.map(stop=>{
    if (stop===null) return null
    const label=stopLabel(stop)
    // Only registered coarse names can survive into a later prompt. Never
    // keep an arbitrary landmark in the optional neighborhood slot.
    const city=label.split(', ').at(-1)!
    if (anchorFor(label,market)) return label
    if (anchorFor(city,market) || territoryChoices(city,market).some(t=>t.kind==='PLACE' || t.kind==='MUNICIPALITY'))
      return city
    return null
  })
}
