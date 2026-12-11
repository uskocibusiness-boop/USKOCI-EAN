'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const snapshots = [
  'private.notification_preferences_settings__01d20e0cedc6d891.sql',
  'public.rpc_get_notification_preferences__5a5686f173219275.sql',
  'public.rpc_set_notification_preferences__1b7a160148c12b51.sql',
];
const candidate = read('scripts/sql/wi62_notification_urgent_setting_retirement_20261211.candidate.sql');
const rollback = read('scripts/sql/wi62_notification_urgent_setting_retirement_20261211.rollback.sql');
const candidateFence = "DO $source_only$ BEGIN RAISE EXCEPTION 'NOTIFICATION_PREFS_RETIREMENT_SOURCE_ONLY_R10_REQUIRED'; END $source_only$;";
const rollbackFence = "DO $source_only$ BEGIN RAISE EXCEPTION 'NOTIFICATION_PREFS_RETIREMENT_ROLLBACK_SOURCE_ONLY_R10_REQUIRED'; END $source_only$;";
assert.equal(candidate.split(candidateFence).length, 2);
assert.equal(rollback.split(rollbackFence).length, 2);
const qualifiedCandidate = candidate.replace(candidateFence, '');
const qualifiedRollback = rollback.replace(rollbackFence, '');
const user = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const fn = [
  'private.notification_preferences_settings(public.notification_preferences)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
];

async function fixture() {
  const db = new PGlite();
  await db.exec(`create schema private; create schema auth; create role anon; create role authenticated; create role service_role;
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
    create table public.notification_preferences(
      user_id uuid not null, role_context text not null, revision bigint not null default 1,
      updated_at timestamptz not null default now(), in_app_enabled boolean not null default true,
      push_enabled boolean not null default false, opportunities_enabled boolean not null default true,
      responses_enabled boolean not null default true, dogovor_enabled boolean not null default true,
      execution_enabled boolean not null default true, recovery_enabled boolean not null default true,
      account_enabled boolean not null default true, quiet_hours_enabled boolean not null default false,
      quiet_start time, quiet_end time, quiet_timezone text not null default 'Europe/Belgrade',
      urgent_overrides_quiet_hours boolean not null default false,
      primary key(user_id,role_context));
    create function private.fixture_revision() returns trigger language plpgsql as $$begin
      if tg_op='UPDATE' then new.revision:=old.revision+1; end if;
      new.updated_at:=statement_timestamp(); return new; end$$;
    create trigger notification_preferences_guard before insert or update on public.notification_preferences
      for each row execute function private.fixture_revision();`);
  for (const file of snapshots) await db.exec(read('supabase/schema/current/' + file));
  for (const name of fn) {
    await db.exec(`revoke all on function ${name} from public, anon`);
    if (name.startsWith('public.')) await db.exec(`grant execute on function ${name} to authenticated, service_role`);
  }
  await db.exec(`select set_config('test.uid','${user}',false)`);
  return db;
}

const get = (db, role='WORKER') => db.query('select public.rpc_get_notification_preferences($1,$2) value',[user,role]);
const save = (db, value, revision, role='WORKER') => db.query(
  'select public.rpc_set_notification_preferences($1,$2,$3::jsonb,$4) value',
  [user,role,JSON.stringify(value),revision]);

