import { expiredProof, pastDeadline, suggestedProofs } from './map-suggestions.ts'
import { validPoint } from '../map/geometry.ts'
import { namedAnchor, settlementById, settlementFor } from './pick-area.ts'
import { placeById, placeName } from '../places/index.ts'
import { localityName } from '../places/locality.ts'
import type { Language } from '../region/index.ts'
import { mapAnswer, readyPoints, selectedPoints, type Confirmed, type Draft, type Turn } from './models.ts'
import type { Journal } from './entries.ts'

/** Geo proofs expire before the conversation. Keep a manual choice only
 * for the still-pending stop, never for an older or replaced route. */
export function expiredMapTurn(d:Draft) {
  const {mapNext,mapRequest,showPointsAt,locationChange}=d.facts
  if (d.role!=='NEED' || d.points.length || mapRequest) return
  // READY replacements have no follow-up. Their locationChange receipt
  // survives expiry until the owner confirms the replacement.
  const anchor=d.stage==='ASK' ? mapNext?.turnId : d.stage==='READY' ? locationChange?.turnId : undefined
  if (!anchor) return
  const id=showPointsAt ?? anchor
  if (locationChange && locationChange.turnId!==id) return
  const changed=d.turns.findLast(t=>t.state==='DONE' && t.placesChanged)
  if (changed?.requestId===id && mapAnswer(changed)) return id
}

// Only the structured, local place label can supply an approximate view.
// Neither a search phrase nor the transcript is evidence of a district.
export function neighborhood(draft:Draft,index:number) {
  const label=draft.facts.locations?.[index]
  return !!label && draft.market==='RS' && namedAnchor(label,'RS')?.kind==='neighborhood'
}

function needsDetail(draft:Draft,index:number) {
  const lookup=draft.facts.mapRequest
  if (!lookup && expiredMapTurn(draft)) return true
  const result=lookup?.suggestions?.[index]
  // An older draft may carry a query without an outcome. Never present
  // the locality's default centre as the result of that search.
  if (!result) return !!lookup?.queries[index] || !!draft.facts.awaitingAddress || draft.missing.includes('address')
  return result==='several' || result==='missing'
}

// A route can survive a restart, a price edit or an unrelated question.
// Use only its own identity to decide whether we already displayed it.
// This local comparison key is never persisted or exposed in the view.
export function routeOffer(draft:Draft,anchor:string,newTurn:boolean) {
  const {locations,mapRequest,mapNext,afterMap,awaitingAddress,locationChange}=draft.facts
  if (draft.points.length || !locations?.length || expiredMapTurn(draft) || pastDeadline(mapRequest?.expiresAt)) return
  const clarify=awaitingAddress || (draft.missing.includes('address') && neighborhood(draft,0))
  const pending=!!mapRequest || draft.stage==='READY' || !!mapNext || !!afterMap || !!locationChange ||
    draft.missing.includes('pin') || clarify
  if (!pending) return
  // A recovered interaction has no local sentId. Ignore unrelated historical
  // rows in legacy drafts that have no current offer or unresolved pin.
  if (!newTurn && !mapNext && !locationChange && draft.stage!=='READY' &&
      !draft.missing.includes('pin') && !clarify && mapRequest?.turnId!==anchor) return
  return JSON.stringify([draft.id,locations,mapRequest?.turnId,locationChange?.turnId])
}

/** A known city can offer a manual pin beside the clarification, even
 * when the original location turn predates the visible history. */
export function inlinePointTurn(d?: Draft): string | undefined {
  if (!d || d.role !== 'NEED' || d.market !== 'RS' || (d.stage !== 'ASK' && d.stage !== 'READY')) return
  const labels = d.facts.locations
  if (!labels?.length || labels.length > 12 || labels.some(label => !label?.trim()) || d.missing.includes('locations')) return
  if (!d.facts.services.some(s => s.modes.length === 1 && s.modes[0] === 'ON_SITE')) return
  const expired=expiredMapTurn(d)
  if (expired) return expired
  // Never reuse a historical map-only answer as a fallback for a later search.
  // After confirmation the query disappears, but the selected route stays.
  const confirmed=d.points.length===labels.length && readyPoints(d.points)
  const receipt=d.facts.mapRequest?.turnId ?? (confirmed
    ? d.facts.showPointsAt ?? d.turns.findLast(t=>t.state==='DONE' && t.placesChanged)?.requestId
    : undefined)
  const answered = d.turns.filter(turn => turn.state === 'DONE' &&
    (turn.reply?.trim() || (turn.requestId===receipt && mapAnswer(turn))))
  if (!answered.length) return
  if (!d.points.length && labels.some((_,i)=>needsDetail(d,i))) return answered.at(-1)?.requestId
  // The map can predate a side question. The follow-up belongs to the
  // latest reply, but it must not move or reopen that map.
  const pin=d.facts.showPointsAt
  if (pin && (d.facts.mapNext || d.facts.afterMap) && answered.some(t=>t.requestId===pin) &&
      (pin===d.facts.mapRequest?.turnId || (d.points.length===labels.length && readyPoints(d.points)))) return pin
  // A street correction within one city has the same locality label. Anchor
  // the map to the new address turn instead of leaving it above the fold.
  const anchor=answered.findLast(turn => turn.requestId===d.facts.mapRequest?.turnId ||
    (turn.requestId===d.facts.showPointsAt && d.points.length===labels.length && readyPoints(d.points)) ||
    turn.requestId===d.facts.locationChange?.turnId ||
    turn.requestId===d.facts.mapNext?.turnId || turn.requestId===d.facts.afterMap?.turnId || turn.placesChanged)
  if (anchor) return anchor.requestId
  const pending=!d.points.length && (d.missing.includes('pin') || d.facts.mapRequest || d.facts.locationChange ||
    d.facts.mapNext || d.facts.afterMap || d.stage==='READY')
  return (pending ? answered.at(-1) : answered[0])?.requestId
}

