'use strict';

// Pure reviewed catalog projection. No database, filesystem or network access.
// The caller pins delta.retentionManifestSha256 against its verified manifest
// before applying SQL. Observational capture fields are preserved; the native
// harness uses its existing normalize_capture to remove only those fields.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const APP = new Set(['public', 'private', 'rls_private']);
const TABLES = new Set(['public.needs', 'private.retention_jobs', 'private.retention_scan_cursors']);
const SECTIONS = ['constraints', 'indexes', 'policies', 'triggers'];
const clone = value => JSON.parse(JSON.stringify(value));
const canonical = value => {
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  if (value && typeof value === 'object') return `{${Object.keys(value).sort().map(k => `${JSON.stringify(k)}:${canonical(value[k])}`).join(',')}}`;
  assert.ok(value === null || ['string', 'number', 'boolean'].includes(typeof value), 'canonical JSON value');
  assert.ok(typeof value !== 'number' || Number.isFinite(value), 'finite JSON value');
  return JSON.stringify(value);
};
const digest = value => crypto.createHash('sha256').update(canonical(value)).digest('hex');
const identity = (section, row) => section === 'function_inventory' || section === 'function_definitions'
  ? `${row.schema}.${row.name}(${row.identity_arguments})`
  : SECTIONS.includes(section) ? `${row.schema}.${row.relation}.${row.name}` : `${row.schema}.${row.name}`;
const compare = (a, b) => a < b ? -1 : a > b ? 1 : 0;
const sorted = (section, rows) => rows.sort((a, b) => compare(identity(section, a), identity(section, b)));

function unique(rows, section) {
  const map = new Map(rows.map(row => [identity(section, row), row]));
  assert.equal(map.size, rows.length, `duplicate ${section} identity`);
  return map;
}

