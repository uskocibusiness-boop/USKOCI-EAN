'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const packageSql = fs.readFileSync(
  path.join(__dirname, 'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const sourceDefinition = packageSql.match(
  /CREATE OR REPLACE FUNCTION private\.worker_ai_source\(aid uuid\)[\s\S]*?\$function\$;/)?.[0];
assert.ok(sourceDefinition, 'integrated package must contain the complete source witness');
const hashDefinition = fs.readFileSync(
  path.join(root, 'supabase/schema/current/private.worker_ai_source_hash__4337b7cac0770258.sql'), 'utf8');

const aid = '00000000-0000-4000-8000-000000000001';
const pid = '00000000-0000-4000-8000-000000000002';

test('Worker review hash tracks editable facts, not retired profile columns', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private; CREATE SCHEMA extensions;
      CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE
        AS $$SELECT sha256(convert_to($1,'UTF8'))$$;
      CREATE TABLE public.app_profiles (
        id uuid PRIMARY KEY, account_id uuid, kind text, profile_status text,
        display_name text, bio text, skills text[], city text, radius_km integer,
        tools text[], vehicles text[], licenses text[], team_capacity integer,
        available_now boolean, headline text, worker_dispatch_eligible_since timestamptz
      );
      CREATE TABLE private.saved_worker_areas (account_id uuid PRIMARY KEY, areas jsonb);
      CREATE FUNCTION private.worker_location_document(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
        SELECT jsonb_build_object('profileId',p.id,'accountId',p.account_id,
          'city',p.city,'radiusKm',p.radius_km,'revision','derived-only')
        FROM public.app_profiles p WHERE p.id=$1$$;
      CREATE FUNCTION private.worker_saved_areas_v1(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
        SELECT areas FROM private.saved_worker_areas WHERE account_id=$1$$;
    `);
    await db.exec(sourceDefinition);
    await db.exec(hashDefinition);
    await db.query(`INSERT INTO public.app_profiles VALUES
      ($1,$2,'WORKER','ACTIVE','Mila','Popravljam bicikle',ARRAY['Servis bicikala'],
       'Novi Sad',15,ARRAY['ključ'],ARRAY['bicikl'],ARRAY['dozvola'],2,true,'Stari opis',null)`,
    [pid, aid]);
    await db.query('INSERT INTO private.saved_worker_areas VALUES($1,$2::jsonb)',
      [aid, JSON.stringify([{ placeId: 'Novi Sad' }])]);
    const hash = async () => (await db.query('SELECT private.worker_ai_source_hash($1) AS hash', [aid])).rows[0].hash;
    const baseline = await hash();
    assert.match(baseline, /^[a-f0-9]{64}$/);
    await db.exec(`UPDATE public.app_profiles SET tools=ARRAY['drugi ključ'], vehicles=ARRAY['auto'],
      licenses=ARRAY['druga'], team_capacity=9, available_now=false,
      headline='Drugi opis', worker_dispatch_eligible_since=clock_timestamp()`);
    assert.equal(await hash(), baseline, 'retired and unrelated fields must not stale a review');

    for (const [column, value] of [
      ['bio', 'Radim i servis trotineta'],
      ['display_name', 'Mila M.'],
      ['skills', '{Servis bicikala,Servis trotineta}'],
      ['profile_status', 'DRAFT'],
      ['city', 'Beograd'],
      ['radius_km', 30],
    ]) {
      await db.query(`UPDATE public.app_profiles SET ${column}=$1 WHERE id=$2`, [value, pid]);
      assert.notEqual(await hash(), baseline, `${column} must stale a review`);
      await db.query(`UPDATE public.app_profiles SET ${column}=$1 WHERE id=$2`, [
        { bio: 'Popravljam bicikle', display_name: 'Mila', skills: '{Servis bicikala}',
          profile_status: 'ACTIVE', city: 'Novi Sad', radius_km: 15 }[column], pid]);
      assert.equal(await hash(), baseline);
    }

    await db.query('UPDATE private.saved_worker_areas SET areas=$1::jsonb WHERE account_id=$2',
      [JSON.stringify([{ placeId: 'Beograd' }]), aid]);
    assert.notEqual(await hash(), baseline, 'confirmed work areas must stale a review');
  } finally {
    await db.close();
  }
});
