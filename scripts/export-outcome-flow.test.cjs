'use strict';
// Real Edge handler, client decoder and mounted route/editor/presentation at
// inert network/native boundaries. No provider, Storage or device call.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const { webcrypto } = require('node:crypto');
const { React, RTR, createHarness, mount, nodes, target, press, unmount, deferred } = require('./ux-component-harness.cjs');
const ROOT = path.resolve(__dirname, '..');
const compiled = new Map();
const loaderSource = fs.readFileSync(path.join(__dirname, 'conversation-intent-integration.test.cjs'), 'utf8');
const loaderAst = ts.createSourceFile('fixture.js', loaderSource, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS);
const loaderFunction = loaderAst.statements.find(node => ts.isFunctionDeclaration(node) && node.name.text === 'sourceLoader').getText(loaderAst);
const sourceLoader = new Function('fs', 'path', 'ts', 'assert', 'ROOT', 'compiled', 'require', loaderFunction + '; return sourceLoader;')
  (fs, path, ts, assert, ROOT, compiled, require);
const A = '00000000-0000-4000-8000-000000000701', RECEIPT = '00000000-0000-4000-8000-000000000710';
const NEXT = '00000000-0000-4000-8000-000000000711';
const KEY = 'export_outcome_fixture';
const json = (value, status = 200) => new Response(JSON.stringify(value), { status, headers: { 'Content-Type': 'application/json' } });
const outcome = { receiptId: RECEIPT, kind: 'NOT_READY', code: 'RETRY_REQUIRED' };

function edge(response, latest = RECEIPT) {
  let handler;
  const calls = [], logs = [];
  const env = { SUPABASE_URL: 'https://export-fixture.supabase.co', SUPABASE_SERVICE_ROLE_KEY: 'synthetic.service.signature',
    SUPABASE_ANON_KEY: 'synthetic.anon.signature' };
  sourceLoader({}, {
    Deno: { env: { get: key => env[key] }, serve: value => { handler = value; } }, crypto: webcrypto,
    console: { error: (...args) => logs.push(args), warn: (...args) => logs.push(args), log: (...args) => logs.push(args) },
    fetch: async (input, options = {}) => {
      const url = new URL(input); assert.equal(url.origin, env.SUPABASE_URL);
      const call = { path: url.pathname, args: typeof options.body === 'string' ? JSON.parse(options.body) : null };
      calls.push(call);
      if (call.path === '/auth/v1/user') return json({ id: A, role: 'authenticated' });
      if (call.path.endsWith('/rpc_get_data_export_status')) return json({ hasRequest: true, request: { receiptId: latest } });
      assert.equal(call.path, '/rest/v1/rpc/rpc_claim_data_export', 'No Storage/failure/complete request after a deterministic refusal');
      assert.deepEqual(call.args, { p_receipt_id: RECEIPT, p_account_id: A });
      return json(response);
    },
  })('supabase/functions/uskoci-data-export-worker/index.ts');
  return { calls, logs, run: () => handler(new Request(env.SUPABASE_URL + '/functions/v1/uskoci-data-export-worker', {
    method: 'POST', headers: { Authorization: 'Bearer synthetic.user.signature', 'Content-Type': 'application/json' },
    body: JSON.stringify({ action: 'prepare', receiptId: RECEIPT }),
  })) };
}

test('real export worker keeps an unavailable policy closed without Storage or an automatic retry', async () => {
  const h = edge({ kind: 'NOT_READY', code: 'EXPORT_POLICY_NOT_READY' }), response = await h.run();
  assert.equal(response.status, 200); assert.deepEqual(await response.json(), { receiptId: RECEIPT, kind: 'NOT_READY', code: 'POLICY_NOT_READY' });
  assert.equal(h.calls.length, 3); assert.deepEqual(h.logs, []);
});

test('worker refuses foreign latest receipts and malformed/unknown SQL outcomes without leaking their contents', async () => {
  const foreign = edge({ kind: 'NOT_READY', code: 'EXPORT_SNAPSHOT_TOO_LARGE' }, NEXT);
  assert.deepEqual(await (await foreign.run()).json(), { receiptId: RECEIPT, kind: 'NOT_READY', code: 'NOT_AVAILABLE' });
  assert.equal(foreign.calls.length, 2);
  for (const value of [{ kind: 'NOT_READY', code: 'EXPORT_SNAPSHOT_TOO_LARGE', snapshotText: 'private-fixture' },
    { kind: 'NOT_READY', code: 'private-fixture' }]) {
    const h = edge(value), response = await h.run();
    assert.equal(response.status, 502);
    const body = await response.text(); assert.doesNotMatch(body, /private-fixture|snapshotText/);
    assert.equal(h.calls.length, 3); assert.deepEqual(h.logs, []);
  }
});

