'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sql = fs.readFileSync(path.join(__dirname, 'sql', 'notification_copy_direct_20261210.candidate.sql'), 'utf8');
const emit = sql.match(/CREATE OR REPLACE FUNCTION private\.emit_event[\s\S]*?\$function\$;/)?.[0];
const sourceFence = "DO $source_only$ BEGIN RAISE EXCEPTION 'NOTIFICATION_COPY_DIRECT_SOURCE_ONLY_R10_REBASELINE_REQUIRED'; END $source_only$;";

test('unqualified notification-copy package refuses execution before DDL', async () => {
  assert.equal(sql.split(sourceFence).length, 2);
  assert.match(sql.slice(sql.indexOf(sourceFence) + sourceFence.length), /^\s*BEGIN;/);
  assert.match(sql, /drop function private\.notification_copy_v5\(text\);\s*COMMIT;\s*$/);
  const db = new PGlite();
  try {
    await db.exec('create schema private');
    await assert.rejects(db.exec(sql), /NOTIFICATION_COPY_DIRECT_SOURCE_ONLY_R10_REBASELINE_REQUIRED/);
    assert.deepEqual((await db.query(`select to_regprocedure('private.notification_copy_v5(text)') as copy,
      to_regprocedure('private.emit_event(uuid,text,text,text,uuid,integer,text,text,text,text,jsonb,timestamp with time zone)') as emit`)).rows,
    [{ copy: null, emit: null }]);
  } finally { await db.close(); }
});

test('notification emission preserves writer copy and keeps event and delivery ownership', async () => {
  assert.ok(emit);
  const db = new PGlite();
  await db.exec(`
    create schema private;
    create table public.notification_preferences (
      user_id uuid, role_context text, in_app_enabled boolean, push_enabled boolean,
      opportunities_enabled boolean, responses_enabled boolean, dogovor_enabled boolean,
      execution_enabled boolean, recovery_enabled boolean, account_enabled boolean,
      quiet_hours_enabled boolean
    );
    create table public.user_activity_events (
      id uuid primary key default gen_random_uuid(), recipient_user_id uuid,
      recipient_role text, event_type text, entity_type text, entity_id uuid,
      entity_version integer, urgency text, payload jsonb, dedupe_key text unique
    );
    create table public.notification_deliveries (
      event_id uuid, recipient_user_id uuid, recipient_role text, channel text,
      priority text, state text, suppression_reason text, title text, body text,
      dedupe_key text unique, expires_at timestamptz
    );
    create function private.category_of_event(text) returns text language sql immutable
      as $$ select 'account'::text $$;
    create function private.push_preference_suppression_v1(uuid,text,text,timestamptz)
      returns text language sql stable as $$ select 'PUSH_OFF'::text $$;
    create function private.notification_copy_v5(text) returns text language sql immutable
      as $$ select 'outdated'::text $$;
    create function private.in_quiet_hours(public.notification_preferences) returns boolean
      language sql stable as $$ select false $$;
  `);
  await db.exec(emit);
  const owner = '00000000-0000-4000-8000-000000000001';
  const title = 'Pojavio se novi zadatak za Vas';
  const body = 'Otvorite zadatak za detalje.';
  await db.query(`select private.emit_event($1,'WORKER','OPPORTUNITY_AVAILABLE','NEED',null,1,$2,$3,'copy:1')`, [owner, title, body]);
  const first = (await db.query(`select channel,state,title,body from public.notification_deliveries order by channel`)).rows;
  assert.deepEqual(first, [
    { channel: 'IN_APP', state: 'CREATED', title, body },
    { channel: 'PUSH', state: 'SUPPRESSED', title, body },
  ]);
  await db.query(`select private.emit_event($1,'WORKER','OPPORTUNITY_AVAILABLE','NEED',null,1,$2,$3,'copy:1')`, [owner, title, body]);
  assert.equal((await db.query('select count(*)::integer as n from public.user_activity_events')).rows[0].n, 1);
  assert.equal((await db.query('select count(*)::integer as n from public.notification_deliveries')).rows[0].n, 2);
  await db.exec(sql.slice(sql.indexOf('drop function private.in_quiet_hours')));
  const remaining = (await db.query(`select
    to_regprocedure('private.in_quiet_hours(public.notification_preferences)') as quiet,
    to_regprocedure('private.notification_copy_v5(text)') as copy`)).rows[0];
  assert.deepEqual(remaining, { quiet: null, copy: null });
});

