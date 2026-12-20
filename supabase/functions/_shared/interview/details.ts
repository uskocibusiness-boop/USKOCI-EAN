import { isCurrencyCode, isLanguage, isMarketCode, type CurrencyCode } from '../region/markets.ts'
import { MAX_PEOPLE, parseMoney } from '../region/money.ts'
import { sources } from '../places/data.ts'
import { names, searchKey } from '../places/names.ts'
import { neighborhoods } from '../places/anchor.ts'
import { numeric } from './schedule.ts'
import { amountContrast, revisedQuantity } from './quantities.ts'
import { clean, correction, fold, hasContact, key, risk } from './text.ts'
import type { Capacity, InterviewFacts, InterviewInput, Mode, ServicePlan } from './types.ts'
import type { Message } from './messages.ts'

const denominations: Record<string, CurrencyCode> = {
  rsd: 'RSD', din: 'RSD', dinar: 'RSD', dinara: 'RSD', dinari: 'RSD', dinars: 'RSD',
  eur: 'EUR', euro: 'EUR', evro: 'EUR', evra: 'EUR', eura: 'EUR', '€': 'EUR', evrov: 'EUR',
  bam: 'BAM', km: 'BAM', maraka: 'BAM', marke: 'BAM',
  den: 'MKD', mkd: 'MKD', denari: 'MKD', denara: 'MKD', all: 'ALL', leke: 'ALL', lek: 'ALL',
}
const offers = /\b(?:ponud[aeu]|ponudama|ponude cenu|ponudb[aeo]|ponudi|ofert[ae]|offers?|quotes?|bids?)\b/
const hour = /\b(?:po satu|po satu rada|po casu|na sat|za sat|satnica|po uri|na uro|na cas|po cas|per ore|per hour|hourly|an hour)\b|\/\s*(?:h|sat|cas|hour)\b/
const person = /\b(?:po osobi|po coveku|po covjeku|po radniku|po licu|svakom|svakoj|svakome|svako|za svakoga?|na osebo|po lice|per person|per worker|each)\b/
const total = /\b(?:ukupno|ukupan (?:budzet|iznos)|ukupna (?:cena|cijena)|za (?:sve|oboje|obojicu|obe osobe|obje osobe|oba radnika|njih (?:dvoje|dvojicu|troje|cetvoro))|sve zajedno|sve skupa|skupaj|vkupno|gjithsej|total|altogether|in all|for (?:both|everyone|the whole team))\b/

const labels = Object.keys(denominations).join('|')
const amountPattern = '(?:\\d{1,3}(?:[ \\u00a0\\u202f]\\d{3})+|\\d+)(?:[.,]\\d+)*'
const rangeStart = /\d\s*(?:do|to|deri|ili|or|ose|[-−–—/×x])\s*$/
// A trailing “do 12” can be a deadline after a price or a head count.
const rangeEnd = /^\s*(?:ili|or|ose|[-−–—/×x])\s*\d/
const insteadOf = /\b(?:umesto|umjesto|namesto|instead of|ne vend te)\b/
const priceWithBasis = new RegExp('(?:^|[\\s,])(' + amountPattern + ')\\s*,?\\s*(?:' +
  [hour,person,total].map(re => re.source).join('|') + ')')
const basisThenPrice = new RegExp('(?:^|\\s)(?:' + [hour,person,total].map(re => re.source).join('|')
  + ')\\s*[:,]?\\s*(' + amountPattern + ')(?=\\s*(?:[.!?;](?!\\d)|$))')
const explicitEach = new RegExp('(?:^|\\b(?:osob[ae]|ljudi|radnik\\w*|majstor\\w*|covje?k\\w*)\\s*,?\\s+)po\\s+(' + amountPattern + ')\\s*[.!]?$')
const byItem = /\b(?:ormar\w*|kutij\w*|komad\w*|paket\w*|stranic\w*|kvadrat\w*|kg|m2|m²)\s+po\s*$/
const thousands = /\b(\d{1,3}|[a-z]{2,10})\s+(?:hiljad[aeu]|iljad[ai]|tisuc[aeu]?|tisoc|mije|thousand)\b/g
export function hasPriceBasis(normalized: string): boolean {
  return hour.test(normalized) || person.test(normalized) || total.test(normalized)
}

