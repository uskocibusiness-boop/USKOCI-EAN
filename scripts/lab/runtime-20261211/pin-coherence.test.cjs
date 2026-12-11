'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const root = path.join(__dirname, '../../..');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const account = '00000000-0000-4000-8000-00000000a401';
const conversation = '00000000-0000-4000-8000-00000000a411';

async function fixture(resolved) {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private; CREATE SCHEMA extensions; CREATE SCHEMA auth;
    CREATE ROLE service_role; CREATE ROLE authenticated; CREATE ROLE anon;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT '${account}'::uuid$$;
    CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$SELECT 'service_role'::text$$;
    CREATE FUNCTION extensions.gen_random_uuid() RETURNS uuid LANGUAGE sql AS $$SELECT gen_random_uuid()$$;
    CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(md5($1)||md5($1),'hex')$$;
    CREATE TABLE public.ai_conversations(id uuid PRIMARY KEY,account_id uuid,purpose text,fact_schema_version text,status text,bound_need_id uuid);
    CREATE TABLE public.ai_messages(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),account_id uuid,conversation_id uuid,role text,body text,safety text,proposed_fact_ids uuid[]);
    CREATE TABLE public.ai_structured_facts(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),account_id uuid,conversation_id uuid,subject_need_id uuid,
      fact_key text,fact_value jsonb,status text,source text,scope text,confidence numeric,evidence_excerpt text,confirmed_by_user_id uuid,
      confirmed_at timestamptz,fact_schema_version text,value_type text,display_value text,created_at timestamptz DEFAULT clock_timestamp(),superseded_at timestamptz,superseded_by uuid);
    CREATE TABLE private.need_fact_registry(fact_key text,value_type text);
    CREATE TABLE private.ai_task_reviews(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),conversation_id uuid,account_id uuid);
    CREATE TABLE private.ai_task_review_commands(review_id uuid,state text);
    CREATE FUNCTION private.normalize_need_location(jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT $1$$;
    CREATE FUNCTION private.validate_need_v2_fact(text,jsonb) RETURNS void LANGUAGE sql AS $$SELECT$$;
    CREATE FUNCTION private.ai_need_turn_context(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('sha256',repeat('f',64),'context',jsonb_build_object('history','[]'::jsonb))$$;
  `);
  await db.exec(read('supabase/schema/current/private.need_location_review_document__7a794919bc5742c8.sql'));
  await db.exec(read('supabase/migrations/20261211010000_need_confirmed_pin_event.sql'));
  await db.exec(read('scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql'));
  if (resolved) await db.exec(fs.readFileSync(path.join(__dirname, 'resolved-pin-location-writer.sql'), 'utf8'));
  await db.query(`INSERT INTO public.ai_conversations VALUES($1,$2,'NEED_INTAKE','NEED_FACT_V2','OPEN',null)`, [conversation, account]);
  return db;
}

function value(mode = 'STATIONARY') {
  const geography = mode === 'REMOTE' ? { mode } : { mode, start: { city: 'Novi Sad', area: 'Liman' } };
  return { taskCountryCode: 'RS', geography, exactAddress: null, accessNotes: null,
    resolvedLocation: mode === 'REMOTE' ? null : { version: 1, binding: { taskCountryCode: 'RS', geography, exactAddress: null },
      points: [{ slot: 'start', latitudeE6: 45240000, longitudeE6: 19850000, origin: { kind: 'MANUAL_PIN' } }] } };
}
async function save(db, input) {
  const revision = (await db.query('SELECT private.need_location_review_document($1) AS doc', [conversation])).rows[0].doc.revision;
  return (await db.query('SELECT public.rpc_save_need_location_review($1,$2,$3,true) AS doc', [conversation, revision, JSON.stringify(input)])).rows[0].doc;
}

test('historical AI04 candidate reproduces stale pending after confirmed REMOTE change', async () => {
  const db = await fixture(false);
  try {
    await save(db, value());
    await save(db, value('REMOTE'));
    const state = (await db.query('SELECT public.rpc_get_ai_confirmed_pin_state($1) AS doc', [conversation])).rows[0].doc;
    assert.deepEqual(state, { state: 'PENDING', revision: null });
    await assert.rejects(() => db.query('INSERT INTO private.ai_task_reviews(conversation_id,account_id) VALUES($1,$2)', [conversation, account]), /PIN_EVENT_PENDING/);
  } finally { await db.close(); }
});

test('resolved owned REMOTE Save removes stale review barrier and preserves prepared evidence', async () => {
  const db = await fixture(true);
  try {
    const pin = await save(db, value());
    const args = [account, conversation, pin.review.revision, 'f'.repeat(64), 'Mesto je potvrđeno.', false, null, false, null];
    await db.query('SELECT public.rpc_ai_store_confirmed_pin_result_service($1,$2,$3,$4,$5,$6,$7,$8,$9)', args);
    const replay = await save(db, value());
    assert.equal(replay.idempotentReplay, true);
    assert.equal((await db.query('SELECT count(*)::int n FROM private.ai_confirmed_pin_results')).rows[0].n, 1);
    await save(db, value('REMOTE'));
    assert.deepEqual((await db.query('SELECT public.rpc_get_ai_confirmed_pin_state($1) AS doc', [conversation])).rows[0].doc, { state: 'SETTLED' });
    await db.query('INSERT INTO private.ai_task_reviews(conversation_id,account_id) VALUES($1,$2)', [conversation, account]);
    assert.equal((await db.query('SELECT count(*)::int n FROM private.ai_confirmed_pin_results')).rows[0].n, 1, 'historical text remains covered by export/retention/erasure rather than silently discarded');
    await assert.rejects(() => db.query('SELECT public.rpc_ai_complete_confirmed_pin_event_service($1,$2,$3,$4,$5,$6,$7,$8,$9)', args), /PIN_EVENT_STALE/);
    assert.equal((await db.query('SELECT count(*)::int n FROM public.ai_messages')).rows[0].n, 0);
  } finally { await db.close(); }
});
