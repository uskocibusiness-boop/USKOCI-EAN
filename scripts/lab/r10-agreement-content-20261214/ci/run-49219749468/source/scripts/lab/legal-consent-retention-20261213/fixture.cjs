'use strict';
// Existing relational loader only: no replacement business functions. The
// managed Auth deletion below is a declared metadata seam, not GoTrue proof.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { database, definition, sha256 } = require('../need-retention-20261213/fixtures/database.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const { digest, identity } = require('../need-retention-20261213/fixtures/catalog-projector.cjs');
const root = path.resolve(__dirname, '../../..');
const native = process.env.USKOCI_CONSENT_795_ARCHIVE || path.join(root, 'scripts/lab/fresh-install-20261211/ci/run-49173065999/proofs');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const read = (folder, file) => fs.readFileSync(path.join(__dirname, '..', folder, file), 'utf8');
const APPLICATION_SHA = '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68';
const PROVENANCE_SHA = '081733e77b09f43b8b26d83b66ac26531f1ff044510cbf94e64adf05859a1f2d';
const QUALIFICATION_SHA = '50a2b0d5a1cb014451062b0dbab9913cf96533e08694da3bbb8236cc9b0497c7';
const CONTRACT = { schemaVersion: 1, adapterVersion: 'R53_LEGAL_CONSENT_CLOSED_V1', dataset: 'LEGAL_CONSENT_CLOSED',
  dataClass: 'LEGAL_CONSENT', action: 'DELETE', trigger: 'CONFIRMED_ACCOUNT_CLOSED', calendarYears: 3, calendarZone: 'UTC' };

async function prepareDatabase(green, { combined = false } = {}) {
  const sql = fs.readFileSync(path.join(native, 'isolated-candidate-application.sql'));
  const rawProvenance = fs.readFileSync(path.join(native, 'candidate-object-provenance.json'));
  const rawQualification = fs.readFileSync(path.join(native, 'qualification.json'));
  assert.equal(sha256(sql), APPLICATION_SHA);assert.equal(sha256(rawProvenance), PROVENANCE_SHA);
  assert.equal(sha256(rawQualification), QUALIFICATION_SHA);
  const provenance = JSON.parse(rawProvenance), qualification = JSON.parse(rawQualification);
  assert.equal(qualification.status, 'ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS');
  assert.equal(qualification.sourceSha, '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98');
  assert.equal(qualification.captureSha256, provenance.input_capture_sha256);
  const db = await database();
  // The unchanged loader builds797. Apply the exact reviewed SQL004 source,
  // then prove every795 routine metadata row against the real native artifact.
  await db.exec(read('profile-retired-final-20261213', 'schema-forward.sql'));
  await db.exec(read('profile-retired-final-20261213', 'definitions.sql'));
  const captured = await capture(db);
  const rows = captured.catalog_sections.function_inventory.filter(x => ['public','private','rls_private'].includes(x.schema));
  assert.equal(rows.length, 795);
  const expected = new Map(provenance.sections.function_inventory.objects.map(r => [r.identity, r.sha256]));
  for (const row of rows) assert.equal(digest(row), expected.get(identity('function_inventory', row)), 'exact native795 metadata ' + row.name);
  if (green) {
    const folder = combined ? path.join(__dirname, '../r10-retention-followup-20261213') : __dirname;
    const definitions = fs.readFileSync(path.join(folder, 'definitions.sql'));
    if (combined) {
      const manifest = JSON.parse(fs.readFileSync(path.join(folder, 'manifest.json')));
      assert.equal(manifest.nativePreimage.applicationSha256, APPLICATION_SHA);
      assert.equal(manifest.components.aiManifestSha256, '13129d3af1bc86f334d88439a652c9050df0f7a6894d225ec50d50bef873fd25');
      assert.equal(sha256(definitions), manifest.files['definitions.sql']);
    }
    await db.exec(definitions.toString('utf8'));
  }
  await db.exec(`ALTER TABLE auth.users ADD COLUMN encrypted_password text DEFAULT '',
    ADD COLUMN confirmation_token text DEFAULT '', ADD COLUMN recovery_token text DEFAULT '',
    ADD COLUMN email_change_token_current text DEFAULT '', ADD COLUMN email_change_token_new text DEFAULT '',
    ADD COLUMN phone_change_token text DEFAULT '';
    CREATE TABLE auth.mfa_factors(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id));
    CREATE TABLE auth.one_time_tokens(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id));
    CREATE TABLE auth.webauthn_credentials(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id));`);
  assert.equal((await db.query("SELECT current_setting('check_function_bodies') AS value")).rows[0].value, 'on');
  return { db, nativeSQL: sql.toString('utf8'), baselineFunctionCount: rows.length };
}