function validateDelta(delta) {
  assert.equal(delta.formatVersion, 1, 'O10 delta format');
  assert.equal(delta.status, 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF');
  assert.equal(delta.qualifiedApplicationSha256, 'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a');
  for (const key of ['retentionManifestSha256', 'qualifiedProvenanceSha256']) assert.match(delta[key], /^[0-9a-f]{64}$/);
  assert.equal(delta.beforeFunctionCount, 771);
  assert.equal(delta.beforeRelationCount, 169);
  assert.equal(delta.afterRelationCount, 170);
  assert.deepEqual(Object.keys(delta.sections).sort(), [...SECTIONS].sort());
  assert.equal(delta.afterFunctionCount, delta.beforeFunctionCount + delta.functions.filter(x => x.before === null).length);
  const seen = new Set();
  for (const change of delta.functions) {
    assert.ok(!seen.has(change.identity), 'duplicate routine change'); seen.add(change.identity);
    assert.equal(identity('function_inventory', change.after), change.identity);
    assert.equal(identity('function_definitions', change.afterDefinition), change.identity);
    assert.ok(APP.has(change.after.schema), 'only application routines');
    assert.equal(change.after.owner, 'postgres');
    assert.equal(crypto.createHash('md5').update(change.afterDefinition.definition).digest('hex'), change.after.pinned_definition_md5);
    if (change.before !== null) {
      assert.equal(identity('function_inventory', change.before), change.identity);
      assert.equal(digest(change.before), change.beforeSha256, 'qualified routine preimage hash');
      assert.equal(identity('function_definitions', change.beforeDefinition), change.identity);
      assert.equal(crypto.createHash('md5').update(change.beforeDefinition.definition).digest('hex'), change.before.pinned_definition_md5);
    } else assert.equal(change.beforeDefinition, null);
  }
  const relations = new Set();
  for (const change of delta.relations) {
    assert.ok(!relations.has(change.identity), 'duplicate relation change'); relations.add(change.identity);
    if (change.beforeSha256 === null) {
      assert.equal(change.identity, 'private.retention_storage_actions', 'only declared new relation');
      assert.equal(identity('application_relations', change.after), change.identity);
    } else {
      assert.ok(TABLES.has(change.identity), 'only three reviewed existing relations');
      assert.match(change.beforeSha256, /^[0-9a-f]{64}$/);
      for (const property of change.properties) {
        assert.ok(['attribute_count', 'acl', 'dropped_column_positions'].includes(property.name), 'reviewed relation property only');
      }
      for (const column of change.columns) {
        assert.ok(column.after && column.after.type !== 'extensions.geography' && column.after.type !== 'extensions.geometry');
        assert.equal(column.after.name, column.name);
        if (column.before !== null) {
          assert.equal(change.identity, 'private.retention_jobs');
          assert.equal(column.name, 'conversation_id');
          assert.deepEqual({ ...column.after, not_null: column.before.not_null }, column.before, 'only reviewed nullability change');
          assert.equal(column.before.not_null, true); assert.equal(column.after.not_null, false);
        } else {
          const allowed = {
            'public.needs': ['retention_terminal_at', 'retention_terminal_clock_source', 'retention_location_erased_at', 'retention_content_erased_at'],
            'private.retention_jobs': ['need_id', 'phase', 'source_scope', 'mutation_certificate'],
            'private.retention_scan_cursors': ['next_dataset'],
          };
          assert.ok(allowed[change.identity].includes(column.name), 'reviewed added column');
        }
      }
    }
  }
  assert.deepEqual([...relations].sort(), [...TABLES, 'private.retention_storage_actions'].sort());
  for (const section of SECTIONS) {
    const keys = new Set();
    for (const change of delta.sections[section]) {
      assert.ok(!keys.has(change.identity), 'duplicate section change'); keys.add(change.identity);
      for (const row of [change.before, change.after].filter(Boolean)) {
        assert.equal(identity(section, row), change.identity);
        assert.ok(APP.has(row.schema) || (section === 'triggers' && row.schema === 'storage' && row.relation === 'objects'), 'reviewed metadata scope');
        assert.notEqual(row.kind, 'n', 'PG18-only NOT NULL catalog rows are not PG17 metadata');
      }
      if (change.before) assert.equal(digest(change.before), change.beforeSha256, 'qualified section preimage hash');
    }
  }
}

function replaceRows(rows, section, changes) {
  const map = unique(rows, section);
  for (const change of changes) {
    const old = map.get(change.identity);
    if (change.before === null) assert.equal(old, undefined, `new ${change.identity} already exists`);
    else assert.deepEqual(old, change.before, `preimage mismatch ${change.identity}`);
    if (change.after === null) map.delete(change.identity);
    else map.set(change.identity, clone(change.after));
  }
  return sorted(section, [...map.values()]);
}

function projectExpectedCapture(native771Capture, delta) {
  validateDelta(delta);
  const out = clone(native771Capture);
  const catalog = out.catalog_sections;
  assert.equal(catalog.function_inventory.filter(x => APP.has(x.schema)).length, delta.beforeFunctionCount, 'native771 routine count');
  assert.equal(catalog.application_relations.length, delta.beforeRelationCount, 'native771 relation count');
  assert.deepEqual(out.function_inventory, catalog.function_inventory, 'native inventory aliases agree');
  const functions = delta.functions.map(({ identity: key, before, after }) => ({ identity: key, before, after }));
  catalog.function_inventory = replaceRows(catalog.function_inventory, 'function_inventory', functions);
  out.function_inventory = clone(catalog.function_inventory);
  out.function_definitions = replaceRows(out.function_definitions, 'function_definitions', delta.functions.map(c => ({
    identity: c.identity, before: c.beforeDefinition, after: c.afterDefinition,
  })));
  const relations = unique(catalog.application_relations, 'application_relations');
  for (const change of delta.relations) {
    const old = relations.get(change.identity);
    if (change.beforeSha256 === null) {
      assert.equal(old, undefined, `new relation ${change.identity} exists`);
      relations.set(change.identity, clone(change.after));
      continue;
    }
    assert.equal(digest(old), change.beforeSha256, `qualified relation preimage mismatch ${change.identity}`);
    for (const property of change.properties) {
      assert.deepEqual(old[property.name], property.before, `relation property ${property.name}`);
      old[property.name] = clone(property.after);
    }
    const columns = new Map(old.columns.map(c => [c.name, c]));
    for (const column of change.columns) {
      if (column.before === null) assert.equal(columns.has(column.name), false, `new column ${column.name} exists`);
      else assert.deepEqual(columns.get(column.name), column.before, `column preimage ${column.name}`);
      columns.set(column.name, clone(column.after));
    }
    old.columns = [...columns.values()].sort((a, b) => a.position - b.position);
    assert.equal(new Set(old.columns.map(c => c.position)).size, old.columns.length, 'unique attribute positions');
  }
  catalog.application_relations = sorted('application_relations', [...relations.values()]);
  for (const section of SECTIONS) catalog[section] = replaceRows(catalog[section], section, delta.sections[section]);
  assert.deepEqual(out.needs_relation, native771Capture.catalog_sections.application_relations.find(r => identity('application_relations', r) === 'public.needs'));
  out.needs_relation = clone(relations.get('public.needs'));
  out.needs_policies = catalog.policies.filter(r => r.schema === 'public' && r.relation === 'needs').map(clone);
  const access = new Map(out.needs_column_select.map(r => [`${r.role}.${r.column}`, r]));
  for (const row of delta.addedNeedsColumnSelect) {
    assert.ok(delta.relations.find(r => r.identity === 'public.needs').columns.some(c => c.before === null && c.name === row.column));
    const key = `${row.role}.${row.column}`;
    assert.equal(access.has(key), false, 'column privilege preimage'); access.set(key, clone(row));
  }
  const position = new Map(out.needs_relation.columns.map(c => [c.name, c.position]));
  out.needs_column_select = [...access.values()].sort((a, b) => compare(a.role, b.role) || position.get(a.column) - position.get(b.column));
  assert.equal(catalog.application_relations.length, delta.afterRelationCount);
  assert.equal(catalog.function_inventory.filter(x => APP.has(x.schema)).length, delta.afterFunctionCount);
  return out;
}

function manualRollbackExpectedCapture(native771Capture, delta) {
  // Validate all source/preimage checks before predicting the physical holes
  // left by real ALTER TABLE DROP COLUMN. Savepoint rollback is exact baseline.
  projectExpectedCapture(native771Capture, delta);
  const out = clone(native771Capture);
  for (const change of delta.relations.filter(r => r.beforeSha256 !== null)) {
    const row = out.catalog_sections.application_relations.find(r => identity('application_relations', r) === change.identity);
    const added = change.columns.filter(c => c.before === null).map(c => c.after.position);
    assert.ok(added.every(p => !row.dropped_column_positions.includes(p)));
    row.dropped_column_positions = [...row.dropped_column_positions, ...added].sort((a, b) => a - b);
    if (Object.hasOwn(row, 'attribute_count')) row.attribute_count += added.length;
  }
  out.needs_relation = clone(out.catalog_sections.application_relations.find(r => identity('application_relations', r) === 'public.needs'));
  return out;
}

module.exports = { projectExpectedCapture, manualRollbackExpectedCapture, validateDelta, canonical, digest, identity };
