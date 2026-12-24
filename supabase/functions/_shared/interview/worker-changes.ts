import { lineage, refFor, type Index } from './catalog.ts'
import { checkedReference, cleanPlace, keepNarrowedHandoff, priorSelection, savedServiceEdit, serviceIdentity as identity, requireValue as check, serviceFromModel, storedService } from './services.ts'
import { AreaGap, bindCoverage } from './coverage.ts'
import { isMarketCode } from '../region/markets.ts'
import { isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput, ServicePlan } from './types.ts'

const maximum = 100

function setArea(input: InterviewInput, row:ServicePlan, places:unknown, clarifying:boolean, offerIndex:number|null) {
  if (places==null) return
  check(Array.isArray(places),'places')
  if (!places.length) return
  check(row.modes.includes('ON_SITE') && isMarketCode(input.market),'places')
  const labels=places.map(cleanPlace)
  const scope=bindCoverage(input.market,labels,undefined,clarifying,offerIndex)
  // An entirely unresolved selection cannot be treated as an omitted
  // scope: a new offer would silently inherit the whole profile area.
  if (!scope.territoryIds) throw new AreaGap(input.market,labels[0]!,[],offerIndex)
  Object.assign(row,scope)
}

function stripUnused(row:ServicePlan) {
  if (!row.modes.includes('REMOTE')) delete row.handoff
  if (!row.modes.includes('ON_SITE')) {
    delete row.territoryIds
    delete row.areas
  }
}

// An unindexed repeat can fill missing details, but cannot change a prior
// declaration or remove a mode. A different service never inherits them.
function append(rows: ServicePlan[], incoming: ServicePlan) {
  const id = identity(incoming)
  const prior = rows.filter(r=>identity(r)===id)
  if (!prior.length) {
    rows.push(incoming)
    return
  }
  if (!incoming.modes.length && prior.length!==1) return
  let unused = incoming.modes
  for (const row of prior) {
    if (row.modes.length && incoming.modes.length && !row.modes.some(m=>incoming.modes.includes(m))) continue
    if (!row.modes.length) row.modes = incoming.modes
    if (incoming.territoryIds && row.modes.includes('ON_SITE')) {
      check(!row.territoryIds || JSON.stringify(row.territoryIds)===JSON.stringify(incoming.territoryIds),'places')
      row.areas=incoming.areas
      row.territoryIds=incoming.territoryIds
    }
    if (!row.capacity && incoming.capacity) row.capacity = incoming.capacity
    if (!row.handoff && incoming.handoff && row.modes.includes('REMOTE')) row.handoff = incoming.handoff
    unused = unused.filter(m=>!row.modes.includes(m))
  }
  if (unused.length) {
    const next = {...incoming,modes:unused}
    stripUnused(next)
    rows.push(next)
  }
}

// An indexed edit can expand a single delivery mode into both modes while
// the other mode already exists on another row. SQL stores one offer per
// service and mode. Collapse only the identical part, after all original
// indices have been applied. Conflicting declarations require a new decision.
function distinctOffers(rows: ServicePlan[]): ServicePlan[] {
  const declared = new Map<string,string>()
  const result: ServicePlan[] = []
  for (const row of rows) {
    const id = identity(row)
    const modes = row.modes.filter(mode => {
      const offer = id + ':' + mode
      const handoff = mode === 'REMOTE' ? row.handoff : undefined
      const declaration = JSON.stringify([row.capacity,handoff?.required,handoff?.shippingCountries,
        handoff?.localExchange?.countryCode,handoff?.localExchange?.city,mode==='ON_SITE'?row.territoryIds:undefined])
      const prior = declared.get(offer)
      if (prior !== undefined) {
        check(prior === declaration,'offerConflict')
        return false
      }
      declared.set(offer,declaration)
      return true
    })
    // Preserve unfinished rows which have not yet declared a mode.
    if (modes.length === row.modes.length) result.push(row)
    else if (modes.length) {
      const next = {...row,modes}
      stripUnused(next)
      result.push(next)
    }
  }
  return result
}

