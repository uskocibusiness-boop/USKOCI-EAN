import type { Capacity } from '../jobs/models.ts'
import type { Translator } from '../i18n/index.tsx'

export type DeclaredService = {capacity?: unknown}

export function knownCapacity(value: unknown): value is Capacity {
  return value === 'PRIVATE' || value === 'BUSINESS'
}

export function capacityConfirmed(services: readonly DeclaredService[]): boolean {
  return services.length > 0 && services.every(service => knownCapacity(service.capacity))
}

export function capacityLabel(value: unknown, t: Translator, own = false) {
  if (value === 'BUSINESS') return t('Trgovac')
  if (value === 'PRIVATE') return own ? t('Privatno') : t('Privatno (nije trgovac)')
  return t('Svojstvo nije potvrđeno')
}

export function capacityStatement(services: readonly DeclaredService[], t: Translator) {
  if (!capacityConfirmed(services)) return t('U razgovoru navedite koje usluge nudite kao trgovac, a koje privatno.')
  if (services.every(s => s.capacity === 'BUSINESS')) return t('Aktivacijom potvrđujete da ove usluge nudite kao trgovac.')
  if (services.every(s => s.capacity === 'PRIVATE')) return t('Aktivacijom potvrđujete da ove usluge nudite van poslovne ili druge komercijalne delatnosti.')
  return t('Aktivacijom potvrđujete svojstvo navedeno uz svaku uslugu.')
}
