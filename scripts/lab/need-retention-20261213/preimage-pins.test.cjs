'use strict';

const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { database, source } = require('./fixtures/database.cjs');
const { capture } = require('./fixtures/derive-catalog.cjs');
const md5 = value => crypto.createHash('md5').update(value, 'utf8').digest('hex');
let db, preimage, metadata, pinSQL;

before(async () => {
  preimage = JSON.parse(fs.readFileSync(path.join(__dirname, 'preimage.json'), 'utf8'));
  pinSQL = fs.readFileSync(path.join(__dirname, 'preflight.sql'), 'utf8').match(/DO \$pins\$[\s\S]*?END \$pins\$;/)[0];
  db = await database({ overlay: false });
  metadata = await capture(db);
});
after(async () => { if (db) await db.close(); });
beforeEach(async () => { await db.exec('BEGIN'); });
afterEach(async () => { await db.exec('ROLLBACK'); });

test('all 38 changed and preserved preimage bodies plus full metadata equal the exact qualified771 bytes and satisfy real SQL pins', async () => {
  const input = source();
  assert.equal(preimage.functions.length, 38);
  for (const row of preimage.functions) {
    const key = `${row.schema}.${row.name}`;
    const definitions = input.functions.filter(s => s.startsWith(`CREATE OR REPLACE FUNCTION ${key}(`));
    assert.equal(definitions.length, 1, key);
    const exact = definitions[0].slice(0, -1) + '\n';
    assert.equal(row.definition, exact, `${key}: exact body line endings and definition`);
    const body = exact.match(/AS \$function\$([\s\S]*?)\$function\$/)[1];
    assert.equal(row.body_md5, md5(body), key);
    assert.equal(row.body_chars, [...body].length, key);
    const actual = metadata.function_inventory.find(r => r.schema === row.schema && r.name === row.name && r.identity_arguments === row.identity_arguments);
    const expectedMetadata = { ...row };
    delete expectedMetadata.definition;
    delete expectedMetadata.preimage_source; // Historical provenance annotation, not a pg_proc attribute.
    assert.deepEqual(actual, expectedMetadata, `${key}: complete metadata including ACL/settings/arguments/access`);
    assert.equal(actual.pinned_definition_md5, md5(exact));
  }
  await db.exec(pinSQL);
});

test('normalizing the real preserved helper CRLF bytes is rejected by the unchanged source-drift guard', async () => {
  const row = preimage.functions.find(r => r.schema === 'private' && r.name === 'ai_location_turn_document');
  assert.equal(row.definition.split('\r\n').length - 1, 7);
  assert.equal(row.body_md5, 'b6c73a1b905df8925ff476c26a163847');
  const normalized = row.definition.replace(/\r\n/g, '\n');
  assert.equal(md5(normalized.match(/AS \$function\$([\s\S]*?)\$function\$/)[1]), 'b44879ba8b37cc6308a8d8be45ee5e51');
  await db.exec(normalized);
  await assert.rejects(db.exec(pinSQL), error => error.code === 'P0001'
    && error.message === 'NEED_RETENTION_SOURCE_DRIFT'
    && error.detail === 'private.ai_location_turn_document(uuid,uuid,uuid)');
});
