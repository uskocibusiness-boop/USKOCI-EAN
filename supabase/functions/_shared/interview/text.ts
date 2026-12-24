import { clean, key } from '../moderation/normalize.ts'

export { clean, isPlain, key } from '../moderation/normalize.ts'

// Match private.valid_service_label. Gemini determines what is a service,
// while a label must fit a single plain-text name in the shared catalogue.
export function validLabel(value: unknown): value is string {
  if (!clean(value,84) || value.length<3) return false
  // Keep original spelling. Admit only letters with a shared Latin base in
  // private.catalog_key. An unattached or repeated combining mark isn't a letter.
  const spelling=value.normalize('NFC')
  if (/[\u0300-\u036f]/u.test(spelling)) return false
  const base=spelling.normalize('NFD').replace(/([a-zA-Z])[\u0300-\u036f]+/gu,'$1').normalize('NFC')
  if (!/^[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9][A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9 /,–-]*[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9]$/u.test(base) ||
    /  |\/\/|(?:[0-9][ /,–-]*){5}[0-9]/u.test(value)) return false
  const normalized = key(value)
  return normalized.length>=3 && /[a-z]/.test(normalized)
}
