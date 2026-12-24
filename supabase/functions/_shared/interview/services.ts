import { fold } from '../moderation/normalize.ts'
import { availableModes, catalogRef, lineage, refFor, resolvePath, type Index } from './catalog.ts'
import { clean, isPlain, key, validLabel } from './text.ts'
import type { InterviewInput, Mode, ServicePlan } from './types.ts'

type ModelField = 'service'|'serviceRef'|'serviceKind'|'serviceMode'|'handoff'|'servicePath'|'serviceLabel'|'places'|'details'|'price'|'schedule'|'duration'|'shape'
  |'title'|'description'|'bio'
  |'offerIndex'|'offerConflict'|'exclusions'|'capacity'|'mapAction'|'mapStops'|'remoteMap'|'resumeContext'|'resumeCity'|'resumeLookup'

type ModelReason = 'UNBOUND_LOOKUP' | 'MISSING_LOOKUP' | 'STOP_INDEX' | 'MISSING_ACTION'
  | 'DATE_FORMAT' | 'DATE_VALUE' | 'CLOCK_REQUIRED' | 'CLOCK_AMBIGUOUS' | 'CLOCK_MISSING'
  | 'INVALID_BRANCH' | 'STALE_BRANCH' | 'AREA_CONFLICT' | 'AREA_SCOPE' | 'AREA_RADIUS'
  | 'REFERENCE_FORMAT' | 'REFERENCE_NAME'
  | 'MODE_UNAVAILABLE' | 'HANDOFF_MODE'

// Classify an invalid model value without retaining its contents or source text.
export class InvalidModelResponse extends Error {
  readonly section: ModelField
  readonly reason?: ModelReason
  constructor(section: ModelField, reason?: ModelReason) {
    super('INVALID_MODEL_RESPONSE')
    this.section = section
    this.reason = reason
  }
}

export function requireValue(value: unknown, section: ModelField='shape'): asserts value {
  if (!value) throw new InvalidModelResponse(section)
}

export function fields(value: unknown, allowed: string[], section:ModelField='shape'): asserts value is Record<string,unknown> {
  requireValue(isPlain(value) && Object.keys(value).every(k=>allowed.includes(k)),section)
}

export function checkedReference(index: Index, ref: unknown) {
  // Lookup only the selected canonical key. The names index also holds
  // aliases, which are not selections. Preserve script equivalence without
  // accepting an abbreviation, a different name or a key from another tree.
  if (!clean(ref,133)) throw new InvalidModelResponse('serviceRef','REFERENCE_FORMAT')
  const node=index.names.get(key(ref))
  if (!node || fold(catalogRef(node))!==fold(ref.trim()))
    throw new InvalidModelResponse('serviceRef','REFERENCE_NAME')
  return node
}

export function cleanPlace(input: unknown) {
  return placeLabel(input,'places')
}

function placeLabel(input:unknown, section:'places'|'handoff') {
  // Only a coarse locality goes into this typed slot. A numbered street,
  // block or landmark belongs to the separate private lookup. "redacted"
  // is a legacy placeholder, not a registry name.
  requireValue(clean(input,120) && /\p{L}/u.test(input) && !/[\p{N}@:/<>\[\]]/u.test(input)
    && input.trim().toLowerCase()!=='redacted',section)
  return input.trim()
}

// Some registered names or aliases use punctuation or legacy lengths.
// In that case admit only a registered spelling.
// resolvePath still enforces its exact parent and kind, and validates every
// genuinely new step independently.
function pathLabel(index: Index, value: unknown): value is string {
  if (validLabel(value)) return true
  if (!clean(value,96)) return false
  const node = index.names.get(key(value))
  if (!node) return false
  const spelling = fold(value)
  return [node.label,...node.aliases ?? []].some(name=>fold(name)===spelling)
}

export function serviceIdentity(row: ServicePlan) {
  return row.id ?? JSON.stringify([row.parentId,row.path?.map(p=>[p.kind,key(p.label)])])
}

