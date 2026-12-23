import { isMarketCode, markets } from '../region/markets.ts'
import { localDateTime } from '../region/time.ts'
import { expandThousands, hasPriceBasis, readModes, readPeople, readPlaces, readPrice } from './details.ts'
import { numeric, readSchedule } from './schedule.ts'
import { key } from './normalize.ts'
import type { InterviewFacts, InterviewInput } from '../interview/types.ts'
import type { PublicCheck, PublicInput, PublicTerms } from './types.ts'

const affirmative = /^(?:da|moze|moze i tako|vazi|dogovoreno|tako je|naravno|prihvatam|tacno|tocno|v redu|lahko|seveda|se soglasuvam|po|patjeter|yes|sure|agreed|correct|that works|of course|ok)\b/
const refusal = /^(?:ne|ne moze|nije|ne vazi|ne hvala|no|not|jo|ne mozhe|ne more|zal ne)\b/
const change = /\b(?:ipak|umesto|umjesto|zapravo|sada je|sad je|smanj\w*|povec\w*|umanj\w*|promen\w*|promijen\w*|menjam\w*|menja se|novi termin|nova cena|nova cijena|doplat\w*|dodatn\w*|produz\w*|pomer\w*|pomjer\w*|premest\w*|namesto|po novom|naknadno|from now|instead|now it is|change\w*|new price|new time|extra|reduc\w*|increase\w*|tjeter|ne vend|shto\w*|prestaven\w*)\b/
const material = /\b(?:cen\w*|cijen\w*|iznos\w*|naknad[aeu]|satnic\w*|isplat\w*|placam\w*|placen\w*|budzet\w*|racunajte|vrem\w*|termin\w*|datum\w*|dan\w*|rok\w*|pocet\w*|pocinj\w*|zavrset\w*|lokacij\w*|adres\w*|mest\w*|mjest\w*|uslov\w*|uvjet\w*|sat\w*|minut\w*|radni\w*|ljudi|osob\w*|alat\w*|materijal\w*|licenc\w*|kombi\w*|vozil\w*|prevoz\w*|prijevoz\w*|jos i|posl\w*|obim\w*|kolicin\w*|radov\w*|amount|price\w*|cost\w*|pay\w*|rate\w*|hours?|date|time|deadline|tools?|materials?|van|location|work\w*|job|scope|people|workers?|person|cmim\w*|orari\w*|rabot\w*)\b/
const requirement = /\b(?:mora(?:m|mo|te|s|ti)?|obavezn\w*|zahteva\w*|zahtijeva\w*|potrebn\w* je i|uslov je|uvjet je|nuzn\w*|required|you must|you need to|must bring|duhet|mora da imate|zadolziteln\w*)\b/
const expansion = /\b(?:uz to|pored toga|jos i|jos treba|jos morate|dodaj\w*|dodatni posao|osim toga|i jos|i obavezno|i da se|takodje morate|takoder morate|treba i|trebace i|trebat ce i|bice potrebno i|also need|also have to|and also|plus another|in addition|extra work|treba i da|dopolnitelno)\b/
const commercial = /\b(?:rsd|din(?:ara|ari)?|eur[oa]?|evra|mkd|denari|bam|all|leke?|usd|gbp|chf|naknad\w*|satnic\w*|cijena|cena|placam|iznos|po osobi|po satu|po casu|ukupno|price|budget|hourly|per person|per hour|total|cmim\w*)\b|[€£$]/
const timeWord = /\b(?:danas|sutra|sjutra|prekosutra|ponedel\w*|ponedjel\w*|utor\w*|sred\w*|srijed\w*|cetvrt\w*|petak|petka|subot\w*|nedelj\w*|nedjelj\w*|torek|petek|sobot\w*|nedela|utre|neser|jutri|den(es)?|today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday|fleksibilno|flexible|po dogovoru)\b|\b\d{4}-\d\d-\d\d\b|\b\d\d?\.\d\d?\.\d{4}\b/
const equipment = /\b(?:alat\w*|materijal\w*|kombi\w*|vozil\w*|oprem\w*|licenc\w*|dozvol\w*|sertifikat\w*|iskustv\w*|sopstven\w*|vlastit\w*|orodj\w*|avto|furgon|vegla\w*|tools?|materials?|car|van|vehicle|equipment|licen[cs]e)\b/
const supply = /\b(?:(?:treba(?:te)?|potrebno je|trebace|trebat ce)(?: da)? (?:ima\w*|don\w*|pon\w*|obezb\w*|osigura\w*)|ponesite|donesite|obezbedite|obezbijedite|prinesite|bring (?:a|an|the|your|own)|provide your own|you need (?:a|an|your|to))\b/
const offerToBring = /\b(?:donesem|ponesem|donesemo|ponesemo|prinesem|bring my|bring our|should i bring|need to bring)\b/
const optional = /\b(?:ne (?:mora\w*|treba\w*|zahteva\w*|zahtijeva\w*)|ni treba|nije (?:potreb\w*|obavezn\w*)|nuk (?:ju )?duhet|no need|not required|do not need|don t need|don t have to|need not)\b/
// Match measurements by meaning so e.g. spoken “dve kutije” and “2 kutije”
// agree. Use the same numeric conversion as the interview and retain every
// quoted amount, including conflicting mentions of a single unit.
const unitGroups = {
  area: /m2|kvadrat(?:a|i|ov)?|sqm/,
  weight: /kg|kilogram(?:a|i|ov|e|s)?/,
  distance: /km|kilomet(?:ra|ara|ri|rov|res?|ers?)/,
  box: /kutij[aeu]|kutii|kuti|skatl[aei]?|skatel|box(?:es)?/,
  wardrobe: /ormar[aei]?|omar[aei]?|garderob[ai]?|wardrobes?|dollape?/,
  piece: /komad[aei]?|kos(?:a|ov|i)?|pieces?|cope/,
  parcel: /paket(?:a|e|i|ov)?|parcels?|packages?/,
  pallet: /palet(?:a|e|i|ov)?|pallets?/,
  floor: /sprat(?:a|e|ova)?|kat(?:a|ova)?|floors?/,
  wall: /zid(?:a|ova|ovi)?|sten[aei]|walls?/,
  room: /sob[aeiu]?|rooms?|dhoma/,
  page: /stranic[ae]|strani|pages?|faqe/,
  length: /metra|metara|metrov|metri|metres?|meters?/,
}
const units = Object.entries(unitGroups).map(([name,re]) => [name,new RegExp('^(?:' + re.source + ')$')] as const)
const unitNames = Object.values(unitGroups).map(re => re.source).join('|')
const taskUnit = new RegExp('\\b(\\d+(?:[.,]\\d+)?)\\s*(' + unitNames + ')\\b','g')
const askedUnit = new RegExp('\\b(?:koliko|how many|how much|sa|kolku)\\s+(?:je )?(?:ukupno )?(' + unitNames + ')\\b')
const totalQuantity = new RegExp('\\b(?:ukupno|total|skupaj|vkupno|gjithsej)\\s+(?=\\d+\\s*(?:'
  + unitNames + '|osob\\w*|ljudi|workers?)\\b)','g')