function helpers(db) {
  const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
  const call = (name, args = []) => value(`SELECT ${name}(${args.map((_, i) => '$' + (i + 1)).join(',')}) AS value`, args);
  const auth = (account, role = 'authenticated', session = undefined) => value(
    "SELECT set_config('request.jwt.claims',$1,true) AS value", [JSON.stringify({ sub: account, role, ...(session ? { session_id: session } : {}) })]);
  async function policy(green) {
    await db.exec("BEGIN; SET LOCAL uskoci.r01.bootstrap='LOCAL_ONLY'; SET LOCAL timezone='UTC';");
    await db.exec(read('need-retention-20261213', 'fixtures/policy.sql'));
    await db.exec(read('need-retention-20261213', 'fixtures/scenario-setup.sql'));
    await db.exec(`INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,
      public_url,published_at,effective_at,is_active)
      VALUES('${id(7903)}','TERMS','CONSENT-LOCAL-FIXTURE',repeat('a',64),
        'https://fixture.invalid/terms',clock_timestamp()-interval '1 minute',clock_timestamp()-interval '1 minute',true);
      UPDATE private.retention_policy_rules SET retention_period_text='3 calendar years after confirmed account closure',
       deletion_trigger='CONFIRMED_ACCOUNT_CLOSED',exception_rule='EXISTING_ACCOUNT_HOLD'
      WHERE data_class='LEGAL_CONSENT';`);
    if (green) await contract(CONTRACT);
    await call('pg_temp.o10_enable_source');
    await db.exec(`INSERT INTO private.closure_erasure_source_v5(singleton,sha256)
      VALUES(true,private.closure_source_digest_v5());`);
  }
  async function contract(next) {
    await db.query(`UPDATE private.retention_policy_sets SET retention_execution=q.value||jsonb_build_object(
      'contentSha256',encode(extensions.digest(q.value::text,'sha256'),'hex'))
      FROM (SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('legalConsent',$1::jsonb) AS value
        FROM private.retention_policy_sets WHERE retired_at IS NULL) q WHERE retention_policy_sets.id=q.id`, [JSON.stringify(next)]);
  }
  async function closedAccount(account, historical, acceptances = 1) {
    await call('pg_temp.o10_account', [account]);
    for (let i = 0; i < acceptances; i++) {
      const accepted = await call('public.rpc_accept_legal_bundle', [`consent_${account.replaceAll('-', '')}_${i}`]);
      assert.equal(accepted.accepted, true, 'actual canonical legal acceptance');
    }
    const session = crypto.randomUUID();
    await db.query('INSERT INTO auth.sessions(id,user_id) VALUES($1,$2)', [session, account]);
    await auth(account, 'authenticated', session);
    await call('public.rpc_prepare_account_closure', [account, 0, crypto.randomUUID()]);
    const reviewed = await call('public.rpc_review_account_closure_execution', [account]);
    assert.equal(reviewed.ready, true);
    const started = await call('public.rpc_start_account_closure_execution',
      [account, reviewed.requestId, reviewed.revision, crypto.randomUUID(), reviewed.policySha256]);
    assert.equal(started.state, 'EXECUTING');
    await auth(account, 'service_role');
    const action = await call('public.rpc_claim_account_closure_action_service', [account, started.generation]);
    assert.equal(action.kind, 'RELATIONAL_REDACT');
    assert.equal((await call('public.rpc_dispatch_account_closure_action_service',
      [account, started.generation, action.actionId, action.attemptId])).admitted, true);
    let result, iterations = 0;
    do {
      assert.ok(++iterations <= 160, 'finite actual relational closure progress');
      result = await call('public.rpc_redact_account_closure_step_service',
        [account, started.generation, action.actionId, action.attemptId]);
    } while (result.state !== 'VERIFIED');
    const authAction = await call('public.rpc_claim_account_closure_action_service', [account, started.generation]);
    assert.equal(authAction.kind, 'AUTH_IDENTITY_ERASE');
    assert.equal((await call('public.rpc_dispatch_account_closure_action_service',
      [account, started.generation, authAction.actionId, authAction.attemptId])).admitted, true);
    // Existing managed-platform seam: actual application completion/finalization
    // follow the explicit Auth metadata outcome. No HTTP/GoTrue claim is made.
    await db.query(`UPDATE auth.users SET deleted_at=clock_timestamp(),email=NULL,phone=NULL,
      raw_user_meta_data='{}',raw_app_meta_data='{}' WHERE id=$1`, [account]);
    await db.query('DELETE FROM auth.sessions WHERE user_id=$1', [account]);
    assert.equal((await call('public.rpc_complete_account_closure_action_service',
      [account, started.generation, authAction.actionId, authAction.attemptId, 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED'])).state, 'VERIFIED');
    const receipt = await call('public.rpc_finalize_account_closure_service', [account, started.generation]);
    assert.equal(receipt.state, 'CLOSED');
    assert.deepEqual(await call('public.rpc_finalize_account_closure_service', [account, started.generation]), receipt);
    if (historical) await historicalClock(account, historical);
    return { receipt, started, iterations };
  }
  async function historicalClock(account, at) {
    // Time-only historical preparation AFTER real CLOSED. No status, action,
    // actor, policy, ownership or generation is fabricated or substituted.
    const before = await value('SELECT receipt value FROM private.closure_executions_v5 WHERE account_id=$1', [account]);
    assert.equal(before.state, 'CLOSED');
    await db.query(`UPDATE private.closure_executions_v5 SET closed_at=$2,
      receipt=jsonb_set(receipt,'{closedAt}',to_jsonb($2::timestamptz)) WHERE account_id=$1;
      `, [account, at]);
    await db.query(`UPDATE private.account_closure_requests r SET closed_at=e.closed_at,execution_receipt=e.receipt
      FROM private.closure_executions_v5 e WHERE r.account_id=e.account_id AND r.account_id=$1`, [account]);
    await db.query('UPDATE public.account_legal_acceptance_events SET accepted_at=$2::timestamptz-interval \'1 day\' WHERE account_id=$1', [account, at]);
    const after = await value('SELECT receipt value FROM private.closure_executions_v5 WHERE account_id=$1', [account]);
    assert.deepEqual({ ...after, closedAt: before.closedAt }, before, 'only canonical historical clock changes');
  }
  return { value, call, auth, policy, contract, closedAccount, historicalClock };
}

module.exports = { prepareDatabase, helpers, id, CONTRACT, APPLICATION_SHA, PROVENANCE_SHA, QUALIFICATION_SHA };
