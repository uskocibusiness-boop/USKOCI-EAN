import { accessNumberPrefix, explicitStreetLookup, mapReplyReason } from '../moderation/privacy.ts'
import { cyrillic, fold } from '../moderation/normalize.ts'
import { anchorFor, neighborhoodFor, neighborhoods } from '../places/anchor.ts'
import { names } from '../places/names.ts'
import { clean, isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

export const afterMapTopics=['details','time','payment','duration','people','service'] as const

const wordHyphens = (s:string) => s.replace(/(?<=\p{L})[‐‑](?=\p{L})/gu,'-')
const normalize = (s:string, source=false) => wordHyphens(s.normalize('NFC'))
  .replace(/\s+/gu,part=>source && /[\r\n\u2028\u2029]/u.test(part) ? '\n' : ' ').trim().toLowerCase()
const authorized = (value:string) => normalize(value,true)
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
  // A fragment inside an email or an explicitly marked access credential
  // is never a standalone location for the external geocoder. The complete
  // message stays intact in the conversation.
  if (source[start-1]==='@' || source[end]==='@') return true
  if (houseNumber.test(text)) {
    const prefix=source.slice(Math.max(0,start-48),start).split(/[,.!?;\n]/u).at(-1)!
    if (accessNumberPrefix(prefix)) return true
  }
  if (/^\p{N}/u.test(text) && /\p{N} ?(?:[.,:/⁄∕／·+‐‑‒–—−-] ?)?$/u.test(source.slice(0,start))) return true
  const rest=source.slice(end)
  if (/^ \p{N}/u.test(rest)) return true
  return /\p{N}\p{L}?$/u.test(text) &&
    (numericTail.test(rest) || /^ ?[/⁄∕／‐‑‒–—−-] ?\p{L}|^ \p{L}(?:$|[.,;!?])/u.test(rest))
}

// Only words may change endings or script. An optional final house number
// (including any suffix) must be a single unchanged token in the same span.
function nameSpan(source:string, name:string, mode:'source'|'compare'='source') {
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
    })) continue
    if (mode==='source' && (/\p{N} $/u.test(source.slice(0,start)) || cutNumber(source,start,end))) continue
    // A declined abbreviation already contains the exact selected name.
    const dash=numbered ? -1 : source.slice(start,end).lastIndexOf('-')
    const size=dash>0 && cyrillic(source.slice(start,start+dash))===cyrillic(name) ? dash : end-start
    return {start,size}
  }
}

