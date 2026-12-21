import { privacyReason, scrubInterviewText, hasContact } from '../moderation/privacy.ts'
import { clean } from './text.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

const normalize = (s:string) => s.normalize('NFC').replace(/\s+/gu,' ').trim().toLowerCase()
const authorized = (value:string) => normalize(scrubInterviewText(value, {role:'NEED',locationAllowed:true}).text)

/** A street may arrive one turn before the city. Keep only offsets into the
 * preceding authorized user turn, never a second copy of its private text.
 * The response, permissions and turn order must all confirm the continuation. */
export function pendingStreet(input:InterviewInput) {
  const marker=input.facts?.pendingStreet
  const last=input.history?.at(-2)
  if (!marker || !input.locationAllowed || input.role!=='NEED' || !input.requestId ||
      !last || last.role!=='user' || input.history?.at(-1)?.role!=='assistant' ||
      !(marker.expiresAt>Date.parse(input.now)) || marker.start<0 || marker.size<3 || marker.size>120) return
  const text=authorized(last.text)
  if (text.length!==marker.length || marker.start+marker.size>text.length) return
  return {stop:marker.stop,phrase:text.slice(marker.start,marker.start+marker.size)}
}

/** A lookup must be a fragment Gemini identified in an authorized user turn.
 * Malformed optional hints never trigger a network call or erase a valid turn. */
export function newMapRequest(input: InterviewInput, facts: InterviewFacts, hints: unknown) {
  if (!input.locationAllowed || !input.requestId || input.role !== 'NEED'
    || !Array.isArray(hints) || !hints.length || hints.length > (facts.locations?.length || 1)) return
  const current = authorized(input.text)
  const pending = pendingStreet(input)
  const queries = (facts.locations ?? []).map(():string|null => null)
  for (const hint of hints) {
    if (!hint || !Number.isInteger(hint.stop) || typeof hint.phrase !== 'string') continue
    const i = hint.stop - 1
    if (i<0 || i>=Math.max(1,queries.length)) continue
    const city = facts.locations?.[i]
    const resume = !!pending && pending.stop===hint.stop && hint.extend===true && hint.phrase===''
    const source = resume ? pending.phrase : current
    const phrase = resume ? source : hint.phrase.normalize('NFC').trim().replace(/ +/g,' ')
    if (!clean(phrase,120) || !/^[\p{L}\p{M}\p{N} .’'\-()/]+$/u.test(phrase)
      || hasContact(phrase) || privacyReason(phrase) === 'PRIVATE_DATA' || !source.includes(normalize(phrase))) continue
    if (!city) {
      if (!resume && hint.stop===1 && !input.facts?.locations?.length && current.length<=900 &&
        normalize(phrase).length>=3 && /\p{L}/u.test(phrase) && Number.isFinite(Date.parse(input.now))) {
        facts.pendingStreet={stop:1,start:current.indexOf(normalize(phrase)),size:normalize(phrase).length,
          length:current.length,expiresAt:Date.parse(input.now)+15*60_000}
      }
      continue
    }
    let street = phrase
    if (!resume && hint.extend===true) {
      const old = input.facts?.mapRequest
      const stop = old?.suggestions?.[i]
      const prior = old?.queries[i]
      const locality = input.facts?.locations?.[i]
      if ((stop !== 'missing' && stop !== 'several') || !locality || !prior?.endsWith(', '+locality)) continue
      const original = prior.slice(0,-locality.length-2)
      if (/^\d{1,5}\p{L}?([/-]\d{1,4})?$/u.test(phrase)) {
        if (!new RegExp('(?:^|[^\\p{L}\\p{N}])'+phrase+'(?![\\p{L}\\p{N}])','iu').test(source)) continue
      } else if (phrase.length < 3 || !/\p{L}/u.test(phrase)) continue
      street = normalize(city)===normalize(phrase) ? original : original + ' ' + phrase
    }
    if (street.length < 3 || !/\p{L}/u.test(street) || normalize(city) === normalize(street)) continue
    const query = street + ', ' + city
    if (query.length <= 200 && !queries[i]) queries[i] = query
  }
  if (queries.some(Boolean)) return {turnId:input.requestId,queries}
}
