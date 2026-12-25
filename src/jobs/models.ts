import type { Question } from '../questions/model.ts'
import type { Person } from '../account/models.ts'
import type { CurrencyCode, MarketCode } from '../region/index.ts'
import type { MapPoint } from '../map/types.ts'
import type { ServicePlan } from '../../supabase/functions/_shared/interview/types.ts'

export type Capacity = 'PRIVATE' | 'BUSINESS'
export type JobState = 'OPEN' | 'CLOSED' | 'CANCELLED' | 'FILLED' | 'FINISHED' | 'EXPIRED'
export type ApplicationState = 'PENDING' | 'SELECTED' | 'DECLINED' | 'WITHDRAWN' | 'EXPIRED'
export type SelectionStatus = 'ELIGIBLE' | 'UNAVAILABLE' | 'TASK_CANCELLED' | 'FILLED' |
  'NOT_ENOUGH_PLACES' | 'CLOSED' | 'EXPIRED' | 'ENDED'
export type AgreementState = 'ACTIVE' | 'AWAITING' | 'PROBLEM' | 'CANCEL_PENDING' | 'CANCELLED' | 'DONE'
export type Basis = 'TOTAL' | 'PER_PERSON' | 'HOURLY'

export type JobPlace = MapPoint & { placeId: string; name: string; city?: string; area?: string | null }
export type ExactJobPlace = JobPlace & { privateLabel?: string | null; note?: string | null }
export type JobTime = {
  zone: string
  timeKind: 'FLEXIBLE' | 'FIXED_WINDOW'
  startsAt: string | null
  endsAt: string | null
  durationMinutes: number | null
}
export type Price = { amount: number | null; basis: Basis | null; currency: CurrencyCode }
export type JobCardData = JobTime & Price & {
  id: string
  version: number
  mine: boolean
  restricted?: boolean
  owner: Person
  title: string
  market: MarketCode
  mode: 'ON_SITE' | 'REMOTE'
  places: JobPlace[]
  people: number
  free: number
  priceMode: 'MY_PRICE' | 'OFFERS'
  publishedAt: string
  closesAt: string | null
  state: JobState
  pending: number | null
  pendingApplicants?: { initial: string | null; avatarId: string | null }[]
  applied: ApplicationState | null
  meters?: number | null
}

export type Job = JobCardData & {
  description: string
  mediaIds: string[]
  handoff: ServicePlan['handoff'] | null
  service: { id: string; label: string }
  exactPlaces: ExactJobPlace[] | null
  slotPrices: number[] | null
  minimumPrices: number[] | null
  capacities: Capacity[]
  capacityHint?: Capacity | null
  workActive: boolean
  agreementId: string | null
  agreementCount: number | null
  applicationId: string | null
  calendarConflict: boolean
  calendarConflictDate?: string
  hasGroup?: boolean
  questions?: Question[]
}

export type Application = {
  id: string
  version: number
  taskId: string
  taskVersion: number
  mine: boolean
  worker: Person | null
  blocked: boolean
  capacity: Capacity
  covers: number
  amount: number
  minimum: number
  selectionAmount: number | null
  basis: 'TOTAL' | 'HOURLY'
  currency: CurrencyCode
  note: string | null
  state: ApplicationState
  selectionStatus?: SelectionStatus
  appliedAt: string
  updatedAt: string
  agreementId: string | null
  agreementState: AgreementState | null
  task: JobCardData | null
  suggestedService?: string
}