export function expandThousands(value: string): string {
  return value.replace(thousands, (whole: string, word: string) => {
    const number = numeric(word)
    return /^[1-9]\d{0,2}$/.test(number) ? String(Number(number) * 1000) : whole
  })
}

const pattern = new RegExp('(?<![\\d.,])(' + amountPattern + ')\\s*(' + labels + ')(?![a-z])|(?<![a-z])(' + labels + ')\\s*(' + amountPattern + ')(?!\\d|[.,]\\d)', 'g')

export function readPrice(text: string, input: InterviewInput, facts: InterviewFacts, answer = false): Message | undefined {
  const { language, currency } = input
  if (!isCurrencyCode(currency) || !isLanguage(language)) return 'currency'
  const stated = fold(text)
  const expanded = expandThousands(stated)
  const flat = revisedQuantity(expanded).replace(/\b(cena|cijena|budzet|iznos|price|budget)\s+(?:sada|sad|ipak|now|ostaje|neka bude)\s+/g,'$1 ')
  const hits = [...flat.matchAll(pattern)].filter(hit => {
    const code = hit[2] ?? hit[3]
    if (code !== 'km') return true
    if (currency !== 'BAM') return false
    return !/\b(?:udaljen|radijus|radijusu|krugu|okolina|radius|prevoz|ruta|put|kilomet)\w*\b/.test(flat.slice(Math.max(0, hit.index - 30), hit.index))
  })
  const contextual = /\b(?:cena|cijena|budzet|placam|nudim|dajem|iznos|plata|price|budget|pay|paying|placilo|cmimi|plakam|satnica|svako|svakome?|svakoj|po osobi|po satu)\s*(?:je|od|is|:)?\s*(\d+(?:[.,]\d+)*)\b(?![.,]\d|\s*(?:osob\w*|ljudi|covje?k\w*|radnik\w*|majstor\w*|sat\w*|km|kg|m2|m²|komad\w*|kutij\w*|ormar\w*|stvari|boxes|items|pages|people|hours|workers|dana))/.exec(flat)
  const bare = facts.services.length && (!facts.priceMode || answer) ? /^\s*(\d+(?:[.,]\d+)*)\s*[.!]?$/.exec(flat) : null
  const pair = facts.priceMode === 'MY_PRICE' && facts.price ? amountContrast(flat) : undefined
  const compared = pair && parseMoney(pair.previous,currency,language)?.minor === facts.price?.minor
    && Number(pair.previous) !== facts.people ? pair.next : undefined
  const wantsOffers = offers.test(flat) && !/\b(?:bez|necu|ne zelim|no|without|not)\s+(?:ponud\w*|offers?|quotes?)\b/.test(flat)
  const marker = flat.search(insteadOf)
  const picked = hits.length === 2 && marker > hits[0]!.index && marker < hits[1]!.index ? hits[0] : hits.at(-1)
  const unitPrice = priceWithBasis.exec(flat) ?? basisThenPrice.exec(flat)
  const each = (facts.people ?? 1) > 1 ? explicitEach.exec(flat) : null
  const rounded = facts.priceMode === 'MY_PRICE' && expanded !== stated
    ? /^(?:ipak|neka (?:ipak )?bude|actually)\s+(\d+)\s*[.!]?$/.exec(flat) : null
  const amountText = picked ? picked[1] ?? picked[4] : contextual?.[1] ?? unitPrice?.[1] ?? bare?.[1] ?? each?.[1] ?? rounded?.[1] ?? compared
  if (/\b(?:usd|gbp|chf|dolar\w*)\b|[$£]/.test(flat)) return 'currency'
  if (picked && denominations[picked[2] ?? picked[3]!] !== currency) return 'currency'
  if (picked && byItem.test(flat.slice(0, picked.index))) return 'price'
  if (hits.length > 1 && !correction.test(flat)) return 'price'
  if (wantsOffers && amountText && !correction.test(flat)) return 'price'
  if (wantsOffers && (!amountText || flat.search(offers) > (picked?.index ?? -1))) {
    facts.priceMode = 'OFFERS'
    delete facts.price
    delete facts.priceBasis
    return
  }
  const basis = [hour.test(flat), person.test(flat), total.test(flat)]
  if ((basis[2] && basis[1]) || (basis[2] && basis[0])) return 'priceBasis'
  if (amountText) {
    const hit = picked ?? contextual ?? unitPrice ?? bare ?? each ?? rounded
    if (hit && (rangeStart.test(flat.slice(0, hit.index))
      || rangeEnd.test(flat.slice(hit.index + hit[0].length))
      || /[-−–—]\s*$/.test(flat.slice(0, hit.index)))) return 'price'
    const amount = parseMoney(amountText, currency, language)
    if (!amount) return 'price'
    facts.priceMode = 'MY_PRICE'
    facts.price = amount
    if (facts.people === 1 && !facts.priceBasis) facts.priceBasis = 'TOTAL'
  }
  if (facts.priceMode === 'MY_PRICE') {
    if (basis[0]) facts.priceBasis = 'HOURLY'
    else if (basis[1] || each || (picked && (facts.people ?? 1) > 1 && /\bpo\s*$/.test(flat.slice(0, picked.index)))) facts.priceBasis = 'PER_PERSON'
    else if (basis[2]) facts.priceBasis = 'TOTAL'
  }
}

