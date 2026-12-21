import { privacyReason, scrubInterviewText, hasContact } from '../moderation/privacy.ts'
import { cyrillic } from '../moderation/normalize.ts'
import { clean, isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

const wordHyphens = (s:string) => s.replace(/(?<=\p{L})[‐‑](?=\p{L})/gu,'-')
const normalize = (s:string) => wordHyphens(s.normalize('NFC')).replace(/\s+/gu,' ').trim().toLowerCase()
const authorized = (value:string) => normalize(scrubInterviewText(value, {role:'NEED',locationAllowed:true}).text)

/** A verified proposal still needs the user's confirmation at every stop. */
export function proposedMap(facts: InterviewFacts, now: string): boolean {
  const { suggestions, expiresAt } = facts.mapRequest ?? {}
  if (!Array.isArray(facts.locations) || !facts.locations.length || !Array.isArray(suggestions)
    || suggestions.length !== facts.locations.length) return false
  if (expiresAt !== undefined && !(Number.isFinite(expiresAt) && expiresAt > Date.parse(now))) return false
  for (const point of suggestions) if (!isPlain(point)) return false
  return true
}

// Compare only the ending of an intact word. Do not derive a name, infer
// what is a landmark, or fold accents in the stem. Gemini supplies the name.
function declined(name:string, word:string): boolean {
  if (word===name) return true
  if (name.length>=3 && word.startsWith(name+'-') &&
      /^(?:а|у|ом|ем|и|е)$/u.test(cyrillic(word.slice(name.length+1)))) return true
  const last = cyrillic(name.slice(-1))
  const stem = /^[аеио]$/u.test(last) ? name.slice(0,-1) : name
  if (stem.length<3 || !word.startsWith(stem)) return false
  const ending = cyrillic(word.slice(stem.length))
  if (last==='и') return /^(?:ом|ем|ог|ег|им|има)$/u.test(ending)
  if (last==='а') return /^(?:ој|ом|и|е|у)$/u.test(ending)
  if (last==='о' || last==='е') return /^(?:а|у|ом|ем|ог|ег|им)$/u.test(ending)
  return /^(?:а|у|ом|ем)$/u.test(ending)
}

function sameName(name:string, word:string) {
  const parts=name.split('-'), given=word.split('-')
  if (parts.length===1) return declined(name,word)
  return parts.length===given.length && parts.every((part,i)=>declined(part,given[i]!))
}

// For Serbian names only: the same consecutive words, in order, without
// intervening punctuation or any number. Keep offsets into the source.
function nameSpan(source:string, name:string, redact=false) {
  if (!/^[a-zčćđšžа-яђјљњћџ]+(?:[ -][a-zčćđšžа-яђјљњћџ]+)*$/u.test(name)) return
  const words = name.split(' ')
  const tokens = [...source.matchAll(/[\p{L}\p{M}\p{N}_/‐‑-]+/gu)]
  for (let i=0; i+words.length<=tokens.length; i++) {
    const start=tokens[i]!.index
    let end=start
    if (!words.every((part,j)=>{
      const token=tokens[i+j]!
      if (j && source.slice(end,token.index)!==' ') return false
      end=token.index+token[0].length
      const word=token[0]
      return sameName(part,word) || (redact && sameName(word,part))
    })) continue
    if (!redact && (/\p{N} $/u.test(source.slice(0,start)) || /^ \p{N}/u.test(source.slice(end)))) continue
    // A declined abbreviation already contains the exact selected name.
    const size=source.startsWith(name+'-',start) ? name.length : end-start
    return {start,size}
  }
}

export function mentionsPhrase(sentence:string, value:string) {
  const name=cyrillic(normalize(value)), text=cyrillic(normalize(sentence))
  return name.length>2 && (text.includes(name) || (name.length<=120 && !!nameSpan(text,name,true)))
}

function literalSpan(source:string, phrase:string) {
  const joined=/[\p{L}\p{M}\p{N}_/‐‑-]/u
  for (let start=source.indexOf(phrase); start>=0; start=source.indexOf(phrase,start+1)) {
    const end=start+phrase.length
    if (joined.test(source[start-1]??'') || joined.test(source[end]??'')) continue
    if (/^\p{N}/u.test(phrase) && /\p{N}(?:[.,:]| ?[/‐‑–-] ?)$/u.test(source.slice(0,start))) continue
    if (/\p{N}$/u.test(phrase) && /^(?:[.,:]| ?[/‐‑–-] ?)\p{N}/u.test(source.slice(end))) continue
    return {start,size:phrase.length}
  }
}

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
    const phrase = resume ? source : wordHyphens(hint.phrase.normalize('NFC').trim().replace(/ +/g,' '))
    if (!clean(phrase,120) || !/^[\p{L}\p{M}\p{N} .’'\-()/]+$/u.test(phrase)
      || hasContact(phrase) || privacyReason(phrase) === 'PRIVATE_DATA') continue
    const name=normalize(phrase)
    const span=literalSpan(source,name) ?? (input.market==='RS' && !hint.extend ? nameSpan(source,name) : undefined)
    if (!span) continue
    if (!city) {
      if (!resume && hint.stop===1 && !input.facts?.locations?.length && current.length<=900 &&
        span.size>=3 && span.size<=120 && /\p{L}/u.test(phrase) && Number.isFinite(Date.parse(input.now))) {
        facts.pendingStreet={stop:1,...span,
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
      if (!/^\d{1,5}\p{L}?([/-]\d{1,4})?$/u.test(phrase) && (phrase.length < 3 || !/\p{L}/u.test(phrase))) continue
      street = normalize(city)===normalize(phrase) ? original : original + ' ' + phrase
    }
    if (street.length < 3 || !/\p{L}/u.test(street) || normalize(city) === normalize(street)) continue
    const query = street + ', ' + city
    if (query.length <= 200 && !queries[i]) queries[i] = query
  }
  if (queries.some(Boolean)) return {turnId:input.requestId,queries}
}
