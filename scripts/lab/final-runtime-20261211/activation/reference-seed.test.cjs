'use strict';
// Uska provera DML seeda. Stvarne tabele, katalozi i četiri binding funkcije;
// readiness i puni source/projection digest imaju izričit zatvoreni lokalni seam.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const here = __dirname;
const root = path.resolve(here, '../../../..');
const read = name => fs.readFileSync(path.join(here, name), 'utf8');
const sourcePath = 'scripts/lab/fresh-install-20261211/source/current-application.sql';
const qualifiedPath = 'scripts/lab/fresh-install-20261211/ci/run-49140327354/isolated-candidate-application.sql';
const successorPath = 'scripts/lab/need-retention-20261213/definitions.sql';
const source = fs.readFileSync(path.join(root, sourcePath), 'utf8');
const qualified = fs.readFileSync(path.join(root, qualifiedPath), 'utf8');
const successor = fs.readFileSync(path.join(root, successorPath), 'utf8');
const sha = text => crypto.createHash('sha256').update(text).digest('hex');
const quote = name => name.split('.').map(x => '"' + x + '"').join('.');
const escape = text => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const literal = text => "'" + text.replaceAll("'", "''") + "'";
const json = value => literal(JSON.stringify(value)) + '::jsonb';
const tableNames = ['private.retention_data_classes', 'private.retention_policy_sets', 'private.retention_policy_rules',
  'private.legal_document_versions', 'private.processor_provider_inventory', 'private.processor_map_sets',
  'private.closure_source_v5', 'private.closure_erasure_source_v5', 'private.closure_dataset_catalog_v5'];
const bindingNames = ['private.closure_binding_v5', 'private.closure_erasure_binding_v5',
  'private.data_export_policy_binding', 'private.retention_execution_binding'];
const catalogNames = ['private.closure_taxonomy_inventory_v1', 'private.closure_taxonomy_scope_v1',
  'private.closure_taxonomy_export_catalog_v1', 'private.data_export_dataset_catalog'];
const oldCatalogPath = 'scripts/lab/fresh-install-20261211/source/closure-dataset-catalog.json';
const newCatalogPath = 'scripts/lab/need-retention-20261213/closure-dataset-catalog.json';
const oldCatalog = JSON.parse(fs.readFileSync(path.join(root, oldCatalogPath), 'utf8'));
const newCatalog = JSON.parse(fs.readFileSync(path.join(root, newCatalogPath), 'utf8'));

