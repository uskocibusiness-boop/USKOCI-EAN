import { isCurrencyCode, isLanguage, isMarketCode, type CurrencyCode } from '../region/markets.ts'
import { MAX_PEOPLE, parseMoney } from '../region/money.ts'
import { numeric } from './schedule.ts'
import { clean, correction, fold, hasContact, key, risk } from './text.ts'
import type { Capacity, InterviewFacts, InterviewInput, Mode, ServicePlan } from './types.ts'
import type { Message } from './messages.ts'

const denominations: Record<string, CurrencyCode> = {
  rsd: 'RSD', din: 'RSD', dinar: 'RSD', dinara: 'RSD', dinari: 'RSD',
  eur: 'EUR', euro: 'EUR', evro: 'EUR', evra: 'EUR', eura: 'EUR', '€': 'EUR', evrov: 'EUR',
  bam: 'BAM', km: 'BAM', maraka: 'BAM', marke: 'BAM',
  den: 'MKD', mkd: 'MKD', denari: 'MKD', denara: 'MKD', all: 'ALL', leke: 'ALL', lek: 'ALL',
}
const offers = /\b(?:ponud[aeu]|ponudama|ponude cenu|ponudb[aeo]|ponudi|ofert[ae]|offers?|quotes?|bids?)\b/
const hour = /\b(?:po satu|po satu rada|po casu|na sat|za sat|satnica|po uri|na uro|na cas|po cas|per ore|per hour|hourly|an hour)\b|\/\s*(?:h|sat|cas|hour)\b/
const person = /\b(?:po osobi|po coveku|po covjeku|po radniku|svakom|svakoj|svakome|za svakog|na osebo|po lice|per person|per worker|each)\b/
const total = /\b(?:ukupno|za sve|sve zajedno|sve skupa|skupaj|vkupno|gjithsej|total|altogether|in all)\b/

const labels = Object.keys(denominations).join('|')
const amountPattern = '(?:\\d{1,3}(?:[ \\u00a0\\u202f]\\d{3})+|\\d+)(?:[.,]\\d+)*'
const pattern = new RegExp('(?<![\\d.,])(' + amountPattern + ')\\s*(' + labels + ')(?![a-z])|(?<![a-z])(' + labels + ')\\s*(' + amountPattern + ')(?!\\d|[.,]\\d)', 'g')

export function readPrice(text: string, input: InterviewInput, facts: InterviewFacts): Message | undefined {
  const { language, currency } = input
  if (!isCurrencyCode(currency) || !isLanguage(language)) return 'currency'
  const flat = fold(text)
  const hits = [...flat.matchAll(pattern)].filter(hit => {
    const code = hit[2] ?? hit[3]
    if (code !== 'km') return true
    if (currency !== 'BAM') return false
    return !/\b(?:udaljen|radijus|radijusu|krugu|okolina|radius|prevoz|ruta|put|kilomet)\w*\b/.test(flat.slice(Math.max(0, hit.index - 30), hit.index))
  })
  const contextual = /\b(?:cena|cijena|budzet|placam|nudim|dajem|iznos|plata|price|budget|pay|paying|placilo|cmimi|plakam)\s*(?:je|od|is|:)?\s*(\d+(?:[.,]\d+)*)\b(?!\s*(?:osob\w*|ljudi|sati|sata|km|m2|m²|people|hours|dana))/.exec(flat)
  const bare = facts.services.length && !facts.priceMode ? /^\s*(\d+(?:[.,]\d+)*)\s*[.!]?$/.exec(flat) : null
  const wantsOffers = offers.test(flat) && !/\b(?:bez|necu|ne zelim|no|without|not)\s+(?:ponud\w*|offers?|quotes?)\b/.test(flat)
  const picked = hits.at(-1)
  const unitPrice = /(?:^|[\s,])(\d+(?:[.,]\d+)*)\s*(?:po (?:satu|osobi|radniku|coveku|covjeku|uri|licu)|svakom|svakoj|ukupno|za sve|skupaj|vkupno|gjithsej|total|each|per person|per hour|hourly)\b/.exec(flat)
  const amountText = picked ? picked[1] ?? picked[4] : contextual?.[1] ?? unitPrice?.[1] ?? bare?.[1]
  if (/\b(?:usd|gbp|chf|dolar\w*)\b|[$£]/.test(flat)) return 'currency'
  if (picked && denominations[picked[2] ?? picked[3]!] !== currency) return 'currency'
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
    if (picked && /(?:[-−]|\d\s*(?:do|to|ili|or))\s*$/.test(flat.slice(0, picked.index))) return 'price'
    const amount = parseMoney(amountText, currency, language)
    if (!amount) return 'price'
    facts.priceMode = 'MY_PRICE'
    facts.price = amount
    if (facts.people === 1 && !facts.priceBasis) facts.priceBasis = 'TOTAL'
  }
  if (facts.priceMode === 'MY_PRICE') {
    if (basis[0]) facts.priceBasis = 'HOURLY'
    else if (basis[1] || (picked && (facts.people ?? 1) > 1 && /\bpo\s*$/.test(flat.slice(0, picked.index)))) facts.priceBasis = 'PER_PERSON'
    else if (basis[2]) facts.priceBasis = 'TOTAL'
  }
}

