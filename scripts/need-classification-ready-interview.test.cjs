'use strict';
// A ready NEED interview never ends in a silent PENDING_CLASSIFICATION state (owner rule
// 21.11.2026). Regression tests built from anonymized DEV row shapes of
// private.ai_task_reviews with classificationState='PENDING_CLASSIFICATION':
//  - 5097976c-…: need.category held a catalog UUID ("00000000-…-000000000103"),
//  - 9204e07e-… ("Izrada herbarijuma") / e975537c-… ("statiranje"): no decision in any turn,
//    final reply was the dead-end "Pregled još nije spreman",
//  - 9c75ed03-… / 1c4fa742-…: decision only in an earlier (CLARIFY/DEFERRED) turn.
// Runs the actual Edge handler with fake HTTP only: no Gemini, SQL or paid call.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

const ROOT = path.resolve(__dirname, '..');
const id = number => `00000000-0000-4000-8000-${String(number).padStart(12, '0')}`;
const ACCOUNT = id(1), CONVERSATION = id(2), REQUEST = id(3), TURN = id(4), ATTEMPT = id(5);
const compiled = new Map();
const DEAD_END = /Pregled još nije spreman/;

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

function needHarness(text, providerOutput, options = {}) {
  const calls = [], logs = [], handlers = [];
  const env = { SUPABASE_URL: 'https://leqcwgzvjsxugfgzdmth.supabase.co', SUPABASE_ANON_KEY: 'public-fixture',
    SUPABASE_SERVICE_ROLE_KEY: 'server-fixture', GEMINI_API_KEY: 'provider-fixture', GEMINI_MODEL: 'gemini-3.8-flash',
    AI_PROVIDER: 'gemini', USKOCI_GEMINI_PAID_TEST_ENABLED: 'true', USKOCI_TAXONOMY_DUAL_GEMINI: 'true',
    USKOCI_TAXONOMY_ROLLOUT_SCOPE: 'DEV', USKOCI_TAXONOMY_ALLOWED_PROJECT_REF: 'leqcwgzvjsxugfgzdmth', USKOCI_NEED_MIXED_EXECUTION_ENABLED: options.mixedExecution?'true':'false' };
  const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { 'content-type': 'application/json' } });
  const fetchMock = async (url, init = {}) => {
    const parsed = new URL(String(url)), name = parsed.pathname.split('/').at(-1);
    const args = typeof init.body === 'string' ? JSON.parse(init.body) : null;
    calls.push({ url: parsed.origin + parsed.pathname, name, args });
    if (parsed.pathname === '/auth/v1/user') return json({ id: ACCOUNT });
    if (parsed.pathname === '/rest/v1/ai_conversations') return json([{ id: CONVERSATION, account_id: ACCOUNT,
      fact_schema_version: options.legacyConversation ? 'LEGACY_TEXT_V1' : 'NEED_FACT_V2', status: 'OPEN' }]);
    if (parsed.hostname === 'generativelanguage.googleapis.com' && parsed.pathname.endsWith(':generateContent')) {
      // Dopuna 8 t.4: at most one reply-only call, and only after the one conversation call of this message.
      assert.equal(calls.filter(call => call.url.startsWith(parsed.origin)).length, 2, 'one reply-only call after the conversation call');
      return json({ candidates: [{ finishReason: 'STOP', content: { parts: [{ text: JSON.stringify({
        assistantMessage:options.correctionReply??'Mesto nisam promenio. Gde se prevoz završava?',
        claimsSuccessfulSave:options.correctionClaimsSuccessfulSave??false }) }] } }],
        usageMetadata: { promptTokenCount: 50, candidatesTokenCount: 12, totalTokenCount: 62 } });
    }
    if (parsed.hostname === 'generativelanguage.googleapis.com') {
      assert.equal(calls.filter(call => call.url.startsWith(parsed.origin)).length, 1, 'one Gemini call per message');
      const output = typeof providerOutput === 'function' ? providerOutput(args) : providerOutput;
      const value = { candidates: [{ content: { parts: [{ text: JSON.stringify(output) }] }, finishReason: 'STOP' }],
        usageMetadata: { promptTokenCount: 100, candidatesTokenCount: 30, totalTokenCount: 130 } };
      return new Response('data: ' + JSON.stringify(value) + '\n\n', { headers: { 'content-type': 'text/event-stream' } });
    }
    if (name === 'rpc_ai_claim_need_turn_v2_service') return json({ turn: needTurn({ state: 'PROCESSING', receipt: null }),
      claim: { attemptId: ATTEMPT, leaseExpiresAt: new Date(Date.now() + 60_000).toISOString(),
        context: { schemaVersion: 'NEED_FACT_V2', history: options.history ?? [], activeFacts: options.activeFacts ?? [],
          ...(options.classification !== undefined ? { placeState: { confirmedSlots: [], reviewPrepared: false }, classification: options.classification } : {}) } } });
    if (name === 'rpc_ai_test_budget_reserve_service') return json({ admitted: true, replay: false, reservationId: id(10), code: 'AI_TEST_RESERVED' });
    if (name === 'rpc_ai_dispatch_need_turn_v2_service') return json(true);
    if (name === 'rpc_taxonomy_fetch_snapshot_v1') {
      if (options.catalogUnavailable) return json({ code: 'CATALOG_UNAVAILABLE' }, 503);
      if (options.typedCatalog) return json(options.typedCatalog);
      const categories = options.catalog ?? [{ categoryId: id(20), label: 'Fizička pomoć pri selidbi', parentId: null, isLeaf: true, aliases: [], modes: ['ON_SITE'] }];
      return json({ catalogVersion: 17, catalogFingerprint: 'fixture-catalog', count: categories.length, categories });
    }
    if (name === 'rpc_ai_test_record_usage_service' || name === 'rpc_ai_fail_need_turn_v2_service') return json(true);
    if (['rpc_ai_complete_need_turn_v2_service', 'rpc_ai_complete_need_turn_with_first_plan_service'].includes(name)) {
      const completed = needTurn({ receipt: { ...needTurn().receipt, proposedCount: args.p_proposals.length, safety: args.p_safety } });
      return json(name.includes('first_plan') ? { completion: completed,
        firstPlan: { state: 'RESOLVED', authority: 'CATALOG_ONLY', applicability: 'NOT_EVALUATED' } } : completed);
    }
    throw new Error('Unexpected external call: ' + parsed.origin + parsed.pathname);
  };
  const load = sourceLoader({}, { Deno: { env: { get: name => env[name] }, serve: handler => handlers.push(handler) },
    fetch: fetchMock, console: Object.fromEntries(['log', 'info', 'warn', 'error'].map(name => [name, (...args) => logs.push(args)])) });
  load('supabase/functions/uskoci-ai-interview/index.ts');
  return { async run() {
    const response = await handlers[0](new Request(env.SUPABASE_URL + '/functions/v1/fixture', { method: 'POST',
      headers: { Authorization: 'Bearer fixture-account-token', 'Content-Type': 'application/json', Accept: 'text/event-stream',
        'x-uskoci-interview-intent': 'v1' },
      body: JSON.stringify({ conversationId: CONVERSATION, clientRequestId: REQUEST, text }) }));
    const raw = await response.text();
    const events = (response.headers.get('content-type') ?? '').includes('event-stream')
      ? raw.split('\n\n').filter(Boolean).map(part => JSON.parse(part.slice(6))) : [];
    const writes = calls.filter(call => /rpc_ai_complete_need_/.test(call.name));
    const provider = calls.filter(call => call.url.includes('generativelanguage'));
    return { status: response.status, events, calls, writes, provider, logs };
  } };
}

