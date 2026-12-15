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
const ACCOUNT = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
const CONVERSATION = 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff';
const MESSAGE = '11111111-2222-4333-8444-555555555555';

// The SQL pin write already happened. Even an explicit retry of the compatibility
// endpoint may only read the exact account/conversation/revision. No fabricated
// user or assistant message, no provider request, no reservation or extra write.
async function readPin(response) {
  const calls = [], http = [];
  const fetch = async (...args) => { http.push(args); throw Error('Unexpected HTTP'); };
  const { confirmedPinEvent } = loadWith({ fetch })('supabase/functions/_shared/confirmedPinEvent.ts');
  const signal = new AbortController().signal;
  const rpc = async (...args) => {
    calls.push(args);
    if (response instanceof Error) throw response;
    return response;
  };
  const input = { rpc, accountId: ACCOUNT, conversationId: CONVERSATION, revision: REVISION, signal,
    providerEnabled: true, fetcher: fetch, apiKey: 'unused', clientRequestId: MESSAGE };
  const result = await confirmedPinEvent(input);
  assert.deepEqual(calls, [['rpc_ai_confirmed_pin_context_service', {
    p_account_id: ACCOUNT, p_conversation_id: CONVERSATION, p_location_revision: REVISION,
  }, signal]]);
  assert.deepEqual(http, []);
  return result;
}

for (const [state, status] of [['SETTLED', 200], ['NEEDS_CONVERSATION', 409]]) {
  test('confirmed pin: ' + state + ' is a technical receipt without a model turn or private fields', async () => {
    const response = { ok: true, data: { state, locationRevision: REVISION, history: ['private'], coordinates: [45, 19] } };
    const result = await readPin(response);
    assert.equal(result.status, status);
    assert.deepEqual(result.body, {
      state, locationRevision: REVISION, authoritative: true,
      ...(state === 'SETTLED' ? { message: 'Lokacija je sačuvana.' }
        : { code: 'PIN_EVENT_NEEDS_CONVERSATION',
          message: 'Lokacija je sačuvana. Nastavite razgovor da pripremimo opis prema novoj lokaciji.' }),
    });
    assert.deepEqual(await readPin(response), result);
  });
}

test('confirmed pin: legacy durable acknowledgement replays its identity without another insert', async () => {
  assert.deepEqual(await readPin({ ok: true, data: { state: 'DONE', assistantMessageId: MESSAGE } }),
    { status: 200, body: { state: 'DONE', assistantMessageId: MESSAGE, authoritative: true } });
});