// A personal territory follows a refinement of the same trade. Sharing a
// parent or a word in the label does not connect two different occupations.
function refines(index: Index, trade: ServicePlan, related: ServicePlan) {
  const node=index.byId.get(related.id ?? related.parentId ?? '')
  return !!(trade.id && node && lineage(index,node).some(n=>n.id===trade.id))
}

/** All indices refer to the pre-turn order. Decode only the structured
 * changes selected by Gemini. An omitted row is never a deletion. */
export function mergeWorkerServices(index: Index, input: InterviewInput, raw: unknown[], removed: unknown,
  clarifying=false, handoffPending=false): ServicePlan[] {
  check(input.role==='WORKER' && Array.isArray(raw) && raw.length<=maximum,'service')
  const original = input.facts?.services ?? []
  const rows = original.map(row=>storedService(index,row))
  const edits = new Set<number>()
  const take = (i:unknown) => {
    check(typeof i==='number' && Number.isInteger(i) && i>=0 && i<original.length && !edits.has(i),'offerIndex')
    edits.add(i)
    return i
  }
  const deleted = new Set<number>()
  if (removed!==undefined) {
    check(Array.isArray(removed) && removed.length<=original.length,'offerIndex')
    for (const i of removed) deleted.add(take(i))
  }
  const additions: ServicePlan[] = []
  const newModes: ServicePlan[] = []
  const previousModes: ServicePlan[] = []
  const sites = new Map<string,ServicePlan>()
  const updates=new Map<number,{values:Record<string,unknown>;places:unknown}>()
  for (const item of raw) {
    check(isPlain(item),'service')
    const {replaceIndex,places,...values} = item
    if (!('replaceIndex' in item)) {
      const addition=serviceFromModel(index,input,values)
      try { setArea(input,addition,places,clarifying,null) }
      catch (error) {
        // Multiple new rows have no prior index. Only a confirmed catalog
        // reference can identify the affected offer in registry feedback.
        if (error instanceof AreaGap && addition.id) error.offerRef=refFor(index,addition.id)
        throw error
      }
      additions.push(addition)
      continue
    }
    const i = take(replaceIndex)
    rows[i]=priorSelection(index,rows[i]!,values)
    updates.set(i,{values,places})
  }
  // Bind before applying edits. Two rows of the same occupation can swap
  // modes in either order. A withdrawn offer contributes no old handoff.
  const deliveries=new Map<string,ServicePlan['handoff']>()
  for (const [i,row] of rows.entries()) if (!deleted.has(i) && row.modes.includes('REMOTE') && row.handoff)
    deliveries.set(identity(row),row.handoff)
  for (const [i,{values,places}] of updates) {
    const old=rows[i]!
    const handoff=deliveries.get(identity(old))
    const sameService=!('ref' in values)
    const fields=sameService ? savedServiceEdit(index,old,values,handoff) : values
    // An empty modes array is not a request to withdraw a confirmed mode.
    // Verify identity first, then validate any handoff against the retained
    // modes. A different service still needs its own declaration.
    if (old.modes.length && Array.isArray(fields.modes) && !fields.modes.length) {
      const selector = {...fields}
      delete selector.ship
      delete selector.exchangeCity
      if (identity(serviceFromModel(index,input,selector))===identity(old)) fields.modes = old.modes
    }
    const next = serviceFromModel(index,input,fields)
    const same=identity(old)===identity(next)
    if (sameService) check(same,'serviceRef')
    if (!same && !handoffPending) keepNarrowedHandoff(index,old,next,fields)
    setArea(input,next,places,clarifying,i)
    if (next.modes.includes('ON_SITE') && !next.territoryIds && old.territoryIds &&
        (same || refines(index,old,next) || refines(index,next,old))) {
      next.areas=old.areas
      next.territoryIds=old.territoryIds
    }
    if (same) {
      if (old.territoryIds && !next.modes.includes('ON_SITE')) sites.set(identity(old),old)
      if (handoff && next.modes.includes('REMOTE') && !('ship' in fields || 'exchangeCity' in fields))
        next.handoff=handoff
      // SQL compares the first offer's mode array when invalidating pins.
      // Keep its exact order for a set-preserving edit, never for a switch.
      if (old.modes.length===next.modes.length && old.modes.every(m=>next.modes.includes(m)))
        next.modes = [...old.modes]
      // Resolving the first mode or narrowing an offer retains its declaration.
      // A new mode on an already scoped offer needs one of its own.
      if (old.modes.length && !next.capacity) {
        const added = next.modes.filter(m=>!old.modes.includes(m))
        if (added.length) {
          const fresh = {...next,modes:added}
          stripUnused(fresh)
          newModes.push(fresh)
          previousModes.push(old)
          next.modes = next.modes.filter(m=>old.modes.includes(m))
          if (!next.modes.length) {
            rows[i] = fresh
            continue
          }
          stripUnused(next)
          rows.push(fresh)
        }
      }
      if (old.capacity && !next.capacity) next.capacity = old.capacity
    }
    rows[i] = next
  }
  const merged = rows.filter((_,i)=>!deleted.has(i))
  // A surviving row may already own exactly this mode. If two rows traded
  // positions, keep each declaration with its mode. Removed rows never enter
  // previousModes, and an address belongs only to a remote handoff.
  for (const fresh of newModes) {
    const sameMode = (s:ServicePlan)=>s!==fresh && identity(s)===identity(fresh) && s.modes.includes(fresh.modes[0]!)
    const sibling = merged.find(sameMode) ?? previousModes.find(sameMode)
    if (sibling?.capacity) fresh.capacity = sibling.capacity
  }
  // Two rows can exchange modes even when both specify capacity. Carry
  // the matching on-site selection only, never one withdrawn by index.
  for (const row of merged) if (row.territoryIds) sites.set(identity(row),row)
  for (const row of merged) {
    if (row.territoryIds || !row.modes.includes('ON_SITE')) continue
    const sibling=sites.get(identity(row))
    if (sibling) {
      row.areas=sibling.areas
      row.territoryIds=sibling.territoryIds
    }
  }
  for (const addition of additions) append(merged,addition)
  const result = distinctOffers(merged)
  check(result.length<=maximum,'service')
  return result
}

