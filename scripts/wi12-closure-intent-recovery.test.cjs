'use strict';
// WI-12 / F-345: a damaged local closure record must not lock the device out of starting or following account closure.
// Only an unreadable record is dropped; a valid record is kept exactly and still blocks a different intent.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = id(1), B = id(2);
const key = a => 'uskoci.closure.intent.v1.' + a;

function journal(initial = {}) {
  const disk = new Map(Object.entries(initial));
  const storage = { getItem: async k => disk.has(k) ? disk.get(k) : null, setItem: async (k, v) => { disk.set(k, v); }, removeItem: async k => { disk.delete(k); } };
  const h = createHarness({ '@react-native-async-storage/async-storage': { default: storage, __esModule: true },
    'src/store/sesija.ts': { sesijaSada: () => ({}) }, 'src/data/supabaseClient.ts': { supabaseKlijent: {} } });
  return { disk, j: h.load('src/ui/closure/closureIntent.ts').closureIntentJournal };
}
const prepare = (a = A, n = 3) => ({ kind: 'PREPARE', accountId: a, clientRequestId: id(50 + n), expectedRevision: n });
const start = () => ({ kind: 'START', accountId: A, clientRequestId: id(60), expectedRevision: 2, requestId: id(61), policySha256: 'a'.repeat(64) });

test('damaged records are dropped and the device continues from the server state', async () => {
  for (const raw of ['{not json', 'null', '[]', JSON.stringify({ ...prepare(), accountId: B }), JSON.stringify({ ...prepare(), extra: 1 }),
    JSON.stringify({ ...start(), policySha256: 'x' }), JSON.stringify({ ...prepare(), expectedRevision: -1 }), JSON.stringify({ kind: 'OTHER' })]) {
    const { disk, j } = journal({ [key(A)]: raw });
    assert.equal(await j.load(A), null, raw);
    assert.equal(disk.has(key(A)), false, 'unreadable record removed: ' + raw);
  }
});

test('a new intent can be saved over a damaged record; clear over a damaged record does not throw', async () => {
  const { disk, j } = journal({ [key(A)]: '{broken' });
  await j.save(prepare()); assert.deepEqual(JSON.parse(disk.get(key(A))), prepare());
  const other = journal({ [key(A)]: '{broken' });
  await other.j.clear(A, id(99)); assert.equal(other.disk.has(key(A)), false);
});

test('valid records are preserved exactly and still block a different intent; other accounts are untouched', async () => {
  for (const intent of [prepare(), start()]) {
    const raw = JSON.stringify(intent);
    const { disk, j } = journal({ [key(A)]: raw, [key(B)]: '{broken' });
    assert.deepEqual(await j.load(A), intent); assert.equal(disk.get(key(A)), raw);
    await assert.rejects(j.save(prepare(A, 9)), /CLOSURE_UNRESOLVED_INTENT/);
    await j.save(intent); assert.equal(disk.get(key(A)), raw, 'same intent re-save is idempotent');
    await j.clear(A, id(99)); assert.equal(disk.get(key(A)), raw, 'clear with another key keeps it');
    assert.equal(disk.get(key(B)), '{broken', 'only the account read is touched');
    await j.clear(A, intent.clientRequestId); assert.equal(disk.has(key(A)), false);
  }
});

test('an invalid account id is still refused, not silently accepted', async () => {
  const { j } = journal();
  await assert.rejects(j.load('not-a-uuid'), /CLOSURE_LOCAL_STATE_INVALID/);
});
