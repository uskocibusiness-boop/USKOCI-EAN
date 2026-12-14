'use strict';
// Actual client stream, receipt adapters and one-use handoff. Only network,
// Supabase transport and the current Auth session are substituted. The corpus
// supplies controlled semantic results; it does NOT claim real-model accuracy.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
const id = number => `00000000-0000-4000-8000-${String(number).padStart(12, '0')}`;
const ACCOUNT = id(1), CONVERSATION = id(2), REQUEST = id(3), TURN = id(4), ATTEMPT = id(5);
const SCHEMA = 'AI_CONVERSATION_INTENT_V1';
const compiled = new Map();

function sourceLoader(overrides, globals = {}) {
  const modules = new Map();
  function load(relative) {
    if (Object.hasOwn(overrides, relative)) return overrides[relative];
    const resolved = ['', '.ts', '.tsx', '.js', '.mjs', '/index.ts'].map(ext => path.resolve(ROOT, relative + ext))
      .find(file => fs.existsSync(file) && fs.statSync(file).isFile());
    assert.ok(resolved, 'Actual source module must exist: ' + relative);
    relative = path.relative(ROOT, resolved).replaceAll(path.sep, '/');
    if (Object.hasOwn(overrides, relative)) return overrides[relative];
    if (modules.has(relative)) return modules.get(relative).exports;
    const source = fs.readFileSync(resolved, 'utf8'), key = relative + '\0' + source;
    if (!compiled.has(key)) {
      // .mjs forces ESM output even with module=CommonJS. Use a synthetic .ts
      // compiler filename only; module resolution and executed contents stay real.
      const result = ts.transpileModule(source, { fileName: resolved.endsWith('.mjs') ? resolved + '.ts' : resolved, reportDiagnostics: true,
        compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } });
      assert.deepEqual((result.diagnostics ?? []).filter(item => item.category === ts.DiagnosticCategory.Error), []);
      compiled.set(key, result.outputText);
    }
    const mod = { exports: {} }; modules.set(relative, mod);
    const localRequire = name => name.startsWith('.')
      ? load(path.relative(ROOT, path.resolve(path.dirname(resolved), name)).replaceAll(path.sep, '/'))
      : Object.hasOwn(overrides, name) ? overrides[name] : require(name);
    new Function('require', 'module', 'exports', ...Object.keys(globals), compiled.get(key))
      (localRequire, mod, mod.exports, ...Object.values(globals));
    return mod.exports;
  }
  return load;
}

function needTurn(patch = {}) {
  return { conversationId: CONVERSATION, clientRequestId: REQUEST, state: 'SUCCEEDED', turnId: TURN,
    retryAllowed: false, receipt: { userMessageId: id(6), assistantMessageId: id(7), proposedCount: 0,
      safety: 'ALLOW', schemaVersion: 'NEED_FACT_V2', authoritative: true }, ...patch };
}
function workerTurn(patch = {}) {
  return { turnId: TURN, conversationId: CONVERSATION, clientRequestId: REQUEST, attemptId: ATTEMPT,
    state: 'SUCCEEDED', retryAllowed: false, authoritative: true, ...patch };
}
const hint = (kind, evidence) => ({ schemaVersion: SCHEMA, kind, evidence });
function providerEndpoint(_domain) { return ':streamGenerateContent'; }
const providerCalls = (result, domain) => result.calls.filter(call => call.name.endsWith(providerEndpoint(domain)));
const event = (sequence, kind, extra = {}) => ({ conversationId: CONVERSATION, clientRequestId: REQUEST,
  turnId: TURN, attemptId: ATTEMPT, sequence, kind, ...extra });
function responseEvents(events, change = {}) {
  return new Response(events.map(value => 'data: ' + JSON.stringify(value) + '\n\n').join(''),
    { status: 200, headers: { 'content-type': 'text/event-stream' }, ...change });
}
function finalEvents(turn, intent, extra = {}) {
  return [event(1, 'accepted'), event(2, 'final', { turn, ...(intent ? { conversationIntent: intent } : {}), ...extra })];
}

function clientHarness(makeResponse, options = {}) {
  const session = { user: { id: ACCOUNT }, accountRevision: 5, session: { access_token: 'bounded-test-token' } };
  const requests = [], sdkWrites = [];
  const overrides = {
    'expo/fetch': { fetch: async (url, init) => {
      requests.push({ url, init });
      return makeResponse({ url, init, session });
    } },
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/publicSupabaseConfig.ts': { readPublicSupabaseConfig: () => ({ url: 'https://fixture.supabase.co', anonKey: 'public-fixture-key' }) },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      rpc: () => { throw new Error('UNEXPECTED_RPC'); },
      functions: { invoke: async (...args) => { sdkWrites.push(args); return { data: needTurn(), error: null }; } },
    }) },
    ...options.overrides,
  };
  const load = sourceLoader(overrides);
  async function send(domain, text, config = {}) {
    const received = [], deltas = [];
    const stream = { onText: value => deltas.push(value), ...(config.optOut ? {} : {
      onConversationIntent: intent => { received.push(intent); config.onHint?.(intent); },
    }), ...(config.signal ? { signal: config.signal } : {}) };
    const result = domain === 'NEED'
      ? await load('src/data/aiNeedV2Production.ts').aiNeedV2Production.sendMessage(CONVERSATION, text, REQUEST, stream)
      : await load('src/data/workerAiClientService.ts').workerAiClientService.send(CONVERSATION, text, REQUEST, stream);
    return { result, received, deltas };
  }
  return { load, send, session, requests, sdkWrites };
}

const corpus = [
  ['Predajem francuski preko interneta.', 'WORKER_OFFER', 'NEED', 'WORKER'],
  ['Ја нудим онлајн часове француског.', 'WORKER_OFFER', 'NEED', 'WORKER'],
  ['Treba mi neko da mi popravi slavinu.', 'NEED_REQUEST', 'WORKER', 'NEED'],
  ['Треба ми помоћ да ствари унесемо на четврти спрат.', 'NEED_REQUEST', 'WORKER', 'NEED'],
  ['Promenite termin postojećeg zadatka na petak.', 'NEED_EDIT', 'WORKER', 'NEED'],
  ['Takođe popravljam slavine.', 'WORKER_ADD_SERVICE', 'NEED', 'WORKER'],
  ['Сада радим и преводе.', 'WORKER_ADD_SERVICE', 'NEED', 'WORKER'],
  ['Додај и кошење траве.', 'WORKER_ADD_SERVICE', 'NEED', 'WORKER'],
  ['Više ne radim selidbe.', 'WORKER_REMOVE_SERVICE', 'NEED', 'WORKER'],
  ['Prevoz radim, ali utovar više ne.', 'WORKER_EDIT_SERVICE', 'NEED', 'WORKER'],
  ['Radim u Novom Sadu i Beogradu.', 'WORKER_AREA', 'NEED', 'WORKER'],
  ['Kako se šalje prijava?', 'QUESTION', 'NEED', null],
  ['Да ли овде могу да нудим превоз?', 'QUESTION', 'WORKER', null],
  ['Imam kombi i radim prevoz, ali danas mi trebaju dvojica da istovarim nameštaj.', 'MIXED', 'NEED', null],
  ['Mislio sam evre.', 'CORRECTION', 'NEED', null],
  ['Не треба одвоз.', 'CORRECTION', 'WORKER', null],
  ['Promenio sam mišljenje.', 'UNCLEAR', 'NEED', null],
  ['Ćao.', 'CONTINUE', 'NEED', null], ['Da.', 'CONTINUE', 'WORKER', null],
  ['Ne.', 'CONTINUE', 'NEED', null], ['To je to.', 'CONTINUE', 'WORKER', null],
  ['Sutra.', 'CONTINUE', 'NEED', null], ['Posle četiri.', 'CONTINUE', 'WORKER', null],
  ['Nemam kombi.', 'CORRECTION', 'WORKER', null], ['Samo utovar.', 'CONTINUE', 'NEED', null],
  ['Može i petak.', 'CONTINUE', 'NEED', null], ['I subotu bih mogao.', 'CONTINUE', 'WORKER', null],
  ['Mogu da nosim stvari, utovaram i istovaram. Nemam kombi.', 'WORKER_OFFER', 'NEED', 'WORKER'],
  ['Kombi je moj, trebaju mi samo fizički radnici.', 'NEED_REQUEST', 'WORKER', 'NEED'],
];

test('controlled Serbian intent corpus crosses actual SSE and both owned receipt adapters without automatic writes', async () => {
  for (const [text, kind, domain] of corpus) {
    const intent = hint(kind, text);
    const turn = domain === 'NEED' ? needTurn() : workerTurn();
    const h = clientHarness(() => responseEvents(finalEvents(turn, intent)));
    const result = await h.send(domain, text);
    assert.equal(result.result.ok, true, text);
    assert.deepEqual(result.received, [intent], text);
    assert.equal(typeof h.load('src/contracts/aiConversationIntent.ts').oppositeInterviewDomain, 'undefined', 'wire metadata has no navigation mapper');
    assert.equal(h.requests.length, 1, 'no second model/transport request');
    assert.equal(h.requests[0].init.headers['x-uskoci-interview-intent'], 'v1');
    assert.deepEqual(JSON.parse(h.requests[0].init.body), { conversationId: CONVERSATION, clientRequestId: REQUEST, text });
    assert.deepEqual(h.sdkWrites, [], 'a suggestion never calls Save, Publish or profile activation');
  }
});

for (const domain of ['NEED', 'WORKER']) {
  const makeTurn = domain === 'NEED' ? needTurn : workerTurn;
  const text = domain === 'NEED' ? 'Predajem francuski preko interneta.' : 'Treba mi neko da popravi slavinu.';
  const intent = hint(domain === 'NEED' ? 'WORKER_OFFER' : 'NEED_REQUEST', text);
  test(`${domain}: old final and JSON replay keep the exact completed receipt without a fabricated hint`, async () => {
    for (const mode of ['legacy_sse', 'replay_json', 'opt_out']) {
      const turn = makeTurn();
      const h = clientHarness(() => mode === 'replay_json'
        ? new Response(JSON.stringify(turn), { headers: { 'content-type': 'application/json' } })
        : responseEvents(finalEvents(turn)));
      const result = await h.send(domain, text, { optOut: mode === 'opt_out' });
      assert.equal(result.result.ok, true, mode); assert.deepEqual(result.result.podatak, turn);
      assert.deepEqual(result.received, []);
      assert.equal(h.requests[0].init.headers['x-uskoci-interview-intent'], mode === 'opt_out' ? undefined : 'v1');
      assert.equal(h.requests.length, 1);
    }
  });
  test(`${domain}: final identity is insufficient until the complete existing receipt decoder succeeds`, async () => {
    const invalid = domain === 'NEED' ? makeTurn({ receipt: { ...needTurn().receipt, authoritative: false } }) : makeTurn({ authoritative: false });
    const h = clientHarness(() => responseEvents(finalEvents(invalid, intent)));
    const result = await h.send(domain, text);
    assert.equal(result.result.ok, false); assert.deepEqual(result.received, []);
    assert.equal(h.requests.length, 1);
  });
  test(`${domain}: wrong schema, invented kind or extra authority field cannot escape`, async () => {
    for (const bad of [{ ...intent, schemaVersion: 'AI_CONVERSATION_INTENT_V2' },
      hint('PUBLISH_NOW', text), { ...intent, authoritative: true }, hint(intent.kind, 'x'.repeat(501))]) {
      const h = clientHarness(() => responseEvents(finalEvents(makeTurn(), bad)));
      const result = await h.send(domain, text);
      assert.equal(result.result.ok, false); assert.deepEqual(result.received, []);
    }
  });
  test(`${domain}: unknown outcome and safe error never hand off or retry the model`, async () => {
    for (const events of [[event(1, 'accepted')], [event(1, 'accepted'), event(2, 'safe_error', { code: 'AI_TURN_NOT_CONFIRMED' })],
      finalEvents(makeTurn(), intent).concat(event(3, 'final', { turn: makeTurn(), conversationIntent: intent }))]) {
      const h = clientHarness(() => responseEvents(events)); const result = await h.send(domain, text);
      assert.equal(result.result.ok, false); assert.deepEqual(result.received, []); assert.equal(h.requests.length, 1);
    }
  });
  test(`${domain}: replaced attempt, other request and pre-final hint are rejected`, async () => {
    for (const bad of [event(2, 'final', { turn: makeTurn(), conversationIntent: intent, attemptId: id(50) }),
      event(2, 'final', { turn: makeTurn(), conversationIntent: intent, clientRequestId: id(51) }),
      event(2, 'text_delta', { text: 'Nacrt', conversationIntent: intent })]) {
      const h = clientHarness(() => responseEvents([event(1, 'accepted'), bad]));
      const result = await h.send(domain, text); assert.equal(result.result.ok, false); assert.deepEqual(result.received, []);
    }
  });
  test(`${domain}: account A-B-A generation and abort fence a late confirmed hint`, async () => {
    for (const mode of ['other_account', 'same_account_new_generation', 'aborted']) {
      const controller = new AbortController();
      const h = clientHarness(({ session }) => {
        if (mode === 'other_account') session.user = { id: id(80) };
        if (mode === 'same_account_new_generation') session.accountRevision += 2;
        if (mode === 'aborted') controller.abort();
        return responseEvents(finalEvents(makeTurn(), intent));
      });
      const result = await h.send(domain, text, { signal: controller.signal });
      assert.equal(result.result.ok, false); assert.deepEqual(result.received, []);
    }
  });
  test(`${domain}: suggestion callback failure does not turn confirmed server success into failure`, async () => {
    const h = clientHarness(() => responseEvents(finalEvents(makeTurn(), intent)));
    const result = await h.send(domain, text, { onHint: () => { throw Error('UI_RETIRED'); } });
    assert.equal(result.result.ok, true); assert.equal(result.received.length, 1);
  });
}

test('transport returns a validated advisory value but never invokes its callback before owned receipt validation', async () => {
  const text = 'Predajem francuski.', intent = {schemaVersion:SCHEMA,kind:'WORKER_OFFER'};
  const h = clientHarness(() => responseEvents(finalEvents(needTurn(), intent)));
  let invoked = 0;
  const response = await h.load('src/data/aiNeedTurnStream.ts').requestAiTurnStream({
    url: 'https://fixture.supabase.co', anonKey: 'public', accessToken: 'fixture-token', conversationId: CONVERSATION,
    clientRequestId: REQUEST, text, current: () => true, deadline: Date.now() + 2000,
    onText() {}, onConversationIntent() { invoked++; },
  });
  assert.equal(invoked, 0); assert.deepEqual(response.conversationIntent, intent); assert.deepEqual(response.data, needTurn());
});

