import { isMarketCode, languages, marketCodes, markets, type MarketCode } from '../region/markets.ts'
import { marketName } from '../region/translation.ts'
import { regions, rsBelgrade, rsCities, rsDistricts } from './administration.ts'
import { neighborhoods } from './anchor.ts'
import { sources } from './data.ts'
import { names, searchKey } from './names.ts'
import { rsSettlements } from './settlements.ts'

export type TerritoryKind = 'COUNTRY' | 'REGION' | 'DISTRICT' | 'MUNICIPALITY' | 'PLACE'
export type Territory = Readonly<{
  id: string
  name: string
  market: MarketCode
  kind: TerritoryKind
  parentId: string | null
}>

const geonames = (n: number) => 'gn:' + n
const whole = (market: MarketCode) => 'country:' + market
const province = geonames(784272)
const belgrade = geonames(792680)
const nis = geonames(787657)
const nisMunicipalities = new Set([71285,71307,71315,71323,71331])
const countryAliases: Record<MarketCode, readonly string[]> = {
  RS: ['Srbiji','Srbiju','Srbije','Srbijom','Republika Srbija','Srbijë','Serbisë','Serbinë'],
  BA: ['BiH','Bosne i Hercegovine','Bosni i Hercegovini','Bosnu i Hercegovinu','Bosnom i Hercegovinom','Bosnia and Herzegovina'],
  HR: ['Hrvatske','Hrvatskoj','Hrvatsku','Hrvatskom','Hrvatska','Hrvaški'],
  ME: ['Crne Gore','Crnoj Gori','Crnu Goru','Crnom Gorom','Črni gori'],
  SI: ['Slovenije','Sloveniji','Sloveniju','Slovenijo','Slovenijom'],
  MK: ['Severnoj Makedoniji','Severne Makedonije','Severnu Makedoniju','Severnom Makedonijom','Severni Makedoniji'],
  AL: ['Albanije','Albaniji','Albaniju','Albanijom','Shqipërinë','Shqipërisë','Shqipëria'],
}

// Only unambiguous case forms. The remaining settlement labels can always
// be selected by their published name or by name plus municipality.
const localForms: Record<number, string[]> = {
  802743: ['Begeču','Begeča'], 802751: ['Budisavi','Budisave'], 802760: ['Bukovcu','Bukovca'],
  802778: ['Veterniku','Veternika'], 802786: ['Kaću','Kaća'], 802794: ['Kisaču','Kisača'],
  802808: ['Kovilju','Kovilja'], 802816: ['Ledincima','Ledinaca'], 802832: ['Petrovaradinu','Petrovaradina'],
  802859: ['Rumenci','Rumenke'], 802867: ['Sremskoj Kamenici','Sremske Kamenice'],
  802875: ['Stepanovićevu','Stepanovićeva'], 802883: ['Futogu','Futoga'], 802891: ['Čeneju','Čeneja'],
  805149: ['Starim Ledincima','Starih Ledinaca'],
}

