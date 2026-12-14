'use strict';
// WI-17 / O-15 / N-14: prepared (NOT applied) SQL candidate, executed only in a local PGlite database.
// The preimage functions are the byte-exact DEV bodies (md5 verified below); helper functions they call are stubs.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const ROOT = path.join(__dirname, '..');
const read = rel => fs.readFileSync(path.join(ROOT, rel), 'utf8').replace(/\r\n/g, '\n');
const preimage = read('scripts/sql/wi17_dev_preimage_20261204.sql');
const candidate = read('scripts/sql/wi17_exact_location_agreement_mode_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi17_exact_location_agreement_mode_20261204.sql');
const selectionGuard = read('scripts/sql/wi17_selection_location_guard_20261204.candidate.sql');
const selectionGuardRollback = read('scripts/sql/rollback_wi17_selection_location_guard_20261204.sql');
const md5 = text => crypto.createHash('md5').update(text, 'utf8').digest('hex');
const segments = [...preimage.matchAll(/-- WI17_PREIMAGE_START (\S+) md5=([0-9a-f]{32})\n([\s\S]*?)\n-- WI17_PREIMAGE_END \1/g)]
  .map(m => ({ sig: m[1], md5: m[2], def: m[3] + '\n' }));

const R = '11111111-1111-4111-8111-111111111111', W = '22222222-2222-4222-8222-222222222222', X = '99999999-9999-4999-8999-999999999999';
const POINT = { mode: 'STATIONARY', start: { label: 'približno' } };
const RESOLVED = { value: { points: [{ slot: 'start' }] } };

async function database({ applyCandidate, applyGuard = false }, t) {
  const db = new PGlite();
  // Retire each WASM database even on a failed assertion; a full suite runs several SQL files concurrently.
  t.after(() => db.close());
  await db.exec(`
    create schema private; create schema auth;
    do $$ begin
      if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
      if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
    end $$;
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create table public.needs (id uuid primary key, requester_account_id uuid, execution_location_mode text not null,
      task_country_code text default 'RS', revision int default 1, status text default 'SELECTION',
      approximate_lat numeric, approximate_lng numeric, approximate_city text, approximate_area text);
    create table public.need_sensitive (need_id uuid primary key, exact_address text, resolved_location jsonb,
      exact_lat numeric, exact_lng numeric, access_notes text);
    create table public.need_geography (need_id uuid primary key, public_topology jsonb);
    create table public.agreements (id uuid primary key, need_id uuid, requester_account_id uuid, worker_account_id uuid,
      status text not null default 'CONFIRMED');
    create table public.agreement_execution (agreement_id uuid primary key references public.agreements(id), mode text not null,
      state text not null default 'CONFIRMED');
    create table public.access_grants (id uuid primary key default gen_random_uuid(), agreement_id uuid, channel text,
      granted_by_account_id uuid, granted_to_account_id uuid, status text, granted_at timestamptz, revoked_at timestamptz,
      expires_at timestamptz, unique (agreement_id, channel, granted_by_account_id, granted_to_account_id));
    create table public.app_accounts (id uuid primary key, phone text);
    create function private.normalize_task_geography(g jsonb) returns jsonb language sql as $$ select g $$;
    create function private.resolved_location_record_valid(r jsonb, c text, g jsonb, a text, o uuid) returns boolean language sql as $$ select r is not null $$;
    create function private.safety_grant_valid(a uuid, b uuid, t timestamptz) returns boolean language sql as $$ select true $$;
    create function private.grant_is_ownable(a uuid, c text, o uuid) returns boolean language sql as $$ select true $$;
    create function private.grant_counterparty_ok(a uuid, o uuid, u uuid) returns boolean language sql as $$ select true $$;`);
  for (const s of segments) await db.exec(s.def);
  await db.exec(`create trigger trg_auto_grant_exact_location_on_agreement after insert on public.agreements
    for each row execute function private.auto_grant_exact_location_on_agreement();`);
  if (applyCandidate) await db.exec(candidate.replace(/DO \$wi17_preflight\$[\s\S]*?END \$wi17_preflight\$;/, ''));
  if (applyGuard) await db.exec(selectionGuard.replace(/DO \$wi17_selection_preflight\$[\s\S]*?END \$wi17_selection_preflight\$;/, ''));
  return db;
}
let seq = 0;
const id = () => `aaaaaaaa-aaaa-4aaa-8aaa-${String(++seq).padStart(12, '0')}`;
// Simulates the order inside rpc_select_response: agreements row, then agreement_execution row.
async function confirm(db, { needMode = 'STATIONARY', agreementMode = 'PHYSICAL', complete = true }) {
  const need = id(), agreement = id();
  await db.query(`insert into public.needs(id, requester_account_id, execution_location_mode) values ($1,$2,$3)`, [need, R, needMode]);
  if (needMode !== 'REMOTE') {
    await db.query(`insert into public.need_geography values ($1,$2)`, [need, JSON.stringify(POINT)]);
    await db.query(`insert into public.need_sensitive(need_id, exact_address, resolved_location) values ($1,'Privatna 1',$2)`,
      [need, complete ? JSON.stringify(RESOLVED) : null]);
  } else await db.query(`insert into public.need_geography values ($1,'{"mode":"REMOTE"}')`, [need]);
  await db.query(`insert into public.agreements(id, need_id, requester_account_id, worker_account_id) values ($1,$2,$3,$4)`, [agreement, need, R, W]);
  await db.query(`insert into public.agreement_execution(agreement_id, mode) values ($1,$2)`, [agreement, agreementMode]);
  return agreement;
}
async function confirmAtomic(db, options) {
  const before = (await db.query('select count(*)::int n from public.agreements')).rows[0].n;
  await db.exec('BEGIN;');
  try {
    const agreement = await confirm(db, options);
    await db.exec('COMMIT;');
    return { ok: true, agreement };
  } catch (error) {
    await db.exec('ROLLBACK;');
    const after = (await db.query('select count(*)::int n from public.agreements')).rows[0].n;
    return { ok: false, error, before, after };
  }
}
const grants = async (db, agreement) => (await db.query(`select count(*)::int n from public.access_grants where agreement_id=$1 and status='GRANTED'`, [agreement])).rows[0].n;
async function as(db, uid, sql, params) {
  await db.query(`select set_config('test.uid', $1, false)`, [uid]);
  try { return { ok: true, rows: (await db.query(sql, params)).rows }; } catch (error) { return { ok: false, message: error.message }; }
}
const reveal = (db, uid, agreement) => as(db, uid, `select public.rpc_reveal_contact($1,'EXACT_LOCATION') r`, [agreement]);
const setGrant = (db, uid, agreement, on) => as(db, uid, `select public.rpc_set_contact_grant($1,'EXACT_LOCATION',$2) r`, [agreement, on]);

