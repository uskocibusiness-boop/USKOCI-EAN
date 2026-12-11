'use strict';

// Local fixture stage for the larger R10 cutover. It deliberately installs the
// captured DEV SQL bodies, rather than the dummy signatures used by the narrow
// retirement test. R10 and Worker integrated replay are separate pending work.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const snapshotDir = path.join(root, 'supabase/schema/current');
const manifest = JSON.parse(fs.readFileSync(path.join(snapshotDir, 'manifest.json'), 'utf8'));
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const semantic = read('scripts/sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql');
const retirement = read('scripts/sql/taxonomy_v1_triage_retirement_20261211.candidate.sql');
const md5 = source => crypto.createHash('md5').update(source).digest('hex');
const signatures = [
  'private.taxonomy_risk_triage_v1(text)',
  'private.taxonomy_preview_v1(text)',
  'private.taxonomy_register_low_risk_v1(text,text,boolean)',
  'private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)',
  'private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)',
  'private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)',
  'public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)',
  'public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)',
  'public.rpc_taxonomy_commit_admission_service(uuid)',
  'public.rpc_taxonomy_approve_admission(uuid,text,text)',
  'private.taxonomy_existing_ai_category_preview_v1(text,text,text[])',
  'private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])',
  'private.taxonomy_worker_scoped_capability_preview_v1(text,text)',
  'public.rpc_taxonomy_worker_scoped_preview_service(text,text)',
  'private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)',
  'public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)',
  'private.taxonomy_validate_capture_v2(jsonb,text,jsonb)',
  'private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)',
];
const rows = signatures.map(signature => {
  const [schema, name] = signature.slice(0, signature.indexOf('(')).split('.');
  const entry = manifest.entries.find(item => item.schema === schema && item.name === name);
  assert.ok(entry, `missing captured body: ${signature}`);
  const definition = fs.readFileSync(path.join(snapshotDir, entry.file), 'utf8');
  assert.equal(md5(definition), entry.md5, `captured file drift: ${signature}`);
  return { signature, definition, acl: entry.aclRaw, md5: entry.md5 };
});
const retired = [...retirement.matchAll(/^DROP FUNCTION ([^;]+) RESTRICT;$/gm)].map(match => match[1]);
const unfencedSemantic = semantic.replace(/DO \$source_only\$ BEGIN RAISE EXCEPTION '[^']+'; END \$source_only\$;/, '');
const semanticDdl = unfencedSemantic.replace(/\r?\nBEGIN;\r?\n/, '\n').replace(/\r?\nCOMMIT;\s*$/, '\n');
const retirementDdl = retirement.slice(retirement.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1'))
  .replace(/\r?\nCOMMIT;\s*$/, '\n');
const postMd5 = new Map([
  ['private.taxonomy_risk_triage_v1(text)', '01107566bd8357c21262fdac4077cbf1'],
  ['private.taxonomy_validate_capture_v2(jsonb,text,jsonb)', 'ba6a0019687e27a61df18d8e721bdc57'],
  ['private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)', '52392bf1e793f9889c848550df8eb7ca'],
  ['private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)', '7c1e67c8f2411914d2881fcd523f1f01'],
  ['public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)', '9bb570b0ae665cea68632eccd6d0c516'],
]);

async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA auth;
    CREATE ROLE service_role; CREATE ROLE authenticated;
    CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid);
    SET check_function_bodies = off;`);
  for (const row of rows) {
    await db.exec(`${row.definition};`);
    await restoreAcl(db, row);
  }
  return db;
}

async function restoreAcl(db, row) {
  await db.exec(`REVOKE ALL ON FUNCTION ${row.signature} FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION ${row.signature} TO postgres;`);
  if (row.acl.includes('authenticated=X/'))
    await db.exec(`GRANT EXECUTE ON FUNCTION ${row.signature} TO authenticated;`);
  if (row.acl.includes('service_role=X/'))
    await db.exec(`GRANT EXECUTE ON FUNCTION ${row.signature} TO service_role;`);
}

async function state(db) {
  return Promise.all(rows.map(async row => {
    const result = await db.query(`SELECT md5(pg_get_functiondef(p.oid)) body_md5,
      p.proacl::text acl, p.proowner::regrole::text owner
      FROM pg_proc p WHERE p.oid=to_regprocedure($1)`, [row.signature]);
    return [row.signature, result.rows[0] ?? null];
  }));
}

test('real captured taxonomy preimages and privileges survive local retirement rollback and replay', async () => {
  assert.equal(rows.length, 18);
  assert.equal(retired.length, 14);
  assert.deepEqual(new Set(retired).size, 14);
  const db = await fixture();
  try {
    const before = await state(db);
    for (const row of rows) {
      const actual = before.find(([signature]) => signature === row.signature)[1];
      assert.deepEqual(actual, { body_md5: row.md5, acl: row.acl, owner: 'postgres' }, row.signature);
    }
    await assert.rejects(db.exec(semantic), /TAXONOMY_TRIAGE_SOURCE_ONLY_INTEGRATED_V2_REQUIRED/);
    await assert.rejects(db.exec(retirement), /TAXONOMY_V1_TRIAGE_RETIREMENT_SOURCE_ONLY_R10_REQUIRED/);
    await db.exec(`CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql AS $$
      SELECT 'rpc_taxonomy_commit_reviewed_batch_service'::text $$;`);
    await db.exec('BEGIN;');
    await db.exec(semanticDdl);
    await assert.rejects(db.exec(retirementDdl), /TAXONOMY_RETIRED_CALLER_REMAINS/);
    await db.exec('ROLLBACK;');
    assert.deepEqual(await state(db), before, 'failed retirement rolls back all prior semantic replacements');
    await db.exec('DROP FUNCTION private.closure_source_digest_v5();');
    for (let cycle = 0; cycle < 2; cycle++) {
      await db.exec('BEGIN;');
      await db.exec(semanticDdl);
      const semanticState = await state(db);
      for (const signature of [...postMd5.keys()].slice(0, 3))
        assert.equal(semanticState.find(([name]) => name === signature)[1].body_md5, postMd5.get(signature), signature);
      await db.exec(retirementDdl);
      await db.exec('COMMIT;');
      const after = await state(db);
      for (const signature of retired)
        assert.equal(after.find(([name]) => name === signature)[1], null, signature);
      for (const row of rows.filter(item => !retired.includes(item.signature))) {
        const actual = after.find(([name]) => name === row.signature)[1];
        assert.equal(actual.body_md5, postMd5.get(row.signature), row.signature);
        assert.equal(actual.acl, row.acl, row.signature);
      }
      await db.exec('BEGIN;');
      for (const row of rows) {
        await db.exec(`${row.definition};`);
        await restoreAcl(db, row);
      }
      await db.exec('COMMIT;');
      assert.deepEqual(await state(db), before, `exact source and ACL restoration, cycle ${cycle + 1}`);
    }
  } finally { await db.close(); }
});