export function readPeople(text: string): number | undefined {
  const raw = numeric(text)
  const result = /\b(\d{1,4})\s*(?:ljudi|ljude|osob[aeu]|radnik\w*|majstor\w*|covek\w*|covjek\w*|ljud[ei]|oseb\w*|lugje|luge|lic[ae]|punetore?|persona|people|persons?|workers?|helpers?|movers?)\b/.exec(raw)
    ?? /\b(?:broj ljudi|nas|potrebno ljudi|people|workers)\s*[:=]?\s*(\d{1,4})\b/.exec(raw)
  if (result) {
    const count = Number(result[1])
    return count >= 1 && count <= MAX_PEOPLE ? count : 0
  }
  const countWords = /\b(dvoje|dvojica|dvojicu|dvojice|troje|trojica|trojicu|trojice|cetvoro|cetvorica|petoro|sestoro)\b/.exec(raw)
  if (countWords) return ({ d: 2, t: 3, c: 4, p: 5, s: 6 } as Record<string, number>)[countWords[1]![0]!]
  return undefined
}

export function readRadius(text: string): number | undefined {
  const match = /(?:^|\s)(-?\d+(?:[,.]\d+)?)\s*(?:km|kilomet\w*)\b/.exec(fold(text))
  if (!match) return
  const value = Number(match[1]!.replace(',', '.'))
  return Number.isInteger(value) && value >= 1 && value <= 500 ? value : 0
}

export function readModes(text: string): Mode[] {
  const words = key(text)
  const remote = /\b(?:bez dolaska|na daljinu|na daljavo|daljinski|na dalecina|od kuce|od doma|online|onlajn|on line|preko interneta|preko neta|preko spleta|ne distance|nga shtepia|remotely|remote|virtually|from home|shipping|postom|kurir\w*)\b/
  const onsite = /\b(?:na terenu|na licu mesta|na licu mjesta|uzivo|licno|na lokaciji|dolazim|po kucama|kod mene|kod vas|kod tebe|kod klijenta|na domu|v zivo|na lice mesto|vo zivo|ne terren|ne vend|in person|on site|onsite|at my home)\b/
  const modes: Mode[] = []
  if (onsite.test(words) && !/\b(?:ne|bez|not)\s+(?:na terenu|uzivo|on site|in person)\b/.test(words)) modes.push('ON_SITE')
  if (remote.test(words) && !/\b(?:ne|bez|not)\s+(?:na daljinu|online|remote|onlajn)\b/.test(words)) modes.push('REMOTE')
  return modes
}

