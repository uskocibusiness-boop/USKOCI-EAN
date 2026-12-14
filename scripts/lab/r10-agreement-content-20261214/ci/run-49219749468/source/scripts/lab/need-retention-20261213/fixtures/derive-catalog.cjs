'use strict';

// Derives a bounded PG17 expectation from executing the reviewed source in
// PGlite/PG18. It is never a native qualification. Every existing selected
// object is first checked against the qualified native771 provenance. PG18
// NOT NULL constraint rows are excluded; nullability stays in column metadata.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { database, applyCandidate, candidateSources, statements, baselineSha256, sha256 } = require('./database.cjs');
const { canonical, digest, identity, validateDelta } = require('./catalog-projector.cjs');
const root = path.resolve(__dirname, '../../../..');
const directory = path.resolve(__dirname, '..');
const APP = new Set(['public', 'private', 'rls_private']);
const SECTIONS = ['constraints', 'indexes', 'policies', 'triggers'];
const clone = value => JSON.parse(JSON.stringify(value));
const same = (a, b) => canonical(a) === canonical(b);
const index = (section, rows) => new Map(rows.map(row => [identity(section, row), row]));

async function capture(db) {
  const text = fs.readFileSync(path.join(root, 'scripts/bootstrap/capture-metadata.sql'), 'utf8');
  const query = statements(text).find(s => s.startsWith('WITH app_namespaces'));
  assert.ok(query);
  return (await db.query(query)).rows[0].r01_bootstrap_metadata;
}

