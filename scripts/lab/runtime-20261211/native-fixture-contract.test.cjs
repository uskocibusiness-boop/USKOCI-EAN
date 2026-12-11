'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

test('AI05 controlled turn witness satisfies every captured native NOT NULL and CHECK constraint', async () => {
  const schema = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixture-native-schema.json'), 'utf8'));
  const hint = schema.find(row => row.table === 'private.work_taxonomy_gemini_turn_hints_v1');
  const sessions = schema.find(row => row.table === 'private.worker_ai_sessions');
  const probe = fs.readFileSync(path.join(__dirname, 'behavioral-probe.sql'), 'utf8');
  const insert = probe.match(/INSERT INTO private\.work_taxonomy_gemini_turn_hints_v1[\s\S]*?;\n/)[0];
  const create = row => `CREATE TABLE ${row.table} (${row.columns.map(c =>
    `"${c.name}" ${c.type}${c.not_null ? ' NOT NULL' : ''}${c.default ? ` DEFAULT ${c.default}` : ''}`).join(',')},${row.constraints.map(c =>
    `CONSTRAINT "${c.name}" ${c.definition}`).join(',')});`;
  const db = new PGlite();
  try {
    await db.exec(`CREATE SCHEMA private; CREATE SCHEMA extensions;
      CREATE FUNCTION extensions.gen_random_uuid() RETURNS uuid LANGUAGE sql AS $$SELECT gen_random_uuid()$$;
      CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(md5($1)||md5($1),'hex')$$;
      CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT decode(md5($1)||md5($1),'hex')$$;
      CREATE FUNCTION private.taxonomy_catalog_snapshot_v2() RETURNS jsonb LANGUAGE sql STABLE AS $$
        SELECT jsonb_build_object('snapshot',jsonb_build_object('version',1),'catalogFingerprint',repeat('f',64))$$;`);
    await db.exec(create(hint));
    await db.exec(create(sessions));
    await db.exec(`INSERT INTO private.worker_ai_sessions(conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety)
      VALUES('00000000-0000-4000-8000-00000000a511','00000000-0000-4000-8000-00000000a501',gen_random_uuid(),gen_random_uuid(),repeat('a',64),'{"skills":["Tehničko crtanje"]}',1,'ALLOW');`);
    await db.exec(insert);
    const rows = (await db.query(`SELECT client_request_id IS NOT NULL AND turn_id IS NOT NULL AND attempt_id IS NOT NULL AS command_bound,
      source_fingerprint ~ '^[0-9a-f]{64}$' AS source_bound,
      catalog_resolution->>'inputDigest'=payload_digest AS input_bound,
      proposals->0->>'categoryId' AS category_id FROM private.work_taxonomy_gemini_turn_hints_v1`)).rows;
    assert.deepEqual(rows, [{ command_bound: true, source_bound: true, input_bound: true, category_id: 'a1300000-0000-4000-8000-000000000078' }]);
  } finally { await db.close(); }
});