function definition(text, name) {
  const result = text.match(new RegExp('CREATE OR REPLACE FUNCTION ' + escape(name) + '\\([^\\n]*\\)[\\s\\S]*?\\$function\\$;'));
  assert.ok(result, name);
  return result[0];
}
function setup() {
  const tables = tableNames.map(name => source.match(new RegExp('CREATE TABLE ' + escape(quote(name)) + ' \\([\\s\\S]*?\\n\\);'))[0]);
  const alters = source.split('\n').filter(line => tableNames.some(name => line.startsWith('ALTER TABLE ' + quote(name) + ' ')));
  const indexes = source.split('\n').filter(line => line.startsWith('CREATE ') && line.includes(' INDEX ')
    && tableNames.some(name => line.includes(' ON ' + name + ' ')));
  return `CREATE SCHEMA private; CREATE SCHEMA extensions; CREATE SCHEMA uskoci_lab;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
    INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
    ${tables.join('\n')}\n${alters.join('\n')}\n${indexes.join('\n')}
    GRANT ALL ON private.retention_data_classes TO postgres;
    CREATE FUNCTION extensions.digest(b bytea,alg text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT sha256(b)$$;
    CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql STABLE AS $$SELECT repeat('a',64)$$;
    CREATE FUNCTION private.closure_erasure_program_digest_v5() RETURNS text LANGUAGE sql STABLE AS $$SELECT repeat('b',64)$$;
    CREATE FUNCTION private.data_export_projection_sha_v5() RETURNS text LANGUAGE sql STABLE AS $$SELECT repeat('c',64)$$;
    CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
    ${catalogNames.map(name => definition(qualified, name)).join('\n')}
    ${bindingNames.map(name => definition(qualified, name)).join('\n')}
    INSERT INTO private.closure_dataset_catalog_v5(data_class,relations)
      SELECT r->>'data_class',ARRAY(SELECT jsonb_array_elements_text(r->'relations'))
      FROM jsonb_array_elements(${json(oldCatalog)}) r;`;
}
async function main() {
  for (const name of ['reference-forward.sql', 'reference-rollback.sql', 'reference-preflight.sql', 'reference-readback.sql']) {
    const sql = read(name);
    assert.equal([...sql.matchAll(/^DO \$/gm)].length, 1, name);
    assert.doesNotMatch(sql, /\b(?:CREATE|ALTER|DROP|GRANT|REVOKE|TRUNCATE|EXECUTE)\b/i, name);
    assert.equal([...sql.matchAll(/\b(?:INSERT INTO|DELETE FROM) private\./g)].length,
      name === 'reference-forward.sql' || name === 'reference-rollback.sql' ? 1 : 0, name);
  }
  assert.deepEqual(oldCatalog.map(r => r.data_class), newCatalog.map(r => r.data_class));
  assert.equal(oldCatalog.length, 15);
  assert.equal(oldCatalog.reduce((n, r) => n + r.relations.length, 0), 126);
  assert.equal(newCatalog.reduce((n, r) => n + r.relations.length, 0), 127);
  const changed = newCatalog.filter((row, index) => JSON.stringify(row) !== JSON.stringify(oldCatalog[index]));
  assert.deepEqual(changed.map(row => row.data_class), ['COMMAND_LEDGERS']);
  assert.deepEqual(changed[0].relations.filter(value => !oldCatalog.find(row => row.data_class === 'COMMAND_LEDGERS').relations.includes(value)),
    ['private.retention_storage_actions']);
  const db = new PGlite();
  const results = { noDdlOrDynamicExecutionAndOneDoPerFile: true, c8ReferenceOnlyAddsOneRelationWithinExisting15Classes: true };
  const rawForward = read('reference-forward.sql'), rawRollback = read('reference-rollback.sql');
  const guard = "current_setting('server_version_num')::integer/10000<>17";
  const adapt = sql => { assert.equal(sql.split(guard).length, 2); return sql.replace(guard, "current_setting('server_version_num')::integer/10000<>18"); };
  const forward = adapt(rawForward), rollback = adapt(rawRollback);
  const rows = async () => (await db.query('SELECT * FROM private.retention_data_classes ORDER BY code')).rows;
  const gates = async () => (await db.query(`SELECT jsonb_build_object(
    'closure',private.closure_binding_v5(),'erasure',private.closure_erasure_binding_v5(),
    'export',private.data_export_policy_binding(),'retention',private.retention_execution_binding(),
    'ready',private.retention_ai_source_ready(),'policyRows',(SELECT count(*) FROM private.retention_policy_sets),
    'sourceRows',(SELECT count(*) FROM private.closure_source_v5),'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5)) value`)).rows[0].value;
  const objects = async () => (await db.query(`SELECT jsonb_build_object(
    'relations',(SELECT jsonb_agg(jsonb_build_array(c.oid,c.relnamespace,c.relname,c.relkind,c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) ORDER BY c.oid)
      FROM pg_class c WHERE c.relnamespace IN('private'::regnamespace,'public'::regnamespace)
       OR c.relnamespace IN(SELECT oid FROM pg_namespace WHERE nspname LIKE 'pg_temp_%')),
    'functions',(SELECT jsonb_agg(jsonb_build_array(p.oid,p.proname,md5(p.prosrc),p.proowner,p.proacl) ORDER BY p.oid)
      FROM pg_proc p WHERE p.pronamespace='private'::regnamespace)) value`)).rows[0].value;
  const refused = async (sql, expected) => { await assert.rejects(db.exec(sql), expected); await db.exec('ROLLBACK'); };
  try {
    await db.exec(setup());
    const version = (await db.query("SELECT version() value,current_setting('server_version_num') number")).rows[0];
    assert.equal(Math.floor(Number(version.number) / 10000), 18);
    const closed = await gates();
    assert.deepEqual(closed, { closure: null, erasure: null, export: null, retention: null, ready: false, policyRows: 0, sourceRows: 0, erasureRows: 0 });
    await refused(rawForward, /R53_REFERENCE_WRONG_LAB/);
    await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='wrong-local-fixture'");
    await refused(forward, /R53_REFERENCE_WRONG_LAB/);
    await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='fvyqqudqvizjrxaflhex'");
    await db.exec('GRANT SELECT ON private.retention_data_classes TO anon');
    await refused(forward, /R53_REFERENCE_TABLE_CONTRACT_DRIFT/);
    await db.exec('REVOKE SELECT ON private.retention_data_classes FROM anon');
    results.pg17CandidateWrongMarkerAndPublicAclRefused = true;
    const objectBefore = await objects();
    const firstResult = (await db.exec(forward)).flatMap(r => r.rows ?? []).find(r => r.result).result;
    assert.equal(firstResult.classes.length, 15);
    assert.equal((await db.query('SELECT jsonb_array_length(private.data_export_dataset_catalog()) n')).rows[0].n, 76);
    const seeded = await rows();
    await db.exec(forward);
    assert.deepEqual(await rows(), seeded);
    assert.deepEqual(await gates(), closed);
    assert.deepEqual(await objects(), objectBefore);
    results.realFourBindingsRemainClosedAndNoObjectsCreated = true;
    results.seedAndReplayPreserveExactRowsAndTimestamps = true;
    await db.exec("UPDATE private.retention_data_classes SET description='Deliberate fixture drift' WHERE code='ACCOUNT_IDENTITY'");
    await refused(forward, /R53_REFERENCE_EXISTING_INVENTORY_DRIFT/);
    await db.query('UPDATE private.retention_data_classes SET description=$1 WHERE code=$2', [seeded.find(r => r.code === 'ACCOUNT_IDENTITY').description, 'ACCOUNT_IDENTITY']);
    results.differentInventoryRefused = true;

    await db.exec(definition(successor, 'private.data_export_dataset_catalog'));
    await db.exec(definition(successor, 'private.retention_execution_binding'));
    await db.query('UPDATE private.closure_dataset_catalog_v5 SET relations=$1 WHERE data_class=$2',
      [newCatalog.find(r => r.data_class === 'COMMAND_LEDGERS').relations, 'COMMAND_LEDGERS']);
    assert.equal((await db.query('SELECT jsonb_array_length(private.data_export_dataset_catalog()) n')).rows[0].n, 78);
    const successorObjects = await objects();
    await db.exec(forward);
    assert.deepEqual(await rows(), seeded);
    assert.deepEqual(await gates(), closed);
    assert.deepEqual(await objects(), successorObjects);
    await db.exec(adapt(read('reference-preflight.sql')));
    await db.exec(adapt(read('reference-readback.sql')));
    assert.deepEqual(await rows(), seeded);
    assert.deepEqual(await gates(), closed);
    assert.deepEqual(await objects(), successorObjects);
    results.c8Successor78Datasets127RelationsSameClassSeedAndClosedBindings = true;
    results.readOnlyPreflightAndReadbackPreserveInventoryAndObjects = true;
    await db.exec("INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at) VALUES('00000000-0000-4000-8000-000000000091','LOCAL_BLOCKER_FIXTURE','SYNTHETIC_POLICY_BLOCKER',statement_timestamp(),statement_timestamp())");
    await refused(rollback, /R53_REFERENCE_REQUIRES_UNBOUND_POLICY/);
    assert.deepEqual(await rows(), seeded);
    await db.exec('DELETE FROM private.retention_policy_sets');
    await db.exec("INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,repeat('a',64))");
    await refused(rollback, /R53_REFERENCE_REQUIRES_UNBOUND_POLICY/);
    await db.exec('DELETE FROM private.closure_erasure_source_v5');
    await db.exec('CREATE OR REPLACE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql STABLE AS $$SELECT true$$');
    await refused(forward, /R53_REFERENCE_REQUIRES_UNBOUND_POLICY/);
    await db.exec('CREATE OR REPLACE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$');
    results.policySourceCertificateOrReadyStatePreventMutation = true;
    await db.exec(rollback);
    assert.equal((await rows()).length, 0);
    await db.exec(rollback);
    assert.deepEqual(await gates(), closed);
    results.rollbackAndEmptyRollbackReplayPreserveClosedState = true;

    await db.exec("CREATE OR REPLACE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql STABLE AS $$SELECT CASE WHEN EXISTS(SELECT 1 FROM private.retention_data_classes) THEN repeat('d',64) ELSE repeat('a',64) END$$");
    await refused(forward, /R53_REFERENCE_UNRELATED_STATE_CHANGED/);
    assert.equal((await rows()).length, 0);
    results.preimageChangeRollsBackEntireInsert = true;
    const proof = {
      schemaVersion: 'USKOCI_REFERENCE_CLASSES_DO_LOCAL_PROOF_V1', status: 'PASS_SCOPED_PGLITE_ONLY',
      observedAt: new Date().toISOString(), sourceHead: 'c8e85d42f4def03667911eb7592825275b86f94b',
      engine: version.value, results,
      sql: Object.fromEntries(['reference-forward.sql', 'reference-rollback.sql', 'reference-preflight.sql', 'reference-readback.sql'].map(name => [name, sha(read(name))])),
      inputs: Object.fromEntries([sourcePath, qualifiedPath, successorPath, oldCatalogPath, newCatalogPath]
        .map(name => [name, sha(fs.readFileSync(path.join(root, name)))])),
      boundary: [
        'PGlite PG18: kandidati zadržavaju PG17 uslov; test menja samo jednu tačnu verzijsku proveru u memoriji.',
        'Stvarne relevantne tabele/ograničenja/RLS, 76/78 dataset katalozi i četiri binding funkcije. Readiness=false i puni source/projection digest su izričite lokalne test granice.',
        'Nema nove source kvalifikacije, native PG17/MVCC dokaza, hosted promene, policy aktivacije, Auth/Storage HTTP-a ili tvrdnje o javnom PROD-u.',
      ],
    };
    fs.writeFileSync(path.join(here, 'reference-local-proof.json'), JSON.stringify(proof, null, 2) + '\n');
    process.stdout.write(JSON.stringify({ status: proof.status, results }) + '\n');
  } finally { await db.close(); }
}
main().catch(error => { process.stderr.write(String(error.stack ?? error) + '\n'); process.exitCode = 1; });
