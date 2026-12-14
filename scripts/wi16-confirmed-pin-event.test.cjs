'use strict';
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
function loadWith(globals) {
  const modules = new Map();
  const load = name => {
    if (modules.has(name)) return modules.get(name).exports;
    const filename = path.join(ROOT, name);
    const js = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename.replace(/\.mjs$/, '.ts'),
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
    const mod = { exports: {} }; modules.set(name, mod);
    new Function('require', 'module', 'exports', ...Object.keys(globals), js)(
      target => load(path.relative(ROOT, path.resolve(path.dirname(filename), target)).replaceAll(path.sep, '/')),
      mod, mod.exports, ...Object.values(globals));
    return mod.exports;
  };
  return load;
}
const REVISION = 'a'.repeat(64), HASH = 'b'.repeat(64);
const budget = value => ({ ok: true, body: { getReader: () => { let done = false; return {
  read: async () => done ? { done: true } : (done = true, { done: false, value: new TextEncoder().encode(JSON.stringify(value)) }), cancel() {},
}; } } });
function harness({ state = 'READY', admitted = true, providerOk = true, providerEnabled = true, apiKey = 'fixture', rewrite = true,
  finishReason = 'STOP', blockReason = null, blocked = false, completionFails = false, trackBudget = false, providerFailures = 0,
  history = [{ role: 'USER', body: 'Treba mi pomoć pri selidbi na Detelinari.' }], contextOverrides = {} } = {}) {
  const calls = [], provider = [], reservations = [], seen = new Set();
  const load = loadWith({ fetch: async (url, init) => { reservations.push(JSON.parse(init.body));
    const id = reservations.at(-1).p_operation_id, allowed = admitted && (!trackBudget || !seen.has(id)); seen.add(id);
    return budget({ admitted: allowed, replay: !allowed, reservationId: allowed ? '11111111-2222-4333-8444-555555555555' : null,
      code: allowed ? 'AI_TEST_RESERVED' : 'AI_TEST_OPERATION_REPLAY' }); } });
  const { confirmedPinEvent } = load('supabase/functions/_shared/confirmedPinEvent.ts');
  const rpc = async (name, args) => {
    calls.push({ name, args });
    return name === 'rpc_ai_confirmed_pin_context_service'
      ? { ok: true, data: state === 'DONE' ? { state, assistantMessageId: '11111111-2222-4333-8444-555555555555' }
        : state === 'PREPARED' ? { state, contextHash: HASH, assistantMessage: 'Potvrdili ste mesto zadatka u Novom naselju.',
          titleDepends: true, title: 'Selidba', descriptionDepends: true, description: 'Potrebna dva radnika.' }
        : { state, contextHash: HASH, history,
          previousGeography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } },
          geography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } }, confirmedSlots: ['start'],
          title: 'Selidba na Detelinari', description: 'Potrebna dva radnika na Detelinari.', ...contextOverrides } }
      : name === 'rpc_ai_store_confirmed_pin_result_service' ? { ok: true, data: { state: 'PREPARED' } }
      : completionFails ? { ok: false, data: { message: 'TRANSIENT_WRITE_FAILURE' } }
      : { ok: true, data: { state: 'DONE', assistantMessageId: '22222222-2222-4333-8444-555555555555' } };
  };
  const fetcher = async (_url, init) => { provider.push(JSON.parse(init.body)); return { ok: providerOk && providerFailures-- <= 0,
    json: async () => ({ ...(blockReason ? { promptFeedback: { blockReason } } : {}), candidates: [{
      finishReason, ...(blocked ? { safetyRatings: [{ blocked: true }] } : {}), content: { parts: [{ text: JSON.stringify({
      assistantMessage: 'Potvrdili ste mesto zadatka u Novom naselju.',
      titleDependsOnPreviousPlace: rewrite, title: rewrite ? 'Selidba' : '',
      descriptionDependsOnPreviousPlace: rewrite, description: rewrite ? 'Potrebna dva radnika.' : '',
    }) }] } }] }) };
  };
  const run = clientRequestId => confirmedPinEvent({ rpc, fetcher, supabaseUrl: 'https://test.invalid', serviceRoleKey: 'sb_secret_fixture',
    accountId: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', conversationId: 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff',
    revision: REVISION, apiKey, model: 'gemini-3.8-flash', providerEnabled, clientRequestId });
  return { run, calls, provider, reservations };
}
test('confirmed pin is a typed result: Gemini sees the new public place and SQL writes one assistant acknowledgement', async () => {
  const h = harness();
  assert.deepEqual((await h.run()).body, { state: 'DONE', assistantMessageId: '22222222-2222-4333-8444-555555555555', authoritative: true });
  assert.deepEqual(h.calls.map(call => call.name), ['rpc_ai_confirmed_pin_context_service',
    'rpc_ai_store_confirmed_pin_result_service', 'rpc_ai_complete_confirmed_pin_event_service']);
  assert.equal(h.calls[1].args.p_location_revision, REVISION);
  assert.equal(h.calls[1].args.p_context_hash, HASH);
  assert.deepEqual(Object.keys(h.calls[1].args).sort(),
    ['p_account_id', 'p_assistant_message', 'p_context_hash', 'p_conversation_id', 'p_description',
      'p_description_depends', 'p_location_revision', 'p_title', 'p_title_depends']);
  assert.equal(h.calls[1].args.p_title, 'Selidba');
  assert.equal(h.calls[1].args.p_description, 'Potrebna dva radnika.');
  assert.match(h.provider[0].systemInstruction.parts[0].text, /Novo naselje/);
  assert.doesNotMatch(h.provider[0].systemInstruction.parts[0].text, /Privatna 1|latitudeE6|longitudeE6/);
  assert.equal(h.provider[0].contents.filter(item => item.role === 'user').length, 2, 'one historical user plus one request-local server event');
  assert.match(h.provider[0].contents.at(-1).parts[0].text, /SERVER PIN EVENT — NOT A CHAT MESSAGE/);
  assert.equal(h.provider[0].contents.at(-1).role, 'user', 'GenerateContent always ends in a user-typed provider turn');
  assert.equal(h.reservations.length, 1);
});
test('real alternating history ending in ASSISTANT appends a provider-only user event, with no private coordinates or fabricated chat write', async () => {
  const h = harness({ history: [
    { role: 'USER', body: 'Potreban mi je prevoz na Detelinari.' },
    { role: 'ASSISTANT', body: 'Potvrdite mesto na mapi.' },
  ] });
  assert.equal((await h.run()).status, 200);
  assert.deepEqual(h.provider[0].contents.map(row => row.role), ['user', 'model', 'user']);
  assert.match(h.provider[0].contents.at(-1).parts[0].text, /SERVER PIN EVENT/);
  assert.doesNotMatch(JSON.stringify(h.provider[0]), /latitudeE6|longitudeE6|privateAddress/);
  assert.deepEqual(h.calls.map(call => call.name), [
    'rpc_ai_confirmed_pin_context_service', 'rpc_ai_store_confirmed_pin_result_service',
    'rpc_ai_complete_confirmed_pin_event_service',
  ], 'no extra USER-message RPC or provider call');
  assert.equal(h.reservations.length, 1);
});

