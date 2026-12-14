'use strict';
// PGlite is used only to derive reviewed catalog expectations. Qualification
// requires native PG17 plus independent full metadata capture after COMMIT.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { prepareDatabase } = require('../../legal-consent-retention-20261213/fixture.cjs');
const { capture } = require('../../need-retention-20261213/fixtures/derive-catalog.cjs');
const { sourceInputs, sha, SQL_SHA, PROVENANCE_SHA } = require('./source-inputs.cjs');
const { canonical, digest, identity, validateDelta, SECTIONS } = require('./catalog-projector.cjs');
const APP = new Set(['public', 'private', 'rls_private']);
const same = (a, b) => canonical(a) === canonical(b);
const index = (section, rows) => new Map(rows.map(row => [identity(section, row), row]));

async function derive() {
  const input = sourceInputs();
  const pins = Object.fromEntries(Object.entries(input.frozen812.provenance.sections).map(([k, v]) => [k,
    new Map(v.objects.map(row => [row.identity, row.sha256]))]));
  const proof = (section, row) => {
    const key = identity(section, row), expected = pins[section].get(key);
    assert.match(expected || '', /^[a-f0-9]{64}$/, 'native identity exists: ' + key);
    assert.equal(digest(row), expected, 'exact native812 preimage: ' + key); return expected;
  };
  const { db } = await prepareDatabase(true, { combined: true });
  try {
    await db.exec("SET timezone='UTC';SET check_function_bodies=on;");
    for(const name of input.frozenORDER)await db.exec(input.frozenSources[name].sql);
    const before = await capture(db);
    const routines = before.catalog_sections.function_inventory.filter(r => APP.has(r.schema));
    assert.equal(routines.length, 812);
    for (const row of routines) proof('function_inventory', row);
    await db.exec('BEGIN;');
    for (const name of input.ORDER) await db.exec(input.sources[name].sql);
    const after = await capture(db);
    assert.deepEqual(sourceInputs().packageHashes,input.packageHashes,'every admitted source stable during derivation');
    const delta = {
      schemaVersion: 'USKOCI_OPERATIONAL_RETENTION_CATALOG_DELTA_V1', status: 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF',
      sourceSha:process.env.GITHUB_SHA||'LOCAL_UNCOMMITTED',
      reviewSha256:Object.fromEntries(input.packages.map(p=>[p.packagePath,p.reviewSha256])), qualifiedApplicationSha256: SQL_SHA, qualifiedProvenanceSha256: PROVENANCE_SHA,
      sourceSha256: Object.fromEntries(input.ORDER.map(name => [name, input.sources[name].sha256])),
      counts: { beforeRoutines:812,afterRoutines:850,relations:170,tables:160,newFunctions:38,changedFunctions:55 },
      derivation: { engine: 'PGlite PostgreSQL ' + before.server_version, all812NativeRoutineMetadataVerified: true,
        everyChangedExistingObjectNativePreimageVerified: true, pg18NotNullConstraintRowsExcluded: true,
        nativeQualification: false, expectation: 'EXACT_EIGHTEEN_REVIEWED_SQL_FILES_WITH_BODY_CHECKS_ON' },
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
    validateDelta(delta, input);
    await db.exec('ROLLBACK;');
    return { delta, before, after };
  } finally { await db.close(); }
}

if(require.main===module){
 const args=process.argv.slice(2);
 assert.equal(args.length,2);assert.equal(args[0],'--output');assert.ok(path.isAbsolute(args[1]));
 derive().then(({delta})=>{
  const bytes=JSON.stringify(delta,null,2)+'\n';
  fs.mkdirSync(path.dirname(args[1]),{recursive:true});fs.writeFileSync(args[1],bytes,{mode:0o600});
  console.log(JSON.stringify({status:delta.status,sourceSha:delta.sourceSha,sha256:sha(bytes),
   changedFunctions:delta.functions.length,relations:delta.relations.length,
   sections:Object.fromEntries(Object.entries(delta.sections).map(([k,v])=>[k,v.length])),nativeQualification:false}));
 }).catch(error=>{console.error(error.stack||error.message);process.exitCode=1;});
}
module.exports={derive};
