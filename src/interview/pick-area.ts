import { rsBelgrade, rsCities } from '../../supabase/functions/_shared/places/administration.ts'
import { rsSettlements } from '../../supabase/functions/_shared/places/settlements.ts'
import { anchorFor } from '../places/anchor.ts'
import { placeById, type Place } from '../places/index.ts'
import { searchKey } from '../places/names.ts'
import { validPoint } from '../map/geometry.ts'
import type { MapPoint } from '../map/types.ts'
import type { MarketCode } from '../region/index.ts'

/** This lookup is only for official labels selected by Gemini or in the
 * picker. Do not turn free-form addresses into public labels. */
function parts(label:string) {
  if (label.length>160) return []
  const list=label.replace(/\s*\(([^()]+)\)\s*$/u,', $1').split(',').map(searchKey)
  if (/^(srbija|serbia|rs|republika srbija)$/.test(list.at(-1) ?? '')) list.pop()
  return list.map(s=>s.replace(/^(?:(?:gradska )?opstina|grad) /,''))
}

export function namedAnchor(label:string,market:MarketCode) {
  const known=anchorFor(label,market)
  if (known || market!=='RS') return known
  const labels=parts(label)
  if (labels.length===1) return anchorFor(labels[0]!,market)
  if (labels.length!==2) return null
  const first=anchorFor(labels[0]!,market)
  const city=anchorFor(labels[1]!,market)
  return first && city && (first.place.parent===city.placeId || first.placeId===city.placeId)
    ? first : null
}

export type Settlement = Readonly<{name:string;municipality:string;place:Place|null; territoryId?:string}>
let settlements:Map<string,Settlement[]>|undefined
const byTerritory=new Map<string,Settlement>()

// Build a small name index on first unmatched label. It reuses the public
// registry but never loads the server's complete territory matching index.
function indexSettlements() {
  const index=new Map<string,Settlement[]>()
  for (const [code,municipality,,data] of rsSettlements) {
    const rows=data.split('|').map(item=>item.split(':') as [string,string])
    const centre=rsBelgrade.get(code) ?? rows.map(([id])=>rsCities.get(Number(id))).find(Boolean)
    const place=centre ? placeById('gn:'+centre) : null
    for (const [code,name] of rows) {
      const key=searchKey(name)
      const territoryId=rsCities.has(Number(code)) ? undefined : 'rs:n:'+code
      const row={name,municipality,place,territoryId}
      if (territoryId && place) byTerritory.set(territoryId,row)
      const found=index.get(key)
      if (found) found.push(row)
      else index.set(key,[row])
    }
  }
  return index
}

/** Only a public register entry attached to this map anchor may be
 * restored. Neither a note nor a client-supplied display name is trusted. */
export function settlementById(id:unknown,placeId:string) {
  if (typeof id!=='string' || !/^rs:n:[0-9]{6}$/.test(id)) return
  settlements ??= indexSettlements()
  const row=byTerritory.get(id)
  if (row?.place?.id===placeId) return row
}

export function settlementFor(label:string,market:MarketCode):Settlement|null {
  if (market!=='RS') return null
  const labels=parts(label)
  if (labels.length>2 || !labels[0] || !/^[a-z ]+$/.test(labels[0])) return null
  settlements ??= indexSettlements()
  const rows=settlements.get(labels[0])?.filter(row=>labels.length===1 || searchKey(row.municipality)===labels[1])
  return rows?.length===1 ? rows[0]! : null
}

export function municipalDistance(place:Place,pin:MapPoint) {
  return Math.hypot((pin.latitude-place.latitude)*111,
    (pin.longitude-place.longitude)*111*Math.cos(place.latitude*Math.PI/180))
}

type Search=(name:string)=>Promise<{candidates:(MapPoint & {label:string})[]}>

/** One public-town search per open route. No street text, no reverse call
 * or proof: a centre can set the viewport but cannot confirm a stop. */
export function settlementCenters(search:Search) {
  const requests=new Map<string,Promise<MapPoint|null>>()
  return (area:Settlement)=>{
    const query=[...new Set([area.name,area.municipality])].join(', ')
    let task=requests.get(query)
    if (!task) {
      task=search(query).then(({candidates})=>{
        const one=candidates.length===1 ? candidates[0] : undefined
        if (!one || !validPoint(one) || searchKey(one.label.split(',')[0]!)!==searchKey(area.name) ||
            (area.place && municipalDistance(area.place,one)>74.95)) return null
        return {latitude:one.latitude,longitude:one.longitude}
      }).catch(()=>null)
      requests.set(query,task)
    }
    return task
  }
}
