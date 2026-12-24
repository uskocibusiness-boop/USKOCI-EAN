import { key, validLabel } from './text.ts'
import type { Catalog, CatalogNode, Mode, ServicePlan } from './types.ts'

export const catalogGuide = 'Svaki red vodi od užeg posla ka širem. „ u “ povezuje posao sa neposredno širom uslugom. „;“ razdvaja ravnopravne poslove. Isti naziv spaja redove. U navodnicima je jedinstven naziv, ispred dopušteni načini rada. Samo koren (-) nije usluga.'

export interface Index {
  version: number
  byId: Map<string, CatalogNode>
  names: Map<string, CatalogNode>
  children: ReadonlyMap<string|null,readonly CatalogNode[]>
  rows: CatalogNode[]
  tree: string
}

const compiled = new WeakMap<Catalog, Index>()

// Each canonical label is unique in a complete snapshot. Use it as the
// model's key. Persist only the ID of the node found in that same snapshot.
export function catalogRef(node: CatalogNode) {
  return node.label
}

export function refFor(index: Index, id: string) {
  return index.byId.get(id)?.label
}

/** Each immutable version includes every node, even after the tree grows. */
export function indexCatalog(catalog: Catalog): Index {
  const cached = compiled.get(catalog)
  if (cached?.version === catalog.version) return cached
  if (!Number.isSafeInteger(catalog.version) || catalog.version < 1 || !Array.isArray(catalog.nodes)
    || !catalog.nodes.length) throw Error('EMPTY_CATALOG')
  const rows = [...catalog.nodes].sort((a,b)=>a.id<b.id?-1:a.id>b.id?1:0)
  const byId = new Map<string,CatalogNode>()
  const names = new Map<string,CatalogNode>()
  let roots = 0
  for (const node of rows) {
    if (!node.id || byId.has(node.id) || !node.label || !['ROOT','SERVICE'].includes(node.kind)
      || !Array.isArray(node.modes) || node.modes.some(m=>m!=='ON_SITE' && m!=='REMOTE')
      || (node.kind === 'SERVICE') !== !!node.modes.length) throw Error('INVALID_CATALOG_NODE')
    if (node.kind === 'ROOT') roots++
    if ((node.parentId === null) !== (node.kind === 'ROOT')) throw Error('INVALID_CATALOG_ROOT')
    byId.set(node.id,node)
    for (const label of [node.label,...node.aliases ?? []]) {
      const k = key(label)
      if (!k || (names.has(k) && names.get(k)?.id !== node.id)) throw Error('AMBIGUOUS_CATALOG_NAME')
      names.set(k,node)
    }
  }
  if (roots !== 1) throw Error('INVALID_CATALOG_ROOT')
  const children=new Map<string|null,CatalogNode[]>()
  const index: Index = { version:catalog.version, byId,names,children,rows,tree:'' }
  for (const node of rows) {
    if (node.parentId!==null && !byId.has(node.parentId)) throw Error('INCOMPLETE_CATALOG')
    const list=children.get(node.parentId)
    if (list) list.push(node)
    else children.set(node.parentId,[node])
  }
  const outline=[`Katalog ${catalog.version} (${rows.length})`]
  function entry(node:CatalogNode) {
    const modes = availableModes(index,node)
    const flags = (modes.includes('ON_SITE')?'O':'') + (modes.includes('REMOTE')?'R':'') + (node.exchange?'X':'')
    const ref=catalogRef(node).replace(/[\r\n\u2028\u2029]+/g,' ')
    return (flags || '-')+JSON.stringify(ref)
  }
  // Each terminal service starts a path. Group siblings and share the
  // suffix at the first already printed parent. Every edge stays explicit
  // and even a comb-shaped tree is linear in the number of nodes.
  const root=children.get(null)![0]!
  const stack=[root], groups:{parent:CatalogNode;leaves:CatalogNode[]}[]=[]
  let listed=1
  while (stack.length) {
    const parent=stack.pop()!
    const leaves:CatalogNode[]=[]
    for (const child of children.get(parent.id) ?? []) {
      listed++
      if (children.has(child.id)) stack.push(child)
      else leaves.push(child)
    }
    if (leaves.length) groups.push({parent,leaves})
  }
  if (listed!==rows.length) throw Error('CATALOG_CYCLE')
  const printed=new Set<string>()
  outline.push(entry(root))
  for (const {parent,leaves} of groups.reverse()) {
    let row=leaves.map(entry).join(';')
    for (let p=parent;p.parentId!==null;p=byId.get(p.parentId)!) {
      row+=' u '+entry(p)
      if (printed.has(p.id)) break
      printed.add(p.id)
    }
    outline.push(row)
  }
  index.tree=outline.join('\n')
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

type Branch = Pick<CatalogNode,'kind'|'modes'|'exchange'|'discovered'>

// A newly discovered path can span several new or persisted names.
// Reach the first actual grant without crossing fixed service modes.
// Use the same traversal on the snapshot and on an in-flight proposal.
function mayExpand<T extends Branch>(node:T, parentOf:(step:T)=>T|undefined, modes:Mode[], carrying:boolean) {
  if (node.exchange && carrying && node.modes.includes('ON_SITE')) return true
  while (node.discovered) {
    if (node.exchange && modes.includes('REMOTE') && !carrying) return false
    const parent=parentOf(node)
    if (!parent) return false
    if (parent.kind==='ROOT' || modes.every(m=>parent.modes.includes(m))) return true
    node=parent
  }
  return false
}

export function availableModes(index: Index, node: CatalogNode): Mode[] {
  if (node.kind !== 'SERVICE' || node.modes.length === 2) return node.modes
  const extra = node.modes.includes('ON_SITE') ? 'REMOTE' : 'ON_SITE'
  return mayExpand(node,step=>index.byId.get(step.parentId ?? ''),[extra],extra === 'REMOTE')
    ? ['ON_SITE','REMOTE'] : node.modes
}

export function resolvePath(
  index: Index, parentId: string, path: NonNullable<ServicePlan['path']>, modes: Mode[],
  source: 'stored'|'selection'='stored', onModeConflict?: () => never,
): ServicePlan | undefined {
  if (!path.length || path.length > 8 || path.at(-1)?.kind !== 'SERVICE') return
  const anchor = index.byId.get(parentId)
  if (!anchor) return
  let parent = anchor
  const seen = new Set<string>()
  const tail: NonNullable<ServicePlan['path']> = []
  for (const step of path) {
    const label = key(step.label)
    // Only persisted, pre-upgrade paths use GROUP for intermediate names.
    if (seen.has(label) || !['GROUP','SERVICE'].includes(step.kind)) return
    seen.add(label)
    const match = index.names.get(label)
    if (match) {
      if (tail.length || match.kind !== 'SERVICE' || match.id===parent.id) return
      // A current selection may name a descendant directly. A saved
      // proposal predates this snapshot and must retain its exact ancestry.
      if (match.parentId!==parent.id && (source!=='selection' || key(match.label)!==label ||
          !lineage(index,match).includes(parent))) return
      parent = match
    } else {
      if (!validLabel(step.label)) return
      tail.push({ kind:'SERVICE', label:step.label })
    }
  }
  if (parent.kind === 'SERVICE' && modes.some(mode => !availableModes(index, parent).includes(mode))) {
    return onModeConflict?.()
  }
  if (!tail.length) return { id: parent.id, label: parent.label, modes }
  return { id: null, parentId: parent.id, path: tail, label: tail.at(-1)!.label, modes }
}

type PlannedBranch = Branch & { parent?: PlannedBranch; offered?: Set<Mode> }

/** Check the complete selection in acceptance order, as private.resolve_service
 * would see it. A proposed prefix is shared by name across every row. No
 * temporary service ID or change to the cached catalogue escapes this turn. */
export function validateServicePlans(index: Index, plans: readonly ServicePlan[]): void {
  const known = new Map<string,PlannedBranch>()
  const proposed = new Map<string,PlannedBranch>()
  function existing(id: string): PlannedBranch {
    const cached = known.get(id)
    if (cached) return cached
    const node = index.byId.get(id)
    if (!node) throw Error('UNKNOWN_SERVICE')
    const copy: PlannedBranch = {
      kind:node.kind, modes:node.modes, exchange:node.exchange, discovered:node.discovered,
      parent:node.parentId ? existing(node.parentId) : undefined,
    }
    known.set(id,copy)
    return copy
  }

  for (const plan of plans) {
    const modes = plan.modes
    const carrying = plan.handoff?.required === true
    if (!modes.length || modes.length > 2 || modes.some(m=>m!=='ON_SITE' && m!=='REMOTE'))
      throw Error('INVALID_SERVICE_MODES')
    if ((plan.handoff && !modes.includes('REMOTE')) ||
        (carrying && !plan.handoff?.shippingCountries?.length && !plan.handoff?.localExchange))
      throw Error('INVALID_HANDOFF')
    let node: PlannedBranch
    if (plan.id != null) {
      if (plan.path || plan.parentId || index.names.get(key(plan.label))?.id !== plan.id) throw Error('UNKNOWN_SERVICE')
      node = existing(plan.id)
    } else {
      if (!plan.parentId || !plan.path?.length || plan.path.length > 8 || plan.path.at(-1)?.kind !== 'SERVICE'
        || key(plan.path.at(-1)!.label) !== key(plan.label)) throw Error('INVALID_SERVICE_PATH')
      node = existing(plan.parentId)
      for (const step of plan.path) {
        if (step.kind !== 'SERVICE' && step.kind !== 'GROUP') throw Error('INVALID_SERVICE_BRANCH')
        const name = key(step.label)
        const current = index.names.get(name)
        const prior = current ? existing(current.id) : proposed.get(name)
        if (prior) {
          if (prior.parent !== node || prior.kind !== 'SERVICE') throw Error('SERVICE_BRANCH_CONFLICT')
          node = prior
          continue
        }
        if (!validLabel(step.label)) throw Error('INVALID_SERVICE_BRANCH')
        // A workshop can use REMOTE with a handoff. The service itself is valid.
        if (node.exchange && modes.includes('REMOTE') && !carrying) throw Error('HANDOFF_REQUIRED')
        if (node.kind === 'SERVICE' && !modes.every(m=>node.modes.includes(m)) && !(node.exchange && carrying)) {
          if (!mayExpand(node,step=>step.parent,modes,carrying)) throw Error('INVALID_BRANCH_MODES')
          // Only the local catalogue copy changes, never the parent's offer.
          node.modes = ['ON_SITE','REMOTE']
        }
        node = {parent:node,kind:'SERVICE',discovered:true,modes,exchange:!!node.exchange || carrying}
        proposed.set(name,node)
      }
    }
    if (node.kind !== 'SERVICE') throw Error('INVALID_SERVICE_PATH')
    if (node.exchange && modes.includes('REMOTE') && !carrying) throw Error('HANDOFF_REQUIRED')
    if (!modes.every(m=>node.modes.includes(m))) {
      if (!mayExpand(node,step=>step.parent,modes,carrying)) throw Error('SERVICE_MODE_CONFLICT')
      node.modes = ['ON_SITE','REMOTE']
      node.exchange ||= carrying
    }
    node.offered ??= new Set()
    for (const mode of modes) {
      if (node.offered.has(mode)) throw Error('DUPLICATE_SERVICE')
      node.offered.add(mode)
    }
  }
}