function buildIndex() {
  const ids = new Map<string,Territory>()
  const terms = new Map<string,Territory[]>()
  const primary = new Map<string,Territory>()
  const countries = new Map<string,MarketCode>()
  const parents = new Map<number,string>()
  const municipalities = new Map<string,Territory[]>()
  const addressUnits = new Map<string,string>()
  const districts = new Map<number,string>([[0,belgrade]])
  function term(index: Map<string,Territory[]>, entry: Territory, label: string) {
    const key = entry.market + ':' + searchKey(label)
    const list = index.get(key) ?? []
    if (!list.includes(entry)) list.push(entry)
    index.set(key,list)
  }
  function add(id: string, market: MarketCode, kind: TerritoryKind, name: string, parentId: string | null,
    aliases: readonly string[] = [], preferred = false) {
    if (ids.has(id)) throw Error('DUPLICATE_TERRITORY')
    const entry = { id, market, kind, name, parentId }
    ids.set(id,entry)
    for (const label of [name,...aliases]) {
      term(terms,entry,label)
      if (kind === 'COUNTRY') countries.set(searchKey(label),market)
      if (preferred) primary.set(market + ':' + searchKey(label),entry)
    }
    return entry
  }

  for (const market of marketCodes) {
    add(whole(market),market,'COUNTRY',marketName(market,markets[market].defaultLanguage),null,
      [...languages.map(language => marketName(market,language)),...countryAliases[market]])
  }
  add(province,'RS','REGION','Vojvodina',whole('RS'),[
    'Vojvodine','Vojvodini','Vojvodinu','Vojvodinom','AP Vojvodina','AP Vojvodini','AP Vojvodine',
    'Autonomna pokrajina Vojvodina','Autonomous Province of Vojvodina','Region Vojvodine',
  ])
  for (const [code,id,name,en] of rsDistricts) {
    const stem = name.replace(/i okrug$/,'')
    districts.set(code,geonames(id))
    add(geonames(id),'RS','DISTRICT',name,code <= 7 ? province : whole('RS'),[
      en,name.replace(' okrug',' upravni okrug'),stem + 'og okruga',stem + 'om okrugu',stem + 'im okrugom',
    ])
  }
  for (const [market,id,name,en,points] of regions) {
    const extra = id === 3229999 ? ['FBiH','Federacija BiH','Federaciji BiH','Federacije BiH','Federaciji Bosne i Hercegovine']
      : id === 3230000 ? ['Republici Srpskoj','Republike Srpske','Republiku Srpsku']
      : id === 3294903 ? ['Distrikt Brčko','Brčko distrikt BiH']
      : market === 'HR' && name.endsWith('a županija') ? [name.replace(/a županija$/,'oj županiji'),
        name.replace(/a županija$/,'e županije'),name.replace(/a županija$/,'u županiju')]
      : []
    add(geonames(id),market,'REGION',name,whole(market),[en,...extra])
    for (const point of points) parents.set(point,geonames(id))
  }

  const settlements: [number,string,string,string][] = []
  const seen = new Map<string,number>()
  for (const [code,municipality,district,packed] of rsSettlements) {
    const mapped = rsBelgrade.get(code)
    const id = mapped ? geonames(mapped) : 'rs:o:' + code
    const parent = nisMunicipalities.has(code) ? nis : districts.get(district)!
    if (mapped) {
      // The geocoder may retain a city qualifier omitted from the short GeoNames label.
      addressUnits.set(searchKey(municipality),id)
    } else {
      const entry = add(id,'RS','MUNICIPALITY',municipality + ' (područje)',parent,
        ['Opština ' + municipality,'Opštini ' + municipality,'Opštine ' + municipality,'Grad ' + municipality])
      term(municipalities,entry,municipality)
      // A bare municipality such as Palilula needs its city to distinguish
      // Beograd from Niš. Do not add this shortcut to the named place list.
      if (municipality.endsWith(')')) term(municipalities,entry,municipality.replace(/ \([^()]+\)$/,''))
    }
    for (const record of packed.split('|')) {
      const code = Number(record.slice(0,6))
      const local = record.slice(7)
      const city = rsCities.get(code)
      if (city) parents.set(city,id)
      else settlements.push([code,local,municipality,id])
      const key = searchKey(local)
      seen.set(key,1 + (seen.get(key) ?? 0))
    }
  }
  parents.set(787657,districts.get(20)!)
  for (const [id,market,local,,,alternate,parent] of sources) {
    const name = market === 'MK' && alternate ? alternate : local
    const aliases = [local,alternate,...Object.values(names[id]?.labels ?? {}),...names[id]?.aliases ?? []]
      .filter((s): s is string => !!s)
    if (market === 'RS' && /^\p{L}+a$/u.test(name)
      && aliases.includes(name.slice(0,-1) + 'i') && aliases.includes(name.slice(0,-1) + 'e')) {
      aliases.push(name.slice(0,-1) + 'u')
    }
    const entry = add(geonames(id),market,parent ? 'MUNICIPALITY' : 'PLACE',name,
      parent ? geonames(parent) : parents.get(id) ?? whole(market),aliases,true)
    if (parent) for (const label of [name,...aliases]) term(municipalities,entry,label)
    const administrative = entry.parentId && ids.get(entry.parentId)
    if (administrative && administrative.kind === 'MUNICIPALITY' && administrative.name === name + ' (područje)') {
      for (const label of [name,...aliases]) {
        if (label.length <= 3) continue
        for (const prefix of ['opštini','opštine','gradu','grada']) term(terms,administrative,prefix + ' ' + label)
      }
    }
  }
  const forms = new Map<string,string[]>()
  for (const [code,name] of settlements) {
    const aliases = localForms[code]
    if (aliases) forms.set(searchKey(name),aliases)
  }
  for (const [code,name,municipality,parent] of settlements) {
    const key = searchKey(name)
    const covered = primary.has('RS:' + key)
    const qualified = covered || (seen.get(key) ?? 0) > 1
    const label = qualified ? name + ' (' + (name === municipality ? 'naselje' : municipality) + ')' : name
    // Even a known inflection can refer to several different villages.
    // Attach it to every homonym so the choice still needs a municipality.
    const aliases = [name,...forms.get(key) ?? []].flatMap(form => [form,form + ' ' + municipality])
    add('rs:n:' + code,'RS','PLACE',label,parent,aliases)
  }
  return { ids,terms,municipalities,primary,countries,addressUnits }
}

