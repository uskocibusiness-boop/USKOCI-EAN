BEGIN;
SET LOCAL statement_timeout='110s';
DO $m02_target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM cron.job WHERE active
  AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup')) THEN RAISE EXCEPTION 'M02_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
END $m02_target$;
DO $m02_pin$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.dispatch_candidates_v2(uuid,integer)","source_md5":"37ddf513dc8519835ccf0475b5f76f53","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.dispatch_cheap_candidate_admitted(uuid,uuid)","source_md5":"bef52250dc03c1f7ea546a58b34b20f8","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.enqueue_on_need_change()","source_md5":"e990bb08e96acdf8f05e2a779f0e29a7","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]}]'::jsonb) v
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
 OR p.proacl::text IS DISTINCT FROM v->>'acl' OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
 RAISE EXCEPTION 'M02_PREIMAGE_DRIFT'; END IF; END $m02_pin$;
SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_LAB_M02_20261211',0));
CREATE OR REPLACE FUNCTION private.dispatch_current_candidate_admitted_v2(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1
    from public.needs n
    join public.app_profiles p on p.id = pid
    left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
    where n.id = nid
      and p.kind = 'WORKER'
      and p.profile_status = 'ACTIVE'
      and coalesce(pref.proactive_notifications, true) = true
      -- R09: old tasks stay discoverable; only a publication after the
      -- worker's immutable notification clock is proactively announced.
      and p.worker_dispatch_eligible_since is not null
      and n.published_at > p.worker_dispatch_eligible_since
      -- Final withdrawal is account/task scoped, not publication revision scoped.
      and (select r.status from public.marketplace_responses r
          where r.need_id = n.id and r.worker_account_id = p.account_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) is distinct from 'WITHDRAWN'
      -- F20: a committed active or accepted offer already expresses interest in this
      -- exact publication. Account identity (not a possibly replaced profile)
      -- owns the suppression; Discovery/manual application stay unchanged.
      and not exists (
        select 1 from public.marketplace_responses r
        where r.need_id = n.id
          and r.worker_account_id = p.account_id
          and r.submitted_against_need_revision = n.revision
          and r.response_kind = 'OFFER'
          and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
      -- MATCH-V1 (owner 2026-10-07): the ONE shared "Odgovara mi" rule: kind of work + area + time and the existing
      -- hard exceptions (own task, other world, identity, exclusions). Tools, vehicles, experience and the
      -- minimum fee are no longer conditions; licenses were retired by WPP01. The rule takes the ROW columns, never
      -- the bare parameters: a parameter-only call is a one-time filter that would run before the status filter above,
      -- for every draft or suspended profile the candidate loop visits.
      and private.worker_need_match_v1(n.id, p.id)
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
$function$
;
REVOKE ALL ON FUNCTION private.dispatch_current_candidate_admitted_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
-- SQL-M02. Original publication membership and current delivery eligibility
-- are different facts. This is part of the existing dispatch owner, not a
-- second matcher: membership uses the very same current eligibility routines.
CREATE TABLE private.dispatch_publications_v1 (
 need_id uuid PRIMARY KEY REFERENCES public.needs(id) ON DELETE CASCADE,
 captured_revision integer NOT NULL CHECK (captured_revision>0),
 published_at timestamptz NOT NULL,
 captured_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 member_count integer NOT NULL DEFAULT 0 CHECK(member_count>=0)
);
CREATE TABLE private.dispatch_publication_members_v1 (
 need_id uuid NOT NULL REFERENCES private.dispatch_publications_v1(need_id) ON DELETE CASCADE,
 worker_account_id uuid NOT NULL REFERENCES public.app_accounts(id) ON DELETE CASCADE,
 worker_profile_id uuid NOT NULL REFERENCES public.app_profiles(id) ON DELETE CASCADE,
 PRIMARY KEY(need_id,worker_account_id),
 UNIQUE(need_id,worker_profile_id)
);
CREATE INDEX dispatch_publication_members_account_v1 ON private.dispatch_publication_members_v1(worker_account_id,need_id);
ALTER TABLE private.dispatch_publications_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.dispatch_publication_members_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.dispatch_publications_v1,private.dispatch_publication_members_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.capture_dispatch_publication_v1(nid uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE n public.needs; cats uuid[]; place_only boolean; members integer;
BEGIN
 -- Needs are locked before dispatch rows throughout the existing owner. A
 -- publication and its audience commit together; a failed scan rolls both back.
 SELECT * INTO n FROM public.needs WHERE id=nid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 SELECT member_count INTO members FROM private.dispatch_publications_v1 WHERE need_id=nid;
 IF FOUND THEN RETURN members; END IF;
 IF n.status NOT IN ('PUBLISHED','SELECTION','ACTIVE') OR n.published_at IS NULL THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_READY' USING ERRCODE='55000'; END IF;
 IF private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') IS NOT TRUE
  AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') IS NOT TRUE THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_CLASSIFIED' USING ERRCODE='55000'; END IF;
 cats:=private.need_service_path_categories_v1(n.id);
 place_only:=n.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
  AND n.approx_geog IS NOT NULL AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') IS NOT TRUE;
 INSERT INTO private.dispatch_publications_v1(need_id,captured_revision,published_at)
 VALUES(n.id,n.revision,n.published_at);
 -- ONE statement snapshot spans every shared STABLE matcher dependency: saved
 -- services/modes/area, world, identity, opt-in, blocks and actual calendar.
 -- No per-batch mutable reread defines the original membership. No LIMIT,
 -- local/REMOTE preference, distance ordering, wave or business quota exists.
 INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id)
 SELECT n.id,p.account_id,p.id
 FROM public.app_profiles p
 LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=p.id
 WHERE p.kind='WORKER' AND p.profile_status='ACTIVE'
  AND (cats IS NULL OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
    WHERE m.worker_account_id=p.account_id AND m.active AND m.category_id=ANY(cats)))
  AND (NOT place_only OR pref.approximate_geog IS NULL
    OR extensions.ST_DWithin(pref.approximate_geog,n.approx_geog,300000.0)
    OR jsonb_array_length(private.worker_saved_areas_v1(p.account_id))>0)
  AND private.dispatch_current_candidate_admitted_v2(n.id,p.id)
  AND coalesce((private.match_detail(n.id,p.id)->>'dispatchEligible')::boolean,false);
 GET DIAGNOSTICS members=ROW_COUNT;
 UPDATE private.dispatch_publications_v1 SET member_count=members WHERE need_id=n.id;
 RETURN members;
END $function$;
REVOKE ALL ON FUNCTION private.capture_dispatch_publication_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid,pid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m
  JOIN public.app_profiles p ON p.id=m.worker_profile_id AND p.account_id=m.worker_account_id
  WHERE m.need_id=nid AND m.worker_profile_id=pid)
  AND private.dispatch_current_candidate_admitted_v2(nid,pid);
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid,p_limit integer)
RETURNS TABLE(pid uuid,uid uuid,detail jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c record; d jsonb; got integer:=0; lo uuid; n public.needs;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=nid;
 IF NOT FOUND OR p_limit IS NULL OR p_limit<1 THEN RETURN; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE need_id=nid) THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_MEMBERSHIP_MISSING' USING ERRCODE='55000'; END IF;
 SELECT od.worker_profile_id INTO lo FROM public.opportunity_deliveries od
 WHERE od.need_id=n.id AND od.need_revision=n.revision ORDER BY od.worker_profile_id DESC LIMIT 1;
 FOR c IN
  SELECT m.worker_profile_id AS pid,m.worker_account_id AS uid
  FROM private.dispatch_publication_members_v1 m
  JOIN public.app_profiles p ON p.id=m.worker_profile_id AND p.account_id=m.worker_account_id
  WHERE m.need_id=n.id AND (lo IS NULL OR m.worker_profile_id>lo)
   AND NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries od
     WHERE od.worker_account_id=m.worker_account_id AND od.need_id=n.id)
  ORDER BY m.worker_profile_id
 LOOP
  IF private.dispatch_cheap_candidate_admitted(n.id,c.pid) THEN
   d:=private.match_detail(n.id,c.pid);
   IF coalesce((d->>'dispatchEligible')::boolean,false) THEN
    pid:=c.pid;uid:=c.uid;detail:=d;RETURN NEXT;
    got:=got+1;EXIT WHEN got>=p_limit;
   END IF;
  END IF;
 END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      perform private.capture_dispatch_publication_v1(new.id);
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$
;

