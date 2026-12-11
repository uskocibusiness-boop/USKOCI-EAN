'use strict';
// WI-36 / FA-057: concurrent reads of one photo in one exact context share one network read.
// Real mediaClientService + serverReceipt; only the binary transport and session are substitutes.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, deferred } = require('./ux-component-harness.cjs');
const id = n => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const ASSET = id(10), NEED = id(11), AGREEMENT = id(12), MESSAGE = id(13);
const tick = () => new Promise(resolve => setImmediate(resolve));

function harness(onDispatch = () => {}) {
  const session = { user: { id: id(1) }, accountRevision: 1 }, reads = [];
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw new Error('NO_RPC_IN_THIS_TEST'); } },
    'src/data/mediaBinaryRead.ts': { readMediaBinary: input => {
      const gate = deferred(); reads.push({ input, gate });
      onDispatch(input);
      return gate.promise.then(outcome => outcome === 'fail' ? { data: null, error: { message: 'MEDIA_NOT_FOUND' } }
        : { data: { bytes: new Uint8Array([255, 216, reads.length]).buffer, contentType: 'image/jpeg' }, error: null });
    } },
  });
  const service = h.load('src/data/mediaClientService.ts').mediaClientService;
  return { session, reads, read: (context, signal) => service.readMedia(ASSET, context, signal ? { signal } : {}) };
}

test('N concurrent views of the same photo make one network read and all receive it', async () => {
  for (const context of [{ needId: NEED }, { agreementId: AGREEMENT, messageId: MESSAGE }]) {
    const h = harness();
    const pending = Array.from({ length: 5 }, () => h.read(context, new AbortController().signal));
    await tick(); assert.equal(h.reads.length, 1);
    h.reads[0].gate.resolve('ok');
    const results = await Promise.all(pending);
    for (const result of results) { assert.equal(result.ok, true); assert.equal(result.podatak.assetId, ASSET); }
    assert.equal(new Set(results.map(r => r.podatak.bytes)).size, 1, 'one transfer, shared read-only bytes');
    const again = h.read(context); await tick();
    assert.equal(h.reads.length, 2, 'nothing is retained after the read settles'); h.reads[1].gate.resolve('ok'); await again;
  }
});

test('a viewer cancelled during synchronous transport dispatch leaves no owner or reusable flight', async () => {
  const first = new AbortController();
  const h = harness(() => first.abort());
  const abandoned = h.read({ needId: NEED }, first.signal);
  try {
    assert.equal(h.reads.length, 1);
    assert.equal(h.reads[0].input.signal.aborted, true, 'the shared network read loses its last subscriber');
    assert.equal((await abandoned).kod, 'MEDIA_UNAVAILABLE');
    const next = h.read({ needId: NEED });
    assert.equal(h.reads.length, 2, 'a later viewer must start a new read');
    h.reads[1].gate.resolve('ok');
    assert.equal((await next).ok, true);
  } finally {
    for (const read of h.reads) read.gate.resolve('ok');
    await abandoned;
  }
});

test('another context, account or revision never joins a read', async () => {
  const h = harness();
  const a = h.read({ needId: NEED }), b = h.read({ agreementId: AGREEMENT }), c = h.read({ agreementId: AGREEMENT, messageId: MESSAGE });
  await tick(); assert.equal(h.reads.length, 3);
  h.session.accountRevision = 2;
  const d = h.read({ needId: NEED }); await tick();
  assert.equal(h.reads.length, 4, 'a new account revision starts its own read');
  assert.equal(h.reads[3].input.account.accountRevision, 2);
  for (const r of h.reads) r.gate.resolve('ok');
  const [ra, , , rd] = await Promise.all([a, b, c, d]);
  assert.equal(ra.ok, false); assert.equal(ra.kod, 'AUTH_ACCOUNT_CHANGED', 'the old revision read is not handed over');
  assert.equal(rd.ok, true);
});

test('one viewer leaving keeps the shared read; the last viewer leaving cancels it', async () => {
  const h = harness();
  const first = new AbortController(), second = new AbortController();
  const a = h.read({ needId: NEED }, first.signal), b = h.read({ needId: NEED }, second.signal);
  await tick(); assert.equal(h.reads.length, 1);
  first.abort();
  const left = await a; assert.equal(left.ok, false); assert.equal(left.kod, 'MEDIA_UNAVAILABLE');
  assert.equal(h.reads[0].input.signal.aborted, false, 'the remaining viewer still owns the read');
  h.reads[0].gate.resolve('ok'); assert.equal((await b).ok, true);

  const third = new AbortController(), fourth = new AbortController();
  const c = h.read({ needId: NEED }, third.signal), d = h.read({ needId: NEED }, fourth.signal);
  await tick(); assert.equal(h.reads.length, 2);
  third.abort(); fourth.abort();
  assert.equal((await c).kod, 'MEDIA_UNAVAILABLE'); assert.equal((await d).kod, 'MEDIA_UNAVAILABLE');
  assert.equal(h.reads[1].input.signal.aborted, true, 'no viewer left: the network read is cancelled');
  const e = h.read({ needId: NEED }); await tick();
  assert.equal(h.reads.length, 3, 'a new viewer after cancellation starts a fresh read');
  h.reads[2].gate.resolve('ok'); assert.equal((await e).ok, true);
  h.reads[1].gate.resolve('ok');
});

test('a shared failure reaches every viewer and the retry reads again', async () => {
  const h = harness();
  const a = h.read({ needId: NEED }), b = h.read({ needId: NEED });
  await tick(); h.reads[0].gate.resolve('fail');
  for (const r of await Promise.all([a, b])) { assert.equal(r.ok, false); assert.equal(r.kod, 'MEDIA_NOT_FOUND'); }
  const retry = h.read({ needId: NEED }); await tick();
  assert.equal(h.reads.length, 2); h.reads[1].gate.resolve('ok'); assert.equal((await retry).ok, true);
});