function client(reply, change) {
  const session = { user: { id: A }, accountRevision: 1 }, calls = [];
  const load = sourceLoader({
    'expo/fetch': { fetch: () => assert.fail('No download for a terminal preparation outcome') },
    'expo-crypto': { digest: () => assert.fail('No digest without a requested part'), CryptoDigestAlgorithm: { SHA256: 'SHA-256' } },
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      auth: { getSession: async () => ({ data: { session: { user: { id: A }, access_token: 'fixture-session' } }, error: null }) },
      functions: { invoke: async (...args) => { calls.push(args); change?.(session); return { data: reply, error: null }; } },
    }) },
  });
  return { calls, run: () => load('src/data/dataExportDeliveryService.ts').prepareExport(RECEIPT) };
}

test('real client accepts only the exact owned preparation outcome and rejects malformed or retired responses', async () => {
  const valid = client(outcome), result = await valid.run();
  assert.deepEqual(result, { ok: true, podatak: outcome }); assert.equal(valid.calls.length, 1);
  assert.equal(valid.calls[0][0], 'uskoci-data-export-worker');
  for (const value of [{ ...outcome, receiptId: NEXT }, { ...outcome, code: 'EXPORT_SNAPSHOT_TOO_LARGE' },
    { ...outcome, kind: 'READY' }, { ...outcome, snapshotText: 'private-fixture' }]) {
    const result = await client(value).run(); assert.equal(result.ok, false); assert.equal(result.kod, 'DATA_EXPORT_INVALID_RESPONSE');
  }
  assert.equal((await client(outcome, session => { session.accountRevision += 1; }).run()).ok, false);
});

const receipt = (status = 'REQUESTED', patch = {}) => ({ receiptId: RECEIPT, clientRequestId: KEY, status,
  requestedAt: '2026-12-11T20:00:00Z', updatedAt: '2026-12-11T20:00:00Z', completedAt: status === 'FAILED' ? '2026-12-11T20:01:00Z' : null,
  cancelledAt: null, failureCode: status === 'FAILED' ? 'EXPORT_SNAPSHOT_TOO_LARGE' : null, ...patch });
const status = (state = 'REQUESTED', patch = {}) => ({ hasRequest: true, request: receipt(state, patch), fulfillment: null,
  downloadAvailable: false, serverFulfillmentRequired: true, externalDsrChannelReady: false });
const okay = value => ({ ok: true, podatak: value });
async function screen(reads, prepare = async () => okay(outcome), delivery = null) {
  const session = { user: { id: A }, accountRevision: 1 }, calls = { reads: 0, prepares: 0, requests: [], routes: [], downloads: [], saves: [] };
  const close = () => {};
  const host = name => props => React.createElement(name, props, props.children, props.footer);
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]),
      router: { push: value => calls.routes.push(value), canGoBack: () => false, replace() {} } },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => assert.fail('Mounted route uses its existing service boundary') },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ close, ask() {}, sheet: null }) },
    'src/ui/settings/SettingsPresentation.tsx': Object.fromEntries(['SettingsAction', 'SettingsGroup', 'SettingsScreen', 'SettingsText'].map(name => [name, host(name)])),
    'src/ui/system/StateView.tsx': { StateView: host('StateView') },
    'src/ui/system/StatusChip.tsx': { STATUS_TONES: { neutral: {}, green: {}, grey: {} }, StatusMark: host('StatusMark') },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: host('QuietReadState') },
    'src/lib/dataExportFile.ts': { saveDataExportFile: async options => {
      assert.ok(delivery, 'No file from a failed receipt'); calls.saves.push(options); return delivery.save(options);
    } },
    'src/lib/idempotencija.ts': { noviZahtevId: () => 'new_explicit_export_fixture' },
    'src/data/dataExportClientService.ts': { dataExportClientService: {
      readStatus: async () => { const index = calls.reads++; assert.ok(index < reads.length, 'No unsolicited polling'); return typeof reads[index] === 'function' ? reads[index]() : reads[index]; },
      prepareExport: async id => { assert.equal(id, RECEIPT); calls.prepares++; return prepare(); },
      requestExport: async key => { calls.requests.push(key); return okay(receipt('REQUESTED', { receiptId: NEXT, clientRequestId: key })); },
      downloadExport: async (descriptor, signal) => {
        assert.ok(delivery, 'No download from a failed receipt'); calls.downloads.push({ descriptor, signal });
        return okay({ ...descriptor, readPart: async () => { throw new Error('Test adapter does not fetch parts'); } });
      },
    } },
  });
  const r = await mount(h.load('src/app/(app)/profil/izvoz.tsx').default, {});
  return { r, calls, session };
}
const buttons = (r, label) => nodes(r, n => n.type === 'SettingsAction' && n.props.label === label);
const text = r => {
  const read = node => Array.isArray(node) ? node.map(read).join(' ') : typeof node === 'string' ? node
    : node ? [node.props?.accessibilityLabel, read(node.children)].filter(Boolean).join(' ') : '';
  return read(r.toJSON());
};

