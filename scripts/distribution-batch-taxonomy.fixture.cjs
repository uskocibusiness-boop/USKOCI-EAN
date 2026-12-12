'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const base=path.join(__dirname,'lab/distribution-integral-20261211');
const old=JSON.parse(fs.readFileSync(path.join(base,'lab-preimages.json'),'utf8')).functions.find(v=>v.name==='taxonomy_scope_fit_v2').definition
 .replace('FUNCTION private.taxonomy_scope_fit_v2(', 'FUNCTION private.taxonomy_scope_fit_before_m02(');
const source=fs.readFileSync(path.join(base,'batch-matcher.sql'),'utf8');
const candidate=source.slice(0,source.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_fit_batch_v1('));
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const NEED=id(1),OWNER=id(2),BROAD=id(100),CHILD=id(101),SIBLING=id(102);
async function fixture(){
 const db=new PGlite();
 await db.exec(`CREATE SCHEMA private;CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
 CREATE TABLE public.needs(id uuid PRIMARY KEY,category_id uuid,revision integer,requester_account_id uuid,execution_location_mode text);
 CREATE TABLE public.need_requirement_details(need_id uuid PRIMARY KEY,handoff jsonb);
 CREATE TABLE public.app_profiles(id uuid PRIMARY KEY,account_id uuid,kind text,profile_status text);
 CREATE TABLE private.fixture_path(need_category uuid,category_id uuid,depth integer,mode_supported boolean);
 CREATE TABLE private.fixture_admission(scope text PRIMARY KEY,admitted boolean);
 CREATE TABLE private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,category_id uuid,execution_scope text,
  source_review_id uuid,source_request_key uuid,confirmed_at timestamptz,active boolean,handoff jsonb);
 CREATE TABLE private.work_taxonomy_worker_capabilities(worker_account_id uuid,category_id uuid,confirmed_at timestamptz,
  excluded boolean,origin text,updated_at timestamptz);
 CREATE TABLE private.worker_ai_saves(review_id uuid,account_id uuid,client_request_id uuid,receipt jsonb,created_at timestamptz);
 CREATE TABLE private.work_taxonomy_review_batches_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,
  purpose text,catalog_version bigint,result jsonb);
 CREATE TABLE private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,
  profile_id uuid,catalog_version bigint,bound_at timestamptz,result jsonb);
 CREATE TABLE private.worker_execution_mode_choices(worker_profile_id uuid,worker_account_id uuid,modes text[],
  consent_source text,confirmed_at timestamptz);
 CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT admitted FROM private.fixture_admission WHERE scope=$2 $$;
 CREATE FUNCTION private.taxonomy_service_path_witness_v2(uuid,text) RETURNS TABLE(category_id uuid,depth integer,mode_supported boolean)
  LANGUAGE sql STABLE AS $$SELECT category_id,depth,mode_supported FROM private.fixture_path WHERE need_category=$1$$;
 CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT jsonb_typeof($1)='object'$$;
 CREATE FUNCTION private.taxonomy_handoff_compatible_v1(jsonb,jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT $1=$2$$;
 INSERT INTO public.needs VALUES('${NEED}','${CHILD}',1,'${OWNER}','STATIONARY');
 INSERT INTO public.need_requirement_details VALUES('${NEED}','{"required":false}');
 INSERT INTO private.fixture_path VALUES('${CHILD}','${CHILD}',0,true),('${CHILD}','${BROAD}',1,true);
 INSERT INTO private.fixture_admission VALUES('ON_SITE',true),('REMOTE',true);`);
 for(const [n,category] of [[10,CHILD],[20,BROAD],[30,SIBLING]]){
  const profile=id(n+1),review=id(n+2),request=id(n+3),account=id(n);
  await db.query("INSERT INTO public.app_profiles VALUES($1,$2,'WORKER','ACTIVE')",[profile,account]);
  await db.query(`INSERT INTO private.worker_ai_saves VALUES($1,$2,$3,$4::jsonb,'2026-12-01')`,[review,account,request,JSON.stringify({saved:true,authoritative:true,profileStatus:'ACTIVE',profileId:profile})]);
  await db.query(`INSERT INTO private.work_taxonomy_worker_bindings_v1 VALUES($1,$2,$3,$4,1,'2026-12-02','{"status":"BOUND_WORKER_SERVICES_V2"}')`,[account,request,review,profile]);
  await db.query(`INSERT INTO private.work_taxonomy_review_batches_v1 VALUES($1,$2,$3,'WORKER_CAPABILITY',1,$4::jsonb)`,[account,request,review,JSON.stringify({schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',items:[{categoryId:category,mode:'ON_SITE'},{categoryId:category,mode:'REMOTE',handoff:{required:false}}]})]);
  await db.query("INSERT INTO private.worker_execution_mode_choices VALUES($1,$2,ARRAY['ON_SITE','REMOTE'],'EXPLICIT_PROFILE_REVIEW','2026-12-02')",[profile,account]);
  await db.query("INSERT INTO private.work_taxonomy_worker_capabilities VALUES($1,$2,'2026-12-02',false,'WORKER_CONFIRMED','2026-12-02')",[account,category]);
  await db.query(`INSERT INTO private.taxonomy_confirmed_worker_modes_v1 SELECT $1,$2,scope,$3,$4,'2026-12-02',true,
   CASE scope WHEN 'REMOTE' THEN '{"required":false}'::jsonb ELSE NULL END FROM unnest(ARRAY['ON_SITE','REMOTE']) scope`,[account,category,review,request]);
 }
 await db.exec(old);await db.exec(candidate);return db;
}

module.exports={fixture,id,NEED,OWNER,BROAD,CHILD,SIBLING,source,base};