test('intent hint is advisory metadata without a required quote, while its shape stays bounded', () => {
  const { decodeAiConversationIntent } = sourceLoader({})('src/contracts/aiConversationIntent.ts');
  assert.ok(decodeAiConversationIntent(hint('WORKER_OFFER', 'Нудим часове')));
  assert.ok(decodeAiConversationIntent(hint('WORKER_OFFER', 'Nudim časove')));
  assert.ok(decodeAiConversationIntent({schemaVersion:SCHEMA,kind:'WORKER_OFFER'}));
  assert.ok(decodeAiConversationIntent(hint('UNCLEAR', '')));
  assert.ok(decodeAiConversationIntent(hint('CONTINUE', '')));
  assert.ok(decodeAiConversationIntent(hint('QUESTION', '')));
  assert.equal(decodeAiConversationIntent({...hint('QUESTION',''),authorized:true}),null);
});

// These probes execute both complete Edge handlers// These probes execute both complete Edge handlers, their real provider SSE
// decoder and the same guards that form SQL arguments. Only HTTP is fake: no
// provider, SQL mutation, account, paid call or production secrets are used.
function handlerHarness(domain, text, providerOutput, options = {}) {
  const calls = [], logs = [], handlers = [];
  let completedEnvelope = null;
  const singlePass = options.singlePass === true;
  const env = { SUPABASE_URL: 'https://leqcwgzvjsxugfgzdmth.supabase.co',
    SUPABASE_ANON_KEY: 'public-fixture', SUPABASE_SERVICE_ROLE_KEY: 'server-fixture',
    GEMINI_API_KEY: 'provider-fixture', GEMINI_MODEL: 'gemini-3.8-flash', AI_PROVIDER: 'gemini',
    USKOCI_GEMINI_PAID_TEST_ENABLED: 'true', USKOCI_TAXONOMY_DUAL_GEMINI: String(singlePass),
    USKOCI_TAXONOMY_ROLLOUT_SCOPE: 'DEV', USKOCI_TAXONOMY_ALLOWED_PROJECT_REF: 'leqcwgzvjsxugfgzdmth',
    ...(options.areaLookupResult ? { LOCATIONIQ_ACCESS_TOKEN: 'fixture-location-key' } : {}), ...options.env };
  const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { 'content-type': 'application/json' } });
  const processing = domain === 'NEED' ? needTurn({ state: 'PROCESSING', receipt: null }) : workerTurn({ state: 'PROCESSING' });
  const candidate = { displayName: 'QA Fixture', bio: options.bio ?? '', skills: options.skills ?? [],
    location: { operatingCountryCode: 'RS', city: '', radiusKm: 0 },
    availability: { timezone: 'Europe/Belgrade', availableNow: false, rules: [], windows: [] },
    tools: [], vehicles: [], licenses: [], teamCapacity: 1, workAreas: [] };
  const fetchMock = async (url, init = {}) => {
    const parsed = new URL(String(url)), name = parsed.pathname.split('/').at(-1);
    const args = typeof init.body === 'string' ? JSON.parse(init.body) : null;
    calls.push({ url: parsed.origin + parsed.pathname, name, args, headers: new Headers(init.headers) });
    if (parsed.pathname === '/auth/v1/user') return options.authDenied ? json({}, 401) : json({ id: ACCOUNT });
    if (parsed.pathname === '/rest/v1/ai_conversations') return json([{ id: CONVERSATION, account_id: ACCOUNT, fact_schema_version: 'NEED_FACT_V2', status: 'OPEN' }]);
    if (parsed.hostname === 'eu1.locationiq.com' && options.areaLookupResult) return json(options.areaLookupResult);
    if (parsed.hostname === 'generativelanguage.googleapis.com') {
      const correction = parsed.pathname.endsWith(':generateContent');
      assert.equal(calls.filter(call => call.url.startsWith(parsed.origin)).length, correction ? 2 : 1,
        'only the bounded read-only correction may invoke a second model');
      if (correction && options.correctionUnavailable) return json({ error: 'fixture-unavailable' }, 503);
      assert.ok(!correction || typeof options.correctionReply === 'string', 'a correction needs an explicit fixture');
      const output = correction
        ? { assistantMessage: options.correctionReply, claimsSuccessfulSave: options.correctionClaimsSuccessfulSave ?? false }
        : typeof providerOutput === 'function' ? providerOutput(args) : providerOutput;
      const value = { candidates: [{ content: { parts: [{ text: JSON.stringify(output) }] }, finishReason: 'STOP' }],
        usageMetadata: { promptTokenCount: 100, candidatesTokenCount: 30, totalTokenCount: 130 } };
      return parsed.pathname.endsWith(':streamGenerateContent')
        ? new Response('data: ' + JSON.stringify(value) + '\n\n', { headers: { 'content-type': 'text/event-stream' } })
        : json(value);
    }
    if (name === 'rpc_ai_claim_need_turn_v2_service') return json(options.replay ? { turn: needTurn(), claim: null } : {
      turn: processing, claim: { attemptId: ATTEMPT, leaseExpiresAt: new Date(Date.now() + 60_000).toISOString(),
        context: { schemaVersion: 'NEED_FACT_V2', history: options.history ?? [], activeFacts: options.activeFacts ?? [] } },
    });
    if (name === 'rpc_claim_worker_ai_turn_service') return json({ acquired: !options.replay, turn: options.replay ? workerTurn() : processing });
    if (name === 'rpc_read_worker_ai_context_service') return json({ schemaVersion: 'WORKER_PROFILE_V1', accountId: ACCOUNT,
      conversationId: CONVERSATION, status: 'OPEN', stale: false, safety: 'ALLOW', profileStatus: 'DRAFT', revision: options.revision ?? 1, candidate,
      messages: options.history ?? [{ role: 'USER', body: text, id: id(6) }],
      serviceModeContext: options.serviceModeContext ?? { schemaVersion: 'WORKER_SERVICE_MODE_CONTEXT_V1', revision: 1, savedServices: [], draftServices: [], unresolvedServices: candidate.skills },
      ...(options.providerCapacityContext ? { providerCapacityContext: options.providerCapacityContext } : {}) });
    if (name === 'rpc_ai_test_budget_reserve_service') return json({ admitted: true, replay: false, reservationId: id(10), code: 'AI_TEST_RESERVED' });
    if (name === 'rpc_ai_dispatch_need_turn_v2_service') return json(true);
    if (name === 'rpc_dispatch_worker_ai_turn_service') return json({ dispatched: true, turn: processing });
    if (name === 'rpc_taxonomy_fetch_snapshot_v1') {
      if (options.typedCatalog) return json(options.typedCatalog);
      const categories = options.catalog ?? [{ categoryId: id(20), label: 'Fizička pomoć pri selidbi', parentId: null, isLeaf: true, aliases: [], modes: ['ON_SITE'] }];
      return json({ catalogVersion: 1, catalogFingerprint: 'fixture-catalog', count: categories.length, categories });
    }
    if (name === 'rpc_ai_read_first_plan_completion_service') {
      assert.equal(options.completionOutcome, 'LOST_ACK', 'Readback is allowed only in a declared recovery scenario');
      assert.ok(completedEnvelope, 'The fixture must first persist the exact completion');
      return json({ state: 'COMPLETED', envelope: completedEnvelope });
    }
    if (name === 'rpc_ai_test_record_usage_service') return json(true);
    if (['rpc_ai_fail_need_turn_v2_service', 'rpc_fail_worker_ai_turn_service'].includes(name)) return json(true);
    if (['rpc_ai_complete_need_turn_v2_service', 'rpc_ai_complete_need_turn_with_first_plan_service',
      'rpc_complete_worker_ai_turn_service', 'rpc_complete_worker_ai_turn_with_first_plan_service'].includes(name)) {
      if (options.completionFailure) return json({ message: 'FIXTURE_COMPLETION_UNAVAILABLE' }, 503);
      const completed = domain === 'NEED' ? needTurn({ receipt: { ...needTurn().receipt,
        proposedCount: args.p_proposals.length, safety: args.p_safety } }) : workerTurn();
      if (options.malformedReceipt) completed.authoritative = false;
      completedEnvelope = name.includes('first_plan') ? { completion: completed,
        firstPlan: { state: 'RESOLVED', authority: 'CATALOG_ONLY', applicability: 'NOT_EVALUATED' } } : completed;
      if (options.completionOutcome === 'LOST_ACK') throw new Error('FIXTURE_COMMITTED_ACK_LOST');
      return json(completedEnvelope);
    }
    throw new Error('Unexpected external call: ' + parsed.origin + parsed.pathname);
  };
  const load = sourceLoader({}, { Deno: { env: { get: name => env[name] }, serve: handler => handlers.push(handler) },
    fetch: fetchMock, console: Object.fromEntries(['log', 'info', 'warn', 'error'].map(name => [name, (...args) => logs.push(args)])) });
  load(domain === 'NEED' ? 'supabase/functions/uskoci-ai-interview/index.ts' : 'supabase/functions/uskoci-worker-interview/index.ts');
  assert.equal(handlers.length, 1);
  async function run() {
    const response = await handlers[0](new Request(env.SUPABASE_URL + '/functions/v1/fixture', { method: 'POST',
      headers: { Authorization: 'Bearer fixture-account-token', 'Content-Type': 'application/json', Accept: 'text/event-stream',
        ...(options.optOut ? {} : { 'x-uskoci-interview-intent': 'v1' }) },
      body: JSON.stringify({ conversationId: CONVERSATION, clientRequestId: REQUEST, text }) }));
    const raw = await response.text();
    const events = response.headers.get('content-type').includes('text/event-stream')
      ? raw.split('\n\n').filter(Boolean).map(part => JSON.parse(part.slice(6))) : [];
    const writes = calls.filter(call => /rpc_(?:ai_)?complete_(?:need|worker)_/.test(call.name));
    return { status: response.status, events, json: events.length ? null : JSON.parse(raw), calls, writes, logs };
  }
  return { run };
}

