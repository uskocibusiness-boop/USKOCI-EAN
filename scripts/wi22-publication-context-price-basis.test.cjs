'use strict';
// Exercises the exact DEV preimage and the WI-22 candidate in disposable Postgres.
// This does not claim a DEV deployment or a paid Gemini evaluation.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.resolve(__dirname, '..');
const read = name => fs.readFileSync(path.join(root, 'scripts/sql', name), 'utf8');
const rollback = read('rollback_wi22_publication_context_price_basis_20261204.sql');
const preimage = rollback.slice(rollback.indexOf('CREATE OR REPLACE FUNCTION'));
const candidate = read('wi22_publication_context_price_basis_20261204.candidate.sql');
const signature = "'private.need_publication_context(uuid,integer,uuid)'::regprocedure";
const needId = '10000000-0000-4000-8000-000000000001';
const ownerId = '20000000-0000-4000-8000-000000000001';

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    create schema private; create schema extensions;
    create function extensions.digest(bytea,text) returns bytea language sql immutable as $$select sha256($1)$$;
    create table public.needs(id uuid primary key, requester_account_id uuid, status text, revision integer,
      task_country_code text, task_timezone text, public_photo_paths text[], title text, description text, category text,
      schedule_kind text, starts_at timestamptz, ends_at timestamptz, required_slots integer, mode text,
      requester_price_rsd integer, price_basis text, required_skills text[], required_tools text[], required_vehicles text[],
      required_licenses text[], minimum_experience_years integer, verified_identity_required boolean);
    create table public.need_geography(need_id uuid, public_topology jsonb);
    create table public.need_sensitive(need_id uuid);
    create table public.need_requirement_details(need_id uuid, critical_conditions text[]);
    create table private.location_market_configs(country_code text, product_status text, default_timezone text);
    create table private.publication_policy_bundles(id uuid, policy_id text, version integer, jurisdiction text);
    create table private.publication_policy_rule_refs(bundle_id uuid, rule_id text);
    create function private.need_publication_location_readiness(uuid) returns jsonb language sql as $$select '{"complete":true,"missingSlots":[]}'::jsonb$$;
    create function private.media_refs_ready(uuid,text[]) returns boolean language sql as $$select true$$;
    create function private.current_publication_policy_bundle(text,text,timestamptz) returns uuid language sql as
      $$select id from private.publication_policy_bundles limit 1$$;
    create function private.publication_policy_document(uuid) returns jsonb language sql as
      $$select '{"schemaVersion":"USKOCI_PUBLICATION_POLICY_V1","instructions":"test","rules":[]}'::jsonb$$;
    create function private.need_publication_fingerprint_snapshot(uuid) returns jsonb language sql as
      $$select '{"schemaVersion":"NEED_PUBLICATION_FINGERPRINT_V1","canonicalFingerprint":"a", "privateMaterialityMarker":"b", "publicGeography":{},"publicMediaRefs":[]}'::jsonb$$;
  `);
  await db.exec(preimage);
  await db.query(`insert into public.needs(id,requester_account_id,status,revision,task_country_code,task_timezone,
    public_photo_paths,title,description,category,schedule_kind,required_slots,mode,requester_price_rsd,price_basis)
    values ($1,$2,'DRAFT',1,'RS','Europe/Belgrade','{}','Časovi','Časovi francuskog','Časovi jezika',
      'FLEXIBLE',1,'MY_PRICE',3000,'TOTAL')`, [needId, ownerId]);
  await db.exec(`insert into private.location_market_configs values ('RS','LIVE','Europe/Belgrade');
    insert into private.publication_policy_bundles values ('30000000-0000-4000-8000-000000000001','TEST',1,'RS');`);
  return db;
}
const context = async db => (await db.query(`select private.need_publication_context($1,1,$2) v`, [needId, ownerId])).rows[0].v;

test('WI-22 preimage omits basis; the candidate sends each confirmed basis without changing the binding', async () => {
  const db = await fixture();
  try {
    const before = await context(db);
    assert.equal(Object.hasOwn(before.publicNeed, 'priceBasis'), false);
    assert.equal((await db.query(`select md5(pg_get_functiondef(${signature})) v`)).rows[0].v,
      '9a029bb6686eb74edadc2e6b620f1b00');
    await db.exec(candidate);
    assert.equal((await db.query(`select md5(pg_get_functiondef(${signature})) v`)).rows[0].v,
      'bbb4151d738111095c5f78bc9ffad56b');
    const binding = (await context(db)).binding;
    for (const basis of ['TOTAL', 'PER_PERSON', 'HOURLY']) {
      await db.query('update public.needs set price_basis=$2 where id=$1', [needId, basis]);
      const actual = await context(db);
      assert.equal(actual.publicNeed.priceBasis, basis);
      assert.deepEqual(actual.binding, binding);
    }
    await db.query("update public.needs set mode='OFFERS',requester_price_rsd=null,price_basis=null where id=$1", [needId]);
    assert.equal((await context(db)).publicNeed.priceBasis, null);
    await db.exec(rollback);
    assert.equal(Object.hasOwn((await context(db)).publicNeed, 'priceBasis'), false);
  } finally { await db.close(); }
});

test('WI-22 candidate refuses a changed DEV function body', async () => {
  const db = await fixture();
  try {
    await db.exec(preimage.replace('n.revision<>p_expected_revision', 'n.revision!=p_expected_revision'));
    await assert.rejects(db.exec(candidate), /WI22_PUBLICATION_CONTEXT_PREIMAGE_DRIFT/);
  } finally { await db.close(); }
});
