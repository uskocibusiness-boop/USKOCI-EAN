import { accountId } from '../account/logic.ts'
import type { AgreementDetail } from '../agreements/models.ts'
import type { AgreementState } from '../jobs/models.ts'
import type { CurrencyCode } from '../region/index.ts'

export type Entry = {
  id: string
  version: number
  date: string
  note: string | null
  startsAt: string | null
  endsAt: string | null
  remindAt: string | null
  processedAt: string | null
  notifiedAt: string | null
}

export type Scheduled = {
  id: string
  version: number
  state: AgreementState
  owner: boolean
  restricted: boolean
  title: string
  person: string | null
  avatarId: string | null
  placeId: string | null
  placeName: string | null
  mode: 'ON_SITE' | 'REMOTE'
  amount: number
  basis: 'HOURLY' | 'TOTAL'
  currency: CurrencyCode
  covers: number
  zone: string
  startsAt: string | null
  endsAt: string | null
  flexibleDate: string | null
  entry: Entry | null
}

export type Scope = 'DAY' | 'FLEXIBLE' | 'ACTIVE'
export type ScheduleRow = Scheduled & { cursor: string }
export type ScheduleDays = {
  days: Record<string, { fixed: number; personal: number; owner: number; worker: number }>
  flexible: number
}

export function canEdit(item: Scheduled) {
  return item.state !== 'DONE' && item.state !== 'CANCELLED'
}

export function sameRevision(a: Scheduled, b: Scheduled) {
  return a.id === b.id && a.version === b.version && a.state === b.state && a.zone === b.zone
    && a.entry?.id === b.entry?.id && a.entry?.version === b.entry?.version
}

// An agreement ID is not the ID of its private conversation. Use only the
// application returned by a permitted read of this exact agreement.
export function privateThread(item: Scheduled,
  detail: Pick<AgreementDetail, 'id' | 'restricted' | 'owner' | 'applicationId'>, visible: readonly Scheduled[]) {
  if (item.restricted || !item.person || item.id !== detail?.id || detail.restricted !== false || item.owner !== detail.owner) return
  // The list can change while a conversation is being resolved.
  const current = visible.find(row => row.id === item.id)
  if (!current || current.restricted || !current.person || current.owner !== item.owner || current.version !== item.version) return
  const thread = accountId(detail.applicationId)
  if (thread) return '/razgovor/' + thread
}