export function readPeople(text: string): number | undefined {
  const raw = revisedQuantity(numeric(text))
  const result = /\b(\d{1,4})\s*(?:ljudi|ljude|osob[aeu]|radnik\w*|majstor\w*|covek\w*|covjek\w*|ljud[ei]|oseb\w*|lugje|luge|lic[ae]|punetore?|persona|people|persons?|workers?|helpers?|movers?)\b/.exec(raw)
    ?? /\b(?:broj ljudi|tim od|ekipa od|potrebno ljudi|people|workers|team of)\s*[:=]?\s*(\d{1,4})\b(?![.,]\d|\s*(?:sat\w*|h|min\w*|kg|km|m2|m²|hours?|days?|dana|kutij\w*|boxes|rsd|eur|din\w*)\b)/.exec(raw)
  if (result) {
    const before = raw.slice(0,result.index)
    const after = raw.slice(result.index + result[0].length)
    if (rangeStart.test(before) || rangeEnd.test(after)
      || /^\s*(?:do|to|deri)\s+\d+\s*(?:osob|ljud|radnik|covje?k|people|workers)/.test(after)
      || /\b(?:izmedju|between|med)\s+\d+\s+(?:i|and|in)\s*$/.test(before)
      || /\b(?:najmanje|najvise|barem|minimum|maximum|at least|at most)\s*$/.test(before)) return 0
    const replacement = /\b(?:ne|not)\s*$/.test(before)
      ? /^\s*,?\s*(?:nego|vec|but)\s+(\d+)(?!\d)(?=\s*(?:$|[,.;!]|osob|ljud|radnik|covje?k|people|workers))/.exec(after)
      : undefined
    if (!replacement && /\b(?:ne|nije|nisu|not|no|nuk|jo|bez|without)\s*$/.test(before)) return 0
    const count = Number(replacement?.[1] ?? result[1])
    return count >= 1 && count <= MAX_PEOPLE ? count : 0
  }
  // Collectives also count children and sets of objects (“dvoje vrata”).
  // Only treat them as a hiring quantity when the clause supports it.
  const countWords = /\b(dvoje|dvojica|dvojicu|dvojice|troje|trojica|trojicu|trojice|cetvoro|cetvorica|petoro|sestoro)\b(?=\s*(?:$|[,;.!?]|(?:ljudi|osob\w*|radnik\w*|majstor\w*|da|za|u|na|po|od|iz|sutra|danas|treba\w*)\b))/.exec(raw)
  if (countWords && !/\b(?:za njih|ne treba|ne zelim|nikako)\s*$/.test(raw.slice(0,countWords.index))) {
    return ({ d: 2, t: 3, c: 4, p: 5, s: 6 } as Record<string, number>)[countWords[1]![0]!]
  }
  return undefined
}