test('mounted export reconciles retry uncertainty to a terminal receipt and requires an explicit new request', async () => {
  const h = await screen([okay(status()), okay(status('FAILED')), okay(status('REQUESTED', { receiptId: NEXT, clientRequestId: 'new_explicit_export_fixture' }))]);
  try {
    await press(target(h.r, 'Pripremite kopiju'));
    assert.equal(h.calls.reads, 2); assert.equal(h.calls.prepares, 1); assert.deepEqual(h.calls.requests, []);
    assert.equal(buttons(h.r, 'Pripremite kopiju').length, 0);
    assert.equal(buttons(h.r, 'Otvorite privatnu podršku').length, 1);
    assert.match(text(h.r), /Priprema nije završena/g);
    assert.doesNotMatch(text(h.r), /Priprema još nije pokrenuta|Dostupno kada kopija bude spremna/);
    await press(target(h.r, 'Zatražite novu kopiju'));
    assert.deepEqual(h.calls.requests, ['new_explicit_export_fixture']); assert.equal(h.calls.prepares, 1);
    assert.equal(buttons(h.r, 'Pripremite kopiju').length, 1);
  } finally { await unmount(h.r); }
});

test('a terminal receipt survives remount and opens existing private support without sending another export', async () => {
  const h = await screen([okay(status('FAILED'))]);
  try {
    assert.equal(buttons(h.r, 'Pripremite kopiju').length, 0);
    assert.match(text(h.r), /Priprema nije završena/g);
    await press(target(h.r, 'Otvorite privatnu podršku'));
    assert.deepEqual(h.calls.routes, [{ pathname: '/podrska/novi', params: { topic: 'PRIVACY_RIGHTS' } }]);
    assert.equal(h.calls.prepares, 0); assert.deepEqual(h.calls.requests, []);
  } finally { await unmount(h.r); }
});

test('a lost readback requires refresh and never fabricates FAILED or repeats the preparation', async () => {
  const h = await screen([okay(status()), { ok: false, kod: 'NETWORK_ERROR', poruka: 'Proverite vezu i osvežite stanje.' }, okay(status('FAILED'))]);
  try {
    await press(target(h.r, 'Pripremite kopiju'));
    assert.equal(h.calls.reads, 2); assert.equal(h.calls.prepares, 1);
    assert.equal(buttons(h.r, 'Pripremite kopiju').length, 0); assert.equal(buttons(h.r, 'Zatražite novu kopiju').length, 0);
    assert.doesNotMatch(text(h.r), /Priprema nije završena/g);
    const retry = nodes(h.r, n => n.type === 'StateView')[0].props.primary;
    assert.equal(retry.label, 'Osvežite stanje'); assert.equal(retry.disabled, false);
    await RTR.act(async () => { retry.onPress(); });
    assert.equal(h.calls.reads, 3); assert.equal(h.calls.prepares, 1); assert.deepEqual(h.calls.requests, []);
    assert.equal(buttons(h.r, 'Otvorite privatnu podršku').length, 1);
  } finally { await unmount(h.r); }
});

test('authoritative READY after an unknown worker completion replaces the earlier retry warning', async () => {
  const ready = { ...status('READY', { completedAt: '2026-12-11T20:01:00Z' }), downloadAvailable: true,
    fulfillment: { artifactGeneration: NEXT, artifactAvailable: true, byteLength: 128,
      artifactExpiresAt: new Date(Date.now() + 60000).toISOString(), sha256: 'a'.repeat(64), md5: 'b'.repeat(32) } };
  const h = await screen([okay(status()), okay(ready)], async () => okay({ ...outcome, code: 'RETRY_REQUIRED' }));
  try {
    await press(target(h.r, 'Pripremite kopiju'));
    assert.equal(h.calls.reads, 2); assert.equal(h.calls.prepares, 1); assert.deepEqual(h.calls.requests, []);
    assert.equal(buttons(h.r, 'Preuzmite i sačuvajte').length, 1);
    assert.equal(buttons(h.r, 'Pripremite kopiju').length, 0);
    assert.doesNotMatch(text(h.r), /Priprema nije završena|pokušajte ponovo|dodatna priprema/);
  } finally { await unmount(h.r); }
});

