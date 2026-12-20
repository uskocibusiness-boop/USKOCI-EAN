import { clean, key } from '../moderation/normalize.ts'
import { checkPublicText } from '../moderation/policy.ts'

export { clean, isPlain, key } from '../moderation/normalize.ts'
export { risk } from '../moderation/policy.ts'

const noDescription = /^(?:ne znam(?: kako se zove| naziv)?|nisam sigur(?:an|na)|ne vem|nisem preprican[ae]?|ne sum siguren|nuk e di|s e di|i don t know|i m not sure|not sure|kako god|bilo sta|hvala(?: lepo| lijepo)?|fala|faleminderit|thanks|thank you)$/

export function validLabel(value: unknown): value is string {
  if (!clean(value, 84) || !/^[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9][A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9 /,–-]*$/u.test(value)
    || /\d{3}/.test(value) || value !== value.trim() || checkPublicText(value).decision !== 'ALLOW') return false
  const normalized = key(value)
  return normalized.length >= 3 && !noDescription.test(normalized)
    && !/^(?:uslug[ae]|posao|other|ostalo|razno|pomoc|rad|usluge razne)$/.test(normalized)
    && !/\b(?:rsd|eur|bam|mkd|all|km|tel|sms|mail|kontakt|danas|sutra|treba|trazim|nudim|radim|privatno|poslovno|online|kod mene|kod vas|sledece|sljedece|prekosutra|obavezno|ignore|system|admin|haker\w*|children|dec[eau]|djec[eau]|deteta|djeteta|medic\w*|pravni|tomorrow|today|remote|need|offer|want|price|beograd\w*|novom sadu|zagreb\w*|ljubljan\w*)\b/.test(normalized)
}