// Only an explicit edit can refine a pending proposal without losing its
// terms. The same new labels may now sit below a more specific parent,
// or another conversation may have registered exactly that service.
export function priorSelection(index: Index, old: ServicePlan, fields: Record<string,unknown>): ServicePlan {
  if (old.id || !old.path?.length || !('ref' in fields)) return old
  const {path}=fields
  if (path!==undefined) {
    if (!Array.isArray(path) || path.length!==old.path.length ||
        !old.path.every((p,i)=>isPlain(path[i]) && typeof path[i].label==='string' &&
          key(p.label)===key(path[i].label))) return old
  } else if (old.proposedAt!==0 || old.path.length!==1) return old
  const node=checkedReference(index,fields.ref)
  const anchor=index.byId.get(old.parentId ?? '')
  if (node.kind!=='SERVICE' || anchor?.kind!=='SERVICE') return old
  const descends=lineage(index,node).includes(anchor)
  if (path!==undefined) return descends ? {...old,parentId:node.id} : old
  if (key(node.label)!==key(old.label)) return old
  // An identical single leaf may have been registered concurrently one
  // or more levels higher. Require an explicit choice of that leaf and
  // comparable service parents. Neither a sibling nor the root suffices.
  if (!descends && !lineage(index,anchor).some(p=>p.kind==='SERVICE' && p.id===node.parentId)) return old
  return {id:node.id,label:node.label,modes:old.modes,capacity:old.capacity,handoff:old.handoff,
    ...(old.territoryIds && {territoryIds:old.territoryIds,areas:old.areas})}
}

// An edit without a new catalogue selection amends the selected row. Shipping
// and local handoff are independent. Never copy a handoff across occupations
// or into an on-site job. A full new selection keeps the original contract.
export function savedServiceEdit(index: Index, old: ServicePlan, edit: Record<string,unknown>, handoff=old.handoff) {
  requireValue(!('ref' in edit || 'path' in edit),'serviceRef')
  const {clearExchangeCity,...fields}=edit
  requireValue(clearExchangeCity===undefined || typeof clearExchangeCity==='boolean')
  requireValue(!clearExchangeCity || !('exchangeCity' in fields),'places')
  fields.ref=refFor(index,old.id ?? old.parentId ?? '')
  if (!old.id) fields.path=old.path
  if (!('modes' in fields) || (Array.isArray(fields.modes) && !fields.modes.length)) fields.modes=old.modes
  if (handoff && Array.isArray(fields.modes) && fields.modes.includes('REMOTE')) {
    if (!('ship' in fields) && handoff.shippingCountries?.length) fields.ship=true
    if (!('exchangeCity' in fields) && !clearExchangeCity && handoff.localExchange)
      fields.exchangeCity=handoff.localExchange.city
    // Signal an explicit withdrawal even when it was the only option.
    if (clearExchangeCity && !('ship' in fields)) fields.ship=false
  }
  return fields
}

// Preserve an already agreed transfer only on a narrower remote workshop
// selection. An independent new offer or another branch gets no defaults.
export function keepNarrowedHandoff(index:Index, old:ServicePlan, next:ServicePlan, edit:Record<string,unknown>) {
  if (!old.handoff?.required || !old.modes.includes('REMOTE') || !next.modes.includes('REMOTE') ||
      'ship' in edit || 'exchangeCity' in edit || 'clearExchangeCity' in edit) return
  const anchor=index.byId.get(next.id ?? next.parentId ?? '')
  if (!anchor?.exchange) return
  if (old.id) {
    if (!lineage(index,anchor).some(node=>node.id===old.id)) return
  } else {
    // Both paths are still proposals. Require the exact same parent and
    // a strict prefix, never a conflicting path or merely a similar label.
    const path=next.path
    if (old.proposedAt===0 || !old.path?.length || old.parentId!==next.parentId || !path ||
        path.length<=old.path.length || !old.path.every((p,i)=>key(p.label)===key(path[i]!.label))) return
  }
  next.handoff=old.handoff
}

