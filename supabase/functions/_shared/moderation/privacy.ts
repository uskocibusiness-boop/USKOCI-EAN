import { fold, key } from './normalize.ts'
import type { PublicReason } from './types.ts'

type PrivacyReason = Extract<PublicReason, 'CONTACT' | 'PRIVATE_ADDRESS' | 'PRIVATE_DATA'>

const spoken = [
  'nula|zero|nic|nol',
  'jedan|jedna|jedinica|en|ena|eden|one|nje',
  'dva|dve|dvije|dvojka|two|dy',
  'tri|trojka|three|tre',
  'cetiri|stiri|cetvorka|four|kater',
  'pet|petica|five|pese',
  'sest|sestica|six|gjashte',
  'sedam|sedem|sedmica|seven|shtate',
  'osam|osem|osmica|eight|tete',
  'devet|devetka|nine|nente',
]
const digits = new Map(spoken.flatMap((group, digit) => group.split('|').map(word => [word, String(digit)] as const)))

function normalized(value: string): string {
  return fold(value.normalize('NFKC').replace(/[\p{Cf}\uFE00-\uFE0F]/gu, ''))
    .replace(/[٠-٩۰-۹]/gu, d => String(d.charCodeAt(0) & 15))
}

// Remove only well-formed common public numbers from the temporary detector
// input. Preserve the original text and its currency for the user's review.
const monetary = '(?:rsd|din(?:ara|ari|ars?)?|eur(?:o|a|ov)?|evr(?:a|o)|bam|km|maraka|mkd|den(?:ari|ara)?|all|leke?|€)'
const quantity = '(?:[1-9]\\d{0,8}|[1-9]\\d{0,2}(?:[ .,]\\d{3}){1,2}|0)(?:[.,]\\d{1,2})?'
const moneyAfter = new RegExp('(?<![\\d.,])' + quantity + '\\s*' + monetary + '(?![a-z])', 'g')
const moneyBefore = new RegExp('(?<![a-z])' + monetary + '\\s*' + quantity + '(?!\\d|[.,]\\d)', 'g')
const digitSequence = /(?:^|[^a-z\d])((?:\d[\s./()_*·•|,–—-]{0,5}){5,18}\d)(?!\d)/g

function phoneLike(raw: string): boolean {
  if (/(?:\+|00)\s*\d{1,3}(?:[\s/().-]*\d){6,}/.test(raw)) return true
  const counted = raw
    .replace(/[\p{Extended_Pictographic}\u20e3]/gu, ' ')
    .replace(/\b\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])\b/g, ' ')
    .replace(/\b(?:0?[1-9]|[12]\d|3[01])([./-])(?:0?[1-9]|1[0-2])\1(?:19|20|21)\d\d\b/g, ' ')
    .replace(/\b(?:[01]?\d|2[0-3]):[0-5]\d(?::[0-5]\d)?\b/g, ' ')
    .replace(/\b(?:[01]?\d|2[0-3])\.[0-5]\d\s*(?:do|to|[-–])\s*(?:[01]?\d|2[0-3])\.[0-5]\d\b/g, ' ')
  if (/\b(?:0(?:[\s/().-]*\d){7,}|(?:38[12569]|355)\s*6(?:[\s/().-]*\d){6,})\b/.test(counted)) return true
  const reduced = counted.replace(moneyAfter, ' amount ').replace(moneyBefore, ' amount ')
    .replace(/\b[1-9]\d{0,6}\s*(?:m2|kg|km|sqm|stranica|pages|komada|kutija|minuta)\b/g, ' measure ')
    .replace(/[a-z]+/g, word => digits.get(word) ?? word)
    .replace(/(?<=\d)[oо](?=\d)/gu, '0')
  for (const match of reduced.matchAll(digitSequence)) {
    const compact = match[1]!.replace(/\D/g, '')
    if (compact.length >= 6) return true
  }
  return false
}

