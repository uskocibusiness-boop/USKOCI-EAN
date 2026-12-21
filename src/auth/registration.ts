import { vault } from '@/data/client'
import type { MarketPolicy } from '@/data/models'
import { isLanguage, isMarketCode, type Language, type MarketCode } from '@/region'
import { canAccept, type NoticeProof } from './document-policy.ts'

export type PendingRegistration = {
  email: string
  name: string
  market: MarketCode
  language: Language
  termsVersion: string
  privacyVersion: string
  adult: true
  agreed: true
  proof?: NoticeProof
  previewKey?: string
  at: number
}

const key = 'pending-registration'
const normalize = (email: string) => email.trim().toLowerCase()

export const clearRegistration = () => vault.removeItem(key)
// A restricted profile also belongs to a completed signup. Keep the saved
// confirmation while the first profile is still loading or being created.
export async function clearAfterActivation(owner: string, accountId?: string, profileId?: string) {
  if (owner && owner === accountId && owner === profileId) await clearRegistration()
}
export const saveRegistration = (data: PendingRegistration) => vault.setItem(key, JSON.stringify(data))
export async function readRegistration(email?: string): Promise<PendingRegistration | null> {
  const value = await vault.getItem(key)
  if (!value) return null
  const data = JSON.parse(value) as PendingRegistration
  if (!data || typeof data.email !== 'string' || typeof data.name !== 'string' ||
      !isMarketCode(data.market) || !isLanguage(data.language) || data.adult !== true || data.agreed !== true ||
      !Number.isFinite(data.at) || data.at > Date.now() || Date.now() > data.at + 24 * 3600_000 ||
      (email && normalize(data.email) !== normalize(email))) {
    await clearRegistration()
    return null
  }
  return data
}

export function sameDocuments(pending: PendingRegistration, markets: MarketPolicy[], language:Language) {
  return pending.language===language && markets.some(m => m.id === pending.market && m.termsVersion === pending.termsVersion
    && m.privacyVersion === pending.privacyVersion && canAccept(m,language,pending.proof,pending.previewKey))
}
