'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const here = __dirname;
const read = name => fs.readFileSync(path.join(here, name), 'utf8');
const capture = JSON.parse(read('lab-preimage.json'));
const U='00000000-0000-4000-8000-00000000ad01', S='00000000-0000-4000-8000-00000000ad11';

async function fixture() {
 const db = new PGlite();
 await db.exec(`
 CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE supabase_auth_admin; CREATE ROLE authenticator;
 ALTER ROLE authenticator SET pgrst.db_pre_request='public.rpc_closure_api_guard';
 CREATE SCHEMA auth; CREATE SCHEMA private; CREATE SCHEMA storage; CREATE SCHEMA net; CREATE SCHEMA uskoci_lab;
 GRANT USAGE ON SCHEMA auth,public,storage TO authenticated,anon,service_role;
 CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT (auth.jwt()->>'sub')::uuid $$;
 CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$ SELECT auth.jwt()->>'role' $$;
 CREATE TABLE auth.users(id uuid PRIMARY KEY,email text,email_confirmed_at timestamptz,raw_app_meta_data jsonb DEFAULT '{}',raw_user_meta_data jsonb DEFAULT '{}',is_anonymous boolean DEFAULT false,deleted_at timestamptz,banned_until timestamptz,phone text);
 CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL REFERENCES auth.users,not_after timestamptz);
 CREATE TABLE public.app_accounts(id uuid PRIMARY KEY,email text,full_name text,city text,phone text,active_mode text,onboarding_complete boolean);
 CREATE TABLE public.app_profiles(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),account_id uuid REFERENCES public.app_accounts,kind text,display_name text,city text,headline text,bio text,radius_km numeric,skills text[] DEFAULT '{}',profile_status text DEFAULT 'DRAFT');
 CREATE TABLE private.marketplace_audit_log(actor_user_id uuid,event_type text);
 CREATE FUNCTION private.audit_marketplace(uuid,text,text,uuid,integer,jsonb) RETURNS void LANGUAGE sql AS $$ INSERT INTO private.marketplace_audit_log VALUES($1,$2) $$;
 CREATE TABLE private.account_closure_requests(account_id uuid PRIMARY KEY,state text,revision integer);
 CREATE FUNCTION private.closure_account_key(uuid) RETURNS bigint LANGUAGE sql AS $$ SELECT hashtextextended($1::text,0) $$;
 CREATE TABLE net.http_request_queue(id bigint);
 CREATE TABLE storage.objects(id uuid DEFAULT gen_random_uuid(),bucket_id text,name text,owner_id text);
 ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
 GRANT SELECT,INSERT ON storage.objects TO authenticated;
 CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
 INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
 CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
 CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
 CREATE FUNCTION private.data_export_policy_binding() RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
 CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql AS $$ SELECT NULL::jsonb $$;
 `);
 for (const row of capture) {
  await db.exec(row.definition+';');
  await db.exec(`REVOKE ALL ON FUNCTION ${row.signature} FROM PUBLIC;`);
  for (const role of [...row.acl.matchAll(/(?:\{|,)([^=]+)=X\/postgres/g)].map(m=>m[1])) {
   if(role!=='postgres') await db.exec(`GRANT EXECUTE ON FUNCTION ${row.signature} TO ${role};`);
  }
 }
 await db.exec(`
 CREATE TRIGGER admission_auth_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_uskoci_auth_user_created();
 CREATE FUNCTION private.support_auth_v5(expected uuid) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO pg_catalog AS $$
 DECLARE u uuid:=auth.uid();sid uuid;BEGIN
  IF auth.role() IS DISTINCT FROM 'authenticated' OR u IS NULL OR u IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING errcode='28000';END IF;
  sid:=(auth.jwt()->>'session_id')::uuid;
  IF NOT private.push_session_valid(u,sid) THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000';END IF;RETURN u;
 END $$;
 CREATE POLICY own_storage ON storage.objects FOR ALL TO authenticated USING(split_part(name,'/',1)=auth.uid()::text) WITH CHECK(split_part(name,'/',1)=auth.uid()::text);
 CREATE POLICY closure_storage ON storage.objects AS RESTRICTIVE FOR ALL TO authenticated USING(public.rpc_storage_account_open()) WITH CHECK(public.rpc_storage_account_open());
 `);
 return db;
}

async function pending(db) {
 await db.query("INSERT INTO auth.users(id,email,email_confirmed_at,raw_app_meta_data) VALUES($1,'pending@lab.uskoci.invalid',now(),'{\"provider\":\"google\"}')",[U]);
 await db.query('INSERT INTO auth.sessions(id,user_id) VALUES($1,$2)',[S,U]);
 await db.query("SELECT set_config('request.jwt.claims',$1,false),set_config('request.path','/rpc/rpc_list_my_conversations_v1',false)",[JSON.stringify({role:'authenticated',sub:U,session_id:S})]);
}

test('captured live preimage reproduces pending-account API and Storage admission', async () => {
 const db=await fixture();
 try {
  await pending(db);
  assert.equal((await db.query('SELECT count(*)::int n FROM public.app_accounts')).rows[0].n,0);
  await db.exec('SET ROLE authenticated; SELECT public.rpc_closure_api_guard();');
  assert.equal((await db.query('SELECT public.rpc_storage_account_open() allowed')).rows[0].allowed,true);
  await db.query("INSERT INTO storage.objects(bucket_id,name,owner_id) VALUES('profile-media',$1,$2)",[U+'/pending.jpg',U]);
 } finally { await db.close(); }
});

test('new bodies execute full admission, real RLS denial, negative identities and closure exceptions', async () => {
 const db=await fixture();
 try {
  await db.exec('BEGIN;'+read('definitions.sql')+read('behavioral-probe.sql')+'ROLLBACK;');
  assert.equal((await db.query('SELECT count(*)::int n FROM auth.users')).rows[0].n,0);
 } finally { await db.close(); }
});

test('whole guarded native script proves actual definition/ACL/owner rollback and replay', async () => {
 const db=await fixture();
 try {
  await db.exec(read('native-rollback-probe.sql'));
  for(const row of capture) {
   const got=(await db.query('SELECT md5(pg_get_functiondef(to_regprocedure($1))) hash FROM pg_proc WHERE oid=to_regprocedure($1)',[row.signature])).rows[0];
   assert.equal(got.hash,row.definition_md5,row.signature);
  }
  assert.equal((await db.query('SELECT count(*)::int n FROM auth.users')).rows[0].n,0);
 } finally { await db.close(); }
});

test('guard refuses owner, execution privilege, body and hook drift before replacement', async () => {
 const db=await fixture();
 try {
  for (const change of [
   'GRANT EXECUTE ON FUNCTION public.rpc_complete_google_registration_v1(uuid,boolean) TO anon;',
   'ALTER FUNCTION public.rpc_storage_account_open() SECURITY INVOKER;',
   "ALTER FUNCTION public.rpc_storage_account_open() SET search_path TO public;",
   "ALTER ROLE authenticator SET pgrst.db_pre_request='public.missing';",
  ]) {
   await db.exec('BEGIN;'+change);
   const preflight=read('preflight.sql').replace(/^BEGIN;\n/m,'').replace(/COMMIT;\s*$/,'');
   await assert.rejects(db.exec(preflight),/LAB_ADMISSION_(PREIMAGE_CHANGED|PRE_REQUEST_HOOK_CHANGED)/);
   await db.exec('ROLLBACK;');
  }
 } finally { await db.close(); }
});

test('generated file pins and independent captured function digests remain exact', () => {
 for(const row of capture) assert.equal(crypto.createHash('md5').update(row.definition).digest('hex'),row.definition_md5);
 const manifest=JSON.parse(read('manifest.json'));
 for(const [file,expected] of Object.entries(manifest.files)) {
  const b=fs.readFileSync(path.join(here,file));
  assert.equal(b.length,expected.bytes,file);
  assert.equal(crypto.createHash('sha256').update(b).digest('hex'),expected.sha256,file);
 }
});
