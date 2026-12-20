import assert from 'node:assert/strict'
import test from 'node:test'
import { PartialExport, writeExport, type ExportPage } from '../../src/account/archive.ts'

function fixture(pages: ExportPage[]) {
  let data = ''
  let opens = 0
  let closes = 0
  let removals = 0
  const cursors: (number | undefined)[] = []
  const job = new AbortController()
  const output = {
    write: async (bytes: Uint8Array) => { data += new TextDecoder().decode(bytes) },
    close: () => { closes++ },
    remove: () => { removals++; data = '' },
  }
  const args = {
    signal: job.signal,
    page: async (cursor?: number) => {
      cursors.push(cursor)
      const page = pages.shift()
      if (!page) throw new Error('MISSING_PAGE')
      return page
    },
    create: () => { opens++; return output },
  }
  return {
    args, output, job,
    result: () => ({ data, opens, closes, removals, cursors }),
  }
}

const row = { kind: 'PROFILE', data: { name: 'Жељка “Џ”', note: 'Vrednost\nsa "znacima" \\ i 🌍' } }
const empty: ExportPage = { rows: [], next: null }

test('pages are valid UTF-8 JSON, without internal metadata or dangling separators', async () => {
  const item = { ...row, internal: 'skriveno' }
  const later = { kind: 'OTHER', data: null }
  const fixture1 = fixture([{ rows: [item], next: 1 }, { rows: [], next: 2 }, { rows: [later], next: 3 }, empty])
  assert.equal(await writeExport(fixture1.args), 2)
  assert.deepEqual(fixture1.result(), {
    data: JSON.stringify({ rows: [row, later] }), opens: 1, closes: 1, removals: 0, cursors: [undefined, 1, 2, 3],
  })
  const fixture2 = fixture([empty])
  assert.equal(await writeExport(fixture2.args), 0)
  assert.deepEqual(JSON.parse(fixture2.result().data), { rows: [] })
})

test('invalid initial rows and cancellation before reading never create a file', async () => {
  for (const page of [{ rows: [{ kind: '', data: 0 }], next: null }, { rows: [], next: -1 }, { rows: [], next: 0 }]) {
    const sample = fixture([page])
    await assert.rejects(writeExport(sample.args))
    assert.equal(sample.result().opens, 0)
  }
  const cancelled = fixture([empty])
  cancelled.job.abort()
  await assert.rejects(writeExport(cancelled.args))
  assert.deepEqual(cancelled.result().cursors, [])
})

test('repeated cursor, failed network and cancellation during a write close and remove partial output', async () => {
  for (const failure of ['cursor', 'connection', 'cancel', 'write']) {
    const sample = fixture([{ rows: [row], next: 3 }, ...(failure === 'cursor' ? [{ rows: [], next: 3 }] : [])])
    if (failure === 'cancel') sample.output.write = async () => sample.job.abort()
    if (failure === 'write') sample.output.write = async () => { throw new Error('DISK_FULL') }
    await assert.rejects(writeExport(sample.args))
    const result = sample.result()
    assert.equal(result.data, '')
    assert.equal(result.closes, 1)
    assert.equal(result.removals, 1)
    assert.equal(result.cursors.length, failure === 'cursor' || failure === 'connection' ? 2 : 1)
  }
})

test('permission loss during cleanup is distinguishable from an ordinary cancelled export', async () => {
  const sample = fixture([{ rows: [row], next: 1 }])
  sample.output.remove = () => { throw new Error('PERMISSION_LOST') }
  await assert.rejects(writeExport(sample.args), PartialExport)
})