test('source-only forward and rollback stop before the first function replacement', async () => {
  const db = await fixture();
  try {
    const definition = async () => (await db.query(
      "select pg_get_functiondef('private.notification_preferences_settings(public.notification_preferences)'::regprocedure) value"
    )).rows[0].value;
    const before = await definition();
    await assert.rejects(db.exec(candidate), /NOTIFICATION_PREFS_RETIREMENT_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal(await definition(), before);
    await db.exec(qualifiedCandidate);
    const after = await definition();
    await assert.rejects(db.exec(rollback), /NOTIFICATION_PREFS_RETIREMENT_ROLLBACK_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal(await definition(), after);
  } finally { await db.close(); }
});

test('full current-schema preimages cut over, roll back and replay atomically', async () => {
  const db = await fixture();
  const before = (await get(db)).rows[0].value;
  assert.equal(before.settings.urgent_overrides_quiet_hours, false);
  await db.exec(qualifiedCandidate);
  const initial = (await get(db)).rows[0].value;
  assert.equal(initial.exists,false);
  assert.equal(initial.settings.push_enabled,false);
  assert.equal(Object.hasOwn(initial.settings,'urgent_overrides_quiet_hours'),false);
  assert.equal((await db.query(`select has_function_privilege('anon',
    'public.rpc_get_notification_preferences(uuid,text)','EXECUTE') allowed`)).rows[0].allowed,false);
  await assert.rejects(get(db,'OTHER'),/INVALID_NOTIFICATION_ROLE/);
  await assert.rejects(db.query(`select public.rpc_get_notification_preferences(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','WORKER')`),/AUTH_CONTEXT_CHANGED/);
  const wanted={...initial.settings,push_enabled:true,quiet_hours_enabled:true,
    quiet_start:'22:00:00',quiet_end:'06:00:00'};
  const first=(await save(db,wanted,0)).rows[0].value;
  assert.equal(first.revision,1);
  assert.deepEqual(first.settings,wanted);
  await assert.rejects(save(db,{...wanted,urgent_overrides_quiet_hours:true},1),
    /INVALID_NOTIFICATION_PREFERENCES/);
  await assert.rejects(save(db,{...wanted,push_enabled:false},0),/NOTIFICATION_PREFERENCES_REVISION_CONFLICT/);
  const oldColumn=(await db.query(`select urgent_overrides_quiet_hours from public.notification_preferences
    where user_id=$1 and role_context='WORKER'`,[user])).rows[0];
  assert.equal(oldColumn.urgent_overrides_quiet_hours,false);
  for (const name of fn) assert.equal((await db.query(
    `select position('urgent_overrides_quiet_hours' in pg_get_functiondef($1::regprocedure)) n`,[name])).rows[0].n,0);
  await db.exec(qualifiedRollback);
  assert.equal((await get(db)).rows[0].value.settings.urgent_overrides_quiet_hours,false);
  await db.exec(qualifiedCandidate);
  assert.equal(Object.hasOwn((await get(db)).rows[0].value.settings,'urgent_overrides_quiet_hours'),false);
  await db.close();
});

test('quiet hours suppression remains unconditional even when the old stored flag is true', async () => {
  const db=await fixture();
  await db.exec(read('supabase/schema/current/private.push_preference_suppression_v1__fb10ee07f4401c03.sql'));
  await db.exec(`create function private.category_of_event(text) returns text language sql immutable as $$select 'dogovor'$$`);
  await db.exec(`insert into public.notification_preferences(user_id,role_context,push_enabled,quiet_hours_enabled,
    quiet_start,quiet_end,urgent_overrides_quiet_hours) values ('${user}','WORKER',true,true,'00:00','23:59',true)`);
  await db.exec(qualifiedCandidate);
  const result=(await db.query(`select private.push_preference_suppression_v1($1,'WORKER','MESSAGE_RECEIVED',
    '2026-12-11 12:00:00+01'::timestamptz) reason`,[user])).rows[0];
  assert.equal(result.reason,'QUIET_HOURS');
  await db.close();
});

test('candidate refuses source drift and accidental anon execute grants', async () => {
  const drift=await fixture();
  await drift.exec(`create or replace function private.notification_preferences_settings(p public.notification_preferences)
    returns jsonb language sql immutable set search_path to 'pg_catalog' as $$select '{}'::jsonb$$`);
  await assert.rejects(drift.exec(qualifiedCandidate),/NOTIFICATION_PREFS_PREIMAGE_CHANGED/);
  await drift.close();
  const acl=await fixture();
  await acl.exec(`grant execute on function public.rpc_get_notification_preferences(uuid,text) to anon`);
  await assert.rejects(acl.exec(qualifiedCandidate),/NOTIFICATION_PREFS_ACL_CHANGED/);
  await acl.close();
});
