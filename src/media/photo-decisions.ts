import type { PhotoReason, PhotoSubject } from '../../supabase/functions/_shared/moderation/photo-labels.ts'

export type PhotoResult = {
  mediaId: string
  policy: 'photo.1'
  state: 'UNREVIEWED' | 'PENDING' | 'ALLOW' | 'BLOCK' | 'REVIEW' | 'RETRY'
  reason: PhotoReason | null
  subject?: PhotoSubject | null
  description?: string | null
  retryAfter: number | null
}
export type DraftPhoto = PhotoResult & { at: string }
export type Check = { result: PhotoResult; next: number }
export type Checks = Record<string, Check>

export function photoState(x: PhotoResult, at: number): Check {
  const delay = typeof x.retryAfter === 'number' && Number.isFinite(x.retryAfter) ? x.retryAfter : 0
  return { result:x, next:at + Math.min(180, Math.max(0, delay))*1000 }
}

export function canAttach(x?: PhotoResult) {
  return x?.policy === 'photo.1' && x.state === 'ALLOW' && x.reason === 'OK'
}

export function blocked(x?: PhotoResult) {
  return x?.state === 'BLOCK' || x?.state === 'REVIEW'
}

export function photoStep(check: Check | undefined, at: number) {
  const value = check?.result
  if (canAttach(value)) return 'ready'
  if (blocked(value)) return 'blocked'
  if (value?.state === 'PENDING') return 'status'
  if (check && check.next > at) return 'wait'
  return 'review'
}

/** A stored file, an approved file and the user's selection are independent.
 * Always take the intersection, preserving the order in the draft. */
export function chosenPhotos(ids: string[], selected: readonly string[], known: Checks) {
  return [...new Set(ids)].filter(id => selected.includes(id)
    && known[id]?.result.mediaId === id && canAttach(known[id]?.result)).slice(0,6)
}

/** The same payload is used when adding a private file, removing one or
 * changing the explicit public selection. New files default to private. */
export function photoPayload(ids: string[], selected: readonly string[], known: Checks) {
  if (ids.length > 6 || new Set(ids).size !== ids.length || ids.some(id => !id)) throw Error('INVALID_PHOTOS')
  return { mediaIds: [...ids], publicMediaIds: chosenPhotos(ids,selected,known) }
}

/** A status button may look up pending records only. User consent belongs
 * to a single, nonempty batch and is never inferred from its file IDs. */
export function mayCheck(ids: readonly string[], known: Checks, consent: boolean) {
  if (!ids.length || ids.length > 6 || new Set(ids).size !== ids.length || ids.some(id => !id)) return false
  return consent === true || ids.every(id => known[id]?.result.mediaId === id && known[id]?.result.state === 'PENDING')
}

/** Checking the status of an interrupted attempt never authorizes a new review. */
export function selectionPlan(ids: readonly string[], known: Checks, at: number) {
  const work = [...new Set(ids)]
  const review = work.filter(id => photoStep(known[id],at) === 'review')
  const status = work.filter(id => photoStep(known[id],at) === 'status')
  const waiting = work.filter(id => photoStep(known[id],at) === 'wait')
  const retryAt = waiting.length ? Math.min(...waiting.map(id => known[id]!.next)) : 0
  const action = review.length ? 'review' : status.length ? 'status' : waiting.length ? 'wait' : 'save'
  return { action, retryAt, review, status }
}

/** Attach each private photo to its place in the conversation. The same
 * instant is resolved by the server's order and no draft array is mutated. */
export function photoTimeline<T extends { requestId: string; at: string }>(
  turns: T[], ids: string[], photos: DraftPhoto[],
) {
  const dates = new Map(photos.map(p => [p.mediaId,Date.parse(p.at)]))
  const stamp = (value: number | undefined) => value != null && Number.isFinite(value) ? value : Number.MAX_SAFE_INTEGER
  return [
    ...turns.map(turn => ({ kind:'turn' as const, at:stamp(Date.parse(turn.at)), turn })),
    ...ids.map((id,index) => ({ kind:'photo' as const, at:stamp(dates.get(id)), id,index })),
  ].sort((a,b) => a.at-b.at)
}

export type PhotoTransport = {
  check: (id: string) => Promise<PhotoResult>
  status: (ids: string[]) => Promise<PhotoResult[]>
  active: () => boolean
}

function matched(row: PhotoResult | undefined, id: string): PhotoResult {
  if (!row || row.mediaId !== id || row.policy !== 'photo.1') throw Error('PHOTO_MISMATCH')
  return row
}

// Called only on a deliberate tap after explaining the external review.
// An uncertain outcome can only trigger a status lookup. Nothing here
// silently resubmits bytes on network loss or app resume.
export async function reviewSelection(
  ids: string[], known: Checks, transport: PhotoTransport, record: (item: Check) => void,
) {
  const work = [...new Set(ids)]
  if (!work.length || work.length > 6) throw Error('INVALID_PHOTOS')
  const { status: pending, review: queue } = selectionPlan(work, known, Date.now())
  const state = {...known}
  function receive(result: PhotoResult) {
    if (!transport.active()) return
    const value = photoState(result, Date.now())
    state[result.mediaId] = value
    record(value)
  }
  async function statuses(targets: string[]) {
    if (!transport.active() || !targets.length) return
    const received = await transport.status(targets)
    if (received.length !== targets.length) throw Error('INVALID_PHOTOS')
    const rows = targets.map((id,i) => matched(received[i],id))
    rows.forEach(receive)
  }
  await statuses(pending)
  async function worker() {
    while (queue.length && transport.active()) {
      const id = queue.shift()!
      // An interrupted foreground attempt still needs a status lookup
      // on return. Mark only requests that actually entered the queue.
      receive({mediaId:id,policy:'photo.1',state:'PENDING',reason:null,retryAfter:2})
      try {
        const answer = matched(await transport.check(id),id)
        receive(answer)
      } catch {
        if (!transport.active()) return
        await statuses([id])
        if (state[id]?.result.state === 'UNREVIEWED') throw Error('INTERRUPTED')
      }
    }
  }
  const complete = await Promise.allSettled([worker(),worker()])
  if (complete.some(x=>x.status==='rejected')) throw Error('INTERRUPTED')
  return state
}
