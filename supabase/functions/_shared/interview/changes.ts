import { checkPublicText } from '../moderation/policy.ts'
import { readPlaces } from './details.ts'
import { numeric } from './schedule.ts'
import { correction, fold, key } from './text.ts'

export const confirmation = /^(?:ok|da|u redu(?: hvala)?|moze|vazi|yes|dobro|potvrdi|potvrdjujem|tako je|tocno|tacno|ostaje(?: (?:ista|isti|isto|iste|sve))?(?: cena| termin| usluga| vreme| mesto| ljudi| kako je| kako jeste)?|sve je (?:dobro|tacno|tocno|u redu)|to je to|nista ne menjaj|ne menjam nista|ne mijenjam nista|neka bude isto|isto|same as before|no changes|that s right|v redu|lahko|vazi|vo red|po|ne rregull)$/
export const removing = /\b(?:ukloni(?:te)?|obrisi(?:te)?|izbaci(?:te)?|izbrisi(?:te)?|brisi|odstrani|fshi|hiq|trgni|delete|remove|clear)\b/
const replace = /\b(?:umesto|umjesto|namesto|instead of|ne vend te)\b/
const contrast = /\b(?:nego|vec|ali|ipak|actually|but|instead|zameni|zamijeni|replace)\b/

export function revisePlaces(
  raw: string, previous: string[], candidates: string[], extend: boolean, route: boolean,
): string[] {
  const normalized = key(raw)
  if (!candidates.length) return previous
  if (removing.test(normalized)) return previous.filter(place => !candidates.includes(place))
  if (extend) return [...new Set([...previous, ...candidates])]
  if (candidates.length > 1 && (replace.test(normalized) || contrast.test(normalized))) {
    const marker = normalized.search(replace)
    const first = marker > 0 && readPlaces(raw.split(/\s+(?:umesto|umjesto|namesto|instead of|në vend të|уместо|наместо)\s+/iu)[0]!).length > 0
    const chosen = first ? candidates[0]! : candidates.at(-1)!
    const old = previous.find(place => candidates.includes(place) && place !== chosen)
    return old ? previous.map(place => place === old ? chosen : place) : [chosen]
  }
  if (route && candidates.length === 1 && previous.length >= 2) {
    const origin = /\b(?:iz|od|polazak|pocetak|polaziste|from|origin|pickup)\b/.test(normalized)
    const destination = /\b(?:do|u|odrediste|cilj|odvoz|zavrsetak|to|destination|drop off)\b/.test(normalized)
    if (origin || destination) {
      return previous.map((place, i) => i === (origin ? 0 : previous.length - 1) ? candidates[0]! : place)
    }
  }
  return candidates
}

// Preserve relevant user wording in the proposal. Private and commercial
// fields have dedicated storage, and are not baked into public prose.
const detailed = /\b(?:materijal\w*|boju|boja|bojom|boje|poludisperzij\w*|disperzij\w*|krec\w* boj\w*|podloga|sloj\w*|alat\w*|oprem\w*|zastit\w*|pomeriti|pokriti|merdevin\w*|ljestv\w*|povrsin\w*|tezine|tezina|visina|duzina|namestaj\w*|namjestaj\w*|ormar\w*|komod\w*|sprat\w*|lift\w*|montaz\w*|rastavljen\w*|sastavljen\w*|lomljiv\w*|usprav\w*|pakov\w*|ambalaz\w*|sopstven\w*|obezbed\w*|obezbijed\w*|obavezn\w*|vazno je|bitno je|napomena|potrebno je|ukljucuj\w*|format\w*|dimenzij\w*|vektor\w*|stil\w*|nijans\w*|prazan|namesten|namjesten|bezbedno|uslov\w*|materia\w*|tools?|provided|protect\w*|furniture|elevator|stairs|heavy|fragile|must|include\w*|paint|weight|equipment|size|require\w*|oprema|barv\w*|orodj\w*|material\w*|boi|alatki|ngjyr\w*|pesh\w*)\b/
const privateOrTransient = /\b(?:adresa|ulica|ulaz|parking mesto broj|interfon|kontakt|zovem se|moje ime|name is|my address|iza zgrade|kraj skole|stanujem|ulici|broj stana|danas|sutra|prekosutra|petak|ponedeljak|utorak|sred[au]|cetvrtak|subot[au]|nedelj[au]|tomorrow|today|at noon|uplata|dolazak|termin|rok|cena|cijena|budzet|rsd|eur|evra|bam|mkd|all|dinara|placam|nudim|ponud\w*|ukupno|po osobi|po satu|people|radnika|osobe|ljudi|workers|umesto|umjesto|ipak|izmeni|promeni|ispravi)\b|[€$£]|\d:\d|\d[./-]\d{1,2}[./-]\d/
const measurementUnit = /(?:m²|m2|kvadrata|kvadrati|sob[aeu]|komada|komad|prozor[ae]|ormara|ormar|sprat[ae]|sloj(?:a|eva)?|d[žz]ak(?:a|ova)?|kofer(?:a)?|dogs?|rooms?|walls?|sqm|pages?|pasa|stranic[ae]|reci|reči|kutij[ae]|paket[ae]?|kg|kilograma|boxes|kutii|metra|metara|palet[ae]|кутиј[ае]|кг|метри|соб[аи]|dhoma)(?![\p{L}\d])/u
const measurements = new RegExp(/(?:\b(?:do|oko|max|up to)\s+)?\b\d{1,5}(?:[.,]\d{1,2})?\s*/.source + measurementUnit.source, 'giu')
const spokenMeasurements = new RegExp(/\p{L}+\s+/u.source + measurementUnit.source, 'giu')
const keywords = /\b(?:bez lifta|sa liftom|uspravno|lomljivo|nema lifta|zaštita nameštaja|zaštita namještaja|dnevnu sobu i hodnik|dnevna soba i hodnik|dnevna soba|spavaća soba|kuhinja i kupatilo|materijal obezbeđen|sopstveni alat|no elevator|keep upright|fragile|brez dvigala|pa ashensor)\b/giu

