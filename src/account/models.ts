import type { WorkTerritory } from '../places/territories.ts'
import type { CurrencyCode, Language, MarketCode } from '../region/index.ts'
import type { ServicePlan } from '../../supabase/functions/_shared/interview/types.ts'

export type Person = {
  id: string
  name: string | null
  avatarId: string | null
  rating: number | null
  reviews: number
}

export type WorkProfile = {
  userId: string
  active: boolean
  version: number
  bio: string | null
  photoIds?: string[]
  radiusKm: number | null
  services: {
    id: string
    label: string
    modes: ('ON_SITE' | 'REMOTE')[]
    capacity: 'BUSINESS' | 'PRIVATE'
    handoff?: ServicePlan['handoff']
    territoryIds?: string[]
    areas?: string[]
  }[]
  territoryIds?: string[]
  territories?: WorkTerritory[]
  excludedServiceIds?: string[]
  areas: { placeId: string; name: string; latitude?: number; longitude?: number }[]
}

export type PersonView = {
  person: Person
  completed: number
  // The public profile and the owner's preview use the same projection.
  work: Pick<WorkProfile,'active'|'bio'|'photoIds'> | null
  ratings: {
    id: string
    score: number
    comment: string | null
    author: Person
    date: string
    asWorker: boolean
  }[]
}

export type WorkerDraft = {
  id: string
  role: 'WORKER'
  baseProfileVersion: number
  stage: 'EMPTY' | 'ASK' | 'READY' | 'REVIEW' | 'BLOCK'
  updatedAt: string
}

export type BlockedPerson = { id: string; name: string | null; since: string }
export type AccountSession = { current: boolean; startedAt: string; lastSeen: string }
export type Acceptance = {
  market: MarketCode; language: Language; termsVersion: string; privacyVersion: string; agreedAt: string
  confirmedAdult?: boolean; termsAccepted?: boolean; privacyNotifiedAt?: string; termsHash?: string; privacyHash?: string
}

export type Earning = {
  id: string; title: string; createdAt: string; doneAt: string | null
  currency: CurrencyCode; amount: number; basis: 'TOTAL' | 'HOURLY'; covers: number
}

export type Earnings = {
  items: Earning[]
  totals: { currency: CurrencyCode; minor: number; count: number; hourlyCount: number }[]
}
