'use strict';
// Provisional assistant text: incremental JSON-string extraction, the display gate,
// the client decoder and both actual Edge handlers. Only HTTP is substituted; no
// provider, SQL mutation, account or paid call is used.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
const id = number => `00000000-0000-4000-8000-${String(number).padStart(12, '0')}`;
const ACCOUNT = id(1), CONVERSATION = id(2), REQUEST = id(3), TURN = id(4), ATTEMPT = id(5);

function sourceLoader(overrides, globals = {}) {
  const modules = new Map();
  function load(relative) {
    if (Object.hasOwn(overrides, relative)) return overrides[relative];
    const resolved = ['', '.ts', '.tsx', '.js', '.mjs'].map(ext => path.resolve(ROOT, relative + ext))
      .find(file => fs.existsSync(file) && fs.statSync(file).isFile());
    assert.ok(resolved, 'Actual source module must exist: ' + relative);
    relative = path.relative(ROOT, resolved).replaceAll(path.sep, '/');
    if (Object.hasOwn(overrides, relative)) return overrides[relative];
    if (modules.has(relative)) return modules.get(relative).exports;
    const result = ts.transpileModule(fs.readFileSync(resolved, 'utf8'), {
      fileName: resolved.endsWith('.mjs') ? resolved + '.ts' : resolved,
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } });
    const mod = { exports: {} }; modules.set(relative, mod);
    const localRequire = name => name.startsWith('.')
      ? load(path.relative(ROOT, path.resolve(path.dirname(resolved), name)).replaceAll(path.sep, '/'))
      : Object.hasOwn(overrides, name) ? overrides[name] : require(name);
    new Function('require', 'module', 'exports', ...Object.keys(globals), result.outputText)
      (localRequire, mod, mod.exports, ...Object.values(globals));
    return mod.exports;
  }
  return load;
}
const helper = sourceLoader({})('supabase/functions/_shared/assistantMessageStream.ts');

function splitEverywhere(text, run) {
  for (let size = 1; size <= 7; size++) {
    const chunks = [];
    for (let i = 0; i < text.length; i += size) chunks.push(text.slice(i, i + size));
    run(chunks, size);
  }
}

test('extractor equals JSON.parse for escapes, \\uXXXX, surrogate pairs and any chunking', () => {
  const messages = ['Dobar dan! Kada Vam odgovara?', 'Navodnici "unutra", kosa crta \\ i / i\ttab\nred.',
    'Emoji 🧑🏽‍🚀 i 👨‍👩‍👧‍👦, ćirilica Добар дан, kombinovano č.', ''];
  for (const message of messages) {
    const bodies = [
      JSON.stringify({ assistantMessage: message, safety: 'ALLOW', facts: [] }),
      // Not first, with decoy keys/strings and nested assistantMessage that must be ignored.
      JSON.stringify({ dialogue: { assistantMessage: 'nested decoy', note: '{"assistantMessage":"x"}' }, list: ['a', '}{'], assistantMessage: message, after: 'ignored' }),
      // Escape every non-ASCII unit as \uXXXX, including surrogate halves.
      JSON.stringify({ assistantMessage: message }).replace(/[\u007f-\uffff]/g, c => '\\u' + c.charCodeAt(0).toString(16).padStart(4, '0')),
    ];
    for (const body of bodies) splitEverywhere(body, chunks => {
      const extractor = helper.createAssistantMessageExtractor();
      let decoded = '';
      for (const chunk of chunks) {
        const delta = extractor.push(chunk);
        if (delta) assert.ok(!/[\ud800-\udbff]$/.test(delta), 'a delta never ends inside a surrogate pair');
        decoded += delta;
      }
      assert.equal(decoded, JSON.parse(body).assistantMessage);
      assert.equal(extractor.complete(), true, 'stops at the closing quote');
      assert.equal(extractor.push('"more"}'), '', 'nothing after the closing quote is returned');
    });
  }
});

test('extractor rejects malformed or oversized assistant text instead of guessing', () => {
  for (const body of ['{"assistantMessage":"a\\x"}', '{"assistantMessage":"a\\u12g4"}', '{"assistantMessage":"a\u0001"}',
    '{"assistantMessage":"\\u0001"}', '}']) {
    assert.throws(() => helper.createAssistantMessageExtractor().push(body), /AI_STREAM_INVALID/);
  }
  assert.throws(() => helper.createAssistantMessageExtractor().push(JSON.stringify({ assistantMessage: 'a'.repeat(1201) })), /AI_STREAM_INVALID/);
});

function gated(text, chunkSize = 1, said = '') {
  const gate = helper.createProvisionalTextGate(undefined, said);
  let shown = '';
  for (let i = 0; i < text.length; i += chunkSize) shown += gate.push(text.slice(i, i + chunkSize));
  return { shown, closed: gate.closed() };
}

test('gate releases only complete words, a prefix of the eventual message, without splitting graphemes', () => {
  const text = 'Razumem, treba Vam pomoć 🧑🏽‍🚀 oko selidbe u 15 časova sutra ujutru. Da li ima lifta?';
  for (const size of [1, 2, 3, 5, 11]) {
    const { shown, closed } = gated(text, size, 'Selidba u 15 časova.');
    assert.equal(closed, false);
    assert.ok(text.startsWith(shown) && shown.length > 20, JSON.stringify(shown));
    assert.ok(/\s$/.test(shown), 'only whitespace-terminated words are released');
  }
});

test('gate suppresses money, house numbers, street numbers and completion claims, even across chunks', () => {
  const sensitive = [
    ['Zabeležio sam budžet od 3 000 RSD za ceo posao. Da li', '3'],
    ['U redu, 50 € je okvirni iznos za ovaj posao danas.', '50'],
    ['Okvirno 2500 dinara po satu, da li Vam odgovara to?', '2500'],
    ['Cena od 1500 za ceo posao je zabeležena u nacrtu sada.', '1500'],
    ['Dolazim na Takovska 12 sutra ujutru, da li je to tačno?', '12'],
    ['Adresa je ulica Njegoševa broj 5 u centru grada danas.', '5'],
    ['Адреса је Булевар ослобођења 5а у центру, да ли тако?', '5'],
    ['Super, zadatak je objavljen i radnici ga vide odmah sada.', 'objavljen'],
    ['To je oko tri hiljade dinara za ceo posao, da li može?', 'hiljade'],
  ];
  for (const [text, forbidden] of sensitive) for (const size of [1, 4, 9]) {
    const { shown, closed } = gated(text, size);
    assert.equal(closed, true, text);
    assert.ok(!shown.includes(forbidden), `${JSON.stringify(shown)} must not include ${forbidden}`);
    assert.ok(text.startsWith(shown));
  }
  // Times and quantities are not addresses: they are shown once their context is complete.
  const safe = gated('Može sutra u 15 časova, za 2 osobe i oko 3 sata rada ukupno. ', 1, 'Sutra u 15 časova, 2 osobe, 3 sata rada.');
  assert.equal(safe.closed, false);
  assert.ok(safe.shown.includes('15 časova') && safe.shown.includes('3 sata'), safe.shown);
});