test('owned legacy notification writers have final copy before the translator is dropped', () => {
  const current = path.join(__dirname, '..', 'supabase', 'schema', 'current');
  const copy = fs.readFileSync(path.join(current, 'private.notification_copy_v5__969c99bca0cdc1dc.sql'), 'utf8');
  const replacements = [...copy.matchAll(/when '([^']+)' then '([^']+)'/g)]
    .filter(([, from, to]) => from !== to)
    .map(([, from, to]) => [from, to]);
  const activeFiles = fs.readdirSync(current).filter(file => file.endsWith('.sql') && !file.startsWith('private.notification_copy_v5__'));
  for (const file of activeFiles) {
    // The dispatch writer is updated by the dispatch package in the same local integration.
    if (file.startsWith('private.dispatch_next_wave__')) continue;
    const body = fs.readFileSync(path.join(current, file), 'utf8');
    const used = replacements.filter(([from]) => body.includes(`'${from}'`));
    if (!used.length) continue;
    const name = body.match(/CREATE OR REPLACE FUNCTION ([^(]+)/)?.[1];
    assert.ok(name, file);
    const finalBody = sql.match(new RegExp(`CREATE OR REPLACE FUNCTION ${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\([\\s\\S]*?\\$function\\$;`))?.[0];
    assert.ok(finalBody, file);
    for (const [from, to] of used) {
      assert.ok(!finalBody.includes(`'${from}'`), `${file}: old copy ${from}`);
      assert.ok(finalBody.includes(`'${to}'`), `${file}: final copy ${to}`);
    }
  }
  assert.doesNotMatch(emit, /notification_copy_v5/);
  const reviewV2 = sql.match(/CREATE OR REPLACE FUNCTION public\.rpc_submit_agreement_review_v2[\s\S]*?\$function\$;/)?.[0];
  assert.ok(reviewV2);
  assert.doesNotMatch(reviewV2, /Dobili ste ocenu za zavr.*chr\(353\)/);
  assert.match(reviewV2, /Stigla je ocena za završen Dogovor\./);
  const dispatch = fs.readFileSync(path.join(__dirname, 'sql', 'match_score_retirement_20261210.candidate.sql'), 'utf8');
  assert.match(dispatch, /p_title\s*=>\s*'Pojavio se novi zadatak za Vas'/);
  assert.doesNotMatch(dispatch, /Nova prilika koja može da Vam odgovara/);
  assert.doesNotMatch(dispatch, /dispatch_round_id,match_score,score_components/);
  assert.match(sql, /drop function private\.in_quiet_hours\(public\.notification_preferences\);/);
  assert.match(sql, /drop function private\.notification_copy_v5\(text\);\s*COMMIT;\s*$/);
});

test('captured active SQL has no surviving caller of the two retired notification helpers', () => {
  const current = path.join(__dirname, '..', 'supabase', 'schema', 'current');
  const manifest = JSON.parse(fs.readFileSync(path.join(current, 'manifest.json'), 'utf8'));
  assert.equal(manifest.capturedCount, 784);
  const callers = helper => manifest.entries.filter(entry => entry.name !== helper &&
    new RegExp(`\\b(?:private\\.)?${helper}\\s*\\(`, 'i').test(fs.readFileSync(path.join(current, entry.file), 'utf8')))
    .map(entry => entry.identity);
  assert.deepEqual(callers('notification_copy_v5'), [
    'private.emit_event(p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text, p_payload jsonb, p_expires_at timestamp with time zone)',
  ]);
  assert.deepEqual(callers('in_quiet_hours'), []);
  assert.doesNotMatch(emit, /private\.(notification_copy_v5|in_quiet_hours)\s*\(/i);
});
