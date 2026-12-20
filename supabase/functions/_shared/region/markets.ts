/** Supported formats. Availability and permission to work come from the server. */
export const marketCodes = ['RS', 'BA', 'HR', 'SI', 'ME', 'MK', 'AL'] as const
export type MarketCode = (typeof marketCodes)[number]

export const languages = ['sr-Latn', 'sr-Cyrl', 'bs', 'hr', 'sl', 'mk', 'sq', 'en'] as const
export type Language = (typeof languages)[number]

export const languageNames = {
  'sr-Latn': 'Srpski (latinica)',
  'sr-Cyrl': 'Српски (ћирилица)',
  bs: 'Bosanski',
  hr: 'Hrvatski',
  sl: 'Slovenščina',
  mk: 'Македонски',
  sq: 'Shqip',
  en: 'English',
} as const satisfies Record<Language, string>

export const localeTags = {
  'sr-Latn': 'sr-Latn-RS',
  'sr-Cyrl': 'sr-Cyrl-RS',
  bs: 'bs-Latn-BA',
  hr: 'hr-HR',
  sl: 'sl-SI',
  mk: 'mk-MK',
  sq: 'sq-AL',
  en: 'en-GB',
} as const satisfies Record<Language, string>

export const currencyCodes = ['RSD', 'BAM', 'EUR', 'MKD', 'ALL'] as const
export type CurrencyCode = (typeof currencyCodes)[number]

type Market = {
  readonly currency: CurrencyCode
  readonly timeZone: string
  readonly defaultLanguage: Language
  readonly phonePrefix: `+${number}`
}

export const markets = {
  RS: { currency: 'RSD', timeZone: 'Europe/Belgrade', defaultLanguage: 'sr-Latn', phonePrefix: '+381' },
  BA: { currency: 'BAM', timeZone: 'Europe/Sarajevo', defaultLanguage: 'bs', phonePrefix: '+387' },
  HR: { currency: 'EUR', timeZone: 'Europe/Zagreb', defaultLanguage: 'hr', phonePrefix: '+385' },
  SI: { currency: 'EUR', timeZone: 'Europe/Ljubljana', defaultLanguage: 'sl', phonePrefix: '+386' },
  ME: { currency: 'EUR', timeZone: 'Europe/Podgorica', defaultLanguage: 'sr-Latn', phonePrefix: '+382' },
  MK: { currency: 'MKD', timeZone: 'Europe/Skopje', defaultLanguage: 'mk', phonePrefix: '+389' },
  AL: { currency: 'ALL', timeZone: 'Europe/Tirane', defaultLanguage: 'sq', phonePrefix: '+355' },
} as const satisfies Record<MarketCode, Market>

export function isMarketCode(value: unknown): value is MarketCode {
  return (marketCodes as readonly unknown[]).includes(value)
}

export function isLanguage(value: unknown): value is Language {
  return (languages as readonly unknown[]).includes(value)
}

export function isCurrencyCode(value: unknown): value is CurrencyCode {
  return (currencyCodes as readonly unknown[]).includes(value)
}

/** Never silently move a saved job to another country after a policy change. */
export function selectMarket(available: readonly MarketCode[], selected?: MarketCode | null): MarketCode | null {
  const choices = new Set(available.filter(isMarketCode))
  if (selected != null) return choices.has(selected) ? selected : null
  return choices.size === 1 ? choices.values().next().value ?? null : null
}

/** Android locale tags may contain a script, territory and Unicode extensions. */
export function selectLanguage(
  deviceLanguages: readonly string[],
  explicit?: Language | null,
  fallback: Language = 'sr-Latn',
): Language {
  if (isLanguage(explicit)) return explicit
  for (const tag of deviceLanguages) {
    const [base, script] = tag.trim().toLowerCase().split(/[-_]/)
    if (base === 'sr') {
      if (script === 'cyrl') return 'sr-Cyrl'
      if (!script || script.length !== 4 || script === 'latn') return 'sr-Latn'
    } else if (isLanguage(base)) {
      if (script?.length === 4 && script !== (base === 'mk' ? 'cyrl' : 'latn')) continue
      return base
    }
  }
  return fallback
}
