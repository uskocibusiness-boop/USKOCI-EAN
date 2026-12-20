import { validPoint } from '../map/geometry.ts'
import { anchorFor, neighborhoods } from '../places/anchor.ts'
import { placeById, placeName } from '../places/index.ts'
import { localityName } from '../places/locality.ts'
import { searchKey } from '../places/names.ts'
import type { Language } from '../region/index.ts'
import { readyPoints, selectedPoints, type Confirmed, type Draft } from './models.ts'

/** The draft determines the stops. Chat text only selects the row to attach
 * them to. Never infer a new label, coordinate or confirmation from a turn. */
export function inlinePointTurn(d?: Draft): string | undefined {
  if (!d || d.role !== 'NEED' || d.market !== 'RS' || (d.stage !== 'ASK' && d.stage !== 'READY')) return
  const labels = d.facts.locations
  if (!labels?.length || labels.length > 12 || labels.some(label => !label?.trim()) || d.missing.includes('locations')) return
  if (!d.facts.services.some(s => s.modes.length === 1 && s.modes[0] === 'ON_SITE')) return
  const answered = d.turns.filter(turn => turn.state === 'DONE' && turn.reply?.trim())
  if (!answered.length) return
  const explicit = answered.findLast(turn => 'placesChanged' in turn && turn.placesChanged === true)
  if (explicit) return explicit.requestId

  const terms = new Set<string>()
  const short = new Set<string>()
  for (const label of labels) {
    const anchor = anchorFor(label, d.market)
    const variants = anchor?.kind === 'neighborhood' ?
      neighborhoods.find(item => item.label === anchor.label)?.aliases : anchor?.place.aliases
    for (const name of [label, anchor?.label, ...variants ?? []]) {
      if (name) {
        const key = searchKey(name)
        // Short abbreviations and plain 'nisu' can be measurements or
        // ordinary words in later turns. They should not move the card.
        if (key.length > 2 && key !== 'nisu') terms.add(' ' + key + ' ')
        else if (key.length === 2) short.add(key)
      }
    }
  }
  const relevant = answered.findLast(turn => {
    if (turn.focus) return turn.focus.field === 'places'
    const text = ' ' + searchKey(turn.text) + ' '
    if (terms.has(' nis ') && (/\bnišu\b|нишу/iu.test(turn.text) || /\b(?:u|ka|prema|pri) nisu\b/u.test(text))) return true
    if (short.size && text.trim().split(' ').some((word, i, words) =>
      short.has(word) && !/\d$/u.test(words[i - 1] ?? ''))) return true
    for (const term of terms) if (text.includes(term)) return true
    return false
  })
  return (relevant ?? answered.at(-1))?.requestId
}

export function usablePin(point: Confirmed | null | undefined, draft: Draft): point is Confirmed {
  return point?.confirmed === true && validPoint(point) && placeById(point.placeId)?.market === draft.market
}

/** The inline card is intentionally unable to display notes, coordinates,
 * provider street addresses or arbitrary strings copied from the dialogue. */
export function pointName(label: string, pin: Confirmed | null, language: Language): string {
  const hint = pin ? null : anchorFor(label, 'RS')
  const place = pin ? placeById(pin.placeId) : hint?.place
  if (!place || place.market !== 'RS') return ''
  if (pin?.city?.trim()) return localityName(pin, language)
  const parent = place.parent && placeById(place.parent)
  const city = placeName(place, language)
  if (parent) return city + ', ' + placeName(parent, language)
  return localityName({ city, area: hint?.kind === 'neighborhood' ? hint.label : undefined }, language)
}

type Points = (Confirmed | null)[]
export type PointProgress = {
  id: string
  version: number
  labels: readonly string[]
  index?: number
  points: Points
}

export function pointProgress(draft: Draft, pending?: PointProgress): PointProgress {
  if (pending && pending.id === draft.id && pending.version === draft.version) return pending
  const labels = draft.facts.locations ?? []
  // A price or time answer can advance the version while a second stop is
  // still missing. Carry only local, partial work for this unchanged route.
  const keep = pending?.id === draft.id && pending.points.includes(null) &&
    labels.length === pending.labels.length && labels.every((label, i) => label === pending.labels[i])
  const points = selectedPoints(draft).map((point, i) => {
    const local = keep && pending ? pending.points[i] : null
    if (!draft.points[i] && usablePin(local, draft)) return local
    return usablePin(point, draft) ? point : null
  })
  return { id: draft.id, version: draft.version, labels, points }
}

export function samePin(a: Confirmed, b?: Confirmed) {
  return !!b && a.latitude === b.latitude && a.longitude === b.longitude && a.placeId === b.placeId &&
    a.resolutionId === b.resolutionId && (a.note ?? '').trim() === (b.note ?? '').trim()
}

/** One versioned mutation for the entire ordered route. A partial selection
 * stays inside the editor until all stops are available. */
export function choosePoint(draft: Draft, current: PointProgress, pin: Confirmed) {
  const { id, version, index } = current
  if (id !== draft.id || version !== draft.version || index == null || !(index in current.points) ||
    !usablePin(pin, draft)) return
  const points = current.points.map((previous, i) => i === index ? pin : previous)
  const missing = points.findIndex(point => point === null)
  const next: PointProgress = { ...current, points, index: missing < 0 ? undefined : missing }
  const changed = readyPoints(points) &&
    (draft.points.length !== points.length || points.some((point, i) => !samePin(point, draft.points[i])))
  return { next, save: changed ? points : undefined }
}
