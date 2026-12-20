import { checkPublicText } from '../moderation/policy.ts'
import { distinctPlaces, readPlaces } from './details.ts'
import { numeric } from './schedule.ts'
import { correction, fold, key } from './text.ts'

export const confirmation = /^(?:ok|da|u redu(?: hvala)?|moze|vazi|yes|dobro|potvrdi|potvrdjujem|tako je|tocno|tacno|(?:cena|cijena|broj ljudi|termin|lokacija|iznos|mesto|mjesto|usluga) (?:ostaje|je ostao|je ostala|je ostalo|je) ist[aio]|(?:price|place|time|number of people) (?:is unchanged|stays the same)|ostaje(?: (?:ista|isti|isto|iste|sve))?(?: cena| termin| usluga| vreme| mesto| ljudi| kako je| kako jeste)?|sve je (?:dobro|tacno|tocno|u redu)|to je to|nista ne menjaj|ne menjam nista|ne mijenjam nista|neka bude isto|isto|same as before|no changes|that s right|v redu|lahko|vazi|vo red|po|ne rregull)$/
export const removing = /\b(?:ukloni(?:te)?|obrisi(?:te)?|izbaci(?:te)?|izbrisi(?:te)?|brisi|odstrani|fshi|hiq|trgni|delete|remove|clear)\b/
const replace = /\b(?:umesto|umjesto|namesto|instead of|rather than|ne vend te|a ne|and not|e jo)\b/
const contrast = /\b(?:nego|vec|ali|ipak|actually|but|instead|tuku|ampak|por)\b/
const replaceCommand = /\b(?:zameni|zamijeni|replace|zamenjaj|zameni go|zevendeso)\b/

export function revisePlaces(
  raw: string, previous: string[], candidates: string[], extend: boolean, route: boolean,
): string[] {
  // Preserve the contrast in "Detelinara, ne Jugovićevo" before folding
  // punctuation away. A quoted old stop is not another destination.
  let normalized = key(raw.replace(/[,;]\s*(?=(?:ne|не|not)\s)/giu,' a ')).replace(/\ba not\b/g,'and not')
  if (candidates.length === 2 && /^(?:ne|nije|not) /.test(normalized)
    && !contrast.test(normalized) && !replace.test(normalized)) {
    normalized = key(raw.replace(/[,;]/,' nego '))
  }
  if (!candidates.length) return previous
  if (removing.test(normalized)) return previous.filter(place => !candidates.includes(place))
  if (extend) return route ? [...new Set([...previous,...candidates])] : distinctPlaces([...previous,...candidates])
  if (candidates.length > 1 && (replace.test(normalized) || contrast.test(normalized) || replaceCommand.test(normalized))) {
    // “Actually in X and Y” is a list. “Not X but Y” and “Y instead of X”
    // have a comparison *between* the places and can replace part of a route.
    const reverse = replace.test(normalized)
    const before = reverse ? normalized.split(replace)[0]!
      : normalized.replace(/^(?:ipak|actually|ali|but)\s+/,'').split(contrast)[0]!
    const split = readPlaces(before).length
    const prefix = replaceCommand.test(normalized) || (split === 0 && reverse)
    const pivot = prefix ? 1 : split
    if (pivot > 0 && pivot < candidates.length) {
      const first = candidates.slice(0, pivot)
      const last = candidates.slice(pivot)
      const [chosen, older] = reverse && !prefix ? [first, last] : [last, first]
      const old = previous.find(place => older.includes(place))
      if (!old && previous.length > 1 && replaceCommand.test(normalized)) return previous
      return old ? [...new Set(previous.flatMap(place => place === old ? chosen : older.includes(place) ? [] : [place]))] : chosen
    }
  }
  if (route && candidates.length === 1 && previous.length >= 2) {
    const origin = /\b(?:iz|od|sa|s|polazak|pocetak|polaziste|from|origin|pickup)\b/.test(normalized)
    const destination = /\b(?:do|u|na|odrediste|cilj|odvoz|zavrsetak|to|destination|drop off)\b/.test(normalized)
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
const measurementUnit = /(?:m²|m2|kvadrata|kvadrati|sob[aeu]|komada|komad|prozor[ae]|ormar[aei]?|omari|omare|ормар[аеи]?|гардероб[аи]?|wardrobes?|cabinets?|dollap[ëe]?|sprat[ae]|sloj(?:a|eva)?|d[žz]ak(?:a|ova)?|kofer(?:a)?|dogs?|rooms?|walls?|sqm|pages?|pasa|stranic[ae]|reci|reči|kutij[ae]|paket[ae]?|kg|kilograma|boxes|kutii|metra|metara|palet[ae]|кутиј[ае]|кутии|кг|метри|соб[аи]|квадрат[аи]|м²|м2|dhoma)(?![\p{L}\d])/u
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
      : /^(?:ormar[aei]?|omar[iae]|garderob[ai]?|wardrobes?|dollape?)$/.test(unit) ? 'wardrobes'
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