-- Synthetic performance fixture adapted from existing scripts/lab/load/seed.sql.
-- Bulk insertion alone bypasses triggers and uses synthetic signed-receipt shapes.
-- The measured matcher is the unchanged real native function graph. This is a
-- load measurement, NOT proof that the Auth/review/publish writers admitted data.
-- Enclosing transaction always ROLLBACKs. No emitter, provider or worker executes.
DO $m02_empty$ BEGIN IF EXISTS(SELECT 1 FROM auth.users) THEN
 RAISE EXCEPTION 'M02_MEASUREMENT_REQUIRES_EMPTY_LAB'; END IF; END $m02_empty$;
SET LOCAL session_replication_role=replica;
CREATE TEMP TABLE m02_bench_accounts ON COMMIT DROP AS
 SELECT n,md5('m02-bench-account-'||n)::uuid AS id,
 md5('m02-bench-requester-'||n)::uuid AS requester_profile_id,
 md5('m02-bench-worker-'||n)::uuid AS worker_profile_id
 FROM generate_series(0,1001) n;
CREATE TEMP TABLE m02_bench_category ON COMMIT DROP AS
 SELECT c.id,c.label,(SELECT max(catalog_version) FROM private.work_taxonomy_categories) AS catalog_version
 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE'
 AND EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'ON_SITE') w WHERE w.depth=0 AND w.mode_supported)
 ORDER BY c.id LIMIT 1;
