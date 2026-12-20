import { cyrillic, key } from '../../supabase/functions/_shared/moderation/normalize.ts'
import type { Language } from '../region/index.ts'

const scripts: Record<string,string> = Object.fromEntries([...'абвгдђежзијклљмнњопрстћуфхцчџш']
  .map((letter,i) => [letter,['a','b','v','g','d','đ','e','ž','z','i','j','k','l','lj','m','n','nj','o','p','r','s','t','ć','u','f','h','c','č','dž','š'][i]!]))

function latin(value:string) {
  return value.replace(/[А-Яа-яЂ-џ]/gu,(letter:string,i:number) => {
    const small = letter.toLowerCase()
    const result = scripts[small]
    if (!result || small === letter) return result ?? letter
    if (result.length > 1 && /[А-ЯЂ-Џ]/u.test(value[i+1] ?? '')) return result.toUpperCase()
    return result.charAt(0).toUpperCase() + result.slice(1)
  })
}

function localized(name:string, language:Language) {
  if (language === 'sr-Cyrl') {
    return name.split(/(\s+)/u).map(word => /^[IVXLCDM]+[.\-]?$/u.test(word) ? word : cyrillic(word)).join('')
  }
  return language === 'sr-Latn' ? latin(name) : name
}

/** Localize only the approved labels. Preserve the provider's raw names in the saved pin. */
export function localityName(place: {city?:string|null; area?:string|null}, language:Language):string {
  const city = place.city?.trim()
  const area = place.area?.trim()
  if (!city) return ''
  const names = area && key(area) !== key(city) ? [area,city] : [city]
  return names.map(line => localized(line,language)).join(', ')
}
