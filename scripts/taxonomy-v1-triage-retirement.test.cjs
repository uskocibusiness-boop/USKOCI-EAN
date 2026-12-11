'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const snapshotDir = path.join(root, 'supabase/schema/current');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/taxonomy_v1_triage_retirement_20261211.candidate.sql'), 'utf8');
const captureCandidate = fs.readFileSync(path.join(__dirname, 'sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql'), 'utf8');
const functionStart = candidate.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1');
const packageDdl = `BEGIN;\n${candidate.slice(functionStart)}`;
const dropped = [...candidate.matchAll(/^DROP FUNCTION ([^;]+) RESTRICT;$/gm)].map(match => match[1]);
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

test('retirement pins source snapshots and stays fenced until V2 and R10 are integrated', async () => {
  assert.match(candidate, /TAXONOMY_V1_TRIAGE_RETIREMENT_SOURCE_ONLY_R10_REQUIRED/);
  assert.equal(dropped.length, 15);
  const pinned = [...candidate.matchAll(/\('((?:private|public)\.[^']+\([^']+\))','([0-9a-f]{32})'\)/g)];
  assert.equal(pinned.length, 17);
  for (const [, signature, expected] of pinned) {
    if (signature === 'private.taxonomy_risk_triage_v1(text)') continue;
    const prefix = signature.slice(0, signature.indexOf('('));
    const file = fs.readdirSync(snapshotDir).find(name => name.startsWith(`${prefix}__`));
    assert.ok(file, `snapshot missing: ${signature}`);
    const actual = crypto.createHash('md5').update(fs.readFileSync(path.join(snapshotDir, file))).digest('hex');
    assert.equal(expected, actual, signature);
  }
  const r10 = ['private.closure_source_digest_v5', 'private.closure_erasure_program_digest_v5'].map(prefix => {
    const file = fs.readdirSync(snapshotDir).find(name => name.startsWith(`${prefix}__`));
    return fs.readFileSync(path.join(snapshotDir, file), 'utf8');
  });
  for (const name of ['rpc_taxonomy_prepare_admission_service', 'rpc_taxonomy_commit_admission_service', 'rpc_taxonomy_commit_reviewed_batch_service']) {
    assert.ok(r10.every(definition => definition.includes(name)), `R10 digest still names ${name}`);
  }
  const db = new PGlite();
  try {
    await assert.rejects(db.exec(candidate), /TAXONOMY_V1_TRIAGE_RETIREMENT_SOURCE_ONLY_R10_REQUIRED/);
    await db.exec('CREATE SCHEMA private');
    const start = captureCandidate.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_risk_triage_v1');
    const end = captureCandidate.indexOf('$function$;', start);
    await db.exec(captureCandidate.slice(start, end + '$function$;'.length));
    const result = await db.query("SELECT md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure)) hash");
    assert.match(candidate, new RegExp(`\\('private\\.taxonomy_risk_triage_v1\\(text\\)','${result.rows[0].hash}'\\)`));
  } finally { await db.close(); }
});

test('full retirement DDL removes V1 entry points while the typed receipt keeps auth and command proof', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE SCHEMA private; CREATE SCHEMA auth;
      CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid);
      CREATE TABLE private.ai_need_turn_commands(account_id uuid,conversation_id uuid,client_request_id uuid,
        turn_id uuid,attempt_id uuid,state text,cancelled_at timestamptz,doc jsonb);
      CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE plpgsql AS $$ BEGIN RETURN; END $$;
      CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$
        SELECT coalesce(current_setting('test.jwt',true),'{}')::jsonb $$;
      CREATE FUNCTION private.ai_need_turn_status(uuid,uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
        SELECT doc FROM private.ai_need_turn_commands WHERE account_id=$1 AND conversation_id=$2 AND client_request_id=$3 $$;
    `);
    for (const signature of dropped) {
      const resultType = signature === 'private.taxonomy_risk_triage_v1(text)' ? 'text' : 'jsonb';
      await db.exec(`CREATE FUNCTION ${signature} RETURNS ${resultType} LANGUAGE sql AS $$ SELECT ${resultType === 'text' ? "'LOW_RISK_CANDIDATE'::text" : "'{}'::jsonb"} $$;`);
    }
    await db.exec(`CREATE VIEW private.work_taxonomy_turn_hints_resolved_v1 AS
      SELECT private.taxonomy_resolved_turn_proposals_v1(h.*) AS proposals
      FROM private.work_taxonomy_gemini_turn_hints_v1 h;`);
    await db.exec(packageDdl);
    for (const signature of dropped) {
      assert.equal((await db.query('SELECT to_regprocedure($1) IS NULL gone', [signature])).rows[0].gone, true, signature);
    }
    const body = (await db.query("SELECT pg_get_functiondef('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'::regprocedure) body")).rows[0].body;
    assert.doesNotMatch(body, /taxonomy_resolve_turn_catalog_v1|v_typed|CATALOG_ONLY/);
    assert.match(body, /R06_FIRST_PLAN_DENIED/);
    assert.match(body, /taxonomy_validate_capture_v2/);
    const captureBody = (await db.query("SELECT pg_get_functiondef('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'::regprocedure) body")).rows[0].body;
    assert.doesNotMatch(captureBody, /v_typed|proposedPath|ELSE private\.taxonomy_normalize_v1\(offered/);
    assert.match(captureBody, /TAXONOMY_CAPTURE_DENIED/);
    assert.match(captureBody, /TAXONOMY_CAPTURE_TURN_UNCONFIRMED/);

    const account = id(1), conversation = id(2), request = id(3), attempt = id(4), turn = id(5);
    const receipt = {conversationId:conversation,clientRequestId:request,turnId:turn,state:'SUCCEEDED',receipt:{safety:'ALLOW'}};
    await db.query(`INSERT INTO private.ai_need_turn_commands
      (account_id,conversation_id,client_request_id,turn_id,attempt_id,state,doc)
      VALUES($1,$2,$3,$4,$5,'SUCCEEDED',$6::jsonb)`,
    [account,conversation,request,turn,attempt,JSON.stringify(receipt)]);
    const invoke = () => db.query(`SELECT private.taxonomy_first_plan_complete_receipt_v1(
      $1,$2,$3,$4,'NEED_SERVICE','ALLOW',$5::jsonb,$6::jsonb,$7,false)`,
    [account,conversation,request,attempt,JSON.stringify(receipt),JSON.stringify({catalogVersion:1,proposals:[{}],anchors:[]}), 'a'.repeat(64)]);
    await assert.rejects(invoke(), /R06_FIRST_PLAN_DENIED/);
    await db.query("SELECT set_config('test.jwt',$1,false)", [JSON.stringify({role:'service_role'})]);
    await assert.rejects(invoke(), /CATALOG_TREE_V2_REQUIRED/);
    await assert.rejects(db.query(`SELECT public.rpc_taxonomy_capture_gemini_turn_hints_service(
      $1,$2,$3,$4,$5,'NEED_SERVICE',1,$6::jsonb)`,
    [account,conversation,request,turn,attempt,JSON.stringify([{service:'Servis bicikala'}])]), /CATALOG_TREE_V2_REQUIRED/);
  } finally { await db.close(); }
});

test('unchanged R10 digest reference aborts the retirement transaction', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE SCHEMA private;
      CREATE TABLE private.work_taxonomy_gemini_turn_hints_v1(id uuid);
      CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql AS $$
        SELECT 'rpc_taxonomy_commit_reviewed_batch_service'::text $$;`);
    for (const signature of dropped) {
      const resultType = signature === 'private.taxonomy_risk_triage_v1(text)' ? 'text' : 'jsonb';
      await db.exec(`CREATE FUNCTION ${signature} RETURNS ${resultType} LANGUAGE sql AS $$ SELECT NULL::${resultType} $$;`);
    }
    await db.exec(`CREATE VIEW private.work_taxonomy_turn_hints_resolved_v1 AS
      SELECT private.taxonomy_resolved_turn_proposals_v1(h.*) AS proposals
      FROM private.work_taxonomy_gemini_turn_hints_v1 h;`);
    await assert.rejects(db.exec(packageDdl), /TAXONOMY_RETIRED_CALLER_REMAINS/);
    await db.exec('ROLLBACK');
    assert.equal((await db.query("SELECT to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NOT NULL present")).rows[0].present,
      true, 'failed transaction preserves the old function');
    assert.equal((await db.query("SELECT to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)') IS NULL absent")).rows[0].absent,
      true, 'failed transaction rolls back the typed replacement');
  } finally { await db.close(); }
});
