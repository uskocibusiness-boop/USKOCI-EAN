import { rsBelgrade, rsCities } from '../../supabase/functions/_shared/places/administration.ts'
import { rsSettlements } from '../../supabase/functions/_shared/places/settlements.ts'
import { anchorFor } from '../places/anchor.ts'
import { placeById, type Place } from '../places/index.ts'
import { searchKey } from '../places/names.ts'
import { rsSettlementViews } from '../places/rs-settlement-views.ts'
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
  // E.g. "Barajevo, Barajevo" names the settlement inside the municipality.
  if (first && first.placeId===city?.placeId && settlementFor(label,market)?.territoryId) return null
  return first && city && (first.place.parent===city.placeId || first.placeId===city.placeId)
    ? first : null
}

export type Settlement = Readonly<{
  name:string; municipality:string; place:Place; territoryId?:string; code:string
}>
let settlements:Map<string,Settlement[]>|undefined
const byTerritory=new Map<string,Settlement>()

// Build a small name index on first unmatched label. It reuses the public
// registry but never loads the server's complete territory matching index.
function indexSettlements() {
  const index=new Map<string,Settlement[]>()
  for (const [code,municipality,,data] of rsSettlements) {
    const rows=data.split('|').map(item=>item.split(':') as [string,string])
    const centre=rsBelgrade.get(code) ?? rows.map(([id])=>rsCities.get(Number(id))).find(Boolean)
    const place=placeById(centre ? 'gn:'+centre : 'rs:o:'+code)
    if (!place) continue
    for (const [code,name] of rows) {
      const key=searchKey(name)
      const territoryId=rsCities.has(Number(code)) ? undefined : 'rs:n:'+code
      const row={name,municipality,place,territoryId,code}
      if (territoryId) byTerritory.set(territoryId,row)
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
  if (row?.place.id===placeId) return row
}

const invalidLabel=/[^\p{L}\p{M}\s.,()’'-]/u
function withoutCountry(label:string) {
  return label.trim().replace(/,\s*(?:srbija|србија|serbia|rs|republika srbija|република србија)$/iu,'').trim()
}

// Exact whole names take priority over administrative prefixes such as
// "Grad". Some settlements include a parenthesis in the official name.
export function settlementMatches(label:string,market:MarketCode):readonly Settlement[] {
  if (market!=='RS' || !label || label.length>160 || invalidLabel.test(label)) return []
  settlements ??= indexSettlements()
  const value=withoutCountry(label)
  if (/[()]/.test(value)) {
    const simple=value.replace(/\([^()]+\)/g,' ')
    if (/[()]/.test(simple.replace(/\([^()]+\)/g,' '))) return []
  }
  const whole=settlements.get(searchKey(value))
  if (whole) return whole
  const pair=value.includes(',') ? /^([^,]+),([^,]+)$/.exec(value) : /^(.+)\(([^()]+(?:\([^()]+\))?)\)$/.exec(value)
  if (pair) {
    const site=searchKey(pair[1]!)
    const municipality=searchKey(pair[2]!).replace(/^(?:(?:gradska )?opstina|grad) /,'')
    return (settlements.get(site) ?? []).filter(row=>
      searchKey(row.municipality)===(municipality==='naselje' ? site : municipality))
  }
  return []
}

export function settlementFor(label:string,market:MarketCode):Settlement|null {
  const rows=settlementMatches(label,market)
  return rows.length===1 ? rows[0]! : null
}

/** Use the same resolution order as startingPin. Only a known district, a
 * child municipality or a qualified settlement supplies a local detail. */
export function localArea(label:string) {
  const anchor=namedAnchor(label,'RS')
  if (anchor?.kind==='neighborhood') return true
  if (anchor) {
    if (!anchor.place.parent || invalidLabel.test(label) || /[()]/.test(label.replace(/\([^()]+\)/g,''))) return false
    const names=parts(label)
    if (names.length===2) return anchorFor(names[1]!,'RS')?.placeId===anchor.place.parent
    // A bare name needs an unambiguous city district in the register.
    if (names.length!==1 || settlementMatches(anchor.place.name,'RS').length) return false
    const parent=placeById(anchor.place.parent)
    return !!parent && settlementFor(parent.name+' ('+anchor.place.name+')','RS')?.place.id===anchor.placeId
  }
  const area=settlementFor(label,'RS')
  if (!area?.territoryId || !rsSettlementViews[area.code]) return false
  const full=searchKey(withoutCountry(label))
  return full!==searchKey(area.name) && full.endsWith(' '+searchKey(area.municipality))
}

/** Only a viewport. A user gesture must still choose the actual location. */
export function settlementView(area:Settlement):MapPoint {
  const entry=rsSettlementViews[area.code]
  return entry ? {latitude:entry[0],longitude:entry[1]} :
    {latitude:area.place.latitude,longitude:area.place.longitude}
}

export function municipalDistance(place:Place,pin:MapPoint) {
  return Math.hypot((pin.latitude-place.latitude)*111,
    (pin.longitude-place.longitude)*111*Math.cos(place.latitude*Math.PI/180))
}
