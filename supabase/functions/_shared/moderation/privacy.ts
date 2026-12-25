import { foldDecimalDigits } from './decimal.ts'
import { fold, key } from './normalize.ts'
import { anchorFor } from '../places/anchor.ts'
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
  return foldDecimalDigits(fold(value.normalize('NFKC').replace(/[\p{Cf}\uFE00-\uFE0F]/gu, '')))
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
    .replace(/\b(?:(?:0?[1-9]|[12]\d|3[01])([./-])(?:0?[1-9]|1[0-2])\1(?:19|20|21)\d\d|(?:0?[1-9]|[12]\d|3[01])\.\s*(?:0?[1-9]|1[0-2])\.\s*(?:19|20|21)\d\d)\b/g, ' ')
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
// Naming a contact method in a privacy explanation does not reveal a
// contact. Never make this distinction for posts, profiles or user input.
const phoneTopic = /\b(?:telefonski broj|broj mobitela|broj telefona|phone number|contact number)\b/
const privacyNotice = /\b(?:ne (?:objav\w*|prikaz\w*|dodaj\w*|del\w*|mogu|mozemo|moze|sme\w*)|nije dozvoljen\w*|ostaj\w* privat\w*|not (?:shown|published|displayed|allowed))\b/
function onlyPrivacyNotices(raw: string) {
  const parts = raw.split(/[.!?;\n]+/).map(key).filter(part => phoneTopic.test(part))
  return parts.length > 0 && parts.every(part => privacyNotice.test(part))
}
const offPlatform = /\b(?:pozovi(?:te)? me|nazovi(?:te)? me|zovi(?:te)? me|zovite na|pisite mi na|javi(?:te)? (?:mi )?se na|van aplikacije|mimo aplikacije|bez aplikacije|mimo platforme|van platforme|direktno na broj|kontaktiraj\w* me|poklici me|poklicite me|javi mi se privatno|javi se vo inbox|javi mi se na|na broj telefona|moj broj|moj kontakt|telefon(?:om|ski) se|javi(?:te)?(?: mi)? telefonom|dobiti na telefonu|whats ?app\w*|v(?:ai|aj|i)ber\w*|telegram\w*|watsapp\w*|vatsap\w*|wa me|t me|telegram me|dm me|call me|text me|contact me|off platform|outside (?:this |the )?app|numer telefoni|me telefono|celulari)\b/
// A platform name can describe the intended use of the work. Look for
// direct requests or an adjacent handle, not unrelated words or punctuation.
const social = String.raw`\b(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)`
const socialName = String.raw`${social}(?:a|u|om)?`
const socialMention = new RegExp(String.raw`${socialName}\b`)
const socialRequest = /\b(?:kontakt\w*|pisi(?:te)?|javi(?:te)?|zaprati(?:te)?|prati(?:te)?|find|follow|message|via|username|reach me|write to me|handle|dm|dodaj(?:te)? (?:me|nas)|korisnicko ime|na ime|nadimak|nalog\w*|account\w*|user\w*|(?:moj|vas\w*|na) profil\w*|profil (?:mi )?je)\b/
const socialChannel = new RegExp(String.raw`\b(?:na|on|at|preko|moj|my|dodaj(?:te)?) (?:privatni )?${social}\b`)
const socialHandle = /^(?:instagram|facebook|insta|linkedin|snapchat|skype|ig|fb)\s+(?!profil\b|marketing\b|nalog\b|oglas\w*|stranic\w*|objav\w*)[\w.-]{3,}\s*$/
const possibleHandle = String.raw`(?:_\w+|\d+[a-z_]+|[a-z]\w*[_.-]\w+|[a-z]\w*\d|[a-z\d]{3,}(?=\s+(?:na|on|at)\b|\s*(?:$|[.!?,;](?:\s|$))))`
const socialAlias = new RegExp(String.raw`(?:${socialName}|\bprofil)(?:[._-]\w|\s*[:=/]\s*\S|\s+(?:(?:na|on|at)\s+)?${possibleHandle})`)
const standaloneHandle = /(?:^|[.!?,;]\s*)(?:na|on|at)\s+(?:_?\w+[.-]\w+|[a-z]\w*[0-9_]\w*)(?=$|[.!?,;])/
const duration = String.raw`[1-9]\d{0,3}\s*(?:min|minut[ae]?|sek|sekund[aeiu]?|sat[ai]?)\b`
const link = /(?:@|\b(?:https?|hxxps?|mailto|tel)\s*[:/]|(?:^|\s)(?:www|wa|t|bit)\s*\.\s*[a-z]|[a-z\d_-]\.(?:com|net|org|io|biz|info|app|xyz|ly|rs|ba|hr|si|me|mk|al|co|eu|dev|de|uk|ch|at|it|us|social|online|invalid)\b)/
const disguised = /\b(?:gmail|yahoo|hotmail|outlook|protonmail|icloud)\s*(?:\.|dot|tacka|tocka|pika|pike)?\s*(?:com|net|org|rs|hr|me)\b|\b(?:at|et|majmunsko a|kukuruz|manki)\b.{0,32}\b(?:dot|tacka|tocka|pika|pike)\b|\b(?:dot|tacka|tocka|pika|pike)\s+(?:com|org|net|rs|ba|hr|si|me|mk|al|io)\b/
const moneyData = /\b(?:iban|swift kod|jmbg|oib|emso|maticni broj|pasos broj|broj licne karte|bank account|credit card|cvv|otp|lozinka|password|broj kartice|broj racuna|pin kartice|pin kod|shifra|numer llogarie)\b/