function providerNeed(kind, text, patch = {}) {
  return { assistantMessage: 'Proverite sledeći korak.', safety: 'ALLOW',
    facts: [], dialogue: { next: 'ANSWER', questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
    conversationIntent: { kind, evidence: text }, ...patch };
}
function providerWorker(kind, text, patch = {}) {
  return { assistantMessage: 'Proverite sledeći korak.', safety: 'ALLOW', patch: {},
    biographyAction:kind==='WORKER_BIO'?(patch.patch?.bio===''?'CLEAR':'SET'):'UNCHANGED',
    serviceChanges: [], conversationIntent: { kind, evidence: text }, ...patch };
}

test('NEED actual Edge: complete REMOTE draft keeps a genuine scope question through one confirmed turn', async()=>{
  const text='Fotografiju ću poslati onlajn.';
  const reply='Da li želite samo uklanjanje pozadine ili i retuširanje fotografije?';
  const definitions=sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
  const activeFacts=[
    ['need.title','Obrada fotografije'],['need.category','Obrada fotografija'],
    ['need.description','Potrebna je obrada jedne fotografije'],['need.people_needed',1],
    ['need.price_mode','OFFERS'],['need.schedule_kind','REMOTE_ANYTIME'],
    ['need.task_country_code','RS'],['need.task_geography',{mode:'REMOTE'}],['need.handoff',{required:false}],
  ].map(([fact_key,fact_value])=>({fact_key,fact_value,value_type:definitions[fact_key].valueType,
    display_value:typeof fact_value==='object'?JSON.stringify(fact_value):String(fact_value),
    fact_schema_version:'NEED_FACT_V2',status:'CONFIRMED',source:'USER',created_at:'2026-11-10T10:00:00Z'}));
  const before=JSON.stringify(activeFacts);
  const output=args=>providerNeed('CONTINUE',text,{safety:'CLARIFY',assistantMessage:reply,
    dialogue:{next:'ASK',questionKey:'need.description',taskRelation:'CONTINUE',priceUnit:'UNSPECIFIED',schedulePattern:'UNSPECIFIED'},
    ...(args.generationConfig.responseSchema.properties.taxonomyDecisions?{taxonomyDecisions:[]}:{}),
  });
  const result=await handlerHarness('NEED',text,output,{singlePass:true,activeFacts,
    catalog:[{categoryId:id(20),label:'Obrada fotografija',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']}],
  }).run();
  assert.equal(result.status,200,JSON.stringify(result.json));
  assert.equal(result.events.at(-1).kind,'final',JSON.stringify({events:result.events,logs:result.logs,calls:result.calls.map(c=>c.name)}));
  assert.equal(result.events.at(-1).turn.state,'SUCCEEDED');
  assert.equal(result.writes.length,1);
  assert.equal(result.writes[0].args.p_assistant_message,reply);
  assert.equal(result.writes[0].args.p_safety,'CLARIFY'); assert.deepEqual(result.writes[0].args.p_proposals,[]);
  assert.equal(JSON.stringify(activeFacts),before);
  assert.equal(providerCalls(result,'NEED').length,1);
  assert.equal(result.calls.filter(call=>call.name==='rpc_ai_dispatch_need_turn_v2_service').length,1);
  assert.equal(result.calls.filter(call=>call.name==='rpc_ai_test_record_usage_service').length,1);
  assert.equal(result.calls.some(call=>call.name==='rpc_ai_fail_need_turn_v2_service'),false);
});

test('NEED actual Edge: catalog clarification preserves the complete Gemini reply and independent people fact', async()=>{
  const text='Za obradu fotografije treba mi dvoje ljudi; razjasnimo obim posla.';
  const question='Da li želite samo uklanjanje pozadine ili i retuširanje?';
  const reply=`Za obradu fotografije zabeležio sam dvoje ljudi. ${question}`;
  const definitions=sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
  const activeFacts=[['need.category','Obrada fotografija'],['need.task_geography',{mode:'REMOTE'}],
    ['need.handoff',{required:false}]].map(([fact_key,fact_value])=>({fact_key,fact_value,
      value_type:definitions[fact_key].valueType,display_value:typeof fact_value==='object'?JSON.stringify(fact_value):String(fact_value),
      fact_schema_version:'NEED_FACT_V2',status:'CONFIRMED',source:'USER',created_at:'2026-11-10T10:00:00Z'}));
  const output=providerNeed('CONTINUE',text,{
    safety:'CLARIFY',assistantMessage:reply,
    facts:[{key:'need.people_needed',valueJson:'2',displayValue:'2 izvršioca',evidence:'treba mi dvoje ljudi',confidence:1}],
    taxonomyDecisions:[{service:'Obrada fotografija',mode:'REMOTE',action:'NEEDS_CLARIFICATION',
      categoryId:'',parentId:'',proposedPath:[],ambiguityPrompt:question,reason:'Obim obrade zahteva korisnikovo razjašnjenje.'}],
  });
  const result=await handlerHarness('NEED',text,output,{singlePass:true,
    activeFacts,
    catalog:[{categoryId:id(20),label:'Obrada fotografija',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']}],
  }).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({json:result.json,logs:result.logs,calls:result.calls.map(c=>c.name)}));
  assert.equal(result.writes.length,1);
  assert.equal(result.writes[0].args.p_assistant_message,reply);
  assert.equal(result.writes[0].args.p_proposals.find(p=>p.key==='need.people_needed')?.value,2);
  assert.equal(Object.hasOwn(result.writes[0].args,'p_taxonomy_plan'),false);
  assert.equal(providerCalls(result,'NEED').length,1);
});

for(const text of [
  'Ne lektura, treba prevesti tekst na nemački. Ostalo zadržite.',
  'Уместо лектуре, треба превести текст на немачки. Остало задржите.',
])test('NEED actual Edge: natural service correction keeps classification in the same request: '+text, async()=>{
  const definitions=sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
  const activeFacts=[
    ['need.title','Lektura teksta'],['need.category','Lektura'],['need.description','Potrebna je lektura teksta'],
    ['need.people_needed',1],['need.price_mode','MY_PRICE'],['need.price_rsd',1500],['need.price_basis','TOTAL'],
    ['need.schedule_kind','REMOTE_ANYTIME'],['need.task_country_code','RS'],
    ['need.task_geography',{mode:'REMOTE'}],['need.handoff',{required:false}],
  ].map(([fact_key,fact_value])=>({fact_key,fact_value,value_type:definitions[fact_key].valueType,
    display_value:typeof fact_value==='object'?JSON.stringify(fact_value):String(fact_value),
    fact_schema_version:'NEED_FACT_V2',status:'CONFIRMED',source:'USER',created_at:'2026-11-10T10:00:00Z'}));
  const before=JSON.stringify(activeFacts),service='Prevođenje teksta na nemački';
  const output=args=>providerNeed('NEED_EDIT',text,{
    assistantMessage:'U nacrtu je prevod na nemački. Ostali uslovi ostaju isti.',
    dialogue:{next:'ACK',questionKey:'NONE',taskRelation:'CONTINUE',priceUnit:'UNSPECIFIED',schedulePattern:'UNSPECIFIED'},
    facts:[['need.category',service],['need.description','Potrebno je prevesti tekst na nemački']]
      .map(([key,value])=>({key,valueJson:JSON.stringify(value),displayValue:value,confidence:1,evidence:text})),
    ...(args.generationConfig.responseSchema.properties.taxonomyDecisions?{taxonomyDecisions:[{
      service,mode:'REMOTE',action:'REUSE_EXISTING',categoryId:id(21),parentId:'',proposedPath:[],ambiguityPrompt:'',
      reason:'The supplied correction asks for translation into German, not proofreading.',
    }]}:{}),
  });
  const result=await handlerHarness('NEED',text,output,{singlePass:true,activeFacts,catalog:[
    {categoryId:id(20),label:'Lektura',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']},
    {categoryId:id(21),label:'Prevođenje',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']},
  ]}).run();
  const requests=providerCalls(result,'NEED');
  assert.equal(requests.length,1,'classification stays in the original model request');
  assert.ok(requests[0].args.generationConfig.responseSchema.properties.taxonomyDecisions,
    'the existing category must not hide classification from a natural or Cyrillic correction');
  assert.match(JSON.stringify(requests[0].args.systemInstruction),/Prevođenje/);
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.equal(result.writes.length,1);
  const args=result.writes[0].args;
  assert.equal(args.p_taxonomy_plan.proposals[0].service,service);
  assert.equal(args.p_taxonomy_plan.proposals[0].categoryId,id(21));
  assert.equal(args.p_taxonomy_plan.proposals[0].mode,'REMOTE');
  assert.deepEqual(args.p_proposals.map(p=>p.key),['need.category','need.description']);
  assert.equal(JSON.stringify(activeFacts),before);
  assert.equal(result.calls.filter(call=>call.name==='rpc_ai_dispatch_need_turn_v2_service').length,1);
  assert.equal(result.calls.filter(call=>call.name==='rpc_ai_test_record_usage_service').length,1);
});

for (const domain of ['NEED', 'WORKER']) {
  test(`${domain} actual Edge: model-owned safe clarification survives intent write freeze`, async () => {
    const opposite = domain === 'NEED' ? 'WORKER_OFFER' : 'NEED_REQUEST';
    const cases = [
      [opposite, domain === 'NEED' ? 'Nudim časove francuskog.' : 'Treba mi pomoć oko slavine.',
        domain === 'NEED'
          ? 'Razumem da nudite časove. Ovde opisujemo zadatak koji Vam je potreban; šta biste želeli da neko uradi?'
          : 'Razumem da Vam treba pomoć oko slavine. Ovde opisujemo posao koji Vi nudite; šta želite da radite?'],
      ['UNCLEAR', 'Promenio sam mišljenje.', domain === 'NEED'
        ? 'Razumem. Da li želite da promenite termin ovog zadatka?'
        : 'Razumem. Da li želite da promenite opis svog radnog profila?'],
    ];
    for (const [kind, text, reply] of cases) {
      const output = domain === 'NEED'
        ? providerNeed(kind, text, { assistantMessage: reply, claimsUnperformedAction: false,
          facts: [{ key: 'need.price_rsd', valueJson: '1200', displayValue: '1200 RSD', evidence: text, confidence: 1 }] })
        : providerWorker(kind, text, { assistantMessage: reply, claimsUnperformedAction: false,
          patch: { bio: 'Neodobrena izmena' }, serviceChanges: [{ action: 'ADD', service: 'Popravka slavina', replacement: '', evidence: text }] });
      const result = await handlerHarness(domain, text, output).run();
      assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
      assert.equal(result.writes.length, 1);
      const args = result.writes[0].args;
      assert.equal(domain === 'NEED' ? args.p_assistant_message : args.p_output.assistantMessage, reply);
      assert.deepEqual(domain === 'NEED' ? args.p_proposals : args.p_output.patch, domain === 'NEED' ? [] : {});
      assert.equal(providerCalls(result, domain).length, 1, 'safe prose needs no correction call');
      assert.equal(result.calls.some(call => /save_worker|publish_need|activate_worker/.test(call.name)), false);
    }
  });

  test(`${domain} actual Edge: unsafe prose in a question does not discard an independent fact`, async () => {
    const text = domain === 'NEED'
      ? 'Tražim ponude. Kako se objavljuje zadatak?'
      : 'Zovem se Ana. Kako se uređuje radni profil?';
    const question = domain === 'NEED'
      ? 'Kako želite da nastavite sa pripremom zadatka?'
      : 'Koje usluge želite da ponudite?';
    const output = domain === 'NEED'
      ? providerNeed('QUESTION', text, { claimsUnperformedAction: true,
        assistantMessage: `Zadatak je objavljen. ${question}`,
        facts: [{ key: 'need.price_mode', valueJson: '"OFFERS"', displayValue: 'Tražim ponude',
          evidence: 'Tražim ponude', confidence: 1 }] })
      : providerWorker('QUESTION', text, { claimsUnperformedAction: true,
        assistantMessage: `Profil je aktiviran. ${question}`, patch: { displayName: 'Ana' } });
    const result = await handlerHarness(domain, text, output).run();
    assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
    assert.equal(result.writes.length, 1);
    const args = result.writes[0].args;
    assert.equal(domain === 'NEED' ? args.p_assistant_message : args.p_output.assistantMessage, question);
    if (domain === 'NEED') assert.deepEqual(args.p_proposals.map(fact => [fact.key, fact.value]), [['need.price_mode', 'OFFERS']]);
    else assert.equal(args.p_output.patch.displayName, 'Ana');
    assert.equal(providerCalls(result, domain).length, 1,
      'a safe standalone question needs neither a second paid reply nor a template');
    assert.equal(result.calls.some(call => /save_worker|publish_need|activate_worker/.test(call.name)), false);
  });

  test(`${domain} actual Edge: a question with only a false success claim uses one correction or a truthful draft status`, async () => {
    const text = domain === 'NEED'
      ? 'Tražim ponude. Kako se objavljuje zadatak?'
      : 'Zovem se Ana. Kako se uređuje profil?';
    const falseClaim = domain === 'NEED' ? 'Zadatak je objavljen.' : 'Profil je aktiviran.';
    const corrected = domain === 'NEED'
      ? 'Tražićete ponude u nacrtu. Da li želite da nastavite?'
      : 'Ime je u nacrtu. Koju uslugu želite da ponudite?';
    const output = domain === 'NEED'
      ? providerNeed('QUESTION', text, { claimsUnperformedAction: true, assistantMessage: falseClaim,
        facts: [{ key: 'need.price_mode', valueJson: '"OFFERS"', displayValue: 'Tražim ponude',
          evidence: 'Tražim ponude', confidence: 1 }] })
      : providerWorker('QUESTION', text, { claimsUnperformedAction: true,
        assistantMessage: falseClaim, patch: { displayName: 'Ana' } });
    for (const correctionMode of ['SAFE', 'UNSAFE', 'UNAVAILABLE']) {
      const correctionClaimsSuccessfulSave = correctionMode === 'UNSAFE';
      const result = await handlerHarness(domain, text, output,
        { correctionReply: corrected, correctionClaimsSuccessfulSave,
          correctionUnavailable: correctionMode === 'UNAVAILABLE' }).run();
      assert.equal(providerCalls(result, domain).length, 1);
      assert.equal(result.calls.filter(call => call.name.endsWith(':generateContent')).length, 1,
        'there is exactly one bounded correction, never a model retry loop');
      assert.equal(result.events.at(-1)?.kind, 'final');
      assert.equal(result.writes.length, 1);
      const args = result.writes[0].args;
      const persisted = domain === 'NEED' ? args.p_assistant_message : args.p_output.assistantMessage;
      if (correctionMode !== 'SAFE') {
        assert.match(persisted, /odgovor trenutno nije dostupan/);
        assert.match(persisted, /nacrtu/);
        assert.match(persisted, domain === 'NEED' ? /Pregledajte nacrt pre objave/ : /Pregledajte nacrt pre potvrde/);
        assert.doesNotMatch(persisted, /Zadatak nije objavljen|profil nije potvrđen ni aktiviran/,
          'draft recovery does not claim the prior live task or profile is inactive');
        assert.equal(result.events.some(event => event.kind === 'text_delta' &&
          String(event.text ?? '').includes(falseClaim)), false, 'the original false claim is never streamed');
      } else assert.equal(persisted, corrected);
      if (domain === 'NEED') assert.deepEqual(args.p_proposals.map(fact => [fact.key, fact.value]), [['need.price_mode', 'OFFERS']]);
      else assert.equal(args.p_output.patch.displayName, 'Ana');
    }
  });

  test(`${domain} actual Edge: failed correction without a valid draft delta keeps the technical error`, async () => {
    const text = domain === 'NEED' ? 'Kako se objavljuje zadatak?' : 'Kako se aktivira profil?';
    const falseClaim = domain === 'NEED' ? 'Zadatak je objavljen.' : 'Profil je aktiviran.';
    const output = domain === 'NEED'
      ? providerNeed('QUESTION', text, { claimsUnperformedAction: true, assistantMessage: falseClaim })
      : providerWorker('QUESTION', text, { claimsUnperformedAction: true, assistantMessage: falseClaim });
    const result = await handlerHarness(domain, text, output,
      { correctionReply: falseClaim, correctionClaimsSuccessfulSave: true }).run();
    assert.equal(result.events.at(-1)?.kind, 'safe_error');
    assert.equal(result.writes.length, 0);
    assert.equal(result.events.some(event => event.kind === 'text_delta' &&
      String(event.text ?? '').includes(falseClaim)), false);
  });

  test(`${domain} actual Edge: claimed unperformed action and old schema keep the safe local reply`, async () => {
    const kind = domain === 'NEED' ? 'WORKER_OFFER' : 'NEED_REQUEST';
    const text = domain === 'NEED' ? 'Nudim časove francuskog.' : 'Treba mi pomoć oko slavine.';
    const falseClaim = domain === 'NEED' ? 'Zadatak je objavljen.' : 'Profil je sačuvan i aktiviran.';
    for (const claim of [true, undefined]) {
      const patch = { assistantMessage: falseClaim, ...(claim === undefined ? {} : { claimsUnperformedAction: claim }) };
      const output = domain === 'NEED' ? providerNeed(kind, text, patch) : providerWorker(kind, text, patch);
      const result = await handlerHarness(domain, text, output).run();
      assert.equal(result.events.at(-1)?.kind, 'final');
      const args = result.writes[0].args;
      const persisted = domain === 'NEED' ? args.p_assistant_message : args.p_output.assistantMessage;
      assert.doesNotMatch(persisted, /objavljen|sačuvan|aktiviran/);
      assert.deepEqual(domain === 'NEED' ? args.p_proposals : args.p_output.patch, domain === 'NEED' ? [] : {});
      assert.equal(providerCalls(result, domain).length, 1);
    }
  });

  test(`${domain} actual Edge: a claimed action receives one bounded natural correction without writes`, async () => {
    const kind = domain === 'NEED' ? 'WORKER_OFFER' : 'NEED_REQUEST';
    const text = domain === 'NEED' ? 'Nudim časove francuskog.' : 'Treba mi pomoć oko slavine.';
    const falseClaim = domain === 'NEED' ? 'Zadatak je objavljen.' : 'Profil je sačuvan i aktiviran.';
    const corrected = domain === 'NEED'
      ? 'Razumem da nudite časove. Šta Vam je potrebno da druga osoba uradi u ovom zadatku?'
      : 'Razumem da tražite pomoć. Koju uslugu Vi želite da ponudite u radnom profilu?';
    const output = domain === 'NEED'
      ? providerNeed(kind, text, { assistantMessage: falseClaim, claimsUnperformedAction: true,
          facts: [{ key: 'need.price_rsd', valueJson: '1200', displayValue: '1200 RSD', evidence: text, confidence: 1 }] })
      : providerWorker(kind, text, { assistantMessage: falseClaim, claimsUnperformedAction: true,
          patch: { bio: 'Neodobren opis' } });
    for (const correctionClaimsSuccessfulSave of [false, true]) {
      const result = await handlerHarness(domain, text, output,
        { correctionReply: corrected, correctionClaimsSuccessfulSave }).run();
      assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
      assert.equal(result.writes.length, 1);
      const args = result.writes[0].args;
      const persisted = domain === 'NEED' ? args.p_assistant_message : args.p_output.assistantMessage;
      assert.equal(persisted, correctionClaimsSuccessfulSave
        ? domain === 'NEED' ? 'Koji zadatak Vam je potreban?' : 'Koju uslugu želite da ponudite?'
        : corrected);
      assert.deepEqual(domain === 'NEED' ? args.p_proposals : args.p_output.patch, domain === 'NEED' ? [] : {});
      assert.equal(result.calls.filter(call => call.url.includes('generativelanguage.googleapis.com')).length, 2);
      assert.equal(result.calls.filter(call => call.name === 'rpc_ai_test_budget_reserve_service').length, 2);
      assert.equal(result.calls.some(call => /save_worker|publish_need|activate_worker/.test(call.name)), false);
      const correctionRequest = result.calls.find(call => call.name.endsWith(':generateContent')).args;
      assert.match(JSON.stringify(correctionRequest.systemInstruction), /nije (?:izmenila|objavila|sačuvala|aktivirala)|nije ga sačuvala/);
      assert.deepEqual(correctionRequest.generationConfig.responseSchema.required, ['assistantMessage', 'claimsSuccessfulSave']);
    }
  });

  test(`${domain} actual Edge: opposite, mixed, pure questions and unclear intent freeze malicious provider writes before SQL`, async () => {
    const cases = domain === 'NEED'
      ? [['WORKER_OFFER', 'Predajem francuski preko interneta.'], ['WORKER_ADD_SERVICE', 'Додај и кошење траве.'],
        ['MIXED', 'Nudim prevoz, ali treba mi pomoć za utovar.'], ['QUESTION', 'Da li ovde mogu da nudim prevoz?'], ['UNCLEAR', 'Promenio sam mišljenje.']]
      : [['NEED_REQUEST', 'Треба ми неко да поправи славину.'], ['NEED_EDIT', 'Promenite termin zadatka.'],
        ['MIXED', 'Radim prevoz, ali trebaju mi dvojica za utovar.'], ['QUESTION', 'Kako radi prijava za zadatak?'], ['UNCLEAR', 'Promenio sam mišljenje.']];
    for (const [kind, text] of cases) {
      const output = domain === 'NEED' ? providerNeed(kind, text, { facts: [{ key: 'need.price_rsd', valueJson: '1200', displayValue: '1200 RSD', evidence: text, confidence: 1 }], taxonomyDecisions: [{ invented: true }] })
        : providerWorker(kind, text, { patch: { availability: { availableNow: true }, skills: ['Prevoz kombijem'], bio: 'Imam kombi.',
          areaRequests: [{ invalidProviderArea: true }] }, serviceChanges: [{ action: 'ADD', service: 'Prevoz kombijem', replacement: '', evidence: text }],
          serviceModeChangesJson: '[{"invented":true}]', taxonomyDecisions: [{ invented: true }] });
      const result = await handlerHarness(domain, text, output, { singlePass: true }).run();
      assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ kind, events: result.events, logs: result.logs }));
      assert.equal(result.writes.length, 1);
      const args = result.writes[0].args;
      assert.deepEqual(domain === 'NEED' ? args.p_proposals : args.p_output.patch, domain === 'NEED' ? [] : {});
      assert.equal(Object.hasOwn(args, 'p_taxonomy_plan'), false);
      assert.equal(providerCalls(result,domain).length,1);
      assert.equal(result.calls.filter(call => /dispatch.*turn/.test(call.name)).length, 1);
      assert.equal(result.calls.some(call => /locationiq|geocod|resolve.*area|apply_legacy/.test(call.url)), false);
      if (kind.startsWith(domain === 'NEED' ? 'WORKER_' : 'NEED_')) {
        assert.equal(Object.hasOwn(result.events.at(-1), 'conversationIntent'), false, 'legacy client must not receive an opposite-role navigation hint');
      } else assert.deepEqual(result.events.at(-1).conversationIntent, hint(kind, text));
    }
  });

  test(`${domain} actual Edge: old client wire and durable replay do not invent a semantic receipt`, async () => {
    const text = domain === 'NEED' ? 'Nudim časove francuskog.' : 'Treba mi pomoć za selidbu.';
    const kind = domain === 'NEED' ? 'WORKER_OFFER' : 'NEED_REQUEST';
    const provider = domain === 'NEED' ? providerNeed(kind, text) : providerWorker(kind, text);
    const old = await handlerHarness(domain, text, provider, { optOut: true }).run();
    assert.equal(old.events.at(-1)?.kind, 'final', JSON.stringify(old));
    assert.equal(Object.hasOwn(old.events.at(-1), 'conversationIntent'), false);
    const replay = await handlerHarness(domain, text, provider, { replay: true }).run();
    assert.equal(replay.status, 200); assert.deepEqual(replay.json, domain === 'NEED' ? needTurn() : workerTurn());
    assert.equal(replay.calls.some(call => /:(?:stream)?generateContent|dispatch|complete|budget/.test(call.name)), false);
  });

  test(`${domain} actual Edge: missing intent and safety holds cannot create facts or handoff authority`, async () => {
    const text = 'Novi zahtev za proveru.';
    for (const safety of ['ALLOW', 'REVIEW', 'BLOCK']) {
      const output = domain === 'NEED' ? providerNeed('WORKER_OFFER', text, { safety }) : providerWorker('NEED_REQUEST', text, { safety });
      if (safety === 'ALLOW') delete output.conversationIntent;
      const result = await handlerHarness(domain, text, output).run();
      assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
      assert.equal(Object.hasOwn(result.events.at(-1), 'conversationIntent'), false);
      const args = result.writes[0].args;
      assert.deepEqual(domain === 'NEED' ? args.p_proposals : args.p_output.patch, domain === 'NEED' ? [] : {});
      assert.equal(domain === 'NEED' ? args.p_safety : args.p_output.safety, safety === 'ALLOW' ? 'CLARIFY' : safety);
    }
  });

  test(`${domain} actual Edge: provider success plus failed completion has one dispatch and no final hint`, async () => {
    const text = domain === 'NEED' ? 'Predajem francuski.' : 'Treba mi majstor.';
    const provider = domain === 'NEED' ? providerNeed('WORKER_OFFER', text) : providerWorker('NEED_REQUEST', text);
    const result = await handlerHarness(domain, text, provider, { completionFailure: true }).run();
    assert.equal(result.events.at(-1)?.kind, 'safe_error');
    assert.equal(result.events.some(event => event.conversationIntent || event.kind === 'final'), false);
    assert.equal(providerCalls(result,domain).length,1);
    assert.equal(result.calls.filter(call => /dispatch.*turn/.test(call.name)).length, 1);
    assert.equal(result.calls.filter(call => /fail.*turn/.test(call.name)).length, 1);
    assert.equal(result.calls.some(call => /release_unused/.test(call.name)), false);
    assert.equal(result.calls.filter(call => call.name === 'rpc_ai_test_record_usage_service').length, 1);
  });
}

test('Worker actual Edge: ADD, REMOVE and scoped REPLACE preserve every unrelated saved service and never infer a van', async () => {
  const cases = [
    { text: 'Takođe popravljam slavine.', kind: 'WORKER_ADD_SERVICE', base: ['Prevoz', 'Utovar'], action: 'ADD', service: 'Popravka slavina', replacement: '', expected: ['Prevoz', 'Utovar', 'Popravka slavina'] },
    { text: 'Сада радим и преводе.', kind: 'WORKER_ADD_SERVICE', base: ['Košenje trave'], action: 'ADD', service: 'Prevođenje', replacement: '', expected: ['Košenje trave', 'Prevođenje'] },
    { text: 'Više ne radim selidbe.', kind: 'WORKER_REMOVE_SERVICE', base: ['Selidbe', 'Košenje trave'], action: 'REMOVE', service: 'Selidbe', replacement: '', expected: ['Košenje trave'] },
    { text: 'Prevoz radim, ali utovar više ne.', kind: 'WORKER_EDIT_SERVICE', base: ['Prevoz sa utovarom', 'Košenje trave'], action: 'REPLACE', service: 'Prevoz sa utovarom', replacement: 'Prevoz bez utovara', expected: ['Prevoz bez utovara', 'Košenje trave'] },
    { text: 'Mogu da nosim nameštaj, nemam kombi.', kind: 'WORKER_OFFER', base: [], action: 'ADD', service: 'Fizička pomoć pri selidbi', replacement: '', expected: ['Fizička pomoć pri selidbi'] },
  ];
  for (const c of cases) {
    const output = providerWorker(c.kind, c.text, { serviceChanges: [{ action: c.action, service: c.service, replacement: c.replacement }],
      taxonomyDecisions: [], serviceModeChangesJson: '[]' });
    const result = await handlerHarness('WORKER', c.text, output, { skills: c.base, singlePass: true }).run();
    assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
    assert.deepEqual(result.writes[0].args.p_output.patch, { skills: c.expected });
    assert.equal(result.calls.filter(call => /streamGenerateContent/.test(call.name)).length, 1);
    const modelInput = result.calls.find(call => /streamGenerateContent/.test(call.name)).args;
    for (const key of ['conversationIntent', 'serviceChanges', 'taxonomyDecisions', 'serviceModeChangesJson'])
      assert.ok(modelInput.generationConfig.responseSchema.required.includes(key), 'Natural edits get the complete schema: ' + key);
    assert.deepEqual(modelInput.generationConfig.responseSchema.properties.serviceChanges.items.required,
      ['action','service','replacement']);
    assert.deepEqual(modelInput.generationConfig.responseSchema.properties.conversationIntent.required,['kind']);
    assert.ok(modelInput.systemInstruction.parts.some(part => part.text.includes(id(20))), 'The same single model call receives the actual complete catalog');
  }
});

// The earlier mutation corpus intentionally left every service unresolved. The
// cases below reach the actual single-pass builder and first-plan writer, with
// owned saved/draft bindings. SQL and provider boundaries remain fixtures.
const mutationCatalog = [
  { categoryId: id(20), label: 'Fizička pomoć pri selidbi', parentId: null, isLeaf: true, aliases: [], modes: ['ON_SITE'] },
  { categoryId: id(21), label: 'Lektura tekstova', parentId: null, isLeaf: true, aliases: [], modes: ['REMOTE', 'ON_SITE'] },
  { categoryId: id(22), label: 'Košenje trave', parentId: null, isLeaf: true, aliases: [], modes: ['ON_SITE'] },
  { categoryId: id(23), label: 'Selidbe sa prevozom', parentId: null, isLeaf: true, aliases: [], modes: ['ON_SITE'] },
];
const binding = (service, mode, categoryId, handoff) => ({ service, mode, categoryId, ...(handoff ? { handoff } : {}) });
const modeContext = (savedServices, draftServices = [], unresolvedServices = []) => ({
  schemaVersion: 'WORKER_SERVICE_MODE_CONTEXT_V1', revision: 1, savedServices, draftServices, unresolvedServices,
});
const reuseDecision = (service, mode, categoryId) => ({ service, mode, categoryId, action: 'REUSE_EXISTING',
  parentId: '', proposedPath: [], ambiguityPrompt: '', reason: 'Ista konkretna usluga i način rada u važećem katalogu.' });
const planBindings = result => result.writes[0].args.p_taxonomy_plan?.proposals.map(proposal =>
  binding(proposal.service, proposal.mode, proposal.categoryId, proposal.handoff));
const assertOnePaidAttempt = result => {
  assert.equal(result.calls.filter(call => /:(?:generateContent|streamGenerateContent)$/.test(call.name)).length, 1);
  assert.equal(result.calls.filter(call => /dispatch.*turn/.test(call.name)).length, 1);
  assert.equal(result.calls.filter(call => call.name === 'rpc_ai_test_budget_reserve_service').length, 1);
  assert.equal(result.calls.filter(call => call.name === 'rpc_ai_test_record_usage_service').length, 1);
  assert.equal(result.calls.some(call => /(?:publish|activate|save_worker|release_unused)/.test(call.name)), false);
};

test('Worker actual Edge: invalid provider capacity does not pay for a discarded area clarification', async () => {
  const service = 'Lektura tekstova', text = 'Radim u Nepoznatom Mestu.';
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_AREA', text, {
    patch: { areaRequests: [{ kind: 'CITY', countryCode: 'RS', query: 'Nepoznato Mesto', radiusKm: null }] },
    serviceModeChangesJson: '[]', taxonomyDecisions: [],
    providerCapacityChangesJson: JSON.stringify([{ service, capacity: 'PRIVATE', evidence: 'Lektura privatno.' }]),
  }), { singlePass: true, skills: [service], catalog: mutationCatalog,
    serviceModeContext: modeContext([binding(service, 'REMOTE', id(21), { required: false })]),
    providerCapacityContext: { schemaVersion: 'WORKER_PROVIDER_CAPACITY_CONTEXT_V1', revision: 1,
      services: [{ service, categoryId: id(21), capacity: 'UNKNOWN', previousRevision: 0 }] },
    areaLookupResult: [], correctionReply: 'Koje mesto ste mislili?' }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.match(result.writes[0].args.p_output.assistantMessage, /privatno ili poslovno/);
  assert.deepEqual(result.writes[0].args.p_output.patch, {}, 'neither unconfirmed area nor biography is saved');
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: invalid provider capacity does not pay for a discarded mode clarification', async () => {
  const service = 'Lektura tekstova', text = 'Lekturu sada radim na lokaciji.';
  const result = await handlerHarness('WORKER', text, providerWorker('CORRECTION', text, {
    serviceModeChangesJson: JSON.stringify([{ service, modes: ['REMOTE'] }, { service, modes: ['ON_SITE'] }]),
    taxonomyDecisions: [reuseDecision(service, 'ON_SITE', id(21))],
    providerCapacityChangesJson: JSON.stringify([{ service, capacity: 'PRIVATE', evidence: 'Lektura privatno.' }]),
  }), { singlePass: true, skills: [service], catalog: mutationCatalog,
    serviceModeContext: modeContext([binding(service, 'REMOTE', id(21), { required: false })]),
    providerCapacityContext: { schemaVersion: 'WORKER_PROVIDER_CAPACITY_CONTEXT_V1', revision: 1,
      services: [{ service, categoryId: id(21), capacity: 'UNKNOWN', previousRevision: 0 }] },
    correctionReply: 'Koji način rada ste mislili?' }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.match(result.writes[0].args.p_output.assistantMessage, /privatno ili poslovno/);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: rejected service edit keeps an independent declaration for an owned service', async () => {
  const service = 'Lektura tekstova';
  const text = 'Lekturu nudim privatno. Dodajte i programiranje.';
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_ADD_SERVICE', text, {
    patch: { displayName: 'Ana' },
    serviceChanges: [{ action: 'ADD', service: 'Programiranje', replacement: 'Nevažeće' }],
    serviceModeChangesJson: '[]', taxonomyDecisions: [],
    providerCapacityChangesJson: JSON.stringify([{ service, capacity: 'PRIVATE', evidence: 'Lekturu nudim privatno.' }]),
  }), { singlePass: true, skills: [service], catalog: mutationCatalog,
    serviceModeContext: modeContext([binding(service, 'REMOTE', id(21), { required: false })]),
    providerCapacityContext: { schemaVersion: 'WORKER_PROVIDER_CAPACITY_CONTEXT_V1', revision: 1,
      services: [{ service, categoryId: id(21), capacity: 'UNKNOWN', previousRevision: 0 }] },
  }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.equal(result.writes.length, 1);
  assert.deepEqual(result.writes[0].args.p_output.patch, { displayName: 'Ana' });
  assert.deepEqual(result.writes[0].args.p_output.providerCapacityChanges, [{
    service, capacity: 'PRIVATE', evidence: 'Lekturu nudim privatno.', categoryId: id(21), previousRevision: 0,
  }]);
  assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
});

