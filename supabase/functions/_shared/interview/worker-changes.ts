import { lineage, type Index } from './catalog.ts'
import { requireValue as check, serviceFromModel, storedService } from './services.ts'
import { isPlain, key } from './text.ts'
import type { InterviewFacts, InterviewInput, ServicePlan } from './types.ts'

const maximum = 100

function identity(row: ServicePlan) {
  return row.id ?? JSON.stringify([row.parentId,row.path?.map(p=>[p.kind,key(p.label)])])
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
    if (!row.capacity && incoming.capacity) row.capacity = incoming.capacity
    if (!row.handoff && incoming.handoff && row.modes.includes('REMOTE')) row.handoff = incoming.handoff
    unused = unused.filter(m=>!row.modes.includes(m))
  }
  if (unused.length) {
    const next = {...incoming,modes:unused}
    if (!unused.includes('REMOTE')) delete next.handoff
    rows.push(next)
  }
}

/** All indices refer to the pre-turn order. Decode only the structured
 * changes selected by Gemini. An omitted row is never a deletion. */
export function mergeWorkerServices(index: Index, input: InterviewInput, raw: unknown[], removed: unknown): ServicePlan[] {
  check(input.role==='WORKER' && Array.isArray(raw) && raw.length<=maximum)
  const original = input.facts?.services ?? []
  const rows = original.map(row=>storedService(index,row))
  const edits = new Set<number>()
  const take = (i:unknown) => {
    check(typeof i==='number' && Number.isInteger(i) && i>=0 && i<original.length && !edits.has(i))
    edits.add(i)
    return i
  }
  const deleted = new Set<number>()
  if (removed!==undefined) {
    check(Array.isArray(removed) && removed.length<=original.length)
    for (const i of removed) deleted.add(take(i))
  }
  const additions: ServicePlan[] = []
  for (const item of raw) {
    check(isPlain(item))
    const {replaceIndex,...fields} = item
    const next = serviceFromModel(index,input,fields)
    if (!('replaceIndex' in item)) {
      additions.push(next)
      continue
    }
    const i = take(replaceIndex)
    const old = rows[i]!
    if (identity(old)===identity(next)) {
      if (old.capacity && !next.capacity) next.capacity = old.capacity
      if (old.handoff && next.modes.includes('REMOTE') && !('ship' in fields) && !('exchangeCity' in fields))
        next.handoff = old.handoff
    }
    rows[i] = next
  }
  const merged = rows.filter((_,i)=>!deleted.has(i))
  for (const addition of additions) append(merged,addition)
  check(merged.length<=maximum)
  return merged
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
    check(node && !lineage(index,node).some(n=>excluded.has(n.id)))
  }
  facts.excludedServices = [...excluded].map(id=>{
    const node = index.byId.get(id)
    check(node?.kind==='SERVICE')
    return {id,label:node.label}
  })
}
