import { key, validLabel } from './text.ts'
import type { Catalog, CatalogNode, Mode, ServicePlan } from './types.ts'

export interface Index {
  version: number
  byId: Map<string, CatalogNode>
  names: Map<string, CatalogNode>
  rows: CatalogNode[]
  refs: Map<string,number>
  tree: string
}

const compiled = new WeakMap<Catalog, Index>()

/** A row number belongs to this entire immutable catalogue, never to the
 * query, language, person or a short list. Canonical order survives reloads. */
export function indexCatalog(catalog: Catalog): Index {
  const cached = compiled.get(catalog)
  if (cached?.version === catalog.version) return cached
  if (!Number.isSafeInteger(catalog.version) || catalog.version < 1 || !Array.isArray(catalog.nodes)
    || !catalog.nodes.length) throw Error('EMPTY_CATALOG')
  const rows = [...catalog.nodes].sort((a,b)=>a.id<b.id?-1:a.id>b.id?1:0)
  const byId = new Map<string,CatalogNode>()
  const names = new Map<string,CatalogNode>()
  const refs = new Map<string,number>()
  let roots = 0
  for (const [n,node] of rows.entries()) {
    if (!node.id || byId.has(node.id) || !node.label || !['ROOT','GROUP','SERVICE'].includes(node.kind)
      || !Array.isArray(node.modes) || node.modes.some(m=>m!=='ON_SITE' && m!=='REMOTE')
      || (node.kind === 'SERVICE') !== !!node.modes.length) throw Error('INVALID_CATALOG_NODE')
    if (node.kind === 'ROOT') roots++
    if ((node.parentId === null) !== (node.kind === 'ROOT')) throw Error('INVALID_CATALOG_ROOT')
    byId.set(node.id,node)
    refs.set(node.id,n)
    for (const label of [node.label,...node.aliases ?? []]) {
      const k = key(label)
      if (!k || (names.has(k) && names.get(k)?.id !== node.id)) throw Error('AMBIGUOUS_CATALOG_NAME')
      names.set(k,node)
    }
  }
  if (roots !== 1) throw Error('INVALID_CATALOG_ROOT')
  const index: Index = { version:catalog.version, byId,names,refs,rows,tree:'' }
  const data = rows.map((node,n)=>{
    const parent = node.parentId == null ? null : refs.get(node.parentId)
    if (parent === undefined || !lineage(index,node).length) throw Error('INCOMPLETE_CATALOG')
    const kind = node.kind === 'ROOT' ? 'R' : node.kind === 'GROUP' ? 'G' : 'S'
    const modes = availableModes(index,node)
    const flags = (modes.includes('ON_SITE')?'O':'') + (modes.includes('REMOTE')?'R':'') + (node.exchange?'X':'')
    return [n,parent,kind,node.label,flags]
  })
  index.tree = JSON.stringify({version:catalog.version,count:rows.length,rows:data})
  compiled.set(catalog,index)
  return index
}

/** Conditional SQL snapshots are read in the same transaction as begin.
 * A request retains its own base if another turn advances this isolate. */
export class InterviewCatalog {
  #latest?: Catalog
  get latest() { return this.#latest }
  bind(base: Catalog | undefined, fresh?: Catalog | null) {
    const snapshot = fresh ?? base
    if (!snapshot) throw Error('CATALOG_UNAVAILABLE')
    indexCatalog(snapshot)
    if (!this.#latest || this.#latest.version < snapshot.version) this.#latest = snapshot
    return snapshot
  }
}

export function lineage(index: Index, node: CatalogNode): CatalogNode[] {
  const path: CatalogNode[] = []
  let current: CatalogNode | undefined = node
  while (current) {
    if (path.includes(current)) throw new Error('CATALOG_CYCLE')
    path.push(current)
    current = current.parentId ? index.byId.get(current.parentId) : undefined
  }
  return path
}

export function serviceMatches(
  catalog: Catalog, requested: string, offered: string, mode: Mode, excluded: string[] = [],
): boolean {
  const index = indexCatalog(catalog)
  const target = index.byId.get(requested)
  if (target?.kind !== 'SERVICE' || !target.modes.includes(mode)) return false
  const chain = lineage(index, target).filter(row => row.kind === 'SERVICE')
  return !chain.some(row => excluded.includes(row.id))
    && chain.some(row => row.id === offered && row.modes.includes(mode))
}

export function availableModes(index: Index, node: CatalogNode): Mode[] {
  if (node.exchange || (node.discovered && node.parentId && index.byId.get(node.parentId)?.kind === 'GROUP')) {
    return ['ON_SITE', 'REMOTE']
  }
  return node.modes
}

export function resolvePath(
  index: Index, parentId: string, path: NonNullable<ServicePlan['path']>, modes: Mode[],
): ServicePlan | undefined {
  if (!path.length || path.length > 8 || path.at(-1)?.kind !== 'SERVICE') return
  const anchor = index.byId.get(parentId)
  if (!anchor) return
  let parent = anchor
  let parentKind = anchor.kind
  const seen = new Set<string>()
  const tail: NonNullable<ServicePlan['path']> = []
  for (const step of path) {
    const label = key(step.label)
    if (seen.has(label) || !['GROUP', 'SERVICE'].includes(step.kind)
      || (parentKind === 'ROOT' && step.kind !== 'GROUP')
      || (parentKind === 'SERVICE' && step.kind !== 'SERVICE')) return
    seen.add(label)
    const match = index.names.get(label)
    if (match) {
      if (tail.length || match.kind !== step.kind || match.parentId !== parent.id) return
      parent = match
    } else {
      if (!validLabel(step.label)) return
      tail.push({ kind: step.kind, label: step.label })
    }
    parentKind = step.kind
  }
  if (parent.kind === 'SERVICE' && modes.some(mode => !availableModes(index, parent).includes(mode))) return
  if (!tail.length) return { id: parent.id, label: parent.label, modes }
  return { id: null, parentId: parent.id, path: tail, label: tail.at(-1)!.label, modes }
}
