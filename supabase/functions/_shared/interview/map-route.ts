import { anchorFor } from '../places/anchor.ts'
import { territoryChoices } from '../places/territories.ts'
import { isMarketCode } from '../region/markets.ts'
import { cleanPlace, fields, requireValue as check } from './services.ts'
import { key } from './text.ts'
import type { InterviewFacts } from './types.ts'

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
