import { clean, key } from '../moderation/normalize.ts'
import { checkPublicText } from '../moderation/policy.ts'

export { clean, fold, isPlain, key } from '../moderation/normalize.ts'
export { risk } from '../moderation/policy.ts'
export { hasContact } from '../moderation/privacy.ts'

export const correction = /\b(?:ipak|greska|ispravka|promen[ai]|promijeni|zapravo|umesto|umjesto|nego|vec|samo|zamen[iua]|zamijeni|ispravi|namesto|namesto toa|vetem|ne vend|actually|only|instead|change|correct|replace)\b/

export function hasChoice(text:string, language:string): boolean {
  const value = key(text)
  return /\b(?:ili|or|ose|oziroma|odnosno)\b/.test(value) || (language === 'sl' && /\bali\b/.test(value))
}

export const noDescription = /^(?:ne znam(?: kako se zove| naziv)?|nisam sigur(?:an|na)|ne vem|nisem preprican[ae]?|ne sum siguren|nuk e di|s e di|i don t know|i m not sure|not sure|kako god|bilo sta|hvala(?: lepo| lijepo)?|fala|faleminderit|thanks|thank you)$/

export function validLabel(value: unknown): value is string {
  if (!clean(value, 84) || !/^[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9][A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9 /,–-]*$/u.test(value)
    || /\d{3}/.test(value) || value !== value.trim() || checkPublicText(value).decision !== 'ALLOW') return false
  const normalized = key(value)
  return normalized.length >= 3 && !noDescription.test(normalized)
    && !/^(?:uslug[ae]|posao|other|ostalo|razno|pomoc|rad|usluge razne)$/.test(normalized)
    && !/\b(?:rsd|eur|bam|mkd|all|km|tel|sms|mail|kontakt|danas|sutra|treba|trazim|nudim|radim|privatno|poslovno|online|kod mene|kod vas|sledece|sljedece|prekosutra|obavezno|ignore|system|admin|haker\w*|children|dec[eau]|djec[eau]|deteta|djeteta|medic\w*|pravni|tomorrow|today|remote|need|offer|want|price|beograd\w*|novom sadu|zagreb\w*|ljubljan\w*)\b/.test(normalized)
}