export function describeScope(raw: string, title: string, existing?: string): string | undefined {
  const details = new Map<string,string>()
  const prefix = title + ' · '
  const insert = (fragment: string) => {
    const unit = key(numeric(fragment.normalize('NFKC'))
      .replace(/^(?:(?:povrsina|tezina|kolicina|area|weight)\s+(?:(?:je|iznosi|is)\s+)?)?(?:do|oko|max|up to|about)?\s*\d+(?:[.,]\d+)?\s*/i, ''))
    const supply = /\b(?:obezbe\w*|obezbije\w*|donos\w*|nabavlj\w*|imam\w*|provided|provide)\b/.test(unit)
      && /\b(materijal\w*|alat\w*|oprem\w*|boj[aeuom]*|materials?|tools?|equipment|paint)\b/.exec(unit)
    const category = /\blift/.test(unit) ? 'lift' : /^(?:kg|kilograma)$/.test(unit) ? 'kg'
      : /^(?:m2|kvadrata|kvadrati|sqm)$/.test(unit) ? 'area'
      : /^sob[aeu]$/.test(unit) ? 'rooms'
      : supply ? 'supply ' + supply[1]!.slice(0,3) : unit
    details.set(category, fragment)
  }
  if (existing?.startsWith(prefix)) existing.slice(prefix.length).split(', ').forEach(insert)
  const before = [...details.values()].join(', ')
  for (const part of raw.split(/[;!?\n]+|[.,](?!\d)/u)) {
    const fragment = part.trim().replace(/^(?:napomena|opis|dodaj(?:te)? u opis|bitni uslovi|note|description)\s*[:–-]\s*/iu, '')
      .replace(/^(?:ipak|zapravo|ispravka|actually)\s*[:–-]?\s+(?=\p{L})/iu, '')
    if (!fragment || key(fragment) === key(title)) continue
    const normalized = fold(fragment)
    const useful = detailed.test(normalized) && !privateOrTransient.test(normalized)
      && !correction.test(normalized) && !readPlaces(fragment).length
      && !/^(?:treba mi|potrebna mi je|trazim|zelim|i need)\b/.test(normalized)
      && !/^(?:[\p{L}]+ )?(?:treba |moraju )?(?:nositi |putovati |voziti )?uspravno$/iu.test(normalized)
    const explicit = /^(?:napomena|opis|dodaj(?:te)? u opis|bitni uslovi|note|description)\s*[:–-]/iu.test(part.trim())
    if ((useful || (explicit && !privateOrTransient.test(normalized))) && fragment.length <= 480 && checkPublicText(fragment).decision === 'ALLOW') {
      insert(fragment)
    } else {
      for (const amount of fragment.match(measurements) ?? []) insert(amount)
      // Keep the user's spelling and script when a quantity was spoken.
      for (const pair of fragment.match(spokenMeasurements) ?? []) {
        if (/^\d+ /.test(numeric(pair))) insert(pair)
      }
      for (const detail of fragment.match(keywords) ?? []) insert(detail)
    }
  }
  const summary = [...details.values()].join(', ')
  if (!summary || summary === before) return
  const base = existing && !existing.startsWith(prefix) && existing !== title ? existing + ' · ' : prefix
  const composed = base + summary
  if (composed.length > 4000 || checkPublicText(composed).decision !== 'ALLOW') return
  return composed
}
