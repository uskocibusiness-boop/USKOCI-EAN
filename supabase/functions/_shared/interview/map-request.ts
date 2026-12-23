import { privacyReason, scrubInterviewText, hasContact } from '../moderation/privacy.ts'
import { cyrillic } from '../moderation/normalize.ts'
import { anchorFor } from '../places/anchor.ts'
import { names } from '../places/names.ts'
import { clean, isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput, MapSpan } from './types.ts'

export const afterMapTopics=['details','time','payment','duration','people','service'] as const

const wordHyphens = (s:string) => s.replace(/(?<=\p{L})[‐‑](?=\p{L})/gu,'-')
const normalize = (s:string, source=false) => wordHyphens(s.normalize('NFC'))
  .replace(/\s+/gu,part=>source && /[\r\n\u2028\u2029]/u.test(part) ? '\n' : ' ').trim().toLowerCase()
const authorized = (value:string) => normalize(scrubInterviewText(value, {role:'NEED',locationAllowed:true}).text,true)
const houseNumber=/^\d{1,5}\p{L}?(?:[/-]\d{1,4}\p{L}?)?$/u
const joined=/[\p{L}\p{M}\p{N}_/‐‑-]/u
const numericTail=/^ ?(?:[.,:/⁄∕／·+‐‑‒–—−-] ?)?\p{N}/u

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
function declined(name:string, word:string, compound=false): boolean {
  if (word===name) return true
  if (name.length>=(compound?2:3) && word.startsWith(name+'-') &&
      /^(?:а|у|ом|ем|и|е)$/u.test(cyrillic(word.slice(name.length+1)))) return true
  // Fleeting "a" before r (centar → centra) is only admissible inside
  // a complete multi-word name. Never omit or rearrange a source token.
  if (compound && name.length>=6 && cyrillic(name.slice(-3))==='тар' &&
      word.startsWith(name.slice(0,-2)) && /^р(?:а|у|ом)$/u.test(cyrillic(word.slice(name.length-2)))) return true
  const last = cyrillic(name.slice(-1))
  const stem = /^[аеио]$/u.test(last) ? name.slice(0,-1) : name
  if (stem.length<3 || !word.startsWith(stem)) return false
  const ending = cyrillic(word.slice(stem.length))
  if (last==='и') return /^(?:ом|ем|ог|ег|им|има)$/u.test(ending)
  if (last==='а') return /^(?:ој|ом|и|е|у)$/u.test(ending)
  if (last==='о' || last==='е') return /^(?:а|у|ом|ем|ог|ег|им)$/u.test(ending)
  return /^(?:а|у|ом|ем)$/u.test(ending)
}

function sameName(name:string, word:string, compound:boolean) {
  // Compare words across scripts without folding accents or changing the
  // source indices. A Latin digraph can be a single Cyrillic letter.
  if (name!==word && /[а-яђјљњћџ]/u.test(name)!==/[а-яђјљњћџ]/u.test(word)) {
    if ([word,name].some(part=>/[а-яђјљњћџ]/u.test(part) && /[a-zčćđšž]/u.test(part))) return false
    name=cyrillic(name)
    word=cyrillic(word)
  }
  const parts=name.split('-'), given=word.split('-')
  if (parts.length===1) return declined(name,word,compound)
  return parts.length===given.length && parts.every((part,i)=>declined(part,given[i]!))
}

// A token can end before a decimal, time, range or separated digit group.
// Apply the same boundaries to literal and declined names and saved offsets.
function cutNumber(source:string,start:number,end:number) {
  const text=source.slice(start,end)
  if (/^\p{N}/u.test(text) && /\p{N} ?(?:[.,:/⁄∕／·+‐‑‒–—−-] ?)?$/u.test(source.slice(0,start))) return true
  const rest=source.slice(end)
  if (/^ \p{N}/u.test(rest)) return true
  return /\p{N}\p{L}?$/u.test(text) &&
    (numericTail.test(rest) || /^ ?[/⁄∕／‐‑‒–—−-] ?\p{L}|^ \p{L}(?:$|[.,;!?])/u.test(rest))
}

// After confirmation the source and public sentence can both be inflected.
// Compare against a common form under the existing rules, only to exclude
// a name from publication. Never expand what can be searched or displayed.
function sharedStem(first:string,second:string,compound:boolean) {
  const a=cyrillic(first), b=cyrillic(second)
  if (!compound && Math.min(a.length,b.length)<6) return false
  for (let end=a.length-1;end>=Math.max(3,a.length-3);end--) {
    const stem=a.slice(0,end)
    if (!b.startsWith(stem)) continue
    for (const base of [stem,stem+'и',stem+'а',stem+'о']) {
      if (declined(base,a,compound) && declined(base,b,compound)) return true
    }
  }
  return false
}