function exclusionLabels(index: Index, ids: Set<string>) {
  return [...ids].map(id=>{
    const node = index.byId.get(id)
    check(node?.kind==='SERVICE','exclusions')
    return {id,label:node.label}
  })
}

/** Empty and omitted lists preserve opt-outs. A removal requires an explicit
 * reset plus every exception to keep. Resolve the whole edit before writing;
 * an invalid reference must not partially clear the previous selection. */
export function mergeWorkerExclusions(index: Index, facts: InterviewFacts, refs: unknown, reset: boolean): void {
  const ids = new Set(reset ? [] : facts.excludedServiceIds)
  if (refs !== undefined) {
    check(Array.isArray(refs),'exclusions')
    for (const ref of refs) {
      const node = checkedReference(index,ref)
      check(node.kind==='SERVICE','exclusions')
      ids.add(node.id)
    }
  }
  if (!ids.size) {
    delete facts.excludedServiceIds
    delete facts.excludedServices
    return
  }
  const labels = exclusionLabels(index,ids)
  facts.excludedServiceIds = [...ids]
  facts.excludedServices = labels
}

/** Exclusions also cover descendants and proposed children of an excluded
 * service. Labels are canonical, limited to the owner's current selection. */
export function checkWorkerExclusions(index: Index, facts: InterviewFacts) {
  const excluded = new Set(facts.excludedServiceIds)
  if (!excluded.size) {
    delete facts.excludedServices
    return
  }
  for (const service of facts.services) {
    const node = index.byId.get(service.id ?? service.parentId ?? '')
    check(node && !lineage(index,node).some(n=>excluded.has(n.id)),'exclusions')
  }
  facts.excludedServices = exclusionLabels(index,excluded)
}
