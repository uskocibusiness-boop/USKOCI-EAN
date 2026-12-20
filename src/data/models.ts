import type { CurrencyCode, Language, MarketCode } from '@/region'

export type MarketPolicy = {
  id: MarketCode
  currency: CurrencyCode
  zone: string
  state: 'TRIAL' | 'LIVE'
  businessEnabled: boolean
  termsVersion: string
  privacyVersion: string
}
export type Preferences = {
  messages: boolean
  tasks: boolean
  agreements: boolean
  reminders: boolean
  quietFrom: string | null
  quietUntil: string | null
}
export type Profile = {
  id: string
  market: MarketCode
  language: Language
  name: string
  avatarId: string | null
  status: 'ACTIVE' | 'CLOSING' | 'SUSPENDED' | 'REMOVED'
  version: number
  createdAt: string
}
export type Account = {
  userId: string
  ready: boolean
  profile: Profile | null
  markets: MarketPolicy[]
  preferences: Preferences | null
  revision: number
}
export type ActiveAccount = Account & { ready: true; profile: Profile; preferences: Preferences }
export type Receipt = { id: string; version?: number }
export type Intent = 'NEED' | 'WORKER'