const definitions = sourceLoader({})('src/contracts/needFactsV2.ts').NEED_FACT_V2_DEFINITIONS;
const facts = entries => entries.map(([fact_key, fact_value]) => ({ fact_key, fact_value, value_type: definitions[fact_key].valueType,
  display_value: typeof fact_value === 'object' ? JSON.stringify(fact_value) : String(fact_value),
  fact_schema_version: 'NEED_FACT_V2', status: 'CONFIRMED', source: 'USER', created_at: '2026-11-14T00:55:00Z' }));
const dialogue = (next = 'REVIEW') => ({ next, questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' });
const provider = (text, patch = {}) => ({ assistantMessage: 'Hvala, imam sve potrebne podatke.', safety: 'ALLOW', facts: [],
  dialogue: dialogue(), conversationIntent: { kind: 'CONTINUE', evidence: text }, taxonomyDecisions: [], ...patch });
const fact = (key, value, displayValue, evidence) => ({ key, valueJson: JSON.stringify(value), displayValue, evidence, confidence: 1 });
const runtimeText = request => JSON.stringify(request.contents);

// DEV 9204e07e- shape (anonymized): complete REMOTE task with shipping handoff.
const herbarium = facts([['need.title', 'Kompletna izrada herbarijuma sa dostavom'], ['need.category', 'Izrada herbarijuma'],
  ['need.description', 'Potrebna je kompletna izrada herbarijuma i dostava gotovog rada.'], ['need.people_needed', 1],
  ['need.price_mode', 'OFFERS'], ['need.schedule_kind', 'FLEXIBLE'], ['need.starts_at', '2026-11-14T01:00:00+01:00'],
  ['need.ends_at', '2026-12-01T00:00:00+01:00'], ['need.task_country_code', 'RS'], ['need.task_geography', { mode: 'REMOTE' }],
  ['need.handoff', { required: true, shippingCountries: ['RS'] }]]);

test('historical V1 conversation cannot dispatch Gemini or write through the retired parallel path', async () => {
  const result = await needHarness('Novi zadatak', provider('Novi zadatak'), { legacyConversation: true }).run();
  assert.equal(result.status, 409);
  assert.equal(result.provider.length, 0);
  assert.equal(result.writes.length, 0);
  assert.equal(result.calls.some(call => call.name === 'rpc_ai_apply_legacy_need_turn_service'), false);
});

test('a model-owned Need finish reaches the real completion writer without a template reply or new terms', async () => {
  const text = 'Za mene je opis potpun, možemo na pregled.';
  const reply = 'U redu, pregledajte pripremljeni zadatak i potvrdite ga ako Vam odgovara.';
  const output = provider(text, { assistantMessage: reply, conversationIntent: { kind: 'NEED_FINISH', evidence: text },
    taxonomyDecisions: [{ service: 'Izrada herbarijuma', mode: 'REMOTE', action: 'REUSE_EXISTING',
      categoryId: id(30), parentId: '', proposedPath: [], ambiguityPrompt: '', reason: 'Isti potvrđeni posao, bez nove korisničke činjenice.' }] });
  const result = await needHarness(text, output, { activeFacts: herbarium,
    classification: { current: true, decisions: [{ mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: id(30), categoryLabel: 'Herbarijumi' }] } }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.deepEqual(result.writes[0].args.p_proposals, []);
  assert.equal(result.provider.length, 1);
});

test('an unchanged classified task keeps ordinary Gemini dialogue without another catalog plan', async () => {
  const text = 'Hvala, to mi odgovara.';
  const reply = 'U redu, ostali podaci ostaju kako smo ih dogovorili.';
  const result = await needHarness(text, provider(text, { assistantMessage: reply, dialogue: dialogue('ACK') }), {
    activeFacts: herbarium,
    classification: { current: true, decisions: [{ mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: id(30), categoryLabel: 'Herbarijumi' }] },
  }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.deepEqual(result.writes[0].args.p_proposals, []);
  assert.equal(result.provider.length, 1);
});

test('a stale remote ASK key keeps a safe Gemini acknowledgement in the actual Edge write', async () => {
  const text = 'Dostava rada mi odgovara.';
  const reply = 'Hvala Vam. Herbarijum sa dostavom je spreman za pregled.';
  const result = await needHarness(text, provider(text, { assistantMessage: reply,
    claimsUnperformedAction: false, dialogue: { ...dialogue('ASK'), questionKey: 'need.people_needed' } }), {
    activeFacts: herbarium,
    classification: { current: true, decisions: [{ mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: id(30), categoryLabel: 'Herbarijumi' }] },
  }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.deepEqual(result.writes[0].args.p_proposals, []);
  assert.equal(result.provider.length, 1);
});

test('a stale remote ASK key still removes an unconfirmed Save claim', async () => {
  const text = 'Dostava rada mi odgovara.';
  const result = await needHarness(text, provider(text, { assistantMessage: 'Zadatak je sačuvan i objavljen.',
    claimsUnperformedAction: true, dialogue: { ...dialogue('ASK'), questionKey: 'need.people_needed' } }), {
    activeFacts: herbarium,
    classification: { current: true, decisions: [{ mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: id(30), categoryLabel: 'Herbarijumi' }] },
  }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  assert.doesNotMatch(result.writes[0].args.p_assistant_message, /sačuvan|objavljen/iu);
  assert.match(result.writes[0].args.p_assistant_message, /bez Vaše potvrde/);
});

const onSiteFacts = facts([
  ['need.title', 'Krečenje sobe'], ['need.category', 'Krečenje'],
  ['need.description', 'Potrebno je okrečiti jednu sobu.'], ['need.people_needed', 1],
  ['need.price_mode', 'OFFERS'], ['need.schedule_kind', 'FLEXIBLE'],
  ['need.task_country_code', 'RS'],
  ['need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Liman', label: 'Liman' } }],
]);

test('a stale on-site ASK key keeps a safe Gemini map acknowledgement in the actual Edge write', async () => {
  const text = 'Liman je pravo mesto, proveriću pin na mapi.';
  const reply = 'Hvala Vam. Predloženo mesto na Limanu možete proveriti na mapi.';
  const result = await needHarness(text, provider(text, { assistantMessage: reply,
    claimsUnperformedAction: false, dialogue: { ...dialogue('ASK'), questionKey: 'need.people_needed' } }), {
    activeFacts: onSiteFacts,
    classification: { current: true, decisions: [{ mode: 'ON_SITE', action: 'REUSE_EXISTING', categoryId: id(20), categoryLabel: 'Krečenje' }] },
  }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.deepEqual(result.writes[0].args.p_proposals, []);
  assert.equal(result.provider.length, 1);
});

test('a stale on-site ASK key still removes repeated questions and unconfirmed publication claims', async () => {
  const text = 'Liman je pravo mesto, proveriću pin na mapi.';
  for (const [reply, claimed] of [['Koliko ljudi Vam treba?', false], ['Zadatak je objavljen.', true]]) {
    const result = await needHarness(text, provider(text, { assistantMessage: reply,
      claimsUnperformedAction: claimed, dialogue: { ...dialogue('ASK'), questionKey: 'need.people_needed' } }), {
      activeFacts: onSiteFacts,
      classification: { current: true, decisions: [{ mode: 'ON_SITE', action: 'REUSE_EXISTING', categoryId: id(20), categoryLabel: 'Krečenje' }] },
    }).run();
    assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
    assert.equal(result.writes.length, 1);
    assert.notEqual(result.writes[0].args.p_assistant_message, reply);
    assert.match(result.writes[0].args.p_assistant_message, /mapi/u);
    assert.deepEqual(result.writes[0].args.p_proposals, []);
  }
});

test('known service without a decision preserves model prose and cannot invent catalog authority', async () => {
  const text = 'Pa najbolje ponude.';
  const result = await needHarness(text, provider(text), { activeFacts: herbarium }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  const message = result.writes[0].args.p_assistant_message;
  assert.doesNotMatch(message, DEAD_END);
  assert.equal(message, provider(text).assistantMessage);
  assert.equal(result.writes[0].args.p_taxonomy_plan,undefined);
  assert.equal(result.provider.length, 1);
});

test('an incomplete transport proposal does not rewrite known geography or classify the previous mode', async () => {
  const text='Ipak prevoz od Limana, kraj ćemo razjasniti.';
  for(const geography of [fact('need.task_geography',{mode:'POINT_TO_POINT',start:{city:'Novi Sad',label:'Liman'}},'Liman',text),
    {...fact('need.task_geography',null,'Liman',text),valueJson:'{invalid'}]) {
    const output=provider(text,{facts:[
      geography,
      fact('need.exact_address','Liman','Liman',text),
      fact('need.people_needed',2,'2',text),
    ]});
    const result=await needHarness(text,output,{activeFacts:herbarium,catalog:[
      {categoryId:id(30),label:'Izrada herbarijuma',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']},
    ]}).run();
    assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify(result.logs));
    assert.equal(result.writes.length,1);
    const write=result.writes[0];
    assert.equal(write.name,'rpc_ai_complete_need_turn_v2_service');
    assert.equal(write.args.p_safety,'CLARIFY');
    assert.deepEqual(write.args.p_proposals.map(p=>p.key),['need.people_needed']);
    assert.doesNotMatch(write.args.p_assistant_message,/sve potrebne|pregled je spreman/u);
    assert.equal(write.args.p_assistant_message,'Mesto nisam promenio. Gde se prevoz završava?');
    // Dopuna 8 t.4: the refused place reaches Gemini once more, as a structured result, for the reply text only.
    assert.equal(result.provider.length,2);
    assert.match(result.provider[1].url,/:generateContent$/);
    const check=result.provider[1].args;
    assert.match(check.systemInstruction.parts[0].text,/MENI TREBA[\s\S]*Mesto NIJE promenjeno/u);
    assert.equal(check.generationConfig.maxOutputTokens,256);
  }
});

test('catalog outage with known work never asks the user to repeat the service', async () => {
  const text = 'Pa najbolje ponude.';
  const result = await needHarness(text, provider(text), { activeFacts: herbarium, catalogUnavailable: true }).run();
  assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
  assert.equal(result.writes.length, 1);
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.writes[0].args.p_assistant_message, provider(text).assistantMessage);
  assert.equal(result.provider.length, 1);
});

test('ambiguous exact aliases never silently choose the first catalog leaf', async () => {
  const text = 'Pa najbolje ponude.';
  const alias = 'Izrada herbarijuma';
  const catalog = [
    { categoryId: id(30), label: 'Školski radovi', parentId: null, isLeaf: true, aliases: [alias], modes: ['REMOTE'] },
    { categoryId: id(31), label: 'Botanički radovi', parentId: null, isLeaf: true, aliases: [alias], modes: ['ON_SITE'] },
  ];
  for (const entries of [catalog, [...catalog].reverse()]) {
    const result = await needHarness(text, provider(text), { activeFacts: herbarium, catalog: entries }).run();
    assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
    assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
    assert.equal(result.writes[0].args.p_assistant_message, provider(text).assistantMessage);
    assert.equal(result.provider.length, 1);
  }
});

test('a rejected catalog identity cannot rewrite the model reply or enter the completion plan', async () => {
  const text = 'Pa najbolje ponude.';
  const output = provider(text, { taxonomyDecisions: [{ service: 'Izrada herbarijuma', mode: 'REMOTE', action: 'REUSE_EXISTING',
    categoryId: id(99), parentId: '', proposedPath: [], ambiguityPrompt: '', reason: 'Nevažeći identitet u katalogu.' }] });
  const result = await needHarness(text, output, { activeFacts: herbarium }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.writes[0].args.p_assistant_message, output.assistantMessage);
  assert.equal(result.writes[0].args.p_taxonomy_plan,undefined);
  assert.equal(result.provider.length, 1);
});

test('an exact catalog alias alone cannot invent a Gemini classification decision', async () => {
  const text = 'Pa najbolje ponude.';
  const result = await needHarness(text, provider(text), { activeFacts: herbarium, catalog: [
    { categoryId: id(30), label: 'Herbarijumi', parentId: null, isLeaf: true, aliases: ['Израда хербаријума'], modes: ['REMOTE'] },
  ] }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.writes[0].args.p_taxonomy_plan, undefined);
  assert.equal(result.provider.length, 1);
});

test('an ordinary Gemini acknowledgement survives an unchanged-service turn without a classification plan', async () => {
  const text = 'Hvala Vam na pomoći.';
  const reply = 'Razumem, ostali podaci ostaju kako smo ih dogovorili.';
  const result = await needHarness(text, provider(text, { assistantMessage: reply, dialogue: dialogue('ACK') }),
    { activeFacts: herbarium }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.provider.length, 1);
});

test('a model-marked unperformed action uses technical failure, never a fabricated successful reply', async () => {
  const text = 'Hvala Vam na pomoći.';
  const result = await needHarness(text, provider(text, {
    assistantMessage: 'Zadatak je objavljen.', claimsUnperformedAction:true, dialogue: dialogue('ACK'),
  }), { activeFacts: herbarium,correctionReply:'Zadatak je objavljen.',correctionClaimsSuccessfulSave:true }).run();
  assert.equal(result.writes.length,0,JSON.stringify(result.logs));
  assert.equal(result.events.at(-1)?.kind,'safe_error');
  assert.equal(result.provider.length,2);
});

test('a changed service preserves Gemini acknowledgement and independent facts without a fabricated catalog plan', async () => {
  const text = 'Ipak mi treba izrada makete, ne herbarijuma.';
  const reply = 'Razumem, potrebno je napraviti maketu.';
  const result = await needHarness(text, provider(text, {
    assistantMessage: reply, dialogue: dialogue('ACK'),
    facts: [fact('need.category', 'Izrada maketa', 'Izrada maketa', 'izrada makete')],
  }), { activeFacts: herbarium }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.equal(result.writes[0].args.p_taxonomy_plan,undefined);
  assert.equal(result.writes[0].args.p_proposals.find(item => item.key === 'need.category')?.value, 'Izrada maketa');
});

test('a unique known catalog leaf still needs the model decision until classification is accepted', async () => {
  const text = 'Pa najbolje ponude.';
  const catalog = [{ categoryId: id(30), label: 'Herbarijumi', parentId: null, isLeaf: true,
    aliases: ['Израда хербаријума'], modes: ['REMOTE'] }];
  const result = await needHarness(text, provider(text), { activeFacts: herbarium, catalog }).run();
  assert.equal(result.provider.length, 1);
  assert.match(runtimeText(result.provider[0].args), /taxonomyDecisions u ovom odgovoru mora/);
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
  assert.equal(result.writes[0].args.p_taxonomy_plan, undefined);
  for (const entries of [[{ ...catalog[0], modes: ['ON_SITE'] }], [...catalog, { ...catalog[0], categoryId: id(31) }]]) {
    const other = await needHarness(text, provider(text), { activeFacts: herbarium, catalog: entries }).run();
    assert.match(runtimeText(other.provider[0].args), /taxonomyDecisions u ovom odgovoru mora/);
  }
});

test('a changed execution mode cannot silently reuse an omitted taxonomy decision; a reworded description keeps it', async () => {
  const catalog = [{ categoryId: id(30), label: 'Herbarijumi', parentId: null, isLeaf: true,
    aliases: ['Izrada herbarijuma'], modes: ['REMOTE','ON_SITE'] }];
  // ROOT MASTER 09.12.2026: rewording the description is not a new classification (SQL digest and Edge fingerprint
  // both exclude it). A real change of the work is Gemini's call: a new decision or a new need.category.
  const reworded = 'Ipak opišite to kao kompletnu izradu herbarijuma sa sušenjem biljaka.';
  const kept = await needHarness(reworded, provider(reworded, { facts: [fact('need.description', 'Kompletna izrada herbarijuma sa sušenjem biljaka.', 'Opis', 'sa sušenjem biljaka')] }),
    { activeFacts: herbarium, catalog }).run();
  assert.equal(kept.writes[0].name, 'rpc_ai_complete_need_turn_v2_service', JSON.stringify(kept.logs));
  assert.equal(kept.writes[0].args.p_taxonomy_plan, undefined);
  for (const [text, change] of [
    ['Ipak se radi uživo u Novom Sadu.', fact('need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad' } }, 'Novi Sad', 'uživo u Novom Sadu')],
  ]) {
    const result = await needHarness(text, provider(text, { facts: [change] }), { activeFacts: herbarium, catalog }).run();
    assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
    assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service');
    assert.ok(result.writes[0].args.p_proposals.some(p => p.key === change.key));
    assert.equal(result.provider.length, 1);
    assert.doesNotMatch(result.writes[0].args.p_assistant_message, DEAD_END);
  }
});

test('unclassified service keeps a request-local Gemini decision reminder', async () => {
  const text = 'Pa najbolje ponude.';
  const result = await needHarness(text, provider(text), { activeFacts: herbarium }).run();
  const request = result.provider[0].args;
  assert.ok(request.generationConfig.responseSchema.properties.taxonomyDecisions, 'decision schema present');
  assert.match(runtimeText(request), /Usluga ovog zadatka je „Izrada herbarijuma“ \(REMOTE\)\. taxonomyDecisions u ovom odgovoru mora/);
  assert.doesNotMatch(JSON.stringify(request.systemInstruction), /Usluga ovog zadatka je/, 'reminder is not part of the cached stable prefix');
  // DEV e975537c- shape: AREA_BASED is ON_SITE.
  const onSite = facts([['need.category', 'statiranje'], ['need.task_geography', { mode: 'AREA_BASED', start: { city: 'Novi Sad', label: 'Novi Sad' } }]]);
  const second = await needHarness(text, provider(text), { activeFacts: onSite }).run();
  assert.match(runtimeText(second.provider[0].args), /„statiranje“ \(ON_SITE\)/);
});

test('a decision in the ready turn is validated and sent with the first-plan writer (the server can resolve it)', async () => {
  const text = 'Pa najbolje ponude.';
  const output = provider(text, { taxonomyDecisions: [{ service: 'Izrada herbarijuma', mode: 'REMOTE', action: 'CREATE_CHILD',
    categoryId: '', parentId: id(30), proposedPath: ['Izrada herbarijuma'], ambiguityPrompt: '', reason: 'Školski i hobi radovi po porudžbini.' }] });
  const result = await needHarness(text, output, { activeFacts: herbarium,
    catalog: [{ categoryId: id(30), label: 'Školski i kreativni radovi', parentId: null, isLeaf: false, aliases: [], modes: [] },
      { categoryId: id(31), label: 'Izrada maketa', parentId: id(30), isLeaf: true, aliases: [], modes: ['REMOTE', 'ON_SITE'] }] }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_with_first_plan_service');
  const plan = result.writes[0].args.p_taxonomy_plan;
  assert.equal(plan.proposals[0].service, 'Izrada herbarijuma');
  assert.equal(plan.proposals[0].action, 'CREATE_CHILD');
  assert.equal(plan.proposals[0].parentId, id(30));
});

test('DEV 5097976c-: a catalog UUID is never accepted as need.category; the human display label is kept', async () => {
  const text = 'Od sutra pa do kraja godine';
  const uuid = '00000000-0000-4000-8000-000000000103';
  const result = await needHarness(text, provider(text, { assistantMessage: 'Razumeo sam, krečenje stana u Novom Sadu.',
    facts: [fact('need.category', uuid, 'Krečenje i moleraj', 'Krecenje stana je u pitanju')] }), {
    activeFacts: facts([['need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Dositejeva' } }]]),
    catalog: [{ categoryId: uuid, label: 'Krečenje i moleraj', parentId: null, isLeaf: true, aliases: [], modes: ['ON_SITE'] }] }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  const category = result.writes[0].args.p_proposals.find(item => item.key === 'need.category');
  assert.equal(category.value, 'Krečenje i moleraj');
  assert.ok(!JSON.stringify(result.writes[0].args.p_proposals).includes(uuid));
  // The catalog label remains human-readable, but it does not create a classification plan.
  assert.equal(result.writes[0].args.p_taxonomy_plan, undefined);
});

test('a technical need.category without a human label is dropped; a stored UUID asks for the work in plain words', async () => {
  const text = 'Da.';
  const uuid = '00000000-0000-4000-8000-000000000103';
  const dropped = await needHarness(text, provider(text, { assistantMessage: 'Zabeleženo.', dialogue: dialogue('ACK'),
    facts: [fact('need.category', uuid, uuid, text), fact('need.people_needed', 1, '1', text)] })).run();
  assert.deepEqual(dropped.writes[0].args.p_proposals.map(item => item.key), ['need.people_needed']);
  for (const technical of ['need.category']) {
    const result = await needHarness(text, provider(text, { assistantMessage: 'Zabeleženo.', dialogue: dialogue('ACK'),
      facts: [fact('need.category', technical, technical, text)] })).run();
    assert.deepEqual(result.writes[0].args.p_proposals, [], technical);
  }
  // Existing DEV row: the stored fact is already a UUID and the model does not fix it.
  const stored = facts([['need.category', uuid], ['need.task_geography', { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Dositejeva' } }]]);
  const result = await needHarness(text, provider(text), { activeFacts: stored,
    correctionReply: 'Šta tačno treba da se uradi na ovom zadatku?' }).run();
  assert.match(runtimeText(result.provider[0].args), /need\.category je tehnički identifikator/);
  assert.equal(result.provider.length, 2, 'the incomplete review is explained by Gemini from the specific missing fact');
  assert.equal(result.writes[0].args.p_assistant_message, 'Šta tačno treba da se uradi na ovom zadatku?');
  assert.equal(result.writes[0].name, 'rpc_ai_complete_need_turn_v2_service', 'no plan is built for a technical identifier');
});

test('Need explicit false publication receives bounded correction while valid draft facts survive',async()=>{
  const text='Potrebne su 2 osobe.';
  const correctionReply='Za zadatak su potrebne dve osobe. Objava zahteva Vašu potvrdu pregleda.';
  const accepted={mode:'REMOTE',action:'REUSE_EXISTING',categoryId:id(30),categoryLabel:'Herbarijumi'};
  const reuse={service:'Izrada herbarijuma',...accepted,parentId:'',proposedPath:[],ambiguityPrompt:'',reason:'Isti posao.'};
  delete reuse.categoryLabel;
  const catalog=[{categoryId:id(30),label:'Herbarijumi',parentId:null,isLeaf:true,aliases:[],modes:['REMOTE']}];
  for(const classification of [undefined,{current:true,decisions:[accepted]}]) {
    const options={activeFacts:herbarium,catalog,classification,correctionReply};
    for(const claim of [true,false]) {
      const reply=claim?'Zadatak je objavljen.':'Zadatak nije objavljen. Objava zahteva Vašu potvrdu.';
      const output=provider(text,{assistantMessage:reply,dialogue:dialogue('ACK'),claimsUnperformedAction:claim,
        facts:[fact('need.people_needed',2,'2',text)],taxonomyDecisions:classification?[]:[reuse]});
      const result=await needHarness(text,output,options).run();
      assert.equal(result.provider.length,claim?2:1);
      assert.equal(result.events.at(-1)?.kind,'final',JSON.stringify(result.logs));
      assert.equal(result.writes.length,1);
      assert.equal(result.writes[0].args.p_assistant_message,claim?correctionReply:reply);
      assert.equal(result.writes[0].args.p_proposals.find(p=>p.key==='need.people_needed')?.value,2);
      if(claim) {
        const system=result.provider[1].args.systemInstruction.parts[0].text;
        assert.match(system,/Nezavisno validni predlozi/);
        assert.doesNotMatch(system,/ova poruka nije izmenila zadatak/);
      }
      assert.equal(result.calls.some(call=>/publish|activate|save_worker/.test(call.name)),false);
    }
  }
});

test('location (map) turns carry the decision schema and the same first-plan writer path', () => {
  const source = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  assert.match(source, /const factSchema = locationContext \? locationProviderSchema\(v2ProviderSchema\(maxProposals,mixedExecution\)\) : v2ProviderSchema\(maxProposals,mixedExecution\)/);
  assert.match(source, /const responseSchema = singlePass \? withSinglePassTaxonomySchema\(factSchema,singlePass\.catalog\) : factSchema;/,
    'the taxonomy schema wraps the location schema too');
  assert.match(source, /if \(singlePassActive && aiTurn\.intentAllowsChanges && !aiTurn\.geographyRejected && \['ALLOW','CLARIFY'\]\.includes\(aiTurn\.safety\)\) \{/,
    'valid map turns retain classification; rejected topology cannot bind the previous mode');
  assert.match(source, /\(locationContext \? 'rpc_ai_complete_need_location_turn_with_first_plan_service'/);
  assert.match(source, /needClassificationReminder\(/, 'the per-turn reminder is built for map turns as well');
});

// Client: unresolved catalog status is not evidence of missing user facts.
const readiness = () => sourceLoader({
  'src/data/reviewFactProblem': { reviewFactProblem: () => null },
  'src/lib/location': { normalizeNeedLocation: () => null, pointsMissing: () => ({ total: 0, done: 0 }) },
  'src/ui/v2/draftSummary': { completeDraftProposal: () => true },
})('src/features/ai/intake/intakeReviewReadiness.ts');
const conversation = category => ({ conversationId: CONVERSATION, status: 'OPEN', safety: 'ALLOW', messages: [],
  facts: category === undefined ? [] : [{ id: id(40), key: 'need.category', value: category, status: 'NEEDS_CONFIRMATION' }] });

test('client: pending classification preserves known descriptions and asks only for absent human labels', () => {
  const { taskReviewPreparationMessage } = readiness();
  const pending = { classificationState: 'PENDING_CLASSIFICATION', missingRequired: [] };
  assert.equal(taskReviewPreparationMessage(pending, conversation('Statiranje i pomoć na snimanju')),
    'Povezivanje usluge još nije potvrđeno. Proverite stanje; nije potrebno da ponavljate opis.');
  assert.equal(taskReviewPreparationMessage(pending, conversation('00000000-0000-4000-8000-000000000103')),
    'Kako biste jednom rečenicom opisali posao koji Vam treba?');
  assert.equal(taskReviewPreparationMessage({ missingRequired: [] }, conversation('Lektura i korektura teksta')),
    'Povezivanje usluge još nije potvrđeno. Proverite stanje; nije potrebno da ponavljate opis.');
  for (const state of ['READY', 'REVIEW_REQUIRED', 'STALE_CATALOG', 'CATALOG_UNAVAILABLE', 'SERVICE_MODE_CONFIRMATION_REQUIRED', 'UNKNOWN_FUTURE']) {
    for (const missingRequired of [[], ['need.price_rsd']]) {
      const message = taskReviewPreparationMessage({ classificationState: state, missingRequired }, conversation('Lektura'));
      assert.ok(message && message.length > 10, state); assert.doesNotMatch(message, DEAD_END, state);
    }
  }
  const nova = fs.readFileSync(path.join(ROOT, 'src/app/(app)/nova.tsx'), 'utf8');
  assert.doesNotMatch(nova, DEAD_END, 'NEED chat never shows the silent not-ready copy');
  assert.match(nova, /taskReviewPreparationMessage\(prepared\.podatak, next\)/);
});

test('client and Edge agree on what is a human service label', () => {
  const client = readiness();
  const edge = sourceLoader({})('supabase/functions/_shared/singlePassTaxonomy.mjs');
  const corpus = ['Izrada herbarijuma', 'statiranje', 'Krečenje i moleraj', 'Časovi francuskog jezika', 'IT podrška', '3D štampa',
    'C++', 'Node.js', 'UI/UX', 'B2B',
    'Лектура текста', '00000000-0000-4000-8000-000000000103', 'Krečenje 00000000-0000-4000-8000-000000000103',
    'krecenje_i_moleraj', 'need.category', 'CAT_103', '12345', 'ab', '', '   ', 'x'.repeat(121), '<b>Lektura</b>', null, 42];
  for (const value of corpus) assert.equal(client.humanServiceLabel(value), edge.humanServiceLabel(value), String(value));
  assert.equal(edge.humanServiceLabel('00000000-0000-4000-8000-000000000103'), null);
  assert.equal(edge.humanServiceLabel('need.category'), null);
  for (const value of ['krecenje_i_moleraj', 'CAT_103'])
    assert.equal(edge.humanServiceLabel(value), value, 'shape alone does not establish an internal identifier');
  assert.equal(edge.humanServiceLabel(' Izrada herbarijuma '), 'Izrada herbarijuma');
  for (const value of ['Izrada herbarijuma', '00000000-0000-4000-8000-000000000103', ''])
    assert.equal(client.serviceConfirmationQuestion(value), edge.serviceConfirmationQuestion(value));
});

test('typed Need keeps named technologies through the real handler and client pending state', async () => {
  const client = readiness();
  for (const label of ['C++', 'Node.js', 'UI/UX', 'B2B']) {
    const text = `Potrebna mi je pomoć za ${label}.`;
    const typedCatalog = { schema: 'CATALOG_TREE_V2', catalogFingerprint: 'a'.repeat(64),
      snapshot: { version: 17, rootId: id(20), nodes: [
        { id: id(20), parentId: null, kind: 'ROOT', label: 'USKOČI', modes: [] },
        { id: id(30), parentId: id(20), kind: 'SERVICE', label, modes: ['REMOTE'] },
      ] } };
    const output = provider(text, { dialogue: dialogue('ACK'),
      facts: [fact('need.category', label, label, text)],
      taxonomyDecisions: [{ service: label, mode: 'REMOTE', action: 'REUSE_EXISTING',
        categoryId: id(30), parentId: '', path: [], ambiguityPrompt: '' }] });
    const result = await needHarness(text, output, { typedCatalog, activeFacts: facts([
      ['need.task_geography', { mode: 'REMOTE' }], ['need.handoff', { required: false }],
    ]) }).run();
    assert.equal(result.events.at(-1)?.kind, 'final', JSON.stringify(result.logs));
    assert.equal(result.provider.length, 1);
    assert.equal(result.writes.length, 1);
    const write = result.writes[0];
    assert.equal(write.name, 'rpc_ai_complete_need_turn_with_first_plan_service', label);
    assert.equal(write.args.p_proposals.find(item => item.key === 'need.category')?.value, label);
    assert.equal(write.args.p_taxonomy_plan.schema, 'CATALOG_CAPTURE_V2');
    assert.equal(write.args.p_taxonomy_plan.proposals[0].categoryId, id(30));
    assert.equal(client.humanServiceLabel(label), label);
    assert.equal(client.taskReviewPreparationMessage({ classificationState: 'PENDING_CLASSIFICATION', missingRequired: [] }, conversation(label)),
      'Povezivanje usluge još nije potvrđeno. Proverite stanje; nije potrebno da ponavljate opis.');
  }
});

test('one mixed task preserves both allowed scopes and sends one complete canonical plan in one Gemini call', async () => {
  const text='Časovi francuskog, može onlajn ili uživo na Limanu.';
  const service='Časovi francuskog';
  const categoryId=id(30);
  const existing=facts([['need.title',service],['need.category',service],['need.description','Potrebni su časovi francuskog.'],
    ['need.people_needed',1],['need.price_mode','OFFERS'],['need.schedule_kind','FLEXIBLE'],['need.task_country_code','RS']]);
  const geo={mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman',label:'Liman'},acceptsRemote:true};
  const proposed=[fact('need.task_geography',geo,'Liman ili onlajn',text),fact('need.handoff',{required:false},'Onlajn',text)];
  const catalog=[{categoryId,label:service,parentId:null,isLeaf:true,aliases:[],modes:['ON_SITE','REMOTE']}];
  const decisions=['ON_SITE','REMOTE'].map(mode=>({service,mode,action:'REUSE_EXISTING',categoryId,parentId:'',proposedPath:[],ambiguityPrompt:'',reason:'Postojeća usluga.'}));
  const result=await needHarness(text,provider(text,{facts:proposed,taxonomyDecisions:decisions}),{activeFacts:existing,catalog,mixedExecution:true}).run();
  assert.equal(result.provider.length,1);
  assert.equal(result.writes.length,1,JSON.stringify(result.logs));
  const write=result.writes[0];
  assert.equal(write.name,'rpc_ai_complete_need_turn_with_first_plan_service');
  assert.equal(write.args.p_proposals.find(p=>p.key==='need.task_geography').value.acceptsRemote,true);
  assert.deepEqual(write.args.p_taxonomy_plan.proposals.map(p=>p.mode),['ON_SITE','REMOTE']);
  assert.ok(write.args.p_taxonomy_plan.proposals.every(p=>p.categoryId===categoryId));
  assert.deepEqual(write.args.p_taxonomy_plan.proposals[1].handoff,{required:false});
  const disabled=await needHarness(text,provider(text,{facts:proposed}),{activeFacts:existing,catalog}).run();
  assert.equal(disabled.writes[0].name,'rpc_ai_complete_need_turn_v2_service');
  assert.ok(!disabled.writes[0].args.p_proposals.some(p=>p.key==='need.task_geography'));
});

test('a neutral budget confirmation with unchanged work is not replaced by classification status', async () => {
  const text = 'Da, potvrdio sam da želim ponude.';
  const reply = 'U redu, potvrdili ste da želite ponude.';
  const result = await needHarness(text, provider(text, { assistantMessage: reply, dialogue: dialogue('ACK') }),
    { activeFacts: herbarium }).run();
  assert.equal(result.writes.length, 1, JSON.stringify(result.logs));
  assert.equal(result.writes[0].args.p_assistant_message, reply);
  assert.equal(result.provider.length, 1);
});

test('the last accepted decision reaches the model; a malformed one is refused as invalid context', async () => {
  const { needClassificationReminder, priorClassificationText } = await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const typed = { verifiedComplete: true, typedEnvelope: {} };
  const prior = { current: true, decisions: [{ mode: 'ON_SITE', action: 'CREATE_CHILD', parentId: id(40), parentLabel: 'Dvorište, bašta i poljoprivreda',
    path: [{ kind: 'SERVICE', label: 'Pčelarske usluge', modes: ['ON_SITE'] }] }] };
  const text = needClassificationReminder('Pregled košnica', 'ON_SITE', typed, true, prior);
  assert.match(text, /Prethodna prihvaćena odluka u ovom razgovoru: ON_SITE: CREATE_CHILD parentId=00000000-0000-4000-8000-000000000040 „Dvorište, bašta i poljoprivreda“, path SERVICE „Pčelarske usluge“ \[ON_SITE\]\./);
  assert.match(text, /taxonomyDecisions=\[\]; server proverava i zadržava prethodno prihvaćen identitet/);
  assert.doesNotMatch(text, /doslovno istu odluku/);
  assert.match(needClassificationReminder('Pregled košnica', 'ON_SITE', typed, false, prior), /doslovno istu odluku/);
  assert.doesNotMatch(needClassificationReminder('Pregled košnica', 'ON_SITE', typed), /Prethodna/);
  assert.match(priorClassificationText({ current: false, decisions: [{ mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: id(41), categoryLabel: 'Kaligrafija' }] }),
    /REMOTE: REUSE_EXISTING categoryId=00000000-0000-4000-8000-000000000041 „Kaligrafija“\. Od tada su promenjeni/);
  const ok = await needHarness('Pa najbolje ponude.', provider('Pa najbolje ponude.'), { activeFacts: herbarium,
    classification: { current: true, decisions: [{ mode: 'REMOTE', action: 'REUSE_EXISTING', categoryId: id(30), categoryLabel: 'Herbarijumi' }] } }).run();
  assert.equal(ok.provider.length, 1);
  const none = await needHarness('Pa najbolje ponude.', provider('Pa najbolje ponude.'), { activeFacts: herbarium, classification: null }).run();
  assert.equal(none.provider.length, 1);
  const bad = await needHarness('Pa najbolje ponude.', provider('Pa najbolje ponude.'), { activeFacts: herbarium,
    classification: { current: true, decisions: [{ mode: 'BOTH', action: 'REUSE_EXISTING' }] } }).run();
  assert.equal(bad.status, 502);
  assert.equal(bad.provider.length, 0, 'invalid context never reaches the provider');
});