/** Offer the map on a newly actionable location, even if Gemini learned the
 * city before the service. Neither hydration nor a price edit is a new offer. */
export function shouldPresentPoint(previousAnchor: string | undefined, anchor: string | undefined,
  latest: string | undefined, submitted: string | undefined): boolean {
  return !!anchor && anchor !== previousAnchor && !!submitted && latest === submitted
}

export function usablePin(point: Confirmed | null | undefined, draft: Draft): point is Confirmed {
  return point?.confirmed === true && validPoint(point) && placeById(point.placeId)?.market === draft.market
}

/** A reply already answered belongs to the transcript. A pending question
 * waits for the whole ordered route and its acknowledgement, including edits. */
export function visibleAfterMap(draft:Draft|undefined,editing:boolean,pending?:Journal) {
  const message=draft?.facts.afterMap
  if (!message?.reply || draft?.role!=='NEED') return
  if (message.answered) return message
  if (editing || (pending?.kind==='change' && pending.op==='drafts.points')) return
  const count=draft.facts.locations?.length
  if (count && draft.points.length===count && draft.points.every(pin=>usablePin(pin,draft))) return message
}

/** History belongs to its original turn. A stale copy must not bypass a
 * still-pending confirmation or become another map on the new route. */
export function mapQuestionAt(draft:Draft,turn:Turn,current:ReturnType<typeof visibleAfterMap>) {
  if (draft.role!=='NEED' || turn.state!=='DONE' || (!turn.reply && !mapAnswer(turn))) return
  if (draft.facts.afterMap?.turnId===turn.requestId)
    return current?.turnId===turn.requestId ? current.reply : undefined
  return turn.afterMapReply
}

/** The inline card is intentionally unable to display notes, coordinates,
 * provider street addresses or arbitrary strings copied from the dialogue. */
export function pointName(label: string, pin: Confirmed | null, language: Language): string {
  const hint = pin ? null : namedAnchor(label, 'RS')
  if (!pin && !hint) {
    const area=settlementFor(label,'RS')
    if (area) return localityName({city:area.municipality,area:area.name},language)
  }
  const place = pin ? placeById(pin.placeId) : hint?.place
  if (!place || place.market !== 'RS') return ''
  if (pin?.manualTerritoryId) {
    const site=settlementById(pin.manualTerritoryId,pin.placeId)
    return site ? localityName({city:site.municipality,area:site.name},language) : ''
  }
  if (pin?.city?.trim()) return localityName(pin, language)
  const parent = place.parent && placeById(place.parent)
  const city = placeName(place, language)
  if (parent) return city + ', ' + placeName(parent, language)
  return localityName({ city, area: hint?.kind === 'neighborhood' ? hint.label : undefined }, language)
}

type Points = (Confirmed | null)[]
// Inspect the next stop on its own. A missing destination must not hide
// a verified departure. A manual viewport never supplies a confirmed pin.
export function automaticStop(draft:Draft,points:Points) {
  const first=points.findIndex(p=>!p)
  if (first<0) return
  const {mapRequest,mapNext,locationChange}=draft.facts
  if (expiredMapTurn(draft) || pastDeadline(mapRequest?.expiresAt)) return
  if (neighborhood(draft,first)) return first
  // An initial city-only PICK is still a clarification. Keep manual opening,
  // deliberate replacements and ordered route continuation available.
  if (draft.stage==='ASK' && points.length===1 && !mapRequest && !locationChange &&
      draft.missing.includes('pin')) return
  if (!needsDetail(draft,first)) return first
  if (first>0 && mapNext) return first
  if (points.length>1 && mapRequest && mapNext?.turnId===mapRequest.turnId) {
    const hit=mapRequest.suggestions?.[first]
    if (hit==='several' || hit==='missing') return first
  }
}
export type PointProgress = {
  id: string
  version: number
  labels: readonly string[]
  mapTurn?: string
  changeTurn?: string
  proposals?: readonly (string|null)[]
  index?: number
  points: Points
}

