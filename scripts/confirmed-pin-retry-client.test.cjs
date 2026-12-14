'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const { createHarness, deferred } = require('./ux-component-harness.cjs');
const CID = '11111111-2222-4333-8444-555555555555', REVISION = 'a'.repeat(64);
const MID = '22222222-3333-4444-8555-666666666666';
function fixture() {
  const values = new Map(), requests = [];
  let session = { user: { id: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee' }, accountRevision: 1 };
  let count = 0, wait = null, ack = false, storageFails = false, readWait = null;
  const storage = { getItem: async key => { if (readWait) await readWait.promise; return values.get(key) ?? null; },
    setItem: async (key, value) => { if (storageFails) throw new Error('storage failed'); values.set(key, value); },
    removeItem: async key => values.delete(key) };
  const load = () => createHarness({
    'src/data/appStorage.ts': { default: storage, __esModule: true },
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => `cccccccc-dddd-4eee-8fff-${String(++count).padStart(12, '0')}` },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ functions: { invoke: async (_name, options) => {
      requests.push(options.body); if (wait) await wait.promise;
      return ack ? { error: null, data: { state: 'DONE', authoritative: true, assistantMessageId: MID } }
        : { error: new Error('transport unknown'), data: null };
    } } }) },
  }).load('src/data/confirmedPinEventClient.ts').confirmSavedPin;
  return { values, requests, load, count: () => count, hold: () => (wait = deferred()),
    holdRead: () => (readWait = deferred()), switchAccount: () => { session = { ...session, accountRevision: 2 }; },
    acknowledge: () => { ack = true; wait = null; }, failStorage: () => { storageFails = true; } };
}

test('a retry intent survives lost transport and reload; refresh retains its ID, success clears it', async () => {
  const h = fixture(), first = h.load();
  await first(CID, REVISION);
  assert.equal(h.requests[0].clientRequestId, undefined);
  await first(CID, REVISION, { retry: true });
  const id = h.requests[1].clientRequestId;
  assert.equal(h.count(), 1); assert.equal(h.values.size, 1);
  const reloaded = h.load();
  await reloaded(CID, REVISION);
  assert.equal(h.requests[2].clientRequestId, id); assert.equal(h.count(), 1);
  assert.deepEqual(JSON.parse([...h.values.values()][0]), { revision: REVISION, clientRequestId: id }, 'only opaque identity is persisted');
  h.acknowledge();
  assert.equal((await reloaded(CID, REVISION)).ok, true);
  assert.equal(h.requests[3].clientRequestId, id); assert.equal(h.values.size, 0);
});

test('concurrent retry taps share one persisted ID and one dispatch', async () => {
  const h = fixture(), run = h.load(), gate = h.hold();
  const first = run(CID, REVISION, { retry: true }), second = run(CID, REVISION, { retry: true });
  for (let n = 0; n < 30 && !h.requests.length; n++) await new Promise(setImmediate);
  assert.equal(h.count(), 1); assert.equal(h.requests.length, 1);
  gate.resolve(); await Promise.all([first, second]);
  await run(CID, REVISION);
  assert.equal(h.requests[0].clientRequestId, h.requests[1].clientRequestId);
});

test('retry does not dispatch before durable intent or after account ownership changes', async () => {
  const broken = fixture(); broken.failStorage();
  assert.equal((await broken.load()(CID, REVISION, { retry: true })).ok, false);
  assert.equal(broken.requests.length, 0);
  const changed = fixture(), gate = changed.holdRead();
  const outcome = changed.load()(CID, REVISION, { retry: true });
  changed.switchAccount(); gate.resolve();
  assert.equal((await outcome).ok, false); assert.equal(changed.requests.length, 0); assert.equal(changed.count(), 0);
});

test('a corrupt opaque local intent can be replaced only by explicit retry', async () => {
  const h = fixture(), run = h.load();
  const key = `uskoci.ai.pin.intent.v1.aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee:${CID}`;
  h.values.set(key, 'broken JSON');
  assert.equal((await run(CID, REVISION)).ok, false); assert.equal(h.requests.length, 0);
  await run(CID, REVISION, { retry: true });
  assert.equal(h.requests.length, 1); assert.equal(h.count(), 1);
  assert.equal(JSON.parse(h.values.get(key)).clientRequestId, h.requests[0].clientRequestId);
});