DO $m02_catalog$ BEGIN IF (SELECT count(*) FROM m02_bench_category)<>1 THEN
 RAISE EXCEPTION 'M02_BENCHMARK_CATALOG_REQUIRED'; END IF; END $m02_catalog$;
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 SELECT id,'m02-'||n||'@benchmark.uskoci.invalid',now()-interval '200 days','{"adult_self_attested_v1":true}' FROM m02_bench_accounts;
INSERT INTO public.app_accounts(id,email,full_name,city,active_mode,onboarding_complete)
 SELECT id,'m02-'||n||'@benchmark.uskoci.invalid','Sintetička proba '||n,'Novi Sad','requester',true FROM m02_bench_accounts;
INSERT INTO public.app_profiles(id,account_id,kind,display_name,city,profile_status,operating_country_code)
 SELECT requester_profile_id,id,'REQUESTER','Sintetička proba '||n,'Novi Sad','ACTIVE','RS' FROM m02_bench_accounts;
INSERT INTO public.app_profiles(id,account_id,kind,display_name,city,profile_status,radius_km,operating_country_code,
 worker_dispatch_eligible_since,worker_dispatch_clock_source,skills)
 SELECT worker_profile_id,id,'WORKER','Sintetička proba '||n,'Novi Sad','ACTIVE',15,'RS',now()-interval '180 days','FIRST_ACTIVATION',ARRAY['Sintetička usluga']
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO public.worker_match_preferences(worker_profile_id,worker_account_id,timezone,approximate_lat,approximate_lng)
 SELECT worker_profile_id,id,'Europe/Belgrade',45.25,19.84 FROM m02_bench_accounts WHERE n>0;