function literalSpan(source:string, phrase:string) {
  for (let start=source.indexOf(phrase); start>=0; start=source.indexOf(phrase,start+1)) {
    const end=start+phrase.length
    if (joined.test(source[start-1]??'') || joined.test(source[end]??'')) continue
    if (cutNumber(source,start,end)) continue
    return {start,size:phrase.length}
  }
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
  if (!clean(phrase,120) || !/^[\p{L}\p{M}\p{N} .’'\-()/]+$/u.test(phrase) || mapReplyReason(phrase,'')) return
  for (const number of phrase.matchAll(/\p{N}+/gu)) {
    if (accessNumberPrefix(phrase.slice(0,number.index))) return
  }
  const name=normalize(phrase)
  return literalSpan(source,name) ?? (inflected ? nameSpan(source,name) : undefined)
}

const normalizedHint=(phrase:string)=>wordHyphens(phrase.normalize('NFC').trim().replace(/ +/g,' '))

export function sameLocality(a:string,b:string,serbian:boolean) {
  if (!serbian) return normalize(a)===normalize(b)
  if (cyrillic(normalize(a))===cyrillic(normalize(b))) return true
  const first=anchorFor(a,'RS'), second=anchorFor(b,'RS')
  return !!first && first.placeId===second?.placeId && first.kind===second.kind && first.label===second.label
}

// Check a model-selected public district against the user's own words.
// Only validate an existing choice. Never infer a new stop, search term or pin.
export function groundedStops(input:InterviewInput,stops:unknown[],reset:boolean) {
  if (input.market!=='RS' || !stops.length || stops.length>12) return stops
  const before=input.facts?.locations
  const sameRoute=!reset && before?.length===stops.length && !input.facts?.partialRoute
  const source=authorized(input.text)
  const selected=stops.map((stop,i)=>{
    if (!isPlain(stop) || typeof stop.city!=='string') return
    const previous=sameRoute && !input.confirmedPlaces && !input.confirmedLocalities?.[i] &&
      !isPlain(input.facts?.mapRequest?.suggestions?.[i]) ? neighborhoodFor(before?.[i]??'','RS') : null
    const embedded=neighborhoodFor(stop.city,'RS')
    const area=embedded ?? (typeof stop.neighborhood==='string' ? neighborhoodFor(stop.neighborhood,'RS') : null)
    const phrase=isPlain(stop.lookup) && stop.lookup.phrase
    const marker=stops.length>1 && typeof phrase==='string' ? checkedSpan(source,phrase,true) : undefined
    const candidate=area ?? (stop.neighborhood==null ? previous : null)
    const span=candidate && checkedSpan(source,candidate.label,true)
    return {embedded,previous,candidate,span,marker}
  })
  if (!selected.some(row=>row?.candidate)) return stops
  const spoken=cyrillic(source)
  const mentions=neighborhoods.flatMap(district=>{
    const hits=[district.label,...district.aliases].flatMap(alias=>{
      const match=literalSpan(spoken,cyrillic(normalize(alias)))
      return match?[match]:[]
    }).sort((a,b)=>b.size-a.size)
    return hits[0]?[{district,...hits[0]}]:[]
  })
  const distinct=mentions.filter(a=>!mentions.some(b=>b.size>a.size && b.start<=a.start &&
    b.start+b.size>=a.start+a.size))
  return stops.map((stop,i)=>{
    const row=selected[i], district=row?.candidate
    if (!row || !district || !isPlain(stop) || typeof stop.city!=='string') return stop
    const town=anchorFor(stop.city,'RS')
    const sameTown=!!row.embedded || (town?.kind==='city' && town.placeId===district.placeId)
    const fromUser=distinct.some(d=>d.district===district)
    // For multiple stops a name anywhere in the message is not sufficient.
    // Reject out-of-order or overlapping evidence rather than swapping labels.
    const ordered=stops.length===1 || input.focus?.placeIndex===i || (!!row.span &&
      selected.every((other,j)=>{
        if (i===j) return true
        const spans=[other?.span,other?.marker].filter(s=>!!s)
        if (!spans.length) return sameRoute && isPlain(input.facts?.mapRequest?.suggestions?.[j]) &&
          !isPlain(input.facts?.mapRequest?.suggestions?.[i])
        return spans.every(s=>j<i ? s.start+s.size<=row.span!.start :
          s.start>=row.span!.start+row.span!.size)
      }))
    // The earlier choice belongs only to its original, unconfirmed position.
    const retained=row.previous===district && !distinct.length
    const keep=sameTown && (retained || (fromUser && ordered))
    // An ungrounded district in the city slot is not evidence either.
    // Use only an explicit city qualifier from that same label.
    if (row.embedded) {
      const city=stop.city.split(',').map(s=>s.trim()).find(s=>{
        const qualifier=anchorFor(s,'RS')
        return qualifier?.kind==='city' && qualifier.placeId===district.placeId
      })
      if (!city) return keep ? stop : {...stop,city:null,neighborhood:undefined}
      return {...stop,city,neighborhood:keep?district.label:undefined}
    }
    return {...stop,neighborhood:keep?district.label:undefined}
  })
}

// The query still ends in the original city, not the coarse starting view.
// Only this exact failed lookup may supply an authorized number correction.
function previousTown(input:InterviewInput,i:number) {
  const place=input.facts?.locations?.[i], previous=input.facts?.mapRequest
  const hit=previous?.suggestions?.[i]
  if (!place || input.market!=='RS' || (hit!=='missing' && hit!=='several')) return place
  const district=neighborhoodFor(place,'RS')
  if (!district || !place.startsWith(district.label+', ')) return place
  const city=place.slice(district.label.length+2)
  const town=anchorFor(city,'RS')
  return town?.kind==='city' && town.placeId===district.placeId &&
    previous?.queries[i]?.endsWith(', '+city) ? city : place
}

export function numberedStreet(value:string) {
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
  const old=input.facts?.mapRequest, city=previousTown(input,i)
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
function townVariant(source:string,city:string,whole=false) {
  const town=anchorFor(city,'RS')
  if (town?.kind!=='city' || cyrillic(normalize(town.label))!==cyrillic(normalize(city))) return false
  const text=cyrillic(source)
  return names[Number(town.placeId.slice(3))]?.aliases?.some(alias=>{
    const key=cyrillic(normalize(alias))
    return alias.length>=3 && (whole ? text===key : literalSpan(text,key))
  })
}

// Bind just one complete, newly spoken address. A prior turn can supply the
// town, never the street, a missing number, or a different route's spelling.
function originalAddress(input:InterviewInput,facts:InterviewFacts,phrase:string,current:string) {
  const change=facts.locationChange, city=facts.locations?.[0], prior=input.facts?.locations
  if (input.market!=='RS' || facts.locations?.length!==1 || !city || input.facts?.partialRoute || facts.partialRoute ||
      (input.focus && (input.focus.field!=='places' || (input.focus.placeIndex??0)!==0))) return
  if (prior?.length ? prior.length!==1 || !prior[0] || !sameLocality(prior[0],city,true)
      : !checkedSpan(current,city,true) && !townVariant(current,city)) return
  if (input.confirmedPlaces) {
    if (input.confirmedPlaces!==1 || !prior?.length || !change || change.turnId!==input.requestId ||
        change.stops.length!==1 || change.stops[0]!==1 ||
        (input.confirmedLocalities?.[0] && !sameLocality(input.confirmedLocalities[0],city,true))) return
  } else if (change || input.confirmedLocalities?.some(Boolean) || input.facts?.mapRequest || input.facts?.pendingStreet) return

  // Require a contiguous span and a single complete number in the message.
  const name=numberedStreet(phrase)
  if (!name || !clean(phrase,120) || mapReplyReason(phrase,'') || accessNumberPrefix(name)) return
  const words=[...input.text.matchAll(/[\p{L}\p{M}\p{N}_/‐‑-]+/gu)]
  const i=words.findIndex(w=>/\p{N}/u.test(w[0]))
  if (i<1 || words.slice(i+1).some(w=>/\p{N}/u.test(w[0]))) return
  const token=words[i]!, number=token[0], wanted=phrase.slice(name.length+1)
  if (!/^\d{1,5}\p{L}?$/u.test(number) || cyrillic(number.toLowerCase())!==cyrillic(wanted.toLowerCase())) return
  const names=name.split(' ')
  const marker=(word:string)=>cyrillic(word.toLowerCase())==='број'
  const spoken=marker(words[i-1]![0])
  if (marker(names.at(-1)!)) {
    if (!spoken || names.length===1) return
    names.pop()
  }
  const first=i-names.length-(spoken?1:0)
  const end=token.index+number.length
  if (first<0 || names.length<2 || names.some(marker) ||
      (/\d$/u.test(number) && /^\s+\p{L}(?![\p{L}\p{M}])/u.test(input.text.slice(end)))) return
  const raw=input.text.slice(words[first]!.index,end)
  const latin=/^[abcčćdđefghijklmnoprsštuvzž 0-9]+$/iu, cyrl=/^[абвгдђежзијклљмнњопрстћуфхцчџш 0-9]+$/iu
  if (![raw,phrase].every(s=>latin.test(s) || cyrl.test(s)) || !checkedSpan(current,raw,false)) return

  // Retain each literal token, including the whole suffix. Only an existing
  // Serbian case match in the same script can replace an inflected word.
  for (let j=0;j<names.length;j++) {
    const source=words[first+j]![0], given=source.toLowerCase(), model=names[j]!.toLowerCase()
    if (cyrillic(given)===cyrillic(model) || fold(given)===model || fold(model)===given) names[j]=source
    else if (latin.test(raw)!==latin.test(phrase) || !sameName(model,given,names.length>1)) return
  }
  const street=names.join(' '), query=street+' '+number
  if (explicitStreetLookup(query) && !accessNumberPrefix(street) && !mapReplyReason(query,'')) return query
}

// Only the same complete name with its own town can be a repeat.
// Never remove an extra qualifier, street number or a neighbouring stop.
function repeatedLocalName(previous:string,name:string,town:string) {
  if (/\p{N}/u.test(previous)) return false
  const head=nameSpan(previous,name,'compare')
  if (head?.start!==0 || previous[head.size]!==' ') return false
  const suffix=previous.slice(head.size+1)
  if (suffix===town) return true
  const tail=suffix.replace(/^(?:у|на) /u,'')
  return tail!==suffix && (tail===town || townVariant(tail,town,true))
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
    const sourceAddress=!correction && !span && !resume && !hint.extend && hints.length===1 && hint.stop===1
      ? originalAddress(input,facts,phrase,current) : undefined
    if (!correction && !sourceAddress && !span && !(townOnly && input.market==='RS' && townVariant(current,phrase))) continue
    let street = correction ?? sourceAddress ?? phrase
    // Format only after authorization. Do not let the spoken marker become
    // part of the street name when comparing the provider's road.
    if (input.market==='RS' && span && !correction && / (?:broj|број) \d/iu.test(phrase)) {
      const tail=source.slice(span.start+span.size)
      if (/\d$/u.test(phrase) && /^ \p{L}(?![\p{L}\p{M}])/u.test(tail) && !/^ [uу] \p{L}{2}/u.test(tail)) continue
      const literal=phrase.replace(/ (?:broj|број) (\d{1,5}\p{L}?)$/iu,' $1')
      const name=numberedStreet(literal)
      if (!name || /(?:^| )(?:broj|број)(?: |$)/iu.test(name) ||
          accessNumberPrefix(name) || !explicitStreetLookup(literal,true) || mapReplyReason(literal,'')) continue
      street=literal
    }
    if (!correction && !resume && hint.extend===true) {
      const old = input.facts?.mapRequest
      const stop = old?.suggestions?.[i]
      const prior = old?.queries[i]
      const locality = previousTown(input,i)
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
      else if (!(priorStreet && numberedStreet(phrase)) && !literalSpan(full,oldName) && !nameSpan(full,oldName,'compare')
        && !(input.market==='RS' && localityKey(city)===localityKey(locality) &&
          repeatedLocalName(oldName,full,localityKey(city))))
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