test('confirmed pin: stale and failed reads never claim success or authorize a new call', async () => {
  assert.deepEqual(await readPin({ ok: false, data: { message: 'PIN_EVENT_STALE' } }),
    { status: 409, body: { code: 'PIN_EVENT_STALE' } });
  for (const response of [new Error('offline'), { ok: false, data: { message: 'CONVERSATION_NOT_FOUND' } }]) {
    assert.deepEqual(await readPin(response), { status: 502, body: { code: 'PIN_EVENT_READ_FAILED' } });
  }
  for (const data of [null, {}, { state: 'DONE' }, { state: 'SETTLED', locationRevision: HASH },
    { state: 'NEEDS_CONVERSATION' }, { state: 'READY', locationRevision: REVISION },
    { state: 'PREPARED', locationRevision: REVISION, assistantMessage: 'uncommitted' }]) {
    assert.deepEqual(await readPin({ ok: true, data }), { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } });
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
  const edge = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  assert.match(edge, /const allowedKeys = pinMode \? pinKeys/);
  assert.match(edge, /pinMode && \(!exact\(body, pinKeys\) \|\| Object.hasOwn\(body, 'clientRequestId'\) && !isUuid\(body.clientRequestId\)/);
  assert.match(edge, /\(!pinMode && !isUuid\(body\.clientRequestId\)\)/);
  const pinHandler = edge.slice(edge.indexOf('if (pinMode) {', edge.indexOf('const allowedKeys = pinMode')),
    edge.indexOf('let history: any[]', edge.indexOf('const allowedKeys = pinMode')));
  assert.match(pinHandler, /await confirmedPinEvent\(\{ rpc, accountId, conversationId,\s*revision: body\.locationRevision, signal: req\.signal \}\)/);
  assert.doesNotMatch(pinHandler, /providerEnabled|apiKey|fetcher|budget/i);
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
test('Historical SQL recovery: only dependent title/description are proposed, other facts stay untouched', async () => {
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

test('current SQL pin read uses ownership, revision and receipt-bound copy without changing task facts', async () => {
  const { PGlite } = require('@electric-sql/pglite');
  const db = new PGlite();
  const sql = fs.readFileSync(path.join(ROOT,
    'scripts/lab/ai-continuity-20261215/20261215002048_uskoci_pin_copy_contract_20261214.sql'), 'utf8');
  const definition = name => {
    const start = sql.indexOf('CREATE OR REPLACE FUNCTION ' + name + '(');
    const end = sql.indexOf('$function$;', start);
    assert.ok(start >= 0 && end > start);
    return sql.slice(start, end + '$function$;'.length);
  };
  const read = async (owner = ACCOUNT, revision = REVISION) => (await db.query(
    'select public.rpc_ai_confirmed_pin_context_service($1,$2,$3) as value', [owner, CONVERSATION, revision])).rows[0].value;
  try {
    await db.exec(`create schema private;
      create table public.ai_conversations(id uuid, account_id uuid, purpose text, fact_schema_version text, status text);
      create table public.ai_messages(id uuid, conversation_id uuid, pin_event_revision text);
      create table public.ai_structured_facts(id uuid, account_id uuid, conversation_id uuid, fact_key text,
        status text, superseded_at timestamptz, fact_value jsonb);
      create table private.ai_need_turn_commands(account_id uuid, conversation_id uuid, state text, receipt jsonb);
      create function private.need_location_review_document(uuid) returns jsonb language sql as $$
        select jsonb_build_object('revision',repeat('a',64),'confirmed',true) $$;
      ${definition('private.ai_need_copy_contract_ready')}
      ${definition('public.rpc_ai_confirmed_pin_context_service')}`);
    await db.query("insert into public.ai_conversations values($1,$2,'NEED_INTAKE','NEED_FACT_V2','OPEN')", [CONVERSATION, ACCOUNT]);
    await assert.rejects(read(MESSAGE), /CONVERSATION_NOT_FOUND/);
    await assert.rejects(read(ACCOUNT, HASH), /PIN_EVENT_STALE/);
    await assert.rejects(read(ACCOUNT, 'invalid'), /PIN_EVENT_INVALID/);
    const settled = { state: 'SETTLED', locationRevision: REVISION };
    assert.deepEqual(await read(), settled);
    await db.query(`insert into public.ai_structured_facts values
      ($1,$2,$3,'need.description','CONFIRMED',null,'"Opis"'),
      (gen_random_uuid(),$2,$3,'need.price_rsd','CONFIRMED',null,'5000')`, [MESSAGE, ACCOUNT, CONVERSATION]);
    const facts = async () => (await db.query('select * from public.ai_structured_facts order by id')).rows;
    const before = await facts();
    const pending = { state: 'NEEDS_CONVERSATION', locationRevision: REVISION };
    assert.deepEqual(await read(), pending);
    for (const [authoritative, id, expected] of [[false,MESSAGE,pending],[true,ACCOUNT,pending],[true,MESSAGE,settled]]) {
      await db.query("insert into private.ai_need_turn_commands values($1,$2,'SUCCEEDED',$3)", [ACCOUNT, CONVERSATION,
        JSON.stringify({ authoritative, copyContract: { version:'LOCATION_SEPARATE_V1', factIds: [id] } })]);
      assert.deepEqual(await read(), expected);
    }
    assert.deepEqual(await facts(), before);
    assert.deepEqual((await db.query('select * from public.ai_messages')).rows, []);
    await db.query('insert into public.ai_messages values($1,$2,$3)', [MESSAGE,CONVERSATION,REVISION]);
    assert.deepEqual(await read(), { state: 'DONE', assistantMessageId: MESSAGE });
  } finally { await db.close(); }
});
