'use strict';
// Actual PostgreSQL JSON/range/time/provenance predicates, with only the PostGIS
// point-in-polygon primitive replaced by an explicit rectangular geometry stub.
// Native PostGIS, canonical publishers and two-session writers remain separate.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {fixture:taxonomyFixture,id,NEED,CHILD,BROAD,accounts,base,read}=require('./distribution-asof-taxonomy.fixture.cjs');
const {OWNER}=require('./distribution-batch-taxonomy.fixture.cjs');
const schema=path.join(__dirname,'../supabase/schema/current');
const current=name=>fs.readFileSync(path.join(schema,fs.readdirSync(schema).find(f=>f.startsWith(name+'__')&&f.endsWith('.sql'))),'utf8').trim().replace(/;$/,'')+';';
const preimages=JSON.parse(read('lab-preimages.json')).functions;
async function fixture({publication=true}={}){
 const db=await taxonomyFixture();
 try{
  await db.exec(`CREATE SCHEMA extensions;
   CREATE TABLE public.app_accounts(id uuid PRIMARY KEY);
   INSERT INTO public.app_accounts SELECT account_id FROM public.app_profiles UNION SELECT '${OWNER}'::uuid;
   ALTER TABLE public.needs ADD COLUMN status text DEFAULT 'PUBLISHED',ADD COLUMN published_at timestamptz,
    ADD COLUMN task_country_code text,ADD COLUMN task_timezone text,ADD COLUMN approximate_city text,
    ADD COLUMN approximate_lat numeric,ADD COLUMN approximate_lng numeric,ADD COLUMN verified_identity_required boolean DEFAULT false,
    ADD COLUMN schedule_kind text,ADD COLUMN starts_at timestamptz,ADD COLUMN ends_at timestamptz,ADD COLUMN remaining_search_closed_at timestamptz,
    ADD COLUMN required_slots integer DEFAULT 1,ADD COLUMN title text DEFAULT 'Fixture';
   CREATE TABLE public.need_sensitive(need_id uuid PRIMARY KEY,resolved_location jsonb);
   CREATE TABLE private.locality_boundaries_v1(source_ref text PRIMARY KEY,country_code text,boundary jsonb);
   CREATE TABLE private.rs_district_boundary(code text PRIMARY KEY,geom jsonb);
   CREATE FUNCTION extensions.st_makepoint(double precision,double precision) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$ SELECT jsonb_build_array($1,$2) $$;
   CREATE FUNCTION extensions.st_setsrid(jsonb,integer) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$ SELECT $1 $$;
   CREATE FUNCTION extensions.st_covers(jsonb,jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
    SELECT ($2->>0)::numeric BETWEEN ($1->>0)::numeric AND ($1->>2)::numeric
     AND ($2->>1)::numeric BETWEEN ($1->>1)::numeric AND ($1->>3)::numeric $$;
   INSERT INTO private.locality_boundaries_v1 VALUES('osm:relation:1','RS','[20,44,21,45]');
   INSERT INTO private.rs_district_boundary VALUES('RS-00','[20,44,21,45]');
   UPDATE public.needs SET published_at=statement_timestamp()-interval '1 minute',task_country_code='RS',task_timezone='Europe/Belgrade',
    approximate_city='Beograd',approximate_lat=44.80,approximate_lng=20.40,schedule_kind='FLEXIBLE';
   UPDATE public.app_profiles SET radius_km=15,operating_country_code='RS',worker_dispatch_eligible_since=statement_timestamp()-interval '1 day';
   INSERT INTO public.worker_match_preferences(worker_profile_id,worker_account_id,proactive_notifications,approximate_lat,approximate_lng)
    SELECT id,account_id,true,44.80,20.40 FROM public.app_profiles;
   INSERT INTO private.worker_ai_reviews(id,account_id,envelope)
    SELECT review_id,account_id,'{"profile":{"workAreas":[{"kind":"COUNTRY","countryCode":"RS"}]}}'::jsonb FROM private.worker_ai_saves;
   INSERT INTO public.need_sensitive VALUES('${NEED}','{"value":{"points":[{"slot":"start","latitudeE6":44800123,"longitudeE6":20400123}],"binding":{"geography":{}}}}');`);
  for(const name of ['private.haversine_km','private.effective_radius_km','private.account_lineage','private.account_visibility_world',
   'private.accounts_same_world','private.safety_pair_blocked','private.identity_admitted','private.availability_timezone_valid',
   'private.relative_schedule_end_v5','public.need_relative_schedule_end_v1','public.need_time_open_v1','private.need_search_time_admitted_v1',
   'private.worker_calendar_conflict','private.worker_saved_areas_v1','private.rs_district_at_v1','private.worker_region_districts_v1'])await db.exec(current(name));
  const m01=fs.readFileSync(path.join(base,'../matching-integral-20261211/definitions.sql'),'utf8');await db.exec(m01);
  const oldGeo=m01.slice(m01.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1('))
   .replace('FUNCTION private.worker_need_geo_area_v1(', 'FUNCTION private.worker_need_geo_before_m02(');
  await db.exec(oldGeo);
  for(const name of ['worker_need_time_tier_v1','worker_need_fit_v1']){
   const source=preimages.find(f=>f.name===name).definition.trim().replace(/;$/,'')+';';await db.exec(source);
   await db.exec(source.replace('FUNCTION private.'+name+'(', 'FUNCTION private.'+name.replace('_v1','_before_m02')+'('));
  }
  await db.exec(read('asof-context.sql'));
  if(publication){await db.exec(read('asof-publication.sql'));await db.exec(read('asof-fit.sql'));}
  return db;
 }catch(error){await db.close();throw error;}
}
module.exports={fixture,id,NEED,OWNER,CHILD,BROAD,accounts,base,read,current,preimages};
