// Optional integration check. Requires the local Supabase image already present.
// node --experimental-strip-types tests/interview/catalog-race.mts
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { ref, respond, job, task } from './dialogue.mts'
import type { Role } from '../../supabase/functions/_shared/interview/index.ts'

const migration = readFileSync(new URL('../../supabase/migrations/20261220062128_catalog.sql', import.meta.url), 'utf8')
const image = 'public.ecr.aws/supabase/postgres:17.12.0.009'

async function statement(role: Role, language: string, text: string) {
  const label = text.includes('Niš') ? 'Dijagnostika dronova' : 'Servis dronova'
  const services = [{ parent:ref('Tehnička podrška'),
    path:[{kind:'SERVICE',label}],modes:['ON_SITE'],...(role==='WORKER' ? {capacity:'PRIVATE'} : {}) }]
  const result = await respond({...role === 'NEED' ? task : job,services}, {role,language,text})
  assert.equal(result.status, 'READY')
  const plan = result.facts.services[0]
  assert.equal(plan?.id, null)
  return "select private.resolve_service('" + JSON.stringify(plan).replaceAll("'", "''") + "'::jsonb);"
}

// Hold the first transaction open. Verify the second really waits on the
// database lock before releasing it, then compare both returned identifiers.
function race(first: string, second: string, prefix: string) {
  return [
    'psql -qAtX -v ON_ERROR_STOP=1 > /tmp/' + prefix + '.first <<\'FIRST\' &',
    'begin;', first,
    '\\! touch /tmp/' + prefix + '.held; for step in $(seq 1 200); do test -f /tmp/' + prefix + '.release && break; sleep 0.05; done',
    'commit;', 'FIRST', 'one=$!',
    'for step in $(seq 1 100); do test -f /tmp/' + prefix + '.held && break; sleep 0.05; done',
    'test -f /tmp/' + prefix + '.held',
    'PGAPPNAME=second psql -qAtX -v ON_ERROR_STOP=1 > /tmp/' + prefix + '.second <<\'SECOND\' &',
    second, 'SECOND', 'two=$!',
    'for step in $(seq 1 60); do',
    '  held=$(psql -qAtX -c "select count(*) from pg_stat_activity where application_name=\'second\' and wait_event_type=\'Lock\'")',
    '  test "$held" = 1 && break; sleep 0.05',
    'done',
    'touch /tmp/' + prefix + '.release', 'wait "$one"', 'wait "$two"', 'test "$held" = 1',
    'test -s /tmp/' + prefix + '.first', 'cmp /tmp/' + prefix + '.first /tmp/' + prefix + '.second',
    'echo "ok ' + prefix + '"',
  ].join('\n')
}

const script = [
  'export PGHOST=/tmp PGUSER=postgres PGDATABASE=postgres',
  'initdb --no-locale --encoding=UTF8 -D /tmp/db --auth-local=trust --auth-host=reject > /dev/null',
  'pg_ctl -D /tmp/db -l /tmp/pg.log -o "-c listen_addresses=\'\' -k /tmp -F" -w start > /dev/null',
  'psql -qAtX -v ON_ERROR_STOP=1 > /dev/null <<\'MIGRATION\'',
  'create role anon; create role authenticated; create schema private;',
  migration, 'MIGRATION',
  race(await statement('NEED','en','I need drone repair in Belgrade tomorrow, 5000 RSD total.'),
    await statement('WORKER','sr-Cyrl','Нудим поправку дронова приватно у Београду, 20 км.'), 'task-first'),
  race(await statement('WORKER','sr-Latn','Nudim servis dronova privatno u Nišu, do 20 km.'),
    await statement('NEED','sr-Latn','Treba mi servis dronova u Nišu, sutra, ponude.'), 'profile-first'),
  'psql -qAtX -v ON_ERROR_STOP=1 -c "select count(*) from private.services where source=\'DISCOVERED\'"',
  'pg_ctl -D /tmp/db -m fast stop > /dev/null',
].join('\n').replaceAll('\r\n','\n') + '\n'

// Never use the app's network, stack, database, credentials or host volumes.
const test = spawnSync('docker', ['run','--pull=never','--rm','-i','--network','none',
  '--user','postgres','--tmpfs','/tmp:rw,nosuid,size=192m','--entrypoint','sh',image,'-es'], {
  input:script,encoding:'utf8',timeout:60_000,
})
if (test.error) throw test.error
assert.equal(test.status,0,test.stderr + test.stdout)
assert.deepEqual(test.stdout.trim().split(/\r?\n/),['ok task-first','ok profile-first','2'])
console.log('Two concurrent acceptance orders passed. Two distinct services, one ID per pair.')