// Only words may change endings or script. An optional final house number
// (including any suffix) must be a single unchanged token in the same span.
function nameSpan(source:string, name:string, mode:'source'|'compare'|'public'='source') {
  const words = name.split(' ')
  const numbered=houseNumber.test(words.at(-1)!)
  const names=numbered ? words.length-1 : words.length
  if (!names || !words.slice(0,names).every(part=>/^[a-zčćđšžа-яђјљњћџ]+(?:-[a-zčćđšžа-яђјљњћџ]+)*$/u.test(part))) return
  const tokens = [...source.matchAll(/[\p{L}\p{M}\p{N}_/‐‑-]+/gu)]
  for (let i=0; i+words.length<=tokens.length; i++) {
    const start=tokens[i]!.index
    let end=start
    if (!words.every((part,j)=>{
      const token=tokens[i+j]!
      if (j && source.slice(end,token.index)!==' ') return false
      end=token.index+token[0].length
      const word=token[0]
      if (j===names) return word===part
      return sameName(part,word,names>1) || (mode!=='source' && sameName(word,part,names>1))
        || (mode==='public' && sharedStem(part,word,names>1))
    })) continue
    if (mode==='source' && (/\p{N} $/u.test(source.slice(0,start)) || cutNumber(source,start,end))) continue
    // A declined abbreviation already contains the exact selected name.
    const dash=numbered ? -1 : source.slice(start,end).lastIndexOf('-')
    const size=dash>0 && cyrillic(source.slice(start,start+dash))===cyrillic(name) ? dash : end-start
    return {start,size}
  }
}

/** Compare only the address part of an owner's private answer. This copy
 * is never displayed, stored, sent to a provider or used for a lookup. */
export function withoutStops(sentence:string, accepted:ReadonlySet<string>) {
  if (!accepted.size) return sentence
  let text=cyrillic(normalize(sentence)).replace(/ (?:бр\.?|број) (?=\d)/gu,' ')
  for (const value of [...accepted].sort((a,b)=>b.length-a.length)) {
    const name=cyrillic(normalize(value))
    if (name.length<3) continue
    let offset=0
    while (offset<text.length) {
      const rest=text.slice(offset)
      const span=literalSpan(rest,name) ?? nameSpan(rest,name,'compare')
      if (!span || !span.size) break
      const pos=offset+span.start
      if (cutNumber(text,pos,pos+span.size)) { offset=pos+span.size; continue }
      text=text.slice(0,pos)+'…'+text.slice(pos+span.size)
      offset=pos+1
    }
  }
  return text
}

export function mentionsPhrase(sentence:string, value:string, bareStreet=false) {
  const name=cyrillic(normalize(value)), text=cyrillic(normalize(sentence))
  if (name.length<3) return false
  if (literalSpan(text,name)) return true
  if (name.length>120) return false
  // Dropping the house number is not a safe way to repeat a private street.
  const last=bareStreet ? name.lastIndexOf(' ') : -1
  const street=last>=3 && houseNumber.test(name.slice(last+1)) ? name.slice(0,last) : name
  return !!nameSpan(text,street,'compare')
}

function literalSpan(source:string, phrase:string) {
  for (let start=source.indexOf(phrase); start>=0; start=source.indexOf(phrase,start+1)) {
    const end=start+phrase.length
    if (joined.test(source[start-1]??'') || joined.test(source[end]??'')) continue
    if (cutNumber(source,start,end)) continue
    return {start,size:phrase.length}
  }
}

// A public field needs a whole, distinctive lookup name. Reuse the same
// script and case comparisons as the authorized lookup, never a substring.
export function copiesLookupName(value:string, phrase:string, locations:readonly string[]) {
  const full=cyrillic(normalize(phrase))
  const last=full.lastIndexOf(' ')
  let name=last>0 && houseNumber.test(full.slice(last+1)) ? full.slice(0,last) : full
  const dash=name.lastIndexOf('-')
  if (dash>=3 && !name.includes(' ') && declined(name.slice(0,dash),name)) name=name.slice(0,dash)
  const text=cyrillic(normalize(value))
  if (full!==name && (literalSpan(text,full) || nameSpan(text,full,'public'))) return true
  if ((name.match(/\p{L}/gu)?.length ?? 0)<4) return false
  for (const location of locations) for (const part of location.split(',')) {
    const town=cyrillic(normalize(part))
    const span=nameSpan(town,name,'compare')
    if (town===name || (span?.start===0 && span.size===town.length)) return false
  }
  return !!(literalSpan(text,name) || nameSpan(text,name,'public'))
}

