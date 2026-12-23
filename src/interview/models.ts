import type { MarketCode } from '../region/index.ts'
import type { DraftPhoto } from '../media/photo-decisions.ts'
import type { MapPoint } from '../map/types.ts'
import type { InterviewFacts, InterviewFocus, Role } from '../../supabase/functions/_shared/interview/types.ts'

export type { InterviewFacts, InterviewFocus, Role }
export type TurnState = 'STARTED' | 'SENT' | 'DONE' | 'FAILED'
export type Turn = {
  requestId: string; state: TurnState; text: string; reply: string | null; at: string
  /** Display-only link to the identical failed task attempt, verified by SQL. */
  repeatOf?: string
  /** The verified map itself was the answer. Never permission to save a pin. */
  mapAck?: true
  /** Previous Gemini question shown only after confirming its full route. */
  afterMapReply?: string
  chatMediaIds?: string[]
  /** Present on focused edits recorded by the newer history projection. */
  focus?: InterviewFocus; version?: number; placesChanged?: boolean
}
export type Confirmed = MapPoint & { privateLabel?: string | null; resolutionId?: string; manualTerritoryId?: string; city?: string | null; area?: string | null; placeId: string; note?: string | null; confirmed: true }
export type DraftSummary = {
  id: string
  role: Role
  version: number
  market: MarketCode
  stage: 'EMPTY' | 'ASK' | 'READY' | 'REVIEW' | 'BLOCK' | 'PUBLISHED'
  updatedAt: string
  resultId: string | null
  title?: string | null
}
export type Draft = DraftSummary & {
  /** Local receipt only, replaced with the next full read. */
  failedReceipt?:string
  facts: InterviewFacts
  baseProfileVersion: number | null
  profileChanged?: boolean
  missing: string[]
  points: Confirmed[]
  pointHints: (Confirmed | null)[]
  mediaIds: string[]
  publicMediaIds?: string[]
  photoStates?: DraftPhoto[]
  turns: Turn[]
}
export type PendingTurn = {
  draftId: string
  requestId: string
  version: number
  role: Role
  locationAllowed?: boolean
  offerAddress?: boolean
  inlineLookup?: boolean
  mapAck?: true
  text: string
  chatMediaIds?: string[]
  focus?: InterviewFocus
}
export type Outcome = { id?: string; state: TurnState | 'UNKNOWN'; draft?: Draft; code?: string }

export function mapAnswer(turn:Turn) {
  return turn.state==='DONE' && turn.mapAck===true && turn.placesChanged===true && turn.reply===''
}

/** A previous work conversation is still readable but may no longer update the profile. */
export function outdatedProfile(d?:Draft) {
  return d?.role==='WORKER' && d.stage!=='PUBLISHED' && d.profileChanged===true
}

export function shouldPick(d: Draft) {
  if (d.role === 'WORKER' && d.facts.territoryIds?.length) return false
  return d.facts.services.some(s => s.modes.includes('ON_SITE'))
}

export function stops(d: Draft): string[] {
  if (!shouldPick(d)) return []
  const anchors = d.role === 'WORKER' ? d.facts.areas : d.facts.locations
  return anchors?.length ? anchors : ['']
}

export function selectedPoints(d: Draft): (Confirmed | null)[] {
  return stops(d).map((_,i) => d.points[i] ?? d.pointHints?.[i] ?? null)
}

export function readyPoints(points: (Confirmed | null)[]): points is Confirmed[] {
  return points.length > 0 && points.every(p => !!p && p.confirmed && !!p.placeId &&
    Number.isFinite(p.latitude) && Number.isFinite(p.longitude))
}

// A failed change did not replace the prior proposal. Its approval must be
// deliberate, tied to the exact failed turn, not just to a draft version.
export function unansweredReview(d?:Draft) {
  const last=d?.turns.at(-1)
  // A pin or photo can advance the version without answering the message.
  if (d?.stage==='READY') return d.failedReceipt ?? (last?.state==='FAILED' ? last.requestId : undefined)
}

export function activeTurn(d?: Draft): PendingTurn | undefined {
  const turn = d?.turns.at(-1)
  if (!d || !turn || !['STARTED','SENT'].includes(turn.state)) return
  return { draftId:d.id, requestId:turn.requestId, role:d.role, version:turn.version ?? d.version, text:turn.text,
    ...(turn.chatMediaIds?.length ? { chatMediaIds:turn.chatMediaIds } : {}),
    ...(turn.focus ? { focus:turn.focus } : {}) }
}
