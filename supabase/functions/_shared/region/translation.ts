import { isLanguage, type Language, type MarketCode } from './markets.ts'

type Localizations = Readonly<Partial<Record<Exclude<Language, 'sr-Latn'>, string>>>
export type TranslationCatalog = Readonly<Record<string, Localizations>>

type Fields<Text extends string> = Text extends `${string}{${infer Name}}${infer Rest}`
  ? Name | Fields<Rest>
  : never

type Arguments<Text extends string> = [Fields<Text>] extends [never]
  ? []
  : [values: Readonly<Record<Fields<Text>, string | number>>]

const placeholder = /\{([a-zA-Z][a-zA-Z0-9_]*)\}/g

function signature(text: string): string {
  const names = new Set<string>()
  const remainder = text.replace(placeholder, (_, name: string) => {
    names.add(name)
    return ''
  })
  if (!text.trim() || /[{}]/.test(remainder)) throw new TypeError('Invalid localized template')
  return [...names].sort().join(',')
}

/**
 * Each feature owns a catalog. The Serbian Latin source text is its typed key.
 * Missing translations visibly fall back to that source and are enumerable for release checks.
 */
export function createTranslator<const Catalog extends TranslationCatalog>(catalog: Catalog) {
  type Key = Extract<keyof Catalog, string>
  const entries = new Map<Key, Localizations>()
  for (const key of Object.keys(catalog) as Key[]) {
    const fields = signature(key)
    const values = catalog[key]
    if (!values) throw new TypeError('Missing translations object')
    for (const [language, text] of Object.entries(values)) {
      if (!isLanguage(language) || language === 'sr-Latn' || typeof text !== 'string' || signature(text) !== fields) {
        throw new TypeError(`Invalid ${language} translation for “${key}”`)
      }
    }
    entries.set(key, { ...values })
  }

  function translate<Text extends Key>(language: Language, key: Text, ...args: Arguments<Text>): string {
    const entry = entries.get(key)
    if (!entry) throw new TypeError('Unknown translation key')
    const template = language === 'sr-Latn' ? key : entry[language] ?? key
    const values: Readonly<Record<string, string | number>> | undefined = args[0]
    return template.replace(placeholder, (_, name: string) => {
      if (!values || !Object.prototype.hasOwnProperty.call(values, name)) {
        throw new TypeError(`Missing translation value for ${name}`)
      }
      return String(values[name])
    })
  }

  function missing(language: Language): readonly Key[] {
    if (language === 'sr-Latn') return []
    return [...entries].filter(([, values]) => values[language] === undefined).map(([key]) => key)
  }

  return Object.assign(translate, { missing })
}

const names = {
  RS: 'Srbija',
  BA: 'Bosna i Hercegovina',
  HR: 'Hrvatska',
  SI: 'Slovenija',
  ME: 'Crna Gora',
  MK: 'Severna Makedonija',
  AL: 'Albanija',
} as const satisfies Record<MarketCode, string>

export const t = createTranslator({
  Srbija: {
    'sr-Cyrl': 'Србија', bs: 'Srbija', hr: 'Srbija', sl: 'Srbija', mk: 'Србија', sq: 'Serbia', en: 'Serbia',
  },
  'Bosna i Hercegovina': {
    'sr-Cyrl': 'Босна и Херцеговина', bs: 'Bosna i Hercegovina', hr: 'Bosna i Hercegovina',
    sl: 'Bosna in Hercegovina', mk: 'Босна и Херцеговина', sq: 'Bosnja dhe Hercegovina', en: 'Bosnia and Herzegovina',
  },
  Hrvatska: {
    'sr-Cyrl': 'Хрватска', bs: 'Hrvatska', hr: 'Hrvatska', sl: 'Hrvaška', mk: 'Хрватска', sq: 'Kroacia', en: 'Croatia',
  },
  Slovenija: {
    'sr-Cyrl': 'Словенија', bs: 'Slovenija', hr: 'Slovenija', sl: 'Slovenija', mk: 'Словенија', sq: 'Sllovenia', en: 'Slovenia',
  },
  'Crna Gora': {
    'sr-Cyrl': 'Црна Гора', bs: 'Crna Gora', hr: 'Crna Gora', sl: 'Črna gora', mk: 'Црна Гора', sq: 'Mali i Zi', en: 'Montenegro',
  },
  'Severna Makedonija': {
    'sr-Cyrl': 'Северна Македонија', bs: 'Sjeverna Makedonija', hr: 'Sjeverna Makedonija', sl: 'Severna Makedonija',
    mk: 'Северна Македонија', sq: 'Maqedonia e Veriut', en: 'North Macedonia',
  },
  Albanija: {
    'sr-Cyrl': 'Албанија', bs: 'Albanija', hr: 'Albanija', sl: 'Albanija', mk: 'Албанија', sq: 'Shqipëria', en: 'Albania',
  },
  'Ukupno {iznos}': {
    'sr-Cyrl': 'Укупно {iznos}', bs: 'Ukupno {iznos}', hr: 'Ukupno {iznos}', sl: 'Skupaj {iznos}',
    mk: 'Вкупно {iznos}', sq: 'Gjithsej {iznos}', en: 'Total {iznos}',
  },
} satisfies Record<string, Required<Localizations>>)

export function marketName(code: MarketCode, language: Language): string {
  return t(language, names[code])
}