test('Gemini SSE adapter emits incremental assistant deltas that equal the final message', async () => {
  const message = 'Važi 🧑🏽‍🚀, pitam samo neophodno: \"kada\" Vam odgovara?';
  const body = JSON.stringify({ assistantMessage: message, safety: 'ALLOW', facts: [] });
  const pieces = []; for (let i = 0; i < body.length; i += 3) pieces.push(body.slice(i, i + 3));
  const events = pieces.map((text, index) => 'data: ' + JSON.stringify({ candidates: [{ content: { parts: [{ text }] },
    ...(index === pieces.length - 1 ? { finishReason: 'STOP' } : {}) }],
    ...(index === pieces.length - 1 ? { usageMetadata: { promptTokenCount: 10, candidatesTokenCount: 5, totalTokenCount: 15 } } : {}) }) + '\n\n').join('');
  const fetchMock = async () => new Response(events, { headers: { 'content-type': 'text/event-stream' } });
  const { streamGeminiTask } = sourceLoader({}, { fetch: fetchMock })('supabase/functions/_shared/geminiTaskStream.ts');
  const deltas = []; let completionCount = 0, atCompletion = '';
  const raw = await streamGeminiTask({ url: 'https://generativelanguage.googleapis.com/x', key: 'k',
    body: JSON.stringify({ contents: [], generationConfig: {} }), onText: delta => deltas.push(delta),
    onTextComplete: () => { completionCount++; atCompletion = deltas.join(''); } });
  assert.equal(raw, body);
  assert.ok(deltas.length > 5, 'text arrives incrementally, not once at the end');
  assert.equal(deltas.join(''), message);
  assert.equal(completionCount, 1); assert.equal(atCompletion, message);
});

