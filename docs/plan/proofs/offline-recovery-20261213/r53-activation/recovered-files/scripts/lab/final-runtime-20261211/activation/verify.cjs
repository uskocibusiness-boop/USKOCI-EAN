#!/usr/bin/env node
'use strict';
// Uska lokalna provera referentnog DML-a i stvarnog policy/export validatora.
// Nema hosted veze, kvalifikacije erasure izvora ili tvrdnje o Auth/Storage HTTP-u.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { PGlite } = require('@electric-sql/pglite');
const here = __dirname;
const root = path.resolve(here, '../../../..');
const read = name => fs.readFileSync(path.join(here, name), 'utf8');
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const literal = text => "'" + text.replaceAll("'", "''") + "'";
const json = value => literal(JSON.stringify(value)) + '::jsonb';
const capture = JSON.parse(read('read-only-20261213.json')).data;
const sourcePath = 'scripts/lab/fresh-install-20261211/source/current-application.sql';
const source = fs.readFileSync(path.join(root, sourcePath), 'utf8');
const names = ['private.retention_data_classes', 'private.retention_policy_sets', 'private.retention_policy_rules',
  'private.legal_document_versions', 'private.processor_provider_inventory', 'private.processor_map_sets',
  'private.closure_source_v5', 'private.closure_erasure_source_v5', 'private.closure_dataset_catalog_v5',
  'private.marketplace_audit_log', 'public.app_accounts'];
const quoted = name => name.split('.').map(part => '"' + part + '"').join('.');
const escape = text => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

function fixture() {
  const tables = names.map(name => source.match(new RegExp('CREATE TABLE ' + escape(quoted(name)) + ' \\([\\s\\S]*?\\n\\);'))[0]);
  const alters = source.split('\n').filter(line => names.some(name => line.startsWith('ALTER TABLE ' + quoted(name) + ' ')));
  const indexes = source.split('\n').filter(line => line.startsWith('CREATE ') && line.includes(' INDEX ')
    && names.some(name => line.includes(' ON ' + name + ' ')));
  const audit = source.match(/CREATE OR REPLACE FUNCTION private\.audit_marketplace\([^\n]*\)[\s\S]*?\$function\$;/)[0];
  const publish = capture.routines.find(row => row.signature.startsWith('rpc_publish_retention_policy(')).definition;
  const validator = capture.routines.find(row => row.signature === 'private.data_export_policy_binding()').definition;
  return `CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA extensions; CREATE SCHEMA uskoci_lab;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE TABLE auth.users(id uuid PRIMARY KEY);
    CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS
      $$SELECT current_setting('request.jwt.claim.role',true)$$;
    CREATE FUNCTION extensions.digest(b bytea,alg text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT sha256(b)$$;
    CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
    INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
    ${tables.join('\n')}\n${alters.join('\n')}\n${indexes.join('\n')}
    GRANT ALL ON private.retention_data_classes TO postgres;
    INSERT INTO private.closure_dataset_catalog_v5(data_class,relations)
      SELECT j->>'data_class',ARRAY(SELECT jsonb_array_elements_text(j->'relations'))
      FROM jsonb_array_elements(${json(capture.closureCatalog)}) j;
    CREATE FUNCTION private.data_export_dataset_catalog() RETURNS jsonb LANGUAGE sql STABLE AS
      $catalog$SELECT ${json(capture.exportCatalog)}$catalog$;
    CREATE FUNCTION private.data_export_projection_sha_v5() RETURNS text LANGUAGE sql STABLE AS
      $$SELECT ${literal(capture.exportProjectionSha256)}::text$$;
    CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql STABLE AS
      $$SELECT ${literal(capture.sourceSha256)}::text$$;
    CREATE FUNCTION private.closure_erasure_program_digest_v5() RETURNS text LANGUAGE sql STABLE AS
      $$SELECT ${literal(capture.erasureSha256)}::text$$;
    CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
    CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT null::jsonb$$;
    CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT null::jsonb$$;
    CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT null::jsonb$$;
    ${audit}\n${publish};\n${validator};
    REVOKE ALL ON FUNCTION public.rpc_publish_retention_policy(text,text,timestamptz,jsonb) FROM PUBLIC;
    GRANT EXECUTE ON FUNCTION public.rpc_publish_retention_policy(text,text,timestamptz,jsonb) TO service_role;`;
}