let index: ReturnType<typeof buildIndex> | undefined
const registry = () => index ??= buildIndex()

export function allTerritories(): Territory[] {
  return [...registry().ids.values()]
}

export function territoryById(id: string, market?: MarketCode): Territory | null {
  const entry = registry().ids.get(id)
  return entry && (!market || entry.market === market) ? entry : null
}

export function territoryContains(rootId: string, locationId: string): boolean {
  let node = territoryById(locationId)
  while (node) {
    if (node.id === rootId) return true
    node = node.parentId ? territoryById(node.parentId) : null
  }
  return false
}

/** Exact names only. A place already in the app is offered first for a
 * human selection. A geocoder must establish the parent for homonyms. */
export function territoryChoices(label: string, market: MarketCode, preferListed = false): readonly Territory[] {
  if (label.length > 160) return []
  const k = market + ':' + searchKey(label)
  const listed = preferListed && registry().primary.get(k)
  return listed ? [listed] : registry().terms.get(k) ?? []
}

export function territoryCountry(label: string): MarketCode | undefined {
  return registry().countries.get(searchKey(label))
}

export function municipalityChoices(label: string, market: MarketCode): readonly Territory[] {
  const key = searchKey(label).replace(/^(?:opstin[aeiu]|grad[aue]?|city of|municipality of) /,'').replace(/ municipality$/,'')
  return registry().municipalities.get(market + ':' + key) ?? []
}

// Most RS city administrations have a distinct parent of the same name.
// For Beograd and Niš the city itself is the parent of the municipalities.
// Keep administrative aliases out of plain locality/homonym matching.
const administrativePrefix = /^(?:(?:gradska )?opstina|grad|city of|(?:city )?municipality of) /
function administration(label: string, market: MarketCode): readonly Territory[] {
  if (market !== 'RS') return municipalityChoices(label,market)
  const key = searchKey(label).replace(administrativePrefix,'')
  const direct = municipalityChoices(key,market)
  if (direct.length) return direct
  const registered = registry().addressUnits.get(key)
  const unit = registered && territoryById(registered,market)
  if (unit) return [unit]
  return territoryChoices(key,market).filter(t => t.id === belgrade || t.id === nis)
}

// Picker shortcuts can also name a unit of measure or another country.
// Keep this check shared by the profile and the qualified address lookup.
export function fullLocalName(key:string) {
  return !/^(?:kg|ns|n?bgd?|indij[aei])$/.test(key)
}

// A municipality is a qualifier, not another settlement. Resolve only a
// registered pair, including official names that contain parentheses. Never
// choose a namesake by proximity or widen it to the whole municipality.
export function qualifiedSettlement(label:string): Territory | undefined {
  if (label.length>160) return
  const parts=label.includes(',') ? label.split(',').map(v=>v.trim())
    : /^(.+?) \(([^()]+(?: \([^()]+\))?)\)$/u.exec(label.trim())?.slice(1)
  if (!parts || parts.length!==2 || !parts.every(v=>/^[\p{L}]+(?:[ -][\p{L}]+)*(?: \([\p{L} -]+\))?$/u.test(v))) return
  if (!parts.every(value=>fullLocalName(searchKey(value)))) return
  const parents=administration(parts[1]!,'RS')
  const matches=territoryChoices(parts[0]!,'RS').filter(t=>t.kind==='PLACE' &&
    parents.some(parent=>parent.id!==t.id && territoryContains(parent.id,t.id)))
  return matches.length===1 ? matches[0] : undefined
}

function addressValue(address: Record<string,unknown>, name: string) {
  const field = address[name]
  return typeof field === 'string' && field.length <= 160 ? field.trim() : ''
}