export function pointProgress(draft: Draft, pending?: PointProgress): PointProgress {
  const request = draft.facts.mapRequest
  const change = draft.facts.locationChange
  const labels = draft.facts.locations ?? []
  const sameRoute = pending?.id === draft.id && pending.labels.length === labels.length
  const previousProofs=pending?.proposals
  if (pending?.proposals?.length && (pending.mapTurn!==request?.turnId || pastDeadline(request?.expiresAt))) {
    // A stop picked locally is not yet saved when a route is incomplete.
    // Retain independent manual choices and any already acknowledged pins.
    const ids = pending.proposals
    const confirmed = selectedPoints(draft)
    const fresh = pastDeadline(request?.expiresAt) ? [] : suggestedProofs(draft)
    pending = {...pending,proposals:fresh,points:pending.points.map((p,i) =>
      p?.resolutionId && ids.includes(p.resolutionId) && !fresh.includes(p.resolutionId) ? confirmed[i] ?? null : p)}
  }
  if (pending && sameRoute && pending.version === draft.version && pending.mapTurn===request?.turnId &&
    pending.changeTurn===change?.turnId && labels.every((label,i)=>label===pending.labels[i])) return pending
  // A price answer or a correction to a different stop may advance the
  // version. Never carry a choice across a change to its own slot.
  const keep = sameRoute && pending?.points.includes(null)
  const points = selectedPoints(draft).map((point, i) => {
    const hit=request?.suggestions?.[i]
    // The same provider proof is carried through when Gemini corrects a
    // different stop. Keep the user's deliberate adjustment to that pin.
    const retained=hit && typeof hit==='object' && (pending?.points[i]?.resolutionId===hit.resolutionId ||
      (previousProofs?.length===labels.length && previousProofs[i]===hit.resolutionId))
    const changed = (pending?.mapTurn !== request?.turnId && !!request?.queries[i] && !retained) ||
      (pending?.changeTurn !== change?.turnId && change?.stops.includes(i+1))
    const local = keep && pending && !changed && labels[i]===pending.labels[i] ? pending.points[i] : null
    if (!draft.points[i] && usablePin(local, draft)) return local
    return usablePin(point, draft) ? point : null
  })
  return { id:draft.id, version:draft.version, labels, points,
    ...(change && {changeTurn:change.turnId}),
    ...(request && {mapTurn:request.turnId,proposals:suggestedProofs(draft)}) }
}

export function samePin(a: Confirmed, b?: Confirmed) {
  return !!b && a.latitude === b.latitude && a.longitude === b.longitude && a.placeId === b.placeId &&
    a.resolutionId === b.resolutionId && a.manualTerritoryId === b.manualTerritoryId && (a.note ?? '').trim() === (b.note ?? '').trim()
}

/** A lost response to drafts.points needs no second write if the next
 * revision already contains exactly the complete route we submitted. */
export function acknowledgedRoute(draft:Draft|undefined,op:Journal) {
  if (!draft || draft.market!=='RS' || draft.role!=='NEED' ||
      (draft.stage!=='ASK' && draft.stage!=='READY') ||
      op.kind!=='change' || op.op!=='drafts.points' || op.draftId!==draft.id ||
      op.body.id!==draft.id || op.body.version!==draft.version-1) return false
  const submitted=op.body.points
  return Array.isArray(submitted) && submitted.length>0 && submitted.length===draft.points.length &&
    submitted.length===draft.facts.locations?.length && submitted.every((p,i)=>
      usablePin(p,draft) && usablePin(draft.points[i],draft) &&
      (p.note==null || typeof p.note==='string') && samePin(p,draft.points[i]))
}

/** One versioned mutation for the entire ordered route. A partial selection
 * stays inside the editor until all stops are available. */
export function choosePoint(draft: Draft, current: PointProgress, pin: Confirmed) {
  const { id, version, index } = current
  if (id !== draft.id || version !== draft.version || index == null || !(index in current.points) ||
    !usablePin(pin, draft) || expiredProof(draft,pin.resolutionId) || current.mapTurn!==draft.facts.mapRequest?.turnId ||
    current.changeTurn!==draft.facts.locationChange?.turnId) return
  current=pointProgress(draft,current)
  const points = current.points.map((previous, i) => i === index ? pin : previous)
  // A deliberate confirmation advances to the next unresolved stop even
  // when its street is unknown. The editor still requires a separate pick.
  const remaining=points.findIndex(p=>!p)
  const next: PointProgress = { ...current, points, index:remaining<0 ? undefined : remaining }
  const changed = readyPoints(points) &&
    (draft.points.length !== points.length || points.some((point, i) => !samePin(point, draft.points[i])))
  return { next, save: changed ? points : undefined }
}