async function derive() {
  const input = candidateSources();
  const baselineRoot = process.env.USKOCI_RETENTION_BASELINE_ROOT || root;
  const provenanceBytes = fs.readFileSync(path.join(baselineRoot,
    'scripts/lab/fresh-install-20261211/ci/run-49140327354/candidate-object-provenance.json'));
  const provenance = JSON.parse(provenanceBytes);
  assert.equal(provenance.sql_sha256, baselineSha256);
  const reference = JSON.parse(fs.readFileSync(path.join(__dirname, 'qualified-relation-preimages.json')));
  assert.equal(reference.qualifiedApplicationSha256, baselineSha256);
  assert.equal(reference.qualifiedProvenanceSha256, sha256(provenanceBytes));
  const qualified = Object.fromEntries(Object.entries(provenance.sections).map(([section, data]) => [section,
    new Map(data.objects.map(row => [row.identity, row.sha256]))]));
  const proof = (section, row) => {
    const key = identity(section, row), expected = qualified[section].get(key);
    assert.match(expected || '', /^[0-9a-f]{64}$/, `qualified identity missing ${key}`);
    assert.equal(digest(row), expected, `qualified preimage metadata mismatch ${key}`);
    return expected;
  };
  const db = await database({ overlay: false });
  try {
    const before = await capture(db);
    // Check ALL application routine metadata, including definition MD5, ACLs,
    // settings and role access before any successor definition is installed.
    for (const row of before.catalog_sections.function_inventory.filter(x => APP.has(x.schema))) proof('function_inventory', row);
    await applyCandidate(db, input);
    const after = await capture(db);
    assert.equal(candidateSources().manifestSha256, input.manifestSha256, 'source remained stable during derivation');
    const delta = {
      formatVersion: 1, status: 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF',
      retentionManifestSha256: input.manifestSha256, qualifiedApplicationSha256: baselineSha256,
      qualifiedProvenanceSha256: sha256(provenanceBytes),
      beforeFunctionCount: input.manifest.beforeFunctionCount, afterFunctionCount: input.manifest.afterFunctionCount,
      beforeRelationCount: input.manifest.beforeRelationCount, afterRelationCount: input.manifest.afterRelationCount,
      derivation: { engine: `PGlite PostgreSQL ${before.server_version}`, all771RoutinePreimagesVerified: true,
        pg18NotNullConstraintRowsExcluded: true, spatialPlaceholdersProjected: false,
        note: 'Expected catalog only. Native after-COMMIT comparison and behavioral qualification remain required.' },
      functions: [], relations: [], sections: {}, addedNeedsColumnSelect: [],
    };
    const priorFunctions = index('function_inventory', before.catalog_sections.function_inventory);
    const nextFunctions = index('function_inventory', after.catalog_sections.function_inventory);
    const priorDefinitions = index('function_definitions', before.function_definitions);
    const nextDefinitions = index('function_definitions', after.function_definitions);
    const declared = [...input.manifest.changed, ...input.manifest.added];
    const expectedNames = new Set(declared.map(d => d.signature.split('(')[0]));
    assert.equal(expectedNames.size, declared.length, 'reviewed routines have unique names, no hidden overload');
    for (const [key, next] of nextFunctions) {
      const prior = priorFunctions.get(key) || null;
      if (same(prior, next)) continue;
      const declaration = declared.find(d => d.signature.split('(')[0] === `${next.schema}.${next.name}`);
      assert.ok(declaration, `undeclared routine change ${key}`);
      assert.equal(next.body_md5, declaration.afterBodyMd5 || declaration.bodyMd5);
      assert.equal(next.owner, declaration.owner); assert.equal(next.acl, declaration.acl);
      delta.functions.push({ identity: key, signature: declaration.signature,
        beforeSha256: prior ? proof('function_inventory', prior) : null,
        before: prior, after: next, beforeDefinition: prior ? priorDefinitions.get(key) : null,
        afterDefinition: nextDefinitions.get(key) });
    }
    assert.equal(delta.functions.length, declared.length, 'exact declared routine footprint');
    assert.ok([...priorFunctions.keys()].every(k => nextFunctions.has(k)), 'no routine removal');
    const priorRelations = index('application_relations', before.catalog_sections.application_relations);
    for (const next of after.catalog_sections.application_relations) {
      const key = identity('application_relations', next), prior = priorRelations.get(key);
      if (prior && same(prior, next)) continue;
      if (!prior) { delta.relations.push({ identity: key, beforeSha256: null, after: next }); continue; }
      const native = reference.relations.find(r => identity('application_relations', r) === key);
      assert.ok(native, `undeclared existing relation delta ${key}`);
      const comparable = clone(prior);
      if (key === 'public.needs') {
        const i = comparable.columns.findIndex(c => c.name === 'approx_geog');
        assert.equal(comparable.columns[i].type, 'extensions.geography', 'documented PGlite GIS placeholder');
        // This column is unchanged by the package. Preserve its exact native
        // preimage and compare every other before-property without adaptation.
        comparable.columns[i] = clone(native.columns.find(c => c.name === 'approx_geog'));
      }
      assert.deepEqual(comparable, native, `full selected relation preimage ${key}`);
      const properties = Object.keys(prior).filter(k => k !== 'columns' && !same(prior[k], next[k]))
        .map(name => ({ name, before: prior[name], after: next[name] }));
      const priorColumns = new Map(prior.columns.map(c => [c.name, c]));
      const columns = next.columns.filter(c => !same(priorColumns.get(c.name) || null, c))
        .map(c => ({ name: c.name, before: priorColumns.get(c.name) || null, after: c }));
      assert.ok(prior.columns.every(c => next.columns.some(n => n.name === c.name)), 'no existing column removed');
      delta.relations.push({ identity: key, beforeSha256: proof('application_relations', native), properties, columns });
    }
    for (const section of SECTIONS) {
      const prior = index(section, before.catalog_sections[section].filter(r => r.kind !== 'n'));
      const next = index(section, after.catalog_sections[section].filter(r => r.kind !== 'n'));
      const keys = [...new Set([...prior.keys(), ...next.keys()])].sort();
      delta.sections[section] = keys.filter(key => !same(prior.get(key) || null, next.get(key) || null)).map(key => {
        const old = prior.get(key) || null;
        return { identity: key, beforeSha256: old ? proof(section, old) : null, before: old, after: next.get(key) || null };
      });
    }
    delta.addedNeedsColumnSelect = after.needs_column_select.filter(r => !before.needs_column_select.some(b => b.role === r.role && b.column === r.column));
    const existingAccess = after.needs_column_select.filter(r => before.needs_column_select.some(b => b.role === r.role && b.column === r.column));
    assert.deepEqual(existingAccess, before.needs_column_select, 'no existing column access widened');
    validateDelta(delta);
    return { delta, before, after };
  } finally { await db.close(); }
}

if (require.main === module) derive().then(({ delta }) => {
  const bytes = JSON.stringify(delta, null, 2) + '\n';
  const destination = path.join(directory, 'expected-catalog-delta.json');
  if (process.argv.includes('--check')) assert.equal(fs.readFileSync(destination, 'utf8'), bytes, 'derived delta reproducibility');
  else fs.writeFileSync(destination, bytes);
  console.log(JSON.stringify({ status: delta.status, manifestSha256: delta.retentionManifestSha256,
    sha256: sha256(bytes), functions: delta.functions.length, relations: delta.relations.length,
    sections: Object.fromEntries(Object.entries(delta.sections).map(([k, v]) => [k, v.length])) }));
}).catch(error => { console.error(error.message); process.exitCode = 1; });

module.exports = { derive, capture };