test('Worker actual Edge: rejected service retains an explicitly accepted independent biography',async()=>{
  const text='Dodajte programiranje. Moj opis neka bude: Pouzdana sam i tačna.';
  const bio='Pouzdana sam i tačna.';
  const result=await handlerHarness('WORKER',text,providerWorker('WORKER_ADD_SERVICE',text,{
    biographyAction:'SET',patch:{bio,displayName:'Ana'},
    serviceChanges:[{action:'ADD',service:'Programiranje',replacement:'Nevažeće'}],
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[],catalog:mutationCatalog,bio:'Stari opis.'}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.equal(result.writes.length,1);
  assert.equal(result.writes[0].args.p_output.safety,'CLARIFY');
  assert.deepEqual(result.writes[0].args.p_output.patch,{bio,displayName:'Ana'});
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: rejected new service cannot receive a capacity declaration', async () => {
  const service = 'Lektura tekstova';
  const text = 'Dodajte programiranje, nudim ga privatno.';
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_ADD_SERVICE', text, {
    serviceChanges: [{ action: 'ADD', service: 'Programiranje', replacement: 'Nevažeće' }],
    serviceModeChangesJson: '[]', taxonomyDecisions: [],
    providerCapacityChangesJson: JSON.stringify([{ service: 'Programiranje', capacity: 'PRIVATE', evidence: 'nudim ga privatno' }]),
  }), { singlePass: true, skills: [service], catalog: mutationCatalog,
    serviceModeContext: modeContext([binding(service, 'REMOTE', id(21), { required: false })]),
    providerCapacityContext: { schemaVersion: 'WORKER_PROVIDER_CAPACITY_CONTEXT_V1', revision: 1,
      services: [{ service, categoryId: id(21), capacity: 'UNKNOWN', previousRevision: 0 }] },
  }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.equal(result.writes.length, 1);
  assert.deepEqual(result.writes[0].args.p_output.patch, {});
  assert.deepEqual(result.writes[0].args.p_output.providerCapacityChanges, []);
  assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
});