export function readRadius(text: string): number | undefined {
  const match = /(?:^|\s)(-?\d+(?:[,.]\d+)?)\s*(?:km|kilomet\w*)\b/.exec(revisedQuantity(fold(text)))
  if (!match) return
  if (rangeStart.test(match.input.slice(0,match.index)) || rangeEnd.test(match.input.slice(match.index + match[0].length))) return 0
  const value = Number(match[1]!.replace(',', '.'))
  return Number.isInteger(value) && value >= 1 && value <= 500 ? value : 0
}

const remote = /\b(?:bez dolaska|na daljinu|na daljavo|daljinski|na dalecina|od kuce|od doma|online|onlajn|on line|preko interneta|preko neta|preko spleta|ne distance|nga shtepia|remotely|remote|virtually|from home|shipping|postom|kurir\w*)\b/
const onsite = /\b(?:na terenu|na licu mesta|na licu mjesta|uzivo|licno|na lokaciji|dolazim|po kucama|kod mene|kod vas|kod tebe|kod klijenta|na domu|v zivo|na lice mesto|vo zivo|ne terren|ne vend|in person|on site|onsite|at my home)\b/
const personalRole = /\b(?:privatno|kao fizicko lice|fizicko lice|u svoje ime|kao pojedinac|zasebno|si individ|privatisht|privately|as an individual|private individual|personal capacity)\b/
const commercialRole = /\b(?:poslovno|firma|preko firme|kao firma|preduzetnik\w*|poduzetnik\w*|obrt\w*|kao pravno lice|pravno lice|kot podjetje|prek podjetja|delovno|preku firma|kako firma|si biznes|biznes|as a business|as a company|business|commercially)\b/

const exactAmount = new RegExp('^' + amountPattern + '\\s*(?:' + labels + ')?\\s*(?:'
  + [hour,person,total].map(re => re.source).join('|') + ')?$')

/** Only use after parsing and equality checks. Match a complete reply, never
 * a substring in a longer message that might introduce another condition. */
export function standaloneValue(value: string, facts: InterviewFacts, parsedAmount: boolean): boolean {
  const full = (pattern: RegExp) => pattern.exec(value)?.[0] === value
  if (parsedAmount && exactAmount.test(value)) return true
  if (facts.priceMode === 'MY_PRICE' && [hour,person,total].some(full)) return true
  if (facts.priceMode === 'OFFERS' && full(offers)) return true
  if (facts.services.some(service => service.capacity) && (full(personalRole) || full(commercialRole))) return true
  return facts.services.some(service => service.modes.length) && (full(remote) || full(onsite))
}

// Match the local scope of a negation. “No longer on site, now online”
// asserts just the latter, while “both on site and online” retains both.
const negated = /\b(?:ne|ni|nisam|nije|nemoj|not|no longer|bez|brez|nuk|jo|without)(?:\s+(?:vise|vec|me|anymore|working|radim|nudim|kao))?\s*$/
function asserted(pattern: RegExp, words: string): boolean {
  if (!pattern.test(words)) return false
  for (const match of words.matchAll(new RegExp(pattern.source, 'g'))) {
    if (!negated.test(words.slice(0, match.index))) return true
  }
  return false
}

export function readModes(text: string): Mode[] {
  // Meeting to exchange an item says nothing about where the work is done.
  const words = key(text).replace(/\b(?:licno (?:preuzimanje|preuzimam|predajem|vracam)|preuzimam licno|in person (?:pickup|pick up|handoff|drop off))\b/g, ' ')
  const modes: Mode[] = []
  if (asserted(onsite, words)) modes.push('ON_SITE')
  if (asserted(remote, words)) modes.push('REMOTE')
  return modes
}

