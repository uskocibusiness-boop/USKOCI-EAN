import { seedCatalog } from './seed.ts'
import { equivalent } from './equivalents.ts'
import { key, validLabel } from './text.ts'
import type { Catalog, CatalogNode, Mode, ServicePlan } from './types.ts'

interface Phrase {
  words: string[]
  node: CatalogNode
}

export interface Mention {
  node: CatalogNode
  negative: boolean
  clause: string
  phrase: string
}

interface Index {
  version: number
  byId: Map<string, CatalogNode>
  names: Map<string, CatalogNode>
  equivalents: Map<string, CatalogNode | null>
  phrases: Map<string, Phrase[]>
  terms: Map<string, Set<CatalogNode>>
  children: Map<string, CatalogNode[]>
  roots: CatalogNode[]
}

// Common case endings are useful in “osim gletovanja” and “bez montaže”.
// Keep inflections out of the stored alias namespace and prefer an exact label.
function inflected(first: string): string[] {
  if (first.endsWith('nje')) return [first.slice(0, -1) + 'a']
  if (/^(?:izrada|obrada|priprema|ugradnja|zamjena|zamena|obnova|nega|njega|dresura)$/.test(first)
    || first.endsWith('cija') || first.endsWith('aza') || first.endsWith('uka') || first.endsWith('avka')) {
    return [first.slice(0, -1) + 'e', first.slice(0, -1) + 'u']
  }
  return []
}

const cache = new WeakMap<Catalog, Index>()

// Verb phrases aid local recognition but never become global catalogue names.
const spokenForms: [string, string[]][] = [
  ['Pomoć pri nošenju stvari', ['nosim stvari', 'prenošenje stvari', 'pomoć oko nošenja', 'pomažem oko selidbe', 'pomažem pri selidbi', 'pomognem pri selidbi', 'unos nameštaja', 'iznošenje nameštaja']],
  ['Uređenje dvorišta', ['sređivanje bašte', 'sređivanje vrta', 'uredim dvorište', 'sredim dvorište', 'sređujem dvorišta', 'uređenje bašte']],
  ['Dostava paketa i dokumenata', ['prevoz paketa', 'prijevoz paketa', 'prevozim pakete', 'dostavljam pakete', 'dostaviti paket', 'dostava pošiljke']],
  ['Postavljanje tapeta', ['tapete', 'tapetiranje', 'tapetiranja', 'lepim tapete', 'lijepim tapete', 'skidanje i postavljanje tapeta']],
  ['Molerski radovi', ['slikopleskarstvo']],
  ['Popravka slavina', ['popravi slavinu', 'popravim slavinu', 'popravljam slavine', 'popravak slavine', 'curi slavina']],
  ['Košenje trave', ['pokosi travu', 'pokosim travu', 'košenje dvorišta', 'kosim travnjake', 'košnja trave oko kuće']],
  ['Šetanje pasa', ['prošetam psa', 'prošeta psa', 'izvođenje pasa', 'izvede psa', 'izvedem psa', 'izvodim pse', 'šeta psa', 'prošetam pse', 'šetnju psa', 'šetnju pasa']],
  ['Čišćenje stambenog prostora', ['očisti stan', 'očistim stan', 'očistiti stan', 'pospremam stanove', 'pospremam kuće']],
  ['Sastavljanje nameštaja', ['sklopi ormar', 'sastavi ormar', 'sklopim ormar', 'sastavim ormar', 'sastavim nameštaj', 'sastavi nameštaj', 'sklapam nameštaj']],
  ['Dizajn logotipa', ['dizajn logoa', 'izradim logotip', 'crtam logotipe', 'izradim logo']],
  ['3D štampa', ['3d štampu', '3d štampe']],
]

function stem(term: string): string {
  return term.length > 5 ? term.replace(/(?:ima|ova|ama|ove|ovi|anje|enja|u|a|i|e|o|s)$/, '') : term
}