test('Worker actual Edge: invalid area shape keeps an independent name edit', async () => {
  const text = 'Ime neka bude Ana. Radiću u više mesta.';
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_AREA', text, {
    patch: { displayName: 'Ana', areaRequests: [] },
    serviceModeChangesJson: '[]', taxonomyDecisions: [],
  }), { singlePass: true, skills: [], correctionReply: 'Područje nije prihvaćeno. Koja mesta ste mislili?' }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.equal(result.writes.length, 1);
  assert.equal(result.writes[0].args.p_output.safety, 'CLARIFY');
  assert.deepEqual(result.writes[0].args.p_output.patch, { displayName: 'Ana' });
  assert.equal(result.writes[0].args.p_output.assistantMessage, 'Područje rada nije promenjeno. Predlog područja nije mogao da se proveri; pokušajte ponovo.');
  assert.equal(result.calls.some(call => /locationiq/i.test(call.url)), false);
  assert.equal(result.calls.filter(call => call.name.endsWith(':streamGenerateContent')).length, 1);
  assert.equal(result.calls.filter(call => call.name.endsWith(':generateContent')).length, 0,
    'a malformed area proposal must not trigger a second Gemini call');
});

test('Worker actual Edge: rejected area retains an explicitly accepted independent biography',async()=>{
  const text='Moj opis neka bude: Pouzdana sam i tačna. Radim na više mesta.';
  const bio='Pouzdana sam i tačna.';
  const result=await handlerHarness('WORKER',text,providerWorker('WORKER_AREA',text,{
    biographyAction:'SET',patch:{bio,areaRequests:[]},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[],bio:'Stari opis.',correctionReply:'Koja mesta ste mislili?'}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.equal(result.writes.length,1);
  assert.equal(result.writes[0].args.p_output.safety,'CLARIFY');
  assert.deepEqual(result.writes[0].args.p_output.patch,{bio});
  assert.equal(result.writes[0].args.p_output.assistantMessage,
    'Područje rada nije promenjeno. Predlog područja nije mogao da se proveri; pokušajte ponovo.');
  assert.equal(result.calls.filter(call=>call.name.endsWith(':streamGenerateContent')).length,1);
  assert.equal(result.calls.filter(call=>call.name.endsWith(':generateContent')).length,0,
    'a malformed area proposal must not trigger a second Gemini call');
});

test('Worker actual Edge: catalog clarification preserves Gemini’s complete reply and admitted service edit',async()=>{
  const text='Nudim pomoć pri selidbi na lokaciji, ali nemam kombi.';
  const service='Fizička pomoć pri selidbi';
  const question='Da li nudite samo nošenje stvari ili i organizaciju selidbe?';
  const reply=`Razumem da nemate kombi. ${question}`;
  const output=providerWorker('WORKER_ADD_SERVICE',text,{
    assistantMessage:reply,
    serviceChanges:[{action:'ADD',service,replacement:'',evidence:text}],
    serviceModeChangesJson:JSON.stringify([{service,modes:['ON_SITE']}]),
    taxonomyDecisions:[{service,mode:'ON_SITE',action:'NEEDS_CLARIFICATION',categoryId:'',parentId:'',
      proposedPath:[],ambiguityPrompt:question,reason:'Obim fizičke pomoći pri selidbi treba razjasniti.'}],
  });
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[],
    serviceModeContext:modeContext([],[],[]),catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify(result.logs));
  assert.equal(result.writes.length,1);
  assert.equal(result.writes[0].args.p_output.assistantMessage,reply);
  assert.deepEqual(result.writes[0].args.p_output.patch.skills,[service]);
  assert.equal(Object.hasOwn(result.writes[0].args,'p_taxonomy_plan'),false);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: false Save receives bounded correction without dropping an independent draft edit',async()=>{
  const text='Promenite ime u Ana.';
  const correctionReply='Ime u nacrtu je Ana. Profil možete potvrditi u pregledu.';
  const service='Lektura',saved=binding(service,'REMOTE',id(21),{required:false});
  for(const skills of [[],[service]]) for(const claim of [true,false]) for(const correctionFails of claim?[false,true]:[false]) {
    const reply=claim?'Profil je sačuvan i aktiviran.':'Profil nije sačuvan niti aktiviran. Potrebna je Vaša potvrda.';
    const output=providerWorker('CONTINUE',text,{assistantMessage:reply,claimsUnperformedAction:claim,patch:{displayName:'Ana'},
      serviceModeChangesJson:'[]',taxonomyDecisions:[]});
    const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills,catalog:mutationCatalog,
      serviceModeContext:modeContext(skills.length?[saved]:[]),correctionReply,
      correctionClaimsSuccessfulSave:correctionFails}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify(result.logs));
    assert.equal(result.writes.length,1);
    const persisted=result.writes[0].args.p_output.assistantMessage;
    if(correctionFails) {
      assert.match(persisted,/odgovor trenutno nije dostupan/);
      assert.match(persisted,/nacrtu/);
      assert.match(persisted,/Pregledajte nacrt pre potvrde/);
      assert.doesNotMatch(persisted,/profil nije potvrđen ni aktiviran/);
      assert.equal(result.events.some(event=>event.kind==='text_delta' && String(event.text??'').includes(reply)),false,
        'the original false claim is never streamed');
    } else assert.equal(persisted,claim?correctionReply:reply);
    assert.equal(result.writes[0].args.p_output.patch.displayName,'Ana');
    const provider=result.calls.filter(call=>/:(?:generateContent|streamGenerateContent)$/.test(call.name));
    assert.equal(provider.length,claim?2:1);
    assert.equal(result.calls.filter(call=>/dispatch.*turn/.test(call.name)).length,1);
    assert.equal(result.calls.some(call=>/publish|activate|save_worker/.test(call.name)),false);
    if(claim){
      assert.match(provider[1].args.systemInstruction.parts[0].text,/Nezavisno validni predlozi/);
      assert.doesNotMatch(provider[1].args.systemInstruction.parts[0].text,/ova poruka nije izmenila radni profil/);
    }
  }
});

test('Worker actual Edge: adding work preserves the model question and accepts a short mode answer', async () => {
  const text='Želim da dodam izradu PowerPoint prezentacija onlajn I pomoć pri nošnju stvari pri selidbi. Nemam kombi. Postojeće usluge zadržite.';
  const old=['Kurirske dostave','Nabavka i kupovina','Fizička pomoć','Košenje trave','Utovar i istovar'];
  const digital='Izrada PowerPoint prezentacija',physical='Pomoć pri nošenju stvari pri selidbi';
  const catalog=[...mutationCatalog,
    {categoryId:id(24),label:digital,parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']},
    {categoryId:id(25),label:'Kurirske dostave',parentId:null,isLeaf:true,aliases:[],modes:['ON_SITE']}];
  const output=providerWorker('WORKER_ADD_SERVICE',text,{
    assistantMessage:'Dodate su obe usluge u nacrt. Kurirske dostave radite na lokaciji ili na daljinu?',
    patch:{bio:'Izrađujem prezentacije onlajn i nosim stvari pri selidbi. Nemam kombi.'},
    serviceChanges:[digital,physical].map(service=>({action:'ADD',service,replacement:'',evidence:text})),
    serviceModeChangesJson:JSON.stringify([{service:digital,modes:['REMOTE'],handoff:{required:false}},
      {service:physical,modes:['ON_SITE']}]),
    taxonomyDecisions:[reuseDecision(digital,'REMOTE',id(24)),reuseDecision(physical,'ON_SITE',id(20))],
  });
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:old,
    serviceModeContext:modeContext([],[],old),catalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  const saved=result.writes[0].args.p_output;
  assert.deepEqual(saved.patch.skills,[...old,digital,physical]);
  assert.equal(Object.hasOwn(saved.patch,'bio'),false,'The user did not yet approve a public description.');
  assert.equal(Object.hasOwn(saved.patch,'vehicles'),false);
  // With the unapproved biography withheld, the model's service confirmation
  // and genuine missing-mode question remain intact.
  assert.equal(saved.assistantMessage,output.assistantMessage);
  const newBindings=[binding(digital,'REMOTE',id(24),{required:false}),binding(physical,'ON_SITE',id(20))];
  assert.deepEqual(planBindings(result),newBindings,'Missing legacy choices do not erase independently supported new work');
  assertOnePaidAttempt(result);

  const reply='Na lokaciji.';
  const continuation=providerWorker('CONTINUE','',{
    assistantMessage:'U redu. Kako obavljate nabavku i kupovinu?',
    serviceModeChangesJson:JSON.stringify([{service:old[0],modes:['ON_SITE']}]),
    taxonomyDecisions:[reuseDecision(old[0],'ON_SITE',id(25))],
  });
  const next=await handlerHarness('WORKER',reply,continuation,{singlePass:true,skills:[...old,digital,physical],
    history:[{role:'USER',body:text},{role:'ASSISTANT',body:saved.assistantMessage},{role:'USER',body:reply}],
    serviceModeContext:modeContext([],newBindings,old),catalog}).run();
  assert.equal(next.events.at(-1)?.kind,'final',JSON.stringify({events:next.events,logs:next.logs}));
  assert.deepEqual(planBindings(next),[binding(old[0],'ON_SITE',id(25)),...newBindings]);
  assert.equal(next.writes[0].args.p_output.assistantMessage,continuation.assistantMessage);
  assertOnePaidAttempt(next);
});

test('Worker actual Edge: a current replacement is classified without replaying old unresolved modes', async () => {
  const capture=JSON.parse(fs.readFileSync(path.join(ROOT,'scripts/sql/worker_catalog_conflict_20261109.preimage.json'),'utf8'));
  const old=capture.proposals.map(p=>p.service);
  const earlier='Prezentacije radim samo onlajn. Sve ostale navedene usluge radim isključivo na terenu u Novom Sadu. Nemam vozilo. Dostupan sam radnim danima od 9 do 17.';
  const text='Pod fizičkim poslovima mislim na ručno iznošenje kutija i nošenje nameštaja, bez prevoza. Sve ostale usluge i podatke zadržite.';
  const replacement='Ručno iznošenje kutija i nošenje nameštaja bez prevoza';
  const skills=old.map((service,i)=>i===2?replacement:service);
  const catalog=capture.catalog.categories.map(c=>({categoryId:c.id,label:c.label,parentId:c.parent_id,
    isLeaf:!capture.catalog.categories.some(child=>child.parent_id===c.id),aliases:[],
    modes:capture.catalog.modes.filter(m=>m.category_id===c.id).map(m=>m.execution_scope)}));
  const decision=reuseDecision(replacement,capture.proposals[2].mode,capture.proposals[6].categoryId);
  const output=providerWorker('WORKER_EDIT_SERVICE',text,{
    serviceChanges:[{action:'REPLACE',service:old[2],replacement,evidence:text}],
    serviceModeChangesJson:JSON.stringify([{service:replacement,modes:[capture.proposals[2].mode]}]),
    taxonomyDecisions:[decision],
  });
  const result=await handlerHarness('WORKER',text,args=>{
    const sent=JSON.stringify(args);
    assert.ok(sent.includes(earlier),'The original owned USER answer reaches the one provider call');
    assert.match(sent,/Do not replay historical choices during unrelated edits/);
    return output;
  },{singlePass:true,skills:old,revision:3,catalog,
    serviceModeContext:{...modeContext([],[],old),revision:3},
    history:[{role:'USER',body:earlier},{role:'ASSISTANT',body:'Hvala, sve sam zapisao 🙂 Pregled još nije spreman, ali ne morate ništa da ponavljate.'},
      {role:'USER',body:text}]}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{skills});
  assert.deepEqual(planBindings(result),[binding(replacement,decision.mode,decision.categoryId)]);
  assert.equal(result.writes[0].args.p_taxonomy_plan.proposals.length,1);
  assert.equal(result.writes[0].args.p_taxonomy_plan.anchors.some(a=>a.categoryId===capture.proposals[2].categoryId),false,
    'The old broad or rejected category is not inherited by the replacement');
  assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage,/Da li uslugu|na lokaciji, onlajn ili na oba/);
  assert.equal(result.writes[0].args.p_output.assistantMessage,output.assistantMessage);
  assertOnePaidAttempt(result);
  // Controlled model output proves the Edge contract, not natural model accuracy
  // or SQL readiness; the neutral prose never claims that the profile was saved.
});