async function main() {
  execFileSync('python3', [path.join(here, 'build.py'), '--check'], { stdio: 'pipe' });
  const db = new PGlite();
  const results = {};
  const resetAfterRefusal = async (sql, expected) => {
    await assert.rejects(db.exec(sql), expected);
    await db.exec('ROLLBACK');
  };
  const rows = async () => (await db.query('SELECT * FROM private.retention_data_classes ORDER BY code')).rows;
  try {
    await db.exec(fixture());
    const version = (await db.query("SELECT version() version,current_setting('server_version_num') number")).rows[0];
    assert.equal(Math.floor(Number(version.number) / 10000), 18);
    const adapt = sql => {
      const original = "current_setting('server_version_num')::integer/10000<>17";
      assert.equal(sql.split(original).length, 2);
      return sql.replace(original, "current_setting('server_version_num')::integer/10000<>18");
    };
    const forward = adapt(read('reference-forward.sql'));
    const rollback = adapt(read('reference-rollback.sql'));
    await resetAfterRefusal(read('reference-forward.sql'), /R53_REFERENCE_WRONG_LAB/);
    assert.equal((await rows()).length, 0);
    results.unmodifiedCandidateRefusesPg18 = true;
    await db.exec('GRANT SELECT ON private.retention_data_classes TO anon');
    await resetAfterRefusal(forward, /R53_REFERENCE_TABLE_CONTRACT_DRIFT/);
    await db.exec('REVOKE SELECT ON private.retention_data_classes FROM anon');
    await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='wrong-local-fixture'");
    await resetAfterRefusal(forward, /R53_REFERENCE_WRONG_LAB/);
    await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='fvyqqudqvizjrxaflhex'");
    results.wrongTargetAndPublicAclRefused = true;
    await db.exec(forward);
    const seeded = await rows();
    assert.equal(seeded.length, 15);
    await db.exec(forward);
    assert.deepEqual(await rows(), seeded);
    results.seedAndIdempotentReplayPreserveFirstTimestamps = true;
    await db.exec("UPDATE private.retention_data_classes SET description='Unexpected local fixture drift' WHERE code='ACCOUNT_IDENTITY'");
    await resetAfterRefusal(forward, /R53_REFERENCE_EXISTING_INVENTORY_DRIFT/);
    await db.query('UPDATE private.retention_data_classes SET description=$1 WHERE code=$2',
      [seeded.find(row => row.code === 'ACCOUNT_IDENTITY').description, 'ACCOUNT_IDENTITY']);
    await db.exec(rollback);
    assert.equal((await rows()).length, 0);
    await db.exec(rollback);
    await db.exec(forward);
    results.unexpectedInventoryRefusedAndEmptyRollbackReplays = true;

    const metadata = JSON.parse(fs.readFileSync(path.join(root, 'scripts/lab/legal-r53-20261213/lab-publication-metadata.json'), 'utf8'));
    for (const d of metadata.documents) {
      await db.query(`INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,
        published_at,effective_at,is_active,created_at) VALUES($1,$2,'1.0-R53-LAB',$3,$4,
        statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute',true,statement_timestamp()-interval '1 minute')`,
      [d.id, d.documentKind, d.contentSha256, d.publicUrl]);
    }
    const preview = (await db.exec(adapt(read('export-preview.sql')))).flatMap(result => result.rows ?? [])
      .find(row => row.candidate).candidate;
    assert.equal(preview.exportDelivery.projectionVersion, 'OWN_ACCOUNT_V5_20');
    assert.equal(preview.exportDelivery.datasets.length, 76);
    assert.equal(preview.rules.length, 15);
    assert.equal(preview.mutationPerformed, false);
    assert.equal(preview.effectiveAt, null);
    await db.exec("SELECT set_config('request.jwt.claim.role','service_role',false); SET ROLE service_role;");
    const published = (await db.query('SELECT public.rpc_publish_retention_policy($1,$2,clock_timestamp(),$3::jsonb) result',
      [preview.policyVersion, preview.counselReference, JSON.stringify(preview.rules)])).rows[0].result;
    await db.exec('RESET ROLE');
    assert.equal(published.executionAdmitted, false);
    const policy = (await db.query('SELECT id FROM private.retention_policy_sets')).rows[0].id;
    await db.query('UPDATE private.retention_policy_sets SET export_delivery=$1::jsonb WHERE id=$2',
      [JSON.stringify(preview.exportDelivery), policy]);
    const binding = async () => (await db.query('SELECT private.data_export_policy_binding() result')).rows[0].result;
    assert.ok(await binding());
    results.actualPublishRpcAcceptsAll15SourceLinkedRules = true;
    results.actualV520ValidatorAcceptsExactPreviewWithNativeJsonbHash = true;
    const configs = (await db.query('SELECT retention_execution,account_closure_execution FROM private.retention_policy_sets')).rows[0];
    assert.deepEqual(configs, { retention_execution: null, account_closure_execution: null });
    await resetAfterRefusal(rollback, /R53_REFERENCE_REQUIRES_UNBOUND_POLICY/);
    await db.exec('BEGIN; SAVEPOINT policy_control;');
    await db.query('DELETE FROM private.retention_policy_rules WHERE policy_id=$1 AND data_class=$2', [policy, 'ACCOUNT_IDENTITY']);
    assert.equal(await binding(), null);
    await db.exec('ROLLBACK TO SAVEPOINT policy_control;');
    await db.query("UPDATE private.retention_policy_sets SET export_delivery=jsonb_set(export_delivery,'{privacyContentSha256}',to_jsonb(repeat('0',64))) WHERE id=$1", [policy]);
    assert.equal(await binding(), null);
    await db.exec('ROLLBACK TO SAVEPOINT policy_control;');
    await db.query("UPDATE private.legal_document_versions SET is_active=false WHERE document_kind='PRIVACY'");
    assert.equal(await binding(), null);
    await db.exec('ROLLBACK;');
    assert.ok(await binding());
    results.missingRuleWrongPrivacyHashAndInactivePrivacyRefused = true;
    results.activePolicyPreventsReferenceRollback = true;
    const proof = {
      schemaVersion: 'USKOCI_R53_RUNTIME_LINKAGE_LOCAL_PROOF_V1', status: 'PASS_LOCAL_SCOPED_ONLY',
      observedAt: new Date().toISOString(), engine: version.version,
      applicationSchemaPath: sourcePath, applicationSchemaSha256: sha(source),
      captureSha256: sha(read('read-only-20261213.json')), manifestSha256: sha(read('manifest.json')),
      results,
      boundaries: [
        'PGlite PG18; kandidat je PG17-only i odbio je neizmenjen poziv. Samo major guard prilagođen je u memoriji.',
        'Stvarne table/constraints/RLS i uhvaćeni publish RPC/export validator. Katalog je tačan uhvaćen JSON, a projection/source digest funkcije su jasno lokalni konstantni test seam.',
        'Closure/readiness funkcije su zatvoreni test seam, ne funkcionalni erasure dokaz. Nijedan stvarni R10 pečat nije izdat.',
        'Datumi privatnosti u lokalnoj bazi su sintetička test fixture; originalni R53 bajtovi/hash i stvarno hosted objavljivanje imaju odvojene dokaze.',
        'Lokalni policy red služi validaciji postojećeg ugovora. Nema hosted promene, privatnog korisničkog podatka, provider poziva ili Auth/Storage HTTP kvalifikacije.',
      ],
    };
    fs.writeFileSync(path.join(here, 'local-verification.json'), JSON.stringify(proof, null, 2) + '\n');
    process.stdout.write(JSON.stringify({ status: proof.status, results }) + '\n');
  } finally { await db.close(); }
}
main().catch(error => { process.stderr.write(String(error.stack ?? error) + '\n'); process.exitCode = 1; });
