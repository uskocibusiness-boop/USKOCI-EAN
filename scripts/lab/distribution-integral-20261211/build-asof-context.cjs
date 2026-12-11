'use strict';
// Preserve the installed matching owners' business bodies. Replace only their
// factual reads with explicit current/as-of adapters, and keep current callers'
// early refusals and point lookups. This is not a second matching algorithm.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const here=__dirname,root=path.resolve(here,'../../..');
const preimages=JSON.parse(fs.readFileSync(path.join(here,'lab-preimages.json'),'utf8')).functions;
const exact=(s,old,replacement)=>{assert.equal(s.split(old).length-1,1,'Expected one exact source fragment: '+old.slice(0,90));return s.replace(old,replacement);};
const statement=s=>s.trim().replace(/;$/,'')+';';
const current=name=>fs.readFileSync(path.join(root,'supabase/schema/current',fs.readdirSync(path.join(root,'supabase/schema/current')).find(f=>f.startsWith('private.'+name+'__')&&f.endsWith('.sql'))),'utf8');
let fit=preimages.find(f=>f.name==='worker_need_fit_v1').definition;
fit=exact(fit,'private.worker_need_fit_v1(nid uuid, pid uuid, p_first_refusal boolean)',
 'private.worker_need_fit_context_v1(nid uuid, pid uuid, p_first_refusal boolean, p_context jsonb)');
fit=exact(fit,'  select * into n from public.needs where id=nid;\n  if not found then',
 `  IF p_context IS NULL THEN select * into n from public.needs where id=nid;
  ELSE n:=jsonb_populate_record(NULL::public.needs,p_context#>'{task,need}'); END IF;
  if n.id IS NULL then`);
fit=exact(fit,"  select * into p from public.app_profiles where id=pid and kind='WORKER';\n  if not found then",
 `  IF p_context IS NULL THEN select * into p from public.app_profiles where id=pid and kind='WORKER';
  ELSE p:=jsonb_populate_record(NULL::public.app_profiles,p_context->'profile'); END IF;
  if p.id IS NULL OR p.kind IS DISTINCT FROM 'WORKER' then`);
fit=fit.replaceAll('private.safety_pair_blocked(n.requester_account_id,p.account_id)',
 "(CASE WHEN p_context IS NULL THEN private.safety_pair_blocked(n.requester_account_id,p.account_id) ELSE (p_context->>'blocked')::boolean END)");
fit=fit.replaceAll('private.worker_need_geo_area_v1(n,p)','private.worker_need_geo_context_v1(n,p,p_context)');
for(const scope of ['ON_SITE','REMOTE'])fit=fit.replaceAll(`private.taxonomy_scope_fit_v2(n.id,p.account_id,'${scope}')`,
 `(CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'${scope}') ELSE coalesce(p_context->>'${scope==='ON_SITE'?'onTier':'remoteTier'}','NO_SAFE_MATCH') END)`);
fit=fit.replaceAll('private.accounts_same_world(n.requester_account_id,p.account_id)',
 "(CASE WHEN p_context IS NULL THEN private.accounts_same_world(n.requester_account_id,p.account_id) ELSE (p_context->>'sameWorld')::boolean END)");
fit=fit.replaceAll('private.identity_admitted(p.account_id)',
 "(CASE WHEN p_context IS NULL THEN private.identity_admitted(p.account_id) ELSE (p_context->>'identityAdmitted')::boolean END)");
