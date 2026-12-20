import { isMarketCode, marketCodes, markets, type MarketCode } from './markets.ts'

/**
 * Normalize a phone input for authentication. The local context is the prefix
 * explicitly selected in the phone field. It is independent of the job market.
 * This only checks the shape of a number, never line ownership or reachability.
 */
export function normalizePhone(text: string, localMarket?: MarketCode | null): string | null {
  if (text.length > 48 || /[\r\n\t]/.test(text)) return null
  let input = text.trim().replace(/[\u00a0\u202f]/g, ' ')
  if (!/^\+?(?:\d|\(\d+\))(?:[ .-]?(?:\d|\(\d+\)))*$/.test(input)) return null
  if (input.startsWith('00')) input = '+' + input.slice(2).trimStart()
  const digits = input.replace(/[ ().-]/g, '')

  if (digits.startsWith('+')) {
    if (!/^\+[1-9][0-9]{7,14}$/.test(digits)) return null
    const local = marketCodes.find(code => digits.startsWith(markets[code].phonePrefix))
    if (!local) return digits
    const prefix = markets[local].phonePrefix
    const national = digits.slice(prefix.length).replace(/^0/, '')
    return nationalNumber(national, local)
  }
  if (!isMarketCode(localMarket)) return null
  return nationalNumber(digits.replace(/^0/, ''), localMarket)
}

function nationalNumber(national: string, market: MarketCode): string | null {
  // Ordinary national subscriber numbers only. Short services are not sign-in numbers.
  return /^[1-9][0-9]{6,8}$/.test(national) ? markets[market].phonePrefix + national : null
}
