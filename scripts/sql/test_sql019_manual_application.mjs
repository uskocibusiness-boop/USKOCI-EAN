import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { PGlite } from '@electric-sql/pglite';

const forward = readFileSync(new URL('./sql019_manual_application.sql', import.meta.url), 'utf8');
const rollback = readFileSync(new URL('./sql019_manual_application.rollback.sql', import.meta.url), 'utf8');
const current = readFileSync(new URL('../lab/fresh-install-20261211/source/current-application.sql', import.meta.url), 'utf8');
const definitions = sql => [...sql.matchAll(/CREATE OR REPLACE FUNCTION [^\n]+\n[\s\S]*?AS \$function\$\n[\s\S]*?\$function\$;\n/g)].map(match => match[0]);
const changed = definitions(forward);
const original = definitions(rollback);
const installed = new Map(definitions(current).map(source => [source.split('\n', 1)[0], source]));
assert.equal(changed.length, 5);
assert.equal(original.length, 5);
for (let i = 0; i < changed.length; i++) {
  assert.equal(changed[i].split('\n', 1)[0], original[i].split('\n', 1)[0]);
  assert.ok(installed.has(changed[i].split('\n', 1)[0]), 'Canonical manual application routine belongs to the consolidated fresh source');
  assert.doesNotMatch(changed[i], /cardinality\((?:coalesce\()?\s*(?:c|v_profile)\.skills/);
  assert.match(changed[i], /profile_status/);
  assert.match(changed[i], /v_location_ready|location_ready/);
}
assert.match(changed[0], /response_application_snapshots snap/);
assert.match(changed[1], /response_application_snapshots snap/);
assert.match(changed[2], /p_execution_scope='REMOTE'/);
assert.match(changed[3], /snap\.execution_scope='REMOTE'/);
assert.match(changed[4], /p_execution_scope='REMOTE'/);
const pg = new PGlite();
await pg.exec('CREATE SCHEMA private');
for (const name of ['public.needs', 'public.app_profiles', 'public.marketplace_responses',
  'public.marketplace_response_versions', 'private.response_application_snapshots',
  'private.response_revision_resolution_commands', 'private.response_submit_commands',
  'private.selection_commands', 'private.connection_policy_versions']) {
  await pg.exec(`CREATE TABLE ${name} (id uuid)`);
}
for (const [kind, batch] of [['forward', changed], ['rollback', original]]) {
  for (let i = 0; i < batch.length; i++) {
    try { await pg.exec(batch[i]); }
    catch (error) { process.stderr.write(`${kind} routine ${i + 1}: ${error.message}\n`); process.exitCode = 1; await pg.close(); process.exit(); }
  }
}
await pg.close();
process.stdout.write('SQL-019: five forward and rollback PL/pgSQL bodies compile; canonical routines remain in the consolidated fresh source.\n');
