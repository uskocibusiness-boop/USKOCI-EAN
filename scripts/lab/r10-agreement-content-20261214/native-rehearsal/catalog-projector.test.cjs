'use strict';
const { before, test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { derive } = require('./derive-catalog.cjs');
const { sourceInputs, sha } = require('./source-inputs.cjs');
const { projectExpectedCapture, validateDelta } = require('./catalog-projector.cjs');
const clone = value => JSON.parse(JSON.stringify(value));
const normalize = value => {
  const out = clone(value);
  for (const key of ['captured_at', 'transaction_read_only', 'normalized_sections']) delete out[key];
  // These rows do not exist in PG17. Column nullability stays fully compared.
  out.catalog_sections.constraints = out.catalog_sections.constraints.filter(r => r.kind !== 'n');
  return out;
};
let input, derived, delta;
before(async () => {
  input = sourceInputs();
  const bytes = fs.readFileSync(path.join(__dirname, 'expected-catalog-delta.json'));
  assert.equal(sha(bytes), '202e31aa699bbf062b64757e3c68838e6732e2a9644a8dec554c2d1200752783');
  delta = JSON.parse(bytes);
  derived = await derive();
  assert.equal(JSON.stringify(derived.delta, null, 2) + '\n', bytes.toString('utf8'), 'exact source-derived delta reproducibility');
});

test('reviewed delta projects the complete separately captured successor', () => {
  const expected = projectExpectedCapture(normalize(derived.before), delta, input.review, input.provenance);
  assert.deepEqual(expected, normalize(derived.after));
  assert.equal(expected.catalog_sections.function_inventory.filter(r => ['public', 'private', 'rls_private'].includes(r.schema)).length, 812);
  assert.equal(expected.catalog_sections.application_relations.length, 170);
});

test('an unrelated native preimage ACL change fails before projection', () => {
  const drift = normalize(derived.before);
  const changed = new Set(delta.functions.map(row => row.identity));
  const row = drift.catalog_sections.function_inventory.find(r => ['public', 'private', 'rls_private'].includes(r.schema)
    && !changed.has(`${r.schema}.${r.name}(${r.identity_arguments})`));
  row.acl = '{postgres=X/postgres,anon=X/postgres}';
  drift.function_inventory = clone(drift.catalog_sections.function_inventory);
  assert.throws(() => projectExpectedCapture(drift, delta, input.review, input.provenance), /all797 metadata preimage/);
});

test('relation and constraint preimages cannot be replaced by observations', () => {
  const changed = clone(delta);
  changed.relations[0].before.columns[0].not_null = !changed.relations[0].before.columns[0].not_null;
  assert.throws(() => projectExpectedCapture(normalize(derived.before), changed, input.review, input.provenance));
  const missing = clone(delta); missing.sections.constraints.pop();
  assert.throws(() => validateDelta(missing, input.review), /exact constraints delta/);
});

test('helper ACL and exact reviewed definition digest remain enforced', () => {
  const acl = clone(delta); acl.functions.find(row => row.before === null).after.acl = '{postgres=X/postgres,service_role=X/postgres}';
  assert.throws(() => validateDelta(acl, input.review), /new helpers remain private/);
  const body = clone(delta); body.functions[0].afterDefinition.definition += '\n-- drift';
  assert.throws(() => validateDelta(body, input.review));
});

test('missing or unexpected cancellation trigger and column changes fail closed', () => {
  const trigger = clone(delta); trigger.sections.triggers = [];
  assert.throws(() => validateDelta(trigger, input.review), /exact triggers delta/);
  const column = clone(delta);
  column.relations.find(r => r.identity === 'public.agreement_execution').after.columns.at(-1).name = 'unreviewed_clock';
  assert.throws(() => validateDelta(column, input.review));
});
