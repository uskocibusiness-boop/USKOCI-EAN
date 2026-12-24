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
  resentAt?: number
}

// A resend from the login screen has no signup choices to restore.
type PendingMail = PendingRegistration | { email: string; at: number; confirmOnly: true }

const key = 'pending-registration'
const normalize = (email: string) => email.trim().toLowerCase()
const recent = (sent: number, now: number) => sent <= now && now - sent < 600_000

export const clearRegistration = () => vault.removeItem(key)
// A restricted profile also belongs to a completed signup. Keep the saved
// confirmation while the first profile is still loading or being created.
export async function clearAfterActivation(owner: string, accountId?: string, profileId?: string) {
  if (owner && owner === accountId && owner === profileId) await clearRegistration()
}
export const saveRegistration = (data: PendingRegistration) => vault.setItem(key, JSON.stringify(data))
async function readPending(email?: string): Promise<PendingMail | null> {
  const value = await vault.getItem(key)
  if (!value) return null
  let data: PendingMail | undefined
  try { data = JSON.parse(value) } catch { /* discard an unreadable entry */ }
  const now = Date.now()
  if (data && typeof data.email === 'string' && normalize(data.email) &&
      (!email || normalize(data.email) === normalize(email)) && Number.isSafeInteger(data.at) && data.at <= now) {
    if ('confirmOnly' in data) {
      if (data.confirmOnly === true && recent(data.at, now)) return data
    } else if (typeof data.name === 'string' && isMarketCode(data.market) && isLanguage(data.language) &&
        data.adult === true && data.agreed === true) {
      if (now - data.at < 24 * 3600_000) return data
      // The last mail can still be valid when the original signup expires.
      if (typeof data.resentAt === 'number' && Number.isSafeInteger(data.resentAt) && recent(data.resentAt, now)) {
        const mail = { email: data.email, at: data.resentAt, confirmOnly: true } as const
        await vault.setItem(key, JSON.stringify(mail))
        return mail
      }
    }
  }
  await clearRegistration()
  return null
}

export async function readRegistration(email?: string): Promise<PendingRegistration | null> {
  const data = await readPending(email)
  if (!data || !('confirmOnly' in data)) return data
  // An authenticated owner has already completed this mail step. Leaving
  // setup and signing out must not reveal the address at the next launch.
  if (email) await clearRegistration()
  return null
}

export async function rememberResend(email: string, at: number) {
  const pending = await readPending(email)
  // A fresh code must not extend the lifetime of the original consent.
  const data: PendingMail = pending && !('confirmOnly' in pending)
    ? { ...pending, resentAt: at } : { email, at, confirmOnly: true }
  await vault.setItem(key, JSON.stringify(data))
}

export async function readConfirmation() {
  const data = await readPending()
  if (!data) return null
  const sentAt = 'resentAt' in data && typeof data.resentAt === 'number' &&
    data.resentAt >= data.at && data.resentAt <= Date.now() ? data.resentAt : data.at
  return { email: data.email, sentAt }
}

export function sameDocuments(pending: PendingRegistration, markets: MarketPolicy[], language:Language) {
  return pending.language===language && markets.some(m => m.id === pending.market && m.termsVersion === pending.termsVersion
    && m.privacyVersion === pending.privacyVersion && canAccept(m,language,pending.proof,pending.previewKey))
}