test('preimage snapshot is byte-exact with DEV (md5 of pg_get_functiondef)', () => {
  assert.equal(segments.length, 4);
  for (const s of segments) assert.equal(md5(s.def), s.md5, s.sig);
  for (const s of segments) assert.ok(candidate.includes(`'${s.sig}'::regprocedure)) IS DISTINCT FROM '${s.md5}'`), 'drift guard ' + s.sig);
});

test('candidate is prepared only: one transaction, no data DML, preflight first', () => {
  assert.match(candidate, /^-- WI-17 \/ O-15 \/ N-14 — APPLIED TO DEV leqcwgzvjsxugfgzdmth 2026-12-04 as migration 20261204105254/);
  assert.ok(candidate.indexOf('DO $wi17_preflight$') < candidate.indexOf('CREATE FUNCTION'));
  assert.equal((candidate.match(/^BEGIN;$/gm) ?? []).length, 1);
  assert.equal((candidate.match(/^COMMIT;$/gm) ?? []).length, 1);
  assert.doesNotMatch(candidate.replace(/-- WI17_FUNCTIONS_START[\s\S]*-- WI17_FUNCTIONS_END/, ''), /^\s*(insert|update|delete)\s/gim);
  assert.doesNotMatch(candidate, /fvyqqudqvizjrxaflhex|GRANT\s+EXECUTE/i);
});

test('N-14 defect reproduced on the DEV preimage: a REMOTE Dogovor on a non-REMOTE task gets the address', async t => {
  const db = await database({ applyCandidate: false }, t);
  const agreement = await confirm(db, { needMode: 'STATIONARY', agreementMode: 'REMOTE' });
  assert.equal(await grants(db, agreement), 1, 'preimage grants by task mode');
  const r = await reveal(db, W, agreement);
  assert.equal(r.ok, true, 'preimage reveal has no execution-mode check');
  assert.equal(r.rows[0].r.exactAddress, 'Privatna 1');
});

test('after the candidate: ON_SITE with complete location is granted at confirmation and revealed to the worker only', async t => {
  const db = await database({ applyCandidate: true }, t);
  const agreement = await confirm(db, {});
  assert.equal(await grants(db, agreement), 1);
  const worker = await reveal(db, W, agreement);
  assert.equal(worker.ok, true);
  assert.equal(worker.rows[0].r.exactAddress, 'Privatna 1');
  assert.match((await reveal(db, X, agreement)).message, /NOT_PARTY/);
});

test('after the candidate: REMOTE Dogovor (also on a mixed task) never grants or reveals', async t => {
  const db = await database({ applyCandidate: true }, t);
  const mixed = await confirm(db, { needMode: 'STATIONARY', agreementMode: 'REMOTE' });
  assert.equal(await grants(db, mixed), 0);
  assert.match((await setGrant(db, R, mixed, true)).message, /EXACT_LOCATION_NOT_APPLICABLE/);
  // Even a grant row written by an older path cannot reveal it.
  await db.query(`insert into public.access_grants(agreement_id, channel, granted_by_account_id, granted_to_account_id, status, granted_at)
    values ($1,'EXACT_LOCATION',$2,$3,'GRANTED',now())`, [mixed, R, W]);
  assert.match((await reveal(db, W, mixed)).message, /EXACT_LOCATION_NOT_APPLICABLE/);
  assert.equal((await setGrant(db, R, mixed, false)).ok, true, 'revocation stays possible');
  const remote = await confirm(db, { needMode: 'REMOTE', agreementMode: 'REMOTE' });
  assert.equal(await grants(db, remote), 0);
});