INSERT INTO private.work_taxonomy_worker_capabilities(worker_account_id,category_id,confirmed_at,origin,updated_at)
 SELECT a.id,c.id,date_trunc('day',now())-interval '150 days','WORKER_CONFIRMED',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.taxonomy_confirmed_worker_modes_v1(worker_account_id,category_id,execution_scope,source_review_id,source_request_key,confirmed_at,active)
 SELECT a.id,c.id,'ON_SITE',md5('m02-bench-review-'||a.n)::uuid,md5('m02-bench-command-'||a.n)::uuid,date_trunc('day',now())-interval '150 days',true
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.worker_ai_saves(review_id,account_id,client_request_id,receipt,created_at)
 SELECT md5('m02-bench-review-'||n)::uuid,id,md5('m02-bench-command-'||n)::uuid,
 jsonb_build_object('saved',true,'authoritative',true,'profileStatus','ACTIVE','profileId',worker_profile_id),date_trunc('day',now())-interval '151 days'
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT a.id,md5('m02-bench-command-'||a.n)::uuid,'WORKER_CAPABILITY',md5('m02-bench-review-'||a.n)::uuid,
 repeat('a',64),repeat('b',64),'[]',c.catalog_version,
 jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(jsonb_build_object('categoryId',c.id,'mode','ON_SITE')))
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.work_taxonomy_worker_bindings_v1(owner_account_id,request_key,source_review_id,profile_id,catalog_version,result,bound_at)
 SELECT a.id,md5('m02-bench-command-'||a.n)::uuid,md5('m02-bench-review-'||a.n)::uuid,a.worker_profile_id,c.catalog_version,
 '{"status":"BOUND_WORKER_SERVICES_V2"}',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes,consent_source,confirmed_at)
 SELECT worker_profile_id,id,ARRAY['ON_SITE'],'EXPLICIT_PROFILE_REVIEW',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,category_id,
 approximate_city,approximate_area,approximate_lat,approximate_lng,schedule_kind,required_slots,mode,requester_price_rsd,price_basis,
 revision,published_at,created_at,execution_location_mode,task_country_code,task_timezone)
 SELECT md5('m02-bench-need')::uuid,a.id,a.requester_profile_id,'PUBLISHED','Sintetička proba SQL-M02','Izolovana proba performansi.','Usluga',c.id,
 'Novi Sad','',45.25,19.84,'FLEXIBLE',1,'MY_PRICE',1000,'TOTAL',1,now()-interval '1 minute',now()-interval '1 day','STATIONARY','RS','Europe/Belgrade'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n=0;
INSERT INTO public.need_geography(need_id,public_topology) VALUES
 (md5('m02-bench-need')::uuid,'{"mode":"STATIONARY","start":{"city":"Novi Sad"},"acceptsRemote":false}');
INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,catalog_version,reviewed_by_requester,source,classification_state)
 SELECT md5('m02-bench-need')::uuid,1,c.id,c.catalog_version,true,'AI_PROPOSED','CONFIRMED' FROM m02_bench_category c;
INSERT INTO private.work_taxonomy_need_skills(need_id,need_revision,category_id)
 SELECT md5('m02-bench-need')::uuid,1,id FROM m02_bench_category;
INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,created_at,expires_at)
 SELECT md5('m02-bench-need-review')::uuid,id,md5('m02-bench-conversation')::uuid,requester_profile_id,repeat('c',64),'{}','{}',now()-interval '5 days',now()+interval '1 day'
 FROM m02_bench_accounts WHERE n=0;
INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 SELECT md5('m02-bench-need-review')::uuid,id,md5('m02-bench-need-command')::uuid,md5('m02-bench-need')::uuid,1,'ACCEPTED'
 FROM m02_bench_accounts WHERE n=0;
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT a.id,md5('m02-bench-need-command')::uuid,'NEED_SERVICE',md5('m02-bench-need-review')::uuid,
 repeat('d',64),repeat('e',64),'[]',c.catalog_version,
 jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(jsonb_build_object('categoryId',c.id,'mode','ON_SITE')))
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n=0;
INSERT INTO private.work_taxonomy_need_bindings_v1(owner_account_id,request_key,source_review_id,need_id,need_revision,category_id,catalog_version,result)
 SELECT a.id,md5('m02-bench-need-command')::uuid,md5('m02-bench-need-review')::uuid,md5('m02-bench-need')::uuid,1,c.id,c.catalog_version,
 '{"status":"BOUND_NEED_REVISION_V2","executionScopes":["ON_SITE"]}'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n=0;
SET LOCAL session_replication_role=origin;
-- One enrolled profile lacks its confirmed active mode at publication. It
-- becomes relevant only after capture, reproducing the reported SQL-M02 race.
UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false
 WHERE worker_account_id=md5('m02-bench-account-1001')::uuid;
ANALYZE public.app_profiles,public.worker_match_preferences,private.work_taxonomy_worker_capabilities,
 private.taxonomy_confirmed_worker_modes_v1,private.worker_ai_saves,private.work_taxonomy_review_batches_v1,
 private.work_taxonomy_worker_bindings_v1,private.worker_execution_mode_choices;
CREATE TEMP TABLE m02_bench_result(result jsonb) ON COMMIT DROP;
DO $m02_measure$
DECLARE t timestamptz; elapsed numeric; members integer; expected integer;
BEGIN
 SELECT count(*) INTO expected FROM m02_bench_accounts WHERE n>0 AND n<1001;
 IF private.dispatch_current_candidate_admitted_v2(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1')::uuid) IS NOT TRUE
  OR coalesce((private.match_detail(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1')::uuid)->>'dispatchEligible')::boolean,false) IS NOT TRUE THEN
  RAISE EXCEPTION 'M02_BENCHMARK_INPUT_NOT_ADMITTED'; END IF;
 t:=clock_timestamp();members:=private.capture_dispatch_publication_v1(md5('m02-bench-need')::uuid);
 elapsed:=extract(epoch FROM clock_timestamp()-t)*1000;
 IF members<>expected THEN RAISE EXCEPTION 'M02_BENCHMARK_MEMBER_COUNT_MISMATCH %/%',members,expected; END IF;
 UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=true
  WHERE worker_account_id=md5('m02-bench-account-1001')::uuid;
 IF private.dispatch_current_candidate_admitted_v2(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1001')::uuid) IS NOT TRUE
  OR private.dispatch_cheap_candidate_admitted(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1001')::uuid) IS DISTINCT FROM false
  OR private.capture_dispatch_publication_v1(md5('m02-bench-need')::uuid)<>expected THEN
  RAISE EXCEPTION 'M02_POST_PUBLICATION_NEW_MEMBER_ADMITTED'; END IF;
 UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false
  WHERE worker_account_id=md5('m02-bench-account-1')::uuid;
 IF private.dispatch_cheap_candidate_admitted(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1')::uuid) IS DISTINCT FROM false THEN
  RAISE EXCEPTION 'M02_CURRENT_INELIGIBILITY_NOT_RECHECKED'; END IF;
 INSERT INTO m02_bench_result VALUES(jsonb_build_object('workers',expected,'members',members,'captureMs',elapsed,
  'lateServiceExcluded',true,'currentEligibilityRechecked',true,
  'scope','NATIVE_REAL_MATCHER_SYNTHETIC_RECEIPTS','device',false,'r13Qualified',false));
END $m02_measure$;
SELECT result AS m02_measurement FROM m02_bench_result;

DO $m02_report$ DECLARE metric jsonb; BEGIN
  SELECT result INTO STRICT metric FROM m02_bench_result;
  RAISE EXCEPTION USING ERRCODE='P0001',
   MESSAGE='M02_MEASUREMENT_ROLLBACK:'||metric::text,
   DETAIL='Expected diagnostic rollback after all probe assertions; no schema, fixture or runtime configuration change persists.';
 END $m02_report$;