export function indexCatalog(catalog: Catalog = seedCatalog): Index {
  const cached = cache.get(catalog)
  if (cached?.version === catalog.version) return cached
  const index: Index = {
    version: catalog.version, byId: new Map(), names: new Map(), phrases: new Map(),
    terms: new Map(), children: new Map(), roots: [], equivalents: new Map(),
  }
  for (const node of catalog.nodes) {
    if (!node.id || index.byId.has(node.id)) throw new Error('INVALID_CATALOG_ID')
    index.byId.set(node.id, node)
    if (node.kind === 'ROOT') index.roots.push(node)
    if (node.parentId) {
      const children = index.children.get(node.parentId) ?? []
      children.push(node)
      index.children.set(node.parentId, children)
    }
    for (const name of [node.label, ...(node.aliases ?? [])]) {
      const normalized = key(name)
      const existing = index.names.get(normalized)
      if (existing?.id === node.id) continue
      if (!normalized || existing) throw new Error('AMBIGUOUS_CATALOG_NAME')
      index.names.set(normalized, node)
      const canonical = equivalent(normalized)
      if (canonical) {
        const other = index.equivalents.get(canonical)
        index.equivalents.set(canonical, other === undefined || other?.id === node.id ? node : null)
      }
      const words = normalized.split(' ')
      const first = words[0]!
      const entries = index.phrases.get(first) ?? []
      entries.push({ node, words })
      index.phrases.set(first, entries)
      for (const word of words.filter(w => w.length > 2)) {
        const bucket = index.terms.get(stem(word)) ?? new Set()
        bucket.add(node)
        index.terms.set(stem(word), bucket)
      }
    }
  }
  for (const [first, entries] of [...index.phrases]) {
    for (const form of inflected(first)) {
      const all = index.phrases.get(form) ?? []
      for (const entry of entries) {
        const words = [form, ...entry.words.slice(1)]
        if (!index.names.has(words.join(' '))) all.push({ node: entry.node, words })
      }
      index.phrases.set(form, all)
    }
  }
  for (const [label, forms] of spokenForms) {
    const node = index.names.get(key(label))
    if (!node) continue
    for (const form of forms) {
      const normalized = key(form)
      if (index.names.has(normalized)) continue
      const words = normalized.split(' ')
      const entries = index.phrases.get(words[0]!) ?? []
      entries.push({ node, words })
      index.phrases.set(words[0]!, entries)
    }
  }
  for (const entries of index.phrases.values()) entries.sort((a, b) => b.words.length - a.words.length)
  cache.set(catalog, index)
  return index
}

export function lineage(index: Index, node: CatalogNode): CatalogNode[] {
  const path: CatalogNode[] = []
  let current: CatalogNode | undefined = node
  while (current) {
    if (path.includes(current)) throw new Error('CATALOG_CYCLE')
    path.push(current)
    current = current.parentId ? index.byId.get(current.parentId) : undefined
  }
  return path
}

export function serviceMatches(
  catalog: Catalog, requested: string, offered: string, mode: Mode, excluded: string[] = [],
): boolean {
  const index = indexCatalog(catalog)
  const target = index.byId.get(requested)
  if (target?.kind !== 'SERVICE' || !target.modes.includes(mode)) return false
  const chain = lineage(index, target).filter(row => row.kind === 'SERVICE')
  return !chain.some(row => excluded.includes(row.id))
    && chain.some(row => row.id === offered && row.modes.includes(mode))
}

const negative = /\b(?:osim|izuzev|sem|bez|ne|necu|nemoj|nikako|izbaci(?:te)?|iskljuci(?:te)?|ukloni(?:te)?|obrisi(?:te)?|izbrisi(?:te)?|brisi|odstrani|fshi|hiq|trgni|delete|clear|izkljuci|razen|brez|osven|pervec|jo|except|without|exclude|remove|not|no|don t|do not|instead of|umesto|umjesto)\b/
const reset = /\b(?:ali|nego|vec|ipak|but|instead|samo|only|tuku|ampak|por|vetem)\b/