/** A street may arrive one turn before the city. Keep only offsets into the
 * preceding authorized user turn, never a second copy of its private text.
 * The response, permissions and turn order must all confirm the continuation. */
export function pendingStreet(input:InterviewInput) {
  const marker=input.facts?.pendingStreet
  const last=input.history?.at(-2)
  if (!marker || marker.stop!==1 || !input.locationAllowed || input.role!=='NEED' || !input.requestId ||
      input.facts?.locations?.length || input.facts?.mapRequest || (input.confirmedPlaces??0)!==0 ||
      (input.focus?.placeIndex!==undefined && input.focus.placeIndex!==0) ||
      !Number.isSafeInteger(marker.expiresAt) || marker.length>900 ||
      !last || last.role!=='user' || input.history?.at(-1)?.role!=='assistant' ||
      !(marker.expiresAt>Date.parse(input.now)) || marker.start<0 || marker.size<3 || marker.size>120) return
  const text=authorized(last.text)
  const end=marker.start+marker.size
  if (!Number.isInteger(marker.start) || !Number.isInteger(marker.size) ||
      text.length!==marker.length || end>text.length || cutNumber(text,marker.start,end)) return
  const phrase=text.slice(marker.start,end)
  if (/\p{N}/u.test(phrase) && (joined.test(text[marker.start-1]??'') || joined.test(text[end]??''))) return
  return {stop:marker.stop,phrase}
}

