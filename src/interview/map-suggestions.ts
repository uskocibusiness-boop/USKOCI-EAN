import type { Draft } from './models.ts'
import type { MapPoint } from '../map/types.ts'
import { namedAnchor, settlementFor } from './pick-area.ts'
import { matchReading, searchPin } from './geo.ts'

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
