'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const root=path.join(__dirname,'lab/distribution-integral-20261211');
const preimage=JSON.parse(fs.readFileSync(path.join(root,'lab-preimages.json'),'utf8'));
const oldFit=preimage.functions.find(v=>v.name==='worker_need_fit_v1').definition
 .replace('FUNCTION private.worker_need_fit_v1(', 'FUNCTION private.worker_need_fit_before_m02(');
const source=fs.readFileSync(path.join(root,'batch-matcher.sql'),'utf8');
const candidate=source.slice(source.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_fit_batch_v1('));
const oldCheap=preimage.functions.find(v=>v.name==='dispatch_cheap_candidate_admitted').definition
 .replace('FUNCTION private.dispatch_cheap_candidate_admitted(', 'FUNCTION private.dispatch_cheap_before_m02(');
const oldDetail=preimage.functions.find(v=>v.name==='match_detail_without_calendar').definition
 .replaceAll('private.worker_need_fit_v1(', 'private.worker_need_fit_before_m02(');
const NEED='11111111-1111-4111-8111-111111111111';
const OWNER='22222222-2222-4222-8222-222222222222';
const WORKER='33333333-3333-4333-8333-333333333333';
const PROFILE='44444444-4444-4444-8444-444444444444';
const ABSENT='55555555-5555-4555-8555-555555555555';

async function fixture(){
 const db=new PGlite();
 await db.exec(`
  CREATE SCHEMA private;
  CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
  CREATE TABLE public.needs(id uuid PRIMARY KEY,requester_account_id uuid,execution_location_mode text,
   verified_identity_required boolean DEFAULT false,published_at timestamptz,revision integer,
   starts_at timestamptz,ends_at timestamptz,schedule_kind text);
  CREATE TABLE public.app_profiles(id uuid PRIMARY KEY,account_id uuid,kind text,profile_status text,
   radius_km integer,worker_dispatch_eligible_since timestamptz,rating_worker numeric);
  CREATE TABLE public.worker_match_preferences(worker_profile_id uuid PRIMARY KEY,proactive_notifications boolean,timezone text);
  CREATE TABLE public.marketplace_responses(id uuid,need_id uuid,worker_account_id uuid,status text,
   created_at timestamptz,submitted_against_need_revision integer,response_kind text);
  CREATE TABLE public.opportunity_deliveries(worker_account_id uuid,need_id uuid,need_revision integer,created_at timestamptz DEFAULT now());
  CREATE TABLE private.fixture(account_id uuid PRIMARY KEY,blocked boolean DEFAULT false,
   same_world boolean DEFAULT true,identity_ok boolean DEFAULT true,geo_area boolean DEFAULT true,
   geo_dist numeric DEFAULT 12,geo_radius numeric DEFAULT 30,time_tier integer DEFAULT 1,
   on_tier text DEFAULT 'EXACT',remote_tier text DEFAULT 'NO_SAFE_MATCH');
  CREATE FUNCTION private.safety_pair_blocked(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
   SELECT blocked FROM private.fixture WHERE account_id=$2 $$;
  CREATE FUNCTION private.accounts_same_world(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
   SELECT same_world FROM private.fixture WHERE account_id=$2 $$;
  CREATE FUNCTION private.identity_admitted(uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
   SELECT identity_ok FROM private.fixture WHERE account_id=$1 $$;
  CREATE FUNCTION private.effective_radius_km(integer) RETURNS numeric LANGUAGE sql IMMUTABLE AS $$ SELECT $1::numeric $$;
  CREATE FUNCTION private.worker_need_time_tier_v1(uuid,uuid) RETURNS integer LANGUAGE sql STABLE AS $$
   SELECT f.time_tier FROM private.fixture f JOIN public.app_profiles p ON p.account_id=f.account_id WHERE p.id=$2 $$;
  CREATE FUNCTION private.worker_need_geo_area_v1(public.needs,public.app_profiles)
   RETURNS TABLE(area boolean,dist numeric,radius numeric) LANGUAGE sql STABLE AS $$
   SELECT geo_area,geo_dist,geo_radius FROM private.fixture WHERE account_id=($2).account_id $$;
  CREATE FUNCTION private.taxonomy_scope_fit_v2(uuid,uuid,text) RETURNS text LANGUAGE sql STABLE AS $$
   SELECT CASE $3 WHEN 'ON_SITE' THEN on_tier ELSE remote_tier END FROM private.fixture WHERE account_id=$2 $$;
  CREATE FUNCTION private.taxonomy_scope_fit_batch_v2(uuid,uuid[],text)
   RETURNS TABLE(worker_account_id uuid,tier text) LANGUAGE sql STABLE AS $$
   SELECT account_id,CASE $3 WHEN 'ON_SITE' THEN on_tier ELSE remote_tier END
   FROM private.fixture WHERE $2 IS NULL OR account_id=ANY($2) $$;
  CREATE FUNCTION private.account_reputation(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT '{"averageRating":4.5}'::jsonb $$;
  INSERT INTO public.needs(id,requester_account_id,execution_location_mode,verified_identity_required,published_at,revision)
   VALUES('${NEED}','${OWNER}','STATIONARY',false,'2026-12-11 12:00:00+00',1);
  INSERT INTO public.app_profiles(id,account_id,kind,profile_status,radius_km,worker_dispatch_eligible_since)
   VALUES('${PROFILE}','${WORKER}','WORKER','ACTIVE',15,'2026-12-10 12:00:00+00');
  INSERT INTO private.fixture(account_id) VALUES('${WORKER}');
 `);
 await db.exec(oldFit);
 await db.exec(`CREATE FUNCTION private.worker_need_match_v1(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
   SELECT coalesce((private.worker_need_fit_before_m02($1,$2,true)->>'matches')::boolean,false) $$;`);
 await db.exec(oldDetail);await db.exec(oldCheap);
 await db.exec(candidate);
 return db;
}

module.exports={fixture,NEED,OWNER,WORKER,PROFILE,ABSENT,root,preimage};