// Closed categories only. A rejected draft may report the rule, never
// the matching substring, a user identifier or the generated description.
export function contactSignal(value: string, context:'public'|'assistant'='public') {
  const raw = normalized(value)
  const t = key(raw)
  if (link.test(raw) || disguised.test(raw) || disguised.test(t)) return 'LINK'
  if (phoneLike(raw)) return 'NUMBER'
  if (phoneTopic.test(t) && (context!=='assistant' || !onlyPrivacyNotices(raw))) return 'REQUEST'
  // An omission is not a request for a phone number. Only remove it from
  // this intent check. The actual numbers, links and labels are checked intact.
  if (offPlatform.test(t) || contactIntent.test(t.replace(/\bbez (?:mobilnog )?telefona\b/g,' '))) return 'REQUEST'
  if (socialMention.test(t)) {
    if (socialRequest.test(t)) return 'SOCIAL_REQUEST'
    if (socialChannel.test(t)) return 'CHANNEL'
    if (socialHandle.test(raw) || socialAlias.test(raw) || standaloneHandle.test(raw)) return 'ALIAS'
  }
  if (/\b(?:tel|mob|kontakt|email|mejl|telefon)\s*[:=]\s*\S/i.test(raw)) return 'LABEL'
  if (/\b(?:v i b e r|w h a t s a p p|i n s t a g r a m|t e l e g r a m)\b/.test(t)) return 'HIDDEN'
}

export function hasContact(value:string): boolean {
  return contactSignal(value)!==undefined
}

