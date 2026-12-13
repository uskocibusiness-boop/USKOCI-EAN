'use strict';

const { test, before } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { derive } = require('./fixtures/derive-catalog.cjs');
const { projectExpectedCapture, manualRollbackExpectedCapture, identity } = require('./fixtures/catalog-projector.cjs');
const clone = value => JSON.parse(JSON.stringify(value));
let delta, base, expected;

function comparablePGliteCapture(input, relationPreimages) {
  const result = clone(input);
  // This comparison qualifies the pure projection implementation, not native
  // PG17. Only the documented unchanged GIS column is supplied from its exact
  // native preimage. PG18 NOT NULL constraints do not exist in the PG17 capture.
  for (const section of ['constraints']) result.catalog_sections[section] = result.catalog_sections[section].filter(r => r.kind !== 'n');
  const native = relationPreimages.find(r => r.schema === 'public' && r.name === 'needs');
  const actual = result.catalog_sections.application_relations.find(r => r.schema === 'public' && r.name === 'needs');
  actual.columns[actual.columns.findIndex(c => c.name === 'approx_geog')] = clone(native.columns.find(c => c.name === 'approx_geog'));
  result.needs_relation = clone(actual);
  for (const key of ['captured_at', 'transaction_read_only', 'normalized_sections']) delete result[key];
  return result;
}

before(async () => {
  const output = await derive(); delta = output.delta;
  const relations = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixtures/qualified-relation-preimages.json'))).relations;
  base = comparablePGliteCapture(output.before, relations);
  expected = comparablePGliteCapture(output.after, relations);
});

test('reviewed pure projection equals full observed relational catalog delta without projecting spatial placeholders', () => {
  const prior = clone(base);
  assert.deepEqual(projectExpectedCapture(base, delta), expected);
  assert.deepEqual(base, prior, 'caller capture is immutable');
  assert.match(expected.needs_relation.columns.find(c => c.name === 'approx_geog').type, /geography\(Point,4326\)/);
  assert.equal(delta.derivation.all771RoutinePreimagesVerified, true);
});

test('wrong function body, ACL and qualified relation preimages reject before projection', () => {
  for (const field of ['body_md5', 'acl']) {
    const changed = clone(base), target = delta.functions.find(f => f.before);
    for (const rows of [changed.function_inventory, changed.catalog_sections.function_inventory]) {
      rows.find(r => identity('function_inventory', r) === target.identity)[field] = 'unreviewed';
    }
    assert.throws(() => projectExpectedCapture(changed, delta), /preimage mismatch/);
  }
  const changed = clone(base);
  changed.catalog_sections.application_relations.find(r => r.schema === 'private' && r.name === 'retention_jobs').force_rls = false;
  assert.throws(() => projectExpectedCapture(changed, delta), /qualified relation preimage mismatch/);
});

test('out-of-scope metadata, unknown columns and inconsistent after definitions reject', () => {
  const relation = clone(delta);
  relation.relations.find(r => r.identity === 'public.needs').properties.push({ name: 'rls', before: true, after: false });
  assert.throws(() => projectExpectedCapture(base, relation), /reviewed relation property/);
  const column = clone(delta);
  column.relations.find(r => r.identity === 'public.needs').columns[0].name = 'foreign_column';
  assert.throws(() => projectExpectedCapture(base, column));
  const body = clone(delta);
  body.functions[0].afterDefinition.definition += '\n-- unreviewed';
  assert.throws(() => projectExpectedCapture(base, body));
});

test('manual SQL rollback preserves only the exact added attribute holes and no logical successor fields', () => {
  const rollback = manualRollbackExpectedCapture(base, delta);
  let added = 0;
  for (const change of delta.relations.filter(r => r.beforeSha256)) {
    const before = base.catalog_sections.application_relations.find(r => identity('application_relations', r) === change.identity);
    const after = rollback.catalog_sections.application_relations.find(r => identity('application_relations', r) === change.identity);
    const positions = change.columns.filter(c => c.before === null).map(c => c.after.position);
    added += positions.length;
    assert.deepEqual(after.dropped_column_positions, [...before.dropped_column_positions, ...positions].sort((a, b) => a - b));
    assert.deepEqual({ ...after, dropped_column_positions: before.dropped_column_positions }, before);
  }
  assert.equal(added, 9);
  assert.deepEqual(rollback.function_definitions, base.function_definitions);
  assert.deepEqual(rollback.catalog_sections.constraints, base.catalog_sections.constraints);
  assert.deepEqual(rollback.needs_column_select, base.needs_column_select);
});

test('unmentioned native platform and catalog metadata is preserved without adopting successor observations', () => {
  const changed = clone(base);
  changed.database_name = 'owned_native_instance_marker';
  changed.catalog_sections.managed_relation_contract[0].nativeSentinel = 'preserve-exactly';
  const result = projectExpectedCapture(changed, delta);
  assert.equal(result.database_name, changed.database_name);
  assert.deepEqual(result.catalog_sections.managed_relation_contract, changed.catalog_sections.managed_relation_contract);
});