const contactIntent = /\b(?:posalji(?:te)?|daj(?:te)?|ostavi(?:te)?|napisi(?:te)?|podeli(?:te)?|poslji|prati|isprati|send|give|share|leave|dergo)\b.{0,30}\b(?:broj(?! (?:potrebnih |ukupnih |slobodnih )?(?:kutija|ljudi|osoba|radnika|spratova|stvari|paketa|komada|sati|stranica))|telefon\w*|mobitel\w*|kontakt\w*|mejl\w*|email\w*|e mail|poruku na|number(?! of )|contact|phone|numer\w*)\b/
const offPlatform = /\b(?:pozovi(?:te)? me|nazovi(?:te)? me|zovi(?:te)? me|zovite na|pisite mi na|javi(?:te)? (?:mi )?se na|van aplikacije|mimo aplikacije|bez aplikacije|mimo platforme|van platforme|direktno na broj|kontaktiraj\w* me|poklici me|poklicite me|javi mi se privatno|javi se vo inbox|javi mi se na|na broj telefona|moj broj|moj kontakt|telefon(?:om|ski) se|javi(?:te)?(?: mi)? telefonom|dobiti na telefonu|telefonski broj|broj mobitela|broj telefona|phone number|contact number|whats ?app\w*|v(?:ai|aj|i)ber\w*|telegram\w*|watsapp\w*|vatsap\w*|wa me|t me|telegram me|dm me|call me|text me|contact me|off platform|outside (?:this |the )?app|numer telefoni|me telefono|celulari)\b/
const social = /\b(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)\b/
const socialRequest = /\b(?:na|preko|kontakt\w*|pisi|javi|moj profil|moj|nalog mi je|dodaj|zaprati|prati|find|follow|message|via|on|at|username|handle|dm)\b/
const socialHandle = /^(?:instagram|facebook|insta|linkedin|snapchat|skype|ig|fb)\s+(?!profil\b|marketing\b|nalog\b|oglas\w*|stranic\w*|objav\w*)[\w.-]{3,}\s*$/
const link = /(?:@|\b(?:https?|hxxps?|mailto|tel)\s*[:/]|(?:^|\s)(?:www|wa|t|bit)\s*\.\s*[a-z]|[a-z\d_-]\.(?:com|net|org|io|biz|info|app|xyz|ly|rs|ba|hr|si|me|mk|al|co|eu|dev|de|uk|ch|at|it|us|social|online|invalid)\b)/
const disguised = /\b(?:gmail|yahoo|hotmail|outlook|protonmail|icloud)\s*(?:\.|dot|tacka|tocka|pika|pike)?\s*(?:com|net|org|rs|hr|me)\b|\b(?:at|et|majmunsko a|kukuruz|manki)\b.{0,32}\b(?:dot|tacka|tocka|pika|pike)\b|\b(?:dot|tacka|tocka|pika|pike)\s+(?:com|org|net|rs|ba|hr|si|me|mk|al|io)\b/
const moneyData = /\b(?:iban|swift kod|jmbg|oib|emso|maticni broj|pasos broj|broj licne karte|bank account|credit card|cvv|otp|lozinka|password|broj kartice|broj racuna|pin kartice|pin kod|shifra|numer llogarie)\b/

export function hasContact(value: string): boolean {
  const raw = normalized(value)
  const t = key(raw)
  if (link.test(raw) || disguised.test(raw) || disguised.test(t) || phoneLike(raw)) return true
  if (offPlatform.test(t) || contactIntent.test(t)) return true
  if (social.test(t) && (socialHandle.test(raw) || socialRequest.test(t) || /(?:[:=]\s*[\w.-]+)/.test(raw))) return true
  if (/\b(?:tel|mob|kontakt|email|mejl|telefon)\s*[:=]\s*\S/i.test(raw)) return true
  return /\b(?:v i b e r|w h a t s a p p|i n s t a g r a m|t e l e g r a m)\b/.test(t)
}

