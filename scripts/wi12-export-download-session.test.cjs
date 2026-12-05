'use strict';
// WI-12 / F-332: the export download confirmation is bound to the caller, the exact live grant and a verified, undeleted artifact.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const candidate = read('scripts/sql/wi12_export_download_session_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi12_export_download_session_20261204.sql');
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = uid(1), B = uid(2), REQ = uid(10), ART = uid(11), GRANT = uid(12);

async function db() {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth;
    do $$ begin
      if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
      if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
    end $$;
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create table public.data_export_requests(id uuid primary key, account_id uuid, status text, active_export_attempt_id uuid);
    create table private.data_export_artifacts(id uuid primary key, account_id uuid, download_grant_id uuid, download_grant_expires_at timestamptz,
      artifact_expires_at timestamptz, verified_at timestamptz, deleted_at timestamptz);
    create function public.rpc_authorize_data_export_download(p_receipt_id uuid, p_artifact_generation uuid) returns jsonb language sql as $$ select '{}'::jsonb $$;`);
  await d.exec(candidate);
  await d.query("insert into public.data_export_requests values ($1,$2,'READY',$3)", [REQ, A, ART]);
  await d.query("insert into private.data_export_artifacts values ($1,$2,$3,now()+interval '5 minutes',now()+interval '1 day',now(),null)", [ART, A, GRANT]);
  return d;
}
const confirm = async (d, who, receipt = REQ, grant = GRANT) => {
  await d.exec(`select set_config('test.uid','${who ?? ''}',false)`);
  return (await d.query('select public.rpc_confirm_data_export_download($1,$2) v', [receipt, grant])).rows[0].v;
};

test('owner with the exact live grant is confirmed', async () => { assert.equal(await confirm(await db(), A), true); });

test('denied: other account, no user, replaced grant, unknown receipt, nulls', async () => {
  const d = await db();
  assert.equal(await confirm(d, B), false);
  assert.equal(await confirm(d, null), false);
  assert.equal(await confirm(d, A, REQ, uid(99)), false);
  assert.equal(await confirm(d, A, uid(98)), false);
  assert.equal(await confirm(d, A, null, GRANT), false);
});

test('denied: expired grant, expired artifact, unverified, deleted, stale generation', async () => {
  for (const sql of ["update private.data_export_artifacts set download_grant_expires_at=now()-interval '1 second'",
    "update private.data_export_artifacts set artifact_expires_at=now()-interval '1 second'",
    'update private.data_export_artifacts set verified_at=null', 'update private.data_export_artifacts set deleted_at=now()',
    `update public.data_export_requests set active_export_attempt_id='${uid(97)}'`]) {
    const d = await db(); await d.exec(sql); assert.equal(await confirm(d, A), false, sql);
  }
});

test('ACL: authenticated and service only; preflight refuses a second apply; rollback drops it', async () => {
  const d = await db();
  const acl = (await d.query("select proacl::text a from pg_proc where proname='rpc_confirm_data_export_download'")).rows[0].a;
  assert.match(acl, /authenticated=X/); assert.match(acl, /service_role=X/); assert.doesNotMatch(acl, /anon=X|(^|[{,])=X/);
  await assert.rejects(d.exec(candidate), /WI12_CONFIRM_ALREADY_EXISTS/);
  await d.exec(rollback);
  assert.equal((await d.query("select to_regproc('public.rpc_confirm_data_export_download') r")).rows[0].r, null);
});
