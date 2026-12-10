'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { verify } = require('./schema-snapshot.cjs');

const directory = path.resolve(__dirname, '../supabase/schema/current');
const manifestPath = path.join(directory, 'manifest.json');
const reviewedManifestSha256 = 'cc41787f3a58478a3c2467fcf2e92fb0fad28281f951729c2e30276ac4f164aa';
const reviewedRuntimeSha256 = 'c16a3a44f131ba281a61bfb0c3652187ee4f6013a5781c2d930c372cf90d0309';

test('WI-02 read-only DEV routine snapshot is complete and byte-exact', () => {
  const manifestBytes = fs.readFileSync(manifestPath);
  assert.equal(crypto.createHash('sha256').update(manifestBytes).digest('hex'), reviewedManifestSha256);
  const manifest = verify(directory);
  assert.equal(manifest.capturedCount, 784);
  assert.equal(new Set(manifest.entries.map(entry => entry.identity)).size, 784);
  assert.equal(manifest.entries.filter(entry => entry.schema === 'private').length, 417);
  assert.equal(manifest.entries.filter(entry => entry.schema === 'public').length, 367);
  assert.equal(manifest.entries.filter(entry => entry.kind === 'p').length, 2);
  assert.ok(manifest.entries.every(entry => Array.isArray(entry.acl) && entry.owner));
  const runtimeBytes = fs.readFileSync(path.join(directory, 'runtime-metadata.json'));
  assert.equal(crypto.createHash('sha256').update(runtimeBytes).digest('hex'), reviewedRuntimeSha256);
  const runtime = JSON.parse(runtimeBytes.toString('utf8'));
  assert.equal(runtime.triggers.length, 161);
  assert.equal(runtime.cronJobs.length, 5);
  assert.ok(runtime.triggers.every(trigger => trigger.definition && trigger.function_identity));
});