test('readback of a newer receipt cannot inherit the previous refusal; retired owners cannot consume the outcome', async () => {
  const h = await screen([okay(status()), okay(status('REQUESTED', { receiptId: NEXT, clientRequestId: 'other_explicit_key' }))]);
  try {
    await press(target(h.r, 'Pripremite kopiju'));
    assert.equal(buttons(h.r, 'Otvorite privatnu podršku').length, 0);
    assert.doesNotMatch(text(h.r), /Priprema nije završena/g);
    assert.equal(buttons(h.r, 'Pripremite kopiju').length, 1);
  } finally { await unmount(h.r); }
  const pending = deferred(), retired = await screen([okay(status())], () => pending.promise);
  await press(target(retired.r, 'Pripremite kopiju'));
  await unmount(retired.r);
  await RTR.act(async () => { pending.resolve(okay(outcome)); });
  assert.equal(retired.calls.reads, 1); assert.equal(retired.calls.prepares, 1); assert.deepEqual(retired.calls.requests, []);
});

test('mounted browser download retains its issued URL window instead of aborting the successful adapter signal',async()=>{
 const ready={...status('READY',{completedAt:'2026-12-11T20:01:00Z'}),downloadAvailable:true,
  fulfillment:{artifactGeneration:NEXT,artifactAvailable:true,byteLength:128,artifactExpiresAt:new Date(Date.now()+60000).toISOString(),sha256:'a'.repeat(64),md5:'b'.repeat(32)}};
 const h=await screen([okay(ready)],undefined,{save:async()=>({status:'DOWNLOAD_STARTED',fileName:'fixture.json'})});
 try{
  await press(target(h.r,'Preuzmite i sačuvajte'));
  assert.equal(h.calls.downloads.length,1);assert.equal(h.calls.saves.length,1);
  assert.deepEqual(h.calls.downloads[0].descriptor,{receiptId:RECEIPT,...ready.fulfillment});
  assert.equal(h.calls.downloads[0].signal,h.calls.saves[0].signal);assert.equal(h.calls.saves[0].signal.aborted,false);
  assert.match(text(h.r),/Preuzimanje je počelo u pregledaču/);assert.doesNotMatch(text(h.r),/Kopija je sačuvana u izabranoj fascikli/);
  assert.equal(h.calls.reads,1);assert.equal(h.calls.prepares,0);assert.deepEqual(h.calls.requests,[]);
 }finally{await unmount(h.r);}
});

test('a failed or uncertain part save requires an explicit server readback before another download',async()=>{
 for(const code of ['DOWNLOAD_FAILED','CLEANUP_FAILED']){
  const ready={...status('READY',{completedAt:'2026-12-11T20:01:00Z'}),downloadAvailable:true,
   fulfillment:{artifactGeneration:NEXT,artifactAvailable:true,byteLength:128,artifactExpiresAt:new Date(Date.now()+60000).toISOString(),sha256:'a'.repeat(64),md5:'b'.repeat(32)}};
  const h=await screen([okay(ready),okay(status('REVOKED'))],undefined,{save:async()=>({status:'FAILED',code})});
  try{
   await press(target(h.r,'Preuzmite i sačuvajte'));
   assert.equal(h.calls.saves[0].signal.aborted,true);assert.equal(buttons(h.r,'Preuzmite i sačuvajte').length,0);
   assert.equal(h.calls.reads,1);assert.equal(h.calls.downloads.length,1);
   const failure=nodes(h.r,n=>n.type==='StateView')[0];assert.equal(failure.props.title,'Proverite stanje izvoza');
   const retry=failure.props.primary;
   assert.equal(retry.label,'Osvežite stanje');await RTR.act(async()=>{retry.onPress();});
   assert.equal(h.calls.reads,2);assert.equal(h.calls.downloads.length,1);assert.equal(buttons(h.r,'Preuzmite i sačuvajte').length,0);
  }finally{await unmount(h.r);}
 }
});