const unclearQuantity = new RegExp('\\b(?:\\w+(?:naest|najst|naeset|deset|teen|desete)|eleven|twelve|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|sto)\\s+(?:'
  + unitNames + '|osob\\w*|radnik\\w*|ljudi|people|workers?)\\b')
const blocked: PublicCheck = { decision: 'BLOCK', reason: 'TERMS_CHANGE' }
const unclear: PublicCheck = { decision: 'REVIEW', reason: 'TERMS_UNCLEAR' }
// Separate claims without splitting a decimal or a thousands separator.
const boundary = /([!?;]|[.,](?!\d))/

function scope(text: string, currency: string): Map<string, Set<number>> {
  const values = new Map<string,Set<number>>()
  for (const hit of numeric(text.normalize('NFKC')).matchAll(taskUnit)) {
    if (hit[2] === 'km' && currency === 'BAM') continue
    const unit = units.find(([,pattern]) => pattern.test(hit[2]!))![0]
    const known = values.get(unit) ?? new Set<number>()
    known.add(Number(hit[1]!.replace(',', '.')))
    values.set(unit, known)
  }
  return values
}

function changesPrice(raw: string, input: PublicInput, terms: PublicTerms, context: InterviewInput): PublicCheck | undefined {
  const normalized = expandThousands(numeric(raw.normalize('NFKC')))
  const flat = normalized.replace(totalQuantity, (prefix: string, offset: number) =>
    input.currency === 'BAM' && /^\d+\s*km\b/.test(normalized.slice(offset + prefix.length)) ? prefix : ''
  ).replace(/[!?]+$/,'')
  if (terms.priceMode === 'MY_PRICE' && /\b(?:posalji\w* ponudu|cekam ponud\w*|zelim ponud\w*|o (?:ceni|cijeni) cemo se dogovoriti|cena po dogovoru|send (?:a |your )?(?:bid|offer|quote)|negotiable)\b/.test(flat)) return blocked
  if (!commercial.test(flat) && !hasPriceBasis(flat)
      && !/\b(?:nudim|dajem|dobija\w*|dobic\w*|isplata|isplacujem|salary|pay|you get)\s+\d/.test(flat)
      && !/\bpo\s+\d+(?:[.,]\d+)*\s*\.?$/.test(flat)
      && !(input.currency === 'BAM' && /\b\d+\s*km\b/i.test(raw))) return
  const current: InterviewFacts = { services: [], people: terms.people,
    priceMode: terms.priceMode, price: terms.price, priceBasis: terms.priceBasis }
  const issue = readPrice(flat, context, current)
  if (issue === 'currency') return blocked
  if (issue || !terms.priceMode) return unclear
  if (current.priceMode !== terms.priceMode) return blocked
  if (current.price?.minor !== terms.price?.minor || current.price?.currency !== terms.price?.currency) return blocked
  if (current.priceBasis && current.priceBasis !== terms.priceBasis) return blocked
  if (terms.priceMode === 'OFFERS' && /\d/.test(flat)) return unclear
  // readPrice creates a fresh Money value only for an explicit amount.
  // An unparsed number in a pay claim cannot be treated as a restatement.
  if (/\d/.test(flat) && current.price === terms.price) return unclear
}