export function readCapacity(text: string): Capacity | 'unclear' | undefined {
  // The subject of the service does not imply the provider's legal capacity.
  const words = key(text).replace(/\b(?:poslovno (?:savetovanje|savjetovanje|planiranje)|business (?:consulting|english|writing|advice))\b/g, ' ')
  const personal = asserted(personalRole, words)
  const commercial = asserted(commercialRole, words)
  if (personal && commercial) return 'unclear'
  if (personal) return 'PRIVATE'
  if (commercial) return 'BUSINESS'
}

// Use the same GeoNames list and inflections as the map. Keep only names as
// hints. Market, place ID and pin are confirmed separately in the review.
const municipality = new Map<string, string>()
const longest = new Map<string, number>()
const localNames = new Map<string, string>()
const localStarts = new Set<string>()
const qualifiers = new Map<string, { label: string; base: string }>()
const districtParents = new Map<string, string>()
const placeIds = new Map<string, string>()
for (const entry of neighborhoods) {
  districtParents.set(entry.label,entry.placeId)
  for (const variant of [entry.label,...entry.aliases]) {
    const local = searchKey(variant)
    const [first,second] = local.split(' ')
    localStarts.add(first!)
    localNames.set(local,entry.label)
    // When two districts share a noun, its second occurrence may be
    // implicit: "sa Stare na Novu Detelinaru".
    const base = second && localNames.get(second)
    if (base && entry.label.endsWith(' ' + base)) qualifiers.set(first!,{ label: entry.label,base })
  }
}
for (const [id, market, name, , , alternate] of sources) {
  const canonical = market === 'MK' && alternate ? alternate : name
  placeIds.set(canonical,'gn:' + id)
  const options = names[id]
  for (const word of [name, alternate, ...Object.values(options?.labels ?? {}), ...options?.aliases ?? []]) {
    if (!word) continue
    const normalized = searchKey(word)
    const parts = normalized.split(' ')
    municipality.set(normalized, canonical)
    longest.set(parts[0]!, Math.max(parts.length, longest.get(parts[0]!) ?? 0))
  }
}

const countries: Record<string, RegExp> = {
  RS: /\b(?:srbija|srbiji|srbiju|srbijom|srbije|serbia|rs)\b/, BA: /\b(?:bih|bosn[aui]|bosnia|ba)\b/,
  HR: /\b(?:hrvatsk\w*|croatia|hr)\b/, SI: /\b(?:slovenij\w*|slovenia|si)\b/,
  ME: /\b(?:crn[aoue] gor\w*|montenegro|cg)\b/, MK: /\b(?:makedonij\w*|macedonia|mk)\b/,
  AL: /\b(?:albanij\w*|albania|shqiperi|al)\b/,
}

