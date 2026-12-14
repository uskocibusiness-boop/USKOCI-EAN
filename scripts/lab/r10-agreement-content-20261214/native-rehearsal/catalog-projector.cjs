'use strict';
// Pure full-catalog projection. The reviewed delta is independently harvested
// from the six source files; the installed after-image is never an expectation.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { canonical, digest, identity } = require('../../need-retention-20261213/fixtures/catalog-projector.cjs');
const { REVIEW_SHA, SQL_SHA, PROVENANCE_SHA } = require('./source-inputs.cjs');
const APP = new Set(['public', 'private', 'rls_private']);
const SECTIONS = ['constraints', 'indexes', 'policies', 'triggers'];
const COLUMNS = {
  'private.retention_jobs': ['agreement_id', 'group_id'],
  'public.agreement_execution': ['cancelled_at', 'cancelled_at_source'],
};
const EXPECTED_SECTIONS = {
  constraints: [
    'private.retention_jobs.retention_jobs_account_agreement_key',
    'private.retention_jobs.retention_jobs_account_group_key',
    'private.retention_jobs.retention_jobs_attempt_number_check',
    'private.retention_jobs.retention_jobs_dataset_check',
    'private.retention_jobs.retention_jobs_mutation_certificate_check',
    'private.retention_jobs.retention_jobs_subject_check',
    'private.retention_storage_actions.retention_storage_actions_bucket_check',
    'public.agreement_execution.agreement_execution_cancelled_clock_check',
  ],
  indexes: [
    'private.retention_jobs.retention_jobs_account_agreement_key',
    'private.retention_jobs.retention_jobs_account_group_key',
    'public.agreement_execution.agreement_execution_retention_completed_idx',
  ],
  policies: [],
  triggers: ['public.agreement_execution.agreement_execution_cancelled_clock_v1'],
};
const clone = value => JSON.parse(JSON.stringify(value));
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const compare = (a, b) => a < b ? -1 : a > b ? 1 : 0;
const sort = (section, rows) => rows.sort((a, b) => compare(identity(section, a), identity(section, b)));
const index = (section, rows) => {
  const out = new Map(rows.map(row => [identity(section, row), row]));
  assert.equal(out.size, rows.length, 'unique ' + section); return out;
};