test('Worker unresolved old modes stay unresolved during an unrelated turn', async () => {
  const service='Košenje trave',text='Sve ostale usluge i podatke zadržite.',earlier='Košenje trave radim isključivo na terenu.';
  for(const history of [[{role:'ASSISTANT',body:earlier},{role:'USER',body:text}],
    [{role:'USER',body:'Košenje trave još nisam odredio.'},{role:'USER',body:text}]]){
    const output=providerWorker('CONTINUE','',{serviceModeChangesJson:'[]',taxonomyDecisions:[]});
    const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service],history,
      serviceModeContext:modeContext([],[],[service]),catalog:mutationCatalog}).run();
    assert.equal(result.events.at(-1)?.kind,'final');
    assert.equal(result.writes[0].name,'rpc_complete_worker_ai_turn_service');
    assert.equal(Object.hasOwn(result.writes[0].args,'p_taxonomy_plan'),false);
    assertOnePaidAttempt(result);
  }
  // A fabricated structured edit from an earlier message is a model error,
  // not evidence that a valid combined CONTINUE edit must be blocked by a
  // second server-side language classifier. The prompt requires current-turn
  // changes; this deterministic test proves preservation when none is sent.
});

for (const recovery of [false, true]) test('Worker actual Edge: ADD keeps an unrelated BOTH identity, including lost completion ACK=' + recovery, async () => {
  const text = 'Takođe kosim travu na lokaciji, uz postojeću lekturu.', service = 'Košenje trave';
  const saved = [binding('Lektura', 'REMOTE', id(21), { required: false }), binding('Lektura', 'ON_SITE', id(21))];
  const output = providerWorker('WORKER_ADD_SERVICE', text, {
    serviceChanges: [{ action: 'ADD', service, replacement: '', evidence: text }],
    serviceModeChangesJson: JSON.stringify([{ service, modes: ['ON_SITE'] }]),
    taxonomyDecisions: [reuseDecision(service, 'ON_SITE', id(22)),
      // Unsolicited reclassification of a preserved synonym must be ignored.
      reuseDecision('Lektura', 'REMOTE', id(23))],
  });
  const result = await handlerHarness('WORKER', text, output, { singlePass: true, skills: ['Lektura'],
    serviceModeContext: modeContext(saved), catalog: mutationCatalog,
    ...(recovery ? { completionOutcome: 'LOST_ACK' } : {}) }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.deepEqual(result.writes[0].args.p_output.patch, { skills: ['Lektura', service] });
  assert.deepEqual(planBindings(result), [...saved, binding(service, 'ON_SITE', id(22))]);
  assert.equal(result.writes[0].name, 'rpc_complete_worker_ai_turn_with_first_plan_service');
  assert.equal(result.writes.length, 1, 'Lost acknowledgement uses the persisted exact result, never a second writer');
  assert.equal(result.calls.filter(call => call.name === 'rpc_ai_read_first_plan_completion_service').length, recovery ? 1 : 0);
  if (recovery) assert.deepEqual(result.calls.find(call => call.name === 'rpc_ai_read_first_plan_completion_service').args,
    { p_writer: result.writes[0].name, p_arguments: result.writes[0].args });
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: unchanged owned services need no repeated provider taxonomy decision', async () => {
  const text = 'Promenite ime u Ana.';
  const saved = [binding('Lektura', 'REMOTE', id(21), { required: false }), binding('Lektura', 'ON_SITE', id(21))];
  const result = await handlerHarness('WORKER', text, providerWorker('CONTINUE', text, {
    patch: { displayName: 'Ana' }, serviceModeChangesJson: '[]', taxonomyDecisions: [],
  }), { singlePass: true, skills: ['Lektura'], serviceModeContext: modeContext(saved), catalog: mutationCatalog }).run();
  const request = result.calls.find(call => call.name.endsWith(':streamGenerateContent')).args;
  assert.match(JSON.stringify(request.systemInstruction), /Omit unchanged owned saved\/draft identities; server revalidates and carries them/);
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.deepEqual(result.writes[0].args.p_output.patch, { displayName: 'Ana' });
  assert.deepEqual(planBindings(result), saved);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: REMOVE does not restore the removed service or an intentionally removed half of BOTH', async () => {
  const text = 'Više ne kosim travu, lekturu nastavljam.', remaining = binding('Lektura', 'REMOTE', id(21), { required: false });
  const saved = [remaining, binding('Lektura', 'ON_SITE', id(21)), binding('Košenje trave', 'ON_SITE', id(22))];
  const output = providerWorker('WORKER_REMOVE_SERVICE', text, {
    serviceChanges: [{ action: 'REMOVE', service: 'Košenje trave', replacement: '', evidence: text }],
    serviceModeChangesJson: '[]', taxonomyDecisions: [reuseDecision('Košenje trave', 'ON_SITE', id(22))],
  });
  const result = await handlerHarness('WORKER', text, output, { singlePass: true, skills: ['Lektura', 'Košenje trave'],
    serviceModeContext: modeContext(saved, [remaining]), catalog: mutationCatalog }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.deepEqual(result.writes[0].args.p_output.patch, { skills: ['Lektura'] });
  assert.deepEqual(planBindings(result), [remaining]);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: scoped REPLACE removes transport identity, keeps unrelated work and never invents a van', async () => {
  const text = 'Selidbe radim samo kao fizička pomoć na lokaciji. Nemam kombi.', service = 'Fizička pomoć pri selidbi';
  const retained = binding('Košenje trave', 'ON_SITE', id(22));
  const output = providerWorker('WORKER_EDIT_SERVICE', text, {
    serviceChanges: [{ action: 'REPLACE', service: 'Selidbe sa prevozom', replacement: service, evidence: text }],
    serviceModeChangesJson: JSON.stringify([{ service, modes: ['ON_SITE'] }]),
    taxonomyDecisions: [reuseDecision(service, 'ON_SITE', id(20)), reuseDecision('Selidbe sa prevozom', 'ON_SITE', id(23))],
  });
  const result = await handlerHarness('WORKER', text, output, { singlePass: true, skills: ['Selidbe sa prevozom', retained.service],
    serviceModeContext: modeContext([binding('Selidbe sa prevozom', 'ON_SITE', id(23)), retained]), catalog: mutationCatalog }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.deepEqual(result.writes[0].args.p_output.patch, { skills: [service, retained.service] });
  assert.deepEqual(planBindings(result), [binding(service, 'ON_SITE', id(20)), retained]);
  assert.equal(result.writes[0].args.p_taxonomy_plan.anchors.some(anchor => anchor.categoryId === id(23)), false);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: incomplete new BOTH never becomes partial authority beside an unaffected saved service', async () => {
  const text = 'Dodajem lekturu preko interneta i uživo na lokaciji.', service = 'Lektura';
  const retained = binding('Košenje trave', 'ON_SITE', id(22));
  const output = providerWorker('WORKER_ADD_SERVICE', text, {
    serviceChanges: [{ action: 'ADD', service, replacement: '', evidence: text }],
    serviceModeChangesJson: JSON.stringify([{ service, modes: ['REMOTE', 'ON_SITE'], handoff: { required: false } }]),
    taxonomyDecisions: [reuseDecision(service, 'REMOTE', id(21))],
  });
  const result = await handlerHarness('WORKER', text, output, { singlePass: true, skills: [retained.service],
    serviceModeContext: modeContext([retained]), catalog: mutationCatalog }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.deepEqual(result.writes[0].args.p_output.patch, { skills: [retained.service, service] });
  assert.deepEqual(planBindings(result), [retained], 'Unresolved BOTH is kept out of the plan as one complete service');
  assert.equal(result.writes[0].args.p_output.assistantMessage,output.assistantMessage);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: removing the last saved service creates no replacement or taxonomy authority', async () => {
  const text = 'Više ne nudim lekturu.', service = 'Lektura';
  const output = providerWorker('WORKER_REMOVE_SERVICE', text, {
    serviceChanges: [{ action: 'REMOVE', service, replacement: '', evidence: text }], serviceModeChangesJson: '[]',
    taxonomyDecisions: [reuseDecision(service, 'REMOTE', id(21))],
  });
  const result = await handlerHarness('WORKER', text, output, { singlePass: true, skills: [service],
    serviceModeContext: modeContext([binding(service, 'REMOTE', id(21), { required: false })]), catalog: mutationCatalog }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.deepEqual(result.writes[0].args.p_output.patch, { skills: [] });
  assert.equal(result.writes[0].name, 'rpc_complete_worker_ai_turn_service');
  assert.equal(Object.hasOwn(result.writes[0].args, 'p_taxonomy_plan'), false);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: an unowned removal cannot change existing services', async () => {
  const text = 'Više ne radim selidbe.', base = ['Prevoz', 'Utovar'];
  for (const extra of [
    { serviceChanges: [{ action: 'REMOVE', service: 'Selidbe', replacement: '', evidence: text }] },
    { serviceChanges: [{ action: 'REMOVE', service: 'Nepostojeći prevoz', replacement: '', evidence: 'Ranije sam radio prevoz.' }] },
  ]) {
    const result = await handlerHarness('WORKER', text, providerWorker('WORKER_REMOVE_SERVICE', text, extra), { skills: base }).run();
    assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify({ events: result.events, logs: result.logs }));
    assert.deepEqual(result.writes[0].args.p_output.patch, {});
    assert.equal(result.writes[0].args.p_output.safety, 'CLARIFY');
  }
});

test('Worker actual Edge: provider full-list skills cannot overwrite owned services', async () => {
  const text = 'Više ne radim selidbe.';
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_REMOVE_SERVICE', text, {
    patch: { skills: ['Selidbe'], bio: 'Radim samo selidbe.' }, serviceChanges: [],
  }), { skills: ['Prevoz', 'Utovar'] }).run();
  assert.equal(result.events.at(-1)?.kind, 'safe_error');
  assert.equal(result.writes.length, 0);
  assert.equal(providerCalls(result, 'WORKER').length, 1);
});

test('Worker actual Edge: recurring calendar output is rejected before SQL even under a mislabeled DATED plan', async () => {
  for (const text of ['Dostupan sam svakog dana od 8 do 22.', 'Доступан сам сваког дана од 8 до 22.']) {
    for (const scope of ['WEEKLY', 'DATED']) {
      const availability = { windowsUpsert: [{ id: null, startsAt: '2026-11-07T07:00:00Z',
        endsAt: '2026-11-07T21:00:00Z', state: 'AVAILABLE', label: 'Danas' }] };
      const result = await handlerHarness('WORKER', text, providerWorker('WORKER_AVAILABILITY', text, {
        patch: { availability, bio:'Izmišljena promena opisa', displayName:'Izmišljeno ime' },
        serviceChanges:[{action:'ADD',service:'Prevođenje',replacement:'',evidence:text}],
        availabilityChange: { kind: 'PATCH', scope, evidence: text },
      }), { skills: ['Lektura tekstova'] }).run();
      assert.equal(result.events.at(-1)?.kind, 'safe_error', JSON.stringify({ events: result.events, logs: result.logs }));
      assert.equal(result.writes.length, 0, 'No dated window may reach the canonical writer');
      assert.equal(result.calls.filter(call => /:streamGenerateContent$/.test(call.name)).length,1);
    }
  }
});

test('Worker actual Edge: paused now toggle is rejected before SQL', async () => {
  const text = 'Dostupan sam svakog dana od 8 do 22 po vremenu Beograda. Trenutno sam dostupan.';
  const availability = { timezone: 'Europe/Belgrade', availableNow: true, ruleChanges: [{ ruleId: null,
    weekdays: [0, 1, 2, 3, 4, 5, 6], value: { startTime: '08:00', endTime: '22:00', startsOn: '2026-11-07',
      endsOn: null, label: 'Svakog dana', active: true } }] };
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_AVAILABILITY', text, {
    patch: { availability }, availabilityChange: { kind: 'PATCH', scope: 'MIXED', evidence: text },
  }), { skills: ['Lektura tekstova'] }).run();
  assert.equal(result.events.at(-1)?.kind, 'safe_error', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.equal(result.writes.length, 0, 'The paused immediate feature cannot change any calendar facts');
  assert.equal(result.calls.filter(call => /streamGenerateContent/.test(call.name)).length, 1);
  const request = result.calls.find(call => /streamGenerateContent/.test(call.name)).args;
  const schema = request.generationConfig.responseSchema;
  assert.equal(Object.hasOwn(schema.properties, 'availabilityChange'), false, 'fresh schema must not solicit retired availability');
  assert.equal(schema.required.includes('availabilityChange'), false);
  assert.equal(Object.hasOwn(schema.properties.patch.properties, 'availability'), false);
  assert.ok(!schema.properties.conversationIntent.properties.kind.enum.includes('WORKER_AVAILABILITY'));
  assert.equal(Object.hasOwn(result.events.at(-1), 'conversationIntent'), false);
});

test('Worker actual Edge: historical availability fields reject the whole provider output', async () => {
  const previous = 'Sada sam dostupan.', text = 'Dodaj i prevode.';
  const result = await handlerHarness('WORKER', text, providerWorker('WORKER_ADD_SERVICE', text, {
    patch: { availability: { availableNow: true } },
    serviceChanges: [{ action: 'ADD', service: 'Prevođenje', replacement: '', evidence: text }],
    availabilityChange: { kind: 'PATCH', scope: 'NOW', evidence: previous },
  }), { skills: ['Lektura tekstova'], history: [{ role: 'USER', body: previous, id: id(55) }] }).run();
  assert.equal(result.events.at(-1)?.kind, 'safe_error', JSON.stringify({ events: result.events, logs: result.logs }));
  assert.equal(result.writes.length, 0);
  assert.equal(providerCalls(result, 'WORKER').length, 1);
});

