'use strict';
// Offline only. Native artifact bytes + native object hashes are the authority;
// the existing PGlite loader only materializes metadata for comparison.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { database, definition } = require('../need-retention-20261213/fixtures/database.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const { digest, identity } = require('../need-retention-20261213/fixtures/catalog-projector.cjs');
const root = path.resolve(__dirname, '../../..');
const option = process.argv.indexOf('--source-root');
const sourceRoot = option < 0 ? root : path.resolve(process.argv[option + 1]);
const nativeRun = 49159911907, nativeSource = 'c8e85d42f4def03667911eb7592825275b86f94b';
const relative = `scripts/lab/fresh-install-20261211/ci/run-${nativeRun}/proofs`;
const pin = {
  "isolated-candidate-application.sql": "45e5835c5224242799b825c53fa4fff701a805a97e411cbd91a4b15da6d8a718",
  "candidate-object-provenance.json": "24fa6bbf0bd606f794e1993d45e34cb602999e2f10fa757f8fc265bf06e38b48",
  "candidate-generation-coverage.json": "99dc57f8d655ef3fc2458651e44040fb14704ba0bbbff31b088481742dc295cd",
  "isolated-candidate-reference.sql": "b0a64b34bfc98c4c3271e88b9d2263f39182b4afb385f96d09b47cf3d9240670",
  "candidate-reference-manifest.json": "be1b82869f792b6c49da1a9f639c0cd5b89d560c8ffebf251c9e58b307208392",
  "candidate-buckets.json": "e8d9a72ede0ded9275eaf5139a605a00aa93b5e738e39195767d9207d4810b38",
  "candidate-post-commit-parity.json": "1ee70b87cef41a68bd6b354caf89adcba5b056a2bac9b99cb0443177d159baf3",
  "candidate-sql-rehearsal.json": "e69a12986d058b0f918f3f9555115109ae62b298d87da3db140f8f349f60753a",
  "qualification.json": "1ebf47c53e478f8567860935077bf5f914bf13533b481fe5cc548251f0d197a2",
  "candidate-current-runtime-readback.json": "32266dbf40d9965dff14af640eb95d56f53c2585371abce98a71c8715f2d027a",
  "application-parity-after-http.json": "0bec88ee2b6ee492a91def4b0fe8ada5367254bedf590815e4153ead252e2638",
  "application-parity-after-auth.json": "0bec88ee2b6ee492a91def4b0fe8ada5367254bedf590815e4153ead252e2638"
};
const sha = b => crypto.createHash('sha256').update(b).digest('hex');
const md5 = b => crypto.createHash('md5').update(b).digest('hex');
async function main() {
  const inputs = Object.fromEntries(Object.entries(pin).map(([name, expected]) => {
    const b = fs.readFileSync(path.join(sourceRoot, relative, name));
    assert.equal(sha(b), expected, 'native artifact drift: ' + name); return [name, b];
  }));
  const sql = inputs['isolated-candidate-application.sql'].toString('utf8');
  const native = JSON.parse(inputs['candidate-object-provenance.json']);
  assert.equal(native.sections.function_inventory.row_count, 797);
  const qualification = JSON.parse(inputs['qualification.json']);
  assert.equal(qualification.status, 'ISOLATED_NEED_RETENTION_CANDIDATE_SQL_HTTP_AUTH_PASS');
  assert.equal(qualification.sourceSha, nativeSource);
  assert.equal(qualification.sourceSqlSha256, pin['isolated-candidate-application.sql']);
  assert.equal(qualification.captureSha256, native.input_capture_sha256);
  for (const name of ['candidate-post-commit-parity.json', 'application-parity-after-http.json', 'application-parity-after-auth.json'])
    assert.equal(JSON.parse(inputs[name]).status, 'PASS', name);
  const sourceReceipt = JSON.parse(inputs['candidate-sql-rehearsal.json']);
  assert.equal(sourceReceipt.packageHashes['scripts/lab/need-retention-20261213/manifest.json'],
    sha(fs.readFileSync(path.join(root, 'scripts/lab/need-retention-20261213/manifest.json'))));
  const qualified = Object.fromEntries(Object.entries(native.sections).map(([s, v]) =>
    [s, new Map(v.objects.map(row => [row.identity, row.sha256]))]));
  const names = ['guard_persistent_availability', 'guard_worker_equipment_retired_v1',
    'guard_worker_fact_authority', 'closure_redaction_patch_v5', 'closure_taxonomy_reset_sections_v1',
    'closure_schema_digest_v5_139', 'closure_source_digest_v5', 'closure_erasure_program_digest_v5',
    'data_export_projection_sha_v5', 'retention_ai_source_ready', 'closure_redaction_relations_v5',
    'closure_taxonomy_patch_v1'];
  const db = await database();
  try {
    const current = await capture(db);
    const proof = (section, row) => assert.equal(digest(row), qualified[section].get(identity(section, row)),
      'native exact metadata: ' + identity(section, row));
    const functions = names.map(name => {
      const metadata = current.catalog_sections.function_inventory.find(r => r.schema === 'private' && r.name === name);
      assert.ok(metadata, name); proof('function_inventory', metadata);
      const ddl = definition(sql, 'private.' + name);
      const full = ddl.replace(/;$/, '') + '\n';
      const body = ddl.match(/AS (\$function\$)([\s\S]*?)\1/)[2];
      assert.equal(md5(full), metadata.pinned_definition_md5, name + ' raw definition');
      assert.equal(md5(body), metadata.body_md5, name + ' raw body');
      return { ...metadata, definition: full };
    });
    const relation = current.catalog_sections.application_relations.find(r => r.schema === 'public' && r.name === 'app_profiles');
    proof('application_relations', relation);
    const sections = {};
    for (const section of ['triggers', 'constraints', 'indexes', 'policies']) {
      sections[section] = current.catalog_sections[section].filter(r => r.schema === 'public'
        && r.relation === 'app_profiles' && !(section === 'constraints' && r.kind === 'n'));
      for (const row of sections[section]) proof(section, row);
    }
    const value = { status: 'EXACT_NATIVE_797_PREIMAGE', nativeRun, nativeSourceCommit: nativeSource,
      qualification: qualification.status,
      sources: Object.fromEntries(Object.entries(pin).map(([n, s]) => [relative + '/' + n, s])),
      functions, relation, sections };
    fs.writeFileSync(path.join(__dirname, 'preimage.json'), JSON.stringify(value, null, 2) + '\n');
    console.log(JSON.stringify({ status: 'PASS', functions: functions.length,
      profileObjects: Object.fromEntries(Object.entries(sections).map(([k, v]) => [k, v.length])) }));
  } finally { await db.close(); }
}
if (require.main === module) main().catch(e => { console.error(e.message); process.exitCode = 1; });