export function placeName(value: string): string | undefined {
  if (!clean(value, 120) || hasContact(value) || risk(value) || !/\p{L}/u.test(value)
    || !/^[\p{L}\p{M}\d ./’'-]+$/u.test(value)) return
  const normalized = key(value)
  if (Object.values(countries).some(pattern => pattern.exec(normalized)?.[0] === normalized)) return
  const lookup = searchKey(value)
  return localNames.get(lookup) ?? municipality.get(lookup) ?? value.trim()
}

// “Liman i Detelinara” contains a conjunction. “Liman 2 osobe” is a
// headcount. Neither expression refers to a numbered part of Liman.
function neighborhoodAt(words: string[], offset: number) {
  const first = searchKey(words[offset]!)
  if (!localStarts.has(first)) return
  const second = words[offset+1] ?? ''
  const next = words[offset+2] ?? ''
  const pair = localNames.get(first + ' ' + searchKey(second))
  if (pair) {
    const conjunction = searchKey(second) === 'i' && !!next && !/[,.;:!?]/.test(next)
      && (second !== 'I' || localNames.has(searchKey(next)) || /^(?:na|u|do|sa|iz|od)$/.test(key(next)))
    const quantity = /^\d+$/.test(numeric(second)) && (
      /^(?:osob\w*|ljudi|radnik\w*|majstor\w*|covek\w*|sata?|sati|dana?|km|rsd|din\w*|evra|eur|m2|kvadrat\w*|sprat\w*|ormar\w*|kutij\w*|people|workers?)$/.test(key(next))
      || (/^[.,:]$/.test(next) && /^\d/.test(words[offset+3] ?? '')))
    if (!conjunction && !quantity) return { label: pair, length: 2 }
  }
  const qualifier = qualifiers.get(first)
  if (qualifier && /^(?:i|do|na|ka|za|nego)$/.test(key(second))) {
    const other = localNames.get(searchKey(next + ' ' + (words[offset+3] ?? '')))
    if (other?.endsWith(' ' + qualifier.base)) return { label: qualifier.label, length: 1 }
  }
  const label = localNames.get(first)
  return label ? { label, length: 1 } : undefined
}

export function distinctPlaces(candidates: string[]): string[] {
  const unique = [...new Set(candidates)]
  const parents = new Set(unique.map(label => districtParents.get(label)).filter(Boolean))
  return parents.size ? unique.filter(label => !parents.has(placeIds.get(label))) : unique
}

export function readPlaces(text: string, answer = false): string[] {
  const raw = text.trim().replace(/[!?.,]+$/u, '')
  const candidates: string[] = []
  const words = raw.replace(/(?<=\p{L})-(?=\p{L})/gu,' ').match(/[\p{L}\p{M}\d'’-]+|[,.!;:?]/gu) ?? []
  const prep = /^(?:u|iz|od|do|za|na|v|vo|in|at|from|to|ne|nga|deri|grad|mesto|mjesto|lokacija|podrucje|oblast|city|location|area|kod|sa|opstin[aeiu]|opcin[aeiu]|obcin[aeiu])$/
  const stop = /^(?:i|ali|pa|te|od|do|iz|u|v|na|za|sa|s|oko|po|kod|opstin[aeiu]|opcin[aeiu]|obcin[aeiu]|danas|sutra|prekosutra|uskoro|fleksibilno|hitno|radim|nudim|privatno|poslovno|treba|trebam|online|onlajn|najkasnije|ponude|zelim|samo|bez|uz|ukupno|from|to|at|by|on|for|and|in|before|after|tomorrow|today|flexible|offers|business|privately|neser|utre|jutri|vo|rsd|din|eur|bam|mkd|all|km|radijusu|krugu|radijus|radius|osobe|ljudi|sat|sata|sati|hours?)$/
  const nonPlaces = /^(?:terenu|terren|daljinu|daljavo|dalecina|distance|licu|mestu|licno|domu|kuci|satu|sve|roku|ceni|cijeni|sobi|stanu|dogovoru|radu|dogovor|vikend|ponedeljak|utorak|sredu|cetvrtak|petak|subotu|nedelju|osobi|person|site|home|hours|monday|tuesday|wednesday|thursday|friday|saturday|sunday|vreme|jutro|ujutru)$/
  for (let i = 0; i < words.length; i++) {
    const previous = key(words[i - 1] ?? '')
    const current = key(words[i]!)
    if (!current || !/[a-z]/.test(current) || nonPlaces.test(current) || stop.test(current)) continue
    const local = neighborhoodAt(words,i)
    if (local) {
      candidates.push(local.label)
      i += local.length - 1
      continue
    }
    if (/^(?:naselj[aeu]|kvart[au]?|kraj[au]?)$/.test(current) && words[i+1] && neighborhoodAt(words,i+1)) continue
    const contextual = prep.test(previous) || (answer && i === 0)
      || (candidates.length > 0 && /^(?:i|and|in|dhe)$/.test(previous))
    // “nisu potrebne merdevine” and “bar dve osobe” are ordinary phrases.
    // Keep Niš/Bar available after a place preposition or as an exact answer.
    if (current === 'nisu' && !/^(?:u|ka|prema|pri|v|in)$/.test(previous)
      && !/[šш]/iu.test(words[i]!) && words.length > 1) continue
    if (current === 'bar' && /^\d+$/.test(numeric(words[i+1] ?? ''))) continue
    // "KG" is a local abbreviation, "40 kg" is a weight. Several names
    // are ordinary adjectives or nouns, especially at the start of a turn.
    if (current === 'kg' && (!contextual || /\d/.test(previous))) continue
    const capitalized = /^\p{Lu}/u.test(words[i]!)
    if (/^(?:bar|visoko|plav|pale|centar|aerodrom|bor|manastir)$/.test(current)
      && words.length > 1 && !(contextual && capitalized) && !(answer && i === 0)
      && !/^(?:u|iz|od|do|na|vo|v|in|from|to|grad|lokacija)$/.test(previous)) continue
    const afterBreak = !i || /[,;:]/.test(words[i - 1] ?? '')
    let matched = false
    if (contextual || afterBreak || capitalized) {
      const length = longest.get(searchKey(words[i]!).split(' ')[0]!) ?? 0
      // Internal prepositions belong to names such as “Petrovac na Moru”.
      for (let n = Math.min(length,words.length-i); n > 0; n--) {
        const phrase = words.slice(i,i+n).join(' ')
        if (/[,;:.!?]/.test(phrase)) continue
        const known = municipality.get(searchKey(phrase))
        if (known) {
          candidates.push(known)
          i += n - 1
          matched = true
          break
        }
      }
    }
    if (!matched && contextual && (answer || capitalized)) {
      const parts: string[] = []
      for (let j = i; j < words.length && j < i + 8; j++) {
        const fragment = words[j]!
        const term = key(fragment)
        if (!term || stop.test(term) || (/^\d+$/.test(term) && (j === i || stop.test(key(words[j + 1] ?? ''))))) break
        parts.push(fragment)
      }
      if (!parts.length) continue
      const place = placeName(parts.join(' '))
      if (place) candidates.push(place)
      i += parts.length - 1
    }
  }
  // A city qualifying one or both districts is context, not a third stop.
  // Preserve explicit endpoints or comparisons until the requested edit
  // has been applied (e.g. "Novi Sad umesto Detelinare").
  const normalized = key(raw)
  if (candidates.length === 2 && (/\b(?:umesto|umjesto|nego|a ne|instead of|but|zameni|replace)\b/.test(normalized)
    || /\b(?:od|iz|sa|s|from) .+ (?:do|to) /.test(normalized))) {
    return [...new Set(candidates)]
  }
  return distinctPlaces(candidates)
}

export function readHandoff(text: string, market: string, places: string[], pending = false): ServicePlan['handoff'] {
  const raw = key(text)
  if (/\b(?:nema predaje|bez predaje|digitalno|bez slanja|bez preuzimanja|no handoff|digital only|no shipping)\b/.test(raw)) return { required: false }
  const shipping = /\b(?:saljem|slanje|dostava|postom|kurir\w*|po posti|po posta|poste|shipping|ship|courier|by post)\b/.test(raw)
  const local = /\b(?:licna predaja|licno preuzimanje|preuzimanje|preuzimam|predajem|predaja|primopredaja|pickup|pick up|drop off|local exchange|in person handoff|osebni prevzem|licno prezemanje)\b/.test(raw)
  if (!(shipping || local || pending) || !isMarketCode(market)) return
  const result: NonNullable<ServicePlan['handoff']> = { required: true }
  // “si individ / si biznes” declares capacity in Albanian, not shipping to SI.
  const destinations = raw.replace(/\bsi (?:individ|biznes)\b/g, ' ')
  const named = Object.entries(countries).filter(([, reg]) => reg.test(destinations)).map(([code]) => code)
  if (pending && !shipping && !local && !named.length && !places.length) return
  if ((shipping || (pending && !local)) && named.length > 0) result.shippingCountries = named
  else if (shipping && /\b(?:unutar zemlje|u zemlji|sirom zemlje|domace|domestic|nationally)\b/.test(raw)) result.shippingCountries = [market]
  if ((local || (pending && !shipping && !named.length)) && places[0] && !/\d/.test(places[0])) {
    result.localExchange = { countryCode: named[0] ?? market, city: places[0] }
  }
  return result
}
