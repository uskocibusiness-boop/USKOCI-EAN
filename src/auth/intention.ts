import { vault } from '@/data/client'
import type { Intent, MarketPolicy } from '@/data/models'
import type { Language, MarketCode } from '@/region'

export type PendingRegistration = {
  email: string
  name: string
  market: MarketCode
  language: Language
  termsVersion: string
  privacyVersion: string
  adult: true
  agreed: true
  intent: Intent | null
  at: number
}

const key = 'pending-registration'
const normalize = (email: string) => email.trim().toLowerCase()

export const clearRegistration = () => vault.removeItem(key)
export const saveRegistration = (data: PendingRegistration) => vault.setItem(key, JSON.stringify(data))
export async function readRegistration(email?: string): Promise<PendingRegistration | null> {
  const value = await vault.getItem(key)
  if (!value) return null
  const data = JSON.parse(value) as PendingRegistration
  if (Date.now() > data.at + 24 * 3600_000 || (email && normalize(data.email) !== normalize(email))) {
    await clearRegistration()
    return null
  }
  return data
}

export function sameDocuments(pending: PendingRegistration, markets: MarketPolicy[]) {
  return markets.some(m => m.id === pending.market && m.termsVersion === pending.termsVersion
    && m.privacyVersion === pending.privacyVersion)
}
