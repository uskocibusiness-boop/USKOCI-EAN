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
function harness({ state = 'READY', admitted = true, providerOk = true } = {}) {
  const calls = [], provider = [], reservations = [];
  const load = loadWith({ fetch: async (url, init) => { reservations.push(JSON.parse(init.body));
    return budget({ admitted, replay: !admitted, reservationId: admitted ? '11111111-2222-4333-8444-555555555555' : null,
      code: admitted ? 'AI_TEST_RESERVED' : 'AI_TEST_OPERATION_REPLAY' }); } });
  const { confirmedPinEvent } = load('supabase/functions/_shared/confirmedPinEvent.ts');
  const rpc = async (name, args) => {
    calls.push({ name, args });
    return name === 'rpc_ai_confirmed_pin_context_service'
      ? { ok: true, data: state === 'DONE' ? { state, assistantMessageId: '11111111-2222-4333-8444-555555555555' }
        : { state, contextHash: HASH, history: [{ role: 'USER', body: 'Treba mi pomoć pri selidbi na Detelinari.' }],
          previousGeography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } },
          geography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } }, confirmedSlots: ['start'],
        } }
      : { ok: true, data: { state: 'DONE', assistantMessageId: '22222222-2222-4333-8444-555555555555' } };
  };
  const fetcher = async (_url, init) => { provider.push(JSON.parse(init.body)); return { ok: providerOk,
    json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify({
      assistantMessage: 'Potvrdili ste mesto zadatka u Novom naselju.',
    }) }] } }] }) };
  };
  const run = () => confirmedPinEvent({ rpc, fetcher, supabaseUrl: 'https://test.invalid', serviceRoleKey: 'sb_secret_fixture',
    accountId: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', conversationId: 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff',
    revision: REVISION, apiKey: 'fixture', model: 'gemini-3.8-flash' });
  return { run, calls, provider, reservations };
}
test('confirmed pin is a typed result: Gemini sees the new public place and SQL writes one assistant acknowledgement', async () => {
  const h = harness();
  assert.deepEqual((await h.run()).body, { state: 'DONE', assistantMessageId: '22222222-2222-4333-8444-555555555555', authoritative: true });
  assert.deepEqual(h.calls.map(call => call.name), ['rpc_ai_confirmed_pin_context_service', 'rpc_ai_complete_confirmed_pin_event_service']);
  assert.equal(h.calls[1].args.p_location_revision, REVISION);
  assert.equal(h.calls[1].args.p_context_hash, HASH);
  assert.deepEqual(Object.keys(h.calls[1].args).sort(),
    ['p_account_id', 'p_assistant_message', 'p_context_hash', 'p_conversation_id', 'p_location_revision']);
  assert.match(h.provider[0].systemInstruction.parts[0].text, /Novo naselje/);
  assert.doesNotMatch(h.provider[0].systemInstruction.parts[0].text, /Privatna 1|latitudeE6|longitudeE6/);
  assert.equal(h.provider[0].contents.filter(item => item.role === 'user').length, 1, 'only genuine conversation history enters Gemini');
  assert.equal(h.reservations.length, 1);
});
test('a saved acknowledgement replays without another paid call or another message', async () => {
  const h = harness({ state: 'DONE' });
  assert.equal((await h.run()).status, 200);
  assert.equal(h.calls.length, 1); assert.equal(h.provider.length, 0); assert.equal(h.reservations.length, 0);
});
test('budget refusal or provider failure leaves the already confirmed pin unchanged', async () => {
  for (const options of [{ admitted: false }, { providerOk: false }]) {
    const h = harness(options);
    assert.equal((await h.run()).status, options.admitted === false ? 503 : 502);
    assert.equal(h.calls.length, 1, 'no assistant write without a validated model answer');
  }
});
test('SQL event has a current-revision fence, idempotent assistant identity and no fabricated USER insert', () => {
  const source = fs.readFileSync(path.join(ROOT, 'supabase/migrations/20261211010000_need_confirmed_pin_event.sql'), 'utf8');
  assert.match(source, /current_review->>'revision' is distinct from p_location_revision/);
  assert.match(source, /source->>'sha256' is distinct from p_context_hash/);
  assert.match(source, /create unique index ai_messages_pin_event_once/);
  assert.match(source, /values\(p_account_id,c.id,'ASSISTANT'/);
  assert.doesNotMatch(source, /values\([^\n]*'USER'/);
  const client = fs.readFileSync(path.join(ROOT, 'src/app/(app)/nova.tsx'), 'utf8');
  assert.match(client, /await editor\.refresh\(\);[\s\S]*confirmSavedPin\(saved\.conversationId, saved\.revision\)/);
  const edge = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  assert.match(edge, /const allowedKeys = pinMode \? \['mode', 'conversationId', 'locationRevision'\]/);
  assert.match(edge, /\(!pinMode && !isUuid\(body\.clientRequestId\)\)/);
});
test('SQL migration executes: one assistant event and every other fact stays untouched', async () => {
  const { PGlite } = require('@electric-sql/pglite');
  const db = new PGlite();
  const migration = fs.readFileSync(path.join(ROOT, 'supabase/migrations/20261211010000_need_confirmed_pin_event.sql'), 'utf8');
  const account = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', conversation = 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff';
  const q = async (sql, args = []) => (await db.query(sql, args)).rows;
  try {
    await db.exec(`create schema private; create schema extensions; create role service_role; create role anon; create role authenticated;
      create function extensions.gen_random_uuid() returns uuid language sql as $$select gen_random_uuid()$$;
      create table public.ai_conversations(id uuid primary key,account_id uuid,purpose text,fact_schema_version text,status text,bound_need_id uuid);
      create table public.ai_messages(id uuid primary key default gen_random_uuid(),account_id uuid,conversation_id uuid,
        role text,body text,safety text,proposed_fact_ids uuid[] default '{}');
      create table public.ai_structured_facts(id uuid primary key default gen_random_uuid(),account_id uuid,conversation_id uuid,
        subject_need_id uuid,fact_key text,fact_value jsonb,status text,source text,scope text,confidence numeric,
        evidence_excerpt text,fact_schema_version text,value_type text,display_value text,
        created_at timestamptz default clock_timestamp(),superseded_at timestamptz,superseded_by uuid);
      create table private.need_fact_registry(fact_key text primary key,value_type text);
      insert into private.need_fact_registry values('need.title','TEXT'),('need.description','TEXT');
      create table private.pin_test_state(conversation_id uuid primary key,revision text,context_hash text);
      create function private.need_location_review_document(cid uuid) returns jsonb language sql stable as $$
        select jsonb_build_object('revision',revision,'confirmed',true,'value',jsonb_build_object('resolvedLocation',
          jsonb_build_object('points',jsonb_build_array(jsonb_build_object('slot','start')))))
        from private.pin_test_state where conversation_id=cid $$;
      create function private.ai_need_turn_context(cid uuid) returns jsonb language sql stable as $$
        select jsonb_build_object('sha256',context_hash,'context',jsonb_build_object('history','[]'::jsonb))
        from private.pin_test_state where conversation_id=cid $$;
      create function private.validate_need_v2_fact(k text,v jsonb) returns void language plpgsql as $$
        begin if jsonb_typeof(v)<>'string' or length(v#>>'{}')<2 then raise exception 'V2_FACT_INVALID' using errcode='22023'; end if; end $$;`);
    await db.exec(migration);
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
    const context = (await q('select public.rpc_ai_confirmed_pin_context_service($1,$2,$3) value', [account, conversation, REVISION]))[0].value;
    assert.equal(context.state, 'READY');
    assert.equal(context.previousGeography.start.area, 'Detelinara');
    assert.equal(context.geography.start.area, 'Novo naselje');
    assert.deepEqual(context.confirmedSlots, ['start']);
    const args = [account, conversation, REVISION, HASH, 'Mesto je sada Novo naselje.'];
    const completed = (await q('select public.rpc_ai_complete_confirmed_pin_event_service($1,$2,$3,$4,$5) value', args))[0].value;
    assert.equal(completed.state, 'DONE');
    assert.equal((await q("select count(*)::int n from public.ai_messages where role='USER'"))[0].n, 0);
    assert.equal((await q("select count(*)::int n from public.ai_messages where role='ASSISTANT'"))[0].n, 1);
    const facts = await q("select fact_key,fact_value from public.ai_structured_facts where superseded_at is null order by fact_key");
    assert.equal(facts.find(row => row.fact_key === 'need.task_geography').fact_value.start.area, 'Novo naselje');
    assert.equal(facts.find(row => row.fact_key === 'need.title').fact_value, 'Selidba na Detelinari');
    assert.equal(facts.find(row => row.fact_key === 'need.description').fact_value, 'Dva radnika na Detelinari.');
    assert.equal(facts.find(row => row.fact_key === 'need.price_rsd').fact_value, 5000);
    const replay = (await q('select public.rpc_ai_complete_confirmed_pin_event_service($1,$2,$3,$4,$5) value', args))[0].value;
    assert.equal(replay.assistantMessageId, completed.assistantMessageId);
    assert.equal(replay.idempotentReplay, true);
    assert.equal((await q('select count(*)::int n from public.ai_messages'))[0].n, 1);
  } finally { await db.close(); }
});