test('zero chat history still sends a provider user event without persisting a fake user message', async () => {
  const h = harness({ history: [] });
  assert.equal((await h.run()).status, 200);
  assert.deepEqual(h.provider[0].contents.map(row => row.role), ['user']);
  assert.equal(h.reservations.length, 1);
});

test('a pin can acknowledge a new place without rewriting independent copy', async () => {
  const h = harness({ rewrite: false });
  assert.equal((await h.run()).status, 200);
  assert.equal(h.calls[1].args.p_title_depends, false);
  assert.equal(h.calls[1].args.p_title, null);
  assert.equal(h.calls[1].args.p_description_depends, false);
  assert.equal(h.calls[1].args.p_description, null);
});
test('first confirmation, unchanged public geography and missing public copy use SQL only, without provider or reservation', async () => {
  const geography = { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } };
  for (const contextOverrides of [
    { previousGeography: null },
    { previousGeography: geography, geography },
    { title: null, description: null },
  ]) {
    const h = harness({ contextOverrides, providerEnabled: false, apiKey: '', admitted: false });
    assert.equal((await h.run()).status, 200);
    assert.equal(h.provider.length, 0);
    assert.equal(h.reservations.length, 0);
    assert.deepEqual(h.calls.map(call => call.name), ['rpc_ai_confirmed_pin_context_service',
      'rpc_ai_store_confirmed_pin_result_service', 'rpc_ai_complete_confirmed_pin_event_service']);
    assert.equal(h.calls[1].args.p_title_depends, false);
    assert.equal(h.calls[1].args.p_title, null);
    assert.equal(h.calls[1].args.p_description_depends, false);
    assert.equal(h.calls[1].args.p_description, null);
    assert.equal(h.calls[1].args.p_assistant_message, 'Potvrdili ste lokaciju na mapi.');
    assert.equal(h.calls[1].args.p_context_hash, HASH);
  }
});
test('a transport failure while writing a deterministic acknowledgement never triggers Gemini', async () => {
  const h = harness({ contextOverrides: { previousGeography: null }, completionFails: true,
    providerEnabled: false, admitted: false });
  assert.deepEqual(await h.run(), { status: 502, body: { code: 'PIN_EVENT_WRITE_FAILED' } });
  assert.equal(h.provider.length, 0);
  assert.equal(h.reservations.length, 0);
});
test('a changed route with public copy still requires semantic qualification, never silently rewrites it', async () => {
  const h = harness({ providerEnabled: false, contextOverrides: {
    previousGeography: { mode: 'POINT_TO_POINT', start: { city: 'Novi Sad' }, end: { city: 'Beograd' } },
    geography: { mode: 'POINT_TO_POINT', start: { city: 'Novi Sad' }, end: { city: 'Sremska Mitrovica' } },
    title: 'Prevoz do Beograda', description: null,
  } });
  assert.deepEqual(await h.run(), { status: 503, body: { code: 'AI_PROVIDER_NOT_CONFIGURED' } });
  assert.equal(h.calls.length, 1);
  assert.equal(h.reservations.length, 0);
});
test('a saved acknowledgement replays without another paid call or another message', async () => {
  const h = harness({ state: 'DONE' });
  assert.equal((await h.run()).status, 200);
  assert.equal(h.calls.length, 1); assert.equal(h.provider.length, 0); assert.equal(h.reservations.length, 0);
});
test('durable DONE and PREPARED pin results recover while Gemini is unavailable; READY does not infer', async () => {
  for (const state of ['DONE', 'PREPARED']) {
    const h = harness({ state, apiKey: '', providerEnabled: false });
    assert.equal((await h.run()).status, 200);
    assert.equal(h.provider.length, 0); assert.equal(h.reservations.length, 0);
  }
  const fresh = harness({ state: 'READY', apiKey: '', providerEnabled: false });
  assert.deepEqual(await fresh.run(), { status: 503, body: { code: 'AI_PROVIDER_NOT_CONFIGURED' } });
  assert.equal(fresh.provider.length, 0); assert.equal(fresh.reservations.length, 0);
});
test('a durable prepared answer completes after the previous completion failed, without budget or Gemini', async () => {
  const first = harness({ completionFails: true });
  assert.deepEqual(await first.run(), { status: 502, body: { code: 'PIN_EVENT_WRITE_FAILED' } });
  assert.equal(first.provider.length, 1); assert.equal(first.reservations.length, 1);
  const recovery = harness({ state: 'PREPARED', admitted: false });
  assert.equal((await recovery.run()).status, 200);
  assert.deepEqual(recovery.calls.map(call => call.name), ['rpc_ai_confirmed_pin_context_service', 'rpc_ai_complete_confirmed_pin_event_service']);
  assert.equal(recovery.provider.length, 0); assert.equal(recovery.reservations.length, 0);
});
test('budget refusal or provider failure leaves the already confirmed pin unchanged', async () => {
  for (const options of [{ admitted: false }, { providerOk: false }]) {
    const h = harness(options);
    assert.equal((await h.run()).status, options.admitted === false ? 503 : 502);
    assert.equal(h.calls.length, 1, 'no assistant write without a validated model answer');
  }
});

