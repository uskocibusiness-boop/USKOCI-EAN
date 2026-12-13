#!/usr/bin/env node
// Isolated SQL proof. Only the PG major check is adapted in memory for PGlite;
// the shipped SQL remains PG17-only. No hosted connection or native claim.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { PGlite } = require('@electric-sql/pglite');
const here = __dirname;
const root = path.resolve(here, '../../..');
const read = name => fs.readFileSync(path.join(here, name), 'utf8');
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const sourcePath = 'scripts/lab/fresh-install-20261211/source/current-application.sql';
const source = fs.readFileSync(path.join(root, sourcePath), 'utf8');
const relationNames = ['private.legal_document_versions', 'public.app_accounts',
  'public.account_legal_acceptance_events', 'private.marketplace_audit_log',
  'private.retention_policy_sets', 'private.processor_map_sets'];
const quoted = name => name.split('.').map(value => '"' + value + '"').join('.');
const escape = text => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

function fixtureSql(metadata) {
  const tables = relationNames.map(name => source.match(new RegExp(
    'CREATE TABLE ' + escape(quoted(name)) + ' \\([\\s\\S]*?\\n\\);'))[0]);
  const alters = source.split('\n').filter(line => relationNames.some(name =>
    line.startsWith('ALTER TABLE ' + quoted(name) + ' ')));
  const indexes = source.split('\n').filter(line => line.startsWith('CREATE ') &&
    line.includes(' INDEX ') && relationNames.some(name => line.includes(' ON ' + name + ' ')));
  const routines = metadata.routinePreimage.map(item => {
    const name = item.signature.split('(')[0];
    return source.match(new RegExp('CREATE OR REPLACE FUNCTION ' + escape(name)
      + '\\([^\\n]*\\)[\\s\\S]*?\\$function\\$;'))[0];
  });
  const grants = metadata.routinePreimage.flatMap(item => [
    `REVOKE ALL ON FUNCTION ${item.signature} FROM PUBLIC;`,
    ...item.acl.map(acl => `GRANT EXECUTE ON FUNCTION ${item.signature} TO ${acl.split('=')[0]};`),
  ]);
  return `CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA uskoci_lab;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE TABLE auth.users(id uuid PRIMARY KEY);
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
      $$SELECT NULLIF(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    CREATE TABLE uskoci_lab.environment_marker(project_ref text, purpose text);
    INSERT INTO uskoci_lab.environment_marker VALUES
      ('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
    ${tables.join('\n')}\n${alters.join('\n')}\n${indexes.join('\n')}
    GRANT ALL ON private.legal_document_versions TO postgres;
    ${routines.join('\n')}\n${grants.join('\n')}`;
}