// Cross-domain intent metadata remains advisory for wire compatibility.
for (const [domain,relative] of [['NEED','src/app/(app)/nova.tsx'],['WORKER','src/app/(app)/profil/razgovor.tsx']]) {
  test(`${domain} interview route never consumes intent metadata as navigation or draft transfer`,()=>{
    const source=fs.readFileSync(path.join(ROOT,relative),'utf8');
    assert.doesNotMatch(source,/onConversationIntent|oppositeInterviewDomain|stageRoleHandoffText|takeRoleHandoffText|handoffToken|roleSuggestion|RoleSuggestion|isExplicitWorkerOffer/);
    assert.match(source,domain==='NEED'?/aiNeedV2Izvor\.sendMessage\(/:/api\.send\(/);
  });
}

test('production intake uses its own exact-project admission before one paid provider dispatch', async () => {
  const text = 'Koji podatak još nedostaje?';
  const env = { SUPABASE_URL: 'https://fvyqqudqvizjrxaflhex.supabase.co',
    USKOCI_TAXONOMY_ROLLOUT_SCOPE: 'PROD', USKOCI_TAXONOMY_ALLOWED_PROJECT_REF: 'fvyqqudqvizjrxaflhex',
    USKOCI_GEMINI_PAID_TEST_ENABLED: 'false', USKOCI_GEMINI_PRODUCTION_ENABLED: 'true' };
  for (const domain of ['NEED', 'WORKER']) {
    const output = domain === 'NEED' ? providerNeed('QUESTION', text) : providerWorker('QUESTION', text);
    const admitted = await handlerHarness(domain, text, output, { env, singlePass: true }).run();
    assert.equal(admitted.calls.filter(call => call.name === 'rpc_ai_test_budget_reserve_service').length, 1);
    assert.equal(admitted.calls.filter(call => call.url.includes('googleapis.com')).length, 1);
    for (const rejectedEnv of [
      { USKOCI_GEMINI_PRODUCTION_ENABLED: 'false' },
      { USKOCI_TAXONOMY_ALLOWED_PROJECT_REF: 'leqcwgzvjsxugfgzdmth' },
    ]) {
      const rejected = await handlerHarness(domain, text, output, { env: { ...env, ...rejectedEnv }, singlePass: true }).run();
      assert.equal(rejected.calls.some(call => call.url.includes('googleapis.com')), false);
    }
  }
});

test('Worker actual Edge: finish-only keeps the exact owned mode and cannot invent a new mode', async () => {
  const text='Mislim da smo sve završili.',service='Lektura',retained=binding(service,'REMOTE',id(21),{required:false});
  const output=providerWorker('WORKER_FINISH',text,{
    assistantMessage:'U redu, sada možete pregledati usluge i područje rada.',claimsUnperformedAction:false,
    patch:{bio:'Izmišljena izmena',displayName:'Izmišljeno ime'},
    serviceChanges:[{action:'ADD',service:'Košenje trave',replacement:'',evidence:text}],
    serviceModeChangesJson:JSON.stringify([{service,modes:['ON_SITE']}]),
    taxonomyDecisions:[reuseDecision(service,'ON_SITE',id(21))],
  });
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service],
    serviceModeContext:modeContext([retained]),catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{});
  assert.deepEqual(planBindings(result),[retained]);
  assert.equal(result.writes[0].args.p_output.assistantMessage,output.assistantMessage);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: finish-only leaves an unresolved old mode unresolved', async () => {
  const text='Немам више ништа да додам.',service='Lektura',prior='Nudim lekturu tekstova isključivo preko interneta, bez lične predaje.';
  const output=providerWorker('WORKER_FINISH',text,{
    serviceModeChangesJson:JSON.stringify([{service,modes:['REMOTE'],handoff:{required:false}}]),
    taxonomyDecisions:[reuseDecision(service,'REMOTE',id(21))],
  });
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service],
    serviceModeContext:modeContext([],[],[service]),catalog:mutationCatalog,
    history:[{role:'USER',body:prior},{role:'ASSISTANT',body:'Da li želite još nešto da dodate?'},{role:'USER',body:text}],
  }).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{});
  assert.equal(Object.hasOwn(result.writes[0].args,'p_taxonomy_plan'),false);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: an explicit mode correction after a finish phrase still reaches the owned plan', async () => {
  const text='To je to, ali lekturu ipak radim samo na lokaciji.',service='Lektura';
  const output=providerWorker('CORRECTION',text,{
    serviceModeChangesJson:JSON.stringify([{service,modes:['ON_SITE']}]),
    taxonomyDecisions:[reuseDecision(service,'ON_SITE',id(21))],
  });
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service],
    serviceModeContext:modeContext([binding(service,'REMOTE',id(21),{required:false})]),catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(planBindings(result),[binding(service,'ON_SITE',id(21))]);
  assertOnePaidAttempt(result);
});

for(const [text,basis,priceUnit,delta,reply] of [
  ['Promeni na 1.500.','HOURLY','PER_HOUR',[['need.price_rsd',1500]],'Satnica je sada 1500 RSD po osobi.'],
  ['Промени на 1.500.','HOURLY','PER_HOUR',[['need.price_rsd',1500]],'Сатница је сада 1500 RSD по особи.'],
  ['Satnica je 1500.','TOTAL','PER_HOUR',[['need.price_rsd',1500],['need.price_basis','HOURLY']],'U redu, 1500 RSD po satu za svaku osobu.'],
  ['Snizite na 50, a trebaju mi 3 osobe.','HOURLY','PER_HOUR',[['need.price_rsd',50],['need.people_needed',3]],'U redu, tri osobe po 50 RSD na sat.'],
]) test('NEED actual Edge: typed price delta preserves independent facts and Gemini reply: '+text,async()=>{
  const definitions=sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
  const activeFacts=[
    ['need.title','Lektura teksta'],['need.category','Lektura'],['need.description','Potrebna je lektura teksta'],
    ['need.people_needed',2],['need.price_mode','MY_PRICE'],['need.price_rsd',1200],['need.price_basis',basis],
    ['need.schedule_kind','REMOTE_ANYTIME'],['need.task_country_code','RS'],
    ['need.task_geography',{mode:'REMOTE'}],['need.handoff',{required:false}],
  ].map(([fact_key,fact_value])=>({fact_key,fact_value,value_type:definitions[fact_key].valueType,
    display_value:typeof fact_value==='object'?JSON.stringify(fact_value):String(fact_value),
    fact_schema_version:'NEED_FACT_V2',status:'CONFIRMED',source:'USER',created_at:'2026-11-10T10:00:00Z'}));
  const before=JSON.stringify(activeFacts);
  const output=providerNeed('NEED_EDIT',text,{
    assistantMessage:reply,claimsUnperformedAction:false,
    dialogue:{next:'ACK',questionKey:'NONE',taskRelation:'CONTINUE',priceUnit,schedulePattern:'UNSPECIFIED'},
    facts:delta
      .map(([key,value])=>({key,valueJson:JSON.stringify(value),displayValue:String(value),confidence:1,evidence:text})),
    taxonomyDecisions:[],
  });
  const result=await handlerHarness('NEED',text,output,{singlePass:true,activeFacts,
    history:[{role:'ASSISTANT',body:'Koju cenu u dinarima po osobi po satu želite da postavite?',sequence_no:1}],
    catalog:[{categoryId:id(21),label:'Lektura',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']}],
  }).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.equal(result.writes.length,1);
  assert.deepEqual(result.writes[0].args.p_proposals.map(p=>[p.key,p.value]),delta);
  assert.equal(result.writes[0].args.p_assistant_message,reply);
  const effective=new Map(activeFacts.map(f=>[f.fact_key,f.fact_value]));
  for(const proposal of result.writes[0].args.p_proposals) effective.set(proposal.key,proposal.value);
  assert.equal(effective.get('need.price_basis'),'HOURLY');
  assert.equal(effective.get('need.people_needed'),delta.find(([key])=>key==='need.people_needed')?.[1]??2);
  assert.equal(effective.get('need.schedule_kind'),'REMOTE_ANYTIME');
  assert.equal(JSON.stringify(activeFacts),before);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: finish-only preserves one genuine missing work-area question', async () => {
  const text='Hajde da pogledamo kako profil izgleda.',service='Košenje trave',question='U kom gradu i području želite da radite?';
  const output=providerWorker('WORKER_FINISH',text,{safety:'CLARIFY',assistantMessage:question,
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  });
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service],
    serviceModeContext:modeContext([binding(service,'ON_SITE',id(22))]),catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{});
  assert.equal(result.writes[0].args.p_output.assistantMessage,question);
  assert.equal(result.writes[0].args.p_output.safety,'CLARIFY');
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: finishing never confirms Save or bypasses REVIEW', async () => {
  for(const safety of ['ALLOW','REVIEW']) {
    const text='Сачувај профил.',service='Lektura';
    const output=providerWorker('WORKER_FINISH',text,{safety,assistantMessage:'Profil je sačuvan i aktiviran.',claimsUnperformedAction:true,
      serviceModeChangesJson:'[]',taxonomyDecisions:[],
    });
    const correctionReply='Profil nije sačuvan. Možete ga pregledati pre potvrde.';
    const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service],
      serviceModeContext:modeContext([binding(service,'REMOTE',id(21),{required:false})]),catalog:mutationCatalog,
      correctionReply}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
    assert.deepEqual(result.writes[0].args.p_output.patch,{});
    assert.equal(result.writes[0].args.p_output.safety,safety);
    assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage,/Profil je sačuvan|aktiviran/);
    assert.equal(result.calls.filter(call=>/:(?:generateContent|streamGenerateContent)$/.test(call.name)).length,safety==='ALLOW'?2:1);
    if(safety==='ALLOW') {
      assert.equal(result.writes[0].args.p_output.assistantMessage,correctionReply);
      const correction=result.calls.find(call=>call.name.endsWith(':generateContent')).args;
      assert.match(JSON.stringify(correction.systemInstruction),/ova poruka nije izmenila radni profil/);
    }
  }
  const text='Hajde da završimo razgovor.';
  const invalidCorrection=await handlerHarness('WORKER',text,providerWorker('WORKER_FINISH',text,{
    assistantMessage:'Profil je sačuvan.',claimsUnperformedAction:true,serviceModeChangesJson:'[]',taxonomyDecisions:[]
  }),{singlePass:true,skills:[],serviceModeContext:modeContext([]),catalog:mutationCatalog,
    correctionReply:'Profil je sačuvan.',correctionClaimsSuccessfulSave:true}).run();
  assert.equal(invalidCorrection.events.at(-1)?.kind,'safe_error');
  assert.equal(invalidCorrection.writes.length,0,'finish has no independent draft fact to preserve');
  assert.equal(invalidCorrection.events.some(event=>event.kind==='text_delta' &&
    String(event.text??'').includes('Profil je sačuvan.')),false);
});