fit=exact(fit,'private.worker_need_time_tier_v1(nid,pid)','private.worker_need_time_context_v1(nid,pid,p_context)');
fit=exact(fit,'begin\n  IF p_context IS NULL THEN',`begin
  IF p_context IS NOT NULL AND (
   p_context->>'contract' IS DISTINCT FROM 'MATCHING_INPUTS_V1'
   OR p_context#>>'{task,need,id}' IS DISTINCT FROM nid::text
   OR p_context#>>'{profile,id}' IS DISTINCT FROM pid::text
   OR jsonb_typeof(p_context->'blocked') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(p_context->'sameWorld') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(p_context->'identityAdmitted') IS DISTINCT FROM 'boolean'
   OR coalesce(p_context->>'onTier','') NOT IN('EXACT','INHERITED_STANDARD','NO_SAFE_MATCH')
   OR coalesce(p_context->>'remoteTier','') NOT IN('EXACT','INHERITED_STANDARD','NO_SAFE_MATCH')
   OR jsonb_typeof(p_context->'calendar') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_context->'savedAreas') IS DISTINCT FROM 'array'
   OR p_context->>'at' IS NULL OR NOT isfinite((p_context->>'at')::timestamptz)
  ) THEN RAISE EXCEPTION 'DISPATCH_MATCH_INPUTS_INVALID'; END IF;
  IF p_context IS NULL THEN`);

