'use strict';
// WI-22: the price basis (HOURLY / TOTAL / PER_PERSON) is part of the publication fingerprint, so a basis-only change can
// no longer ride on an earlier publication decision or edit base. Preimage = exact DEV body; tables are minimal stand-ins.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preFile = read('scripts/sql/wi22_publication_fingerprint_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi22_publication_fingerprint_price_basis_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi22_publication_fingerprint_price_basis_20261204.sql');
const PRE = '0e5a7addc917e24cb688bd280c023cdd';
const POST = candidate.match(/Expected post md5 ([0-9a-f]{32})/)[1];
const SIG = "'private.need_publication_fingerprint_snapshot(uuid)'::regprocedure";
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

async function db(useCandidate, base = preimage) {
  const d = new PGlite();
  await d.exec(`create schema private; create schema extensions;
    create function extensions.digest(b bytea, a text) returns bytea language sql immutable as $$ select sha256(b) $$;
    create table public.needs(id uuid primary key, revision int, title text, description text, category text, schedule_kind text,
      starts_at timestamptz, ends_at timestamptz, required_slots int, mode text, requester_price_rsd int, price_basis text,
      required_skills text[], required_tools text[], required_vehicles text[], required_licenses text[], minimum_experience_years int,
      verified_identity_required boolean, execution_location_mode text, approximate_city text, approximate_area text,
      approximate_lat double precision, approximate_lng double precision, public_photo_paths text[]);
    create table public.need_geography(need_id uuid, public_topology jsonb);
    create table public.need_requirement_details(need_id uuid, critical_conditions text[], handoff jsonb);
    create table public.need_sensitive(need_id uuid, exact_address text, access_notes text, exact_lat double precision,
      exact_lng double precision, resolved_location jsonb);`);
  await d.exec(base);
  if (useCandidate) await d.exec(candidate);
  return d;
}
const need = (d, id, basis, extra = {}) => d.query(`insert into public.needs(id,revision,title,description,category,schedule_kind,required_slots,
  mode,requester_price_rsd,price_basis,execution_location_mode,approximate_city,approximate_area)
  values ($1,1,'Selidba','Dva ormana','MOVING','FLEXIBLE',$3,'MY_PRICE',$4,$2,'STATIONARY','Novi Sad','Liman')`,
  [id, basis, extra.slots ?? 2, extra.price ?? 3000]);
const fp = async (d, id) => (await d.query('select private.need_publication_fingerprint_snapshot($1) v', [id])).rows[0].v;
const fnMd5 = async d => md5((await d.query(`select pg_get_functiondef(${SIG}) d`)).rows[0].d);

test('preimage is the byte-exact DEV body; candidate post md5 matches its header and rollback', async () => {
  assert.equal(md5(preimage), PRE);
  assert.equal(await fnMd5(await db(true)), POST);
  assert.match(rollback, new RegExp(POST));
});

test('defect on the preimage: changing only the basis keeps the fingerprint, so an old decision still covers it', async () => {
  const d = await db(false); await need(d, uid(1), 'TOTAL');
  const before = await fp(d, uid(1));
  await d.query("update public.needs set price_basis='HOURLY' where id=$1", [uid(1)]);
  assert.equal((await fp(d, uid(1))).canonicalFingerprint, before.canonicalFingerprint, '3.000 RSD total became 3.000 RSD per hour unseen');
});

test('candidate: a basis-only change changes the fingerprint; every basis is distinct and deterministic', async () => {
  const d = await db(true); await need(d, uid(1), 'TOTAL');
  const seen = new Set();
  for (const basis of ['TOTAL', 'HOURLY', 'PER_PERSON']) {
    await d.query('update public.needs set price_basis=$2 where id=$1', [uid(1), basis]);
    const a = await fp(d, uid(1)), b = await fp(d, uid(1));
    assert.equal(a.canonicalFingerprint, b.canonicalFingerprint); seen.add(a.canonicalFingerprint);
  }
  assert.equal(seen.size, 3);
  // The publish command compares the stored decision fingerprint with the current one (rpc_publish_need_canonical).
  await d.query("update public.needs set price_basis='TOTAL' where id=$1", [uid(1)]);
  const decision = (await fp(d, uid(1))).canonicalFingerprint;
  await d.query("update public.needs set price_basis='PER_PERSON' where id=$1", [uid(1)]);
  assert.notEqual((await fp(d, uid(1))).canonicalFingerprint, decision, 'publish now answers PUBLICATION_DECISION_FINGERPRINT_STALE');
});

test('legacy: a task without a basis keeps its exact fingerprint; the returned shape and label are unchanged', async () => {
  const old = await db(false), now = await db(true);
  for (const d of [old, now]) {
    await need(d, uid(2), null);
    await d.query("insert into public.need_requirement_details values ($1,'{ALATI}','{\"kind\":\"KEYS\"}')", [uid(2)]);
    await d.query("insert into public.need_sensitive values ($1,'Bulevar 1',null,45.25,19.83,null)", [uid(2)]);
  }
  assert.deepEqual(await fp(now, uid(2)), await fp(old, uid(2)));
  await need(now, uid(3), 'HOURLY');
  const v = await fp(now, uid(3));
  assert.deepEqual(Object.keys(v).sort(), ['canonicalFingerprint', 'needId', 'needRevision', 'privateMaterialityMarker', 'publicGeography', 'publicMediaRefs', 'schemaVersion']);
  assert.equal(v.schemaVersion, 'NEED_PUBLICATION_FINGERPRINT_V1', 'the publication Edge decoder checks this label exactly');
});

test('preflight drift and exact rollback', async () => {
  const d = await db(true);
  await d.exec(rollback); assert.equal(await fnMd5(d), PRE);
  await assert.rejects(d.exec(rollback), /WI22_ROLLBACK_DRIFT/);
  const drift = await db(false, preimage.replace('v_media text[];', 'v_media text[]; -- x'));
  await assert.rejects(drift.exec(candidate), /WI22_PREIMAGE_DRIFT/);
});
