'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), ts = require('typescript');
const { PGlite } = require('@electric-sql/pglite');
const ROOT = path.resolve(__dirname, '..'), PACKAGE = path.join(ROOT, 'scripts/lab/confirmed-pin-recovery-20261214');
const ACCOUNT = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', CID = 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff';
const REVISION = 'a'.repeat(64), BEFORE = 'b'.repeat(64), CURRENT = 'c'.repeat(64);

function loadEdge(fetch) {
  const cache = new Map();
  const load = filename => {
    if (cache.has(filename)) return cache.get(filename).exports;
    const mod = { exports: {} }; cache.set(filename, mod);
    const js = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename.replace(/\.mjs$/, '.ts'),
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
    new Function('require', 'module', 'exports', 'fetch', js)(name => load(path.resolve(path.dirname(filename), name)), mod, mod.exports, fetch);
    return mod.exports;
  };
  return load(path.join(ROOT, 'supabase/functions/_shared/confirmedPinEvent.ts')).confirmedPinEvent;
}

async function fixture() {
  const db = new PGlite(), q = async (sql, args = []) => (await db.query(sql, args)).rows;
  await db.exec(`create schema private; create schema extensions; create schema auth;
    create role service_role; create role anon; create role authenticated;
    create function auth.uid() returns uuid language sql stable as $$select '${ACCOUNT}'::uuid$$;
    create function auth.role() returns text language sql stable as $$select 'service_role'::text$$;
    create function extensions.gen_random_uuid() returns uuid language sql as $$select gen_random_uuid()$$;
    create table public.ai_conversations(id uuid primary key,account_id uuid,purpose text,fact_schema_version text,status text,bound_need_id uuid);
    create table public.ai_messages(id uuid primary key default gen_random_uuid(),account_id uuid,conversation_id uuid,
      role text,body text,safety text,proposed_fact_ids uuid[] default '{}');
    create table public.ai_structured_facts(id uuid primary key default gen_random_uuid(),account_id uuid,conversation_id uuid,
      subject_need_id uuid,fact_key text,fact_value jsonb,status text,source text,scope text,confidence numeric,
      evidence_excerpt text,confirmed_by_user_id uuid,confirmed_at timestamptz,fact_schema_version text,value_type text,display_value text,
      created_at timestamptz default clock_timestamp(),superseded_at timestamptz,superseded_by uuid);
    create table private.need_fact_registry(fact_key text primary key,value_type text);
    insert into private.need_fact_registry values('need.title','TEXT'),('need.description','TEXT');
    create table private.ai_task_reviews(id uuid primary key,conversation_id uuid,account_id uuid);
    create table private.ai_task_review_commands(review_id uuid,state text);
    create table private.pin_test_state(conversation_id uuid primary key,revision text,context_hash text);
    create function private.need_location_review_document(cid uuid) returns jsonb language sql stable as $$
      select jsonb_build_object('revision',revision,'confirmed',true,'value',jsonb_build_object('resolvedLocation',
        jsonb_build_object('points',jsonb_build_array(jsonb_build_object('slot','start'))))) from private.pin_test_state where conversation_id=cid $$;
    create function private.ai_need_turn_context(cid uuid) returns jsonb language sql stable as $$
      select jsonb_build_object('sha256',context_hash,'context',jsonb_build_object('history',coalesce((select jsonb_agg(
        jsonb_build_object('role',role,'body',body)) from public.ai_messages where conversation_id=cid),'[]'::jsonb)))
      from private.pin_test_state where conversation_id=cid $$;
    create function private.normalize_need_location(v jsonb) returns jsonb language sql immutable as $$select v$$;
    create function private.validate_need_v2_fact(k text,v jsonb) returns void language plpgsql as $$
      begin if k not in ('need.task_geography','need.resolved_location') and (jsonb_typeof(v)<>'string' or length(v#>>'{}')<2)
        then raise exception 'V2_FACT_INVALID' using errcode='22023'; end if; end $$;`);
  await db.exec(fs.readFileSync(path.join(ROOT, 'supabase/migrations/20261211010000_need_confirmed_pin_event.sql'), 'utf8'));
  await db.exec(fs.readFileSync(path.join(ROOT, 'scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql'), 'utf8'));
  await db.exec(fs.readFileSync(path.join(PACKAGE, 'rollback-definitions.sql'), 'utf8'));
  await q("insert into public.ai_conversations values($1,$2,'NEED_INTAKE','NEED_FACT_V2','OPEN',null)", [CID, ACCOUNT]);
  await q('insert into private.pin_test_state values($1,$2,$3)', [CID, REVISION, BEFORE]);
  const old = '11111111-2222-4333-8444-555555555555', now = '22222222-3333-4444-8555-666666666666';
  await q(`insert into public.ai_structured_facts(id,account_id,conversation_id,fact_key,fact_value,status,source,superseded_at,superseded_by)
    values($1,$2,$3,'need.task_geography',$4,'CONFIRMED','EXPLICIT_USER_ANSWER',now(),$5)`,
    [old, ACCOUNT, CID, JSON.stringify({ mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } }), now]);
  await q(`insert into public.ai_structured_facts(id,account_id,conversation_id,fact_key,fact_value,status,source)
    values($1,$2,$3,'need.task_geography',$4,'CONFIRMED','EXPLICIT_USER_ANSWER')`,
    [now, ACCOUNT, CID, JSON.stringify({ mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } })]);
  for (const [key, value] of [['need.title', 'Selidba na Detelinari'], ['need.description', 'Dva radnika na Detelinari.'], ['need.price_rsd', 5000]])
    await q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source)
      values($1,$2,$3,$4,'CONFIRMED','EXPLICIT_USER_ANSWER')`, [ACCOUNT, CID, key, JSON.stringify(value)]);
  await q('insert into private.ai_confirmed_pin_pending(conversation_id,account_id,location_revision) values($1,$2,$3)', [CID, ACCOUNT, REVISION]);
  const context = async () => (await q('select public.rpc_ai_confirmed_pin_context_service($1,$2,$3) value', [ACCOUNT, CID, REVISION]))[0].value;
  const invoke = async (name, args) => (await q(`select public.${name}(${args.map((_, n) => '$' + (n + 1)).join(',')}) value`, args))[0].value;
  const saved = () => q('select account_id,location_revision,context_hash,assistant_message,title_depends,title,description_depends,description from private.ai_confirmed_pin_results');
  const facts = () => q('select fact_key,fact_value,status,source from public.ai_structured_facts where superseded_at is null order by fact_key');
  return { db, q, context, invoke, saved, facts };
}

test('real pin SQL reproduces stale PREPARED dead end; existing explicit retry replaces only obsolete context and completes exact current facts', async () => {
  const h = await fixture();
  try {
    const oldArgs = [ACCOUNT, CID, REVISION, BEFORE, 'Mesto je Novo naselje.', true, 'Selidba', true, 'Dva radnika.'];
    await h.invoke('rpc_ai_store_confirmed_pin_result_service', oldArgs);
    assert.equal((await h.context()).state, 'PREPARED');
    const savedBefore = await h.saved();
    // Simulate a later canonical ordinary turn from another device. The pin is unchanged.
    await h.q("insert into public.ai_messages(account_id,conversation_id,role,body,safety) values($1,$2,'USER',$3,'ALLOW')",
      [ACCOUNT, CID, 'Dva radnika za treći sprat. Budžet je sada 6.000 dinara.']);
    await h.q("update public.ai_structured_facts set fact_value='\"Dva radnika za treći sprat.\"' where fact_key='need.description' and superseded_at is null");
    await h.q("update public.ai_structured_facts set fact_value='6000' where fact_key='need.price_rsd'");
    await h.q('update private.pin_test_state set context_hash=$1', [CURRENT]);
    const currentArgs = [ACCOUNT, CID, REVISION, CURRENT, 'Potvrdili ste Novo naselje.', true, 'Selidba', false, null];
    await assert.rejects(h.context, /PIN_EVENT_STALE/, 'historical context reader cannot recover');
    await assert.rejects(() => h.invoke('rpc_ai_complete_confirmed_pin_event_service', oldArgs), /PIN_EVENT_STALE/);
    await assert.rejects(() => h.invoke('rpc_ai_store_confirmed_pin_result_service', currentArgs), /PIN_EVENT_RESULT_CONFLICT/,
      'historical store also rejects a valid successor');
    assert.deepEqual(await h.saved(), savedBefore);
    const currentFacts = await h.facts();
    const beforeComplete = await h.q("select md5(prosrc) hash,proacl::text acl from pg_proc where oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure");
    await h.db.exec(fs.readFileSync(path.join(PACKAGE, 'definitions.sql'), 'utf8'));
    assert.deepEqual(await h.q("select md5(prosrc) hash,proacl::text acl from pg_proc where oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure"), beforeComplete);
    const context = await h.context();
    assert.equal(context.state, 'READY'); assert.equal(context.requiresExplicitRetry, true); assert.equal(context.contextHash, CURRENT);
    assert.equal(context.description, 'Dva radnika za treći sprat.');
    assert.deepEqual(await h.saved(), savedBefore, 'read alone never deletes the old durable answer');
    assert.deepEqual(await h.facts(), currentFacts);
    await assert.rejects(() => h.invoke('rpc_ai_store_confirmed_pin_result_service', oldArgs), /PIN_EVENT_STALE/);
    await assert.rejects(() => h.invoke('rpc_ai_store_confirmed_pin_result_service', ['cccccccc-dddd-4eee-8fff-aaaaaaaaaaaa', ...currentArgs.slice(1)]), /CONVERSATION_NOT_FOUND/);
    await assert.rejects(() => h.invoke('rpc_ai_store_confirmed_pin_result_service', [...currentArgs.slice(0, 2), 'd'.repeat(64), ...currentArgs.slice(3)]), /PIN_EVENT_STALE/);
    const reservations = [], seen = new Set(), provider = [], calls = [];
    let admit = false, finishReason = 'MAX_TOKENS', failCompletion = true;
    const edge = loadEdge(async (_url, init) => {
      const request = JSON.parse(init.body), replay = seen.has(request.p_operation_id);
      reservations.push(request.p_operation_id);
      if (admit && !replay) seen.add(request.p_operation_id);
      const payload = new TextEncoder().encode(JSON.stringify({ admitted: admit && !replay, replay,
        reservationId: admit && !replay ? 'dddddddd-eeee-4fff-8aaa-bbbbbbbbbbbb' : null,
        code: admit && !replay ? 'AI_TEST_RESERVED' : replay ? 'AI_TEST_OPERATION_REPLAY' : 'AI_TEST_BUDGET_EXHAUSTED' }));
      let read = false;
      return { ok: true, body: { getReader: () => ({ read: async () => read ? { done: true } : (read = true, { done: false, value: payload }), cancel() {} }) } };
    });
    const rpc = async (name, args) => {
      calls.push(name);
      if (name === 'rpc_ai_complete_confirmed_pin_event_service' && failCompletion)
        return { ok: false, data: { message: 'TRANSIENT_WRITE_FAILURE' } };
      const ordered = [args.p_account_id, args.p_conversation_id, args.p_location_revision];
      if (name !== 'rpc_ai_confirmed_pin_context_service') ordered.push(args.p_context_hash, args.p_assistant_message,
        args.p_title_depends, args.p_title, args.p_description_depends, args.p_description);
      try { return { ok: true, data: await h.invoke(name, ordered) }; }
      catch (error) { return { ok: false, data: { message: error.message } }; }
    };
    const run = clientRequestId => edge({ rpc, supabaseUrl: 'https://fixture.invalid', serviceRoleKey: 'fixture',
      accountId: ACCOUNT, conversationId: CID, revision: REVISION, apiKey: 'fixture', model: 'fixture', providerEnabled: true, clientRequestId,
      fetcher: async (_url, init) => { provider.push(JSON.parse(init.body)); return { ok: true, json: async () => ({
        candidates: [{ finishReason, content: { parts: [{ text: JSON.stringify({ assistantMessage: currentArgs[4],
          titleDependsOnPreviousPlace: true, title: 'Selidba', descriptionDependsOnPreviousPlace: false, description: '' }) }] } }],
      }) }; } });
    assert.deepEqual(await run(), { status: 409, body: { code: 'PIN_EVENT_STALE' } });
    assert.equal(reservations.length, 0); assert.equal(provider.length, 0);
    const retry = '11111111-2222-4333-8444-555555555555';
    assert.equal((await run(retry)).body.code, 'PIN_EVENT_UNAVAILABLE');
    assert.equal(provider.length, 0); assert.deepEqual(await h.saved(), savedBefore);
    admit = true;
    assert.equal((await run(retry)).body.code, 'PIN_EVENT_RESPONSE_INVALID');
    assert.equal(provider.length, 1); assert.deepEqual(await h.saved(), savedBefore);
    finishReason = 'STOP';
    assert.equal((await run(retry)).body.code, 'PIN_EVENT_UNAVAILABLE', 'retry transport replay cannot spend again');
    assert.equal(provider.length, 1);
    assert.equal((await run('22222222-3333-4444-8555-666666666666')).body.code, 'PIN_EVENT_WRITE_FAILED');
    assert.equal(provider.length, 2); assert.equal(seen.size, 2, 'both admitted reservations remain accounted');
    assert.match(provider[1].contents[0].parts[0].text, /6.000/);
    assert.equal((await h.context()).state, 'PREPARED');
    assert.equal((await h.saved())[0].context_hash, CURRENT);
    assert.deepEqual(await h.facts(), currentFacts, 'PREPARED replacement alone does not mutate facts');
    await assert.rejects(() => h.invoke('rpc_ai_complete_confirmed_pin_event_service', oldArgs), /PIN_EVENT_STALE/);
    await assert.rejects(() => h.invoke('rpc_ai_store_confirmed_pin_result_service', [...currentArgs.slice(0, 4), 'Drugi odgovor.', ...currentArgs.slice(5)]), /PIN_EVENT_RESULT_CONFLICT/);
    failCompletion = false;
    const budgetCalls = reservations.length, providerCalls = provider.length;
    const done = await run();
    assert.equal(done.status, 200); assert.equal(done.body.state, 'DONE');
    assert.equal(reservations.length, budgetCalls); assert.equal(provider.length, providerCalls);
    const finalFacts = await h.facts();
    assert.equal(finalFacts.find(row => row.fact_key === 'need.description').fact_value, 'Dva radnika za treći sprat.');
    assert.equal(finalFacts.find(row => row.fact_key === 'need.price_rsd').fact_value, 6000);
    assert.equal(finalFacts.find(row => row.fact_key === 'need.title').fact_value, 'Selidba');
    assert.equal(finalFacts.find(row => row.fact_key === 'need.title').status, 'NEEDS_CONFIRMATION');
    assert.equal(finalFacts.find(row => row.fact_key === 'need.task_geography').fact_value.start.area, 'Novo naselje');
    assert.deepEqual(await h.q('select role,count(*)::int count from public.ai_messages group by role order by role'),
      [{ role: 'ASSISTANT', count: 1 }, { role: 'USER', count: 1 }]);
    assert.deepEqual(await h.saved(), []);
    assert.equal((await h.q('select count(*)::int count from private.ai_confirmed_pin_pending'))[0].count, 0);
    assert.equal((await h.invoke('rpc_ai_store_confirmed_pin_result_service', oldArgs)).assistantMessageId, done.body.assistantMessageId);
    assert.equal((await run(retry)).body.assistantMessageId, done.body.assistantMessageId);
    assert.equal(reservations.length, budgetCalls); assert.equal(provider.length, providerCalls);
  } finally { await h.db.close(); }
});
