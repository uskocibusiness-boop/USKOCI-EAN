'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = file => fs.readFileSync(path.join(__dirname, file), 'utf8').replace(/\r\n/g, '\n');
const current = read('../supabase/schema/current/private.worker_need_fit_v1__ad3545204adc9afb.sql');
const candidate = read('sql/worker_need_fit_remote_scope_cache_20261211.candidate.sql');
const rollback = read('sql/worker_need_fit_remote_scope_cache_20261211.rollback.sql');
const executable = sql => sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');

const NEED = '11111111-1111-4111-8111-111111111111';
const REQUESTER = '22222222-2222-4222-8222-222222222222';
const WORKER = '33333333-3333-4333-8333-333333333333';
const PROFILE = '44444444-4444-4444-8444-444444444444';

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private;
    CREATE TABLE public.needs (
      id uuid PRIMARY KEY, requester_account_id uuid, execution_location_mode text,
      verified_identity_required boolean DEFAULT false);
    CREATE TABLE public.app_profiles (
      id uuid PRIMARY KEY, account_id uuid, kind text,
      profile_status text, radius_km integer);
    CREATE TABLE private.fixture_scope(scope text PRIMARY KEY, tier text);
    CREATE SEQUENCE private.scope_calls;
    CREATE FUNCTION private.safety_pair_blocked(uuid,uuid) RETURNS boolean
      LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE FUNCTION private.accounts_same_world(uuid,uuid) RETURNS boolean
      LANGUAGE sql STABLE AS $$ SELECT true $$;
    CREATE FUNCTION private.identity_admitted(uuid) RETURNS boolean
      LANGUAGE sql STABLE AS $$ SELECT true $$;
    CREATE FUNCTION private.effective_radius_km(integer) RETURNS numeric
      LANGUAGE sql IMMUTABLE AS $$ SELECT $1::numeric $$;
    CREATE FUNCTION private.worker_need_time_tier_v1(uuid,uuid) RETURNS integer
      LANGUAGE sql STABLE AS $$ SELECT 1 $$;
    CREATE FUNCTION private.worker_need_geo_area_v1(public.needs,public.app_profiles)
      RETURNS TABLE(area boolean,dist numeric,radius numeric) LANGUAGE sql STABLE AS $$
        SELECT ($2).radius_km=1,12::numeric,($2).radius_km::numeric $$;
    CREATE FUNCTION private.taxonomy_scope_fit_v2(uuid,uuid,text) RETURNS text
      LANGUAGE plpgsql VOLATILE AS $$ BEGIN
        PERFORM nextval('private.scope_calls');
        RETURN (SELECT tier FROM private.fixture_scope WHERE scope=$3);
      END $$;
    INSERT INTO public.needs(id,requester_account_id,execution_location_mode)
      VALUES('${NEED}','${REQUESTER}','STATIONARY');
    INSERT INTO public.app_profiles(id,account_id,kind,profile_status,radius_km)
      VALUES('${PROFILE}','${WORKER}','WORKER','ACTIVE',1);
    INSERT INTO private.fixture_scope VALUES('ON_SITE','EXACT'),('REMOTE','EXACT');
  `);
  await db.exec(current);
  await db.exec(`REVOKE ALL ON FUNCTION private.worker_need_fit_v1(uuid,uuid,boolean) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION private.worker_need_fit_v1(uuid,uuid,boolean) TO postgres;`);
  return db;
}

async function evaluate(db, firstRefusal) {
  await db.exec('ALTER SEQUENCE private.scope_calls RESTART WITH 1');
  const fit = (await db.query('SELECT private.worker_need_fit_v1($1,$2,$3) AS value',
    [NEED, PROFILE, firstRefusal])).rows[0].value;
  const { last_value: count, is_called: called } =
    (await db.query('SELECT last_value,is_called FROM private.scope_calls')).rows[0];
  return { fit, calls: called ? Number(count) : 0 };
}

test('source-only forward and rollback refuse execution before DDL', async () => {
  const db = await fixture();
  try {
    await assert.rejects(db.exec(candidate), /REMOTE_SCOPE_CACHE_SOURCE_ONLY_R10_REQUIRED/);
    await assert.rejects(db.exec(rollback), /REMOTE_SCOPE_CACHE_ROLLBACK_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal((await evaluate(db, true)).calls, 2);
  } finally { await db.close(); }
});

test('cached REMOTE tier preserves every result and removes only the repeated remote traversal', async () => {
  const db = await fixture();
  try {
    const cases = [
      { mode: 'STATIONARY', radius: 1, on: 'EXACT', remote: 'NO_SAFE_MATCH', first: true },
      { mode: 'STATIONARY', radius: 2, on: 'EXACT', remote: 'EXACT', first: true, repeated: true },
      { mode: 'STATIONARY', radius: 2, on: 'EXACT', remote: null, first: true, repeated: true },
      { mode: 'STATIONARY', radius: 2, on: 'EXACT', remote: 'NO_SAFE_MATCH', first: true },
      { mode: 'STATIONARY', radius: 2, on: 'NO_SAFE_MATCH', remote: 'EXACT', first: false },
      { mode: 'REMOTE', radius: 2, on: 'NO_SAFE_MATCH', remote: 'EXACT', first: true },
    ];
    for (const c of cases) {
      await db.query('UPDATE public.needs SET execution_location_mode=$1', [c.mode]);
      await db.query('UPDATE public.app_profiles SET radius_km=$1', [c.radius]);
      await db.query("UPDATE private.fixture_scope SET tier=CASE scope WHEN 'ON_SITE' THEN $1 ELSE $2 END", [c.on, c.remote]);
      const before = await evaluate(db, c.first);
      await db.exec(executable(candidate));
      const after = await evaluate(db, c.first);
      assert.deepEqual(after.fit, before.fit, JSON.stringify(c));
      assert.equal(after.calls, before.calls - (c.repeated ? 1 : 0), JSON.stringify(c));
      await db.exec(executable(rollback));
    }
  } finally { await db.close(); }
});

test('changed captured preimage fails before replacement', async () => {
  const db = await fixture();
  try {
    await db.exec(current.replace('hard text[]:', 'hard text[] /* drift */:'));
    await assert.rejects(db.exec(executable(candidate)), /REMOTE_SCOPE_CACHE_PRE_DRIFT/);
    await db.exec('ROLLBACK');
  } finally { await db.close(); }
});