export function findMentions(index: Index, text: string, language?: string): Mention[] {
  const found: Mention[] = []
  let excluding = false
  for (const clause of text.split(/[;.!?\n]+|,(?!\d)/u)) {
    // Albanian “në” is a preposition. Folding its accent before interpreting
    // it would turn “Në Tiranë ofroj…” into a service exclusion.
    const normalized = key(clause.replace(/(?<!\p{L})në(?!\p{L})/giu, 'in'))
      .replace(/\bne\b/g, language === 'sq' ? 'in' : 'ne')
      .replace(/\bnuk\b/g, language === 'sq' ? 'jo' : 'nuk')
      .replace(/\b(?:paint|painting)\s+(?:(?:the|a|one|two|three|\d+)\s+)?(?:room|rooms|wall|walls)\b/g, 'wall painting')
      .replace(/\b(?:nosenje|prenosenje|iznosenje|unosenje|(?:po|pre|iz|u)nese[m]?|(?:po|pre|iz|u)nesu|nosim|prenosim|preneti|prenijeti)\s+(?:(?:\d+|jedn[auo]|dve|dvije|dva|tri|cetiri|pet|sest|sedam|osam|devet|deset)\s+)?(?:kutij[aue]|paket[aue]?|dzakov\w*|kofer\w*)\b/g, 'nosenje stvari')
      .replace(/\b(?:stan|kucu|apartman)(?: od \d+ ?(?:m2|kvadrata))? (?:treba|valja) (?:ocistiti|pospremiti)\b/g, 'ciscenje stana')
      .replace(/\b(?:posle|nakon|pre|prije)\s+selidbe\b/g, ' ')
    const words = normalized.split(' ')
    const localStart = found.length
    let end = 0
    for (let i = 0; i < words.length; i++) {
      const list = index.phrases.get(words[i]!)
      if (!list) continue
      const hit = list.find(entry => entry.node.kind === 'SERVICE'
        && entry.words.every((word, j) => word === words[i + j]))
      if (!hit) continue
      const before = words.slice(end, i).join(' ')
      if (reset.test(before) || /\b(?:nudim|radim|mogu|zelim|treba mi|dodaj|ubaci|and i offer|also do|ofroj)\b/.test(before)) excluding = false
      const segment = before.replace(/\binstead of\b/g, 'umesto').split(reset).pop() ?? ''
      if (negative.test(segment) && !/\b(?:ne samo|not only)\b/.test(segment)) excluding = true
      const suffix = words.slice(i + hit.words.length).join(' ')
      const rejected = /^(?:ne radim|ne nudim|ne mogu|ne prihvatam|ne zelim|necu|is excluded|not offered)\b/.test(suffix)
      found.push({ node: hit.node, negative: excluding || rejected, clause, phrase: hit.words.join(' ') })
      i += hit.words.length - 1
      end = i + 1
    }
    // Distinguish “X privatno i Y poslovno” from “X i Y privatno”.
    const local = found.slice(localStart)
    if (local.length > 1) {
      const portions = normalized.split(/\s+(?:i|a|ali|and|dhe|pa)\s+/)
      if (portions.length === local.length && local.every((hit, i) => portions[i]!.includes(hit.phrase))) {
        for (const [i, hit] of local.entries()) hit.clause = portions[i]!
      }
    }
    if (/\b(?:ali|nego|but|ipak)$/.test(key(clause))) excluding = false
  }
  return found
}

/** Local inverted index. Include the current path and nearest contextual evidence,
 * not hundreds of unrelated names or persistent identifiers, in a model request. */
