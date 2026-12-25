import type { Draft } from './models.ts'
import type { MapPoint } from '../map/types.ts'
import { validPoint } from '../map/geometry.ts'
import { matchesMapLabel, searchKey } from '../places/names.ts'
import { namedAnchor, settlementFor } from './pick-area.ts'
import { matchReading, searchPin } from './geo.ts'

/** Public views belong to one live query. Never infer a hit from an old
 * address, a different stop, the conversation text or a city centre. */
export function previewPlaces(draft:Draft,index:number) {
  const {locations,mapRequest:r,locationChange,partialRoute}=draft.facts
  if (draft.role!=='NEED' || draft.market!=='RS' || (draft.stage!=='ASK' && draft.stage!=='READY') ||
      !Number.isSafeInteger(draft.version) || draft.version<1 || partialRoute || !locations?.[index]?.trim() ||
      !draft.facts.services.some(s=>s.modes.length===1 && s.modes[0]==='ON_SITE') ||
      draft.points[index] || draft.pointHints?.[index] || !r?.turnId || r.expiresAt===undefined || pastDeadline(r.expiresAt) ||
      !Array.isArray(r.queries) || r.queries.length!==locations.length ||
      !Array.isArray(r.suggestions) || r.suggestions.length!==locations.length ||
      !Array.isArray(r.previews) || r.previews.length!==locations.length) return
  const query=r.queries[index],result=r.suggestions[index],items=r.previews[index]
  if (typeof query!=='string' || query.trim().length<3 || query.length>200 || !Array.isArray(items) ||
      !(result==='missing' && items.length===1 || result==='several' && items.length>=2 && items.length<=5)) return
  // A district can be prefixed to the saved locality after the search.
  const [subject,...parts]=query.split(',').map(searchKey)
  const city=parts.at(-1)
  if (!subject || !city || city===subject || searchKey(locations[index]!.split(',').at(-1)!)!==city) return
  let turn=draft.turns.findLast(t=>t.state==='DONE' && (t.placesChanged || t.requestId===r.turnId))
  // A manual edit of other stops keeps the original request and its deadline.
  // Only accept this handoff when SQL cleared every changed slot in all three arrays.
  if (turn && turn.requestId!==r.turnId && locationChange?.turnId===turn.requestId &&
      locationChange.stops.length && locationChange.stops.every(n=>Number.isSafeInteger(n) &&
        r.queries[n-1]===null && r.suggestions?.[n-1]===null && r.previews?.[n-1]===null)) {
    const source=draft.turns.findLast(t=>t.state==='DONE' && t.requestId===r.turnId && t.placesChanged)
    if (source?.version===undefined || turn.version===undefined || !Number.isSafeInteger(turn.version) ||
        source.version>=turn.version || turn.version>=draft.version) return
    turn=source
  }
  if (turn?.requestId!==r.turnId || turn.placesChanged===false ||
      (turn.version!==undefined && (!Number.isSafeInteger(turn.version) || turn.version<0 || turn.version>=draft.version)) ||
      (locationChange?.stops.includes(index+1) && locationChange.turnId!==r.turnId)) return
  const names=new Set<string>(), pins=new Set<string>()
  for (const item of items) {
    if (!validPoint(item) || typeof item.label!=='string' || item.label.length>500 ||
        Object.keys(item).some(k=>k!=='label' && k!=='latitude' && k!=='longitude')) return
    if (!matchesMapLabel(query,item.label,result==='missing')) return
    const name=searchKey(item.label),pin=[item.latitude,item.longitude].join(',')
    if (!name || names.has(name) || pins.has(pin)) return
    names.add(name)
    pins.add(pin)
  }
  return items
}

export function suggestedPin(draft:Draft,index:number) {
  const hit=draft.facts.mapRequest?.suggestions?.[index]
  if (!hit || typeof hit!=='object') return null
  const reading={...hit,label:hit.privateLabel || hit.city}
  return matchReading(searchPin(reading),draft.market,reading)
}

/** This is only a fallback viewport, never a confirmed address. */
export function suggestedCity(label:string) {
  const parts=label.split(',').map(s=>s.trim())
  if (parts.length!==2 || !parts[0] || !parts[1] || namedAnchor(parts[0],'RS') || settlementFor(parts[0],'RS')) return ''
  return namedAnchor(parts[1],'RS') ? parts[1] : ''
}

/** Keep only the last search or settled gesture. Older responses cannot
 * replace the location a person is looking at, including after unmount. */
export function mapLookups() {
  let serial = 0
  let timer:ReturnType<typeof setTimeout>|undefined
  const cancel = () => {
    serial++
    if (timer !== undefined) clearTimeout(timer)
    timer = undefined
  }
  function schedule<T>(job:MapPoint|string, request:()=>Promise<T>, receive:(value:T)=>void,
    failure:(error:unknown)=>void, delay=650) {
    cancel()
    if (typeof job === 'string' && !job.trim()) return
    const ticket = serial
    timer = setTimeout(async () => {
      timer = undefined
      if (ticket !== serial) return
      try {
        const result = await request()
        if (ticket === serial) receive(result)
      } catch(error) {
        if (ticket === serial) failure(error)
      }
    },delay)
  }
  return {schedule,cancel}
}

export function pastDeadline(until?:number,now=Date.now()) {
  return until!==undefined && (!Number.isSafeInteger(until) || now>=until)
}

export function suggestedProofs(draft:Draft) {
  const saved = [...draft.points,...(draft.pointHints ?? [])]
  // Indices matter: the same city can occur more than once in a route.
  return draft.facts.mapRequest?.suggestions?.map(s =>
    s && typeof s==='object' && !saved.some(p=>p?.resolutionId===s.resolutionId) ? s.resolutionId : null) ?? []
}

export function expiredProof(draft:Draft,proof?:string,now=Date.now()) {
  return !!proof && pastDeadline(draft.facts.mapRequest?.expiresAt,now) && suggestedProofs(draft).includes(proof)
}

// A single alarm per route. Resume only checks the local clock, never the provider.
export function deadlineAlarm(until:number,expired:()=>void) {
  let timer:ReturnType<typeof setTimeout>|undefined
  let live=true
  function check() {
    if (!live) return
    clearTimeout(timer)
    const now=Date.now()
    if (pastDeadline(until,now)) {
      live=false
      expired()
    } else timer=setTimeout(check,Math.min(2_147_000_000,until-now))
  }
  check()
  return {check,stop(){live=false;clearTimeout(timer)}}
}
