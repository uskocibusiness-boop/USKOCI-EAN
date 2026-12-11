'use strict';

// Inventory of the current DEV routine snapshot's R10 inputs. This proves
// function coverage only; table, policy and catalog rows were not captured.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const dir = path.resolve(__dirname, '../supabase/schema/current');
const manifest = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
const runtime = JSON.parse(fs.readFileSync(path.join(dir, 'runtime-metadata.json'), 'utf8'));
const body = name => fs.readFileSync(path.join(dir, manifest.entries.find(row => row.name === name).file), 'utf8');
const signatures = segment => [...segment.matchAll(/'([^']+)'/g)].map(match => match[1]);
const type = value => value.trim().replace(/\btimestamptz\b/g, 'timestamp with time zone')
  .replace(/\b(?:public|private)\.(?=[a-z_]+(?:\[\])?$)/g, '').replace(/\s+/g, ' ');

function captured(signature) {
  const open = signature.indexOf('(');
  const name = signature.slice(0, open).replace(/^public\./, '');
  const args = signature.slice(open + 1, -1).split(',').map(type);
  if (args.length === 1 && args[0] === '') args.length = 0;
  return manifest.entries.some(row => {
    if (!row.identity.startsWith(`${name}(`) && !row.identity.startsWith(`public.${name}(`)) return false;
    const actual = row.identity.slice(row.identity.indexOf('(') + 1, -1).split(',').map(type);
    if (actual.length === 1 && actual[0] === '') actual.length = 0;
    return actual.length === args.length && actual.every((arg, index) =>
      arg === args[index] || arg.endsWith(` ${args[index]}`));
  });
}

test('current source digest has all 147 explicit signatures in the captured routine snapshot', () => {
  const source = body('closure_source_digest_v5');
  const list = source.match(/from unnest\(array\[([\s\S]*?)\]\) signature/);
  assert.ok(list);
  const required = signatures(list[1]);
  assert.equal(required.length, 147);
  assert.deepEqual(required.filter(signature => !captured(signature)), []);
});

test('current erasure digest has all 73 extra required signatures and captured trigger functions', () => {
  const erasure = body('closure_erasure_program_digest_v5');
  const list = erasure.match(/with extra_required as \(select signature,to_regprocedure\(signature\) oid from unnest\(array\[([\s\S]*?)\]::text\[\]\) signature\)/);
  assert.ok(list);
  const required = signatures(list[1]);
  assert.equal(required.length, 73);
  assert.deepEqual(required.filter(signature => !captured(signature)), []);
  assert.equal(runtime.triggers.length, 161);
  assert.deepEqual([...new Set(runtime.triggers.map(trigger => trigger.function_identity))]
    .filter(signature => !captured(signature)), []);
});

test('captured files do not contain the relation and policy inputs needed for a live R10 digest', () => {
  const schema = body('closure_schema_digest_v5_139');
  const erasure = body('closure_erasure_program_digest_v5');
  assert.match(schema, /pg_attribute/);
  assert.match(schema, /pg_constraint/);
  assert.match(erasure, /private\.closure_dataset_catalog_v5/);
  assert.match(erasure, /pg_policy/);
  assert.match(erasure, /storage\.objects/);
  assert.ok(manifest.entries.every(row => row.file.endsWith('.sql') && row.kind !== 'r'));
  assert.deepEqual(Object.keys(runtime).sort(), ['cronJobCount', 'cronJobs', 'format', 'project', 'source', 'triggerCount', 'triggers']);
});