export function selectCandidates(
  catalog: Catalog | undefined,
  text: string,
  services: ServicePlan[] = [],
  limit = 28,
): CatalogNode[] {
  const index = indexCatalog(catalog)
  const scores = new Map<CatalogNode, number>()
  const add = (node: CatalogNode | undefined, amount: number) => {
    if (node && node.kind !== 'ROOT') scores.set(node, (scores.get(node) ?? 0) + amount)
  }
  for (const service of services) {
    const node = index.byId.get(service.id ?? service.parentId ?? '')
    if (node) {
      add(node, 100)
      for (const child of index.children.get(node.id) ?? []) add(child, 0.75)
    }
  }
  for (const hit of findMentions(index, text)) add(hit.node, 80)
  for (const term of new Set(key(text).split(' ').map(stem))) {
    const bucket = index.terms.get(term)
    if (!bucket) continue
    const weight = Math.log2(1 + index.byId.size / bucket.size)
    for (const node of bucket) add(node, weight)
  }
  for (const [node, score] of [...scores]) {
    const parent = node.parentId ? index.byId.get(node.parentId) : undefined
    add(parent, Math.min(score / 3, 3))
    if (score >= 3 && parent) {
      for (const sibling of index.children.get(parent.id) ?? []) add(sibling, 0.3)
    }
  }
  for (const root of index.roots) {
    for (const branch of index.children.get(root.id) ?? []) add(branch, 0.2)
  }
  return [...scores].sort((a, b) => b[1] - a[1] || a[0].id.localeCompare(b[0].id))
    .slice(0, limit).map(([node]) => node)
}

export function availableModes(index: Index, node: CatalogNode): Mode[] {
  if (node.exchange || (node.discovered && node.parentId && index.byId.get(node.parentId)?.kind === 'GROUP')) {
    return ['ON_SITE', 'REMOTE']
  }
  return node.modes
}

export function resolvePath(
  index: Index, parentId: string, path: NonNullable<ServicePlan['path']>, modes: Mode[],
): ServicePlan | undefined {
  if (!path.length || path.length > 8 || path.at(-1)?.kind !== 'SERVICE') return
  const anchor = index.byId.get(parentId)
  if (!anchor) return
  let parent = anchor
  let parentKind = anchor.kind
  const seen = new Set<string>()
  const tail: NonNullable<ServicePlan['path']> = []
  for (const step of path) {
    const label = key(step.label)
    if (seen.has(label) || !['GROUP', 'SERVICE'].includes(step.kind)
      || (parentKind === 'ROOT' && step.kind !== 'GROUP')
      || (parentKind === 'SERVICE' && step.kind !== 'SERVICE')) return
    seen.add(label)
    const match = index.names.get(label)
    if (match) {
      if (tail.length || match.kind !== step.kind || match.parentId !== parent.id) return
      parent = match
    } else {
      if (!validLabel(step.label)) return
      tail.push({ kind: step.kind, label: step.label })
    }
    parentKind = step.kind
  }
  if (parent.kind === 'SERVICE' && modes.some(mode => !availableModes(index, parent).includes(mode))) return
  if (!tail.length) return { id: parent.id, label: parent.label, modes }
  return { id: null, parentId: parent.id, path: tail, label: tail.at(-1)!.label, modes }
}