for (const scope of ['saved','draft']) test(`Worker actual Edge: an unrelated edit preserves the latest ${scope} mode`,async()=>{
  const service='Lektura',previous='Lekturu radim i na lokaciji i onlajn.',correction='Lekturu sada radim samo onlajn, bez lične predaje.';
  const text='U opisu napišite da imam deset godina iskustva.';
  const retained=binding(service,'REMOTE',id(21),{required:false});
  const independent=binding('Košenje trave','ON_SITE',id(22));
  const output=providerWorker('CONTINUE',text,{
    assistantMessage:'Opis je dopunjen.',
    patch:{bio:'Imam deset godina iskustva.'},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  });
  const baseline=scope==='saved' ? modeContext([retained,independent])
    : modeContext([retained,binding(service,'ON_SITE',id(21)),independent],[retained]);
  const result=await handlerHarness('WORKER',text,output,{singlePass:true,skills:[service,independent.service],
    history:[{role:'USER',body:previous},{role:'USER',body:correction},{role:'USER',body:text}],
    serviceModeContext:baseline,catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(planBindings(result),[retained,independent],'The latest owned choices must reach the signed next-revision plan');
  assert.deepEqual(result.writes[0].args.p_output.patch,{},'A proposed biography still needs approval');
  assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage,/ponovo radite|i na lokaciji i onlajn/);
  assertOnePaidAttempt(result);
  // Completion replaces the draft hint revision. Carry the actual first plan
  // into the next turn: an omitted REMOTE hint would revive saved BOTH here.
  const nextText='Promenite ime u Ana.';
  const next=await handlerHarness('WORKER',nextText,providerWorker('CONTINUE',nextText,{
    patch:{displayName:'Ana'},serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[service,independent.service],revision:2,
    history:[{role:'USER',body:previous},{role:'USER',body:correction},{role:'USER',body:text},{role:'USER',body:nextText}],
    serviceModeContext:{...modeContext(baseline.savedServices,planBindings(result)),revision:2},catalog:mutationCatalog}).run();
  assert.equal(next.events.at(-1)?.kind,'final',JSON.stringify({events:next.events,logs:next.logs}));
  assert.deepEqual(next.writes[0].args.p_output.patch,{displayName:'Ana'});
  assert.deepEqual(planBindings(next),[retained,independent],'The next revision cannot resurrect an older saved mode');
  assertOnePaidAttempt(next);
});

test('Worker actual Edge: unrelated edit keeps the latest owned exchange area',async()=>{
  const service='Lektura',previous='Lekturu preuzimam lično u Beogradu.',text='Dodajte da imam deset godina iskustva.';
  const currentHandoff={required:true,localExchange:{countryCode:'RS',city:'Novi Sad'}};
  const oldHandoff={required:true,localExchange:{countryCode:'RS',city:'Beograd'}};
  const independent=binding('Košenje trave','ON_SITE',id(22));
  const result=await handlerHarness('WORKER',text,providerWorker('CONTINUE',text,{
    assistantMessage:'Opis je dopunjen.',patch:{bio:'Imam deset godina iskustva.'},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[service,independent.service],
    history:[{role:'USER',body:previous},{role:'USER',body:'Predaja je od sada isključivo u Novom Sadu.'},{role:'USER',body:text}],
    serviceModeContext:modeContext([independent,binding(service,'REMOTE',id(21),oldHandoff)],[binding(service,'REMOTE',id(21),currentHandoff)]),
    catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(planBindings(result),[binding(service,'REMOTE',id(21),currentHandoff),independent]);
  assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage,/ponovo u Beogradu/);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: an unrelated name edit cannot add an unrequested mode',async()=>{
  const service='Lektura',previous='Lekturu radim i na lokaciji i onlajn.',text='Promenite ime u Ana.';
  const result=await handlerHarness('WORKER',text,providerWorker('CONTINUE',text,{
    assistantMessage:'Ime je izmenjeno.',
    patch:{displayName:'Ana',bio:'Radim lekturu i na lokaciji i onlajn.'},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[service],
    history:[{role:'USER',body:previous},{role:'USER',body:'Ipak samo onlajn.'},{role:'USER',body:text}],
    serviceModeContext:modeContext([binding(service,'REMOTE',id(21),{required:false})]),catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{displayName:'Ana'});
  assert.deepEqual(planBindings(result),[binding(service,'REMOTE',id(21),{required:false})]);
  assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage,/na lokaciji i onlajn/);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: an unchanged draft BOTH set survives a later biography proposal',async()=>{
  const service='Lektura',prior='Lekturu radim onlajn i na lokaciji, bez fizičke predaje.',text='U opisu napišite da imam deset godina iskustva.';
  const remote=binding(service,'REMOTE',id(21),{required:false}),onsite=binding(service,'ON_SITE',id(21));
  const result=await handlerHarness('WORKER',text,providerWorker('CONTINUE',text,{
    patch:{bio:'Imam deset godina iskustva.'},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[service],history:[{role:'USER',body:prior},{role:'USER',body:text}],
    serviceModeContext:modeContext([remote],[remote,onsite]),catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{},'A requested change must be shown for consent before the description is written.');
  assert.deepEqual(planBindings(result),[remote,onsite]);
  assert.doesNotMatch(result.writes[0].args.p_output.assistantMessage,/Pregled još nije spreman/);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: current explicit mode and handoff correction still replaces the owned draft',async()=>{
  const service='Lektura',prior='Lekturu radim samo onlajn, preuzimanje je u Novom Sadu.';
  const text='Lekturu od sada radim i onlajn i na lokaciji. Lična predaja je isključivo u Beogradu.';
  const handoff={required:true,localExchange:{countryCode:'RS',city:'Beograd'}};
  const result=await handlerHarness('WORKER',text,providerWorker('CORRECTION',text,{
    patch:{bio:'Radim lekturu onlajn i na lokaciji. Lična predaja je u Beogradu.'},
    serviceModeChangesJson:JSON.stringify([{service,modes:['REMOTE','ON_SITE'],handoff}]),
    taxonomyDecisions:[reuseDecision(service,'REMOTE',id(21)),reuseDecision(service,'ON_SITE',id(21))],
  }),{singlePass:true,skills:[service],history:[{role:'USER',body:prior},{role:'USER',body:text}],
    serviceModeContext:modeContext([],[binding(service,'REMOTE',id(21),{required:true,localExchange:{countryCode:'RS',city:'Novi Sad'}})]),
    catalog:mutationCatalog}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(planBindings(result),[binding(service,'REMOTE',id(21),handoff),binding(service,'ON_SITE',id(21))]);
  assert.equal(Object.hasOwn(result.writes[0].args.p_output.patch,'bio'),false,'Mode correction alone must not silently rewrite the public description.');
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: duplicate or malformed current mode declarations are atomic',async()=>{
  const service='Lektura',previous='Lekturu radim i na lokaciji i onlajn.';
  const text='Lekturu od sada radim samo na lokaciji.';
  const stale={service,modes:['REMOTE','ON_SITE']};
  const current={service,modes:['ON_SITE']};
  for(const changes of [[stale,current],[current,stale],[{...current,modes:['ANYWHERE']}],
    [stale,{...current,unexpected:true}]]) {
    const independent=binding('Košenje trave','ON_SITE',id(22));
    const result=await handlerHarness('WORKER',text,providerWorker('CORRECTION',text,{
      assistantMessage:'Lekturu sada radite na lokaciji. Sve je spremno za čuvanje.',
      patch:{bio:'Radim lekturu na lokaciji.'},
      serviceModeChangesJson:JSON.stringify(changes),
      taxonomyDecisions:[reuseDecision(service,'REMOTE',id(21)),reuseDecision(service,'ON_SITE',id(21))],
    }),{singlePass:true,skills:[service,independent.service],
      history:[{role:'USER',body:previous},{role:'USER',body:'Lekturu za sada radim samo onlajn.'},{role:'USER',body:text}],
      serviceModeContext:modeContext([independent],[binding(service,'REMOTE',id(21),{required:false})]),
      catalog:mutationCatalog}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
    assert.deepEqual(planBindings(result),[independent],'A genuinely ambiguous current change remains unresolved');
    assert.deepEqual(result.writes[0].args.p_output.patch,{});
    assert.equal(result.writes[0].args.p_output.assistantMessage,'Promena načina rada ili predaje nije potvrđena. Ostali jasni podaci ostaju u nacrtu.');
    assertOnePaidAttempt(result);
    assert.equal(result.calls.filter(call => /dispatch.*turn/.test(call.name)).length, 1,
      'the business turn is still dispatched once');
  }
});

test('Worker actual Edge: an archived category identity is not preserved by an unrelated edit',async()=>{
  const service='Lektura',previous='Lekturu radim i na lokaciji i onlajn.',text='Promenite ime u Ana.';
  const independent=binding('Košenje trave','ON_SITE',id(22));
  const result=await handlerHarness('WORKER',text,providerWorker('CONTINUE',text,{
    patch:{displayName:'Ana'},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[service,independent.service],
    history:[{role:'USER',body:previous},{role:'USER',body:'Ipak samo onlajn.'},{role:'USER',body:text}],
    serviceModeContext:modeContext([independent],[binding(service,'REMOTE',id(21),{required:false})]),
    catalog:mutationCatalog.filter(item=>item.categoryId!==id(21))}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
  assert.deepEqual(result.writes[0].args.p_output.patch,{displayName:'Ana'});
  assert.deepEqual(planBindings(result),[independent]);
  assert.equal(planBindings(result).some(entry=>entry.categoryId===id(21)),false);
  assertOnePaidAttempt(result);
});

test('Worker actual Edge: model-owned biography consent admits natural approval without a quote witness',async()=>{
  const service='Lektura',owned=binding(service,'REMOTE',id(21),{required:false});
  const bio='Bavim se lekturom tekstova.';
  const reply='Predlažem: „'+bio+'“ Da li Vam odgovara?';
  const request='Predložite mi opis.';
  const options={singlePass:true,skills:[service],catalog:mutationCatalog,serviceModeContext:modeContext([owned]),bio:'Stari opis.'};
  const proposal=await handlerHarness('WORKER',request,providerWorker('CONTINUE',request,{
    safety:'CLARIFY',assistantMessage:reply,patch:{bio},serviceModeChangesJson:'[]',taxonomyDecisions:[]
  }),options).run();
  assert.equal(proposal.events.at(-1)?.kind,'final',JSON.stringify({events:proposal.events,logs:proposal.logs}));
  assert.deepEqual(proposal.writes[0].args.p_output.patch,{});
  assert.equal(proposal.writes[0].args.p_output.assistantMessage,reply);
  assert.equal(proposal.writes[0].args.p_output.safety,'CLARIFY');
  assert.deepEqual(planBindings(proposal),[owned]);assertOnePaidAttempt(proposal);
  for(const [accept,priorReply,extra,expected] of [
    ['Odgovara mi.',reply,{},true],
    ['Može ta verzija.',`Predlažem opis: ${bio} Da li Vam odgovara?`,{},true],
    [bio, 'Kako želite da se predstavite?',{},true],
    ['Odgovara mi.',reply,{serviceChanges:[{action:'ADD',service:'Prevoz',replacement:'',evidence:'Odgovara mi.'}]},false],
    ['Odgovara mi.',reply,{serviceModeChangesJson:JSON.stringify([{service,modes:['ON_SITE']}])},false],
    ['Odgovara mi.',reply,{patch:{bio,areaRequests:[{kind:'COUNTRY',countryCode:'RS',query:'',radiusKm:null}]}},false],
  ]){
    const result=await handlerHarness('WORKER',accept,args=>{
      const sent=JSON.stringify(args);
      assert.match(sent,/explicitly accepts the actual proposed description/);
      assert.match(sent,/Do not invent credentials, clients, promises or personal facts/);
      return providerWorker('WORKER_BIO',accept,{
        assistantMessage:'U redu.',patch:{bio},serviceModeChangesJson:'[]',taxonomyDecisions:[],...extra
      });
    },{...options,history:[{role:'USER',body:request},{role:'ASSISTANT',body:priorReply},{role:'USER',body:accept}]}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
    // An unconsented service plan is rejected without losing the independently
    // accepted description; mode and area claims still have no admission.
    assert.deepEqual(result.writes[0].args.p_output.patch,expected || extra.serviceChanges ? {bio} : {});
    assert.equal(result.writes[0].args.p_output.safety,expected?'ALLOW':'CLARIFY');
    if (extra.serviceChanges) assert.equal(planBindings(result),undefined,'rejected service has no taxonomy write');
    else assert.deepEqual(planBindings(result),[owned]);
    assertOnePaidAttempt(result);
    assert.equal(result.events.at(-1).conversationIntent.kind,'CONTINUE');
  }
  const declined='Ne, samo mi dajte drugi predlog.';
  const declinedResult=await handlerHarness('WORKER',declined,providerWorker('CONTINUE',declined,{
    safety:'CLARIFY',assistantMessage:'Predložiću drugačiji opis.',patch:{bio},serviceModeChangesJson:'[]',taxonomyDecisions:[]
  }),{...options,history:[{role:'ASSISTANT',body:reply},{role:'USER',body:declined}]}).run();
  assert.deepEqual(declinedResult.writes[0].args.p_output.patch,{});
  assert.equal(declinedResult.writes[0].args.p_output.assistantMessage,'Predložiću drugačiji opis.');
  assertOnePaidAttempt(declinedResult);
});

test('Worker actual Edge: biography consent has the same contract in compact and JSON-only transport',async()=>{
  const service='Lektura',owned=binding(service,'REMOTE',id(21),{required:false});
  const bio='Diplomirao sam u Srbiji. Imam automobil.';
  const request='Predložite mi opis.',reply='Predlažem: „'+bio+'“ Da li Vam odgovara?',accept='Odgovara mi.';
  for(const mode of ['compact-v1','json-only-v1']){
    const naturalReply='Sada radite na svom opisu; nova verzija je u nacrtu.';
    const result=await handlerHarness('WORKER',accept,providerWorker('WORKER_BIO',accept,{
      assistantMessage:naturalReply,claimsUnperformedAction:false,patch:{bio},serviceModeChangesJson:'[]',taxonomyDecisions:[]
    }),{singlePass:true,skills:[service],catalog:mutationCatalog,serviceModeContext:modeContext([owned]),
      bio:'Stari opis.',env:{USKOCI_GEMINI_SCHEMA_MODE:mode},
      history:[{role:'USER',body:request},{role:'ASSISTANT',body:reply},{role:'USER',body:accept}]}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({mode,events:result.events,logs:result.logs}));
    assert.deepEqual(result.writes[0].args.p_output.patch,{bio});
    assert.equal(result.writes[0].args.p_output.assistantMessage,naturalReply);
    assert.deepEqual(planBindings(result),[owned]);assertOnePaidAttempt(result);
    assert.equal(result.events.at(-1).conversationIntent.kind,'CONTINUE');
  }
});

test('Worker actual Edge: explicit biography and service facts survive the same typed V2 turn',async()=>{
  const service='Lektura',bio='Imam deset godina iskustva.';
  const typedCatalog={schema:'CATALOG_TREE_V2',catalogFingerprint:'a'.repeat(64),
    snapshot:{version:1,rootId:id(20),nodes:[
      {id:id(20),parentId:null,kind:'ROOT',label:'USKOČI',modes:[]},
      {id:id(21),parentId:id(20),kind:'SERVICE',label:service,modes:['ON_SITE']},
    ]}};
  for(const transport of [undefined,'compact-v1','json-only-v1']){
  for(const [action,text,value] of [
    ['SET',`Dodajte lekturu na lokaciji. Moj opis neka bude: ${bio}`,bio],
    ['CLEAR','Dodajte lekturu na lokaciji i uklonite moj stari opis.',''],
    ['UNCHANGED','Dodajte lekturu na lokaciji i predložite opis.',bio],
  ]){
    const reply=action==='UNCHANGED'?`Predlažem: „${bio}“ Da li Vam odgovara?`:'Obe izmene su u nacrtu.';
    const result=await handlerHarness('WORKER',text,args=>{
      if(!transport){
        assert.deepEqual(args.generationConfig.responseSchema.properties.biographyAction.enum,['UNCHANGED','SET','CLEAR']);
        assert.ok(args.generationConfig.responseSchema.required.includes('biographyAction'));
      }
      assert.match(JSON.stringify(args),/biographyAction/);
      assert.match(JSON.stringify(args),/A new\/revised proposal, example, declined proposal or service offer alone is UNCHANGED/);
      assert.doesNotMatch(JSON.stringify(args),/do not generate or rewrite patch.bio during service changes/);
      return providerWorker('WORKER_ADD_SERVICE',text,{
      biographyAction:action,
      safety:action==='UNCHANGED'?'CLARIFY':'ALLOW',assistantMessage:reply,claimsUnperformedAction:false,
      patch:{bio:value},serviceChanges:[{action:'ADD',service,replacement:''}],
      serviceModeChangesJson:JSON.stringify([{service,modes:['ON_SITE']}]),
      taxonomyDecisions:[{service,mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:id(21),parentId:'',path:[],ambiguityPrompt:''}],
    });},{singlePass:true,typedCatalog,bio:'Prethodni opis.',env:transport?{USKOCI_GEMINI_SCHEMA_MODE:transport}:{}}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify({events:result.events,logs:result.logs}));
    assert.equal(result.writes[0].name,'rpc_complete_worker_ai_turn_with_first_plan_service');
    assert.deepEqual(result.writes[0].args.p_output.patch,action==='UNCHANGED'?{skills:[service]}:{bio:value,skills:[service]},
      'an explicit description choice and an admitted service are independent facts');
    assert.equal(result.writes[0].args.p_taxonomy_plan.proposals[0].categoryId,id(21));
    assert.equal(result.writes[0].args.p_output.assistantMessage,reply);
    assert.equal(Object.hasOwn(result.writes[0].args.p_output,'biographyAction'),false,'semantic metadata is not a profile field');
    assertOnePaidAttempt(result);
  }
  }
});


test('Worker actual Edge: unresolved area preserves independent name with one provider call',async()=>{
  const text='Ime neka bude Ana. Radim u Nepoznatom Mestu.';
  const result=await handlerHarness('WORKER',text,providerWorker('WORKER_AREA',text,{
    patch:{displayName:'Ana',areaRequests:[{kind:'CITY',countryCode:'RS',query:'Nepoznato Mesto',radiusKm:null}]},
    serviceModeChangesJson:'[]',taxonomyDecisions:[],
  }),{singlePass:true,skills:[],areaLookupResult:[]}).run();
  assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify(result.logs));
  assert.equal(result.writes.length,1);
  assert.deepEqual(result.writes[0].args.p_output.patch,{displayName:'Ana'});
  assert.match(result.writes[0].args.p_output.assistantMessage,/nije pronađeno|Navedite tačan naziv/);
  assertOnePaidAttempt(result);
});