async function main() {
  execFileSync('python3', [path.join(here, 'build.py'), '--check'], { stdio: 'pipe' });
  const metadata = JSON.parse(read('lab-publication-metadata.json'));
  const publish = read('lab-publish.sql');
  const rollback = read('lab-rollback.sql');
  const readback = read('lab-readback.sql');
  const db = new PGlite();
  const results = {};
  const refuse = async (sql, pattern) => {
    await assert.rejects(db.exec(sql), pattern);
    await db.exec('ROLLBACK');
  };
  const snapshot = async () => (await db.query(`SELECT jsonb_build_object(
    'documents', (SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY document_kind), '[]'::jsonb)
      FROM private.legal_document_versions d),
    'acceptanceCount', (SELECT count(*) FROM public.account_legal_acceptance_events),
    'auditCount', (SELECT count(*) FROM private.marketplace_audit_log),
    'policyCount', (SELECT count(*) FROM private.retention_policy_sets),
    'processorMapCount', (SELECT count(*) FROM private.processor_map_sets),
    'bundle', public.rpc_get_legal_bundle()) AS result`)).rows[0].result;
  try {
    await db.exec(fixtureSql(metadata));
    const pg = (await db.query(`SELECT version() AS version,
      current_setting('server_version_num') AS number`)).rows[0];
    const major = Math.floor(Number(pg.number) / 10000);
    assert.equal(major, 18, 'This fixture adapter has been reviewed only for PGlite PG18.');
    const adapt = sql => {
      const check = "current_setting('server_version_num')::integer / 10000 <> 17";
      assert.equal(sql.split(check).length, 2, 'One exact PG-major substitution only.');
      return sql.replace(check, "current_setting('server_version_num')::integer / 10000 <> 18");
    };
    const adaptedPublish = adapt(publish), adaptedRollback = adapt(rollback);
    const empty = await snapshot();
    assert.equal(empty.bundle.ready, false);
    await refuse(publish, /LEGAL_R53_WRONG_LAB/);
    assert.deepEqual(await snapshot(), empty);
    results.unmodifiedPg17CandidateRejectsPg18 = true;

    await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='WRONG_LOCAL_FIXTURE'");
    await refuse(adaptedPublish, /LEGAL_R53_WRONG_LAB/);
    await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='fvyqqudqvizjrxaflhex'");
    await db.exec('GRANT SELECT ON private.legal_document_versions TO anon');
    await refuse(adaptedPublish, /LEGAL_R53_REGISTRY_CONTRACT_CHANGED/);
    await db.exec('REVOKE SELECT ON private.legal_document_versions FROM anon');
    await db.exec('GRANT EXECUTE ON FUNCTION public.rpc_accept_legal_bundle(text) TO anon');
    await refuse(adaptedPublish, /LEGAL_R53_ROUTINE_PREIMAGE_CHANGED/);
    await db.exec('REVOKE EXECUTE ON FUNCTION public.rpc_accept_legal_bundle(text) FROM anon');
    assert.deepEqual(await snapshot(), empty);
    results.wrongMarkerTableAclAndRpcAclRefusedBeforeWrite = true;

    await db.exec(adaptedPublish);
    const published = await snapshot();
    assert.equal(published.documents.length, 2);
    assert.equal(published.bundle.ready, true);
    assert.equal(published.bundle.acceptedCurrentBundle, false);
    assert.equal(new Set(published.documents.flatMap(d =>
      [d.published_at, d.effective_at, d.created_at])).size, 1);
    for (const item of metadata.documents) {
      const actual = published.documents.find(d => d.id === item.id);
      assert.equal(actual.content_sha256, item.contentSha256);
      assert.equal(actual.version_label, '1.0-R53-LAB');
      assert.equal(actual.public_url, item.publicUrl);
      assert.equal(actual.is_active, true);
    }
    await db.exec(adaptedPublish);
    assert.deepEqual(await snapshot(), published);
    results.activePairAndRealSingleTimestamp = true;
    results.publishReplayPreservesExactRows = true;
    const rb = (await db.exec(adapt(readback))).flatMap(r => r.rows ?? [])
      .find(r => r.result?.scope === 'R53_AUTHORIZED_ISOLATED_LAB_PUBLICATION').result;
    assert.equal(rb.publicBundle.ready, true);
    assert.equal(rb.publicProdCommencementClaim, false);
    await db.exec(adaptedRollback);
    assert.deepEqual(await snapshot(), empty);
    await db.exec(adaptedRollback);
    assert.deepEqual(await snapshot(), empty);
    results.rollbackBeforeAcceptanceAndReplay = true;

    await db.exec(adaptedPublish);
    const users = ['e9b21490-9b2f-4bc8-b36d-9d0e8186af10', '9c49a69f-7f03-4999-955c-2be2e94b8e08'];
    for (let i = 0; i < users.length; i++) {
      await db.query('INSERT INTO auth.users(id) VALUES ($1)', [users[i]]);
      await db.query(`INSERT INTO public.app_accounts(id,email,full_name,city,phone,active_mode,onboarding_complete)
        VALUES ($1,$2,'R53 LOCAL FIXTURE','','','requester',false)`,
      [users[i], `r53-proof-${i}@example.invalid`]);
    }
    const withActor = async (actor, sql, params = []) => {
      await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)", [actor ?? '']);
      await db.exec(actor ? 'SET ROLE authenticated' : 'SET ROLE anon');
      try { return (await db.query(sql, params)).rows; }
      finally { await db.exec('RESET ROLE'); }
    };
    const terms = metadata.documents.find(d => d.documentKind === 'TERMS').contentSha256;
    const privacy = metadata.documents.find(d => d.documentKind === 'PRIVACY').contentSha256;
    const acceptSql = 'SELECT public.rpc_accept_reviewed_legal_bundle($1,$2,$3) AS result';
    const key = 'R53_LOCAL_ACCEPT_REQUEST_0001';
    await assert.rejects(withActor(null, acceptSql, [key, terms, privacy]), /permission denied/);
    await assert.rejects(withActor(users[0], 'SELECT * FROM private.legal_document_versions'), /permission denied/);
    await assert.rejects(withActor(users[0], acceptSql, [key, '0'.repeat(64), privacy]), /LEGAL_REVIEW_CHANGED/);
    assert.equal((await snapshot()).acceptanceCount, 0);
    results.anonymousDirectTableAndChangedReviewRefused = true;
    const accepted = (await withActor(users[0], acceptSql, [key, terms, privacy]))[0].result;
    assert.equal(accepted.accepted, true);
    assert.equal(accepted.idempotentReplay, false);
    assert.equal(accepted.accountId, users[0]);
    const replayed = (await withActor(users[0], acceptSql, [key, terms, privacy]))[0].result;
    assert.equal(replayed.idempotentReplay, true);
    assert.equal(replayed.acceptedAt, accepted.acceptedAt);
    assert.equal((await withActor(users[0], 'SELECT public.rpc_get_legal_bundle() AS result'))[0].result.acceptedCurrentBundle, true);
    assert.equal((await withActor(users[1], 'SELECT public.rpc_get_legal_bundle() AS result'))[0].result.acceptedCurrentBundle, false);
    await withActor(users[1], acceptSql, [key, terms, privacy]);
    await db.query("SELECT set_config('request.jwt.claim.sub','',false)");
    const afterAccept = await snapshot();
    assert.equal(afterAccept.acceptanceCount, 2);
    assert.equal(afterAccept.auditCount, 2);
    assert.equal(afterAccept.policyCount, 0);
    assert.equal(afterAccept.processorMapCount, 0);
    results.twoAccountsRealConsentWriterAndAudit = true;
    results.accountIsolationAndIdempotentAcceptance = true;
    await refuse(adaptedRollback, /LEGAL_R53_ROLLBACK_AFTER_ACCEPTANCE_FORBIDDEN/);
    assert.deepEqual(await snapshot(), afterAccept);
    await db.exec(adaptedPublish);
    assert.deepEqual(await snapshot(), afterAccept);
    results.rollbackAfterAcceptanceRefusedWithoutDeletingHistory = true;
    results.publishReplayAfterAcceptanceIsNoop = true;
    const preflight = (await db.exec(read('preflight.sql'))).flatMap(r => r.rows ?? [])
      .find(r => r.result?.scope === 'R53_PUBLICATION_METADATA_READ_ONLY').result;
    assert.deepEqual(preflight.routines, metadata.routinePreimage);
    assert.equal(preflight.acceptanceCount, 2);
    assert.deepEqual(await snapshot(), afterAccept);
    results.readOnlyPreflightAndRoutineParity = true;

    const report = {
      schemaVersion: 'USKOCI_R53_LOCAL_LAB_PUBLICATION_PROOF_V1',
      status: 'PASS_BOUNDED_PGLITE_PUBLICATION_ACCEPTANCE_AND_ROLLBACK',
      sourcePath, sourceSha256: sha(source), runtime: pg.version,
      files: Object.fromEntries(['lab-publish.sql', 'lab-rollback.sql', 'lab-readback.sql',
        'preflight.sql', 'lab-publication-metadata.json']
        .map(name => [name, { sha256: sha(read(name)) }])),
      verifierSha256: sha(fs.readFileSync(__filename)), assertions: results,
      extractedSource: ['six table definitions/defaults/constraints/FKs/RLS/indexes',
        'get/accept/reviewed-accept RPC bodies', 'real audit_marketplace writer'],
      fixtureBoundary: ['auth.users only has id; auth.uid reads injected per-test identity',
        'two synthetic accounts; no Auth login or PostgREST',
        'local environment marker; no hosted credentials',
        'one exact PG17-to-PG18 guard substitution in memory for the positive path',
        'native PG17 delivery SQL tested unchanged for rejection on PG18',
        'no full R10 source/processing attestation or concurrent multi-session qualification'],
      hostedDatabaseConnected: false, hostedLabApplied: false,
      nativePg17Qualified: false, publicProdActivated: false,
    };
    if (process.argv.includes('--write-report')) {
      fs.writeFileSync(path.join(here, 'local-publication-proof.json'), JSON.stringify(report, null, 2) + '\n');
    }
    process.stdout.write(JSON.stringify(report, null, 2) + '\n');
  } finally { await db.close(); }
}
main().catch(error => { process.stderr.write(String(error.stack ?? error) + '\n'); process.exitCode = 1; });
