'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.join(__dirname, '..');
const snapshot = path.join(root, 'supabase/schema/current');
const manifest = JSON.parse(fs.readFileSync(path.join(snapshot, 'manifest.json'), 'utf8'));
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const candidate = read('scripts/sql/taxonomy_legacy_capability_tier_retirement_20261211.candidate.sql');
const rollback = read('scripts/sql/taxonomy_legacy_capability_tier_retirement_20261211.rollback.sql');
const unfenced = sql => sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const targets = [
  ['taxonomy_capability_tier_v1', 'private.taxonomy_capability_tier_v1(uuid,integer,uuid)'],
  ['taxonomy_capability_tier_inherited_v1', 'private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)'],
].map(([name, signature]) => {
  const entry = manifest.entries.find(row => row.schema === 'private' && row.name === name);
  assert.ok(entry, name);
  return { name, signature, entry, definition: fs.readFileSync(path.join(snapshot, entry.file), 'utf8') };
});

async function state(db) {
  return Promise.all(targets.map(async ({ signature }) => {
    const result = await db.query(`SELECT md5(pg_get_functiondef(p.oid)) body_md5,
      p.proacl::text acl, p.proowner::regrole::text owner
      FROM pg_proc p WHERE p.oid=to_regprocedure($1)`, [signature]);
    return result.rows[0] ?? null;
  }));
}

async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private; CREATE ROLE anon; CREATE ROLE authenticated;
    CREATE ROLE service_role; SET check_function_bodies = off;
    CREATE FUNCTION private.data_export_policy_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql AS $$SELECT false$$;`);
  for (const target of targets) {
    await db.exec(`${target.definition};`);
    await db.exec(`REVOKE ALL ON FUNCTION ${target.signature} FROM PUBLIC, anon, authenticated, service_role, postgres;
      GRANT EXECUTE ON FUNCTION ${target.signature} TO postgres, service_role;`);
  }
  return db;
}

test('aggregate V1 tier wrappers have no active caller or R10 selector', () => {
  for (const target of targets) {
    assert.equal(target.entry.aclRaw, '{postgres=X/postgres,service_role=X/postgres}');
    assert.equal(target.entry.owner, 'postgres');
    assert.ok(candidate.includes(`DROP FUNCTION ${target.signature} RESTRICT;`));
    assert.ok(rollback.includes(`${target.definition.trimEnd()};`));
    for (const digest of ['private.closure_source_digest_v5__0302598a6c3a0e57.sql',
      'private.closure_erasure_program_digest_v5__ecfeca44824413de.sql'])
      assert.ok(!fs.readFileSync(path.join(snapshot, digest), 'utf8').includes(target.name));
  }
  const scan = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(item => {
    const file = path.join(dir, item.name);
    if (item.isDirectory()) return scan(file);
    if (!/\.(sql|ts|tsx|mjs|cjs)$/.test(item.name)) return [];
    return targets.some(target => fs.readFileSync(file, 'utf8').includes(target.name)) ? [file] : [];
  });
  assert.deepEqual([...scan(path.join(root, 'src')), ...scan(path.join(root, 'supabase/functions'))], []);
  const references = manifest.entries.filter(row => row.file.endsWith('.sql') &&
    row.schema && ['public', 'private'].includes(row.schema) &&
    !targets.some(target => target.entry.file === row.file) &&
    targets.some(target => fs.readFileSync(path.join(snapshot, row.file), 'utf8').includes(target.name)));
  assert.deepEqual(references, []);
  const matcherEntry = manifest.entries.find(row => row.schema === 'private' && row.name === 'worker_need_fit_v1');
  assert.ok(matcherEntry);
  const matcher = fs.readFileSync(path.join(snapshot, matcherEntry.file), 'utf8');
  assert.match(matcher, /private\.taxonomy_scope_fit_v2/);
});

test('aggregate V1 tier retirement rejects drift and callers, then replays exact rollback', async () => {
  const db = await fixture();
  try {
    const before = await state(db);
    for (const [index, target] of targets.entries())
      assert.deepEqual(before[index], { body_md5: target.entry.md5,
        acl: target.entry.aclRaw, owner: target.entry.owner });
    await assert.rejects(db.exec(candidate), /TAXONOMY_CAPABILITY_TIER_RETIREMENT_SOURCE_ONLY/);
    await assert.rejects(db.exec(rollback), /TAXONOMY_CAPABILITY_TIER_ROLLBACK_SOURCE_ONLY/);

    await db.exec(`GRANT EXECUTE ON FUNCTION ${targets[0].signature} TO anon`);
    await assert.rejects(db.exec(unfenced(candidate)), /TAXONOMY_CAPABILITY_TIER_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    await db.exec(`REVOKE ALL ON FUNCTION ${targets[0].signature} FROM anon`);

    await db.exec(`CREATE SCHEMA cron; CREATE TABLE cron.job(command text);
      INSERT INTO cron.job VALUES ('SELECT private.taxonomy_capability_tier_inherited_v1(...)')`);
    await assert.rejects(db.exec(unfenced(candidate)), /TAXONOMY_CAPABILITY_TIER_CRON_CALLER/);
    await db.exec('ROLLBACK');
    await db.exec('DELETE FROM cron.job');

    await db.exec(`CREATE FUNCTION private.late_tier_caller() RETURNS text LANGUAGE plpgsql AS $$
      BEGIN RETURN private.taxonomy_capability_tier_v1(NULL,NULL,NULL); END $$`);
    await assert.rejects(db.exec(unfenced(candidate)), /TAXONOMY_CAPABILITY_TIER_CALLER_REMAINS/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await state(db), before, 'late caller aborts both drops atomically');
    await db.exec('DROP FUNCTION private.late_tier_caller()');

    for (let cycle = 0; cycle < 2; cycle++) {
      await db.exec(unfenced(candidate));
      assert.deepEqual(await state(db), [null, null]);
      await db.exec(unfenced(rollback));
      assert.deepEqual(await state(db), before, `exact rollback, cycle ${cycle + 1}`);
    }
  } finally { await db.close(); }
});
