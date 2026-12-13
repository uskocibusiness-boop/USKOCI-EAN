'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const { createReviewFixture } = require('./r08-blind-reviews-fixture.cjs');

const packageDir = path.join(__dirname, 'lab/d12-review-retirement-20261212');
const forward = fs.readFileSync(path.join(packageDir, 'forward.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(packageDir, 'rollback.sql'), 'utf8');
const fresh = JSON.parse(fs.readFileSync(path.join(__dirname, 'lab/fresh-install-20261211/source/current-generation-manifest.json'), 'utf8'));
const currentFunctions = new Set(fresh.sections.function_inventory.objects.map(row => row.identity.split('(')[0]));
const signatures = [
  'public.rpc_get_my_agreement_review(uuid)',
  'public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)',
];

test('D12 retires only the legacy pair, restores exact bodies and leaves v2 usable', async () => {
  for (const sql of [forward]) {
    assert.match(sql, /DROP FUNCTION public\.rpc_get_my_agreement_review\(uuid\);/);
    assert.match(sql, /DROP FUNCTION public\.rpc_submit_agreement_review\(uuid,uuid,jsonb,jsonb,uuid\);/);
    assert.doesNotMatch(sql, /CASCADE/i);
    assert.match(sql, /closure_source_digest_v5\(\)/);
    assert.match(sql, /closure_erasure_program_digest_v5\(\)/);
    assert.match(sql, /closure_schema_digest_v5_139\(\)/);
  }
  for (const name of ['public.rpc_get_my_agreement_review', 'public.rpc_submit_agreement_review']) {
    assert.equal(currentFunctions.has(name), false);
    assert.equal(currentFunctions.has(name + '_v2'), true);
  }
  const restore = [...rollback.matchAll(/CREATE FUNCTION public\.(?:rpc_get_my_agreement_review|rpc_submit_agreement_review)\([^\n]+\)[\s\S]*?AS \$function\$[\s\S]*?\$function\$;/g)].map(x => x[0]);
  assert.equal(restore.length, 2);

  const f = await createReviewFixture();
  try {
    await f.db.exec(f.ratingCandidate);
    for (const sql of restore) await f.db.exec(sql.replace('CREATE FUNCTION', 'CREATE OR REPLACE FUNCTION'));
    const before = await f.rows(`SELECT p.oid::regprocedure::text AS signature, md5(p.prosrc) AS body_md5
      FROM pg_proc p WHERE p.oid IN ($1::regprocedure,$2::regprocedure) ORDER BY 1`, signatures);
    assert.deepEqual(before.map(row => row.body_md5).sort(), [
      '50ac52d8051ab4bed9c8cc212e6b0eac', 'e33d97a04f2948175a74148cd8c525af',
    ].sort());
    for (const sql of forward.match(/DROP FUNCTION public\.rpc_(?:get_my_agreement_review|submit_agreement_review)\([^;]+;/g)) await f.db.exec(sql);
    for (const signature of signatures) assert.equal(await f.value('SELECT to_regprocedure($1) IS NULL AS value', [signature]), true);
    assert.equal(await f.value("SELECT to_regprocedure('public.rpc_get_my_agreement_review_v2(uuid)') IS NOT NULL AS value"), true);
    assert.equal(await f.value("SELECT to_regprocedure('public.rpc_submit_agreement_review_v2(uuid,uuid,jsonb,jsonb,uuid,jsonb)') IS NOT NULL AS value"), true);
    await f.actor(f.REQUESTER);
    const agreement = await f.completed();
    const written = await f.review(agreement, { comment: 'Kratak komentar.' });
    assert.equal(written.comment, 'Kratak komentar.');
    assert.equal((await f.own(agreement)).review.comment, 'Kratak komentar.');
    for (const sql of restore) await f.db.exec(sql);
    const after = await f.rows(`SELECT p.oid::regprocedure::text AS signature, md5(p.prosrc) AS body_md5
      FROM pg_proc p WHERE p.oid IN ($1::regprocedure,$2::regprocedure) ORDER BY 1`, signatures);
    assert.deepEqual(after.map(row => row.body_md5), before.map(row => row.body_md5));
    const second = await f.completed();
    assert.equal((await f.legacy(second)).authoritative, true);
  } finally {
    await f.db.close();
  }
});
