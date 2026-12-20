import type { Language } from '../../region/index.ts'

type Localizations = Readonly<Record<Exclude<Language, 'sr-Latn'>, string>>
export type FeatureStrings = Readonly<Record<string, Localizations>>
