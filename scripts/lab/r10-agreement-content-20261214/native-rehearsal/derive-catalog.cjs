'use strict';
// PGlite is used only to derive reviewed catalog expectations. Qualification
// requires native PG17 plus independent full metadata capture after COMMIT.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { prepareDatabase } = require('../../legal-consent-retention-20261213/fixture.cjs');
const { capture } = require('../../need-retention-20261213/fixtures/derive-catalog.cjs');
const { sourceInputs, sha, REVIEW_SHA, SQL_SHA, PROVENANCE_SHA, ORDER } = require('./source-inputs.cjs');
const { canonical, digest, identity, validateDelta, SECTIONS } = require('./catalog-projector.cjs');
const APP = new Set(['public', 'private', 'rls_private']);
const same = (a, b) => canonical(a) === canonical(b);
const index = (section, rows) => new Map(rows.map(row => [identity(section, row), row]));

async function derive() {
  const input = sourceInputs();
  const pins = Object.fromEntries(Object.entries(input.provenance.sections).map(([k, v]) => [k,
    new Map(v.objects.map(row => [row.identity, row.sha256]))]));
  const proof = (section, row) => {
    const key = identity(section, row), expected = pins[section].get(key);
    assert.match(expected || '', /^[a-f0-9]{64}$/, 'native identity exists: ' + key);
    assert.equal(digest(row), expected, 'exact native797 preimage: ' + key); return expected;
  };
  const { db } = await prepareDatabase(true, { combined: true });
  try {
    await db.exec("SET timezone='UTC';SET check_function_bodies=on;");
    const before = await capture(db);
    const routines = before.catalog_sections.function_inventory.filter(r => APP.has(r.schema));
    assert.equal(routines.length, 797);
    for (const row of routines) proof('function_inventory', row);
    await db.exec('BEGIN;');
    for (const name of ORDER) await db.exec(input.sources[name].sql);
    const after = await capture(db);
    assert.deepEqual(sourceInputs().sources, input.sources, 'source stable during harvest');
    const delta = {
      schemaVersion: 'USKOCI_AGREEMENT_CONTENT_CATALOG_DELTA_V1', status: 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF',
      reviewSha256: REVIEW_SHA, qualifiedApplicationSha256: SQL_SHA, qualifiedProvenanceSha256: PROVENANCE_SHA,
      sourceSha256: Object.fromEntries(ORDER.map(name => [name, input.sources[name].sha256])),
      counts: { beforeFunctions: 797, afterFunctions: 812, relations: 170, tables: 160 },
      derivation: { engine: 'PGlite PostgreSQL ' + before.server_version, all797NativeRoutineMetadataVerified: true,
        everyChangedExistingObjectNativePreimageVerified: true, pg18NotNullConstraintRowsExcluded: true,
        nativeQualification: false, expectation: 'EXACT_SIX_REVIEWED_SQL_FILES_WITH_BODY_CHECKS_ON' },
      functions: [], relations: [], sections: {},
    };
    const oldFunctions = index('function_inventory', before.catalog_sections.function_inventory);
    const newFunctions = index('function_inventory', after.catalog_sections.function_inventory);
    const oldDefinitions = index('function_definitions', before.function_definitions);
    const newDefinitions = index('function_definitions', after.function_definitions);
    assert.ok([...oldFunctions.keys()].every(k => newFunctions.has(k)), 'no routines removed');
    for (const [key, next] of newFunctions) {
      const prior = oldFunctions.get(key) || null;
      if (same(prior, next)) continue;
      delta.functions.push({ identity: key, beforeSha256: prior ? proof('function_inventory', prior) : null,
        before: prior, after: next, beforeDefinition: prior ? oldDefinitions.get(key) : null,
        afterDefinition: newDefinitions.get(key) });
    }
    const oldRelations = index('application_relations', before.catalog_sections.application_relations);
    assert.equal(after.catalog_sections.application_relations.length, 170);
    for (const next of after.catalog_sections.application_relations) {
      const key = identity('application_relations', next), prior = oldRelations.get(key);
      assert.ok(prior, 'no new relations'); if (same(prior, next)) continue;
      delta.relations.push({ identity: key, beforeSha256: proof('application_relations', prior), before: prior, after: next });
    }
    for (const section of SECTIONS) {
      const prior = index(section, before.catalog_sections[section].filter(r => r.kind !== 'n'));
      const next = index(section, after.catalog_sections[section].filter(r => r.kind !== 'n'));
      delta.sections[section] = [...new Set([...prior.keys(), ...next.keys()])].sort()
        .filter(key => !same(prior.get(key) || null, next.get(key) || null)).map(key => {
          const old = prior.get(key) || null;
          return { identity: key, beforeSha256: old ? proof(section, old) : null, before: old, after: next.get(key) || null };
        });
    }
    for (const key of ['needs_relation', 'needs_policies', 'needs_column_select', 'pre_request', 'application_event_triggers']) {
      if (Object.hasOwn(before, key)) assert.deepEqual(after[key], before[key], 'unaffected capture field: ' + key);
    }
    validateDelta(delta, input.review);
    await db.exec('ROLLBACK;');
    return { delta, before, after };
  } finally { await db.close(); }
}

if (require.main === module) derive().then(({ delta }) => {
  const bytes = JSON.stringify(delta, null, 2) + '\n', destination = path.join(__dirname, 'expected-catalog-delta.json');
  if (process.argv.includes('--check')) assert.equal(fs.readFileSync(destination, 'utf8'), bytes, 'reproducible bounded expectation');
  else fs.writeFileSync(destination, bytes);
  console.log(JSON.stringify({ status: delta.status, sha256: sha(bytes), functions: delta.functions.length,
    relations: delta.relations.length, sections: Object.fromEntries(Object.entries(delta.sections).map(([k, v]) => [k, v.length])) }));
}).catch(error => { console.error(error.stack || error.message); process.exitCode = 1; });

module.exports = { derive };
