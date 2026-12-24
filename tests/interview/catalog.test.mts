import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import {
  serviceMatches, type Catalog, type CatalogNode, type Mode,
} from '../../supabase/functions/_shared/interview/index.ts'
import {
  indexCatalog, resolvePath,
} from '../../supabase/functions/_shared/interview/catalog.ts'
import { original as initial, seedCatalog } from './seed.mts'
import { key, validLabel } from '../../supabase/functions/_shared/interview/text.ts'

const id = (num: number) => 'a1300000-0000-4000-8000-000000000' + String(num).padStart(3, '0')
const index = indexCatalog(seedCatalog)

test('SQL and the local snapshot use the same 369 IDs, aliases, labels, parents and modes', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261220062128_catalog.sql', import.meta.url), 'utf8')
  const workshop = readFileSync(new URL('../../supabase/migrations/20261221223102_workshop_exchange.sql', import.meta.url),'utf8') +
    readFileSync(new URL('../../supabase/migrations/20261224063501_prepared_order_exchange.sql', import.meta.url),'utf8')
  const original = /'SYSTEM', \(n->>0\)::integer in \(([\d,]+)\)/.exec(sql)
  assert.ok(original)
  const exchange = new Set(original[1]!.split(',').map(n=>id(Number(n))))
  for (const [,uuid] of workshop.matchAll(/'(a1300000-0000-4000-8000-000000000\d{3})'/g)) exchange.add(uuid!)
  assert.equal(exchange.size,42)
  const seed = /\$seed\$(\[[\s\S]*?\])\$seed\$/.exec(sql)
  assert.ok(seed)
  const rows: [number, number, string, string, string[]?][] = JSON.parse(seed[1]!)
  assert.equal(rows.length, 369)
  const count = (kind: CatalogNode['kind']) => rows.filter(row => initial.nodes.find(s=>s.id===id(row[0]))?.kind === kind).length
  assert.equal(count('ROOT'), 1)
  assert.equal(count('GROUP'), 45)
  assert.equal(count('SERVICE'), 323)
  assert.equal(index.names.size, 830)
  for (const [number, parent, kind, name, aliases = []] of rows) {
    const node = initial.nodes.find(s=>s.id===id(number))
    assert.ok(node)
    assert.equal(node.parentId, parent ? id(parent) : null)
    const kept=index.byId.get(node.id)
    assert.equal(kept?.label,node.label)
    assert.equal(kept?.kind,number===1?'ROOT':'SERVICE')
    if (node.kind==='SERVICE') {
      assert.deepEqual(kept?.modes,node.modes)
      assert.equal(kept?.exchange,node.exchange)
    }
    assert.equal(node.label, name)
    assert.equal(node.exchange, exchange.has(node.id), name)
    assert.equal(node.kind, kind === '*' ? 'ROOT' : kind === 'G' ? 'GROUP' : 'SERVICE')
    assert.deepEqual(node.modes, kind === 'O' ? ['ON_SITE'] : kind === 'R' ? ['REMOTE'] : kind === 'B' ? ['ON_SITE', 'REMOTE'] : [])
    for (const value of [name, ...aliases]) assert.equal(index.names.get(key(value))?.id, node.id)
    assert.deepEqual(node.aliases, aliases)
  }
})

test('every requested service and mode matches exactly its eligible ancestors, except excluded branches', () => {
  let pairs = 0
  const modes: Mode[] = ['ON_SITE', 'REMOTE']
  for (const requested of seedCatalog.nodes.filter(s => s.kind === 'SERVICE')) {
    for (const mode of modes) {
      const allowed = new Set<string>()
      let cursor: CatalogNode | undefined = requested
      while (cursor?.kind === 'SERVICE' && requested.modes.includes(mode)) {
        if (cursor.modes.includes(mode)) allowed.add(cursor.id)
        cursor = index.byId.get(cursor.parentId ?? '')
      }
      if (allowed.size) pairs++
      for (const node of seedCatalog.nodes) {
        const actual = serviceMatches(seedCatalog, requested.id, node.id, mode)
        if (actual !== allowed.has(node.id)) assert.fail(requested.label + ' vs ' + node.label + ' ' + mode)
        if (actual) assert.equal(serviceMatches(seedCatalog, requested.id, node.id, mode, [requested.id]), false)
      }
    }
  }
  assert.equal(pairs, 462)
})

test('future descendants respect ancestor exclusions without hiding sibling services', () => {
  const added: CatalogNode = { id: 'new', parentId: id(5), kind: 'SERVICE', label: 'Krečenje zidova mineralnim bojama', modes: ['ON_SITE'] }
  const future: Catalog = { version: 2, nodes: [...seedCatalog.nodes, added] }
  assert.ok(serviceMatches(future, added.id, id(4), 'ON_SITE'))
  assert.ok(serviceMatches(future, added.id, id(4), 'ON_SITE', [id(6)]))
  assert.equal(serviceMatches(future, added.id, id(4), 'ON_SITE', [id(5)]), false)
  assert.ok(serviceMatches(future, added.id, id(3), 'ON_SITE'))
  assert.ok(serviceMatches(future, added.id, id(2), 'ON_SITE'))
  assert.equal(serviceMatches(future, added.id, id(1), 'ON_SITE'), false)
  assert.equal(serviceMatches(future, added.id, id(2), 'ON_SITE',[id(3)]),false)
  assert.equal(serviceMatches(future, id(4), added.id, 'ON_SITE'), false)
})

test('all public labels and existing alternate names resolve to a single identity only', () => {
  assert.equal(key('Ђорђе Љубиша Његош Џак ѕидови Ѓорѓи'), 'djordje ljubisa njegos dzak sidovi gorgi')
  assert.equal(key('Čišćenje'), key('Чишћење'))
  for (const node of index.rows) {
    for (const name of [node.label,...node.aliases ?? []]) assert.equal(index.names.get(key(name))?.id,node.id)
  }
})

test('only the path specified by the provider can resolve by exact alias or introduce a branch', () => {
  assert.deepEqual(resolvePath(index, id(3), [
    { kind: 'SERVICE', label: 'Molerski radovi' }, { kind: 'SERVICE', label: 'wall painting' },
  ], ['ON_SITE']), { id: id(5), label: 'Krečenje zidova', modes: ['ON_SITE'] })
  const novel = resolvePath(index, id(188), [{kind:'SERVICE',label:'Servis dronova'}], ['ON_SITE'])
  assert.ok(novel)
  assert.equal(novel.id, null)
  assert.equal(novel.parentId, id(188))
  assert.deepEqual(novel.path, [{ kind: 'SERVICE', label: 'Servis dronova' }])
  assert.equal(resolvePath(index, id(5), [{ kind: 'SERVICE', label: 'Krečenje plafona' }], ['REMOTE']), undefined)
  assert.equal(resolvePath(index, id(3), [{ kind: 'SERVICE', label: 'wall painting' }], ['ON_SITE']), undefined)
  assert.equal(resolvePath(index, id(1), [{kind:'SERVICE',label:'Istraživanje podzemnih voda'}], ['ON_SITE'])?.parentId,id(1))
  assert.equal(resolvePath(index, id(5), [{ kind: 'GROUP', label: 'Nova grupa' }], ['ON_SITE']), undefined)
  for (const label of ['--', '3 / 4', '  Obrada', 'https://example.org', 'Moj broj 0000000', 'Lična\u200bterapija']) {
    assert.equal(validLabel(label), false, label)
  }
})
