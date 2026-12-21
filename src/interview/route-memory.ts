import type { Confirmed, Draft } from './models.ts'
import { pointProgress, samePin, usablePin, type PointProgress } from './point-flow.ts'
import { settlementById } from './pick-area.ts'
import { expiredProof } from './map-suggestions.ts'

/** Only explicitly chosen, unfinished stops live in the device vault. The
 * server owns saved pins and hints. Never journal a provider label or query. */
export type PendingRoute = Omit<PointProgress,'index'> & { until:number; continuation?:string; overrides?:number[] }

function eligible(d:Draft) {
  const count=d.facts.locations?.length ?? 0
  return d.market==='RS' && d.role==='NEED' && (d.stage==='ASK' || d.stage==='READY') &&
    !d.points.length && count>=2 && count<=12 && d.facts.services.some(s=>s.modes.includes('ON_SITE'))
}

function localPoint(p:Confirmed|null,d:Draft,now:number):Confirmed|null {
  if (!usablePin(p,d) || expiredProof(d,p.resolutionId,now)) return null
  const {latitude,longitude,placeId,resolutionId,city,area,note}=p
  if (resolutionId!=null && (typeof resolutionId!=='string' || !resolutionId ||
      typeof city!=='string' || !city.trim() || (area!=null && typeof area!=='string'))) return null
  if (note!=null && (typeof note!=='string' || note.length>250)) return null
  const manual=settlementById(p.manualTerritoryId,placeId)
  if (p.manualTerritoryId!=null && (!manual || resolutionId!=null)) return null
  return {confirmed:true,latitude,longitude,placeId,...(note && {note}),
    ...(manual && {manualTerritoryId:manual.territoryId,city:manual.municipality,area:manual.name}),
    ...(resolutionId && {resolutionId,city,area})}
}

export function pendingRoute(d:Draft,flow:PointProgress,now=Date.now()):PendingRoute|undefined {
  if (!eligible(d) || flow.id!==d.id || flow.version!==d.version || !flow.points.includes(null) ||
      flow.points.length!==d.facts.locations?.length || flow.labels.some((v,i)=>v!==d.facts.locations?.[i])) return
  const points=flow.points.map((p,i)=>p && !samePin(p,d.pointHints[i] ?? undefined) ? localPoint(p,d,now) : null)
  if (!points.some(Boolean)) return
  const {id,version,labels,mapTurn,changeTurn}=flow
  const overrides=points.flatMap((p,i)=>p && d.pointHints[i] ? [i] : [])
  const proposals=flow.proposals?.map((proof,i)=>points[i] ? proof : null)
  const short=points.some(p=>p?.resolutionId && !proposals?.includes(p.resolutionId))
  return {id,version,labels,mapTurn,changeTurn,points,proposals,overrides,until:now+(short ? 45*60_000 : 24*3600_000)}
}

export function restoreRoute(d:Draft,local?:PendingRoute,now=Date.now()):PointProgress|undefined {
  if (!local || !eligible(d) || local.id!==d.id || !Number.isSafeInteger(local.until) || local.until<=now ||
      !Array.isArray(local.points) || !Array.isArray(local.labels) || !local.points.includes(null) ||
      local.points.length!==d.facts.locations?.length || local.labels.length!==local.points.length ||
      (local.proposals!=null && !Array.isArray(local.proposals))) return
  const last=d.turns.at(-1)
  // A single new version can be accounted for only by our own completed
  // message. An unrelated/device edit or a missed version invalidates the copy.
  const continuation=local.version+1===d.version && !!local.continuation &&
    last?.requestId===local.continuation && last.state==='DONE' &&
    (last.version===undefined || last.version===local.version)
  if (!continuation && (local.version!==d.version ||
      local.changeTurn!==d.facts.locationChange?.turnId || local.labels.some((v,i)=>v!==d.facts.locations?.[i]))) return
  const points=local.points.map((p,i)=>{
    const explicit=Array.isArray(local.overrides) && local.overrides.includes(i)
    const pin=localPoint(p,d,now)
    return explicit && pin ? pin : d.pointHints[i] ?? pin
  })
  const {id,version,labels,mapTurn,changeTurn,proposals}=local
  const result=pointProgress(d,{id,version,labels,mapTurn,changeTurn,proposals,points})
  if (result.points.some((p,i)=>p && !samePin(p,d.pointHints[i] ?? undefined))) return result
}
