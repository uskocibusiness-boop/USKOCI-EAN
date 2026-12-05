'use strict';
// WI-37 / FA-027: R10 candidate for private.agreement_photo_context_v5. The exact DEV preimage lets a NULL actor through
// (`a not in(...)` is NULL); the candidate refuses it like agreement_voice_context_v1. Members and non-members unchanged.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = f => fs.readFileSync(path.join(__dirname, 'sql', f), 'utf8');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const preFile = read('wi37_photo_context_dev_preimage_20261204.sql'), pre = preFile.slice(preFile.indexOf('\n') + 1);
const cand = read('wi37_photo_context_null_actor_20261204.candidate.sql');
const SIG = 'private.agreement_photo_context_v5(uuid,uuid,integer,boolean)';
const R = '00000000-0000-4000-8000-000000000001', W = '00000000-0000-4000-8000-000000000002', X = '00000000-0000-4000-8000-000000000003';
const G = '00000000-0000-4000-8000-0000000000aa';

async function db(definition) {
  const d = new PGlite();
  await d.exec(`create schema private;
    create table public.agreements(id uuid primary key, requester_account_id uuid not null, worker_account_id uuid not null, status text, current_version int);
    create table public.agreement_versions(agreement_id uuid, version int, status text);
    create function private.closure_assert_open(a uuid, b uuid) returns void language sql as $$ select $$;
    create function private.safety_assert_pair(a uuid, b uuid) returns void language sql as $$ select $$;
    create function private.agreement_photo_key_v5(a uuid) returns bigint language sql as $$ select 1::bigint $$;
    insert into public.agreements values ('${G}','${R}','${W}','CONFIRMED',1);
    insert into public.agreement_versions values ('${G}',1,'CONFIRMED');`);
  await d.exec(definition);
  return d;
}
const outcome = async (d, actor, writing) => {
  try { await d.query(`select (${SIG.replace('(uuid,uuid,integer,boolean)', '')}($1::uuid,$2::uuid,1,$3)).id`, [actor, G, writing]); return 'ALLOWED'; }
  catch (e) { return e.message; }
};

test('preimage is the exact DEV body and the candidate states its expected post md5', async () => {
  assert.equal(md5(pre), 'ba30d6019f4b233e032496cf2ff4a57c');
  assert.match(cand, /^-- STATUS: APPLIED on DEV 2026-12-05 inside r10_reseal_package_20261205\.sql/);
  const d = await db(pre);
  await d.exec(cand);
  const post = (await d.query(`select pg_get_functiondef('${SIG}'::regprocedure) f`)).rows[0].f;
  assert.equal(md5(post), cand.match(/Expected post md5 ([0-9a-f]{32})/)[1]);
  await assert.rejects(d.exec(cand), /WI37_PHOTO_CONTEXT_PREIMAGE_DRIFT/, 'a second run meets the preflight');
});

test('NULL actor: allowed by the preimage, refused by the candidate; members and strangers unchanged', async () => {
  const before = await db(pre), after = await db(pre); await after.exec(cand);
  for (const writing of [false, true]) {
    assert.equal(await outcome(before, null, writing), 'ALLOWED', 'the preimage fails open for NULL');
    assert.equal(await outcome(after, null, writing), 'MEDIA_NOT_FOUND');
    for (const d of [before, after]) {
      assert.equal(await outcome(d, R, writing), 'ALLOWED'); assert.equal(await outcome(d, W, writing), 'ALLOWED');
      assert.equal(await outcome(d, X, writing), 'MEDIA_NOT_FOUND');
    }
  }
});
