'use strict';
// The caller first admits the package manifest and its exact input files.
// This pure projection preserves every unmodified capture field. It never
// turns a projected successor into observed LAB or native evidence.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { canonical, identity } = require('../need-retention-20261213/fixtures/catalog-projector.cjs');
const APP = new Set(['public', 'private', 'rls_private']);
const QUALIFIED = '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68';
const AI = '13129d3af1bc86f334d88439a652c9050df0f7a6894d225ec50d50bef873fd25';
const CONSENT = '4a75ae95e715089a239b6be6e5e96eb3ca328e765440c99ed65d7c95668ec6c7';
const CHANGED = new Set(['private.guard_retention_ai_child', 'private.retention_ai_candidate',
  'private.retention_ai_source_ready', 'private.retention_execution_binding', 'private.retention_maintenance',
  'public.rpc_get_retention_execution_status', 'public.rpc_accept_legal_bundle',
  'private.closure_source_digest_v5', 'private.closure_erasure_program_digest_v5']);
const ADDED = new Set(['private.retention_legal_consent_binding', 'private.retention_legal_consent_maintenance']);
const clone = x => JSON.parse(JSON.stringify(x));
const md5 = x => crypto.createHash('md5').update(x).digest('hex');
const cmp = (a, b) => a < b ? -1 : a > b ? 1 : 0;
const sort = (section, rows) => rows.sort((a, b) => cmp(identity(section, a), identity(section, b)));
const index = (section, rows) => {
  const out = new Map(rows.map(row => [identity(section, row), row]));
  assert.equal(out.size, rows.length, 'unique ' + section);
  return out;
};

function projectExpectedCapture(installed795, preimage, delta) {
  for (const source of [preimage, delta]) {
    assert.equal(source.applicationSha256, QUALIFIED);
    assert.equal(source.aiManifestSha256, AI);
    assert.equal(source.consentComponentSha256, CONSENT);
  }
  assert.equal(preimage.scope, 'EXACT_QUALIFIED795_NATIVE_PREIMAGE');
  assert.equal(delta.scope, 'DERIVED_EXPECTATION_MATCHED_TO_NATIVE795_NOT_NATIVE_SUCCESSOR_PROOF');
  assert.equal(delta.beforeFunctions, 795);assert.equal(delta.afterFunctions, 797);assert.equal(delta.relations, 170);
  assert.equal(delta.functions.length, 11);
  const out = clone(installed795), catalog = out.catalog_sections;
  assert.deepEqual(out.function_inventory, catalog.function_inventory, 'capture inventory aliases');
  assert.equal(catalog.application_relations.length, 170);
  const actual = catalog.function_inventory.filter(r => APP.has(r.schema));
  assert.equal(actual.length, 795);assert.equal(preimage.functions.length, 795);
  assert.deepEqual(sort('function_inventory', actual), sort('function_inventory', clone(preimage.functions)), 'all795 exact metadata');
  const metadata = index('function_inventory', catalog.function_inventory);
  const definitions = index('function_definitions', out.function_definitions);
  for (const row of actual) {
    const definition = definitions.get(identity('function_inventory', row));
    assert.ok(definition, 'full baseline definition exists');
    assert.equal(md5(definition.definition), row.pinned_definition_md5, 'full baseline definition pin');
  }
  const selected = new Set(preimage.relations.map(r => r.schema + '.' + r.name));
  assert.equal(selected.size, 17);
  assert.deepEqual(sort('application_relations', catalog.application_relations.filter(r => selected.has(r.schema + '.' + r.name))),
    sort('application_relations', clone(preimage.relations)), 'selected full relational preimage');
  for (const section of ['constraints', 'indexes', 'policies', 'triggers']) {
    assert.deepEqual(sort(section, catalog[section].filter(r => selected.has(r.schema + '.' + r.relation) && !(section === 'constraints' && r.kind === 'n'))),
      sort(section, clone(preimage.sections[section])), 'selected ' + section + ' preimage');
  }
  const changed = new Set(), added = new Set();
  for (const item of delta.functions) {
    const name = item.after.schema + '.' + item.after.name;
    assert.equal(identity('function_inventory', item.after), item.identity);
    assert.equal(identity('function_definitions', item.afterDefinition), item.identity);
    assert.equal(md5(item.afterDefinition.definition), item.after.pinned_definition_md5);
    assert.equal(item.after.owner, 'postgres');
    if (item.before === null) {
      assert.ok(ADDED.has(name) && !added.has(name), 'only two exact new helpers');added.add(name);
      assert.equal(metadata.has(item.identity), false);assert.equal(definitions.has(item.identity), false);
      assert.equal(item.beforeDefinition, null);assert.equal(item.after.acl, '{postgres=X/postgres}');
    } else {
      assert.ok(CHANGED.has(name) && !changed.has(name), 'only nine exact existing routines');changed.add(name);
      assert.deepEqual(metadata.get(item.identity), item.before, 'exact changed routine preimage');
      assert.deepEqual(definitions.get(item.identity), item.beforeDefinition, 'exact changed definition preimage');
      assert.equal(item.after.acl, item.before.acl, 'existing ACL retained');
    }
    metadata.set(item.identity, clone(item.after));definitions.set(item.identity, clone(item.afterDefinition));
  }
  assert.deepEqual(changed, CHANGED);assert.deepEqual(added, ADDED);
  catalog.function_inventory = sort('function_inventory', [...metadata.values()]);
  out.function_inventory = clone(catalog.function_inventory);
  out.function_definitions = sort('function_definitions', [...definitions.values()]);
  assert.equal(catalog.function_inventory.filter(r => APP.has(r.schema)).length, 797);
  return out;
}

module.exports = { projectExpectedCapture, canonical };
