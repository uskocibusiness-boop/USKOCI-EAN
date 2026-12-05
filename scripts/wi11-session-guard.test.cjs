'use strict';
// WI-11 (AUTH, P0): one session-aware admission in the PostgREST pre-request hook. The preimage and the session helper
// are the byte-exact DEV bodies (md5 checked); auth.* and closure helpers are bounded stubs.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preFile = read('scripts/sql/wi11_session_guard_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi11_session_guard_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi11_session_guard_20261204.sql');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const PRE = '5058f4c9de3e084477ca618031c53252', HELPER = '3d0299868f2b0057dfa58e78eb43a34b';
const POST = candidate.match(/Expected post md5 ([0-9a-f]{32})/)[1];
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const U = uid(1), V = uid(2), S1 = uid(11), S2 = uid(12), SV = uid(21);
const helperBody = `CREATE OR REPLACE FUNCTION private.push_session_valid(p_user uuid, p_session uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select p_session is not null and exists(select 1 from auth.sessions s join auth.users u on u.id=s.user_id
 where s.id=p_session and s.user_id=p_user and (s.not_after is null or s.not_after>clock_timestamp())
 and u.deleted_at is null and (u.banned_until is null or u.banned_until<=clock_timestamp()));
$function$
`;

async function db(body) {
  const d = new PGlite();
  await d.exec(`
    create schema private; create schema auth;
    do $$ begin
      if not exists (select 1 from pg_roles where rolname='authenticator') then create role authenticator; end if;
      if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
      if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
    end $$;
    alter role authenticator set pgrst.db_pre_request = 'public.rpc_closure_api_guard';
    create table auth.users (id uuid primary key, deleted_at timestamptz, banned_until timestamptz);
    create table auth.sessions (id uuid primary key, user_id uuid, not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
    create function auth.uid() returns uuid language sql stable as $$ select nullif(auth.jwt()->>'sub','')::uuid $$;
    create function auth.role() returns text language sql stable as $$ select auth.jwt()->>'role' $$;
    create table private.closing (account_id uuid primary key);
    create function private.closure_account_restricted(a uuid) returns boolean language sql as $$ select exists(select 1 from private.closing where account_id=a) $$;
    create function private.support_auth_v5(a uuid) returns void language sql as $$ select $$;`);
  await d.exec(helperBody + ';');
  await d.exec(body);
  await d.query('insert into auth.users(id) values ($1),($2)', [U, V]);
  await d.query('insert into auth.sessions(id,user_id) values ($1,$3),($2,$3),($4,$5)', [S1, S2, U, SV, V]);
  return d;
}
async function call(d, claims, reqPath = '/rpc/rpc_list_inbox') {
  await d.query("select set_config('request.jwt.claims', $1, false), set_config('request.path', $2, false)", [JSON.stringify(claims), reqPath]);
  try { await d.query('select public.rpc_closure_api_guard()'); return 'OK'; }
  catch (e) { return `${e.message}:${e.code}`; }
}
const user = (sub, sid, extra = {}) => ({ role: 'authenticated', sub, session_id: sid, ...extra });

test('the preimage and the session helper are the exact DEV bodies', () => {
  assert.equal(md5(preimage), PRE);
  assert.equal(md5(helperBody), HELPER);
  assert.match(candidate, new RegExp(PRE)); assert.match(candidate, new RegExp(HELPER));
  assert.match(candidate, /WI11_SESSION_HOOK_DRIFT/);
});

test('preimage: an ended session still passed (the defect)', async () => {
  const d = await db(preimage + ';');
  await d.query('delete from auth.sessions where id=$1', [S1]);
  assert.equal(await call(d, user(U, S1)), 'OK');
});

test('candidate: live session passes, also after a token refresh on the same session', async () => {
  const d = await db(candidate.replace(/DO \$wi11_session_preflight\$[\s\S]*?\$wi11_session_preflight\$;/, ''));
  assert.equal(await call(d, user(U, S1)), 'OK');
  assert.equal(await call(d, user(U, S1, { iat: 2, exp: 9 })), 'OK');
  assert.equal(await call(d, user(U, S2)), 'OK', 'a second device keeps its own session');
});

test('candidate: ended, foreign, missing or malformed sessions and banned/deleted users stop with 28000', async () => {
  const d = await db(candidate.replace(/DO \$wi11_session_preflight\$[\s\S]*?\$wi11_session_preflight\$;/, ''));
  await d.query('delete from auth.sessions where id=$1', [S1]);
  assert.equal(await call(d, user(U, S1)), 'SESSION_NOT_ACTIVE:28000', 'signed out on this device');
  assert.equal(await call(d, user(U, S2)), 'OK', 'the other device is untouched');
  assert.equal(await call(d, user(U, SV)), 'SESSION_NOT_ACTIVE:28000', 'someone else\'s session');
  assert.equal(await call(d, { role: 'authenticated', sub: U }), 'SESSION_NOT_ACTIVE:28000', 'no session claim');
  assert.equal(await call(d, user(U, 'x\'; select 1; --')), 'SESSION_NOT_ACTIVE:28000', 'malformed claim');
  await d.query("update auth.sessions set not_after=now()-interval '1 minute' where id=$1", [S2]);
  assert.equal(await call(d, user(U, S2)), 'SESSION_NOT_ACTIVE:28000', 'session past not_after');
  await d.query("update auth.users set banned_until=now()+interval '1 day' where id=$1", [V]);
  assert.equal(await call(d, user(V, SV)), 'SESSION_NOT_ACTIVE:28000', 'banned');
  await d.query("update auth.users set banned_until=null, deleted_at=now() where id=$1", [V]);
  assert.equal(await call(d, user(V, SV)), 'SESSION_NOT_ACTIVE:28000', 'deleted');
});

test('candidate: anon and service_role are unchanged; closure rules are preserved', async () => {
  const d = await db(candidate.replace(/DO \$wi11_session_preflight\$[\s\S]*?\$wi11_session_preflight\$;/, ''));
  assert.equal(await call(d, { role: 'anon' }), 'OK');
  assert.equal(await call(d, { role: 'service_role' }), 'OK');
  await d.query('insert into private.closing values ($1)', [U]);
  assert.equal(await call(d, user(U, S1)), 'ACCOUNT_CLOSING:42501', 'closing account, live session: same refusal as before');
  assert.equal(await call(d, user(U, S1), '/rpc/rpc_support_inbox_v5'), 'OK', 'support stays reachable');
  await d.query('delete from auth.sessions where user_id=$1', [U]);
  assert.equal(await call(d, user(U, S1), '/rpc/rpc_read_account_closure_execution'), 'OK',
    'the closure status read survives the deliberate end of every session');
  assert.equal(await call(d, user(U, S1), '/rpc/rpc_start_account_closure_execution'), 'SESSION_NOT_ACTIVE:28000',
    'starting a closure still needs a live session');
});

test('preflight refuses drift; post md5 and rollback restore the exact preimage', async () => {
  const d = await db(preimage + ';');
  await d.exec(candidate);
  const post = (await d.query("select md5(pg_get_functiondef('public.rpc_closure_api_guard()'::regprocedure)) m")).rows[0].m;
  assert.equal(post, POST);
  await assert.rejects(d.exec(candidate), /WI11_SESSION_PREIMAGE_DRIFT/);
  await d.exec(rollback);
  const back = (await d.query("select md5(pg_get_functiondef('public.rpc_closure_api_guard()'::regprocedure)) m")).rows[0].m;
  assert.equal(back, PRE);
  await assert.rejects(d.exec(rollback), /WI11_SESSION_ROLLBACK_DRIFT/);
});