// A hamlet may be absent from the official settlement list. Keep a
// registered village or town in that case, never substitute the map city.
// Use the same source field for coverage and the public locality label.
export function settlementFields(market: MarketCode, address: Record<string,unknown>) {
  const hamlet = addressValue(address,'hamlet')
  if (market === 'RS' && hamlet && !territoryChoices(hamlet,market).length && !administration(hamlet,market).length) {
    const next = addressValue(address,'village') || addressValue(address,'town')
    if (next && territoryChoices(next,market).some(t => t.kind === 'PLACE')) return ['village','town']
  }
  return ['hamlet','village','town']
}

/** Uses the address fields of an already verified reverse-geocoding result.
 * Never look up an address on the network, guess the nearest municipality,
 * or promote an unverified country to a supported work market. */
export function resolveTerritory(market: MarketCode, address: Record<string,unknown>): string | null {
  const value = (name:string) => addressValue(address,name)
  if (!isMarketCode(market) || value('country_code').toUpperCase() !== market) return null
  const country = whole(market)
  const pending: (readonly Territory[])[] = []
  let best = country
  function narrow(entries: readonly Territory[], settlement = false) {
    if (!entries.length) return true
    let compatible = entries.filter(item => territoryContains(best,item.id) || territoryContains(item.id,best))
    if (settlement) {
      // Two ambiguous names can form a unique municipality + village pair.
      const places = compatible.filter(item => item.kind === 'PLACE'
        && pending.every(units => units.some(unit => territoryContains(unit.id,item.id))))
      if (places.length) compatible = places
    }
    if (!compatible.length) return false
    if (compatible.length === 1 && territoryContains(best,compatible[0]!.id)) best = compatible[0]!.id
    return true
  }
  for (const field of ['state','province','state_district','county','region']) {
    const raw = value(field)
    if (!raw) continue
    if (/^(?:kosovo|kosove|kosova|kosovo i metohija|kosovo and metohija)$/.test(searchKey(raw))) return null
    const areas = territoryChoices(raw,market).filter(t => t.kind === 'REGION' || t.kind === 'DISTRICT')
    if (!narrow(areas)) return country
  }
  for (const field of ['municipality','city_district','borough','county']) {
    const raw = value(field)
    if (!raw) continue
    const units = administration(raw,market)
    if (units.length > 1) pending.push(units)
    else if (!narrow(units)) return country
  }
  const [finer,...broader] = settlementFields(market,address).map(value).filter(Boolean)
  if (finer) {
    const city = value('city')
    if (city && !narrow(administration(city,market))) return country
  }
  const locality = finer || value('city')
  if (locality) {
    // A registered name can itself start with Grad. An administrative name
    // without a matching settlement stays at the wider level.
    const named = territoryChoices(locality,market).filter(t => t.kind === 'PLACE' || t.kind === 'MUNICIPALITY')
    const found = market === 'RS' && administrativePrefix.test(searchKey(locality)) && !named.some(t => t.kind === 'PLACE')
      ? administration(locality,market)
      : named
    if (!narrow(found,market === 'RS' && !!finer && (best !== country || pending.length > 0))) return country
  }
  for (const units of pending) if (!narrow(units)) return country
  if (market === 'RS' && broader.length && territoryById(best)?.kind === 'PLACE') {
    // A town can also denote the municipality containing a smaller place.
    // Two unrelated registered localities cannot identify one settlement.
    for (const name of broader) {
      const parents = [...territoryChoices(name,market),...administration(name,market)]
      if (parents.length && !parents.some(t => territoryContains(t.id,best))) return country
    }
  }
  const suburb = value('suburb')
  if (suburb && (best === belgrade || best === nis || best === geonames(785842))) {
    const parts = administration(suburb,market).filter(t => t.parentId === best)
    narrow(parts)
  }
  // "Grad Novi Sad" also covers Futog and other settlements. Only a
  // verified urban locality label inside that municipality can narrow it
  // to the city. A supplied village/town or an unknown suburb never does.
  if (market === 'RS' && !finer && territoryById(best)?.kind === 'MUNICIPALITY') {
    const labels = [suburb,value('neighbourhood'),value('quarter'),value('city_district')].map(searchKey)
    const known = new Set(neighborhoods.filter(n => labels.includes(searchKey(n.label))
      && territoryById(n.placeId)?.parentId === best).map(n=>n.placeId))
    if (known.size === 1) return [...known][0]!
  }
  return best
}
