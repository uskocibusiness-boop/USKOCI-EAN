import { accountId } from './logic.ts'
import type { WorkerDraft, WorkProfile } from './models.ts'
import type { Preferences } from '../data/models.ts'
import { placeById, placeName } from '../places/index.ts'
import { separateAreas, territoryName } from '../places/territories.ts'
import type { Language } from '../region/index.ts'

const openStages = new Set(['EMPTY', 'ASK', 'READY', 'REVIEW', 'BLOCK'])

export type WorkPlace = { label: string; art: 'map' | 'pin'; radiusKm?: number }

/** Do not pass private centres, notes or identifiers to the presentation.
 * Named territories have no implied radius. Keep the owner's order. */
export function workPlaces(work: WorkProfile, language: Language): WorkPlace[] {
  if (separateAreas(work.services)) return []
  const places: WorkPlace[] = (work.territories ?? []).map(item => ({
    art: item.kind === 'PLACE' ? 'pin' : 'map', label: territoryName(item, language),
  }))
  for (const area of work.areas) {
    const place = placeById(area.placeId)
    places.push({
      art: 'pin', label: place ? placeName(place, language) : area.name,
      ...(work.radiusKm ? { radiusKm: work.radiusKm } : {}),
    })
  }
  return places
}

/** The account preference controls notifications. Turning them off must
 * never take away access to the list of jobs matching an active profile. */
export function workLinks(work: WorkProfile, preferences: Pick<Preferences, 'tasks' | 'quietFrom' | 'quietUntil'>) {
  const alerts = !preferences.tasks ? 'OFF' : work.active ? 'ON' : 'PAUSED'
  return {
    jobs: work.active ? '/zadaci?forMe=1' : '/zadaci',
    alerts,
    quiet: alerts === 'ON' && preferences.quietFrom && preferences.quietUntil
      ? preferences.quietFrom + '–' + preferences.quietUntil : null,
  } as const
}

// A draft can update only the exact profile revision from which it was created.
// The list is already ordered by updated_at and id, newest first.
export function editableDraft(drafts: readonly WorkerDraft[], profile: WorkProfile | null) {
  // The first turn may have failed. Keep its recovery path, but prefer real progress.
  let empty: WorkerDraft | undefined
  for (const item of drafts) {
    if (item.role !== 'WORKER' || !accountId(item.id) || !openStages.has(item.stage)
      || item.baseProfileVersion !== (profile?.version ?? 0)) continue
    if (item.stage !== 'EMPTY') return item
    empty ??= item
  }
  return empty
}

export function workerRoute(id?: string) {
  if (id === undefined) return '/nova?role=WORKER'
  const draft = accountId(id)
  return draft ? '/nova?role=WORKER&draftId=' + draft : null
}

function sameRevision(a?: WorkProfile | null, b?: WorkProfile | null) {
  return !!a && !!b && a.userId === b.userId && a.version === b.version && a.active === b.active
}

export function samePhotos(a: string[] = [], b: string[] = []) {
  return a.length === b.length && a.every((id, i) => b[i] === id)
}

// The user must see which photos will become public before resuming.
export function sameWork(a?: WorkProfile | null, b?: WorkProfile | null) {
  return sameRevision(a, b) && samePhotos(a?.photoIds, b?.photoIds)
}

export function changedWork(current: WorkProfile | null | undefined, before: WorkProfile,
  receipt: { id: string; version?: number }) {
  if (!current || !sameRevision(current, before) || receipt.id !== before.userId || receipt.version !== before.version + 1)
    return current
  // A portfolio edit does not advance the revision of the AI profile.
  return { ...current, active: !before.active, version: receipt.version }
}