function checkedSpan(source:string, phrase:string, inflected:boolean) {
  if (!clean(phrase,120) || !/^[\p{L}\p{M}\p{N} .’'\-()/]+$/u.test(phrase)
    || hasContact(phrase) || privacyReason(phrase) === 'PRIVATE_DATA') return
  const name=normalize(phrase)
  return literalSpan(source,name) ?? (inflected ? nameSpan(source,name) : undefined)
}

const normalizedHint=(phrase:string)=>wordHyphens(phrase.normalize('NFC').trim().replace(/ +/g,' '))

// Confirming a pin retires the geocoder's response immediately. Mark the
// words actually found in the owner's message, never the provider label.
export function lookupSpans(input:InterviewInput, names:ReadonlySet<string>):MapSpan[] {
  if (!names.size || input.role!=='NEED' || !input.locationAllowed || !input.requestId) return []
  const source=authorized(input.text)
  const out:MapSpan[]=[]
  for (const name of names) {
    const span=checkedSpan(source,name,input.market==='RS')
    if (span && span.size>=3 && span.size<=120 && !out.some(([a,b])=>a===span.start && b===span.size))
      out.push([span.start,span.size])
  }
  return out
}

// This data is only for checking a change to public copy. A past location
// never gives permission to look anything up or to propose another pin.
export function* previousLookupNames(input:InterviewInput) {
  if (!input.locationAllowed || input.role!=='NEED' || !input.requestId) return
  for (const turn of input.history??[]) {
    if (turn.role!=='user' || !turn.sharedLocation || turn.privateMap ||
        !Array.isArray(turn.mapSpans) || !turn.mapSpans.length || turn.mapSpans.length>12) continue
    const text=authorized(turn.text)
    for (const span of turn.mapSpans) {
      if (!Array.isArray(span) || span.length!==2) continue
      const [start,size]=span
      if (!Number.isInteger(start) || !Number.isInteger(size) || start<0 || size<3 ||
          size>120 || start+size>text.length) continue
      yield text.slice(start,start+size)
    }
  }
}

export function sameLocality(a:string,b:string,serbian:boolean) {
  if (!serbian) return normalize(a)===normalize(b)
  if (cyrillic(normalize(a))===cyrillic(normalize(b))) return true
  const first=anchorFor(a,'RS'), second=anchorFor(b,'RS')
  return !!first && first.placeId===second?.placeId && first.kind===second.kind && first.label===second.label
}

function numberedStreet(value:string) {
  const space=value.lastIndexOf(' ')
  return space>0 && houseNumber.test(value.slice(space+1)) ? value.slice(0,space) : undefined
}

/** Expose only ordinal positions. The original label and the provider's
 * result cannot be used to search a different city or another draft. */
export function editableProposals(input:InterviewInput) {
  const old=input.facts?.mapRequest
  if (!old?.expiresAt || !(old.expiresAt>Date.parse(input.now)) || input.confirmedPlaces ||
      !input.locationAllowed || !input.requestId || input.role!=='NEED') return
  const editable=old.queries.flatMap((query,i)=>{
    const city=input.facts?.locations?.[i]
    return city && query?.endsWith(', '+city) && isPlain(old.suggestions?.[i]) &&
      numberedStreet(query.slice(0,-city.length-2)) ? [i+1] : []
  })
  return editable.length?editable:undefined
}

// Only the live request of this draft can supply the unchanged part of an
// explicit edit. Never recover a street from chat history or a provider label.
function priorStop(input:InterviewInput,facts:InterviewFacts,i:number) {
  const old=input.facts?.mapRequest, city=input.facts?.locations?.[i]
  const query=old?.queries[i], hit=old?.suggestions?.[i], change=facts.locationChange
  const next=facts.locations?.[i]
  if (input.role!=='NEED' || !input.locationAllowed || input.confirmedPlaces || !input.requestId ||
      (change && (!change.stops.length || change.turnId!==input.requestId)) ||
      !old?.turnId || old.turnId===input.requestId || typeof old.expiresAt!=='number' ||
      !Number.isSafeInteger(old.expiresAt) || !(old.expiresAt>Date.parse(input.now)) ||
      !city || !next || (city!==next && (input.market!=='RS' || cyrillic(normalize(city))!==cyrillic(normalize(next)))) ||
      old.queries.length!==facts.locations?.length ||
      old.queries.length!==input.facts?.locations?.length || !query?.endsWith(', '+city) || !hit || hit==='unavailable') return
  return {name:query.slice(0,-city.length-2),hit,changed:change?.stops.includes(i+1)}
}

// Echoing a neighbour while editing another stop must not discard its
// existing result. This match cannot authorize a new provider request.
export function repeatedStop(input:InterviewInput,facts:InterviewFacts,i:number,lookup:unknown) {
  if (!isPlain(lookup) || lookup.extend || typeof lookup.phrase!=='string') return
  const prior=priorStop(input,facts,i)
  if (prior?.changed===false && normalize(lookup.phrase)===normalize(prior.name)) return prior.hit
}

function correctedNumber(input:InterviewInput,facts:InterviewFacts,i:number,source:string,phrase:string,extend:boolean) {
  if (input.market!=='RS' || (input.focus?.placeIndex!==undefined && input.focus.placeIndex!==i)) return
  const prior=priorStop(input,facts,i)
  if (!prior || prior.changed===false) return
  if (isPlain(prior.hit) && (!clean(prior.hit.resolutionId,100) || !clean(prior.hit.placeId,100))) return
  // SEARCH already selects the only stop in a verified one-point proposal.
  // Never infer this permission for an unresolved or multi-stop itinerary.
  const single=facts.locations?.length===1 && !facts.partialRoute && !input.facts?.partialRoute &&
    input.facts?.mapRequest?.suggestions?.length===1 && isPlain(prior.hit)
  const marked=prior.changed && (extend || !houseNumber.test(phrase))
  if (!single && !marked) return
  const street=numberedStreet(prior.name)
  if (!street) return
  const repeated=numberedStreet(phrase)
  if (repeated && cyrillic(normalize(repeated))!==cyrillic(normalize(street))) return
  const number=repeated ? phrase.slice(repeated.length+1) : phrase
  if (!houseNumber.test(number) || !checkedSpan(source,number,false) ||
      normalize(prior.name)===normalize(street+' '+number)) return
  return street+' '+number
}

// For irregular town cases, require a complete registered variant in the
// current text. Never use accent-folded search results as authority.
function townVariant(source:string,city:string) {
  const town=anchorFor(city,'RS')
  if (town?.kind!=='city' || cyrillic(normalize(town.label))!==cyrillic(normalize(city))) return false
  const text=cyrillic(source)
  return names[Number(town.placeId.slice(3))]?.aliases?.some(alias=>
    alias.length>=3 && literalSpan(text,cyrillic(normalize(alias))))
}

/** A route with a gap must not issue even a partial lookup. Still protect
 * the same authorized private fragments from publication on this turn. */
export function protectRouteHints(input:InterviewInput, hints:unknown, size:number, names:Set<string>) {
  if (!input.locationAllowed || !input.requestId || !Array.isArray(hints) || !hints.length || hints.length>size) return
  const source=authorized(input.text)
  for (const hint of hints) {
    if (!hint || !Number.isInteger(hint.stop) || hint.stop<1 || hint.stop>size || typeof hint.phrase!=='string') continue
    const phrase=normalizedHint(hint.phrase)
    if (checkedSpan(source,phrase,input.market==='RS' && !hint.extend)) names.add(phrase)
  }
}

/** A lookup must be a fragment Gemini identified in an authorized user turn.
 * Malformed optional hints never trigger a network call or erase a valid turn. */
export function newMapRequest(input: InterviewInput, facts: InterviewFacts, hints: unknown) {
  if (!input.locationAllowed || !input.requestId || input.role !== 'NEED'
    || !Array.isArray(hints) || !hints.length || hints.length > (facts.locations?.length || 1)) return
  const current = authorized(input.text)
  const pending = pendingStreet(input)
  const localityKey = (s:string) => input.market==='RS' ? cyrillic(normalize(s)) : normalize(s)
  const queries = (facts.locations ?? []).map(():string|null => null)
  for (const hint of hints) {
    if (!hint || !Number.isInteger(hint.stop) || typeof hint.phrase !== 'string') continue
    const i = hint.stop - 1
    if (i<0 || i>=Math.max(1,queries.length)) continue
    const city = facts.locations?.[i]
    const resume = !!pending && pending.stop===hint.stop && hint.extend===true && hint.phrase===''
    const source = resume ? pending.phrase : current
    const phrase = resume ? source : normalizedHint(hint.phrase)
    const townOnly=!!city && hint.extend===true && !resume && sameLocality(city,phrase,input.market==='RS')
    const span=checkedSpan(source,phrase,input.market==='RS' && (!hint.extend || townOnly || !!numberedStreet(phrase)))
    if (!city) {
      if (span && !resume && hint.stop===1 && !input.facts?.locations?.length && current.length<=900 &&
        span.size>=3 && span.size<=120 && /\p{L}/u.test(phrase) && Number.isFinite(Date.parse(input.now))) {
        facts.pendingStreet={stop:1,...span,
          length:current.length,expiresAt:Date.parse(input.now)+15*60_000}
      }
      continue
    }
    const correction=!resume && (hint.extend===true || houseNumber.test(phrase) || (!span && numberedStreet(phrase)))
      ? correctedNumber(input,facts,i,current,phrase,hint.extend===true) : undefined
    if (!correction && !span && !(townOnly && input.market==='RS' && townVariant(current,phrase))) continue
    let street = correction ?? phrase
    if (!correction && !resume && hint.extend===true) {
      const old = input.facts?.mapRequest
      const stop = old?.suggestions?.[i]
      const prior = old?.queries[i]
      const locality = input.facts?.locations?.[i]
      if ((stop !== 'missing' && stop !== 'several') || !locality || !prior?.endsWith(', '+locality)) continue
      if (old?.expiresAt!==undefined && !(old.expiresAt>Date.parse(input.now))) continue
      // A corrected number is not evidence for moving a previous private
      // street to another town. Require that town in the same user turn.
      if (!townOnly && !sameLocality(city,locality,input.market==='RS') &&
          !checkedSpan(current,city,input.market==='RS')) continue
      const original = prior.slice(0,-locality.length-2)
      if (!houseNumber.test(phrase) && (phrase.length < 3 || !/\p{L}/u.test(phrase))) continue
      const full=localityKey(phrase), oldName=localityKey(original)
      const priorStreet=numberedStreet(original)
      // Gemini chose an explicit supplement. Keep the street for a town
      // or number correction, never concatenate two house numbers. A full
      // newly supplied numbered address stands on its own.
      if (townOnly) street=original
      else if (priorStreet && houseNumber.test(phrase)) street=priorStreet+' '+phrase
      else if (!(priorStreet && numberedStreet(phrase)) && !literalSpan(full,oldName) && !nameSpan(full,oldName,'compare'))
        street=original+' '+phrase
    }
    if (street.length < 3 || houseNumber.test(street) || !/\p{L}/u.test(street)) continue
    // A registered inflection of the same town is not an address. Do not
    // search for the town twice and turn its centre into a proposed pin.
    if (sameLocality(city,street,input.market==='RS')) continue
    const query = street + ', ' + city
    if (query.length <= 200 && !queries[i]) queries[i] = query
  }
  if (queries.some(Boolean)) return {turnId:input.requestId,queries}
}
