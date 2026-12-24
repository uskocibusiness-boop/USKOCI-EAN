import { key, validLabel } from './text.ts'
import type { Catalog, CatalogNode, Mode, ServicePlan } from './types.ts'

export const catalogGuide = 'Način rada pa ref "broj|naziv". Strelica vodi od šire ka užim uslugama. Unutar [ ] su njene podvrste i njihovi ogranci. Samo koren (-) nije usluga. Kopirajte ref između navodnika.'

export interface Index {
  version: number
  byId: Map<string, CatalogNode>
  codes: ReadonlyMap<string,number>
  names: Map<string, CatalogNode>
  children: ReadonlyMap<string|null,readonly CatalogNode[]>
  rows: CatalogNode[]
  tree: string
}

const compiled = new WeakMap<Catalog, Index>()

// The initial catalog UUIDs share one fixed prefix. Only that namespace
// can be shortened without losing any bits. New UUIDs are carried intact.
export function catalogId(id: string): number|string {
  const seed=/^a1300000-0000-4000-8000-000000000([0-9]{3})$/.exec(id)
  return seed ? Number(seed[1]) : id
}

export function catalogRef(node: CatalogNode) {
  return catalogId(node.id)+'|'+node.label
}

export function refFor(index: Index, id: string) {
  const node=index.byId.get(id)
  const code=index.codes.get(id)
  return node && code!==undefined ? code+'|'+node.label : undefined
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
  // Short numbers are local to the immutable tree sent on this very turn.
  // The first 1,000 belong exclusively to the seed namespace. A new UUID
  // may move these other numbers on the next snapshot, never a stored ID.
  const codes=new Map<string,number>()
  let next=1000
  for (const node of rows) {
    const id=catalogId(node.id)
    codes.set(node.id,typeof id==='number' ? id : next++)
  }
  // Both the outline and references on pending proposals use the same edges.
  const children = new Map<string|null,CatalogNode[]>()
  const index: Index = { version:catalog.version, byId,names,children,rows,codes,tree:'' }
  for (const node of rows) {
    if (node.parentId!==null && !byId.has(node.parentId)) throw Error('INCOMPLETE_CATALOG')
    const list=children.get(node.parentId)
    if (list) list.push(node)
    else children.set(node.parentId,[node])
  }
  const outline=[`Katalog ${catalog.version} (${rows.length})`]
  const stack=[{node:children.get(null)![0]!,depth:0}]
  let listed=0
  function entry(node:CatalogNode) {
    listed++
    const modes = availableModes(index,node)
    const flags = (modes.includes('ON_SITE')?'O':'') + (modes.includes('REMOTE')?'R':'') + (node.exchange?'X':'')
    const ref=refFor(index,node.id)!.replace(/[\r\n\u2028\u2029]+/g,' ')
    return (flags || '-')+JSON.stringify(ref)
  }
  while (stack.length) {
    const {node,depth}=stack.pop()!
    const childrenHere=children.get(node.id) ?? []
    const leaves=childrenHere.filter(child=>!children.has(child.id))
    // An entire family stays inside the same brackets, including a
    // specialty which has just gained its first child on another line.
    for(let i=childrenHere.length-1;i>=0;i--) {
      const child=childrenHere[i]!
      if (children.has(child.id)) stack.push({node:child,depth:depth+1})
    }
    let row='  '.repeat(depth)+entry(node)
    if (childrenHere.length) {
      const nextDepth=stack.at(-1)?.depth ?? 0
      row+=' → ['+leaves.map(entry).join(' ; ')+']'.repeat(depth+1-nextDepth)
    }
    outline.push(row)
  }
  if (listed!==rows.length) throw Error('CATALOG_CYCLE')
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

// A discovered node can use a mode already allowed by its immediate
// parent. The same rule applies when it anchors a new, narrower skill.
function mayExpand(node: Branch, parent: Branch | undefined, modes: Mode[], carrying: boolean) {
  return (node.exchange && carrying && node.modes.includes('ON_SITE'))
    || (node.discovered && parent && (parent.kind === 'ROOT' || modes.every(m=>parent.modes.includes(m))))
}

export function availableModes(index: Index, node: CatalogNode): Mode[] {
  if (node.kind !== 'SERVICE' || node.modes.length === 2) return node.modes
  const extra = node.modes.includes('ON_SITE') ? 'REMOTE' : 'ON_SITE'
  return mayExpand(node,index.byId.get(node.parentId ?? ''),[extra],extra === 'REMOTE')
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
          if (!mayExpand(node,node.parent,modes,carrying)) throw Error('INVALID_BRANCH_MODES')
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
      if (!mayExpand(node,node.parent,modes,carrying)) throw Error('SERVICE_MODE_CONFLICT')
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
