'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const root = path.resolve(__dirname, '../../../..');
const { database, statements } = require(path.join(root, 'scripts/lab/need-retention-20261213/fixtures/database.cjs'));
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const artifact = 'scripts/lab/fresh-install-20261211/ci/run-49159911907/proofs/isolated-candidate-application.sql';
const bytes = fs.readFileSync(path.join(root, artifact));
assert.equal(sha(bytes), '45e5835c5224242799b825c53fa4fff701a805a97e411cbd91a4b15da6d8a718');
const sql = bytes.toString('utf8');
const defs = statements(sql).filter(s => /^CREATE OR REPLACE (FUNCTION|PROCEDURE) /.test(s));
assert.equal(defs.length, 797);
const expectedBodies = defs.map(s => `${s.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)[1]}:${md5(s.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2])}`).sort();
const signatures = [
  'private.data_export_dataset_catalog()', 'private.data_export_projection_sha_v5()',
  'private.data_export_policy_binding()', 'private.retention_execution_binding()',
  'private.retention_need_binding()', 'private.retention_ai_source_ready()',
  'private.closure_binding_v5()', 'private.closure_erasure_binding_v5()',
  'private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)',
  'public.rpc_request_data_export(text)',
];
(async () => {
  const db = await database();
  try {
    await db.exec('SET search_path=pg_catalog;');
    const bodies = (await db.query(`SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) value
      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1`)).rows.map(r => r.value);
    assert.deepEqual(bodies, expectedBodies, 'all exact native c8 bodies');
    const pins = (await db.query(`SELECT s.signature, pg_get_function_identity_arguments(p.oid) "identityArguments",
      pg_get_functiondef(p.oid) definition, md5(p.prosrc) "bodyMd5", pg_get_userbyid(p.proowner) owner,
      p.prosecdef "securityDefiner", p.proisstrict strict, p.provolatile volatility,
      l.lanname language, p.proconfig config, p.proacl::text "aclText"
      FROM unnest($1::text[]) s(signature) JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)
      JOIN pg_language l ON l.oid=p.prolang ORDER BY signature`, [signatures])).rows;
    assert.equal(pins.length, 10);
    for (const pin of pins) {
      const name = pin.signature.split('(')[0];
      const candidates = defs.filter(s => s.startsWith(`CREATE OR REPLACE FUNCTION ${name}(`));
      assert.equal(candidates.length, 1, name);
      assert.equal(pin.definition, candidates[0].slice(0,-1)+'\n', `${name}: exact native pg_get_functiondef bytes`);
      const [schema, simple] = name.split('.');
      const rows = sql.split('\n').filter(s => s.startsWith(`('FUNCTION','"${schema}"."${simple}"(`));
      assert.equal(rows.length, 1, name);
      const acl = rows[0].match(/\)','(\{[^']*\})','([^']*)','([^']*)','([^']*)'\)/);
      assert.ok(acl, name);
      assert.equal(pin.aclText, acl[1]);
      assert.equal(pin.identityArguments, acl[4]);
      pin.definitionSha256 = sha(pin.definition);
      delete pin.definition;
    }
    const row = (await db.query(`SELECT private.data_export_dataset_catalog() catalog,
      private.data_export_projection_sha_v5() projection,
      (SELECT jsonb_agg(to_jsonb(c) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 c) "closureCatalog",
      current_setting('server_version_num') "localPostgresVersion",
      private.retention_ai_source_ready() "sourceReady",
      (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p','v','m','S','f')) "relationCount"`)).rows[0];
    assert.equal(row.projection, '9f218146faa8047c7d0649d5dd22461154e1e601b0210a72660b992467aeb993');
    assert.equal(row.sourceReady, false);
    assert.equal(row.catalog.length, 78);
    assert.equal(row.closureCatalog.length, 15);
    const output = {
      schemaVersion:'USKOCI_R10_CONFIGURATION_SOURCE_CONTRACT_V1',
      runtimeSourceCommit:'c8e85d42f4def03667911eb7592825275b86f94b',
      archiveCommit:'1c6bfe7294ad5ba7d96a2d9cd02185cab97b654d',
      qualifiedRun:'49159911907', artifact, artifactSha256:sha(bytes),
      applicationRoutines:797, applicationRelations:Number(row.relationCount),
      bodyCensusSha256:sha(bodies.join('\n')),
      bodyCensusEncoding:'Sorted schema.name:md5(prosrc), joined by one LF, no trailing LF',
      projectionSha256:row.projection, datasetCatalog:row.catalog, closureCatalog:row.closureCatalog,
      routines:pins,
      extraction:{type:'FULL_797_LOCAL_LOAD_VERIFIED_AGAINST_IMMUTABLE_NATIVE_BYTES',localPostgresVersion:row.localPostgresVersion,
        fullDefinitionsExactNativeBytes:true,aclExactNativeSource:true,noHostedCalls:true}
    };
    fs.writeFileSync(path.join(root,'scripts/lab/r10-approved-config-20261213/source-contract.json'),JSON.stringify(output,null,2)+'\n');
    fs.writeFileSync(path.join(__dirname,'source-harvest-proof.json'),JSON.stringify({status:'PASS_LOCAL_SOURCE_EXTRACTION',sourceContractSha256:sha(JSON.stringify(output,null,2)+'\n'),routines:797,pins:10,relations:row.relationCount,datasets:78,projection:row.projection,localPostgresVersion:row.localPostgresVersion},null,2)+'\n');
    console.log('PASS: exact 797 bodies, ten full definitions/ACLs, 78 datasets and 15 closure classes');
  } finally { await db.close(); }
})().catch(error => { console.error(error.message); process.exitCode=1; });
