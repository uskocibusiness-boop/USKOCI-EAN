import type { WorkProfile } from '../account/models.ts'
import type { Draft, InterviewFacts } from './models.ts'

type Service = InterviewFacts['services'][number]
type Centre = {placeId:string;latitude?:number;longitude?:number}
type Reach = Pick<InterviewFacts,'areas'|'territoryIds'|'radiusKm'> & {centres:Centre[]}
type Line = Pick<Service,'capacity'|'handoff'> & Reach & {mode:Service['modes'][number]}
type Offer = {key:string;label:string;lines:Line[]}
export type WorkChange = {before?:Offer;after?:Offer;reduced:boolean;centresMoved:boolean}
export type WorkComparison = ReturnType<typeof compareWork>

// The database may return two rows for one service when the owner made
// different declarations for on-site and remote work. Compare by ID and mode,
// never by the order, spelling or number of rows.
function offers(services:Service[], shared:Reach) {
  const result=new Map<string,Offer>()
  services.forEach((s,i)=>{
    const key=s.id ?? 'new-'+i
    const offer=result.get(key) ?? {key,label:s.label,lines:[] as Line[]}
    for (const mode of s.modes) {
      const reach=mode==='REMOTE' ? {centres:[]} : s.territoryIds?.length ?
        {territoryIds:s.territoryIds,areas:s.areas,centres:[]} : shared
      offer.lines.push({...reach,mode,capacity:s.capacity,
        handoff:mode==='REMOTE' && s.handoff?.required ? s.handoff : undefined})
    }
    result.set(key,offer)
  })
  return result
}

const loses=(from?:string[],to?:string[])=>!!from?.some(value=>!to?.includes(value))
const differs=(a?:string[],b?:string[])=>loses(a,b) || loses(b,a)
const moved=(from:Centre[],to:Centre[])=>from.some(a=>!to.some(b=>
  a.placeId===b.placeId && a.latitude===b.latitude && a.longitude===b.longitude))

function compareOffer(before:Offer,after:Offer,country:string):WorkChange|undefined {
  let changed=before.lines.length!==after.lines.length, reduced=false, centresMoved=false
  for (const line of before.lines) {
    const next=after.lines.find(n=>n.mode===line.mode)
    if (!next) {reduced=true; continue}
    if (line.capacity!==next.capacity) changed=true
    if (line.mode==='ON_SITE') {
      const lostCentre=moved(line.centres,next.centres)
      if (lostCentre && next.centres.length) centresMoved=true
      // The client needn't bundle the full geocoder to infer administrative
      // ancestry. Confirm replaced declarations except a proven whole market.
      const whole=next.territoryIds?.includes(country)
      if (!whole && (lostCentre || loses(line.territoryIds,next.territoryIds) ||
        (next.radiusKm ?? 0)<(line.radiusKm ?? 0))) reduced=true
      if (differs(line.territoryIds,next.territoryIds) || line.radiusKm!==next.radiusKm ||
        lostCentre || moved(next.centres,line.centres)) changed=true
    } else {
      const a=line.handoff, b=next.handoff
      const local=a?.localExchange?.city!==b?.localExchange?.city ||
        a?.localExchange?.countryCode!==b?.localExchange?.countryCode
      if ((local && a?.localExchange) || loses(a?.shippingCountries,b?.shippingCountries)) reduced=true
      if (local || differs(a?.shippingCountries,b?.shippingCountries) || !!a!==!!b) changed=true
    }
  }
  if (changed || reduced) return {before,after,reduced,centresMoved}
}

export function compareWork(profile:WorkProfile,d:Draft) {
  const a=d.facts
  const old=offers(profile.services,{areas:profile.territories?.map(t=>t.name) ?? profile.areas.map(t=>t.name),
    territoryIds:profile.territoryIds,radiusKm:profile.radiusKm ?? undefined,centres:profile.areas})
  const next=offers(a.services,{areas:a.areas,territoryIds:a.territoryIds,radiusKm:a.radiusKm,centres:d.points})
  const removed:WorkChange[]=[], changed:WorkChange[]=[], added:WorkChange[]=[], kept:WorkChange[]=[]
  for (const [id,before] of old) {
    const after=next.get(id)
    if (!after) removed.push({before,reduced:true,centresMoved:false})
    else {
      const diff=compareOffer(before,after,'country:'+d.market)
      if (diff) changed.push(diff)
      else kept.push({after,reduced:false,centresMoved:false})
    }
  }
  for (const [id,after] of next)
    if (!old.has(id)) added.push({after,reduced:false,centresMoved:false})
  const previousBio=profile.bio ?? '', bio=a.bio ?? ''
  const exclusionsChanged=differs(profile.excludedServiceIds,a.excludedServiceIds)
  const confirm=removed.length>0 || changed.some(c=>c.reduced) ||
    (!!previousBio && !bio) || loses(a.excludedServiceIds,profile.excludedServiceIds)
  return {removed,changed,added,kept,confirm,bio,previousBio,exclusionsChanged}
}
