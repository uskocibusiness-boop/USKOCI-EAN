import type { Language } from '../../supabase/functions/_shared/region/markets.ts'

const latin = 'a b v g d đ e ž z i j k l lj m n nj o p r s t ć u f h c č dž š'.split(' ')
const letters = new Map([...'абвгдђежзијклљмнњопрстћуфхцчџш'].map((letter,i) => [letter,latin[i]!] as const))

// Live uses sr-RS for both scripts. Convert only standalone Serbian Cyrillic
// words in a new provider hypothesis. Leave identifiers, links, foreign
// alphabets, branded mixed-case words and every Latin token untouched.
function latinWord(token: string) {
  const parts = /^([(\[{"'„“«–—]*)([\p{L}]+)([.,?!:;…)\]}"'“”»–—]*)$/u.exec(token)
  if (!parts) return token
  const word = parts[2]!
  const capitals = word.length > 1 && word === word.toUpperCase()
  if (!capitals && word.slice(1) !== word.slice(1).toLowerCase()) return token
  let result = parts[1]!
  for (const letter of word) {
    const lower = letter.toLowerCase()
    const mapped = letters.get(lower)
    if (!mapped) return token
    result += lower === letter ? mapped : capitals ? mapped.toUpperCase() :
      mapped[0]!.toUpperCase() + mapped.slice(1)
  }
  return result + parts[3]!
}

export function liveScript(value: string, language: Language) {
  if (language !== 'sr-Latn' || !/[\u0400-\u04ff]/u.test(value)) return value
  const result = value.replace(/\S+/gu,latinWord)
  // Serbian digraphs can expand the text. Never clip a spoken word.
  return result.length <= 4000 ? result : value
}
