import type { Preferences } from '../data/models.ts'
import { isMarketCode } from '../region/index.ts'
import type { WorkProfile } from './models.ts'

export function accountId(raw: unknown) {
  return typeof raw === 'string' && /^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i.test(raw)
    ? raw.toLowerCase() : null
}

// Expose only the agreed public locality and shipping markets, never a
// contact, precise point, note or an arbitrary nested object from a draft.
export function serviceHandoff({ modes, handoff }: WorkProfile['services'][number]) {
  if (!modes.includes('REMOTE') || handoff?.required !== true) return
  const local = handoff.localExchange
  const city = typeof local?.city === 'string' ? local.city.trim() : ''
  const localExchange = local && isMarketCode(local.countryCode) &&
    /^[\p{L}][\p{L}\p{M} ,’'()–-]{1,95}$/u.test(city) ? { countryCode: local.countryCode, city } : undefined
  const shippingCountries = Array.isArray(handoff.shippingCountries)
    ? [...new Set(handoff.shippingCountries.filter(isMarketCode))] : []
  if (!localExchange && !shippingCountries.length) return
  return { required: true, ...(localExchange && { localExchange }),
    ...(shippingCountries.length > 0 && { shippingCountries }) }
}

// A self-preview gets the owner's richer payload. Keep exactly the same fields that a visitor may see.
export function visibleWork(work: WorkProfile | null): WorkProfile | null {
  if (!work?.active) return null
  return {
    userId: work.userId, active: work.active, version: work.version,
    services: work.services.map(service => {
      const { id, modes, capacity, label } = service
      const handoff = serviceHandoff(service)
      return { id, modes, capacity, label, ...(handoff && { handoff }) }
    }),
    areas: work.areas.map(({ placeId, name }) => ({ placeId, name })),
    ...(work.territories?.length ? { territories: work.territories.map(({ id, name, kind }) => ({ id, name, kind })) } : {}),
    radiusKm: work.radiusKm, bio: work.bio,
  }
}

export function displayName(raw: string): string | null {
  const value = raw.trim().replace(/\s+/gu, ' ')
  const size = Array.from(value).length
  return size >= 2 && size <= 60 && /[a-zA-ZÀ-žА-яЂ-џ]/u.test(value) &&
    !/[\d@:/<>{}\[\]#\u0000-\u001f\u007f]/u.test(value) ? value : null
}

export function clockText(raw: string) {
  const digits = raw.replace(/\D/g, '').slice(0, 4)
  return digits.length < 3 ? digits : digits.slice(0, 2) + ':' + digits.slice(2)
}

const time = /^(?:[01]\d|2[0-3]):[0-5]\d$/

export function validPreferences(p: Preferences): boolean {
  if (p.quietFrom === null && p.quietUntil === null) return true
  return p.quietFrom !== null && p.quietUntil !== null &&
    time.test(p.quietFrom) && time.test(p.quietUntil) && p.quietFrom !== p.quietUntil
}

export function samePreferences(a: Preferences, b: Preferences) {
  return a.messages === b.messages && a.tasks === b.tasks && a.agreements === b.agreements &&
    a.reminders === b.reminders && a.quietFrom === b.quietFrom && a.quietUntil === b.quietUntil
}