export function readCapacity(text: string): Capacity | 'unclear' | undefined {
  // The subject of the service does not imply the provider's legal capacity.
  const words = key(text).replace(/\b(?:poslovno (?:savetovanje|savjetovanje|planiranje)|business (?:consulting|english|writing|advice))\b/g, ' ')
  const personal = /\b(?:privatno|kao fizicko lice|fizicko lice|u svoje ime|kao pojedinac|zasebno|si individ|privatisht|privately|as an individual|private individual|personal capacity)\b/.test(words)
  const commercial = /\b(?:poslovno|firma|preko firme|kao firma|preduzetnik\w*|poduzetnik\w*|obrt\w*|kao pravno lice|pravno lice|kot podjetje|prek podjetja|delovno|preku firma|kako firma|si biznes|biznes|as a business|as a company|business|commercially)\b/.test(words)
  if (personal && commercial) return 'unclear'
  if (personal && !/\b(?:ne|nisam|not)\s+(?:privatno|privately)\b/.test(words)) return 'PRIVATE'
  if (commercial && !/\b(?:ne|nisam|not)\s+(?:poslovno|as a business)\b/.test(words)) return 'BUSINESS'
}

const towns = [
  'Beograd|beogradu|beograda|belgrade', 'Novi Sad|novom sadu|novog sada|novi sadu', 'Niš|nisu|nisa',
  'Subotica|subotici|subotice|suboticu', 'Kragujevac|kragujevcu|kragujevca', 'Zemun|zemunu|zemuna',
  'Novi Beograd|novom beogradu|novog beograda', 'Pančevo|pancevu|panceva', 'Zrenjanin|zrenjaninu|zrenjanina',
  'Čačak|cacku|cacka', 'Kraljevo|kraljevu|kraljeva', 'Leskovac|leskovcu|leskovca', 'Šabac|sapcu|sapca',
  'Sarajevo|sarajevu|sarajeva', 'Banja Luka|banjoj luci|banja luci|banje luke|banju luku|banjaluci|banjaluka',
  'Tuzla|tuzli|tuzle|tuzlu', 'Mostar|mostaru|mostara', 'Zenica|zenici|zenice|zenicu',
  'Zagreb|zagrebu|zagreba', 'Split|splitu|splita', 'Rijeka|rijeci|rijeke|rijeku', 'Osijek|osijeku|osijeka',
  'Dubrovnik|dubrovniku|dubrovnika', 'Zadar|zadru|zadra', 'Pula|puli|pule|pulu', 'Podgorica|podgorici|podgoricu|podgorice',
  'Bar|baru|bara', 'Budva|budvi|budvu|budve', 'Nikšić|niksicu|niksica', 'Kotor|kotoru|kotora',
  'Ljubljana|ljubljani|ljubljano|ljubljane', 'Maribor|mariboru|maribora', 'Koper|kopru|kopra', 'Celje|celju|celja',
  'Skopje|skoplju|skoplje|skopju', 'Bitola|bitoli|bitole', 'Ohrid|ohridu|ohrida', 'Tetovo|tetovu|tetova',
  'Tiranë|tirana|tirane|tiranu|tirani', 'Durrës|durres', 'Shkodër|shkoder', 'Vlorë|vlore',
]
const municipality = new Map<string, string>()
for (const row of towns) {
  const [town, ...forms] = row.split('|')
  for (const form of [town!, ...forms]) municipality.set(key(form), town!)
}

