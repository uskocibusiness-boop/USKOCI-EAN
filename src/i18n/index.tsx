import { createContext, useCallback, useContext, useMemo, useState, type ReactNode } from 'react'
import { getLocales } from 'expo-localization'
import AsyncStorage from '@react-native-async-storage/async-storage'
import { isLanguage, selectLanguage, type Language, type TranslationCatalog } from '@/region'

type Vars = Record<string, number | string>
export type Translator = (source: string, values?: Vars) => string
const preferred = 'uskoci-language'
const device = selectLanguage(getLocales().map(locale => locale.languageTag))

async function readLanguage() {
  try {
    const saved = await AsyncStorage.getItem(preferred)
    return isLanguage(saved) ? saved : device
  } catch { return device }
}

// Overlap the first native read with Router startup. Only the mounted root
// starts the timeout. A later mount must be able to read a newer preference.
type LanguageRead = { value: Promise<Language>; choice?: Language; result?: Promise<Language> }
let pending: LanguageRead | undefined = { value: readLanguage() }
export function initialLanguage() {
  const attempt: LanguageRead = pending ??= { value: readLanguage() }
  // Callers sharing a native read must also share its deadline and outcome.
  return attempt.result ??= settleLanguage(attempt)
}

async function settleLanguage(attempt: LanguageRead) {
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    if (attempt.choice) return attempt.choice
    const language = await Promise.race([
      attempt.value,
      new Promise<Language>(resolve => { timer = setTimeout(() => resolve(device), 1_500) }),
    ])
    return attempt.choice ?? language
  } finally {
    clearTimeout(timer)
    if (pending === attempt) pending = undefined
  }
}

// Serbian Latin uses the source strings. Metro can bundle the translations
// without evaluating all sections until a different language is requested.
let catalog: TranslationCatalog | undefined
function translations() {
  return catalog ??= (require('./catalog') as typeof import('./catalog')).catalog
}

export function translate(language: Language, source: string, values?: Vars): string {
  const template = language === 'sr-Latn' ? source : translations()[source]?.[language] ?? source
  return values ? template.replace(/\{(\w+)\}/g, (all, name: string) => String(values[name] ?? all)) : template
}

const Locale = createContext<{
  language: Language; t: Translator; setLanguage(language: Language): void
}>({ language: device, t: source => source, setLanguage: () => {} })

export function LocaleProvider({ children, initial }: { children: ReactNode; initial: Language }) {
  const [language, save] = useState(initial)
  const setLanguage = useCallback((next: Language) => {
    if (pending) pending.choice = next
    save(next)
    void AsyncStorage.setItem(preferred, next).catch(() => {})
  }, [])
  const t = useCallback<Translator>((source, values) => translate(language, source, values), [language])
  return <Locale.Provider value={useMemo(() => ({ language, setLanguage, t }), [language, setLanguage, t])}>
    {children}
  </Locale.Provider>
}

export const useLocale = () => useContext(Locale)
export const useT = () => useLocale().t
