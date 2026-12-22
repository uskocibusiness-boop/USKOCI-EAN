import { createContext, useCallback, useContext, useMemo, useState, type ReactNode } from 'react'
import { getLocales } from 'expo-localization'
import AsyncStorage from '@react-native-async-storage/async-storage'
import { isLanguage, selectLanguage, type Language } from '@/region'
import { catalog } from './catalog'

type Vars = Record<string, number | string>
export type Translator = (source: string, values?: Vars) => string
const preferred = 'uskoci-language'
const device = selectLanguage(getLocales().map(locale => locale.languageTag))
export async function initialLanguage() {
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    const saved = await Promise.race([
      AsyncStorage.getItem(preferred).catch(() => null),
      new Promise<null>(resolve => { timer = setTimeout(() => resolve(null), 1_500) }),
    ])
    return isLanguage(saved) ? saved : device
  } finally { clearTimeout(timer) }
}

export function translate(language: Language, source: string, values?: Vars): string {
  const template = language === 'sr-Latn' ? source : catalog[source]?.[language] ?? source
  return values ? template.replace(/\{(\w+)\}/g, (all, name: string) => String(values[name] ?? all)) : template
}

const Locale = createContext<{
  language: Language; t: Translator; setLanguage(language: Language): void
}>({ language: device, t: source => source, setLanguage: () => {} })

export function LocaleProvider({ children, initial }: { children: ReactNode; initial: Language }) {
  const [language, save] = useState(initial)
  const setLanguage = useCallback((next: Language) => {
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
