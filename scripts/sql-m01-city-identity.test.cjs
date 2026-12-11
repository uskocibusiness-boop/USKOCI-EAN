const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sqlDir = path.join(__dirname, 'sql');
const candidate = fs.readFileSync(path.join(sqlDir, 'sql_m01_city_identity_match_20261211.candidate.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(sqlDir, 'sql_m01_city_identity_match_20261211.rollback.sql'), 'utf8');
const preimage = rollback.slice(rollback.indexOf('CREATE OR REPLACE FUNCTION'), rollback.indexOf('ALTER TABLE'));
const withoutLabPreflight = candidate.replace(/DO \$preflight\$[\s\S]*?END \$preflight\$;/, '');
const need = '00000000-0000-4000-8000-000000000001';
const worker = '00000000-0000-4000-8000-000000000002';
const account = '00000000-0000-4000-8000-000000000003';

async function fit(db) {
  const result = await db.query('SELECT area,dist,radius FROM private.worker_need_geo_area_v1((SELECT n FROM public.needs n WHERE id=$1),(SELECT p FROM public.app_profiles p WHERE id=$2))', [need, worker]);
  return result.rows[0];
}

test('SQL-M01 compares confirmed CITY identities, not equal spellings; other area modes survive', async () => {
  assert.match(candidate, /6b398ddc9ff8f206b03c27c28d08133c/);
  assert.match(candidate, /315de4756f9c5f43e107142d84761296/);
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private;
      CREATE ROLE anon; CREATE ROLE authenticated;
      CREATE TABLE public.needs(id uuid PRIMARY KEY, execution_location_mode text, task_country_code text,
        approximate_city text, approximate_lat numeric, approximate_lng numeric);
      CREATE TABLE public.app_profiles(id uuid PRIMARY KEY, account_id uuid, operating_country_code text, city text, radius_km numeric);
      CREATE TABLE public.need_sensitive(need_id uuid PRIMARY KEY);
      CREATE TABLE public.worker_match_preferences(worker_profile_id uuid PRIMARY KEY, approximate_lat numeric, approximate_lng numeric);
      CREATE TABLE private.areas(account_id uuid PRIMARY KEY, work_areas jsonb NOT NULL);
      CREATE FUNCTION private.worker_saved_areas_v1(a uuid) RETURNS jsonb LANGUAGE sql STABLE
        AS 'SELECT work_areas FROM private.areas WHERE account_id=a';
      CREATE FUNCTION private.effective_radius_km(r numeric) RETURNS numeric LANGUAGE sql IMMUTABLE
        AS 'SELECT coalesce(r,20)';
      CREATE FUNCTION private.haversine_km(a numeric,b numeric,c numeric,d numeric) RETURNS numeric LANGUAGE sql IMMUTABLE
        AS 'SELECT CASE WHEN a IS NULL OR b IS NULL OR c IS NULL OR d IS NULL THEN NULL ELSE 10 END';
      CREATE FUNCTION private.worker_area_fit_v1(areas jsonb, mode text, country text, city text, lat numeric, lng numeric)
      RETURNS boolean LANGUAGE plpgsql STABLE AS $fn$
      DECLARE a jsonb;
      BEGIN
        IF jsonb_array_length(areas)=0 OR mode='REMOTE' THEN RETURN NULL; END IF;
        IF mode NOT IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') OR country IS DISTINCT FROM 'RS' THEN RETURN FALSE; END IF;
        FOR a IN SELECT value FROM jsonb_array_elements(areas) LOOP
          IF a->>'kind'='COUNTRY' THEN RETURN TRUE; END IF;
          IF a->>'kind'='CITY' AND lower(city)=lower(a->>'city') THEN RETURN TRUE; END IF;
          IF a->>'kind'='RADIUS' AND lat IS NOT NULL AND lng IS NOT NULL
             AND private.haversine_km(lat,lng,(a->>'latitude')::numeric,(a->>'longitude')::numeric)<=(a->>'radiusKm')::numeric THEN RETURN TRUE; END IF;
        END LOOP;
        RETURN FALSE;
      END $fn$;
    `);
    await db.exec(preimage);
    await db.query('INSERT INTO public.needs VALUES ($1,$2,$3,$4,NULL,NULL)', [need, 'STATIONARY', 'RS', 'Kamenica']);
    await db.query('INSERT INTO public.app_profiles VALUES ($1,$2,$3,$4,NULL)', [worker, account, 'RS', 'Kamenica']);
    await db.query('INSERT INTO public.need_sensitive VALUES ($1)', [need]);
    await db.query('INSERT INTO private.areas VALUES ($1,$2)', [account, JSON.stringify([{kind:'CITY',countryCode:'RS',city:'Kamenica',sourceRef:'osm:node:101'}])]);
    assert.equal((await fit(db)).area, true, 'reproduces the old false positive for equal names');

    await db.exec(withoutLabPreflight);
    await db.query('UPDATE public.need_sensitive SET start_locality_source_ref=$1 WHERE need_id=$2', ['osm:node:202', need]);
    assert.equal((await fit(db)).area, false, 'different same-name locality is not eligible');
    await db.query('UPDATE public.need_sensitive SET start_locality_source_ref=$1 WHERE need_id=$2', ['osm:node:101', need]);
    await db.query('UPDATE public.needs SET approximate_city=$1 WHERE id=$2', ['Drugačiji javni naziv', need]);
    assert.equal((await fit(db)).area, true, 'same confirmed identity survives label changes');

    await db.query('UPDATE public.need_sensitive SET start_locality_source_ref=$1 WHERE need_id=$2', ['osm:node:202', need]);
    await db.query('UPDATE private.areas SET work_areas=$1 WHERE account_id=$2', [JSON.stringify([
      {kind:'CITY',countryCode:'RS',city:'Kamenica',sourceRef:'osm:node:101'},
      {kind:'COUNTRY',countryCode:'RS'}]), account]);
    assert.equal((await fit(db)).area, true, 'a distinct COUNTRY area still works');
    await db.query('UPDATE public.needs SET execution_location_mode=$1 WHERE id=$2', ['REMOTE', need]);
    assert.equal((await fit(db)).area, null, 'REMOTE does not borrow a physical area');
    await db.query('UPDATE public.need_sensitive SET start_locality_source_ref=NULL WHERE need_id=$1', [need]);
    await db.query('UPDATE public.needs SET execution_location_mode=$1, approximate_city=$2 WHERE id=$3', ['STATIONARY','Kamenica', need]);
    await db.query('UPDATE private.areas SET work_areas=$1 WHERE account_id=$2', [JSON.stringify([{kind:'CITY',countryCode:'RS',city:'Kamenica',sourceRef:'osm:node:101'}]), account]);
    assert.equal((await fit(db)).area, true, 'old Need rows retain their old eligibility until the confirmed writer is integrated');
    await db.query('UPDATE private.areas SET work_areas=$1 WHERE account_id=$2', ['[]', account]);
    assert.equal((await fit(db)).area, true, 'legacy profile-city fallback remains for older Need rows');
    await db.query('UPDATE public.need_sensitive SET start_locality_source_ref=$1 WHERE need_id=$2', ['osm:node:202', need]);
    assert.equal((await fit(db)).area, false, 'identity-bearing Need does not use legacy name fallback');
    await db.query('UPDATE public.need_sensitive SET start_locality_source_ref=NULL WHERE need_id=$1', [need]);
    await assert.rejects(db.query('UPDATE public.need_sensitive SET start_locality_source_ref=$1 WHERE need_id=$2', ['place_id:42', need]));
    await db.exec(rollback);
    assert.equal((await fit(db)).area, true, 'rollback restores the old function only while no identity is stored');
    const column = await db.query(`SELECT count(*)::int AS n FROM information_schema.columns
      WHERE table_schema='public' AND table_name='need_sensitive' AND column_name='start_locality_source_ref'`);
    assert.equal(column.rows[0].n, 0);
  } finally {
    await db.close();
  }
});