test('failed provider call can recover the same pin through an explicit retry without releasing its earlier reservation', async () => {
  const h = harness({ trackBudget: true, providerFailures: 1 });
  assert.equal((await h.run()).body.code, 'PIN_EVENT_PROVIDER_FAILED');
  assert.equal((await h.run()).body.code, 'PIN_EVENT_UNAVAILABLE');
  assert.equal(h.provider.length, 1, 'refresh cannot repeat the original paid attempt');
  assert.equal((await h.run('cccccccc-dddd-4eee-8fff-aaaaaaaaaaaa')).status, 200);
  assert.equal(h.provider.length, 2);
  assert.equal(h.reservations[0].p_operation_id, h.reservations[1].p_operation_id);
  assert.notEqual(h.reservations[0].p_operation_id, h.reservations[2].p_operation_id);
  assert.equal(h.calls.at(-1).args.p_location_revision, REVISION);
});

test('explicit retry admits a distinct operation; replay and a late first result remain idempotent', async () => {
  const seen = new Set(), reservations = [], calls = [], gates = [], arrivals = [];
  let prepared = null, completed = null, writes = 0;
  const load = loadWith({ fetch: async (_url, init) => {
    const request = JSON.parse(init.body), id = request.p_operation_id;
    reservations.push(id);
    const replay = seen.has(id); seen.add(id);
    return budget({ admitted: !replay, replay, reservationId: replay ? null : '11111111-2222-4333-8444-555555555555',
      code: replay ? 'AI_TEST_OPERATION_REPLAY' : 'AI_TEST_RESERVED' });
  } });
  const { confirmedPinEvent } = load('supabase/functions/_shared/confirmedPinEvent.ts');
  const rpc = async (name, args) => {
    calls.push(name);
    if (name === 'rpc_ai_confirmed_pin_context_service') return { ok: true, data: completed ?? prepared ?? {
      state: 'READY', contextHash: HASH, history: [], geography: { mode: 'STATIONARY', start: { city: 'Novi Sad' } },
      previousGeography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } },
      confirmedSlots: ['start'], title: 'Selidba na Detelinari', description: 'Dva radnika.',
    } };
    if (name === 'rpc_ai_store_confirmed_pin_result_service') {
      if (completed) return { ok: true, data: completed };
      if (prepared) return { ok: false, data: { message: 'PIN_EVENT_RESULT_CONFLICT' } };
      prepared = { state: 'PREPARED', contextHash: HASH, assistantMessage: args.p_assistant_message,
        titleDepends: false, title: null, descriptionDepends: false, description: null };
      // The first attempt stores its result, but its completion ACK fails.
      return { ok: true, data: { state: 'PREPARED' } };
    }
    if (!writes++) return { ok: false, data: { message: 'TRANSIENT_WRITE_FAILURE' } };
    assert.equal(args.p_assistant_message, 'Prvi odgovor potvrđuje mesto.');
    completed = { state: 'DONE', assistantMessageId: '22222222-2222-4333-8444-555555555555' };
    return { ok: true, data: completed };
  };
  const fetcher = () => new Promise(resolve => {
    gates.push(text => resolve({ ok: true, json: async () => ({
      candidates: [{ finishReason: 'STOP', content: { parts: [{ text: JSON.stringify({ assistantMessage: text,
        titleDependsOnPreviousPlace: false, title: '', descriptionDependsOnPreviousPlace: false, description: '' }) }] } }],
    }) }));
    for (const arrival of arrivals) if (gates.length >= arrival.count) arrival.resolve();
  });
  const run = clientRequestId => confirmedPinEvent({ rpc, fetcher, supabaseUrl: 'https://test.invalid',
    serviceRoleKey: 'sb_secret_fixture', accountId: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
    conversationId: 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff', revision: REVISION,
    apiKey: 'fixture', model: 'gemini-3.8-flash', providerEnabled: true, clientRequestId });
  // Wait on the actual mocked provider entry. An iteration count can expire
  // while WebCrypto is still scheduled when other test files run concurrently.
  const until = async count => {
    if (gates.length < count) await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('provider entry did not arrive')), 5000);
      arrivals.push({ count, resolve: () => { clearTimeout(timer); resolve(); } });
    });
    assert.equal(gates.length, count);
  };
  const initial = run(); await until(1);
  const retryId = 'cccccccc-dddd-4eee-8fff-aaaaaaaaaaaa';
  const retry = run(retryId); await until(2);
  assert.equal((await run(retryId)).status, 503, 'same retry ID cannot dispatch another provider call');
  assert.equal(gates.length, 2);
  assert.equal(seen.size, 2, 'both reservations are retained; initial and explicit retry differ');
  assert.equal(reservations[1], reservations[2]);
  gates[0]('Prvi odgovor potvrđuje mesto.');
  assert.equal((await initial).status, 502);
  gates[1]('Drugi odgovor potvrđuje mesto.');
  assert.equal((await retry).status, 200, 'retry recovers the first durable answer after SQL conflict');
  assert.equal(prepared.assistantMessage, 'Prvi odgovor potvrđuje mesto.');
  assert.equal(writes, 2);
  assert.equal((await run(retryId)).status, 200);
  assert.equal(gates.length, 2); assert.equal(reservations.length, 3, 'DONE replay does not reserve');
});
test('a blocked or incomplete Gemini candidate cannot write a parseable pin acknowledgement', async () => {
  for (const options of [{ finishReason: 'MAX_TOKENS' }, { finishReason: 'SAFETY' }, { finishReason: null },
    { blockReason: 'SAFETY' }, { blocked: true }]) {
    const h = harness(options);
    const result = await h.run();
    assert.equal(result.status, 502);
    assert.equal(result.body.code, 'PIN_EVENT_RESPONSE_INVALID');
    assert.deepEqual(h.calls.map(call => call.name), ['rpc_ai_confirmed_pin_context_service'],
      'provider refusal must not create an assistant message or revise the title');
    assert.equal(h.provider.length, 1);
  }
});
test('SQL event has a current-revision fence, idempotent assistant identity and no fabricated USER insert', () => {
  const source = fs.readFileSync(path.join(ROOT, 'supabase/migrations/20261211010000_need_confirmed_pin_event.sql'), 'utf8');
  const recovery = fs.readFileSync(path.join(ROOT, 'scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql'), 'utf8');
  assert.match(source, /current_review->>'revision' is distinct from p_location_revision/);
  assert.match(source, /source->>'sha256' is distinct from p_context_hash/);
  assert.match(source, /create unique index ai_messages_pin_event_once/);
  assert.match(source, /values\(p_account_id,c.id,'ASSISTANT'/);
  assert.doesNotMatch(source, /values\([^\n]*'USER'/);
  assert.match(recovery, /create table private\.ai_confirmed_pin_results/);
  assert.match(recovery, /create trigger ai_pin_guard_review_insert/);
  const client = fs.readFileSync(path.join(ROOT, 'src/app/(app)/nova.tsx'), 'utf8');
  assert.match(client, /await editor\.refresh\(\);[\s\S]*confirmSavedPin\(saved\.conversationId, saved\.revision,/);
  const edge = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  assert.match(edge, /const allowedKeys = pinMode \? pinKeys/);
  assert.match(edge, /pinMode && \(!exact\(body, pinKeys\) \|\| Object.hasOwn\(body, 'clientRequestId'\) && !isUuid\(body.clientRequestId\)/);
  assert.match(edge, /\(!pinMode && !isUuid\(body\.clientRequestId\)\)/);
  const pinHandler = edge.slice(edge.indexOf('if (pinMode) {', edge.indexOf('const allowedKeys = pinMode')),
    edge.indexOf('let history: any[]', edge.indexOf('const allowedKeys = pinMode')));
  assert.match(pinHandler, /providerEnabled: Deno\.env\.get\('AI_PROVIDER'\) === 'gemini'/);
  assert.doesNotMatch(pinHandler, /return response\(503, \{ code: 'AI_PROVIDER_NOT_CONFIGURED' \}\)/,
    'a durable result must reach the SQL-owned recovery before fresh-provider admission');
  assert.doesNotMatch(pinHandler, /rows\[0\]\.status !== 'OPEN'/,
    'a late replay after publication must reach the SQL-owned DONE result');
  const signedReview = fs.readFileSync(path.join(ROOT, 'supabase/migrations/20261021101159_staged_task_replacement.sql'), 'utf8');
  assert.match(signedReview, /source_hash:=encode\(extensions\.digest\(private\.ai_task_review_source\(c\.id\)::text,'sha256'\),'hex'\)/);
  assert.match(signedReview, /if source_hash<>r\.source_hash then raise exception 'TASK_REVIEW_STALE'/);
  const reviewSource = fs.readFileSync(path.join(ROOT, 'supabase/migrations/20260912213702_clean_v5_review_acceptance.sql'), 'utf8');
  assert.match(reviewSource, /'facts',coalesce\(\(select jsonb_agg\(to_jsonb\(f\)/);
  assert.match(reviewSource, /'messages',coalesce\(\(select jsonb_agg\(jsonb_build_object\('id',m\.id/);
});
test('SQL migration executes: only dependent title/description are proposed, other facts stay untouched', async () => {
  const { PGlite } = require('@electric-sql/pglite');
  const db = new PGlite();
  const migration = fs.readFileSync(path.join(ROOT, 'supabase/migrations/20261211010000_need_confirmed_pin_event.sql'), 'utf8');
  const recovery = fs.readFileSync(path.join(ROOT, 'scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql'), 'utf8');
  const account = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', conversation = 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff';
  const q = async (sql, args = []) => (await db.query(sql, args)).rows;
  try {
    await db.exec(`create schema private; create schema extensions; create schema auth; create role service_role; create role anon; create role authenticated;
      create function auth.uid() returns uuid language sql stable as $$select 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee'::uuid$$;
      create function auth.role() returns text language sql stable as $$select 'service_role'::text$$;
      create function extensions.gen_random_uuid() returns uuid language sql as $$select gen_random_uuid()$$;
      create table public.ai_conversations(id uuid primary key,account_id uuid,purpose text,fact_schema_version text,status text,bound_need_id uuid);
      create table public.ai_messages(id uuid primary key default gen_random_uuid(),account_id uuid,conversation_id uuid,
        role text,body text,safety text,proposed_fact_ids uuid[] default '{}');
      create table public.ai_structured_facts(id uuid primary key default gen_random_uuid(),account_id uuid,conversation_id uuid,
        subject_need_id uuid,fact_key text,fact_value jsonb,status text,source text,scope text,confidence numeric,
        evidence_excerpt text,confirmed_by_user_id uuid,confirmed_at timestamptz,
        fact_schema_version text,value_type text,display_value text,
        created_at timestamptz default clock_timestamp(),superseded_at timestamptz,superseded_by uuid);
      create table private.need_fact_registry(fact_key text primary key,value_type text);
      create table private.ai_task_reviews(id uuid primary key,conversation_id uuid,account_id uuid);
      create table private.ai_task_review_commands(review_id uuid,state text);
      insert into private.need_fact_registry values('need.title','TEXT'),('need.description','TEXT');
      create table private.pin_test_state(conversation_id uuid primary key,revision text,context_hash text);
      create function private.need_location_review_document(cid uuid) returns jsonb language sql stable as $$
        select jsonb_build_object('revision',revision,'confirmed',true,'value',jsonb_build_object('resolvedLocation',
          jsonb_build_object('points',jsonb_build_array(jsonb_build_object('slot','start')))))
        from private.pin_test_state where conversation_id=cid $$;
      create function private.ai_need_turn_context(cid uuid) returns jsonb language sql stable as $$
        select jsonb_build_object('sha256',context_hash,'context',jsonb_build_object('history','[]'::jsonb))
        from private.pin_test_state where conversation_id=cid $$;
      create function private.normalize_need_location(v jsonb) returns jsonb language sql immutable as $$select v$$;
      create function private.validate_need_v2_fact(k text,v jsonb) returns void language plpgsql as $$
        begin if k not in ('need.task_geography','need.resolved_location')
          and (jsonb_typeof(v)<>'string' or length(v#>>'{}')<2)
          then raise exception 'V2_FACT_INVALID' using errcode='22023'; end if; end $$;`);
    await db.exec(migration);
    await db.exec(recovery);
    await q(`insert into public.ai_conversations values($1,$2,'NEED_INTAKE','NEED_FACT_V2','OPEN',null)`, [conversation, account]);
    await q('insert into private.pin_test_state values($1,$2,$3)', [conversation, REVISION, HASH]);
    const old = '11111111-2222-4333-8444-555555555555', now = '22222222-3333-4444-8555-666666666666';
    await q(`insert into public.ai_structured_facts(id,account_id,conversation_id,fact_key,fact_value,status,source,
      superseded_at,superseded_by) values($1,$2,$3,'need.task_geography',$4,'CONFIRMED','EXPLICIT_USER_ANSWER',now(),$5)`,
      [old, account, conversation, JSON.stringify({ mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } }), now]);
    await q(`insert into public.ai_structured_facts(id,account_id,conversation_id,fact_key,fact_value,status,source)
      values($1,$2,$3,'need.task_geography',$4,'CONFIRMED','EXPLICIT_USER_ANSWER')`,
      [now, account, conversation, JSON.stringify({ mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } })]);
    for (const [key, value] of [['need.title', 'Selidba na Detelinari'], ['need.description', 'Dva radnika na Detelinari.']])
      await q('insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source) values($1,$2,$3,$4,$5,$6)',
        [account, conversation, key, JSON.stringify(value), 'CONFIRMED', 'EXPLICIT_USER_ANSWER']);
    await q('insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source) values($1,$2,$3,$4,$5,$6)',
      [account, conversation, 'need.price_rsd', JSON.stringify(5000), 'CONFIRMED', 'EXPLICIT_USER_ANSWER']);
    assert.equal((await q('select count(*)::int n from private.ai_confirmed_pin_pending'))[0].n, 0,
      'ordinary fact inserts must not create a pin event');
    await q('insert into private.ai_confirmed_pin_pending(conversation_id,account_id,location_revision) values($1,$2,$3)',
      [conversation, account, REVISION]);
    await assert.rejects(() => q('insert into private.ai_task_reviews values(gen_random_uuid(),$1,$2)',
      [conversation, account]), /PIN_EVENT_PENDING/);
    await assert.rejects(() => q('select public.rpc_ai_confirmed_pin_context_service($1,$2,$3)',
      [account, conversation, 'b'.repeat(64)]), /PIN_EVENT_STALE/);
    const context = (await q('select public.rpc_ai_confirmed_pin_context_service($1,$2,$3) value', [account, conversation, REVISION]))[0].value;
    assert.equal(context.state, 'READY');
    assert.equal(context.previousGeography.start.area, 'Detelinara');
    assert.equal(context.geography.start.area, 'Novo naselje');
    assert.deepEqual(context.confirmedSlots, ['start']);
    const beforeReviewSource = JSON.stringify(await q('select fact_key,fact_value from public.ai_structured_facts where superseded_at is null order by fact_key'));
    const args = [account, conversation, REVISION, HASH, 'Mesto je sada Novo naselje.', true, 'Selidba', true, 'Dva radnika.'];
    assert.equal((await q('select public.rpc_get_ai_confirmed_pin_state($1) value', [conversation]))[0].value.state, 'PENDING');
    const stored = (await q('select public.rpc_ai_store_confirmed_pin_result_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value', args))[0].value;
    assert.equal(stored.state, 'PREPARED');
    const conflicting = [...args]; conflicting[4] = 'Drugi odgovor o istom mestu.';
    await assert.rejects(() => q('select public.rpc_ai_store_confirmed_pin_result_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value', conflicting),
      /PIN_EVENT_RESULT_CONFLICT/);
    assert.equal((await q('select public.rpc_ai_confirmed_pin_context_service($1,$2,$3) value', [account, conversation, REVISION]))[0].value.state, 'PREPARED');
    const completed = (await q('select public.rpc_ai_complete_confirmed_pin_event_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value', args))[0].value;
    assert.equal(completed.state, 'DONE');
    assert.equal((await q('select public.rpc_get_ai_confirmed_pin_state($1) value', [conversation]))[0].value.state, 'SETTLED');
    assert.equal((await q('select count(*)::int n from private.ai_confirmed_pin_results'))[0].n, 0,
      'a completed event must not retain a second plaintext answer copy');
    await q('insert into private.ai_task_reviews values(gen_random_uuid(),$1,$2)', [conversation, account]);
    assert.equal((await q("select count(*)::int n from public.ai_messages where role='USER'"))[0].n, 0);
    assert.equal((await q("select count(*)::int n from public.ai_messages where role='ASSISTANT'"))[0].n, 1);
    assert.equal((await q("select cardinality(proposed_fact_ids) n from public.ai_messages where role='ASSISTANT'"))[0].n, 2);
    const facts = await q("select fact_key,fact_value from public.ai_structured_facts where superseded_at is null order by fact_key");
    assert.equal(facts.find(row => row.fact_key === 'need.task_geography').fact_value.start.area, 'Novo naselje');
    assert.equal(facts.find(row => row.fact_key === 'need.title').fact_value, 'Selidba');
    assert.equal(facts.find(row => row.fact_key === 'need.description').fact_value, 'Dva radnika.');
    assert.equal(facts.find(row => row.fact_key === 'need.price_rsd').fact_value, 5000);
    assert.notEqual(JSON.stringify(facts), beforeReviewSource, 'signed review source facts changed and prior digest must be stale');
    assert.deepEqual((await q("select fact_key,status,source from public.ai_structured_facts where superseded_at is null and fact_key in('need.title','need.description') order by fact_key")),
      [{ fact_key: 'need.description', status: 'NEEDS_CONFIRMATION', source: 'AI_INFERENCE' },
        { fact_key: 'need.title', status: 'NEEDS_CONFIRMATION', source: 'AI_INFERENCE' }]);
    const replay = (await q('select public.rpc_ai_complete_confirmed_pin_event_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value', args))[0].value;
    assert.equal(replay.assistantMessageId, completed.assistantMessageId);
    assert.equal(replay.idempotentReplay, true);
    assert.equal((await q('select count(*)::int n from public.ai_messages'))[0].n, 1);
    const independent = '33333333-4444-4555-8666-777777777777';
    await q(`insert into public.ai_conversations values($1,$2,'NEED_INTAKE','NEED_FACT_V2','OPEN',null)`, [independent, account]);
    await q('insert into private.pin_test_state values($1,$2,$3)', [independent, REVISION, HASH]);
    await q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source)
      values($1,$2,'need.title',$3,'CONFIRMED','EXPLICIT_USER_ANSWER')`, [account, independent, JSON.stringify('Pomoć pri selidbi')]);
    await q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source)
      values($1,$2,'need.task_geography',$3,'CONFIRMED','EXPLICIT_USER_ANSWER')`,
      [account, independent, JSON.stringify({ mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } })]);
    await q('insert into private.ai_confirmed_pin_pending(conversation_id,account_id,location_revision) values($1,$2,$3)',
      [independent, account, REVISION]);
    const untouched = await q('select id,fact_value,status from public.ai_structured_facts where conversation_id=$1', [independent]);
    await assert.rejects(() => q('select public.rpc_ai_store_confirmed_pin_result_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value',
      [account, independent, REVISION, HASH, 'Mesto je potvrđeno.', true, 'Nepovezan naslov', false, null]), /PIN_EVENT_REWRITE_INVALID/);
    await q('select public.rpc_ai_store_confirmed_pin_result_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value',
      [account, independent, REVISION, HASH, 'Mesto je potvrđeno.', false, null, false, null]);
    const noRewrite = (await q('select public.rpc_ai_complete_confirmed_pin_event_service($1,$2,$3,$4,$5,$6,$7,$8,$9) value',
      [account, independent, REVISION, HASH, 'Mesto je potvrđeno.', false, null, false, null]))[0].value;
    assert.equal(noRewrite.state, 'DONE');
    assert.deepEqual(await q('select id,fact_value,status from public.ai_structured_facts where conversation_id=$1', [independent]), untouched);
    const writerConversation = '44444444-5555-4666-8777-888888888888';
    await q(`insert into public.ai_conversations values($1,$2,'NEED_INTAKE','NEED_FACT_V2','OPEN',null)`, [writerConversation, account]);
    await q('insert into private.pin_test_state values($1,$2,$3)', [writerConversation, REVISION, HASH]);
    const pinValue = { taskCountryCode: 'RS', geography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } },
      exactAddress: null, accessNotes: null, resolvedLocation: { points: [{ slot: 'start', latitudeE6: 45100000, longitudeE6: 19800000 }] } };
    const savedPin = (await q('select public.rpc_save_need_location_review($1,$2,$3,true) value',
      [writerConversation, REVISION, JSON.stringify(pinValue)]))[0].value;
    assert.equal(savedPin.saved, true);
    assert.deepEqual(await q('select location_revision from private.ai_confirmed_pin_pending where conversation_id=$1', [writerConversation]),
      [{ location_revision: REVISION }]);
  } finally { await db.close(); }
});