const exactRequest = /\b(?:tacn\w* adres\w*|tocn\w* adres\w*|cela adresa|kucni broj|broj ulaza|tacen naslov|tocen naslov|exact address|full address|street address|adresa e sakte|posalji lokaciju|posaljite lokaciju|send (?:the |your )?(?:location|coordinates)|sifra (?:za )?(?:ulaz\w*|vrat\w*|interfon\w*)|entry code|door code|kod za ulaz)\b/
const addressLine = /\b(?:ulic[aeiu]|ul|ulicata|bulevar\w*|bul|trg\w*|avenij\w*|kej|aleja|cesta|naslov|bb|staza|adresa|address|street|road|avenue|boulevard|rruga|rruge|rr)\b(?:[\s.'-]+[a-z\d]{1,32}){0,6}?\s+(?:(?:broj|br|nr|no)\.?\s*)?(?:\d{1,4}[a-d]?(?:\/\d+)?|bb)\b(?![.,]\d|\s*(?:km|m2|kg|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\b)/
const addressEnding = /\b(?:[a-z]{3,}(?:ovic[ae]|evic[ae]|ick[aeiou]|sk[aeiou]|ov[aeiu]|ev[aeiu]|inoj|ino|ina|insk[aeiou]|ansk[aeiou]|ceva|cevoj)|cara dusana|vojvode stepe|kralja petra|kralja milana|kralja aleksandra|kneza milosa|knez mihailov[ae]|kraljice marije)\s+(?:(?:br|broj|nr)\.?\s*)?\d{1,4}[a-d]?(?:\/\d+)?\b(?![.,]\d|\s*(?:km|kg|m2|m²|m|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\b)/
const addressEnglish = /\b\d{1,5}\s+(?:[a-z'-]+\s+){1,5}(?:street|road|avenue|lane|drive|boulevard|st|rd|ave)\b/
const unitCode = /\b(?:stan|apartman|ulaz|interfon|sifra ulaza|vhod|vvlez|apartment|apt|flat|hyrja)\s*(?:(?:br|broj|nr|no)\.?\s*)?[#:]?\s*\d{1,5}[a-z]?\b(?![.,]\d|\s*(?:km|m2|m²|kg|kvadrata|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\b)/
const coordinates = /(?:^|\s)[+-]?\d{1,2}\.\d{4,}\s*[,;/ ]\s*[+-]?\d{1,3}\.\d{4,}\b/

export function privacyReason(value: string, context: 'public' | 'assistant' = 'public'): PrivacyReason | undefined {
  const raw = normalized(value)
  const t = key(raw)
  if (moneyData.test(t) || /\b(?:rs|hr|si|ba|me|mk|al)\s*\d{2}(?:\s*\d){12,}\b/.test(raw)) return 'PRIVATE_DATA'
  const address = raw.replace(moneyAfter, ' amount ').replace(moneyBefore, ' amount ')
    .replace(/\b(?:zidova|radova|casova|podova|prozora|sati|kutija|paketa|namestaja|namjestaja)\s+(?=\d)/g, ' ')
  if (coordinates.test(raw) || (exactRequest.test(t) && !(context === 'assistant' && /\b(?:na mapi|on the map)\b/.test(t))) || addressLine.test(address) || addressEnglish.test(address)
    || addressEnding.test(address) || unitCode.test(address)) return 'PRIVATE_ADDRESS'
  if (hasContact(value)) return 'CONTACT'
}

/** Never silently publish the cleaned version. This is for a safe preview or for
 * reducing model context, and the original still gets an explicit decision. */
export function scrubPublicText(value: string): { text: string; removed: PrivacyReason[] } {
  const reason = privacyReason(value)
  if (!reason) return { text: value, removed: [] }
  const removed = new Set<PrivacyReason>([reason])
  const text = value.split(/(?:[;!?]\s+|\r?\n|(?<=\.)\s+(?=\p{Lu}))/u).filter(part => {
    const detected = privacyReason(part)
    if (!detected) return true
    removed.add(detected)
    return false
  }).join(' ').trim()
  return { text: privacyReason(text) ? '' : text, removed: [...removed] }
}