const exactRequest = /\b(?:tacn\w* adres\w*|tocn\w* adres\w*|cela adresa|kucni broj|broj ulaza|tacen naslov|tocen naslov|exact address|full address|street address|adresa e sakte|posalji lokaciju|posaljite lokaciju|send (?:the |your )?(?:location|coordinates)|sifra (?:za )?(?:ulaz\w*|vrat\w*|interfon\w*)|entry code|door code|kod za ulaz)\b/
// A merchant declaration is not the start of a square name. Keep the
// whole number (including 3D) sensitive after every actual street marker.
const addressLine = /\b(?:ulic[aeiu]|ul|ulicata|bulevar\w*|bul|trg(?!ov(?:ac|aca|c(?:[aeiu]|em|ima))\b)\w*|avenij\w*|kej|aleja|cesta|naslov|bb|staza|adresa|address|street|road|avenue|boulevard|rruga|rruge|rr)\b(?:[\s.'-]+[a-z\d]{1,32}){0,6}?(?:\s+|[,:]\s*)(?:(?:broj|br|nr|no)\.?\s*)?(?:\d{1,4}[a-d]?(?:\/\d+)?|bb)\b(?![.,]\d|\s*(?:km|m2|kg|rsd|eur|bam|mkd|all|din|h|osob|ljudi|€)\b)/
const addressEnding = /\b(?:[a-z]{3,}(?:ovic[ae]|evic[ae]|ick[aeiou]|sk[aeiou]|[oe]v(?:[aeiu]|oj)|inoj|ino|ina|insk[aeiou]|ansk[aeiou]|ceva|cevoj)|cara dusana|vojvode stepe|kralja petra|kralja milana|kralja aleksandra|kneza milosa|knez mihailov[ae]|kraljice marije)\s+(?:(?:br|broj|nr)\.?\s*)?\d{1,4}[a-d]?(?:\/\d+)?\b(?![.,]\d|\s*(?:km|kg|m2|m²|m|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\b)/
const addressEnglish = /\b\d{1,5}\s+(?:[a-z'-]+\s+){1,5}(?:street|road|avenue|lane|drive|boulevard|st|rd|ave)\b/
const unitCode = /\b(?:stan|apartman|ulaz|interfon|sifra ulaza|vhod|vvlez|apartment|apt|flat|hyrja)\s*(?:(?:br|broj|nr|no)\.?\s*)?[#:]?\s*\d{1,5}[a-z]?\b(?![.,]\d|\s*(?:km|m2|m²|kg|kvadrata|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\b)/
const coordinates = /(?:^|\s)[+-]?\d{1,2}\.\d{4,}\s*[,;/ ]\s*[+-]?\d{1,3}\.\d{4,}\b/

// Separate unambiguous quantities from possible house numbers. Work on
// a temporary string only. No unit or date can change an actual lookup.
const countUnit = String.raw`[1-9]\d{0,3}\s+(?:kutij[aeu]|paket[ae]?|komad[ae]?|osob[aeu]|radnika?)\b`
// Closing quotes and parentheses are common in a quoted error message.
// A digit, letter, slash or hyphen continuing the number is not punctuation.
const technicalLabel = String.raw`gresk[aeiu](?=\s+(?:(?:br\.?|broj)\s+)?[1-5]\d{2}[.,;:!?)\]}"'“”’»›]{0,6}(?:\s|$))`
// Read complete quantities and dates in the scratch copy only. A house
// suffix alone is ambiguous. Explicit street markers are checked separately.
const measureUnit = String.raw`(?:sek(?:und[aeiu]?)?|min(?:ut[ae]?)?|sat[aiu]?|cas(?:a|u|ova)?|h|c|dan[ae]?|nedelj[aeu]|put[ae]|(?:mm|cm|m|km)[23]?|(?:mili|centi|kilo)?met(?:ar|ra|ara)|kv(?:adrata?|adratn[iaeh]+)?|kg|kilogram[ai]?|ton[aeu]|lit(?:ar|ra|ara)|komad[ae]?|kutij[aeu]|paket[ae]?|dzak[ae]?|osob[aeu]|ljudi|radnik[au]?|covek[au]?|majstor[au]?|polaznik[au]?|ucenik[au]?|grup[aeu]|student[au]?|rsd|din(?:ara)?|eur|bam|mkd|all)`
const month = '(?:januar|februar|mart|april|maj|jun|jul|avgust|septembr?|oktobr?|novembr?|decembr?)a?'
const measuredNumber = String.raw`(?:(?:0?[1-9]|[12]\d|3[01])\.\s*(?:(?:0?[1-9]|1[0-2])\.\s*(?:19|20|21)\d{2}|${month})|(?:[01]?\d|2[0-3]):[0-5]\d|[1-9]\d{0,3}\s*(?:[–-]|do)\s*amount|[1-9]\d{0,3}(?:\s*(?:[x×-]|–|do|po)\s*\d{1,4})?\s*(?:(?:radn[ai]|skolsk[ai]|po)\s+)?${measureUnit})\b`
const measuredLabel = new RegExp(String.raw`\b(?:${technicalLabel}|broj spratova(?=\s+[1-9]\d?[.!?]?$)|(?:[a-z]{3,}ovi|(?:duz|sir|vis|tez|deblj|povrs|kolic|zaprem|brz|dub)ina)(?=\s+${measuredNumber})|na osnovu(?=\s+${duration}))\b`,'g')

const distances = /\b(?:oko|od|(?:duz|sir|vis|dub|deblj)ine)\s+\d{1,5}(?:\s+do\s+[0-9]{1,4})?\s*(?:[ckm]?m|(?:centi|kilo)?met(?:ar|ra|ara)|sat[ai]?|h|dan[ae]?)\b/g

const privateAccess = /\b(?:sifr\w*|lozink\w*|kod za (?:ulaz\w*|interfon\w*|vrat\w*|lift\w*)|broj (?:ulaza|stana)|koji (?:je )?ulaz|ime na (?:interfon\w*|vrat\w*)|entry code|door code)\b/
const contactQuestion = /\b(?:koji (?:je )?(?:vas )?(?:kontakt|telefon|broj telefona)|(?:ostavite|navedite|posaljite) (?:mi )?(?:vas )?(?:kontakt|telefon|telefonski broj|broj telefona))\b/

export function privacyReason(value: string, context: 'public' | 'assistant' = 'public'): PrivacyReason | undefined {
  return checkPrivacy(value,context,value)
}

// Only the private question accompanying an authorized task location can
// omit that name from street detection. Everything else sees the full text.
export function mapReplyReason(value:string, withoutAuthorizedStops:string) {
  return checkPrivacy(value,'assistant',withoutAuthorizedStops)
}

export function participantPrivacyReason(value:string): PrivacyReason | undefined {
  return checkPrivacy(value,'participant',value)
}

function checkPrivacy(value:string, context:'public'|'assistant'|'participant', streetText:string): PrivacyReason | undefined {
  const raw = normalized(value)
  const t = key(raw)
  if (moneyData.test(t) || /\b(?:rs|hr|si|ba|me|mk|al)\s*\d{2}(?:\s*\d){12,}\b/.test(raw)) return 'PRIVATE_DATA'
  const address = (streetText===value ? raw : normalized(streetText)).replace(moneyAfter, ' amount ').replace(moneyBefore, ' amount ')
    .replace(/\b(?:zidova|radova|casova|podova|prozora|sati|kutija|paketa|namestaja|namjestaja)\s+(?=\d)/g, ' ')
  if (context === 'assistant' && privateAccess.test(t)) return 'PRIVATE_ADDRESS'
  if (context === 'assistant' && contactQuestion.test(t)) return 'CONTACT'
  // A voluntary contact in a participant's own text does not exempt other data.
  if (coordinates.test(raw) || (context !== 'assistant' && exactRequest.test(t)) ||
      addressLine.test(address.replace(distances,'mera').replace(stopCondition,'mesto')) ||
      addressEnglish.test(address) || unitCode.test(streetText===value ? address : raw)) return 'PRIVATE_ADDRESS'
  if (addressEnding.test(address) && addressEnding.test(address.replace(measuredLabel,'mera'))) return 'PRIVATE_ADDRESS'
  if (context !== 'participant' && contactSignal(value,context)) return 'CONTACT'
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

// Interview input only. A comma inside a phone number, coordinates or an
// address is never a reason to send the remaining fragments to a provider.
const addressMarker = /\b(?:ulic[aeiu]|ul|bulevar\w*|bul|adres[aeiu]|avenij[aeiu]|alej[aeiu]|trg|kej)\b/
const entryDetail = /\b(?:interfon|ulaz|sprat|zvon[io]\w*|sifr\w*|lozink\w*|password|passcode|ulazni kod|kod za|broj stana|ime na|moje ime|zovem se|kljuc (?:je|ispod|kod)|otirac\w*|napomena za)\b/
const bareStreet = /\b[a-z]{4,}(?:ena|ana|ova|eva|ska)\s+[1-9]\d{0,3}[a-d]?(?:\s*[,;.!?]|$)/
const streetLead = /^(?:ulic[aeiu]|ul|bulevar\w*|bul|avenij[aeiu]|alej[aeiu]|trg|kej)$/
const privateDetail = /\b(?:ime|prezime|zovem|zove|kod|kontakt\w*|pozovi\w*|tel|telefon\w*|mob\w*|mejl|mail|broj|stan|stanar\w*|apartman|zvono|zvoni\w*|kljuc\w*|vrata|kapij\w*|napomen\w*|sifra|poruk\w*|profil|licn\w*|gospod\w*|komsij\w*|\w+(?:ovic|evic))\b/
const requestStart = /^(?:treba(?:ju)? (?:mi|nam)|potreb(?:an|na|no|ni) (?:mi|nam) (?:je|su)|trazim|trazimo|zelim|zelimo|nudim|nudimo|radim|radimo|bavim se) /
const safeWhen = /^(?:(?:danas|sutra|prekosutra)(?: ujutru| prepodne| popodne| uvece)?|veceras|ujutru|za vikend|u (?:ponedeljak|utorak|sredu|cetvrtak|petak|subotu|nedelju))$/

function knownTown(value: string) {
  if (!/^[\p{L} ]+$/u.test(value)) return false
  const found = anchorFor(value, 'RS')
  return found?.kind === 'city' || found?.kind === 'municipality'
}

function safeOpening(value: string): boolean {
  if (value.length > 120 || !/^[\p{L} ]+$/u.test(value) || privacyReason(value)) return false
  const line = fold(value)
  if (addressMarker.test(line) || privateDetail.test(line)) return false
  if (knownTown(value)) return true
  if (!requestStart.test(line)) return false
  const words = value.split(' ')
  // Only an exact entry in the place index may carry a proper name.
  const at = words.findIndex(word => /^(?:u|na|iz)$/.test(fold(word)))
  if (at >= 0 && !knownTown(words.slice(at + 1).join(' '))) return false
  const lead = at < 0 ? value : words.slice(0,at).join(' ')
  return requestStart.test(fold(lead)) && /^[a-zA-ZČĆŠĐŽčćšđžА-ЯЉЊЏЂЈЋ][a-zčćšđžа-яљњџђјћ ]+$/u.test(lead)
}

type InterviewPrivacy = { role: 'NEED' | 'WORKER'; locationAllowed: boolean }

// A bounded floor and lift description can affect the work. A bare access
// note such as "sprat 2" or an unrecognised continuation is still private.
const floor = String.raw`(?:[1-9]\d?\.?|(?:prv|drug|trec|cetvrt|pet|sest|sedm|osm|devet|deset)(?:i|og|om|eg|em))\s+sprat(?:a|u)?`
const lift = String.raw`(?:bez lifta|sa? liftom|nema lifta|ima lift|lift (?:ne )?radi)`
const floorWithAccess = String.raw`(?:${floor}(?:\s+${lift})?|sprat\s+[1-9]\d?\.?\s+${lift})`
// A condition stated about a stop, with no name or other text after it.
const stopCondition = new RegExp(String.raw`\badresa(?= (?:(?:je )?(?:na|sa?|do|od) ${floorWithAccess}|(?:po|za) ${countUnit})[.!?]?$)`)
const carrying = new RegExp(String.raw`(?:^|\s)${floorWithAccess}(?=\s*(?:[,;!?]|\.(?:\s|$)|$))`, 'g')
const carryingOnly = new RegExp(String.raw`^(?:(?:na|sa?|od|do|iz|za)\s+)?(?:${floorWithAccess}|${lift})[.!?]?$`)
const carryToFloor = new RegExp(String.raw`\b(?:na|sa?|od|do) ${floorWithAccess}(?=[ .!?]|$)`, 'g')
const countedStops = new RegExp(String.raw`\b(?:[1-9]\d?|dve|tri|cetiri|pet|sest|sedam|osam|devet|deset|vise|nekoliko) adres[ae](?: u ([a-z ]+)| (?:po|za) ${countUnit})?[.!?]?$`)

// In manual mode and history, a count of stops may end with a known
// town, never an arbitrary name. Do not excuse other numbers or notes.
function onlyConditions(value:string, raw:string):boolean {
  if (/^broj spratova [1-9]\d?[.!?]?$/.test(raw)) return true
  if (privateDetail.test(raw) || codeMarker.test(raw) || identityMarker.test(raw)) return false
  const stops = countedStops.exec(raw)
  if (stops?.[1] && !knownTown(stops[1])) return false
  const prefix = stops ? raw.slice(0,stops.index) : raw
  const words = prefix.trim().split(/\s+/).length
  if (value.trim().split(/\s+/).slice(1,words).some(w=>/\p{Lu}/u.test(w))) return false
  const rest = prefix.replace(stopCondition,'mesto').replace(carryToFloor,' ')
  return (stops!=null || rest!==raw) && /^[a-z ]*[.!?]?$/.test(rest) &&
    !addressMarker.test(rest) && !entryDetail.test(rest)
}

function safeCarryingPart(part: string) {
  if (carryingOnly.test(normalized(part))) return true
  const pieces = /^(.{1,120}) ((?:na|sa?|od|do|iz|za|на|са?|од|до|из|за) .+)$/iu.exec(part)
  return !!pieces && carryingOnly.test(normalized(pieces[2]!)) && safeOpening(pieces[1]!)
}

// In a consented task turn the model, not the privacy filter, identifies
// jobs and locations. Leave safe text untouched, including multiple stops,
// street names without numbers, currencies, measurements and dates.
const codeMarker = /\b(?:sifr\w*|lozink\w*|passcode|password|kod (?:za|na|od) (?:ulaz\w*|vrat\w*|interfon\w*|kapij\w*|zgrad\w*|lift\w*)|ulazni kod|pin kod|(?:pin|kod)(?: je| glasi)? (?=\d))\b/
const accessMarker = /\b(?:broj stana|ulaz(?! (?:u|za)\b)|sprat|interfon(?= )(?!(?: u| na| kod| za)\b)|zvon[io]\w*|kljuc (?:je|se|ispod|pod|kod|ostav\w*|u|na|iza)|otirac\w*|napomena|(?:vrata|kapija) (?:su |je )?(?:otkljucan\w*|otvoren\w*))\b/
const identityMarker = /\b(?:(?:na vratima |na zvonu |moje )?ime|na (?:vratima|zvonu) (?:je|pise)|prezime|zovem se|zove se|stanar\w*|komsij\w*|gospodin\w*|gospodj\w*)\b/
const contactMarker = /\b(?:pozovi(?:te)?|nazovi(?:te)?|zovi(?:te)?|javite se na|moj broj|broj telefona|tel|(?:telefon|kontakt) (?=\d)|mob|e mail|mejl)\b/
const incompleteSecret = /\b(?:sifra(?: za \w+)?|lozinka|password|passcode|broj stana|ulazni kod|interfon|pin kod|jmbg|otp|cvv|ime(?: na (?:vratima|interfonu|zvonu))?|prezime|zovem se)(?: je| glasi)?$/

// This boundary is for an external geocoder, never for Gemini or
// publication. Only test a selected number's immediately adjacent label.
export function accessNumberPrefix(prefix:string) {
  const part=key(prefix)
  return incompleteSecret.test(part) || (privateAccess.test(part) && codeMarker.test(part))
}
const privateName = /^(?:\p{Lu}\p{Ll}+[ -]){1,2}\p{Lu}\p{Ll}+(?:ić|ић)(?=$|[.!?])/u
const unsafeNumber = /\b\d{1,4}[a-z]?\s*\/\s*\d+\b|\b0\d{4,}\b/
const fullDate = /\b(?:0?[1-9]|[12]\d|3[01])\/(?:0?[1-9]|1[0-2])\/(?:19|20|21)\d\d\b/g

/** Cut at a private instruction or name, never at a street marker. Use word
 * positions because Serbian transliteration can change the character count. */
function beforeDetail(part: string): string {
  const raw = normalized(part)
  // Mask only the detector token. Keep word positions and the original text.
  const tokens = key(raw.replace(carrying, match => match.replace(/\bsprat\b/, 'nivo')))
  const cuts = [codeMarker,accessMarker,identityMarker,contactMarker,moneyData].map(marker => marker.exec(tokens))
  cuts.push(unitCode.exec(raw))
  const start = Math.min(...cuts.map(match => match
    ? key(match.input.slice(0,match.index)).split(' ').filter(Boolean).length : Infinity))
  if (!Number.isFinite(start)) return part
  const at = Array.from(part.matchAll(/[\p{L}\p{N}\p{M}]+/gu))[start]?.index
  const prefix = at == null ? '' : part.slice(0,at).replace(/[\s:–—-]+$/u,'')
  return streetLead.test(key(prefix)) || /^[^\p{L}]+$/u.test(prefix) ? '' : prefix
}

// Only a complete street name can gain spelling equivalence. A literal
// phrase already verified against the message only loses the number marker.
export function explicitStreetLookup(value:string,literal=false) {
  return (literal || streetLead.test(key(value.split(' ',1)[0]!))) && beforeDetail(value)===value
}

function permittedTaskTurn(value: string): ReturnType<typeof scrubPublicText> {
  const removed = new Set<PrivacyReason>()
  const contact = hasContact(value)
  if (contact) removed.add('CONTACT')
  // Preserve decimal commas, dates and abbreviations. Keep delimiters for the
  // retained pieces so even a redacted turn is still the user's own wording.
  const parts = value.split(/((?<!\d),\s*|,(?!\d)\s*|[;\r\n]+\s*|(?<=[.!?])\s+(?=\p{Lu}))/u)
  let text = ''
  let hideNext: false | 'word' | 'digits' = false
  for (let i = 0; i < parts.length; i+=2) {
    const part = parts[i]!
    if (!part.trim()) continue
    const numeric = /^[\s+()\d.,/#-]+$/.test(part)
    const continued: boolean = hideNext === 'word' || (hideNext === 'digits' && numeric)
    hideNext = continued && numeric ? 'digits' : incompleteSecret.test(key(normalized(part))) ? 'word' : false
    if (continued) {
      removed.add('PRIVATE_DATA')
      continue
    }
    const kept = beforeDetail(part)
    if (kept !== part) removed.add(hasContact(part) ? 'CONTACT' : 'PRIVATE_DATA')
    if (!kept) continue
    const normalizedPart = normalized(kept)
    const street = addressMarker.test(normalizedPart) || addressEnding.test(normalizedPart) || bareStreet.test(normalizedPart)
    if (coordinates.test(normalizedPart) || (street && unsafeNumber.test(normalizedPart.replace(fullDate,' ')))) {
      removed.add('PRIVATE_ADDRESS')
      continue
    }
    if (hasContact(kept) || (contact && /^[\s+()\d.,/-]+$/.test(kept))) {
      removed.add('CONTACT')
      continue
    }
    if (privateName.test(kept.trim()) || privacyReason(kept) === 'PRIVATE_DATA' || beforeDetail(kept) !== kept) {
      removed.add('PRIVATE_DATA')
      continue
    }
    text += (text ? parts[i-1] : '') + kept
  }
  if (!removed.size) return {text:value,removed:[]}
  // A number, credential or contact may have spanned multiple phrases.
  if (hasContact(text) || coordinates.test(normalized(text)) || privacyReason(text) === 'PRIVATE_DATA'
      || beforeDetail(text) !== text) text = ''
  return {text:text.trim(),removed:[...removed]}
}

// A visit to a customer's address describes how the work is performed.
// Mask that generic expression only in the street detector, never in the
// text sent to the model. A following name, number or access detail still
// takes the private path, as does any other street marker in the message.
const recipient = '(?:(?:kod )?(?:narucioca|klijenta|korisnika|musterije|stranke|kupca)|(?:mojih |nasih )?(?:klijenata|kupaca|korisnika|stranaka))'
const visitEndsWithRecipient = new RegExp(' '+recipient+'$')
const visit = new RegExp(String.raw`\b(?:(?:dolazim(?:o)?|dolazak|izlazim(?:o)?|dostavljam(?:o)?) na (?:(?:dogovorenu|vasu|navedenu) )?adresu(?: ${recipient})?|na adresi ${recipient})\b`,'g')
// Match a whole, indexed town before a sentence or clause boundary.
// A number, street or access detail still disqualifies the visit.
const visitInTown = new RegExp(String.raw`\bna (?:(?:dogovoren|vas|naveden)(?:u|oj) )?adres[iu](?: ${recipient})? (?:u|na) ([a-z]+(?: [a-z]+){0,6}?)(?= (?:da|i|ali|a) |[,.!?;]|$)`,'g')
// A comma can introduce a street name. Only accept an independent clause
// here, even if a confirmed town already appears before the comma.
function visitContinuation(next:string) {
  return requestStart.test(next) || /^(?:a|ali|izuzetak je|privatno|van delatnosti|u okviru delatnosti|ne radim|ne nudim|prihvatam)\b/.test(next)
}
const withoutAddress = /\bbez (?:(?:telefona|kontakta|mejla) i )?adrese(?: i (?:telefona|kontakta|mejla))?(?=[.!?;]|$)/
const inflectedSquare = /\btrg(?:a|u|om)\b/
function containsStreet(raw:string) {
  if (inflectedSquare.test(raw)) return true
  if (!addressMarker.test(raw)) return false
  if (/\d/.test(raw) || entryDetail.test(raw) || codeMarker.test(raw)) return true
  const line=raw.replace(withoutAddress,' ').replace(visitInTown,(phrase,town:string,offset:number,input:string)=>{
    if (!knownTown(town)) return phrase
    const tail=input.slice(offset+phrase.length)
    return tail.startsWith(',') && !visitContinuation(tail.slice(1).trimStart()) ? phrase : ' '
  })
  const rest=line.replace(visit,(phrase,offset:number)=>{
    const tail=line.slice(offset+phrase.length).trim()
    if (/^[.!?;]*$/.test(tail)) return ' '
    // A complete statement about visiting a customer may precede a new
    // sentence. A comma or colon can still introduce the exact address.
    if (visitEndsWithRecipient.test(phrase) && /^[.!?]\s+/.test(tail)) return ' '
    if (!/^[,.!?;]\s+/.test(tail)) return phrase
    const next=tail.slice(1).trimStart()
    return visitContinuation(next) ? ' ' : phrase
  })
  return addressMarker.test(rest)
}

// Only recover complete, independently quantified clauses from a mixed
// private turn. No free-standing digits, extra names, contact, address or
// entry instructions. Never derive facts or rewrite what the person said.
const measured = new RegExp(String.raw`\b${measuredNumber}`,'g')
const startsWithMonth = new RegExp('^'+month+'\\b')
function measuredClause(value:string):boolean {
  if (!value || value.length>240) return false
  const raw = normalized(value)
  if (addressMarker.test(raw) || inflectedSquare.test(raw) || startsWithMonth.test(raw)
      || entryDetail.test(raw) || privateDetail.test(raw)
      || beforeDetail(value)!==value || privacyReason(value)) return false
  const rest=raw.replace(moneyAfter,' amount ').replace(moneyBefore,' amount ')
    .replace(measured,' measure ').replace(/\b[23]d(?=\s+[a-z])/g,' dimension ')
  return rest!==raw && /^[a-z ]+[.!?]?$/.test(rest)
    && !/\p{Lu}/u.test(value.slice(1).replace(/(?<!\p{L})(?:RSD|DIN|EUR|РСД|ДИН|ЕУР)(?!\p{L})|[23][DД]/gu,''))
}

// Dictation often omits sentence boundaries. Insert a boundary only next
// to a complete contact, leaving the original contact for the usual checks.
// Never split a number into individually harmless pieces.
const contactValue = /(?<!\S)(?:[^\s@]+@[^\s@]+|\+?\p{Nd}(?:[\s./()-]{0,4}\p{Nd}){5,17}[.!?]?)(?=\s|$)/u
function separateContact(value:string):string {
  const hit=contactValue.exec(value)
  if (!hit || !hasContact(hit[0]) || !hasContact(value)) return value
  const left=beforeDetail(value).slice(0,hit.index).trimEnd()
  const end=hit.index+hit[0].length
  const right=value.slice(end).trimStart()
  const first=measuredClause(left) || afterStreet(left).length>1 ? left.length : 0
  const last=measuredClause(right) ? value.length-right.length : value.length
  if (!first && last===value.length) return value
  return [value.slice(0,first),value.slice(first,last).trim(),value.slice(last)].filter(Boolean).join('\n')
}

function separateStreet(part: string): string[] {
  const words = part.split(' ')
  const start = words.findIndex(word => streetLead.test(key(word)))
  if (start < 1) return [part]
  const prefix = words.slice(0,start)
  if (/^(?:na|u)$/.test(key(prefix.at(-1)!))) prefix.pop()
  const lead = prefix.join(' ')
  if (/^(?:na )?adres[ai](?: je)?$/.test(key(lead))) return [words.slice(start).join(' ')]
  return lead && (safeOpening(lead) || measuredClause(lead)) ? [lead,words.slice(start).join(' ')] : [part]
}

// A number immediately after a street marker may be the beginning of a
// name such as "Ulica 1. maja". Do not release its continuation.
function numberedStreet(raw:string) {
  const line=addressLine.exec(raw)
  if (line) return line[0].split(/\s+/).length>=3 ? line : null
  return addressEnding.exec(raw)
}

// Compare folded prefixes rather than slicing the original at a
// transliterated offset.
function afterStreet(part:string):string[] {
  const raw=normalized(part)
  const address=numberedStreet(raw)
  if (!address) return [part]
  const prefix=raw.slice(0,address.index+address[0].length)
  const at=prefix.split(' ').length
  const words=part.split(' ')
  const rest=words.slice(at).join(' ')
  if (!measuredClause(rest)) return [part]
  const withheld=words.slice(0,at).join(' ')
  return normalized(withheld)===prefix ? [withheld,rest] : [part]
}

// A reference to an address is not its value. Without a location grant
// allow only grammatical words about that field, never an unknown name,
// number, contact, access detail or appended clause. No search is authorized.
const topicWords=new Set([
  'adresa adrese adresi adresu zadatka tačna tačne tačnu tačnoj',
  'koja koje koju kojoj moja moju mojoj mog mojeg mi da je li sam ste se na za iz',
  'možete možeš molim vas ponovo ponovite ponovi prikažite prikaži pokažite pokaži',
  'sačuvao sačuvala sačuvali sačuvana sačuvanu potvrdio potvrdila potvrdili potvrđena potvrđenu',
  'uneo unela uneli uneta unetu izabrao izabrala izabrali izabrana izabranu',
].flatMap(words=>normalized(words).split(' ')))
function addressTopic(value:string,raw:string) {
  return value.length<=160 && /^[\p{L} ,]+[?!.]*$/u.test(value.trim()) && /\badres[aeiu]\b/.test(raw) &&
    raw.split(/[\s,.!?]+/).every(word=>!word || topicWords.has(word)) && !privacyReason(value,'assistant')
}

/** Exact locations are private to a location-enabled task turn. Neither
 * profile interviews nor public text can opt in by mentioning an address. */
export function scrubInterviewText(value: string, context?: InterviewPrivacy): ReturnType<typeof scrubPublicText> {
  value=separateContact(value)
  if (context?.role === 'NEED' && context.locationAllowed === true) return permittedTaskTurn(value)
  const base = scrubPublicText(value)
  const raw = normalized(value)
  if (context?.role==='NEED' && addressTopic(value,raw)) return {text:value,removed:[]}
  const street = base.removed.includes('PRIVATE_ADDRESS') || containsStreet(raw) || bareStreet.test(raw)
  const detail=entryDetail.test(raw)
  const contactOnly=!street && !detail && base.removed.includes('CONTACT')
  if (!street && !detail && (!contactOnly || base.text)) return base
  if (!base.removed.length && onlyConditions(value,raw)) return base
  const parts = value.normalize('NFC').trim().split(/(?<!\d),|,(?!\d)|[;!?\r\n]+|(?<!\bul)(?<!\bbul)(?<!\bbr)(?<!ул)(?<!бул)(?<!бр)\.(?=\s|$)(?!\s+(?:sprat|спрат))/iu)
    .map(part => part.trim().replace(/ +/g,' ')).filter(Boolean).flatMap(separateStreet).flatMap(afterStreet)
  const kept: string[] = []
  let dropped = false
  let continuation=false
  for (const [i,part] of parts.entries()) {
    const hidden:boolean=continuation
    const line=normalized(part)
    continuation=incompleteSecret.test(key(line)) || (hidden && /^[\d ./+-]+$/.test(line))
      || ((addressMarker.test(line) || inflectedSquare.test(line)) && !numberedStreet(line))
    if (!hidden && ((!i && safeOpening(part)) || (!dropped && knownTown(part)) || safeCarryingPart(part) || measuredClause(part)
        || (i === parts.length - 1 && /^[\p{L} ]+$/u.test(part) && safeWhen.test(fold(part))))) {
      kept.push(part)
      continue
    }
    dropped = true
  }
  const removed = new Set(base.removed)
  if (dropped && !contactOnly) removed.add(street ? 'PRIVATE_ADDRESS' : 'PRIVATE_DATA')
  if (hasContact(value)) removed.add('CONTACT')
  const text = kept.join(', ') + (kept.length && value.trimEnd().endsWith('.') ? '.' : '')
  const reason = privacyReason(text)
  if (reason) {
    removed.add(reason)
    return {text:'', removed:[...removed]}
  }
  return {text:hasContact(text) ? '' : text, removed:[...removed]}
}