const branches: [RegExp, string][] = [
  [/^(?:fotografisanje|fotografiranje|fotografija|photography|fotografim)\b/, 'Fotografija'],
  [/^(?:snimanje|montaza snim\w*|obrada snim\w*|montaza vide\w*|obrada vide\w*|video montaza|video editing)\b/, 'Video i zvuk'],
  [/cisc|pranj|pranje|cleaning|cleaner|ciscenje|pastrim|cistenje/, 'Čišćenje i održavanje'],
  [/tapacir|namestaj|namjestaj|namestaja|drven|stolar|pohistv/, 'Nameštaj i montaža'],
  [/grafick|oslikavanje|izrada ikona|dizajn|design|ilustr|kreativ|logotip/, 'Vizuelni dizajn'],
  [/dron|elektronik|gps|uredjaja|senzor|mikroskop|microscope|stampac|projektor|teleskop|gramofon/, 'Tehnička podrška'],
  [/softver|software|programir|aplikacij|sajt|development|automatizac/, 'Razvoj softvera'],
  [/prevod|translation|perkthe|prevajanje/, 'Prevođenje tekstova'],
  [/lektor|pisanj|uredivanje|pisanje|writing/, 'Pisanje i obrada tekstova'],
  [/casovi|poduc|instrukcij|lessons|tutoring/, 'Podučavanje i razvoj veština'],
  [/restauracij|antikvitet|rukotvor|predmet|zlatarsk|nakit|metala|gravir|izrada modela/, 'Metal i specijalizovani zanati'],
  [/poprav|servis|ugradnj|odrzavan|montaza|zamen|repair|riparim|installation/, 'Dom, gradnja i popravke'],
  [/biljk|bast|vrt|povrc|zemljist|dvorist|zeleni|garden/, 'Dvorište, bašta i poljoprivreda'],
  [/mack|ptica|papagaj|zivotinj|ljubim|psa|pasa|konja|pet /, 'Kućni ljubimci'],
  [/video|zvuka|zvucn|muzik|audio|snimak|snimanje|vhs/, 'Video i zvuk'],
  [/tkan|siven|odec|odjec|krojen|heklan|tekstil/, 'Tekstil, koža i predmeti'],
]

// A catalogue alias always wins. Do not guess when multiple existing nodes
// already own different spellings in the same translation group.
export function serviceByLabel(index: Index, label: string): CatalogNode | null | undefined {
  return index.names.get(key(label)) ?? index.equivalents.get(equivalent(label) ?? '')
}

export function suggestService(
  index: Index, label: string, modes: Mode[], parent?: CatalogNode,
): ServicePlan | undefined {
  const known = serviceByLabel(index, label)
  if (known === null) return
  if (known) return known.kind === 'SERVICE' ? { id: known.id, label: known.label, modes } : undefined
  if (!validLabel(label)) return
  const translated = equivalent(label)
  label = translated ?? label
  const normalized = key(label)
  const leaf = { kind: 'SERVICE' as const, label: label[0]!.toUpperCase() + label.slice(1) }
  const branch = branches.find(([regex]) => regex.test(normalized))
  const target = (translated ? undefined : parent) ?? (branch ? index.names.get(key(branch[1])) : undefined)
  if (target) return resolvePath(index, target.id, [leaf], modes)
  const root = index.roots[0]
  if (!root) return
  return resolvePath(index, root.id, [{ kind: 'GROUP', label: 'Specijalizovane delatnosti' }, leaf], modes)
}

const introduction = /^(?:treba mi|trebam|mi treba|potrebn[ao] mi je|potrebujem|tra[žz]im|nudim|usluga|radim|dodaj(?:te)?(?: i)?|add|i (?:need|offer|provide|can offer)(?: an?)?|service|нудим|треба ми|потребн[ао] ми је|тражим|додај(?:те)?(?: и)?|ponujam|i[šs][čc]em|ofroj|m[ëe] duhet|барам|ми треба|нудам|понудувам)(?=\s|:)\s*:?\s*/iu
const boundary = /[;,!?.\n]|\s+(?:u|iz|na|za|kod|sa|od|do|v|in|at|vo|во|онлајн|у|на (?:терену?|даљину|далечина|лице место|лицу места)|код|за|до|из|në|online|on site|on-site|privatno|poslovno|daljinski|preko|putem|kao|kot|zasebno|si (?:individ|biznes)|privatisht|as an? (?:individual|business|company)|privately|commercially|sutra|danas|jutri|nesër|tomorrow|today|remote|remotely|по|приватно|пословно|сутра|денес|утре|€|\d{2,})(?=[\s.,;!?]|$)/iu
const action = /^(?:\w+(?:anje|enje|acija|cije|grafija|arstvo)|popravka|popravak|popravilo|servis|izrada|priprema|obrada|prerada|dorada|pregled|montaza|ugradnja|zamena|zamjena|prevod|dizajn|nega|njega|obuka|dresura|casovi|obnova|uredjenje|origami|3d|custom|digital|repair|design|maintenance|installation|cleaning|pastrim|riparim|izdelava)\b/
const actionLast = / (?:repairs?|servicing|restoration|installation|maintenance|digitization|illustration|tuning)$/