export function serviceFromModel(index: Index, input: InterviewInput, raw: unknown): ServicePlan {
  const work = input.role === 'WORKER'
  fields(raw,['ref','path','modes','ship','exchangeCity',...(work?['capacity']:[])],'service')
  const modes = raw.modes
  requireValue(Array.isArray(modes) && modes.length <= (work?2:1) && new Set(modes).size === modes.length
    && modes.every(mode=>mode==='ON_SITE'||mode==='REMOTE'),'serviceMode')
  let value: ServicePlan
  const node = checkedReference(index,raw.ref)
  let path: NonNullable<ServicePlan['path']> = []
  if ('path' in raw) {
    requireValue(Array.isArray(raw.path) && raw.path.length<=8,'servicePath')
    path = raw.path.map(item=>{
      fields(item,['kind','label'],'servicePath')
      requireValue(item.kind===undefined || item.kind==='SERVICE','serviceKind')
      requireValue(pathLabel(index,item.label),'serviceLabel')
      return {kind:'SERVICE',label:item.label}
    })
    // An explicit breadcrumb may end its registered part at the same
    // node as ref. Only consume a contiguous chain of exact catalog IDs.
    const anchor = path.findIndex(item=>index.names.get(key(item.label))?.id===node.id)
    if (anchor>=0) {
      const chain=lineage(index,node)
      const prefix=path.splice(0,anchor+1)
      if (prefix.length>chain.length || !prefix.every((item,i)=>chain[anchor-i]!.id===index.names.get(key(item.label))?.id))
        throw new InvalidModelResponse('servicePath','INVALID_BRANCH')
    }
  }
  if (path.length) {
    const bound=resolvePath(index,node.id,path,modes as Mode[],'selection',()=>{
      throw new InvalidModelResponse('serviceMode','MODE_UNAVAILABLE')
    })
    if (!bound) throw new InvalidModelResponse('servicePath','INVALID_BRANCH')
    value=bound
  } else {
    requireValue(node.kind === 'SERVICE','serviceKind')
    if (!modes.every(mode=>availableModes(index,node).includes(mode)))
      throw new InvalidModelResponse('serviceMode','MODE_UNAVAILABLE')
    value = {id:node.id,label:node.label,modes:[...modes] as Mode[]}
  }
  if ('capacity' in raw) {
    requireValue(work && (raw.capacity==='PRIVATE' || raw.capacity==='BUSINESS'),'capacity')
    value.capacity = raw.capacity
  }
  if ('ship' in raw) requireValue(typeof raw.ship==='boolean')
  if ('exchangeCity' in raw) requireValue(typeof raw.exchangeCity==='string')
  if (raw.ship || raw.exchangeCity) {
    if (!modes.includes('REMOTE')) throw new InvalidModelResponse('serviceMode','HANDOFF_MODE')
    // Match private.valid_service_exchange before a draft can become ready.
    const city = raw.exchangeCity ? placeLabel(raw.exchangeCity,'handoff') : undefined
    if (city) {
      const length = [...city].length
      requireValue(length >= 2 && length <= 96 && !/[0-9@:/]/.test(city),'handoff')
    }
    value.handoff = { required:true,
      ...(raw.ship ? {shippingCountries:[input.market]} : {}),
      ...(city ? {localExchange:{countryCode:input.market,city}} : {}),
    }
  }
  return value
}

/** A proposed path can have been accepted concurrently by another user.
 * Rebind the identical path by ID only. A name in another branch is a conflict. */
export function storedService(index: Index, service:ServicePlan): ServicePlan {
  if (service.id) {
    const node = index.byId.get(service.id)
    requireValue(node?.kind==='SERVICE' && index.names.get(key(service.label))?.id===node.id)
    return {...service,label:node.label}
  }
  requireValue(service.parentId && service.path)
  const resolved = resolvePath(index,service.parentId,service.path,service.modes)
  // Another conversation can have placed the same new name elsewhere.
  // Preserve the original *unresolved* selection for an edit or removal.
  // Never infer an ID from this collision. All paths from a new decision
  // still go through resolvePath and a READY draft must validate fully.
  if (!resolved && service.path.some(step=>index.names.has(key(step.label))) &&
      key(service.path.at(-1)!.label)===key(service.label) &&
      resolvePath({...index,names:new Map()},service.parentId,service.path,service.modes))
    return {...service,proposedAt:0}
  if (!resolved) throw new InvalidModelResponse('servicePath','STALE_BRANCH')
  return {...resolved,...(service.territoryIds && {areas:service.areas,territoryIds:service.territoryIds}),...(!resolved.id && {proposedAt:service.proposedAt ?? 0}),
    ...(service.capacity?{capacity:service.capacity}:{}),...(service.handoff?{handoff:service.handoff}:{})}
}