const m01=fs.readFileSync(path.join(here,'../matching-integral-20261211/definitions.sql'),'utf8');
let geography=m01.slice(m01.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1('));
geography=exact(geography,'private.worker_need_geo_area_v1(n public.needs, p public.app_profiles,',
 'private.worker_need_geo_context_v1(n public.needs, p public.app_profiles, p_context jsonb,');
geography=exact(geography,'saved_areas:=private.worker_saved_areas_v1(p.account_id);',
 "saved_areas:=CASE WHEN p_context IS NULL THEN private.worker_saved_areas_v1(p.account_id) ELSE coalesce(p_context->'savedAreas','[]'::jsonb) END;");
const point=`   SELECT point.value INTO private_point FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=n.id AND point.value->>'slot'=CASE
    WHEN n.execution_location_mode='AREA_BASED' AND (s.resolved_location#>'{value,binding,geography}') ? 'serviceArea'
     THEN 'serviceArea' ELSE 'start' END;`;
geography=exact(geography,point,`   IF p_context IS NULL THEN
${point}
   ELSE private_point:=p_context#>'{task,privatePoint}'; END IF;`);
geography=exact(geography,'SELECT * INTO pref FROM public.worker_match_preferences WHERE worker_profile_id=p.id;',
 `IF p_context IS NULL THEN SELECT * INTO pref FROM public.worker_match_preferences WHERE worker_profile_id=p.id;
  ELSE pref:=jsonb_populate_record(NULL::public.worker_match_preferences,p_context->'preferences'); END IF;`);

let time=preimages.find(f=>f.name==='worker_need_time_tier_v1').definition;
time=exact(time,'private.worker_need_time_tier_v1(nid uuid, pid uuid)',
 'private.worker_need_time_context_v1(nid uuid, pid uuid, p_context jsonb)');
time=exact(time,'at_now timestamptz:=statement_timestamp();',
 "at_now timestamptz:=CASE WHEN p_context IS NULL THEN statement_timestamp() ELSE (p_context->>'at')::timestamptz END;");
time=exact(time,'  select * into n from public.needs where id=nid;\n  if not found then return null; end if;',
 `  IF p_context IS NULL THEN select * into n from public.needs where id=nid;
  ELSE n:=jsonb_populate_record(NULL::public.needs,p_context#>'{task,need}'); END IF;
  if n.id IS NULL then return null; end if;`);
time=exact(time,"  if not exists(select 1 from public.app_profiles p where p.id=pid and p.kind='WORKER' and p.profile_status='ACTIVE') then return null; end if;",
 `  IF p_context IS NULL THEN
   if not exists(select 1 from public.app_profiles p where p.id=pid and p.kind='WORKER' and p.profile_status='ACTIVE') then return null; end if;
  ELSIF p_context#>>'{profile,id}' IS DISTINCT FROM pid::text OR p_context#>>'{profile,kind}' IS DISTINCT FROM 'WORKER'
    OR p_context#>>'{profile,profile_status}' IS DISTINCT FROM 'ACTIVE' THEN RETURN NULL; END IF;`);
time=exact(time,'private.need_search_time_admitted_v1(nid,at_now)',
 'public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,at_now)');
time=time.replaceAll('private.worker_calendar_events c',"private.worker_calendar_source_v1(pid,p_context->'calendar') c");
time=exact(time,'private.worker_calendar_conflict(pid,n.starts_at,n.ends_at,null)',
 "private.worker_calendar_conflict_context_v1(pid,n.starts_at,n.ends_at,null,p_context->'calendar')");

let conflict=current('worker_calendar_conflict');
conflict=exact(conflict,'private.worker_calendar_conflict(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid DEFAULT NULL::uuid)',
 'private.worker_calendar_conflict_context_v1(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid, p_input jsonb)');
conflict=exact(conflict,'from private.worker_calendar_events e','from private.worker_calendar_source_v1(p_worker_profile_id,p_input) e');

let world=current('account_visibility_world');
world=exact(world,'private.account_visibility_world(p_account_id uuid)','private.account_visibility_world_from_lineage_v1(p_lineage text)');
world=exact(world,"coalesce(private.account_lineage(p_account_id), 'UNCLASSIFIED')","coalesce(p_lineage, 'UNCLASSIFIED')");
world=world.replace(' STABLE SECURITY DEFINER',' IMMUTABLE');

const sql=`-- Existing geographic/calendar/full-fit bodies with current/as-of reads.
-- Original early refusal order and indexed current source reads are preserved.
CREATE FUNCTION private.worker_calendar_source_v1(p_worker_profile_id uuid,p_input jsonb)
 RETURNS SETOF private.worker_calendar_events LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF p_input IS NULL THEN
  RETURN QUERY SELECT * FROM private.worker_calendar_events c WHERE c.worker_profile_id=p_worker_profile_id;
 ELSE
  RETURN QUERY SELECT * FROM jsonb_populate_recordset(NULL::private.worker_calendar_events,p_input) c WHERE c.worker_profile_id=p_worker_profile_id;
 END IF;
END $fn$;
REVOKE ALL ON FUNCTION private.worker_calendar_source_v1(uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

${statement(conflict)}
REVOKE ALL ON FUNCTION private.worker_calendar_conflict_context_v1(uuid,timestamptz,timestamptz,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

${statement(geography)}
REVOKE ALL ON FUNCTION private.worker_need_geo_context_v1(public.needs,public.app_profiles,jsonb) FROM PUBLIC,anon,authenticated,service_role;

${statement(time)}
REVOKE ALL ON FUNCTION private.worker_need_time_context_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

${statement(fit)}
REVOKE ALL ON FUNCTION private.worker_need_fit_context_v1(uuid,uuid,boolean,jsonb) FROM PUBLIC,anon,authenticated,service_role;

${statement(world)}
REVOKE ALL ON FUNCTION private.account_visibility_world_from_lineage_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid,pid uuid,p_first_refusal boolean)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_need_fit_context_v1($1,$2,$3,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs,p public.app_profiles,OUT area boolean,OUT dist numeric,OUT radius numeric)
 RETURNS record LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT * FROM private.worker_need_geo_context_v1(n,p,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_need_time_tier_v1(nid uuid,pid uuid)
 RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_need_time_context_v1($1,$2,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_calendar_conflict(p_worker_profile_id uuid,p_starts_at timestamptz,p_ends_at timestamptz,p_exclude_agreement_id uuid DEFAULT NULL)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_calendar_conflict_context_v1($1,$2,$3,$4,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.account_visibility_world(p_account_id uuid)
 RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.account_visibility_world_from_lineage_v1(private.account_lineage($1)) $fn$;
`;
fs.writeFileSync(path.join(here,'asof-context.sql'),sql);
console.log('Generated one existing fit/geo/calendar semantic owner with explicit current/as-of inputs.');
