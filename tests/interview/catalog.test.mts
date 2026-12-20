import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import {
  seedCatalog, selectCandidates, serviceMatches, type Catalog, type CatalogNode, type Mode,
} from '../../supabase/functions/_shared/interview/index.ts'
import {
  findMentions, indexCatalog, resolvePath, suggestService,
} from '../../supabase/functions/_shared/interview/catalog.ts'
import { key, validLabel } from '../../supabase/functions/_shared/interview/text.ts'

const id = (num: number) => 'a1300000-0000-4000-8000-000000000' + String(num).padStart(3, '0')
const index = indexCatalog(seedCatalog)

test('SQL and the local snapshot use the same 369 IDs, aliases, labels, parents and modes', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261220062128_catalog.sql', import.meta.url), 'utf8')
  const seed = /\$seed\$(\[[\s\S]*?\])\$seed\$/.exec(sql)
  assert.ok(seed)
  const rows: [number, number, string, string, string[]?][] = JSON.parse(seed[1]!)
  assert.equal(rows.length, 369)
  const count = (kind: CatalogNode['kind']) => rows.filter(row => index.byId.get(id(row[0]))?.kind === kind).length
  assert.equal(count('ROOT'), 1)
  assert.equal(count('GROUP'), 45)
  assert.equal(count('SERVICE'), 323)
  assert.equal(index.names.size, 827)
  for (const [number, parent, kind, name, aliases = []] of rows) {
    const node = index.byId.get(id(number))
    assert.ok(node)
    assert.equal(node.parentId, parent ? id(parent) : null)
    assert.equal(node.label, name)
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
  assert.equal(pairs, 392)
})

test('future descendants respect ancestor exclusions without hiding sibling services', () => {
  const added: CatalogNode = { id: 'new', parentId: id(5), kind: 'SERVICE', label: 'Krečenje zidova mineralnim bojama', modes: ['ON_SITE'] }
  const future: Catalog = { version: 2, nodes: [...seedCatalog.nodes, added] }
  assert.ok(serviceMatches(future, added.id, id(4), 'ON_SITE'))
  assert.ok(serviceMatches(future, added.id, id(4), 'ON_SITE', [id(6)]))
  assert.equal(serviceMatches(future, added.id, id(4), 'ON_SITE', [id(5)]), false)
  assert.equal(serviceMatches(future, added.id, id(3), 'ON_SITE'), false)
  assert.equal(serviceMatches(future, id(4), added.id, 'ON_SITE'), false)
})

test('case, script, morphology and real aliases resolve without changing the label', () => {
  assert.equal(key('Ђорђе Љубиша Његош Џак ѕидови Ѓорѓи'), 'djordje ljubisa njegos dzak sidovi gorgi')
  assert.equal(key('Čišćenje'), key('Чишћење'))
  for (const text of ['krečenje zidova', 'krečenje', 'КРЕЧЕЊЕ', 'wall painting', 'pleskanje sten', 'lyerje muresh', 'бојадисување ѕидови']) {
    assert.equal(findMentions(index, text)[0]?.node.id, id(5), text)
  }
  assert.deepEqual(findMentions(index, 'Molerske radove, osim gletovanja i krečenja').map(m => [m.node.id, m.negative]),
    [[id(4), false], [id(6), true], [id(5), true]])
  assert.equal(findMentions(index, 'Dekorativno krečenje')[0]?.node.id, id(8))
  assert.equal(findMentions(index, 'Čišćenje i održavanje').length, 0)
})

test('contextual lookup sends only a shortlist and can reuse a completed path by alias', () => {
  const rows = selectCandidates(seedCatalog, 'Treba mi krečenje zidova')
  assert.equal(rows[0]?.id, id(5))
  assert.ok(rows.some(row => row.id === id(4)))
  assert.ok(rows.length <= 28)
  assert.deepEqual(resolvePath(index, id(3), [
    { kind: 'SERVICE', label: 'Molerski radovi' }, { kind: 'SERVICE', label: 'wall painting' },
  ], ['ON_SITE']), { id: id(5), label: 'Krečenje zidova', modes: ['ON_SITE'] })
  const novel = suggestService(index, 'Servis dronova', ['ON_SITE'])
  assert.ok(novel)
  assert.equal(novel.id, null)
  assert.equal(novel.parentId, id(188))
  assert.deepEqual(novel.path, [{ kind: 'SERVICE', label: 'Servis dronova' }])
  assert.equal(resolvePath(index, id(5), [{ kind: 'SERVICE', label: 'Krečenje plafona' }], ['REMOTE']), undefined)
  assert.equal(resolvePath(index, id(3), [{ kind: 'SERVICE', label: 'wall painting' }], ['ON_SITE']), undefined)
  assert.equal(resolvePath(index, id(1), [{ kind: 'SERVICE', label: 'Nešto posebno' }], ['ON_SITE']), undefined)
  assert.equal(resolvePath(index, id(5), [{ kind: 'GROUP', label: 'Nova grupa' }], ['ON_SITE']), undefined)
  for (const label of ['Treba mi pomoć', 'Popravka oružja', 'Ponuda 500 RSD', 'https://example.org', 'Moj broj 0000000', 'Lična terapija']) {
    assert.equal(validLabel(label), false, label)
  }
})
