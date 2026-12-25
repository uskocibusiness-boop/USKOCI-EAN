import { capacityConfirmed, capacityLabel } from '../account/capacity.ts'
import type { Translator } from '../i18n/index.tsx'
import { countText } from '../i18n/quantities.ts'
import { amountText, jobTimeLabel, priceUnit, routeCaption } from '../jobs/format.ts'
import { namedAreas, separateAreas } from '../places/territories.ts'
import { markets, type Language } from '../region/index.ts'
import { activeTurn, outdatedProfile, stops, unansweredReview, type Draft } from './models.ts'
import { pointName, usablePin } from './point-flow.ts'
import type { ReviewField } from './recovery.ts'

export function reviewFieldLabel(field:ReviewField,t:Translator):string {
  switch (field) {
    case 'Cena': return t('Cena')
    case 'Broj osoba': return t('Broj izvršilaca')
    case 'Termin': return t('Termin')
    case 'Trajanje': return t('Trajanje')
    case 'Naslov': return t('Naslov')
    case 'Opis': return t('Opis')
  }
}

// Matches the publish check. A flexible start may be in the past. Only
// a stated end can expire it. Neither boundary is the age of a draft.
export function publishCutoff(d:Draft):number|undefined {
  const schedule=d.role==='NEED' ? d.facts.schedule : undefined
  const at=schedule?.kind==='FIXED_WINDOW' ? schedule.startsAt : schedule?.endsAt
  return at ? Date.parse(at) : undefined
}

// READY is the server's decision. Hints, map search results and local picks
// are not saved points. A named work territory has no centre to confirm.
export function reviewStep(d?:Draft):'points'|'ready'|undefined {
  if (!d || d.stage!=='READY' || d.missing.length || activeTurn(d) || outdatedProfile(d)) return
  if (unansweredReview(d)) return
  const a=d.facts
  if (!a.services.length || a.services.some(s=>!s.modes.length)) return
  const onSite=a.services.some(s=>s.modes.includes('ON_SITE'))
  if (d.role==='NEED') {
    if (a.services.length!==1 || a.services[0].modes.length!==1) return
    if (!a.title?.trim() || !a.description?.trim() || !a.schedule || !a.people || !a.priceMode) return
    if (a.priceMode==='MY_PRICE' && (!a.price?.minor || !a.priceBasis ||
        a.price.currency!==markets[d.market].currency || (a.priceBasis==='HOURLY' && !a.durationMinutes))) return
    const {kind,startsAt,endsAt}=a.schedule
    if (kind==='FIXED_WINDOW' && !startsAt) return
    if ([startsAt,endsAt].some(at=>at!=null && !Number.isFinite(Date.parse(at)))) return
    if (a.durationMinutes!=null && (!Number.isInteger(a.durationMinutes) || a.durationMinutes<1)) return
    if (startsAt && endsAt) {
      const span=Date.parse(endsAt)-Date.parse(startsAt)
      if (span<=0 || (a.durationMinutes && span<a.durationMinutes*60_000)) return
    }
    if (onSite!==!!a.locations?.length || a.locations?.some(name=>!name?.trim())) return
  } else {
    if (!capacityConfirmed(a.services) || a.services.some(s=>!s.label?.trim())) return
    if (onSite!==!!a.areas?.length || a.areas?.some(name=>!name?.trim())) return
    if (a.territoryIds?.length && (a.territoryIds.length!==a.areas?.length ||
        a.territoryIds.some(id=>!id?.trim()) || a.radiusKm!=null)) return
    if (separateAreas(a.services) && (!a.territoryIds?.length || a.services.some(s=>s.modes.includes('ON_SITE') &&
        (!s.territoryIds?.length || s.territoryIds.length!==s.areas?.length ||
        s.territoryIds.some(id=>!id?.trim()) || s.areas.some(name=>!name?.trim()))))) return
    if (onSite && !a.territoryIds?.length && (!a.radiusKm || a.radiusKm<1 || !Number.isInteger(a.radiusKm))) return
  }
  const anchors=stops(d)
  if (!anchors.length) return 'ready'
  return anchors.length===d.points.length && d.points.every(p=>usablePin(p,d)) ? 'ready' : 'points'
}

export type PointSubmission = {id:string;version:number}

// The latest local answer or an acknowledged map edit can introduce a
// proposal. Loading it from history, editing it or going back cannot replay it.
export function firstArrival(d:Draft,shown:string|undefined,sent:string|undefined,pins?:PointSubmission) {
  if (d.id===shown) return false
  const last=d.turns.at(-1)
  return (!!sent && last?.requestId===sent && last.state==='DONE')
    || (pins?.id===d.id && pins.version<d.version)
}

type Fact = {art:'money'|'pin'|'remote'|'calendar'|'people'|'map';text:string;label?:string}
type Summary = {title:string;facts:Fact[]}

function compact(items:string[]) {
  const unique=[...new Set(items.filter(Boolean))]
  return unique.slice(0,2).join(', ')+(unique.length>2?' +'+(unique.length-2):'')
}

// Project only public localities. Never fall back to a private address,
// route note, raw lookup, service identifier or assistant response.
export function draftSummary(d:Draft,language:Language,t:Translator):Summary {
  const a=d.facts
  const facts:Fact[]=[]
  const names=stops(d).length ? d.points.map(pin=>pointName('',pin,language)) : []
  if (d.role==='WORKER') {
    const split=separateAreas(a.services)
    if (split) {
      for (const offer of a.services.slice(0,3)) {
        const local=offer.modes.includes('ON_SITE')
        facts.push({art:local?'map':'remote',text:[offer.label,local && compact(namedAreas(offer,language)),
          offer.modes.includes('REMOTE') && t('Na daljinu')].filter(Boolean).join(' · ')})
      }
    } else {
      const remote=a.services.some(s=>s.modes.includes('REMOTE'))
      const local=a.services.some(s=>s.modes.includes('ON_SITE'))
      const areas=a.territoryIds?.length ? namedAreas(a,language) : names
      if (local) facts.push({art:'map',text:[compact(areas),a.radiusKm && t('Do {n} km',{n:a.radiusKm})]
        .filter(Boolean).join(' · ')})
      if (remote) facts.push({art:'remote',text:local?t('Na lokaciji i na daljinu'):t('Na daljinu')})
    }
    const capacities=new Set(a.services.map(s=>s.capacity))
    if (capacities.size===1 && !capacities.has(undefined)) facts.push({art:'people',text:capacityLabel(a.services[0]?.capacity,t,true)})
    return {title:split ? t('Usluge koje nudite')+' ('+a.services.length+')' : compact(a.services.map(s=>s.label)),facts}
  }
  const market=markets[d.market]
  const price=a.priceMode==='MY_PRICE' && a.price && a.priceBasis
    ? [amountText({amount:a.price.minor,currency:market.currency,basis:a.priceBasis},language,t),priceUnit(a.priceBasis,t)].join(' ')
    : t('Tražite ponude')
  facts.push({art:'money',text:price})
  if (names.length) {
    facts.push({art:'pin',text:routeCaption(names,language)})
  } else facts.push({art:'remote',text:t('Na daljinu')})
  if (a.schedule) {
    const when=jobTimeLabel({timeKind:a.schedule.kind,startsAt:a.schedule.startsAt ?? null,
      endsAt:a.schedule.endsAt ?? null,zone:market.timeZone,durationMinutes:a.durationMinutes ?? null},language,t)
    facts.push({art:'calendar',text:when})
  }
  if (a.people) facts.push({art:'people',label:t('Broj izvršilaca'),text:countText('person',a.people,language)})
  return {title:a.title ?? '',facts}
}
