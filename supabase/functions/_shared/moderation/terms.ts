import { isMarketCode, markets } from '../region/markets.ts'
import { localDateTime } from '../region/time.ts'
import { readModes, readPeople, readPlaces, readPrice } from '../interview/details.ts'
import { numeric, readSchedule } from '../interview/schedule.ts'
import { fold, key } from './normalize.ts'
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
const equipment = /\b(?:alat\w*|materijal\w*|kombi\w*|vozil\w*|oprem\w*|licenc\w*|dozvol\w*|sertifikat\w*|iskustv\w*|sopstven\w*|vlastit\w*|tools?|materials?|car|van|vehicle|equipment|licen[cs]e)\b/
const taskUnit = /\b(\d+(?:[.,]\d+)?)\s*(m2|m²|kg|km|kutij[ae]|komad[ae]?|paket[ae]|sprat[ae]?|zid(?:a|ova)?|sob[ae]|pages?|boxes|rooms?|walls?|floors?|sqm|stranic[ae]|kvadrata|metara)\b/g
const blocked: PublicCheck = { decision: 'BLOCK', reason: 'TERMS_CHANGE' }
const unclear: PublicCheck = { decision: 'REVIEW', reason: 'TERMS_UNCLEAR' }

function scope(text: string): Map<string, string> {
  const values = new Map<string,string>()
  for (const hit of fold(text.normalize('NFKC')).matchAll(taskUnit)) {
    const unit = hit[2]!.replace(/^(?:sqm|kvadrata)$/, 'm2')
    values.set(unit, hit[1]!.replace(',', '.'))
  }
  return values
}

function changesPrice(raw: string, input: PublicInput, terms: PublicTerms, context: InterviewInput): PublicCheck | undefined {
  const flat = fold(raw).replace(/\b(?:ukupno|total|skupaj|vkupno|gjithsej)\s+(?=\d+\s*(?:kutij|komad|kg|metar|m2|m²|paket|osob|ljudi|pages|boxes|workers))/g, '')
  if (terms.priceMode === 'MY_PRICE' && /\b(?:posalji\w* ponudu|cekam ponud\w*|zelim ponud\w*|o (?:ceni|cijeni) cemo se dogovoriti|cena po dogovoru|send (?:a |your )?(?:bid|offer|quote)|negotiable)\b/.test(flat)) return blocked
  if (!commercial.test(flat) && !/\b(?:nudim|dajem|dobija\w*|dobic\w*|isplata|isplacujem|salary|pay|you get)\s+\d/.test(flat)
      && !(input.currency === 'BAM' && /\b\d+\s*km\b/i.test(raw))) return
  const current: InterviewFacts = { services: [], people: terms.people,
    priceMode: terms.priceMode, price: terms.price, priceBasis: terms.priceBasis }
  const issue = readPrice(raw, context, current)
  if (issue === 'currency') return blocked
  if (issue || !terms.priceMode) return unclear
  if (current.priceMode !== terms.priceMode) return blocked
  if (current.price?.minor !== terms.price?.minor || current.price?.currency !== terms.price?.currency) return blocked
  if (current.priceBasis && current.priceBasis !== terms.priceBasis) return blocked
  if (terms.priceMode === 'OFFERS' && /\d/.test(flat)) return unclear
  if (/\d/.test(flat) && !/(?:\d\s*(?:rsd|din|eur|evr|mkd|den|bam|km|all|lek|€)|(?:eur|rsd|mkd|bam|all|€)\s*\d|(?:cena|cijena|iznos|price|placam)\s*(?:je|is|:)?\s*\d)/.test(flat)) return unclear
}

function changesTime(raw: string, input: PublicInput, terms: PublicTerms, context: InterviewInput): PublicCheck | undefined {
  const t = numeric(raw)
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
  const adopts = affirmative.test(reply)
  if (adopts && !input.question && /^(?:da|moze|moze i tako|vazi|dogovoreno|tako je|naravno|yes|sure|correct|ok|po|lahko)$/.test(reply)) return unclear
  let raw = (adopts && input.question ? input.question + ' ' : '') + input.text
  const bare = /^\s*(\d+(?:[.,]\d+)*)\s*[.!]?\s*$/.exec(numeric(input.text))
  if (bare) {
    const asked = key(input.question ?? '')
    if (commercial.test(asked)) raw = 'cena ' + bare[1] + ' ' + input.currency
    else if (/\b(?:ljudi|osoba|radnika|people|workers)\b/.test(asked)) raw += ' osobe'
    else if (/\b(?:koliko sati|hours|trajanje|traje)\b/.test(asked)) raw += ' sati'
    else if (/\b(?:pocetak|pocinjemo|kada|start)\b/.test(asked)) raw = 'u ' + bare[1]
    else return unclear
  }
  const t = key(raw)
  if (/^(?:ne )?(?:nema dodatnih uslova|nema dodatnih uvjeta|nema dodatnih troskova|bez dodatnih troskova|nema promene cene|nema promjene cijene|cena se ne menja|cijena se ne mijenja|uslovi se ne menjaju|uvjeti se ne mijenjaju|no extra costs|no change in price|no new requirements)$/.test(t)) return
  if (expansion.test(t) || (change.test(t) && (material.test(t) || /\d/.test(t)))) return blocked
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
  checks.push(changesPrice(raw, input, terms, context))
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
  const previous = scope(published)
  for (const [unit, amount] of scope(raw)) {
    if (!previous.has(unit)) checks.push(unclear)
    else if (previous.get(unit) !== amount) checks.push(blocked)
  }
  if (equipment.test(t) && (requirement.test(t) || (adopts && requirement.test(key(input.question ?? ''))))) {
    checks.push(equipment.test(key(published)) ? unclear : blocked)
  }
  if (/\b(?:dogovoricemo novu|dogovorit cemo novu|menjamo|nije kao u oglasu|nije kao sto pise|uslovi se menjaju|menjamo adresu|new requirements?|different conditions?)\b/.test(t)) checks.push(blocked)
  if (/\b(?:racunajte na|obim se|moracete|treba doneti|ponesite|treba poneti|other arrangements|we can discuss|novi dogovor|ne vazi)\b/.test(t)) checks.push(unclear)
  return checks.find(check => check?.decision === 'BLOCK') ?? checks.find(Boolean)
}
