import { accountId } from './logic.ts'
import type { WorkerDraft, WorkProfile } from './models.ts'

const openStages = new Set(['EMPTY', 'ASK', 'READY', 'REVIEW', 'BLOCK'])

// A draft can update only the exact profile revision from which it was created.
// The list is already ordered by updated_at and id, newest first.
export function editableDraft(drafts: readonly WorkerDraft[], profile: WorkProfile | null) {
  return drafts.find(item => item.role === 'WORKER' && !!accountId(item.id) && openStages.has(item.stage)
    && item.baseProfileVersion === (profile?.version ?? 0))
}

export function workerRoute(id?: string) {
  if (id === undefined) return '/nova?role=WORKER'
  const draft = accountId(id)
  return draft ? '/nova?role=WORKER&draftId=' + draft : null
}

export function sameWork(a?: WorkProfile | null, b?: WorkProfile | null) {
  return !!a && !!b && a.userId === b.userId && a.version === b.version && a.active === b.active
}

export function changedWork(current: WorkProfile | null | undefined, before: WorkProfile,
  receipt: { id: string; version?: number }) {
  if (!sameWork(current, before) || receipt.id !== before.userId || receipt.version !== before.version + 1)
    return current
  return { ...before, active: !before.active, version: receipt.version }
}
