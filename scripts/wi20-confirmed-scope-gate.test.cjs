'use strict';
// WI-20 / O-01: the shared matcher admits a worker only through a service confirmed in JA MOGU for the task's scope.
// The preimage is the byte-exact DEV body (md5 checked). Helpers it calls are bounded stubs; the gate itself
// (private.taxonomy_scope_eligible_v1) is a fixture table here and is proven on DEV separately.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preimageFile = read('scripts/sql/wi20_dev_preimage_20261204.sql');
const preimage = preimageFile.slice(preimageFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi20_confirmed_scope_gate_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi20_confirmed_scope_gate_20261204.sql');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const PRE_MD5 = '0921f754622d5402d653d2cd24a94650';

const REQ = '11111111-1111-4111-8111-111111111111';
const W = '22222222-2222-4222-8222-222222222222', WP = '33333333-3333-4333-8333-333333333333';
const NEED = '44444444-4444-4444-8444-444444444444', CAT = '55555555-5555-4555-8555-555555555555';

async function database({ controlEnabled }) {
  const db = new PGlite();
  await db.exec(`
    create schema private;
    do $$ begin
      if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
      if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
    end $$;
    create table public.needs (id uuid primary key, requester_account_id uuid, execution_location_mode text,
      task_country_code text default 'RS', approximate_city text default 'Niš', approximate_lat numeric default 43.32,
      approximate_lng numeric default 21.90, category_id uuid, category text, required_skills text[] default '{}',
      verified_identity_required boolean default false);
    create table public.app_profiles (id uuid primary key, account_id uuid, kind text default 'WORKER',
      profile_status text default 'ACTIVE', city text default 'Niš', radius_km int default 20,
      operating_country_code text default 'RS', skills text[] default '{Moleraj}', exclusions text[] default '{}');
    create table public.worker_match_preferences (worker_profile_id uuid, approximate_lat numeric, approximate_lng numeric);
    create table private.taxonomy_match_scope_control_v1 (singleton boolean, enabled boolean);
    insert into private.taxonomy_match_scope_control_v1 values (true, ${controlEnabled});
    create table private.fixture_confirmed_scope (need_id uuid, worker_account_id uuid);
    create function private.taxonomy_scope_eligible_v1(nid uuid, w uuid) returns boolean language sql stable as
      $$ select exists(select 1 from private.fixture_confirmed_scope where need_id=nid and worker_account_id=w) $$;
    -- Taxonomy tier from a capability alone (no confirmed scope): the legacy service path the gate must not bypass.
    create function private.taxonomy_requirement_tier_inherited_v1(c uuid, w uuid) returns text language sql stable as $$ select 'EXACT' $$;
    create function private.effective_radius_km(r int) returns numeric language sql immutable as $$ select r::numeric $$;
    create function private.worker_saved_areas_v1(a uuid) returns jsonb language sql stable as $$ select '[]'::jsonb $$;
    create function private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric) returns boolean language sql as $$ select true $$;
    create function private.taxonomy_handoff_fit_v1(uuid,uuid) returns boolean language sql as $$ select true $$;
    create function private.haversine_km(numeric,numeric,numeric,numeric) returns numeric language sql as $$ select 1::numeric $$;
    create function private.accounts_same_world(uuid,uuid) returns boolean language sql as $$ select true $$;
    create function private.identity_admitted(uuid) returns boolean language sql as $$ select true $$;
    create function private.lower_arr(text[]) returns text[] language sql immutable as
      $$ select coalesce(array_agg(lower(x)),array[]::text[]) from unnest($1) x $$;
    create function private.work_kinds_v5(text[]) returns text[] language sql immutable as $$ select private.lower_arr($1) $$;
    create function private.worker_need_time_tier_v1(uuid,uuid) returns integer language sql as $$ select 1 $$;`);
  await db.exec(preimage);
  await db.query(`insert into public.needs (id, requester_account_id, execution_location_mode, category_id, category)
    values ($1,$2,'STATIONARY',$3,'Moleraj')`, [NEED, REQ, CAT]);
  await db.query('insert into public.app_profiles (id, account_id) values ($1,$2)', [WP, W]);
  await db.query('insert into public.worker_match_preferences values ($1,43.32,21.90)', [WP]);
  return db;
}
const fit = async db => (await db.query('select private.worker_need_fit_v1($1,$2,true) as v', [NEED, WP])).rows[0].v;
const fitFull = async db => (await db.query('select private.worker_need_fit_v1($1,$2,false) as v', [NEED, WP])).rows[0].v;
const defMd5 = async db => md5((await db.query(
  "select pg_get_functiondef('private.worker_need_fit_v1(uuid,uuid,boolean)'::regprocedure) as d")).rows[0].d);

test('preimage file is the byte-exact DEV body', () => {
  assert.equal(md5(preimage), PRE_MD5);
  assert.match(preimageFile.split('\n')[0], new RegExp(PRE_MD5));
});

test('defect reproduced on preimage: with the switch off, a capability without a confirmed JA MOGU scope matches', async () => {
  const db = await database({ controlEnabled: false });
  assert.equal(await defMd5(db), PRE_MD5);
  assert.equal((await fit(db)).matches, true);
});

test('candidate: no confirmed scope -> no candidate, whatever the switch says', async () => {
  for (const controlEnabled of [false, true]) {
    const db = await database({ controlEnabled });
    await db.exec(candidate);
    const v = await fit(db);
    assert.equal(v.matches, false);
    assert.deepEqual(v.hard, ['SIGNED_SERVICE_SCOPE_REQUIRED']);
    assert.equal((await fitFull(db)).matches, false);
  }
});

test('candidate: confirmed scope -> candidate; removing the last service -> no candidate, profile stays ACTIVE', async () => {
  const db = await database({ controlEnabled: false });
  await db.exec(candidate);
  await db.query('insert into private.fixture_confirmed_scope values ($1,$2)', [NEED, W]);
  assert.equal((await fit(db)).matches, true);
  await db.query('delete from private.fixture_confirmed_scope');
  assert.equal((await fit(db)).matches, false);
  assert.equal((await db.query('select profile_status from public.app_profiles where id=$1', [WP])).rows[0].profile_status, 'ACTIVE');
});

test('candidate keeps the hard refusals ahead of the gate and does not weigh PRIVATE/BUSINESS', async () => {
  const db = await database({ controlEnabled: true });
  await db.exec(candidate);
  await db.query('insert into private.fixture_confirmed_scope values ($1,$2)', [NEED, W]);
  await db.query('update public.needs set requester_account_id=$1', [W]);
  assert.deepEqual((await fit(db)).hard, ['OWN_NEED']);
  const body = candidate.slice(candidate.indexOf('CREATE OR REPLACE FUNCTION'));
  assert.doesNotMatch(body, /taxonomy_match_scope_control_v1|'PRIVATE'|'BUSINESS'|capacity/i);
});

test('preflight aborts on drift; rollback restores the exact preimage', async () => {
  const db = await database({ controlEnabled: true });
  await db.exec(preimage.replace("declare\n", "declare /* drift */\n"));
  await assert.rejects(db.exec(candidate), /WI20_PREIMAGE_DRIFT/);
  const clean = await database({ controlEnabled: true });
  await clean.exec(candidate);
  assert.notEqual(await defMd5(clean), PRE_MD5);
  await clean.exec(rollback);
  assert.equal(await defMd5(clean), PRE_MD5);
});
