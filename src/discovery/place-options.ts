import { searchPlaces } from '../places/index.ts'
import { searchKey } from '../places/names.ts'
import type { MarketCode } from '../region/index.ts'

/** The picker selects a city or municipality, never an address. Typing only
 * consults the bundled index. The task search still waits for Apply. */
export function placeOptions(text:string, enabled:readonly MarketCode[], home:MarketCode, market?:MarketCode) {
  const query = text.trim()
  const key = searchKey(query).replace(/^(?:u|iz|na|kod|opstin[aei]|grad[au]) /, '')
  const local = market ?? (!query && enabled.includes(home) ? home : enabled.length===1 ? enabled[0] : undefined)
  const allowed = new Set(enabled)
  const results = searchPlaces(query,{market:local,limit:100}).filter(item=>{
    if (!allowed.has(item.market)) return false
    // "Be" should match Beograd and Bečej, not every municipality whose
    // parent starts with "Be". Keep qualified queries such as "Zemun BG".
    if (!item.parent || !key || key.includes(' ')) return true
    return [item.name,...(item.aliases??[])].some(name=>searchKey(name).split(' ').some(word=>word.startsWith(key)))
  })
  const exact = key ? results.filter(place=>[place.name,...(place.aliases??[])].some(name=>searchKey(name)===key)) : []
  // Enter is an explicit choice only when it cannot pick a different town
  // by popularity. An ambiguous prefix always needs a tap on the list.
  const submit = exact.length===1 ? exact[0] : key.length>=2 && results.length===1 ? results[0] : undefined
  return {items:results.slice(0,8),submit}
}