test('after the candidate: an ON_SITE Dogovor with an incomplete location gets no grant and reveals no invented address', async t => {
  const db = await database({ applyCandidate: true }, t);
  const agreement = await confirm(db, { complete: false });
  assert.equal(await grants(db, agreement), 0);
  assert.match((await reveal(db, W, agreement)).message, /NO_ACTIVE_GRANT/);
});

test('after the candidate: AWAITING_REQUESTER keeps access; cancelled Dogovor refuses it', async t => {
  const db = await database({ applyCandidate: true }, t);
  const agreement = await confirm(db, {});
  await db.query(`update public.agreement_execution set state='AWAITING_REQUESTER' where agreement_id=$1`, [agreement]);
  assert.equal((await reveal(db, W, agreement)).ok, true);
  await db.query(`update public.agreements set status='CANCELLED' where id=$1`, [agreement]);
  assert.match((await reveal(db, W, agreement)).message, /AGREEMENT_NOT_ACTIVE/);
});

test('rollback restores the previous trigger arrangement and keeps the REMOTE refusals', async t => {
  const db = await database({ applyCandidate: true }, t);
  await db.exec(rollback.replace(/DO \$wi17_rollback_preflight\$[\s\S]*?END \$wi17_rollback_preflight\$;/, ''));
  const triggers = (await db.query(`select tgname from pg_trigger where not tgisinternal order by 1`)).rows.map(r => r.tgname);
  assert.deepEqual(triggers, ['trg_auto_grant_exact_location_on_agreement']);
  const mixed = await confirm(db, { needMode: 'STATIONARY', agreementMode: 'REMOTE' });
  assert.match((await reveal(db, W, mixed)).message, /EXACT_LOCATION_NOT_APPLICABLE/);
});

test('WI-17 continuation changes only the existing grant owner and has an exact rollback', async t => {
  const db = await database({ applyCandidate: true, applyGuard: true }, t);
  const post = (await db.query(`select md5(pg_get_functiondef('private.auto_grant_exact_location_on_execution_v1()'::regprocedure)) h`)).rows[0].h;
  assert.equal(post, '98443583eb64fec1779503bdebbc066d');
  assert.ok(selectionGuard.includes("'633440d265bd332c91c1c531a8a7a68e'"));
  assert.ok(selectionGuard.includes("'d9d83a07850f5b9ea02537bfa81d5450'"));
  assert.doesNotMatch(selectionGuard.replace(/AS \$function\$[\s\S]*?\$function\$;/, ''),
    /^\s*(insert|update|delete)\s/mi, 'the migration itself changes no data rows');
  await db.exec(selectionGuardRollback.replace(/DO \$wi17_selection_rollback_preflight\$[\s\S]*?END \$wi17_selection_rollback_preflight\$;/, ''));
  const restored = (await db.query(`select md5(pg_get_functiondef('private.auto_grant_exact_location_on_execution_v1()'::regprocedure)) h`)).rows[0].h;
  assert.equal(restored, '633440d265bd332c91c1c531a8a7a68e');
});

test('WI-17 continuation atomically refuses incomplete physical selection without inventing an address', async t => {
  const db = await database({ applyCandidate: true, applyGuard: true }, t);
  const refused = await confirmAtomic(db, { complete: false });
  assert.equal(refused.ok, false);
  assert.match(refused.error.message, /LOCATION_INCOMPLETE/);
  assert.equal(refused.error.code, '22023');
  assert.equal(refused.after, refused.before, 'a failed execution row cannot leave a confirmed Agreement');
  const grantsAfter = (await db.query('select count(*)::int n from public.access_grants')).rows[0].n;
  assert.equal(grantsAfter, 0);
  const accepted = await confirmAtomic(db, { complete: true });
  assert.equal(accepted.ok, true);
  assert.equal(await grants(db, accepted.agreement), 1);
});

test('WI-17 continuation permits REMOTE but refuses physical execution of a REMOTE-only task', async t => {
  const db = await database({ applyCandidate: true, applyGuard: true }, t);
  const remote = await confirmAtomic(db, { needMode: 'REMOTE', agreementMode: 'REMOTE' });
  assert.equal(remote.ok, true);
  assert.equal(await grants(db, remote.agreement), 0);
  const impossible = await confirmAtomic(db, { needMode: 'REMOTE', agreementMode: 'PHYSICAL' });
  assert.equal(impossible.ok, false);
  assert.match(impossible.error.message, /LOCATION_INCOMPLETE/);
  assert.equal(impossible.after, 1);
});