// Asking for a name is not permission to turn any following sentence into
// a service. In particular, “pitanje” shares an ending with action nouns.
const dialogue = /^(?:pitanj\w*|objasnjenj\w*|misljenj\w*|znacenj\w*|pojasnjenj\w*|obrazlozenj\w*|oprasanj\w*|prasanj\w*|vprasanj\w*)\b/
const qualification = /^[a-z]{3,}(?:n[iao]|sk[iao]|ck[iao]|k[oa]|ij[ae]|r[oa])\s+/
function activity(phrase: string): boolean {
  return !dialogue.test(phrase) && (action.test(phrase) || actionLast.test(phrase))
}

/** Distinct service nouns with an explicit object can be proposed directly.
 * Never publish an occupational title or conversational instructions as a name. */
export function namedService(label: string): boolean {
  if (equivalent(label)) return true
  const phrase = key(label)
  return phrase.includes(' ') && activity(phrase)
    && !/\b(?:i|a|and|dhe|or|ili|ose|nije|ne|da|zelim|ali|but|bez|without|osim|except|ako|ako moze|please|want|mozda|maybe)\b/.test(phrase)
}

export function servicePhrase(text: string, explicit = false): string | undefined {
  let raw = text.trim().replace(introduction, '')
  const declaration = /^(?:privatno|poslovno|приватно|пословно|kao firma|zasebno|kot podjetje|privatisht|si biznes|si individ|privately|commercially)\s+/iu.exec(raw)
  if (declaration) {
    const rest = raw.slice(declaration[0].length)
    if (action.test(key(rest).replace(/^([a-z]+)u\b/, '$1a'))) raw = rest
  }
  raw = raw.replace(/^(?:samo|isklju[čc]ivo|само|исклучиво|only|vet[ëe]m)\s+/iu, '')
  const first = (raw.split(boundary, 1)[0]?.trim() ?? '').replace(/\s+(?:i|и|and|dhe)$/iu,'')
  const canonical = first
    .replace(/^((?:popravk|izrad|priprem|obrad|montaž|montaz|ugradnj|zamen|zamjen|neg|njeg|obuk|dresur|obnov|[a-zčćđšž]+acij))u(?=\s|$)/iu, '$1a')
    .replace(/^((?:поправк|израд|припрем|обрад|монтаж|уградњ|замен|нег|обук|дресур|обнов|[а-яёђјљњћџ]+ациј))у(?=\s|$)/iu, '$1а')
  const phrase = key(canonical)
  if (phrase.split(' ').length > 8 || !validLabel(canonical)) return
  if (!phrase.includes(' ') && !/^(?:kaligrafija|keramika|origami|[a-z]{5,}(?:anje|enje|grafija|arstvo|izacija))$/.test(phrase)) return
  if (/^(?:ne|da|ali|samo|ponude|oko|zelim|mozes|trebam|hocu|mogu|radim|nemam|ispravka|moj|ja|neka|pomoc oko|privatno|jeste|ipak|what|please|help|my|yes|no|not|remove|exclude|only|instead|i|we|do|can|could|who|looking for)\b/.test(phrase)) return
  if (/\b(?:ili|or|ose|osim|bez|except|without|ne zelim|ne nudim|not|don t|nuk)\b/.test(phrase)) return
  if (activity(phrase) || (explicit && (phrase === 'keramika'
    || (qualification.test(phrase) && activity(phrase.replace(qualification,'')))))) return canonical
  return undefined
}