function changesTime(raw: string, input: PublicInput, terms: PublicTerms, context: InterviewInput): PublicCheck | undefined {
  const t = numeric(raw.normalize('NFKC')).replace(taskUnit,' ')
  const date = timeWord.test(t)
  const exact = /\b(?:u|od|do|vo|ob|at|from|to)\s+\d{1,2}(?::\d\d|h)?\b(?![.,]\d|\s*(?:kg|m2|m²|km|osob|rsd|eur|bam|mkd|all|din|€))|\b\d{1,2}:\d\d\b/.test(t)
  const duration = /\b\d+\s*(?:h|sati|sata|sat|casa|minuta|minutes?|hours?|ore|ur)\b/.test(t)
  if (!date && !exact && !duration) return
  const schedule = terms.schedule
  if (!schedule) return unclear
  if (date && !input.now) return unclear
  if (date && terms.schedule?.kind === 'FLEXIBLE' && !schedule.startsAt && !schedule.endsAt) return blocked
  const parsed = readSchedule(raw, context, {
    services: [],
    // A reply specifying only a clock may refer to the published day.
    schedule: !date && schedule.startsAt ? { kind: 'FLEXIBLE', startsAt: schedule.startsAt } : undefined,
  })
  if (parsed.durationMinutes != null) {
    if (terms.durationMinutes == null) return unclear
    if (parsed.durationMinutes !== terms.durationMinutes) return blocked
  }
  if (!date && !exact) return
  if (parsed.issue && !['past','timeEnd'].includes(parsed.issue)) return unclear
  if (!parsed.schedule) return unclear
  const proposed = parsed.schedule
  if (date && !exact && schedule.kind === 'FIXED_WINDOW' && schedule.startsAt && proposed.startsAt) {
    const stated = localDateTime(proposed.startsAt, context.timeZone)
    const published = localDateTime(schedule.startsAt, context.timeZone)
    return stated.date !== published.date ? blocked : undefined
  }
  if (exact && schedule.kind === 'FLEXIBLE' && !schedule.startsAt && !schedule.endsAt) return blocked
  if ((proposed.startsAt && Date.parse(proposed.startsAt) !== Date.parse(schedule.startsAt ?? ''))
    || (proposed.endsAt && Date.parse(proposed.endsAt) !== Date.parse(schedule.endsAt ?? ''))) return blocked
  if (!proposed.startsAt && !proposed.endsAt && (schedule.startsAt || schedule.endsAt)) return blocked
}

/** Compare public claims to the actual task. Never send a private point, title
 * or description merely to check an equal amount or a repeated time. */