export function placeName(value: string): string | undefined {
  if (!clean(value, 120) || hasContact(value) || risk(value) || !/\p{L}/u.test(value)
    || !/^[\p{L}\p{M}\d ./’'-]+$/u.test(value)) return
  return municipality.get(key(value)) ?? value.trim()
}

export function readPlaces(text: string, answer = false): string[] {
  const raw = text.trim().replace(/[!?.,]+$/u, '')
  const candidates: string[] = []
  const words = raw.match(/[\p{L}\p{M}\d'’-]+|[,.!;:?]/gu) ?? []
  const prep = /^(?:u|iz|od|do|za|na|v|vo|in|at|from|to|ne|nga|deri|grad|mesto|mjesto|lokacija|podrucje|oblast|city|location|area)$/
  const stop = /^(?:i|ali|pa|te|od|do|iz|u|v|na|za|sa|s|oko|po|kod|danas|sutra|prekosutra|uskoro|fleksibilno|hitno|radim|nudim|privatno|poslovno|treba|trebam|online|onlajn|najkasnije|ponude|zelim|samo|bez|uz|ukupno|from|to|at|by|on|for|and|in|before|after|tomorrow|today|flexible|offers|business|privately|neser|utre|jutri|vo|rsd|din|eur|bam|mkd|all|km|radijusu|krugu|radijus|radius|osobe|ljudi|sat|sata|sati|hours?)$/
  const nonPlaces = /^(?:terenu|terren|daljinu|daljavo|dalecina|distance|licu|mestu|licno|domu|kuci|satu|sve|roku|ceni|cijeni|sobi|stanu|dogovoru|radu|dogovor|vikend|ponedeljak|utorak|sredu|cetvrtak|petak|subotu|nedelju|osobi|person|site|home|hours|monday|tuesday|wednesday|thursday|friday|saturday|sunday|vreme|jutro|ujutru)$/
  for (let i = 0; i < words.length; i++) {
    const previous = key(words[i - 1] ?? '')
    const current = key(words[i]!)
    if (!current || !/[a-z]/.test(current) || nonPlaces.test(current) || stop.test(current)) continue
    const contextual = prep.test(previous) || (answer && i === 0)
      || (candidates.length > 0 && /^(?:i|and|in|dhe)$/.test(previous))
    const afterBreak = !i || /[,;:]/.test(words[i - 1] ?? '')
    const parts: string[] = []
    let known: string | undefined
    for (let j = i; j < words.length && j < i + 8; j++) {
      const fragment = words[j]!
      const term = key(fragment)
      if (!term || stop.test(term) || (/^\d+$/.test(term) && (j === i || stop.test(key(words[j + 1] ?? ''))))) break
      parts.push(fragment)
      known = municipality.get(key(parts.join(' ')))
      if (known) break
    }
    if (known && (contextual || afterBreak || /^\p{Lu}/u.test(words[i]!))) {
      candidates.push(known)
      i += parts.length - 1
    } else if (contextual && (answer || /^\p{Lu}/u.test(words[i]!)) && parts.length) {
      const place = placeName(parts.join(' '))
      if (place) candidates.push(place)
      i += parts.length - 1
    }
  }
  return [...new Set(candidates)]
}

export function readHandoff(text: string, market: string, places: string[], pending = false): ServicePlan['handoff'] {
  const raw = key(text)
  if (/\b(?:nema predaje|bez predaje|digitalno|bez slanja|bez preuzimanja|no handoff|digital only|no shipping)\b/.test(raw)) return { required: false }
  const shipping = /\b(?:saljem|slanje|dostava|postom|kurir\w*|po posti|po posta|poste|shipping|ship|courier|by post)\b/.test(raw)
  const local = /\b(?:licna predaja|licno preuzimanje|preuzimanje|predaja|primopredaja|pickup|pick up|drop off|local exchange|osebni prevzem|licno prezemanje)\b/.test(raw)
  if (!(shipping || local || pending) || !isMarketCode(market)) return
  const result: NonNullable<ServicePlan['handoff']> = { required: true }
  const countries: Record<string, RegExp> = {
    RS: /\b(?:srbija|srbiji|srbiju|srbijom|srbije|serbia|rs)\b/, BA: /\b(?:bih|bosn[aui]|bosnia|ba)\b/,
    HR: /\b(?:hrvatsk\w*|croatia|hr)\b/, SI: /\b(?:slovenij\w*|slovenia|si)\b/,
    ME: /\b(?:crn[aoue] gor\w*|montenegro|cg)\b/, MK: /\b(?:makedonij\w*|macedonia|mk)\b/,
    AL: /\b(?:albanij\w*|albania|shqiperi|al)\b/,
  }
  const named = Object.entries(countries).filter(([, reg]) => reg.test(raw)).map(([code]) => code)
  if (pending && !shipping && !local && !named.length && !places.length) return
  if ((shipping || (pending && !local)) && named.length > 0) result.shippingCountries = named
  else if (shipping && /\b(?:unutar zemlje|u zemlji|sirom zemlje|domace|domestic|nationally)\b/.test(raw)) result.shippingCountries = [market]
  if ((local || (pending && !shipping && !named.length)) && places[0] && !/\d/.test(places[0])) {
    result.localExchange = { countryCode: named[0] ?? market, city: places[0] }
  }
  return result
}
