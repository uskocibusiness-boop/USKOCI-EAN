import { isCurrencyCode, type CurrencyCode, type Language } from './markets.ts'

/** All five supported currencies have two decimal places. No floating point amounts cross this boundary. */
export type Money = Readonly<{ minor: number; currency: CurrencyCode }>

export const MAX_PRICE_MINOR = 99_999_999_999
export const MAX_PEOPLE = 50

/** Total budgets need at least one minor unit for each promised place. */
export function isPriceMinor(minor: unknown, people = 1): minor is number {
  return typeof minor === 'number' && Number.isSafeInteger(minor) && minor >= people && minor <= MAX_PRICE_MINOR
    && Number.isInteger(people) && people >= 1 && people <= MAX_PEOPLE
}

const symbols: Record<CurrencyCode, string> = {
  RSD: 'RSD',
  BAM: 'KM',
  EUR: '€',
  MKD: 'MKD',
  ALL: 'ALL',
}

const groupSeparator = (language: Language) =>
  language === 'en' ? ',' : language === 'sq' ? '\u00a0' : '.'

function checked(minor: number, currency: CurrencyCode): Money {
  if (!isCurrencyCode(currency) || !Number.isSafeInteger(minor) || minor < 0) {
    throw new RangeError('Invalid monetary amount or currency')
  }
  return { minor, currency }
}

/** Parse a localized amount field. A pasted symbol/code must agree with the selected currency. */
export function parseMoney(text: string, currency: CurrencyCode, language: Language): Money | null {
  if (!isCurrencyCode(currency) || text.length > 64 || /[\r\n\t]/.test(text)) return null
  let input = text.trim().replace(/[\u00a0\u202f]/g, ' ')
  for (const symbol of [currency, symbols[currency]]) {
    if (input.endsWith(symbol)) {
      input = input.slice(0, -symbol.length).trimEnd()
      break
    }
    if (input.startsWith(symbol)) {
      input = input.slice(symbol.length).trimStart()
      break
    }
  }

  const [whole = '', fraction = '', extra] = input.split(language === 'en' ? '.' : ',')
  if (extra !== undefined || (whole !== input && !/^[0-9]{1,2}$/.test(fraction))) return null
  const separator = whole.includes(' ') ? ' ' : groupSeparator(language)
  const groups = whole.split(separator)
  if (groups.length === 1) {
    if (!/^[0-9]+$/.test(whole)) return null
  } else {
    if (!/^[1-9][0-9]{0,2}$/.test(groups[0] ?? '') || groups.slice(1).some(g => !/^[0-9]{3}$/.test(g))) return null
  }
  const minor = Number(groups.join('') + fraction.padEnd(2, '0'))
  return isPriceMinor(minor) ? { minor, currency } : null
}

/** Localized numeric part for an input whose currency is displayed separately. */
export function formatAmount(money: Money, language: Language): string {
  const { minor } = checked(money.minor, money.currency)
  const whole = String(Math.floor(minor / 100)).replace(/\B(?=(\d{3})+(?!\d))/g, groupSeparator(language))
  const remainder = minor % 100
  if (!remainder) return whole
  return whole + (language === 'en' ? '.' : ',') + String(remainder).padStart(2, '0')
}

export function formatMoney(money: Money, language: Language, display: 'symbol' | 'code' = 'symbol'): string {
  const amount = formatAmount(money, language)
  const unit = display === 'code' ? money.currency : symbols[money.currency]
  return language === 'en' && unit === '€' ? `€${amount}` : `${amount} ${unit}`
}

/** Apply to a per-person price or rate. An hourly result is still a rate, not earnings. */
export function multiplyMoney(money: Money, count: number): Money {
  checked(money.minor, money.currency)
  if (!Number.isSafeInteger(count) || count < 1) throw new RangeError('Expected a positive integer count')
  return checked(money.minor * count, money.currency)
}

/** Distribute indivisible minor units once, in stable slot order. Never round separate applications. */
export function splitMoney(money: Money, people: number): readonly Money[] {
  const { minor, currency } = checked(money.minor, money.currency)
  if (!isPriceMinor(minor, people)) throw new RangeError('Invalid total budget or task group size')
  const remainder = minor % people
  const share = (minor - remainder) / people
  return Array.from({ length: people }, (_, slot) => ({
    minor: share + (slot < remainder ? 1 : 0),
    currency,
  }))
}

/** One total per original currency, in first-seen order. No implicit exchange. */
export function totalsByCurrency(amounts: readonly Money[]): readonly Money[] {
  const totals = new Map<CurrencyCode, Money>()
  for (const amount of amounts) {
    const { minor, currency } = checked(amount.minor, amount.currency)
    const previous = totals.get(currency)?.minor ?? 0
    totals.set(currency, checked(previous + minor, currency))
  }
  return [...totals.values()]
}