// ---- client decoder -------------------------------------------------------
const clientLoad = sourceLoader({ 'expo/fetch': { fetch() { throw Error('NO_NETWORK'); } },
  'src/store/sesija.ts': { sesijaSada: () => null },
  'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw Error('NO_SDK'); } } });
const { createAiTurnStreamDecoder } = clientLoad('src/data/aiNeedTurnStream.ts');
const ev = (sequence, kind, extra = {}, ids = {}) => ({ conversationId: CONVERSATION, clientRequestId: REQUEST,
  turnId: TURN, attemptId: ATTEMPT, sequence, kind, ...ids, ...extra });
const needTurn = (patch = {}) => ({ conversationId: CONVERSATION, clientRequestId: REQUEST, state: 'SUCCEEDED', turnId: TURN,
  retryAllowed: false, receipt: { userMessageId: id(6), assistantMessageId: id(7), proposedCount: 0, safety: 'ALLOW',
    schemaVersion: 'NEED_FACT_V2', authoritative: true }, ...patch });
function decoder() {
  const texts = [];
  const d = createAiTurnStreamDecoder({ conversationId: CONVERSATION, clientRequestId: REQUEST, current: () => true, onText: t => texts.push(t) });
  return { d, texts };
}

test('client accepts provisional deltas and old server shapes, then the final receipt', () => {
  const a = decoder();
  a.d.accept(ev(1, 'accepted')); a.d.accept(ev(2, 'text_delta', { text: 'Dobar ', provisional: true }));
  a.d.accept(ev(3, 'text_delta', { text: 'dan ', provisional: true })); a.d.accept(ev(4, 'final', { turn: needTurn() }));
  assert.deepEqual(a.texts, ['Dobar ', 'dan ']); assert.deepEqual(a.d.result(), needTurn());
  const old = decoder();
  old.d.accept(ev(1, 'accepted')); old.d.accept(ev(2, 'text_delta', { text: 'Potvrđen odgovor.' })); old.d.accept(ev(3, 'final', { turn: needTurn() }));
  assert.deepEqual(old.texts, ['Potvrđen odgovor.']);
});

test('client rejects ambiguous provisional markers, mixed text kinds and an older attempt', () => {
  for (const extra of [{ text: 'a', provisional: false }, { text: 'a', provisional: 'yes' }, { text: 'a', provisional: true, extra: 1 }]) {
    const c = decoder(); c.d.accept(ev(1, 'accepted'));
    assert.throws(() => c.d.accept(ev(2, 'text_delta', extra)), /AI_STREAM_INVALID/);
  }
  const mixed = decoder(); mixed.d.accept(ev(1, 'accepted')); mixed.d.accept(ev(2, 'text_delta', { text: 'a ', provisional: true }));
  assert.throws(() => mixed.d.accept(ev(3, 'text_delta', { text: 'Potvrđeno.' })), /AI_STREAM_INVALID/);
  const stale = decoder(); stale.d.accept(ev(1, 'accepted'));
  assert.throws(() => stale.d.accept(ev(2, 'text_delta', { text: 'stari ', provisional: true }, { attemptId: id(9) })), /AI_STREAM_INVALID/);
  assert.throws(() => stale.d.accept(ev(2, 'text_delta', { text: 'stari ', provisional: true }, { turnId: id(8) })), /AI_STREAM_INVALID/);
  assert.deepEqual(stale.texts, [], 'an older turn/attempt never reaches the bubble');
  const failed = decoder(); failed.d.accept(ev(1, 'accepted')); failed.d.accept(ev(2, 'text_delta', { text: 'Možda ', provisional: true }));
  failed.d.accept(ev(3, 'safe_error', { code: 'AI_TURN_NOT_CONFIRMED' }));
  assert.equal(failed.d.failed(), true); assert.equal(failed.d.result(), undefined, 'provisional text is never a result');
});

test('routes drop the preview on failure; canonical readback replaces it on success', () => {
  const nova = fs.readFileSync(path.join(ROOT, 'src/app/(app)/nova.tsx'), 'utf8').replace(/\r\n/g, '\n');
  const worker = fs.readFileSync(path.join(ROOT, 'src/app/(app)/profil/razgovor.tsx'), 'utf8').replace(/\r\n/g, '\n');
  assert.match(nova, /if \(!result\.ok\) \{\n(?:\s*\/\/.*\n)*\s*setStreamingText\(''\);/);
  assert.ok(nova.includes("if (!sent.ok) setStreamingText('');"));
  assert.equal((worker.match(/if\(!sent\.ok\)setStream\(''\);/g) ?? []).length, 2);
});

// ---- actual Edge handlers -------------------------------------------------
function handlerHarness(domain, message, options = {}) {
  const calls = [], handlers = [], background = [];
  const env = { SUPABASE_URL: 'https://leqcwgzvjsxugfgzdmth.supabase.co', SUPABASE_ANON_KEY: 'public-fixture',
    SUPABASE_SERVICE_ROLE_KEY: 'server-fixture', GEMINI_API_KEY: 'provider-fixture', GEMINI_MODEL: 'gemini-3.8-flash',
    LOCATIONIQ_ACCESS_TOKEN: options.locationToken,
    AI_PROVIDER: 'gemini', USKOCI_GEMINI_PAID_TEST_ENABLED: 'true', USKOCI_TAXONOMY_DUAL_GEMINI: String(options.singlePass === true),
    USKOCI_GEMINI_SCHEMA_MODE: options.jsonOnly ? 'json-only-v1' : options.compactSchema ? 'compact-v1' : undefined,
    USKOCI_TAXONOMY_ROLLOUT_SCOPE: 'DEV', USKOCI_TAXONOMY_ALLOWED_PROJECT_REF: 'leqcwgzvjsxugfgzdmth' };
  const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { 'content-type': 'application/json' } });
  const processing = domain === 'NEED' ? needTurn({ state: 'PROCESSING', receipt: null })
    : { turnId: TURN, conversationId: CONVERSATION, clientRequestId: REQUEST, attemptId: ATTEMPT, state: 'PROCESSING', retryAllowed: false, authoritative: true };
  const output = options.output ? options.output : domain === 'NEED'
    ? { assistantMessage: message, safety: 'ALLOW', facts: [], dialogue: { next: 'ANSWER', questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
      conversationIntent: { kind: 'CONTINUE', evidence: '' } }
    : { assistantMessage: message, safety: 'ALLOW', patch: {},
      serviceChanges: [], conversationIntent: { kind: 'CONTINUE', evidence: '' } };
  const fetchMock = async (url, init = {}) => {
    const parsed = new URL(String(url)), name = parsed.pathname.split('/').at(-1);
    const args = typeof init.body === 'string' ? JSON.parse(init.body) : null;
    calls.push({ name, args });
    if (parsed.pathname === '/auth/v1/user') return json({ id: ACCOUNT });
    if (parsed.pathname === '/rest/v1/ai_conversations') return json([{ id: CONVERSATION, account_id: ACCOUNT, fact_schema_version: 'NEED_FACT_V2', status: 'OPEN' }]);
    if (parsed.hostname === 'eu1.locationiq.com' && name === 'search' && options.areaSearchRows) {
      assert.equal(parsed.searchParams.get('source'), 'v1n'); return json(options.areaSearchRows);
    }
    if (parsed.hostname === 'eu1.locationiq.com' && name === 'lookup' && options.areaLookupRows) {
      assert.equal(parsed.searchParams.get('osm_ids'), 'R123456');
      assert.equal(parsed.searchParams.get('polygon_geojson'), '1');
      assert.equal(parsed.searchParams.get('polygon_threshold'), '0'); return json(options.areaLookupRows);
    }
    if (name === 'rpc_read_locality_boundaries_service' && options.boundaryRefs) return json(options.boundaryRefs);
    if (name === 'rpc_store_locality_boundary_service' && options.areaLookupRows)
      return json({sourceRef:args.p_source_ref,ready:true});
    if (parsed.hostname === 'generativelanguage.googleapis.com') {
      await options.beforeProvider?.();
      if (init.signal?.aborted) throw new Error('aborted');
      const body = JSON.stringify(typeof output === 'function' ? output(args) : output), pieces = [];
      for (let i = 0; i < body.length; i += 4) pieces.push(body.slice(i, i + 4));
      const sse = pieces.map((text, index) => 'data: ' + JSON.stringify({ candidates: [{ content: { parts: [{ text }] },
        ...(index === pieces.length - 1 ? { finishReason: 'STOP' } : {}) }],
        ...(index === pieces.length - 1 ? { usageMetadata: { promptTokenCount: 100, candidatesTokenCount: 30, totalTokenCount: 130 } } : {}) }) + '\n\n').join('');
      return new Response(sse, { headers: { 'content-type': 'text/event-stream' } });
    }
    if (name === 'rpc_ai_claim_need_turn_v2_service') return json({ turn: processing, claim: { attemptId: ATTEMPT,
      leaseExpiresAt: new Date(Date.now() + 60_000).toISOString(), context: { schemaVersion: 'NEED_FACT_V2', history: options.history ?? [], activeFacts: options.activeFacts ?? [] } } });
    if (name === 'rpc_claim_worker_ai_turn_service') return json({ acquired: true, turn: processing });
    if (name === 'rpc_read_worker_ai_context_service') return json({ schemaVersion: 'WORKER_PROFILE_V1', accountId: ACCOUNT,
      conversationId: CONVERSATION, status: 'OPEN', stale: false, safety: 'ALLOW', profileStatus: 'DRAFT', revision: 1,
      candidate: { displayName: 'QA', bio: '', skills: [], location: { operatingCountryCode: 'RS', city: '', radiusKm: 0 },
        availability: { timezone: 'Europe/Belgrade', rules: [], windows: [] }, tools: [], vehicles: [], workAreas: options.ownedAreas ?? [] },
      messages: [{ role: 'USER', body: 'Zdravo', id: id(6) }] });
    if (name === 'rpc_ai_test_budget_reserve_service') return json({ admitted: true, replay: false, reservationId: id(10), code: 'AI_TEST_RESERVED' });
    if (name === 'rpc_ai_dispatch_need_turn_v2_service' || name === 'rpc_dispatch_worker_ai_turn_service') {
      await options.beforeDispatchAck?.();
      return json(domain === 'NEED' ? true : { dispatched: true, turn: processing });
    }
    if (name === 'rpc_ai_test_record_usage_service') return json(true);
    if (name === 'rpc_ai_fail_need_turn_v2_service' || name === 'rpc_fail_worker_ai_turn_service') return json(true);
    if (name === 'rpc_taxonomy_fetch_snapshot_v1') return json({ catalogVersion: 17, catalogFingerprint: 'fixture-catalog',
      count: (options.catalog ?? []).length, categories: options.catalog ?? [] });
    if (name === 'rpc_ai_complete_need_turn_with_first_plan_service') return json({ completion: needTurn({ receipt: { ...needTurn().receipt,
      proposedCount: args.p_proposals.length, safety: args.p_safety } }), firstPlan: { state: 'RESOLVED', authority: 'CATALOG_ONLY', applicability: 'NOT_EVALUATED' } });
    if (name === 'rpc_ai_complete_need_turn_v2_service') return json(needTurn({ receipt: { ...needTurn().receipt, proposedCount: args.p_proposals.length, safety: args.p_safety } }));
    if (name === 'rpc_complete_worker_ai_turn_service') return json({ ...processing, state: 'SUCCEEDED' });
    throw new Error('Unexpected external call: ' + parsed.pathname);
  };
  const quiet = Object.fromEntries(['log', 'info', 'warn', 'error'].map(level => [level, () => {}]));
  const load = sourceLoader({}, { Deno: { env: { get: key => env[key] }, serve: handler => handlers.push(handler) }, fetch: fetchMock, console: quiet });
  const previous = globalThis.EdgeRuntime;
  globalThis.EdgeRuntime = { waitUntil: promise => { background.push(promise); } };
  const exported = load(domain === 'NEED' ? 'supabase/functions/uskoci-ai-interview/index.ts' : 'supabase/functions/uskoci-worker-interview/index.ts');
  const handler = handlers[0] ?? exported.handleWorkerInterview;
  return {
    calls, background,
    async start({ provisional = true, signal } = {}) {
      return handler(new Request(env.SUPABASE_URL + '/functions/v1/fixture', { method: 'POST', signal,
        headers: { Authorization: 'Bearer fixture-token', 'Content-Type': 'application/json', Accept: 'text/event-stream',
          ...(provisional ? { 'x-uskoci-ai-provisional-stream': 'v1' } : {}) },
        body: JSON.stringify({ conversationId: CONVERSATION, clientRequestId: REQUEST, text: options.text ?? 'Zdravo' }) }));
    },
    async settle() { await Promise.allSettled(background); await new Promise(resolve => setTimeout(resolve, 20)); await Promise.allSettled(background); },
    restore() { globalThis.EdgeRuntime = previous; },
  };
}
const parseEvents = raw => raw.split('\n\n').filter(Boolean).map(part => JSON.parse(part.slice(6)));
const persisted = calls => calls.filter(call => /^rpc_(?:ai_)?complete_/.test(call.name));

for (const scope of ['new_polygon', 'cached_polygon', 'missing_polygon']) {
  test(`WORKER actual Edge M01: ${scope} preserves one completion and admitted geography`, async () => {
    const area = {kind:'CITY',countryCode:'RS',label:'Kamenica',city:'Kamenica',sourceRef:'osm:relation:123456',
      latitude:44.01,longitude:20.01,radiusKm:null};
    const row = {osm_type:'relation',osm_id:'123456',class:'boundary',type:'administrative',lat:'44.01',lon:'20.01',
      address:{municipality:'Kamenica',country_code:'rs'},geojson:scope==='missing_polygon'
        ? {type:'Point',coordinates:[20.01,44.01]}
        : {type:'Polygon',coordinates:[[[20,44],[20.02,44],[20.02,44.02],[20,44.02],[20,44]]]}};
    const h=handlerHarness('WORKER','',{
      text:'Radim u Kamenici.',locationToken:scope==='cached_polygon'?undefined:'synthetic-location-key',
      ownedAreas:scope==='cached_polygon'?[area]:[],boundaryRefs:scope==='cached_polygon'?[area.sourceRef]:[],
      areaSearchRows:[row],areaLookupRows:[row],output:{assistantMessage:'Područje je u nacrtu. Želite li još nešto da dodate?',
        safety:'ALLOW',claimsUnperformedAction:false,biographyAction:'UNCHANGED',serviceChanges:[],
        conversationIntent:{kind:'WORKER_AREA'},patch:{areaRequests:[{kind:'CITY',countryCode:'RS',query:'Kamenica',radiusKm:null}]}}});
    try {
      const response=await h.start({provisional:false}), events=parseEvents(await response.text()); await h.settle();
      assert.equal(events.at(-1).kind,'final'); assert.equal(persisted(h.calls).length,1);
      const completion=persisted(h.calls)[0].args.p_output;
      assert.equal(Object.hasOwn(completion.patch,'areaRequests'),false);
      assert.equal(Object.hasOwn(completion.patch,'bio'),false);
      if(scope==='missing_polygon') {
        assert.equal(completion.safety,'CLARIFY'); assert.equal(Object.hasOwn(completion.patch,'workAreas'),false);
        assert.match(completion.assistantMessage,/Granice mesta „Kamenica“/);
        assert.match(completion.assistantMessage,/područje rada nije promenjeno/);
        assert.equal(h.calls.some(c=>c.name==='rpc_store_locality_boundary_service'),false);
      } else {
        assert.deepEqual(completion.patch.workAreas,[area]);
        assert.equal(h.calls.filter(c=>c.name==='rpc_store_locality_boundary_service').length,scope==='cached_polygon'?0:1);
      }
      assert.equal(h.calls.filter(c=>c.name==='search').length,scope==='cached_polygon'?0:1);
      assert.equal(h.calls.filter(c=>c.name==='lookup').length,scope==='cached_polygon'?0:1);
      assert.equal(h.calls.filter(c=>c.name.startsWith('gemini-')).length,1);
    } finally {h.restore();}
  });
}

for (const domain of ['NEED', 'WORKER']) {
  test(`${domain} actual Edge: opted-in client sees gated provisional text before final; persistence uses the guarded message`, async () => {
    const message = 'Razumem, rado ću pomoći oko toga. Kada Vam odgovara da počnemo sa poslom?';
    const h = handlerHarness(domain, message);
    try {
      const events = parseEvents(await (await h.start()).text()); await h.settle();
      const provisional = events.filter(e => e.kind === 'text_delta');
      assert.ok(provisional.length >= 3, JSON.stringify(events.map(e => e.kind)));
      assert.ok(provisional.every(e => e.provisional === true));
      assert.ok(message.startsWith(provisional.map(e => e.text).join('')));
      assert.equal(events.at(-1).kind, 'final');
      assert.ok(events.findIndex(e => e.kind === 'final') > events.findLastIndex(e => e.kind === 'text_delta'));
      const writes = persisted(h.calls); assert.equal(writes.length, 1);
      const stored = domain === 'NEED' ? writes[0].args.p_assistant_message : writes[0].args.p_output.assistantMessage;
      assert.equal(typeof stored, 'string');
      assert.ok(!JSON.stringify(writes[0].args).includes('"provisional"'), 'provisional flag/text is never persisted');
    } finally { h.restore(); }
  });

  test(`${domain} actual Edge: legacy client keeps the exact previous event shape`, async () => {
    const message = 'Razumem, rado ću pomoći oko toga. Kada Vam odgovara da počnemo?';
    const h = handlerHarness(domain, message);
    try {
      const events = parseEvents(await (await h.start({ provisional: false })).text()); await h.settle();
      assert.ok(events.every(e => !Object.hasOwn(e, 'provisional')));
      assert.deepEqual(events.map(e => e.kind), domain === 'NEED' ? ['accepted', 'final'] : ['accepted', 'text_delta', 'final']);
    } finally { h.restore(); }
  });

  test(`${domain} actual Edge: provisional money text is suppressed; final still arrives`, async () => {
    const h = handlerHarness(domain, 'Zabeležio sam budžet od 3000 RSD za ceo posao. Da li je to u redu za Vas danas?');
    try {
      const events = parseEvents(await (await h.start()).text()); await h.settle();
      const shown = events.filter(e => e.kind === 'text_delta').map(e => e.text).join('');
      assert.ok(!/3000|RSD/.test(shown), shown);
      assert.equal(events.at(-1).kind, 'final');
    } finally { h.restore(); }
  });

  test(`${domain} actual Edge: disconnect after dispatch still completes the paid answer in SQL, once`, async () => {
    const client = new AbortController();
    let response;
    const h = handlerHarness(domain, 'Razumem. Kada Vam odgovara da počnemo?', {
      beforeProvider: async () => { client.abort(); await response?.body?.cancel().catch(() => undefined); },
    });
    try {
      response = await h.start({ signal: client.signal });
      await h.settle();
      for (let i = 0; i < 50 && !persisted(h.calls).length; i++) { await new Promise(resolve => setTimeout(resolve, 10)); await h.settle(); }
      assert.equal(h.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1, 'one provider call');
      assert.equal(persisted(h.calls).length, 1, 'the dispatched answer is completed, not wasted');
      assert.equal(h.calls.some(call => /fail_(?:need|worker)/.test(call.name)), false, 'the dispatched attempt is not retired');
      assert.equal(h.calls.filter(call => call.name === 'rpc_ai_test_record_usage_service').length, 1);
    } finally { h.restore(); }
  });

  test(`${domain} actual Edge: disconnect before dispatch ACK never reaches the provider`, async () => {
    const client = new AbortController();
    const h = handlerHarness(domain, 'Razumem.', { beforeDispatchAck: async () => { client.abort(); } });
    try {
      const response = await h.start({ signal: client.signal });
      await response.text().catch(() => '');
      await h.settle();
      assert.equal(h.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 0);
      assert.equal(persisted(h.calls).length, 0);
    } finally { h.restore(); }
  });
}

// ---- Catalog decisions remain Gemini proposals; the resolver owns admission. ----
const ROOT_ID = '00000000-0000-4000-8000-000000000001', PARENT_ID = '00000000-0000-4000-8000-000000000017';
const SERVICE = 'Statiranje i pomoć na snimanju', PARENT_LABEL = 'Potrčko, svakodnevna pomoć i briga';
const fixtureCatalog = [
  { categoryId: ROOT_ID, label: 'Pomoć i usluge', parentId: null, isLeaf: false, aliases: [], modes: [] },
  { categoryId: PARENT_ID, label: PARENT_LABEL, parentId: ROOT_ID, isLeaf: true, aliases: [], modes: ['ON_SITE'] },
];
const observedDecision = { service: SERVICE, mode: 'ON_SITE', action: 'CREATE_CHILD', categoryId: '', parentId: PARENT_ID,
  proposedPath: [PARENT_LABEL, SERVICE], ambiguityPrompt: '',
  reason: 'Statiranje i asistencija na snimanju spota je fizička/praktična ispomoć na terenu.' };
const taxonomy = sourceLoader({})('supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');

test('catalog intake preserves Gemini action and parent path instead of silently reclassifying them', async () => {
  const catalog = taxonomy.indexFullCatalog(17, 'a'.repeat(32), fixtureCatalog, true);
  const built = await taxonomy.buildFullTreeTaxonomyProposals({ suppliedCatalog: catalog, suppliedDecisions: [observedDecision],
    items: [{ service: SERVICE, mode: 'ON_SITE' }], conversationId: CONVERSATION, draftRevision: 2 });
  assert.equal(built.proposals.length, 1);
  assert.equal(built.proposals[0].action, 'CREATE_CHILD');
  assert.deepEqual(built.proposals[0].proposedPath, observedDecision.proposedPath);
  assert.equal(built.proposals[0].parentId, PARENT_ID);
});

test('NEED actual Edge: the observed conversation persists Gemini’s unaltered CREATE_CHILD plan', async () => {
  const definitions = sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
  const activeFacts = [
    ['need.title', 'Statiranje na snimanju spota'], ['need.category', SERVICE],
    ['need.description', 'Potrebno je 20 osoba za statiranje i pomoć oko snimanja spota u Novom Sadu'], ['need.people_needed', 20],
    ['need.price_mode', 'MY_PRICE'], ['need.price_rsd', 5000], ['need.price_basis', 'PER_PERSON'],
    ['need.task_country_code', 'RS'], ['need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Sajam', label: 'Sajam' } }],
  ].map(([fact_key, fact_value]) => ({ fact_key, fact_value, value_type: definitions[fact_key].valueType,
    display_value: typeof fact_value === 'object' ? JSON.stringify(fact_value) : String(fact_value),
    fact_schema_version: 'NEED_FACT_V2', status: 'CONFIRMED', source: 'USER', created_at: '2026-11-20T20:03:00Z' }));
  const output = args => ({ assistantMessage: 'Okupljanje je kod Sajma u Novom Sadu. Proverite pregled zadatka.', safety: 'ALLOW', facts: [],
    dialogue: { next: 'REVIEW', questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
    conversationIntent: { kind: 'CONTINUE', evidence: '' },
    ...(args.generationConfig.responseSchema.properties.taxonomyDecisions ? { taxonomyDecisions: [observedDecision] } : {}) });
  const h = handlerHarness('NEED', '', { singlePass: true, catalog: fixtureCatalog, activeFacts, output,
    text: 'Okupljali bi se kod sajma u novom sadu' });
  try {
    const events = parseEvents(await (await h.start({ provisional: false })).text()); await h.settle();
    assert.equal(events.at(-1).kind, 'final', JSON.stringify(events));
    const writes = persisted(h.calls);
    assert.equal(writes.length, 1); assert.equal(writes[0].name, 'rpc_ai_complete_need_turn_with_first_plan_service');
    const plan = writes[0].args.p_taxonomy_plan;
    assert.equal(plan.proposals[0].action, 'CREATE_CHILD');
    assert.equal(plan.proposals[0].parentId, PARENT_ID);
    assert.deepEqual(plan.proposals[0].proposedPath, [PARENT_LABEL, SERVICE]);
    assert.notEqual(writes[0].args.p_assistant_message, 'Hvala, sve sam zapisao 🙂 Pregled još nije spreman, ali ne morate ništa da ponavljate.');
  } finally { h.restore(); }
});

test('NEED actual Edge: a per-person payment after a budget question is a price, not a question about the number', async () => {
  const text = 'Placam za svakom po 5000';
  const output = { assistantMessage: 'Zabeležio sam iznos po osobi. U kom delu grada je zadatak?', safety: 'ALLOW',
    facts: [['need.price_mode', 'MY_PRICE'], ['need.price_rsd', 5000], ['need.price_basis', 'PER_PERSON']]
      .map(([key, value]) => ({ key, valueJson: JSON.stringify(value), displayValue: String(value), confidence: 1, evidence: text })),
    dialogue: { next: 'ASK', questionKey: 'need.task_geography', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
    conversationIntent: { kind: 'CONTINUE', evidence: '' } };
  const history = [{ role: 'USER', body: '27.12.2026', sequence_no: 1 },
    { role: 'ASSISTANT', body: 'Zabeležio sam datum. Imate li predviđeni okvirni budžet za ovaj angažman ili želite da Vam zainteresovani pošalju ponude?', sequence_no: 2 }];
  for (const message of [output.assistantMessage, 'Zabeležio sam 5000 RSD po osobi. U kom delu grada je zadatak?']) {
    const h = handlerHarness('NEED', '', { output: { ...output, assistantMessage: message }, history, text });
    try {
      const events = parseEvents(await (await h.start({ provisional: false })).text()); await h.settle();
      assert.equal(events.at(-1).kind, 'final');
      const write = persisted(h.calls)[0].args;
      assert.notEqual(write.p_assistant_message, 'Da li je taj iznos cena koju nudite? Recite, molim Vas, i da li je ukupno ili po satu.');
      assert.ok(write.p_proposals.some(p => p.key === 'need.price_rsd' && p.value === 5000), JSON.stringify(write.p_proposals));
    } finally { h.restore(); }
  }
});

test('NEED actual Edge: unresolved catalog cannot replace the existing missing-budget prompt', async () => {
  const definitions = sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
  const activeFacts = [['need.title', 'Statiranje'], ['need.category', SERVICE], ['need.description', 'Statiranje na snimanju spota'],
    ['need.people_needed', 20], ['need.task_country_code', 'RS'],
    ['need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Sajam', label: 'Sajam' } }]]
    .map(([fact_key, fact_value]) => ({ fact_key, fact_value, value_type: definitions[fact_key].valueType,
      display_value: typeof fact_value === 'object' ? JSON.stringify(fact_value) : String(fact_value),
      fact_schema_version: 'NEED_FACT_V2', status: 'CONFIRMED', source: 'USER', created_at: '2026-11-20T20:03:00Z' }));
  const output = { assistantMessage: 'Sve je spremno za pregled.', safety: 'ALLOW', facts: [], taxonomyDecisions: [],
    dialogue: { next: 'REVIEW', questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
    conversationIntent: { kind: 'CONTINUE', evidence: '' } };
  const h = handlerHarness('NEED', '', { singlePass: true, catalog: fixtureCatalog, activeFacts, output, text: 'To je to' });
  try {
    const events = parseEvents(await (await h.start({ provisional: false })).text()); await h.settle();
    assert.equal(events.at(-1).kind, 'final');
    const message = persisted(h.calls)[0].args.p_assistant_message;
    assert.notEqual(message, 'Hvala, sve sam zapisao 🙂 Pregled još nije spreman, ali ne morate ništa da ponavljate.');
    assert.equal(message, 'Hvala! Još mi treba da li imate okvirni budžet ili želite ponude.');
    assert.equal(persisted(h.calls)[0].name, 'rpc_ai_complete_need_turn_v2_service');
  } finally { h.restore(); }
});

test('a completed assistant string releases a known numeric tail; unknown numbers remain held', () => {
  const plain = helper.createProvisionalTextGate(undefined, '');
  assert.equal(plain.push('Da li to treba da donese majstor?'), 'Da li to treba da donese ');
  assert.equal(plain.flush(), 'majstor?');
  assert.equal(plain.flush(), '', 'released once');
  const digit = helper.createProvisionalTextGate(undefined, '');
  digit.push('Termin je u 15');
  assert.equal(digit.flush(), '', 'a number waits for its context');
  const knownDigit = helper.createProvisionalTextGate(undefined, 'Termin je u 15 časova.');
  assert.equal(knownDigit.push('Termin je u 15'), 'Termin je u ');
  assert.equal(knownDigit.flush(), '', 'a transport pause cannot prove a number complete');
  assert.equal(knownDigit.flush(true), '15', 'a completed known number need not wait for facts or SQL');
  assert.equal(knownDigit.flush(), '', 'the complete known tail is released once');
  const price = helper.createProvisionalTextGate(undefined, '');
  price.push('Budžet je 5000 dinara ukupno');
  assert.equal(price.closed(), true); assert.equal(price.flush(), '', 'money never leaks through the pause');
  const src = fs.readFileSync(path.join(__dirname, '..', 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  const worker = fs.readFileSync(path.join(__dirname, '..', 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.ok(src.includes('execute(relay.onText, abort.signal, relay.onTextComplete)') && !src.includes('tailTimer'));
  assert.ok(worker.includes('onTextComplete:relay.onTextComplete'));
});

test('known numeric fact appears when its word ends, without two following words', () => {
  const direct = helper.createProvisionalTextGate(undefined, 'Cena je 3000 dinara.');
  assert.equal(direct.push('Cena je 3000 '), 'Cena je 3000 ');
  const grouped = helper.createProvisionalTextGate(undefined, 'Cena je 3000 dinara.');
  assert.equal(grouped.push('Cena je 3 '), 'Cena je ');
  assert.equal(grouped.push('000 '), '3 000 ');
  const unknown = helper.createProvisionalTextGate(undefined, 'Cena je 3000 dinara.');
  assert.equal(unknown.push('Cena je 3 '), 'Cena je ');
  assert.equal(unknown.push('500 '), '');
  assert.equal(unknown.closed(), true);
});


test('owner 27.11.2026: numbers the person said flow; a new number, an amount in new words or a completion claim still stop', () => {
  const said = 'Treba mi krečenje sobe od 12 m2 na Limanu, 29. novembra od 9 do 13 sati, plaćam 5000 dinara ukupno';
  const flow = helper.createProvisionalTextGate(undefined, said);
  const shown = flow.push('Važi, krečenje sobe od 12 m2 za 5.000 dinara, 29. novembra od 9 do 13 sati. Da li su zidovi ');
  assert.equal(flow.closed(), false);
  assert.ok(shown.startsWith('Važi, krečenje sobe od 12 m2 za 5.000 dinara'), shown);
  const invented = helper.createProvisionalTextGate(undefined, said);
  invented.push('Predlažem budžet od 7.000 dinara za ovaj posao, da li ');
  assert.equal(invented.closed(), true, 'a number the person never said');
  const words = helper.createProvisionalTextGate(undefined, said);
  words.push('Za to je obično potrebno nekoliko hiljada dinara, da li ');
  assert.equal(words.closed(), true, 'an amount in words the person never used');
  const claim = helper.createProvisionalTextGate(undefined, said);
  claim.push('Zadatak je objavljen i vidljiv svima. ');
  assert.equal(claim.closed(), true, 'a completion claim');
  const unknown = helper.createProvisionalTextGate(undefined, '');
  unknown.push('Važi, za 5.000 dinara ukupno. ');
  assert.equal(unknown.closed(), true, 'without user evidence an invented amount stays hidden');
});

test('known user evidence is stable across every provider chunk size', () => {
  const said = 'Termin 12. decembra u 9 sati, 3.000 RSD, dve osobe.';
  for (const message of ['Razumem. Cena je 3000 RSD, a termin 12. decembra u 9 sati. Da li Vam odgovara?',
    'Cena je 4000 RSD za posao.', 'Zadatak je objavljen.', 'Imate li još nešto da dodate?']) {
    for (const size of [1, 2, 3, 7, 19, message.length]) {
      const gate = helper.createProvisionalTextGate(undefined, said);
      let shown = '';
      for (let i = 0; i < message.length; i += size) shown += gate.push(message.slice(i, i + size));
      shown += gate.flush();
      assert.ok(message.startsWith(shown));
      if (!gate.closed()) assert.equal(helper.provisionalTextSensitiveGiven(message, said), false);
      if (message.includes('4000') || message.includes('objavljen')) assert.equal(gate.closed(), true);
    }
  }
});

test('client stream text bound uses cumulative UTF-16 length across deltas', () => {
  const { d, texts } = decoder();
  d.accept(ev(1, 'accepted'));
  d.accept(ev(2, 'text_delta', { text: 'a'.repeat(1498), provisional: true }));
  d.accept(ev(3, 'text_delta', { text: '🙂', provisional: true }));
  assert.equal(texts.join('').length, 1500);
  assert.throws(() => d.accept(ev(4, 'text_delta', { text: 'a', provisional: true })), /AI_STREAM_INVALID/);
});

test('known numeric facts stream across arbitrary provider splits, without revealing unfinished or unknown numbers', () => {
  const said = 'Plaćam 3000 dinara, 12. decembra u 9 sati, u Takovskoj 25.';
  for (const number of ['3000', '3.000', '3 000', '3,000', '12', '25', '9']) {
    const message = 'Razumem. ' + number + ' je podatak koji ste naveli. Da li Vam odgovara?';
    for (let size = 1; size <= message.length; size++) {
      const gate = helper.createProvisionalTextGate(undefined, said);
      let shown = '';
      for (let i = 0; i < message.length; i += size) shown += gate.push(message.slice(i, i + size));
      shown += gate.flush();
      assert.equal(gate.closed(), false, number + ' / ' + size);
      assert.equal(shown, message);
    }
  }
  for (const number of ['4', '30', '3001', '3.001', '3 001', '123', '250', '30000', '9999', '3 0 0 0']) {
    const message = 'Cena je ' + number + ' dinara za ceo posao. Da li Vam odgovara?';
    for (let size = 1; size <= message.length; size++) {
      const gate = helper.createProvisionalTextGate(undefined, said);
      let shown = '';
      for (let i = 0; i < message.length; i += size) {
        shown += gate.push(message.slice(i, i + size)) + gate.flush();
        assert.doesNotMatch(shown, /\p{N}/u);
      }
      assert.equal(gate.closed(), true);
    }
  }
});

test('both interview relays release only on actual message close, never on a pause, and never after disconnect', () => {
  const out=[], recorded=[]; let current=true;
  const relay=helper.createProvisionalTextRelay({enabled:true,said:'',current:()=>current,recordFirstText:t=>recorded.push(t),emit:t=>out.push(t)});
  relay.onText('Kada Vam odgovara?');
  assert.equal(out.join(''),'Kada Vam ');
  relay.onTextComplete(); relay.onTextComplete();
  assert.equal(out.join(''),'Kada Vam odgovara?');
  const knownOut=[];
  const knownRelay=helper.createProvisionalTextRelay({enabled:true,said:'Termin je u 15 časova.',current:()=>true,
    recordFirstText:()=>{},emit:text=>knownOut.push(text)});
  knownRelay.onText('Termin je u 15');
  assert.equal(knownOut.join(''),'Termin je u ');
  knownRelay.onTextComplete();
  assert.equal(knownOut.join(''),'Termin je u 15','known number appears before the structured facts and SQL receipt');
  assert.deepEqual(recorded,['Kada Vam odgovara?']);
  const partial=[], unsafe=helper.createProvisionalTextRelay({enabled:true,said:'',current:()=>true,recordFirstText:()=>{},emit:t=>partial.push(t)});
  unsafe.onText('Zadatak je objav'); unsafe.onText('ljen.');
  unsafe.onTextComplete();
  assert.doesNotMatch(partial.join(''),/objav/);
  const disconnected=helper.createProvisionalTextRelay({enabled:true,said:'',current:()=>current,recordFirstText:()=>{},emit:()=>assert.fail('disconnected delivery')});
  current=false; disconnected.onText('Bez isporuke.'); disconnected.onTextComplete();
});
test('provisional evidence only includes actual user text visible in the provider history window',()=>{
  const history=[{role:'USER',body:'9999'},...Array.from({length:28},()=>({role:'USER',body:'Dobro'})),{role:'ASSISTANT',body:'5000 RSD'},{role:'SYSTEM',body:'8000 RSD'},{role:'USER',body:'x'.repeat(4000)+'7777'}];
  const said=helper.provisionalUserEvidence(history,'Mogu u 12 sati.');
  assert.doesNotMatch(said,/9999|5000|8000|7777/);
  assert.match(said,/12 sati/);
});

function mobileStreamFixture(fetch, clock = {}) {
  const { requestAiTurnStream } = sourceLoader({ 'expo/fetch': { fetch },
    'src/store/sesija.ts': { sesijaSada: () => null },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw Error('NO_SDK'); } },
  }, clock)('src/data/aiNeedTurnStream.ts');
  return (options = {}) => requestAiTurnStream({
    url: 'https://fixture.supabase.co', anonKey: 'public', accessToken: 'fixture',
    conversationId: CONVERSATION, clientRequestId: REQUEST, text: 'Treba mi pomoć.',
    current: () => true, onText: () => {}, deadline: Date.now() + 60000, ...options,
  });
}
function streamDeferred() {
  let resolve;
  const promise = new Promise(r => { resolve = r; });
  return { promise, resolve };
}
test('mobile deadline ends a stalled native fetch and disposes late headers without a second request', async () => {
  const pending = streamDeferred();
  let timeout, requests = 0, cancelled = 0;
  const request = mobileStreamFixture(() => { requests++; return pending.promise; },
    { setTimeout: fn => { timeout = fn; return 1; }, clearTimeout: () => {} });
  const result = request();
  timeout();
  assert.equal((await result).error.message, 'AI_TURN_SEND_UNCONFIRMED');
  assert.equal(requests, 1);
  pending.resolve({ body: { cancel: async () => { cancelled++; } } });
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(cancelled, 1);
});
test('mobile deadline ends a stalled native reader even if cancel does not settle its read', async () => {
  const pending = streamDeferred(), reading = streamDeferred();
  let timeout, cancelled = 0, reads = 0;
  const request = mobileStreamFixture(async () => ({
    ok: true, redirected: false, headers: new Headers({ 'content-type': 'text/event-stream' }),
    body: { getReader: () => ({ read: () => { reads++; reading.resolve(); return pending.promise; },
      cancel: async () => { cancelled++; } }) },
  }), { setTimeout: fn => { timeout = fn; return 1; }, clearTimeout: () => {} });
  const result = request({ endpoint: 'uskoci-worker-interview' });
  await reading.promise;
  timeout();
  assert.equal((await result).error.message, 'AI_TURN_SEND_UNCONFIRMED');
  assert.equal(reads, 1);
  assert.equal(cancelled, 1);
  pending.resolve({ done: true });
});
test('mobile transport refuses already cancelled requests and releases bodies on HTTP failure', async () => {
  let calls = 0, cancelled = 0;
  const request = mobileStreamFixture(async () => {
    calls++;
    return { ok: false, redirected: false, status: 503, headers: new Headers(),
      body: { cancel: async () => { cancelled++; } } };
  });
  const abort = new AbortController();
  abort.abort();
  assert.equal((await request({ signal: abort.signal })).error.message, 'AI_TURN_SEND_UNCONFIRMED');
  assert.equal(calls, 0);
  assert.equal((await request()).error.message, 'AI_SERVICE_UNAVAILABLE');
  assert.equal(calls, 1);
  assert.equal(cancelled, 1);
});

test('both mobile interviews require terminal receipt, not a successful HTTP stream EOF', async () => {
  for (const endpoint of ['uskoci-ai-interview','uskoci-worker-interview']) {
    for (const events of [[], [ev(1,'accepted')], [ev(1,'accepted'),ev(2,'text_delta',{text:'Dobro ',provisional:true})]]) {
      let sent=0, cancelled=0;
      const bytes = new TextEncoder().encode(events.map(e=>'data: '+JSON.stringify(e)+'\n\n').join(''));
      const request=mobileStreamFixture(async()=>({
        ok:true, redirected:false, status:200, headers:new Headers({'content-type':'text/event-stream'}),
        body:{getReader:()=>({read:async()=>sent++===0?{done:false,value:bytes}:{done:true},cancel:async()=>{cancelled++;}})}
      }));
      const result=await request({endpoint});
      assert.equal(result.data,undefined);
      assert.equal(result.error.message,'AI_TURN_SEND_UNCONFIRMED');
      assert.equal(cancelled,1);
    }
  }
});

test('Gemini SSE accounting uses STOP or subsequent usage, not earlier cumulative counts', async () => {
  const message = 'Kada Vam odgovara?';
  const raw = JSON.stringify({ assistantMessage: message, safety: 'ALLOW', facts: [] });
  const count = (n) => ({ promptTokenCount: 10, candidatesTokenCount: n, totalTokenCount: 10 + n });
  const initial = { candidates: [{ content: { parts: [{ text: raw }] } }], usageMetadata: count(1) };
  const stop = { candidates: [{ finishReason: 'STOP' }] };
  const run = async (events, expected) => {
    const payload = events.map(value => 'data: ' + JSON.stringify(value) + '\n\n').join('');
    const { streamGeminiTask } = sourceLoader({}, { fetch: async () =>
      new Response(payload, { headers: { 'content-type': 'text/event-stream' } })
    })('supabase/functions/_shared/geminiTaskStream.ts');
    const usage = [], details = [], deltas = [];
    const result = await streamGeminiTask({ url: 'https://generativelanguage.googleapis.com/x', key: 'fixture',
      body: JSON.stringify({ contents: [], generationConfig: {} }), onText: t => deltas.push(t),
      onUsage: u => usage.push(u), onUsageDetails: d => details.push(d) });
    assert.equal(result, raw);
    assert.equal(deltas.join(''), message);
    assert.equal(details.length, 1);
    assert.equal(details[0].totalTokens, expected === null ? null : 10 + expected);
    assert.deepEqual(usage, expected === null ? [] : [{ promptTokens: 10, outputTokens: expected, totalTokens: 10 + expected }]);
  };
  await run([initial, stop], null);
  await run([initial, { ...stop, usageMetadata: count(4) }], 4);
  await run([initial, stop, { usageMetadata: count(5) }], 5);
  await run([initial, stop, { candidates: [], usageMetadata: count(6) }], 6);
  await run([initial, { ...stop, usageMetadata: count(4) }, { usageMetadata: null }], null);
});

test('Gemini SSE metadata cannot complete a missing STOP or reopen a completed candidate', async () => {
  const raw = JSON.stringify({ assistantMessage: 'Razumem.', safety: 'ALLOW', facts: [] });
  const content = { candidates: [{ content: { parts: [{ text: raw }] } }] };
  const stop = { candidates: [{ finishReason: 'STOP' }] };
  const usageMetadata = { promptTokenCount: 10, candidatesTokenCount: 4, totalTokenCount: 14 };
  for (const frames of [
    [content, { candidates: [], usageMetadata }],
    [content, { usageMetadata }],
    [content, stop, content],
    [content, stop, stop],
    [content, stop, { candidates: [null] }],
    [content, stop, { usageMetadata, promptFeedback: { blockReason: 'SAFETY' } }],
  ]) {
    const { streamGeminiTask } = sourceLoader({}, { fetch: async () => new Response(
      frames.map(value => 'data: ' + JSON.stringify(value) + '\n\n').join(''),
      { headers: { 'content-type': 'text/event-stream' } }) })('supabase/functions/_shared/geminiTaskStream.ts');
    const usage = [];
    await assert.rejects(streamGeminiTask({ url: 'https://generativelanguage.googleapis.com/x', key: 'fixture',
      body: JSON.stringify({ contents: [], generationConfig: {} }), onText: () => {}, onUsage: u => usage.push(u) }),
      /AI_STREAM_INVALID|AI_STREAM_INCOMPLETE|GEMINI_SAFETY_BLOCKED/);
    assert.deepEqual(usage, []);
  }
});

test('compact DEV wire schema retains required fields, semantic capability markers and full default; no mutation', () => {
  const { experimentalGeminiResponseSchema, geminiRequestBody } = sourceLoader({})('supabase/functions/_shared/geminiTaskStream.ts');
  const original = { type: 'OBJECT', required: ['assistantMessage','safety','facts','conversationIntent'], properties: {
    assistantMessage:{type:'STRING'}, safety:{type:'STRING',enum:['ALLOW','BLOCK']},
    facts:{type:'ARRAY',items:{type:'OBJECT',required:['key','valueJson'],properties:{
      key:{type:'STRING',enum:['need.price_rsd','need.task_geography']}, valueJson:{type:'STRING',description:'mixed capability marker'}}}},
    conversationIntent:{type:'OBJECT',properties:{kind:{type:'STRING',enum:['CONTINUE','WORKER_FINISH']}}}
  }};
  const before = JSON.stringify(original);
  const dev = key => ({USKOCI_GEMINI_SCHEMA_MODE:'compact-v1',SUPABASE_URL:'https://leqcwgzvjsxugfgzdmth.supabase.co'})[key];
  assert.equal(experimentalGeminiResponseSchema(original, () => undefined),original);
  assert.equal(experimentalGeminiResponseSchema(original, key => key==='SUPABASE_URL'?'https://fvyqqudqvizjrxaflhex.supabase.co':dev(key)),original);
  const compact=experimentalGeminiResponseSchema(original,dev);
  assert.equal(JSON.stringify(original),before);
  assert.deepEqual(compact.required,original.required);
  assert.deepEqual(compact.properties.safety,original.properties.safety);
  assert.deepEqual(compact.properties.conversationIntent,original.properties.conversationIntent);
  assert.deepEqual(compact.properties.facts.items.properties.valueJson,original.properties.facts.items.properties.valueJson);
  assert.equal(compact.properties.facts.items.properties.key.enum,undefined);
  assert.match(compact.properties.facts.items.properties.key.description,/need.price_rsd/);
  const wire = geminiRequestBody(JSON.stringify({generationConfig:{responseMimeType:'application/json',responseSchema:compact}}));
  assert.equal(geminiRequestBody(wire),wire);
  assert.equal(JSON.parse(wire).generationConfig.responseSchema.propertyOrdering[0],'assistantMessage');
});

for (const domain of ['NEED','WORKER']) test(domain+' compact schema: same actual handler completion with exactly one mocked provider dispatch', async () => {
  let fullWrite,fullSchema;
  for (const compactSchema of [false,true]) {
    const h=handlerHarness(domain,'Razumem. Kako Vam mogu pomoći?',{compactSchema});
    try {
      const events=parseEvents(await (await h.start()).text()); await h.settle();
      assert.equal(events.at(-1).kind,'final');
      const paid=h.calls.filter(call=>call.name.endsWith(':streamGenerateContent'));
      assert.equal(paid.length,1);
      assert.equal(h.calls.filter(call=>call.name==='rpc_ai_test_record_usage_service').length,1);
      const schema=paid[0].args.generationConfig.responseSchema;
      const writes=persisted(h.calls); assert.equal(writes.length,1);
      if (!compactSchema) {fullSchema=schema;fullWrite=writes[0];}
      else {
        assert.match(schema.description,/USKOCI_COMPACT_V1/);
        assert.deepEqual(schema.required,fullSchema.required);
        assert.deepEqual(schema.propertyOrdering,fullSchema.propertyOrdering);
        assert.deepEqual(schema.properties.conversationIntent,fullSchema.properties.conversationIntent);
        assert.deepEqual(schema.properties.safety,fullSchema.properties.safety);
        const leaf=domain==='NEED'?schema.properties.facts.items.properties.key:schema.properties.serviceChanges.items.properties.action;
        assert.equal(leaf.enum,undefined);assert.match(leaf.description,/Allowed values/);
        assert.deepEqual(writes[0],fullWrite);
      }
    } finally {h.restore();}
  }
});

test('JSON-only DEV projection removes provider schema but preserves immutable recipe, mime, user context and mode', () => {
  const {experimentalGeminiResponseSchema,geminiRequestBody,geminiProviderWireBody}=sourceLoader({})('supabase/functions/_shared/geminiTaskStream.ts');
  const project='https://leqcwgzvjsxugfgzdmth.supabase.co';
  const prod='https://fvyqqudqvizjrxaflhex.supabase.co';
  const env=k=>({USKOCI_GEMINI_SCHEMA_MODE:'json-only-v1',SUPABASE_URL:project})[k];
  const schema={type:'OBJECT',required:['assistantMessage','facts'],properties:{assistantMessage:{type:'STRING'},facts:{type:'ARRAY',items:{type:'STRING',enum:['allowed']}}}};
  const original=JSON.stringify(schema);
  const contents=[{role:'user',parts:[{text:'Ćao'}]}];
  const raw=JSON.stringify({cachedContent:'cachedContents/test',contents,generationConfig:{responseMimeType:'application/json',responseSchema:experimentalGeminiResponseSchema(schema,env)}});
  const frozen=geminiRequestBody(raw);
  assert.equal(JSON.stringify(schema),original);
  assert.ok(JSON.parse(frozen).generationConfig.responseSchema);
  assert.equal(geminiRequestBody(frozen),frozen);
  assert.throws(()=>geminiProviderWireBody(frozen,prod),/AI_JSON_ONLY_NOT_ADMITTED/);
  assert.equal(experimentalGeminiResponseSchema(schema,k=>k==='SUPABASE_URL'?prod:env(k)),schema);
  const wire=geminiProviderWireBody(frozen,project);
  assert.equal(wire.mode,'JSON_ONLY_V1');
  assert.equal(geminiProviderWireBody(frozen,project).body,wire.body);
  const sent=JSON.parse(wire.body);
  assert.equal(sent.generationConfig.responseMimeType,'application/json');
  assert.equal(Object.hasOwn(sent.generationConfig,'responseSchema'),false);
  assert.equal(sent.cachedContent,'cachedContents/test');
  assert.deepEqual(sent.contents.slice(2),contents);
  assert.match(sent.contents[0].parts[0].text,/assistantMessage first/);
  assert.match(sent.contents[0].parts[0].text,/"enum":\["allowed"\]/);
  assert.equal(geminiProviderWireBody(JSON.stringify({contents,generationConfig:{responseMimeType:'application/json',responseSchema:schema}}),project).mode,'FULL');
});

for (const domain of ['NEED','WORKER']) test(domain+' JSON-only: actual handler sends no responseSchema, retains output guard and one dispatch', async () => {
  let expected;
  for (const jsonOnly of [false,true]) {
    const h=handlerHarness(domain,'Razumem. Kako Vam mogu pomoći?',{jsonOnly});
    try {
      const events=parseEvents(await (await h.start()).text());await h.settle();
      assert.equal(events.at(-1).kind,'final');
      const calls=h.calls.filter(c=>c.name.endsWith(':streamGenerateContent'));
      assert.equal(calls.length,1);
      assert.equal(h.calls.filter(c=>c.name==='rpc_ai_test_record_usage_service').length,1);
      const writes=persisted(h.calls);assert.equal(writes.length,1);
      assert.equal(Object.hasOwn(calls[0].args.generationConfig,'responseSchema'),!jsonOnly);
      if(!jsonOnly)expected=writes[0];else {
        assert.equal(calls[0].args.generationConfig.responseMimeType,'application/json');
        assert.deepEqual(writes[0],expected);
      }
    }finally{h.restore();}
  }
  const bad=handlerHarness(domain,'',{jsonOnly:true,output:{unexpected:'invalid'}});
  try {
    await (await bad.start()).text();await bad.settle();
    assert.equal(bad.calls.filter(c=>c.name.endsWith(':streamGenerateContent')).length,1);
    assert.equal(persisted(bad.calls).length,0);
  }finally{bad.restore();}
});