function validateDelta(delta, review) {
  assert.equal(delta.schemaVersion, 'USKOCI_AGREEMENT_CONTENT_CATALOG_DELTA_V1');
  assert.equal(delta.status, 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF');
  assert.equal(delta.reviewSha256, REVIEW_SHA);
  assert.equal(delta.qualifiedApplicationSha256, SQL_SHA);
  assert.equal(delta.qualifiedProvenanceSha256, PROVENANCE_SHA);
  assert.deepEqual(delta.counts, { beforeFunctions: 797, afterFunctions: 812, relations: 170, tables: 160 });
  const changed = new Set(review.modifiedFunctions), added = new Set(review.newSignatures.map(s => s.split('(')[0]));
  const seenChanged = new Set(), seenAdded = new Set(), seen = new Set();
  assert.equal(delta.functions.length, 42);
  for (const item of delta.functions) {
    assert.ok(!seen.has(item.identity), 'unique function delta'); seen.add(item.identity);
    assert.equal(identity('function_inventory', item.after), item.identity);
    assert.equal(identity('function_definitions', item.afterDefinition), item.identity);
    assert.equal(md5(item.afterDefinition.definition), item.after.pinned_definition_md5);
    assert.equal(item.after.owner, 'postgres');
    const name = item.after.schema + '.' + item.after.name;
    if (item.before === null) {
      assert.ok(added.has(name) && !seenAdded.has(name), 'only exact15 new routines'); seenAdded.add(name);
      assert.equal(item.beforeDefinition, null); assert.equal(item.beforeSha256, null);
      assert.equal(item.after.acl, '{postgres=X/postgres}', 'new helpers remain private');
    } else {
      assert.ok(changed.has(name) && !seenChanged.has(name), 'only exact27 changed routines'); seenChanged.add(name);
      assert.equal(identity('function_inventory', item.before), item.identity);
      assert.equal(digest(item.before), item.beforeSha256);
      assert.equal(md5(item.beforeDefinition.definition), item.before.pinned_definition_md5);
      assert.equal(item.before.acl, item.after.acl, 'existing routine ACL retained');
    }
  }
  assert.deepEqual(seenChanged, changed); assert.deepEqual(seenAdded, added);
  assert.deepEqual(delta.relations.map(x => x.identity).sort(), Object.keys(COLUMNS).sort());
  for (const item of delta.relations) {
    assert.equal(identity('application_relations', item.before), item.identity);
    assert.equal(identity('application_relations', item.after), item.identity);
    assert.equal(digest(item.before), item.beforeSha256);
    const prior = new Map(item.before.columns.map(c => [c.name, c]));
    const newColumns = item.after.columns.filter(c => !prior.has(c.name));
    assert.deepEqual(newColumns.map(c => c.name).sort(), [...COLUMNS[item.identity]].sort());
    assert.deepEqual(item.after.columns.filter(c => prior.has(c.name)), item.before.columns, 'existing columns immutable');
    assert.equal(item.after.columns.length, item.before.columns.length + 2);
    assert.deepEqual({ ...item.after, columns: item.before.columns }, item.before,
      'only the four declared columns change relation metadata');
  }
  assert.deepEqual(Object.keys(delta.sections).sort(), [...SECTIONS].sort());
  for (const section of SECTIONS) {
    assert.deepEqual(delta.sections[section].map(c => c.identity).sort(), [...EXPECTED_SECTIONS[section]].sort(), 'exact ' + section + ' delta');
    for (const item of delta.sections[section]) {
      assert.ok(item.after, 'no declared metadata removal');
      assert.equal(identity(section, item.after), item.identity);
      assert.notEqual(item.after.kind, 'n', 'PG18-only not-null rows excluded');
      if (item.before) {
        assert.equal(identity(section, item.before), item.identity); assert.equal(digest(item.before), item.beforeSha256);
      } else assert.equal(item.beforeSha256, null);
    }
  }
  return delta;
}

function replaceRows(rows, section, changes) {
  const map = index(section, rows);
  for (const item of changes) {
    if (item.before === null) assert.equal(map.has(item.identity), false, 'new object must be absent: ' + item.identity);
    else assert.deepEqual(map.get(item.identity), item.before, 'exact preimage: ' + item.identity);
    map.set(item.identity, clone(item.after));
  }
  return sort(section, [...map.values()]);
}

function projectExpectedCapture(installed, delta, review, provenance) {
  validateDelta(delta, review);
  const out = clone(installed), catalog = out.catalog_sections;
  assert.deepEqual(out.function_inventory, catalog.function_inventory, 'capture aliases agree');
  assert.equal(catalog.application_relations.length, 170);
  const routines = catalog.function_inventory.filter(x => APP.has(x.schema));
  assert.equal(routines.length, 797);
  const pins = new Map(provenance.sections.function_inventory.objects.map(r => [r.identity, r.sha256]));
  assert.equal(pins.size, 797);
  const definitions = index('function_definitions', out.function_definitions);
  for (const row of routines) {
    const key = identity('function_inventory', row);
    assert.equal(digest(row), pins.get(key), 'all797 metadata preimage: ' + key);
    assert.equal(md5(definitions.get(key).definition), row.pinned_definition_md5, 'all797 definition preimage: ' + key);
  }
  for (const item of delta.functions) {
    if (item.before === null) assert.equal(definitions.has(item.identity), false);
    else assert.deepEqual(definitions.get(item.identity), item.beforeDefinition, 'full changed definition preimage');
    definitions.set(item.identity, clone(item.afterDefinition));
  }
  catalog.function_inventory = replaceRows(catalog.function_inventory, 'function_inventory', delta.functions);
  out.function_inventory = clone(catalog.function_inventory);
  out.function_definitions = sort('function_definitions', [...definitions.values()]);
  catalog.application_relations = replaceRows(catalog.application_relations, 'application_relations', delta.relations);
  for (const section of SECTIONS) catalog[section] = replaceRows(catalog[section], section, delta.sections[section]);
  assert.equal(catalog.function_inventory.filter(x => APP.has(x.schema)).length, 812);
  assert.equal(catalog.application_relations.length, 170);
  return out;
}

module.exports = { canonical, digest, identity, validateDelta, projectExpectedCapture, SECTIONS, EXPECTED_SECTIONS };