export function evaluateTerms(input: PublicInput): PublicCheck | undefined {
  if (input.kind !== 'ANSWER' && input.kind !== 'QUESTION') return
  const reply = key(input.text)
  if (input.kind === 'QUESTION') {
    if (/\b(?:moze li|da li biste|would you|can you|could you|a mund)\b/.test(reply)
        && /\b(?:promen\w*|promijen\w*|umesto|umjesto|vise novca|lower|raise|instead)\b/.test(reply)) return unclear
    return
  }
  if (refusal.test(reply) && /^(?:ne|ne moze|ne hvala|no|jo|ne vazi|ne ostaje (?:isto|kako je objavljeno)|no the terms stay the same)$/.test(reply)) return
  // Albanian “po” means yes. In a Serbian rate like “po 2000” it is not
  // consent to any other proposed change in the preceding question.
  const adopts = affirmative.test(reply) && (input.language === 'sq' || !/^po\b/.test(reply))
  if (adopts && !input.question && /^(?:da|moze|moze i tako|vazi|dogovoreno|tako je|naravno|yes|sure|correct|ok|po|lahko)$/.test(reply)) return unclear
  // Only a standalone quantity in context can borrow the question's unit.
  // Keep all other statements for their own checks, including after a comma.
  const asked = key(input.question ?? '')
  const unit = askedUnit.exec(asked)?.[1]
  const answer = !asked ? input.text : input.text.split(boundary).map(part => {
    const value = numeric(part).trim()
    if (!/^(?:0|[1-9]\d*)(?:[.,]\d+)*$/.test(value)) return part
    if (unit) return value + ' ' + unit
    if (commercial.test(asked)) return 'cena ' + value + ' ' + input.currency
    if (/\b(?:ljudi|osoba|radnika|people|workers)\b/.test(asked)) return value + ' osobe'
    if (/\b(?:koliko sati|hours|trajanje|traje)\b/.test(asked)) return value + ' sati'
    if (/\b(?:pocetak|pocinjemo|kada|start)\b/.test(asked)) return 'u ' + value
    return part
  }).join('')
  const raw = (adopts && input.question ? input.question + '; ' : '') + answer
  const t = key(raw)
  if (expansion.test(t)) return blocked
  const terms = input.terms ?? {}
  if (!isMarketCode(input.market)) return unclear
  const context: InterviewInput = {
    role: 'NEED', market: input.market, language: input.language, currency: input.currency,
    timeZone: markets[input.market].timeZone, text: raw, now: input.now ?? '2000-01-01T00:00:00Z',
  }
  const checks: (PublicCheck | undefined)[] = []
  const people = readPeople(raw)
  if (people != null) checks.push(terms.people == null ? unclear : people !== terms.people ? blocked : undefined)
  const modes = readModes(raw)
  if (modes.length) checks.push(terms.mode == null ? unclear : modes.some(mode => mode !== terms.mode) ? blocked : undefined)
  for (const part of raw.split(boundary)) {
    if (!part || boundary.test(part)) continue
    const clause = key(part)
    if (/^(?:ne )?(?:nema dodatnih uslova|nema dodatnih uvjeta|nema dodatnih troskova|bez dodatnih troskova|nema promene cene|nema promjene cijene|cena se ne menja|cijena se ne mijenja|uslovi se ne menjaju|uvjeti se ne mijenjaju|no extra costs|no change in price|no new requirements)$/.test(clause)) continue
    if (change.test(clause) && (material.test(clause) || /\b(?:lift\w*|elevator|dvigalo)\b/.test(clause))) return blocked
    checks.push(changesPrice(part, input, terms, context))
  }
  checks.push(changesTime(raw, input, terms, context))
  const published = [terms.title ?? '', terms.description ?? ''].join(' ')
  // We never request a precise private location for moderation. When the
  // reply names a new place, do not infer that it agrees with the pin.
  const mentioned = readPlaces(raw)
  if (mentioned.length && mentioned.some(city => !readPlaces(published).includes(city))) {
    checks.push(change.test(t) ? blocked : unclear)
  }
  if (adopts && input.question && /\b(?:treba\w*|mora\w*|ukljuc\w*|obuhvata|need to|must)\b.{0,55}\b(?:i|jos|also|another)\s+[a-z]{3,}/.test(key(input.question))) {
    checks.push(unclear)
  }
  const previous = scope(published,input.currency)
  if (unclearQuantity.test(t)) checks.push(unclear)
  for (const [unit, amounts] of scope(raw,input.currency)) {
    const known = previous.get(unit)
    if (!known) checks.push(unclear)
    else if ([...amounts].some(amount => !known.has(amount))) checks.push(blocked)
  }
  for (const part of raw.split(/[.,;?!]|\b(?:ali|but|nego|ampak|por)\b/iu)) {
    const clause = key(part)
    if (!equipment.test(clause) || !(requirement.test(clause) || supply.test(clause)
      || (adopts && offerToBring.test(clause)))) continue
    if (optional.test(clause)) {
      if (equipment.test(key(published)) && requirement.test(key(published))) checks.push(unclear)
      continue
    }
    checks.push(equipment.test(key(published)) ? unclear : blocked)
  }
  if (/\b(?:dogovoricemo novu|dogovorit cemo novu|menjamo|nije kao u oglasu|nije kao sto pise|uslovi se menjaju|menjamo adresu|new requirements?|different conditions?)\b/.test(t)) checks.push(blocked)
  if (/\b(?:racunajte na|obim se|moracete|treba doneti|ponesite|treba poneti|other arrangements|we can discuss|novi dogovor|ne vazi)\b/.test(t)) checks.push(unclear)
  return checks.find(check => check?.decision === 'BLOCK') ?? checks.find(Boolean)
}
