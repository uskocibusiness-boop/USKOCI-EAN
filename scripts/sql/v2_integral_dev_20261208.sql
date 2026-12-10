-- V2 integral DEV package, 08.12.2026 (owner: one final V2 architecture; DEV business data are test data).
-- Generated from the source candidates below in this exact order; only their source-only RAISE fences and outer
-- BEGIN/COMMIT are removed. Each candidate keeps its own exact DEV preimage checks. One atomic transaction.
-- Lab: supabase/postgres 17.6.1.054 loaded with the exact DEV public/private/rls_private schema and reference rows;
-- composition PASS, catalog transport decoded by the Edge typed path, R10 digests compute, generated rollback
-- restores the exact previous schema and catalog (scripts/sql/rollback_v2_integral_dev_20261208.sql).
BEGIN;
-- ===== ai12_retired_worker_profile_fields.candidate.sql =====
-- AI-12.3 — CANDIDATE ONLY; not deployed, not yet executed in a DB transaction.
-- Exact DEV preimages from leqcwgzvjsxugfgzdmth. No historical data deletion.
-- Retire availability writes and parsing; preserve V1 signed compatibility values read-only.

-- Fail closed inside the transaction: even a client which continues after an error cannot commit the following DDL.
-- This is a source specimen, NOT the coordinated, reviewed R10 migration.

DO $ai12_guard$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_save_worker_capacity(text,jsonb)'::regprocedure)) IS DISTINCT FROM '890754e50d39dc80e1f147a6d4037423' THEN RAISE EXCEPTION 'AI12_PREIMAGE_TEAM_WRITER'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_save_worker_capacity(text,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_TEAM_WRITER_ACL'; END IF;
  IF md5(pg_get_functiondef('private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM 'be02113a7793650154d3879aabf05dc1' THEN RAISE EXCEPTION 'AI12_PREIMAGE_PATCH'; END IF;
  IF md5(pg_get_functiondef('public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure)) IS DISTINCT FROM '5984312022e3362d53c07dcb67d06c3e' THEN RAISE EXCEPTION 'AI12_PREIMAGE_MANUAL_RPC'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_PREIMAGE_MANUAL_RPC_ACL'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM 'a741f7fd9e69d0b896549d56c1600ddb' THEN RAISE EXCEPTION 'AI12_PREIMAGE_REVIEW'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM '5f75564a521aa9ee0ed31d0215c4e0dd' THEN RAISE EXCEPTION 'AI12_PREIMAGE_CONFIRMED'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'e7a7cbbdd2ecc3c0509d80300718d92b' THEN RAISE EXCEPTION 'AI12_PREIMAGE_SAVE'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_availability(text,jsonb)'::regprocedure)) IS DISTINCT FROM '1e7f417bb69e334305366ded32cad4ad' THEN RAISE EXCEPTION 'AI12_PREIMAGE_WRITER'; END IF;
  IF md5(pg_get_functiondef('private.normalize_worker_ai_availability(uuid,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '9b5065e302cf16fd4c53ee0a80d68a64' THEN RAISE EXCEPTION 'AI12_PREIMAGE_NORMALIZER'; END IF;
END;
$ai12_guard$;

CREATE OR REPLACE FUNCTION public.rpc_patch_worker_ai(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; next_candidate jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 -- Only the account-name synchronization remains a manual draft operation.
 if jsonb_typeof(p_patch) is distinct from 'object' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 if p_patch-'displayName'<>'{}'::jsonb or jsonb_typeof(p_patch->'displayName') is distinct from 'string'
    or length(btrim(p_patch->>'displayName'))<1 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 next_candidate:=private.worker_ai_patch(s.candidate,p_patch,s.profile_id,s.account_id,true);
 if next_candidate<>s.candidate then update private.worker_ai_sessions set candidate=next_candidate,provider_capacity_draft=private.worker_provider_capacity_draft_next_v1(s.provider_capacity_draft,next_candidate->'skills','{"services":[]}'::jsonb,'[]'::jsonb,null),revision=revision+1 where conversation_id=p_conversation_id; end if;
 return private.worker_ai_document(p_conversation_id);
end $function$;

CREATE OR REPLACE FUNCTION private.worker_ai_patch(base jsonb, patch jsonb, pid uuid, aid uuid, manual boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb:=base; k text; v jsonb; loc jsonb; item jsonb;
begin
 if jsonb_typeof(patch) is distinct from 'object' or octet_length(patch::text)>262144
  or patch-array['displayName','bio','skills','location','workAreas']<>'{}'::jsonb
 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 -- Authenticated manual patching cannot attest geocoder output. Only the
 -- service-only completed-turn RPC may submit already-resolved workAreas.
 if manual and patch?'workAreas' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 foreach k in array array['displayName','bio'] loop
  if not patch?k then continue; end if; v:=patch->k;
  if jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>(case k when 'displayName' then 160 else 4000 end)
   or (case when k='bio' then regexp_replace(v#>>'{}',E'[\n\r\t]','','g') else v#>>'{}' end) ~ '[[:cntrl:]]' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,array[k],to_jsonb(btrim(v#>>'{}')));
 end loop;
 foreach k in array array['skills'] loop
  if not patch?k then continue; end if; v:=patch->k;
  if jsonb_typeof(v) is distinct from 'array' or jsonb_array_length(v)>50 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  if exists(select 1 from jsonb_array_elements(v) x where jsonb_typeof(x) is distinct from 'string'
    or length(btrim(x#>>'{}')) not between 1 and 500 or (x#>>'{}') ~ '[[:cntrl:]]')
  then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,array[k],v);
 end loop;
 if patch?'workAreas' then
  v:=private.validate_worker_areas_v1(patch->'workAreas');
  result:=jsonb_set(result,'{workAreas}',v);
 end if;
 if patch?'location' then
  v:=patch->'location';
  if jsonb_typeof(v) is distinct from 'object' or v-array['operatingCountryCode','city','radiusKm','approximatePosition']<>'{}'::jsonb
   or (not manual and v?'approximatePosition') then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  loc:=base->'location'||v;
  if jsonb_typeof(loc->'city') is distinct from 'string' or length(btrim(loc->>'city'))>160
   or (loc->>'city') ~ '[[:cntrl:]]' or jsonb_typeof(loc->'radiusKm') is distinct from 'number'
   or (loc->>'radiusKm') !~ '^([1-9]|[1-9][0-9]|1[0-9][0-9]|200)$' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  if loc->'operatingCountryCode'<>'null'::jsonb then perform private.require_location_country(loc->'operatingCountryCode'); end if;
  if (v?'city' and v->'city' is distinct from base#>'{location,city}') or
     (v?'operatingCountryCode' and v->'operatingCountryCode' is distinct from base#>'{location,operatingCountryCode}') then
   if not(manual and v?'approximatePosition') then loc:=jsonb_set(loc,'{approximatePosition}','null'); end if;
  end if;
  if loc->'approximatePosition'<>'null'::jsonb then
   item:=loc->'approximatePosition';
   if jsonb_typeof(item) is distinct from 'object' or item-array['latitude','longitude']<>'{}'::jsonb
    or jsonb_typeof(item->'latitude') is distinct from 'number' or jsonb_typeof(item->'longitude') is distinct from 'number'
   then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
   if (item->>'latitude')::numeric not between -90 and 90 or (item->>'longitude')::numeric not between -180 and 180
    or (item->>'latitude')::numeric*500<>round((item->>'latitude')::numeric*500)
    or (item->>'longitude')::numeric*500<>round((item->>'longitude')::numeric*500) then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  end if;
  result:=jsonb_set(result,'{location}',loc);
 end if;
 return result;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_source text;v_hints jsonb;v_modes jsonb:='[]'::jsonb;v_item jsonb;v_projection jsonb;
 v_context jsonb;v_retained jsonb:='[]'::jsonb;v_plans jsonb:='[]'::jsonb;v_one jsonb;v_saved_item jsonb;v_plan jsonb;
 v_version bigint;v_fingerprint text;
 v_initial jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- AI-12: frozen V1 legacy values are read-only, never normalized or edited.
 if exists(select 1 from unnest(array['tools','vehicles','licenses','teamCapacity','availability']) as retired(key)
   where s.candidate->retired.key is distinct from v_initial->retired.key)
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 select * into r from private.worker_ai_reviews where conversation_id=p_conversation_id and revision=s.revision
  and envelope->>'equipmentPolicy'='PRESERVE_LEGACY_NO_WRITE_V1'
  and not (p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2)
  and base_hash=s.base_hash and envelope->'activate'=to_jsonb(p_activate) and expires_at>clock_timestamp()
  and s.revision>0 -- untouched sessions revalidate saved consent on every review
  and envelope->>'classificationState'='READY'
  and envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
  order by created_at desc limit 1;
 -- Recompute capacity from current owned declarations, never reuse a legacy
 -- or stale capacity review solely by candidate revision.
 if found then null; end if;
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Use only hints bound to the authenticated worker, this conversation, and
 -- the exact CURRENT candidate/revision/base_hash. They are suggestions only.
 v_source:=encode(extensions.digest(
   convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex');
 select h.proposals into v_hints from private.work_taxonomy_turn_hints_resolved_v1 h
 where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
   and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
   and h.catalog_version=(select catalog_version from private.work_taxonomy_control where singleton=true)
 order by h.created_at desc,h.id desc limit 1;
 if jsonb_typeof(v_hints)='array' then
   for v_item in select value from jsonb_array_elements(v_hints) loop
     if v_item->>'mode' in ('ON_SITE','REMOTE')
       and v_item->>'action' in ('REUSE_EXISTING','REUSE_ALIAS','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH') then
       v_modes:=v_modes||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode'));
     end if;
   end loop;
 end if;

 -- Reuse only independently bound, unchanged services from this owner's
 -- current profile. Any current hint for a service (including invalid/null
 -- modes or actions) takes precedence and prevents silent old-mode fallback.
 perform 1 from private.work_taxonomy_worker_bindings_v1 binding
   where binding.owner_account_id=auth.uid() and binding.profile_id=s.profile_id for share;
 perform 1 from private.worker_execution_mode_choices choice
   where choice.worker_profile_id=s.profile_id for share;
 perform 1 from private.taxonomy_confirmed_worker_modes_v1 mode
   where mode.worker_account_id=auth.uid() for share;
 perform 1 from private.work_taxonomy_worker_capabilities capability
   where capability.worker_account_id=auth.uid() for share;
 v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
 -- An untouched new session may also reuse the current DRAFT Save witness
 -- validated by context. Any user turn/edit or hint excludes this fallback.
 for v_item in select value from jsonb_array_elements((v_context->'savedServices')||
   case when s.revision=0 and s.candidate=private.worker_ai_initial(auth.uid())
     and not exists(select 1 from private.worker_ai_turns t where t.conversation_id=p_conversation_id)
     and not exists(select 1 from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.account_id=auth.uid() and h.conversation_id=p_conversation_id)
   then v_context->'draftServices' else '[]'::jsonb end) loop
   if not exists(select 1 from jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
     where private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
   and not exists(
     -- Absence in the newest turn cannot undo a prior explicit change in this
     -- conversation. A stale proposal may prevent fallback, never grant it.
     select 1 from (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and h.source_fingerprint is distinct from v_source
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
       order by h.created_at desc,h.id desc limit 1) previous
     where exists(select 1 from jsonb_array_elements(previous.proposals) p
       where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
       and (p->>'action' is distinct from 'REUSE_EXISTING' or not exists(
         select 1 from jsonb_array_elements(v_context->'savedServices') saved
         where saved->>'service'=v_item->>'service' and saved->>'mode'=p->>'mode'
           and saved->>'categoryId'=p->>'categoryId' and saved->'handoff' is not distinct from p->'handoff')))
     or exists(select 1 from jsonb_array_elements(v_context->'savedServices') saved
       where saved->>'service'=v_item->>'service' and not exists(
         select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
           and saved->>'mode'=p->>'mode' and saved->>'categoryId'=p->>'categoryId'
           and saved->'handoff' is not distinct from p->'handoff')))
   then
     v_modes:=v_modes||jsonb_build_array(jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode'));
     v_retained:=v_retained||jsonb_build_array(v_item);
   end if;
 end loop;
 select coalesce(jsonb_agg(m.value ORDER BY skill.ord,m.value->>'mode'),'[]'::jsonb) into v_modes
 from jsonb_array_elements(v_modes) m(value) join jsonb_array_elements(s.candidate->'skills') with ordinality skill(value,ord)
   on skill.value=to_jsonb(m.value->>'service');
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 if v_projection->>'status' in ('READY','PENDING_CLASSIFICATION') and v_retained<>'[]'::jsonb then
   select catalog_version into v_version from private.work_taxonomy_control where singleton;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   -- Existing per-service projection validates every new plan. Only a verified
   -- saved semantic ID may fill a missing old synonym, without a new model call.
   for v_item in select value from jsonb_array_elements(v_modes) loop
     v_one:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',
       jsonb_build_array(v_item->>'service'),jsonb_build_array(v_item),auth.uid(),p_conversation_id);
     select value into v_saved_item from jsonb_array_elements(v_retained) x(value)
       where value->>'service'=v_item->>'service' and value->>'mode'=v_item->>'mode';
     if v_one->>'status'='READY' then
       v_plan:=v_one#>'{classificationCandidates,0}';
       if v_saved_item is not null and v_plan->>'categoryId' is distinct from v_saved_item->>'categoryId' then
         v_plans:='[]'::jsonb;exit;
       end if;
     elsif v_one->>'status'='PENDING_CLASSIFICATION' and v_saved_item is not null then
       select jsonb_build_object('action','REUSE_EXISTING','service',v_item->>'service','mode',v_item->>'mode',
         'categoryId',c.id,'categoryLabel',c.label,'categoryParentId',c.parent_id,
         'reason','Previously signed and saved service identity','catalogVersion',v_version)
       into v_plan from private.work_taxonomy_categories c where c.id::text=v_saved_item->>'categoryId'
         and c.state='ESTABLISHED' and private.taxonomy_category_path_valid_v1(c.id)
         and private.taxonomy_risk_triage_v1(v_item->>'service')='LOW_RISK_CANDIDATE'
         and private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE';
       if v_plan is null then v_plans:='[]'::jsonb;exit;end if;
     else v_plans:='[]'::jsonb;exit;end if;
     if v_saved_item ? 'handoff' then v_plan:=v_plan||jsonb_build_object('handoff',v_saved_item->'handoff');end if;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   end loop;
   if jsonb_array_length(v_plans)=jsonb_array_length(v_modes) and pg_column_size(v_plans)<=16000
      and v_version=(select catalog_version from private.work_taxonomy_control where singleton)
      and v_fingerprint=private.taxonomy_admission_fingerprint_v1() then
     v_projection:=v_projection||jsonb_build_object('status','READY','classificationCandidates',v_plans,
       'reviewedServiceModes',v_modes,'visibleServices',v_modes,
       'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
   else v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',s.candidate->'skills','[]'::jsonb);end if;
 end if;
 -- A projected mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and private.worker_remote_review_ready_v1(doc) IS NOT TRUE
    and (doc->>'classificationState'='READY'
      and jsonb_array_length(private.validate_worker_areas_v1(
        coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_modes jsonb;v_projection jsonb;v_ordinary jsonb;v_context jsonb;
 v_initial jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- AI-12: frozen V1 legacy values are read-only, never normalized or edited.
 if exists(select 1 from unnest(array['tools','vehicles','licenses','teamCapacity','availability']) as retired(key)
   where s.candidate->retired.key is distinct from v_initial->retired.key)
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 select * into r from private.worker_ai_reviews where conversation_id=p_conversation_id and revision=s.revision
  and envelope->>'equipmentPolicy'='PRESERVE_LEGACY_NO_WRITE_V1'
  and not (p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2)
  and base_hash=s.base_hash and envelope->'activate'=to_jsonb(p_activate) and expires_at>clock_timestamp()
  and envelope->>'classificationState'='READY'
  and envelope->'reviewedServiceModes'=p_selected_modes
  and envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
  order by created_at desc limit 1;
 -- Recompute capacity from current owned declarations, never reuse a legacy
 -- or stale capacity review solely by candidate revision.
 if found then null; end if;
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Reject missing or unbounded selections. Never infer a mode from skills,
 -- location, model hints or the global worker execution-mode default.
 IF jsonb_typeof(p_selected_modes) IS DISTINCT FROM 'array'
 OR jsonb_array_length(p_selected_modes) NOT BETWEEN 1 AND 24
 OR pg_column_size(p_selected_modes)>8000
 THEN RAISE EXCEPTION 'WORKER_EXPLICIT_MODES_INVALID' USING errcode='22023'; END IF;
 v_modes:=p_selected_modes;
 -- Exact/alias reuse or a validated new child. The signed review contains the
 -- proposed parent and full path, which the owner sees before saving.
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 -- Selecting a mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 -- Reuse the ordinary owner's fresh signed continuity only for the identical
 -- complete selection. A changed mode, stale source/catalog or unresolved plan
 -- must continue through this explicit selection's original result.
 if v_projection->>'status'='PENDING_CLASSIFICATION' then
   v_ordinary:=public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate);
   if v_ordinary->>'classificationState'='READY' and v_ordinary->'canAccept'='true'::jsonb
      and v_ordinary->'reviewedServiceModes'=p_selected_modes then
     return v_ordinary;
   end if;
 end if;
 v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and private.worker_remote_review_ready_v1(doc) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; cmd private.worker_ai_saves; p public.app_profiles; value jsonb; receipt jsonb; v_checked jsonb; v_batch jsonb; v_binding jsonb;
 v_application public.marketplace_responses; v_task public.needs; v_marker text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into s from private.worker_ai_sessions where conversation_id=r.conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into cmd from private.worker_ai_saves where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
 select * into cmd from private.worker_ai_saves where review_id=r.id;
 if found then
  IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'='BOUND_WORKER_SERVICES')
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   v_marker:='APPLICATION_SERVICE:'||v_application.id::text||':'||v_application.current_version::text;
   IF v_application.need_id IS DISTINCT FROM v_task.id
     OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
       WHERE plan->>'reason'=v_marker)
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb or s.safety in ('BLOCK','REVIEW')
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->'classificationCatalogVersion' IS DISTINCT FROM
    (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR r.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 12
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 v_checked:=private.worker_provider_capacity_review_v1(auth.uid(),s.conversation_id,r.envelope-'displayedContentDigest');
 IF v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_checked->'reviewedProviderCapacities' IS DISTINCT FROM r.envelope->'reviewedProviderCapacities'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- WPP01: legacy keys stay on the wire, but may not request a retired-field change.
 -- Compare the reviewed values exactly with the locked current profile (or bootstrap
 -- defaults). Never silently discard a change the owner just reviewed.
 if value->'tools' is distinct from coalesce(to_jsonb(p.tools),'[]'::jsonb)
  or value->'vehicles' is distinct from coalesce(to_jsonb(p.vehicles),'[]'::jsonb)
  or value->'licenses' is distinct from coalesce(to_jsonb(p.licenses),'[]'::jsonb)
  or value->'teamCapacity' is distinct from to_jsonb(coalesce(p.team_capacity,1))
  or value->'availability' is distinct from private.worker_ai_initial(auth.uid())->'availability'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is null then
  insert into public.app_profiles(id,account_id,kind,display_name,bio,skills)
  values(s.profile_id,auth.uid(),'WORKER',value->>'displayName',value->>'bio',
   array(select jsonb_array_elements_text(value->'skills'))) returning * into p;
 else
  update public.app_profiles set display_name=value->>'displayName',bio=value->>'bio',
   skills=array(select jsonb_array_elements_text(value->'skills')) where id=p.id;
 end if;
 if value->'location'<>private.worker_location_document(p.id)-array['profileId','accountId','revision'] then
  perform public.rpc_save_worker_location(private.worker_location_document(p.id)->>'revision',value->'location',true);
 end if;
 -- WPP01: preserve existing deprecated capacity; new profiles use the stored default.
 if (r.envelope->>'activate')::boolean then perform private.complete_worker_profile_v1(p.id,r.id,p_displayed_digest); end if;
 update public.ai_conversations set status='COMPLETED',completed_at=clock_timestamp() where id=s.conversation_id;
 receipt:=jsonb_build_object('reviewId',r.id,'conversationId',s.conversation_id,'accountId',auth.uid(),'profileId',p.id,
  'profileStatus',(select profile_status from public.app_profiles where id=p.id),'saved',true,'authoritative',true);
 insert into private.worker_ai_saves(review_id,account_id,client_request_id,receipt) values(r.id,auth.uid(),p_client_request_id,receipt);
 -- All profile changes, existing catalog admission, canonical binding,
 -- declaration ledger trigger and receipt are ONE transaction. Any failure
 -- rolls back even the preceding profile writes and the outbox receipt.
 v_batch:=public.rpc_taxonomy_commit_reviewed_batch_service(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id,r.envelope->'classificationCandidates');
 IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED' THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM 'BOUND_WORKER_SERVICES'
 OR v_binding->>'workerProfileId' IS DISTINCT FROM p.id::text
 OR v_binding->'serviceModeCount' IS DISTINCT FROM to_jsonb(jsonb_array_length(r.envelope->'reviewedServiceModes'))
 THEN RAISE EXCEPTION 'WORKER_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- Do not rely solely on a binding receipt or the presence of a trigger.
 -- Every exact reviewed service must now have its confirmed declaration.
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
  LEFT JOIN LATERAL (
   SELECT min(i->>'categoryId') AS category_id
   FROM jsonb_array_elements(v_batch->'items') i
   WHERE i->>'service'=d->>'service'
   HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT i->>'categoryId')=1
     AND count(i->>'categoryId')=count(*)
  ) b ON true
  WHERE b.category_id IS NULL OR
    private.provider_service_capacity_snapshot_v1(auth.uid(),b.category_id::uuid)->>'capacity'
      IS DISTINCT FROM d->>'capacity'
 ) THEN RAISE EXCEPTION 'WORKER_CAPACITY_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- An existing outbox item can only replay the exact committed binding.
 -- Match requeue occurs after the authoritative mode and capacity writes.
 IF receipt->>'profileStatus'='ACTIVE' THEN PERFORM private.requeue_open_needs_for_worker_v5(auth.uid()); END IF;
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_availability(p_expected_revision text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$
begin
  raise exception 'WORKER_AVAILABILITY_RETIRED' using errcode='55000';
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_capacity(p_expected_revision text, p_team_capacity jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'WORKER_TEAM_CAPACITY_RETIRED' using errcode='55000';
end;
$function$;

-- No remaining routine may invoke the old normalizer. RESTRICT protects catalog dependencies.
DO $ai12_no_refs$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname IN ('public','private') AND p.oid<>'private.normalize_worker_ai_availability(uuid,uuid,jsonb)'::regprocedure
   AND p.prosrc ~* '\mnormalize_worker_ai_availability\M') THEN
   RAISE EXCEPTION 'AI12_NORMALIZER_STILL_REFERENCED';
 END IF;
END;
$ai12_no_refs$;
DROP FUNCTION private.normalize_worker_ai_availability(uuid,uuid,jsonb) RESTRICT;
DO $ai12_guard$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_save_worker_capacity(text,jsonb)'::regprocedure)) IS DISTINCT FROM '6d9b532c25c672c715722844bf8fcbd5' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_TEAM_WRITER'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_save_worker_capacity(text,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_TEAM_WRITER_ACL'; END IF;
  IF md5(pg_get_functiondef('private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM '8535434122e3f35070bdeb7b485c6f7d' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_PATCH'; END IF;
  IF md5(pg_get_functiondef('public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure)) IS DISTINCT FROM 'a06686ee34ffd31efdf2904f3559c8a8' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_MANUAL_RPC'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_MANUAL_RPC_ACL'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM '679eb08e23bb7f5624f22011d7ea68e8' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_REVIEW'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM '2e26115165477919b681c1c7b911ed64' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_CONFIRMED'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'a22c89ea51142ec3c09ae0bc22ae3eda' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_SAVE'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_availability(text,jsonb)'::regprocedure)) IS DISTINCT FROM 'e86abfee414e3ef314a5d68574b76067' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_WRITER'; END IF;
END;
$ai12_guard$;

-- Isolated database assertions (no user records, no data writes).
DO $ai12_test$
DECLARE base jsonb:='{"bio":"pre","availability":{"legacy":true},"tools":[],"vehicles":[],"licenses":[],"teamCapacity":1}'::jsonb;
        result jsonb; key text;
BEGIN
 result:=private.worker_ai_patch(base,'{"bio":"posle"}'::jsonb,null,null,false);
 IF result IS DISTINCT FROM jsonb_set(base,'{bio}','"posle"'::jsonb) THEN
   RAISE EXCEPTION 'AI12_BIO_OR_LEGACY_DATA_CHANGED';
 END IF;
 FOREACH key IN ARRAY ARRAY['availability','tools','vehicles','licenses','teamCapacity'] LOOP
   BEGIN
     PERFORM private.worker_ai_patch(base,jsonb_build_object(key,'{}'::jsonb),null,null,true);
     RAISE EXCEPTION 'AI12_RETIRED_PATCH_ACCEPTED_%',key;
   EXCEPTION WHEN invalid_parameter_value THEN NULL;
   END;
 END LOOP;
 BEGIN
   PERFORM public.rpc_save_worker_availability(null,null);
   RAISE EXCEPTION 'AI12_RETIRED_WRITER_ACCEPTED';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN
   IF SQLERRM<>'WORKER_AVAILABILITY_RETIRED' THEN RAISE; END IF;
 END;
 BEGIN
   PERFORM public.rpc_save_worker_capacity(null,null);
   RAISE EXCEPTION 'AI12_RETIRED_TEAM_WRITER_ACCEPTED';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN
   IF SQLERRM<>'WORKER_TEAM_CAPACITY_RETIRED' THEN RAISE; END IF;
 END;
 IF to_regprocedure('private.normalize_worker_ai_availability(uuid,uuid,jsonb)') IS NOT NULL THEN
   RAISE EXCEPTION 'AI12_NORMALIZER_NOT_REMOVED';
 END IF;
END;
$ai12_test$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai12_dead_private_routines.candidate.sql =====
-- SOURCE-ONLY: dependency/rollback specimen, not a deployable migration.

DO $ai12_preflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.expire_urgent(timestamp with time zone)'))) IS DISTINCT FROM '9f720db8ba5ada342cdf657db28f64cf' OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.expire_urgent(timestamp with time zone)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.expire_urgent(timestamp with time zone)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'AI12_PREIMAGE_DRIFT_expire_urgent'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)'))) IS DISTINCT FROM 'd9b0aae8d18217052fba973b09b55402' OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'AI12_PREIMAGE_DRIFT_schedule_fit'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)'))) IS DISTINCT FROM '5d30dd29fb24788be980b7a54879334f' OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'AI12_PREIMAGE_DRIFT_worker_available_periods'; END IF;
  IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE p.prokind IN ('f','p') AND n.nspname NOT IN ('pg_catalog','information_schema') AND p.prosrc ~* '\m(expire_urgent|schedule_fit|worker_available_periods)\M' AND p.oid NOT IN ('private.expire_urgent(timestamp with time zone)'::regprocedure,'private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure,'private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure)) THEN RAISE EXCEPTION 'AI12_UNEXPECTED_ROUTINE_CALLER'; END IF;
  IF EXISTS(SELECT 1 FROM cron.job WHERE command ~* '\m(expire_urgent|schedule_fit|worker_available_periods)\M') THEN RAISE EXCEPTION 'AI12_UNEXPECTED_CRON_CALLER'; END IF;
END;
$ai12_preflight$;
DROP FUNCTION private.expire_urgent(timestamp with time zone) RESTRICT;
DROP FUNCTION private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text) RESTRICT;
DROP FUNCTION private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text) RESTRICT;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai13_catalog_structure_v2.candidate.sql =====
-- AI-13.5 SOURCE ONLY. Existing canonical table, no parallel catalog.
-- No live data conversion, no API promotion, no new matching grants.

ALTER TABLE private.work_taxonomy_categories ADD COLUMN node_kind text;
ALTER TABLE private.work_taxonomy_categories ADD CONSTRAINT taxonomy_node_kind_v2_check
 CHECK (node_kind IS NULL OR (node_kind IN ('ROOT','GROUP','SERVICE')
   AND ((node_kind='ROOT')=(parent_id IS NULL))));
-- Null allows historical rows to remain readable by V1 until a coordinated
-- conversion. V2 refuses ANY untyped established row; never infer kind.
CREATE UNIQUE INDEX taxonomy_established_root_v2_idx
 ON private.work_taxonomy_categories ((1))
 WHERE state='ESTABLISHED' AND node_kind='ROOT';
CREATE INDEX taxonomy_established_parent_v2_idx
 ON private.work_taxonomy_categories(parent_id,id) WHERE state='ESTABLISHED';

CREATE FUNCTION private.taxonomy_catalog_snapshot_v2()
 RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_root uuid; v_count bigint; v_reached bigint; v_nodes jsonb; v_snapshot jsonb;
BEGIN
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
 IF v_version IS NULL OR v_version NOT BETWEEN 1 AND 9007199254740991 THEN
  RAISE EXCEPTION 'CATALOG_V2_VERSION_INVALID' USING ERRCODE='55000'; END IF;
 SELECT count(*) INTO v_count FROM private.work_taxonomy_categories WHERE state='ESTABLISHED';
 IF v_count NOT BETWEEN 1 AND 100000 OR EXISTS(
  SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED'
   AND (c.node_kind IS NULL OR c.label<>btrim(c.label) OR char_length(c.label) NOT BETWEEN 3 AND 120
    OR c.label~'[[:cntrl:]]' OR c.label~'^[[:space:]]|[[:space:]]$' OR lower(c.label) IN ('ostalo','остало')
    OR (c.node_kind='SERVICE') IS DISTINCT FROM EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id))) THEN
  RAISE EXCEPTION 'CATALOG_V2_NODE_INVALID' USING ERRCODE='55000'; END IF;
 SELECT id INTO v_root FROM private.work_taxonomy_categories
 WHERE state='ESTABLISHED' AND node_kind='ROOT' AND parent_id IS NULL;
 IF v_root IS NULL OR (SELECT count(*) FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND parent_id IS NULL)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_ROOT_INVALID' USING ERRCODE='55000'; END IF;
 WITH RECURSIVE reachable(id) AS (
  SELECT v_root UNION
  SELECT c.id FROM reachable r JOIN private.work_taxonomy_categories c
    ON c.parent_id=r.id AND c.state='ESTABLISHED'
 ) SELECT count(*) INTO v_reached FROM reachable;
 IF v_reached<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_DISCONNECTED' USING ERRCODE='55000'; END IF;
 SELECT jsonb_agg(jsonb_build_object(
   'id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label,
   'modes',coalesce((SELECT jsonb_agg(m.execution_scope ORDER BY m.execution_scope COLLATE "C")
    FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id),'[]'::jsonb)
  ) ORDER BY c.id) INTO v_nodes
 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED';
 IF octet_length(v_nodes::text)>4194304 THEN
  RAISE EXCEPTION 'CATALOG_V2_TOO_LARGE' USING ERRCODE='54000'; END IF;
 v_snapshot:=jsonb_build_object('version',v_version,'rootId',v_root,'nodes',v_nodes);
 -- One deterministic, server-owned binding over the complete typed snapshot.
 -- Stable node/mode order above; the PostgreSQL JSONB representation is the
 -- canonical byte sequence for this contract. Consumers treat it as opaque.
 RETURN jsonb_build_object('schema','CATALOG_TREE_V2','snapshot',v_snapshot,
  'catalogFingerprint',encode(sha256(convert_to(v_snapshot::text,'UTF8')),'hex'));
END
$function$;

-- IDs and direct modes only. No global aliases, no worker consent, no eligibility.
-- Walk through GROUP nodes; stop only at root, not at an arbitrary depth.
CREATE FUNCTION private.taxonomy_service_path_witness_v2(p_category_id uuid,p_scope text)
 RETURNS TABLE(category_id uuid,depth integer,mode_supported boolean,path_fingerprint text)
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE chain(id,parent_id,node_kind,d,visited,path_doc) AS (
   SELECT c.id,c.parent_id,c.node_kind,0,ARRAY[c.id],
    jsonb_build_array(jsonb_build_object('id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label))
   FROM private.work_taxonomy_categories c
   WHERE c.id=p_category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
    AND p_scope IN ('ON_SITE','REMOTE') AND EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id AND m.execution_scope=p_scope)
   UNION ALL
   SELECT p.id,p.parent_id,p.node_kind,c.d+1,c.visited||p.id,
    c.path_doc||jsonb_build_array(jsonb_build_object('id',p.id,'parentId',p.parent_id,'kind',p.node_kind,'label',p.label))
   FROM chain c JOIN private.work_taxonomy_categories p ON p.id=c.parent_id
    AND p.state='ESTABLISHED' AND p.node_kind IS NOT NULL
   WHERE NOT p.id=ANY(c.visited)
 ), valid AS (
   SELECT 1 FROM chain WHERE node_kind='ROOT' AND parent_id IS NULL
 )
 SELECT c.id,c.d,EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
  WHERE m.category_id=c.id AND m.execution_scope=p_scope),
  encode(sha256(convert_to(jsonb_build_object('mode',p_scope,'path',c.path_doc)::text,'UTF8')),'hex')
 FROM chain c WHERE c.node_kind='SERVICE' AND EXISTS(SELECT 1 FROM valid)
 ORDER BY c.d
$function$;

-- Compatibility projection for existing structural consumers. The path
-- walker above is the sole ancestry mechanism in the V2 candidate.
CREATE FUNCTION private.taxonomy_service_ancestors_v2(p_category_id uuid,p_scope text)
 RETURNS TABLE(category_id uuid,depth integer,mode_supported boolean)
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT w.category_id,w.depth,w.mode_supported
 FROM private.taxonomy_service_path_witness_v2(p_category_id,p_scope) w
 ORDER BY w.depth
$function$;

-- Snapshot the exact directional coverage of the explicitly reviewed
-- service and mode. Unrelated catalog version changes do not invalidate it.
-- A later new/reparented/renamed service has no matching witness until review.
CREATE FUNCTION private.taxonomy_review_scope_witness_v2(p_source_id uuid,p_scope text)
 RETURNS jsonb
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE descendants(id) AS (
  SELECT c.id FROM private.work_taxonomy_categories c
  WHERE c.id=p_source_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
   AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
    WHERE m.category_id=c.id AND m.execution_scope=p_scope)
  UNION
  SELECT c.id FROM descendants d JOIN private.work_taxonomy_categories c
   ON c.parent_id=d.id AND c.state='ESTABLISHED' AND c.node_kind IS NOT NULL
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('categoryId',d.id,'pathFingerprint',w.path_fingerprint)
  ORDER BY d.id),'[]'::jsonb)
 FROM descendants d CROSS JOIN LATERAL private.taxonomy_service_path_witness_v2(d.id,p_scope) w
 WHERE w.category_id=p_source_id AND w.mode_supported
$function$;

REVOKE ALL ON FUNCTION private.taxonomy_service_path_witness_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.taxonomy_review_scope_witness_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

REVOKE ALL ON FUNCTION private.taxonomy_catalog_snapshot_v2() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.taxonomy_service_ancestors_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

-- AI-13.9: use the existing taxonomy control-row writer fence. This guard
-- MUST be called inside the owned Save transaction after its ownership and
-- idempotency checks and before catalog changes; all catalog writers must
-- take the same control lock before mutation. No direct RPC or grant.
CREATE FUNCTION private.taxonomy_lock_bound_catalog_v2(p_version bigint,p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_envelope jsonb;
BEGIN
 IF p_version IS NULL OR p_version NOT BETWEEN 1 AND 9007199254740991
   OR p_fingerprint IS NULL OR p_fingerprint !~ '^[0-9a-f]{64}$' THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version IS DISTINCT FROM p_version THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_STALE' USING ERRCODE='40001';
 END IF;
 -- VOLATILE caller takes a fresh snapshot after obtaining the row lock.
 -- This is not a signature or proof of consent; those gates stay separate.
 v_envelope:=private.taxonomy_catalog_snapshot_v2();
 IF (v_envelope->'snapshot'->>'version')::bigint IS DISTINCT FROM p_version
   OR v_envelope->>'catalogFingerprint' IS DISTINCT FROM p_fingerprint THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_STALE' USING ERRCODE='40001';
 END IF;
 RETURN v_envelope;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_lock_bound_catalog_v2(bigint,text) FROM PUBLIC,anon,authenticated,service_role;


-- AI-14.1: structural preflight for the complete V2 capture. The caller
-- MUST obtain expected slots independently from owned reviewed business
-- facts. This function grants no consent, does not sign or persist anything.
-- Keep the existing owned transaction, digest, expiry and replay gates.
CREATE FUNCTION private.taxonomy_validate_capture_v2(p_capture jsonb,p_purpose text,p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_env jsonb; v_version bigint; v_fp text; v_p jsonb; v_slot jsonb;
 v_seen jsonb:='[]'; v_expected jsonb:='[]'; v_identities jsonb:='{}';
 v_reverse jsonb:='{}'; v_new_keys jsonb:='{}'; v_identity jsonb;
 v_node jsonb; v_parent jsonb; v_part jsonb; v_prefix jsonb; v_last jsonb;
 v_action text; v_service text; v_mode text; v_key text; v_existing boolean;
 v_count integer;
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
  OR jsonb_typeof(p_capture) IS DISTINCT FROM 'object'
  OR NOT (p_capture ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
  OR p_capture-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'
  OR p_capture->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
  OR p_capture->>'purpose' IS DISTINCT FROM p_purpose
  OR jsonb_typeof(p_capture->'catalogVersion') IS DISTINCT FROM 'number'
  OR (p_capture->>'catalogVersion') !~ '^[1-9][0-9]{0,15}$'
  OR jsonb_typeof(p_capture->'catalogFingerprint') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_capture->'proposals') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_expected) IS DISTINCT FROM 'array'
  OR octet_length(p_capture::text)>24576 THEN
  RAISE EXCEPTION 'CATALOG_V2_CAPTURE_INVALID' USING ERRCODE='22023';
 END IF;
 v_count:=jsonb_array_length(p_expected);
 IF v_count NOT BETWEEN 1 AND 24 OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 FOR v_slot IN SELECT value FROM jsonb_array_elements(p_expected) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR NOT (v_slot ?& ARRAY['service','mode']) OR v_slot-ARRAY['service','mode']<>'{}'
   OR jsonb_typeof(v_slot->'service') IS DISTINCT FROM 'string'
   OR char_length(v_slot->>'service') NOT BETWEEN 3 AND 120
   OR v_slot->>'service'<>btrim(v_slot->>'service')
   OR (v_slot->>'service')~'[[:cntrl:]]'
   OR jsonb_typeof(v_slot->'mode') IS DISTINCT FROM 'string'
   OR v_slot->>'mode' NOT IN ('ON_SITE','REMOTE')
   OR v_expected @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_expected:=v_expected||jsonb_build_array(v_slot);
 END LOOP;
 IF p_purpose='NEED_SERVICE' AND (SELECT count(DISTINCT e->>'service') FROM jsonb_array_elements(v_expected) e)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 v_version:=(p_capture->>'catalogVersion')::bigint;
 v_fp:=p_capture->>'catalogFingerprint';
 v_env:=private.taxonomy_lock_bound_catalog_v2(v_version,v_fp);
 FOR v_p IN SELECT value FROM jsonb_array_elements(p_capture->'proposals') LOOP
  IF jsonb_typeof(v_p) IS DISTINCT FROM 'object'
   OR NOT (v_p ?& ARRAY['schema','version','catalogFingerprint','action','service','mode'])
   OR v_p->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
   OR v_p->'version' IS DISTINCT FROM to_jsonb(v_version)
   OR v_p->>'catalogFingerprint' IS DISTINCT FROM v_fp THEN
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  v_service:=v_p->>'service'; v_mode:=v_p->>'mode'; v_action:=v_p->>'action';
  v_slot:=jsonb_build_object('service',v_p->'service','mode',v_p->'mode');
  IF NOT v_expected @> jsonb_build_array(v_slot) OR v_seen @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_seen:=v_seen||jsonb_build_array(v_slot);
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   IF NOT (v_p ? 'categoryId') OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','categoryId']<>'{}'
    OR jsonb_typeof(v_p->'categoryId') IS DISTINCT FROM 'string'
    OR (v_p->>'categoryId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_node FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'categoryId';
   IF v_node->>'kind' IS DISTINCT FROM 'SERVICE'
    OR (v_action='REUSE_EXISTING') IS DISTINCT FROM (v_node->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('ID',v_p->'categoryId');
  ELSIF v_action IN ('CREATE_CHILD','CREATE_NEW_BRANCH') THEN
   IF NOT (v_p ?& ARRAY['parentId','path']) OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','parentId','path']<>'{}'
    OR jsonb_typeof(v_p->'parentId') IS DISTINCT FROM 'string'
    OR (v_p->>'parentId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    OR jsonb_typeof(v_p->'path') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   IF jsonb_array_length(v_p->'path') NOT BETWEEN 1 AND 32 THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_parent FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'parentId';
   IF v_parent IS NULL OR (v_action='CREATE_NEW_BRANCH') IS DISTINCT FROM (v_parent->>'kind'='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_V2_PARENT_INVALID' USING ERRCODE='22023';
   END IF;
   v_prefix:=jsonb_build_array(v_p->'parentId');
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    IF jsonb_typeof(v_part) IS DISTINCT FROM 'object'
     OR NOT (v_part ?& ARRAY['kind','label','modes']) OR v_part-ARRAY['kind','label','modes']<>'{}'
     OR jsonb_typeof(v_part->'kind') IS DISTINCT FROM 'string'
     OR v_part->>'kind' NOT IN ('GROUP','SERVICE')
     OR jsonb_typeof(v_part->'label') IS DISTINCT FROM 'string'
     OR char_length(v_part->>'label') NOT BETWEEN 3 AND 120
     OR v_part->>'label'<>btrim(v_part->>'label') OR (v_part->>'label')~'[[:cntrl:]]|^[[:space:]]|[[:space:]]$'
     OR jsonb_typeof(v_part->'modes') IS DISTINCT FROM 'array' THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    IF (v_part->>'kind'='GROUP' AND jsonb_array_length(v_part->'modes')<>0)
     OR (v_part->>'kind'='SERVICE' AND jsonb_array_length(v_part->'modes') NOT BETWEEN 1 AND 2)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_part->'modes') m WHERE m NOT IN ('"ON_SITE"'::jsonb,'"REMOTE"'::jsonb))
     OR (SELECT count(DISTINCT m) FROM jsonb_array_elements(v_part->'modes') m)<>jsonb_array_length(v_part->'modes') THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    v_key:=private.taxonomy_normalize_v1(v_part->>'label');
    IF v_key IS NULL OR char_length(v_key) NOT BETWEEN 3 AND 160 OR v_key='ostalo'
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key)
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.normalized_key=v_key) THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    -- Existing canonical/alias rows are never silently merged. Shared new
    -- path prefixes are allowed only when their complete typed path agrees.
    v_prefix:=v_prefix||jsonb_build_array(v_part);
    IF v_new_keys ? v_key AND v_new_keys->v_key IS DISTINCT FROM v_prefix THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    v_new_keys:=v_new_keys||jsonb_build_object(v_key,v_prefix);
    v_last:=v_part;
   END LOOP;
   IF v_last->>'kind' IS DISTINCT FROM 'SERVICE' OR NOT (v_last->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('PATH',v_action,v_p->'parentId',v_p->'path');
  ELSE
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  IF (v_identities ? v_service AND v_identities->v_service IS DISTINCT FROM v_identity)
   OR (v_reverse ? (v_identity::text) AND v_reverse->>(v_identity::text) IS DISTINCT FROM v_service) THEN
   RAISE EXCEPTION 'CATALOG_V2_IDENTITY_CONFLICT' USING ERRCODE='22023';
  END IF;
  v_identities:=v_identities||jsonb_build_object(v_service,v_identity);
  v_reverse:=v_reverse||jsonb_build_object(v_identity::text,v_service);
 END LOOP;
 -- A novel SERVICE node and every one of its modes must be covered by
 -- an independently reviewed slot in this same batch. Intermediate GROUP
 -- nodes need no separate capability. Do not silently admit broader
 -- services or an unrequested mode just because the model listed a path.
 FOR v_p IN SELECT value FROM jsonb_array_elements(p_capture->'proposals') LOOP
  IF v_p->>'action' NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH') THEN CONTINUE; END IF;
  v_prefix:='[]'::jsonb;
  FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
   v_prefix:=v_prefix||jsonb_build_array(v_part);
   IF v_part->>'kind'<>'SERVICE' THEN CONTINUE; END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_part->'modes') m
     WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_capture->'proposals') proposed
       WHERE proposed->>'action'=v_p->>'action'
        AND proposed->'parentId'=v_p->'parentId'
        AND proposed->'path'=v_prefix AND proposed->>'mode'=m)) THEN
    RAISE EXCEPTION 'CATALOG_V2_NEW_SCOPE_NOT_REVIEWED' USING ERRCODE='42501';
   END IF;
  END LOOP;
 END LOOP;
 -- Returning the original capture is not a grant or a new signed envelope.
 RETURN p_capture;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;


-- AI-14.2: internal atomic catalog mutation primitive for the EXISTING
-- signed review transaction. No standalone call, no client grant.
-- Caller must prove ownership, reviewed facts, safety policy, signed digest,
-- revision, expiry and idempotency in the existing Save/receipt flow.
-- The full batch is validated against ONE locked snapshot before writes.
CREATE FUNCTION private.taxonomy_apply_reviewed_capture_v2(
 p_capture jsonb,p_purpose text,p_expected jsonb,p_request_key uuid)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_capture jsonb; v_p jsonb; v_part jsonb; v_mode text; v_action text;
 v_category uuid; v_parent uuid; v_key text; v_label text; v_kind text;
 v_service text; v_ref text; v_version bigint; v_changed boolean;
 v_created integer:=0; v_extended integer:=0; v_created_ids jsonb:='{}';
 v_items jsonb:='[]'; v_post jsonb; v_risk text;
BEGIN
 IF p_request_key IS NULL THEN
  RAISE EXCEPTION 'CATALOG_V2_REQUEST_REQUIRED' USING ERRCODE='22023';
 END IF;
 v_capture:=private.taxonomy_validate_capture_v2(p_capture,p_purpose,p_expected);
 v_version:=(v_capture->>'catalogVersion')::bigint;
 v_ref:='REVIEWED_BATCH_V2:'||p_request_key::text;
 -- Preserve current admission safety. Do not replace it with semantic
 -- keyword matching; the existing risk triage is a separate safety gate.
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   SELECT canonical_key,label INTO STRICT v_key,v_label
    FROM private.work_taxonomy_categories WHERE id=(v_p->>'categoryId')::uuid;
   IF v_action='EXTEND_MODE' OR v_key IS DISTINCT FROM private.taxonomy_normalize_v1(v_service) THEN
    IF private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
     OR private.taxonomy_risk_triage_v1(v_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
     RAISE EXCEPTION 'CATALOG_V2_SAFETY_REVIEW_REQUIRED' USING ERRCODE='42501';
    END IF;
   END IF;
   -- During transition, known legacy identity conflicts remain closed.
   IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      WHERE c.state<>'RETIRED' AND c.id<>(v_p->>'categoryId')::uuid
       AND (c.canonical_key=private.taxonomy_normalize_v1(v_service)
        OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.category_id=c.id AND a.normalized_key=private.taxonomy_normalize_v1(v_service)))) THEN
    RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='42501';
   END IF;
  ELSE
   IF private.taxonomy_normalize_v1(v_p->'path'->-1->>'label')
      IS DISTINCT FROM private.taxonomy_normalize_v1(v_service) THEN
    RAISE EXCEPTION 'CATALOG_V2_NEW_SERVICE_NOT_REVIEWED' USING ERRCODE='42501';
   END IF;
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_risk:=private.taxonomy_risk_triage_v1(v_label);
    IF v_risk IS NULL OR v_risk IN ('BLOCKED','REVIEW_REQUIRED')
     OR (v_kind='SERVICE' AND v_risk IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
     OR v_label~'[<>{}\\]' OR private.taxonomy_normalize_v1(v_label)!~'[[:alpha:]]' THEN
     RAISE EXCEPTION 'CATALOG_V2_SAFETY_REVIEW_REQUIRED' USING ERRCODE='42501';
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(v_capture->'proposals') p
  WHERE p->>'action'<>'REUSE_EXISTING') INTO v_changed;
 IF v_changed THEN
  IF v_version>=9007199254740991 THEN
   RAISE EXCEPTION 'CATALOG_V2_VERSION_LIMIT' USING ERRCODE='55000';
  END IF;
  UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
   WHERE singleton RETURNING catalog_version INTO STRICT v_version;
 END IF;
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service'; v_mode:=v_p->>'mode';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   v_category:=(v_p->>'categoryId')::uuid;
   SELECT canonical_key INTO STRICT v_key FROM private.work_taxonomy_categories WHERE id=v_category;
   IF v_action='EXTEND_MODE' THEN
    INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
     VALUES(v_category,v_mode,v_ref);
    v_extended:=v_extended+1;
    INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
     VALUES('CORRECTED',v_category,v_key,v_version,v_ref);
   ELSE
    INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
     VALUES('EXISTING_REUSED',v_category,v_key,v_version,v_ref);
   END IF;
  ELSE
   v_parent:=(v_p->>'parentId')::uuid;
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_key:=private.taxonomy_normalize_v1(v_label);
    IF v_created_ids ? v_key THEN
     -- Only a prefix proven identical in THIS prevalidated batch is reused.
     v_category:=(v_created_ids->>v_key)::uuid;
    ELSE
     INSERT INTO private.work_taxonomy_categories(canonical_key,label,parent_id,state,source,catalog_version,node_kind)
      VALUES(v_key,v_label,v_parent,'ESTABLISHED','AI_REVIEWED',v_version,v_kind)
      RETURNING id INTO v_category;
     INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
      SELECT v_category,m,v_ref FROM jsonb_array_elements_text(v_part->'modes') m;
     INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
      VALUES('AUTO_CREATED',v_category,v_key,v_version,v_ref);
     v_created_ids:=v_created_ids||jsonb_build_object(v_key,v_category);
     v_created:=v_created+1;
    END IF;
    v_parent:=v_category;
   END LOOP;
  END IF;
  v_items:=v_items||jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_mode,'categoryId',v_category));
 END LOOP;
 -- A bad postflight aborts the entire transaction, including audit/version.
 v_post:=private.taxonomy_catalog_snapshot_v2();
 IF (v_post->'snapshot'->>'version')::bigint IS DISTINCT FROM v_version
  OR (NOT v_changed AND v_post->>'catalogFingerprint' IS DISTINCT FROM v_capture->>'catalogFingerprint') THEN
  RAISE EXCEPTION 'CATALOG_V2_POSTFLIGHT_INVALID' USING ERRCODE='55000';
 END IF;
 -- Internal result, not an idempotency receipt, not capability authority.
 RETURN jsonb_build_object('schema','CATALOG_APPLIED_V2','items',v_items,
  'createdCount',v_created,'extendedCount',v_extended,'catalogVersion',v_version,
  'catalogFingerprint',v_post->>'catalogFingerprint','requiresBinding',true);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid) FROM PUBLIC,anon,authenticated,service_role;


-- NEED mode consent is independent of geography. The physical anchor is
-- retained when both modes are chosen. No new table or extra mode authority:
-- the existing signed review slots and current-revision binding are enough.
CREATE FUNCTION private.taxonomy_need_review_facts_v2(p_review jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_service text; v_anchor text; v_slot jsonb; v_modes text[]:=ARRAY[]::text[];
 v_handoff jsonb; v_slots jsonb;
BEGIN
 IF p_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR jsonb_typeof(p_review->'publicProjection') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_review->'reviewedServiceModes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
    WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN')<>1
  OR jsonb_array_length(p_review->'reviewedServiceModes') NOT BETWEEN 1 AND 2
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 SELECT f->>'value' INTO v_service FROM jsonb_array_elements(p_review->'publicProjection') f
  WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN' AND jsonb_typeof(f->'value')='string';
 IF v_service IS NULL OR char_length(v_service) NOT BETWEEN 3 AND 120 OR v_service<>btrim(v_service)
  OR v_service~'[[:cntrl:]]'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 v_slots:=p_review->'reviewedServiceModes';
 FOR v_slot IN SELECT value FROM jsonb_array_elements(v_slots) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR v_slot-ARRAY['service','mode']<>'{}'::jsonb
   OR v_slot->'service' IS DISTINCT FROM to_jsonb(v_service)
   OR coalesce(v_slot->>'mode','') NOT IN ('ON_SITE','REMOTE')
   OR v_slot->>'mode'=ANY(v_modes)
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  v_modes:=array_append(v_modes,v_slot->>'mode');
 END LOOP;
 SELECT array_agg(m ORDER BY m) INTO v_modes FROM unnest(v_modes) m;
 v_anchor:=p_review#>>'{location,geography,mode}';
 -- Reuse the already existing guarded geography option, not the model's
 -- classification slots as independent consent. A mixed review must display
 -- and sign acceptsRemote=true; absence/false means single physical scope.
 IF (p_review#>'{location,geography}' ? 'acceptsRemote'
     AND jsonb_typeof(p_review#>'{location,geography,acceptsRemote}') IS DISTINCT FROM 'boolean')
  OR (('ON_SITE'=ANY(v_modes) AND 'REMOTE'=ANY(v_modes)) IS DISTINCT FROM
       (p_review#>'{location,geography,acceptsRemote}' IS NOT DISTINCT FROM 'true'::jsonb))
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (v_anchor='REMOTE' AND v_modes<>ARRAY['REMOTE']::text[])
  OR (v_anchor IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') AND NOT ('ON_SITE'=ANY(v_modes)))
  OR (v_anchor IN ('POINT_TO_POINT','MULTI_STOP') AND 'REMOTE'=ANY(v_modes))
  OR coalesce(v_anchor,'') NOT IN ('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF 'REMOTE'=ANY(v_modes) THEN
  IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN')<>1
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  SELECT f->'value' INTO v_handoff FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN';
  IF private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN jsonb_build_object('slots',v_slots,'scopes',to_jsonb(v_modes),'handoff',v_handoff,'geographyMode',v_anchor);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_need_review_facts_v2(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- AI-14.4: bridge to EXISTING owned review/save tables and batch receipt.
-- No RPC, no new table, no client-supplied plans. The existing authorized
-- Save/Accept must invoke this in the same transaction after checking
-- revision, policy, eligibility, displayed digest and creating its command.
-- Explicit NEED scope and REMOTE handoff are read only from reviewed facts.
-- The active Prepare/Accept and consumers still require coordinated cutover.
CREATE FUNCTION private.taxonomy_commit_signed_capture_v2(
 p_owner_account_id uuid,p_request_key uuid,p_purpose text,p_source_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_review jsonb; v_review_digest text; v_computed text; v_expiry timestamptz; v_review_created timestamptz;
 v_saved_at timestamptz; v_save_receipt jsonb; v_plans jsonb; v_plan_digest text; v_expected jsonb;
 v_capture jsonb; v_old private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_service text; v_mode text; v_applied jsonb; v_result jsonb;
 v_skill jsonb; v_slot jsonb; v_item jsonb; v_coverage jsonb; v_items jsonb:='[]';
 v_plan jsonb; v_handoff jsonb; v_need_handoff jsonb; v_structural_plans jsonb; v_need_facts jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
  OR p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY') THEN
  RAISE EXCEPTION 'CATALOG_V2_SIGNED_INPUT_INVALID' USING ERRCODE='22023';
 END IF;
 PERFORM private.closure_assert_open(p_owner_account_id);
 -- Serialize the SAME saved command; no new lock domain or request store.
 -- Existing caller must take its normal session/account locks first.
 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT s.created_at,s.receipt INTO v_saved_at,v_save_receipt FROM private.worker_ai_saves s
   WHERE s.review_id=p_source_review_id AND s.account_id=p_owner_account_id
    AND s.client_request_id=p_request_key FOR UPDATE;
  SELECT w.envelope,w.envelope->>'displayedContentDigest',w.expires_at,w.created_at,
   encode(extensions.digest(((w.envelope-'displayedContentDigest')||
    jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.worker_ai_reviews w
   WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id FOR SHARE;
 ELSE
  SELECT c.created_at INTO v_saved_at FROM private.ai_task_review_commands c
   WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
    AND c.client_request_id=p_request_key
    AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') FOR UPDATE;
  SELECT t.envelope,t.envelope->>'displayedContentDigest',t.expires_at,t.created_at,
   encode(extensions.digest(jsonb_build_object('envelope',
    t.envelope-'displayedContentDigest','policy',t.policy_binding)::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.ai_task_reviews t
   WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id FOR SHARE;
 END IF;
 IF v_saved_at IS NULL OR v_expiry IS NULL OR v_review_created IS NULL
  OR v_saved_at<v_review_created OR v_saved_at>v_expiry
  OR v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR v_review->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_review->>'classificationState' IS DISTINCT FROM 'READY'
  OR v_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR v_review_digest IS NULL OR v_review_digest!~'^[0-9a-f]{64}$'
  OR v_computed IS DISTINCT FROM v_review_digest
  OR jsonb_typeof(v_review->'classificationCandidates') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_review->'classificationCatalogVersion') IS DISTINCT FROM 'number'
  OR jsonb_typeof(v_review->'classificationCatalogFingerprint') IS DISTINCT FROM 'string'
  OR (v_review->>'classificationCatalogFingerprint')!~'^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 IF p_purpose='WORKER_CAPABILITY' AND (
  v_save_receipt->'saved' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_save_receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'profileId' IS NULL
  OR v_save_receipt->>'profileId' IS DISTINCT FROM v_review->>'profileId'
  OR coalesce(v_save_receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')) THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 v_plans:=v_review->'classificationCandidates';
 v_plan_digest:=encode(extensions.digest(convert_to(v_plans::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_old FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_old.source_review_id<>p_source_review_id OR v_old.purpose<>p_purpose
   OR v_old.plans_digest IS DISTINCT FROM v_plan_digest
   OR v_old.review_digest IS DISTINCT FROM v_review_digest
   OR v_old.plans IS DISTINCT FROM v_plans
   OR v_old.result->>'schema' IS DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2' THEN
   RAISE EXCEPTION 'CATALOG_V2_REQUEST_KEY_REUSED' USING ERRCODE='22023';
  END IF;
  -- Successful human confirmation remains replayable after expiry or a
  -- later unrelated catalog update. Never apply again.
  RETURN v_old.result;
 END IF;
 -- Derive slots from the signed visible business facts, NOT the plans.
 IF p_purpose='WORKER_CAPABILITY' THEN
  IF jsonb_typeof(v_review#>'{profile,skills}') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_review->'reviewedServiceModes') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  IF jsonb_array_length(v_review#>'{profile,skills}') NOT BETWEEN 1 AND 24
   OR jsonb_array_length(v_review->'reviewedServiceModes') NOT BETWEEN 1 AND 24 THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  FOR v_skill IN SELECT value FROM jsonb_array_elements(v_review#>'{profile,skills}') LOOP
   IF jsonb_typeof(v_skill) IS DISTINCT FROM 'string'
    OR (SELECT count(*) FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_skill)<>1
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review->'reviewedServiceModes') m
      WHERE m->'service'=v_skill) THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
  END LOOP;
  v_expected:='[]'::jsonb;
  FOR v_slot IN SELECT value FROM jsonb_array_elements(v_review->'reviewedServiceModes') LOOP
   IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_slot->'service') THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
   v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_slot->'service','mode',v_slot->'mode'));
  END LOOP;
 ELSE
  v_need_facts:=private.taxonomy_need_review_facts_v2(v_review);
  v_expected:=v_need_facts->'slots';
  v_need_handoff:=NULLIF(v_need_facts->'handoff','null'::jsonb);
 END IF;
 -- Handoff belongs to the existing server-prepared signed review, not the
 -- raw taxonomy model schema. Preserve it separately from structural admission.
 FOR v_plan IN SELECT value FROM jsonb_array_elements(v_plans) LOOP
  IF v_plan ? 'handoff' AND (v_plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(v_plan->'handoff') IS DISTINCT FROM true
    OR (p_purpose='NEED_SERVICE' AND v_plan->'handoff' IS DISTINCT FROM v_need_handoff)) THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_HANDOFF_INVALID' USING ERRCODE='42501';
  END IF;
 END LOOP;
 SELECT coalesce(jsonb_agg(value-'handoff' ORDER BY ord),'[]'::jsonb) INTO v_structural_plans
 FROM jsonb_array_elements(v_plans) WITH ORDINALITY AS p(value,ord);
 v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose',p_purpose,
  'catalogVersion',v_review->'classificationCatalogVersion',
  'catalogFingerprint',v_review->'classificationCatalogFingerprint','proposals',v_structural_plans);
 v_applied:=private.taxonomy_apply_reviewed_capture_v2(v_capture,p_purpose,v_expected,p_request_key);
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_applied->'items') LOOP
  IF v_item->>'mode'='REMOTE' THEN
   IF p_purpose='NEED_SERVICE' THEN
    v_handoff:=v_need_handoff;
   ELSE
    SELECT p->'handoff' INTO v_handoff FROM jsonb_array_elements(v_plans) p
     WHERE p->>'service'=v_item->>'service' AND p->>'mode'=v_item->>'mode';
   END IF;
   IF v_handoff IS NOT NULL THEN
    v_item:=v_item||jsonb_build_object('handoff',v_handoff);
   END IF;
  END IF;
  IF p_purpose='WORKER_CAPABILITY' THEN
   v_coverage:=private.taxonomy_review_scope_witness_v2((v_item->>'categoryId')::uuid,v_item->>'mode');
   IF NOT v_coverage @> jsonb_build_array(jsonb_build_object('categoryId',v_item->'categoryId')) THEN
    RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_INVALID' USING ERRCODE='55000';
   END IF;
   v_item:=v_item||jsonb_build_object('scopeWitness',v_coverage);
  END IF;
  v_items:=v_items||jsonb_build_array(v_item);
 END LOOP;
 IF octet_length(v_items::text)>4194304 THEN
  RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_TOO_LARGE' USING ERRCODE='54000';
 END IF;
 v_applied:=jsonb_set(v_applied,'{items}',v_items);
 -- Distinct result status intentionally prevents any legacy binder from
 -- interpreting the V2 receipt as an already compatible V1 receipt.
 v_result:=v_applied||jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2',
  'status','COMMITTED_V2','capabilityAuthority','NONE','needRevisionAuthority','NONE',
  'notificationAuthority','NONE','requiresBinding',true);
 INSERT INTO private.work_taxonomy_review_batches_v1
  (owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,v_review_digest,
  v_plan_digest,v_plans,(v_applied->>'catalogVersion')::bigint,v_result);
 RETURN v_result;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;


-- AI-15.1: one source-only taxonomy fit for the current NEED revision and
-- human-confirmed worker service. This is NOT the full worker_need_fit
-- replacement: account/profile eligibility, privacy, geography, time, seats,
-- blocking, application state and dispatch policy stay in the existing caller.
-- V2 binding statuses must be produced only by the eventual owned binders.
-- Geography remains a single anchor; V2 explicit execution scopes are
-- authoritative in the same current-revision binding receipt.
-- One current revision receipt check for V2 matching and readback.
-- Restrictive marker only: a signed mixed revision cannot silently become
-- an unscoped single-mode application when one admitted alternative is lost.
-- This is not authority to grant either scope; use scope_admitted for that.
CREATE FUNCTION private.taxonomy_need_mixed_declared_v2(p_need_id uuid)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN EXISTS(SELECT 1 FROM public.needs n
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=n.id
   AND b.need_revision=n.revision AND b.owner_account_id=n.requester_account_id
   AND b.category_id=n.category_id
  WHERE n.id=p_need_id AND n.execution_location_mode IN ('STATIONARY','AREA_BASED')
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes'='["ON_SITE","REMOTE"]'::jsonb);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_need_mixed_declared_v2(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(p_need_id uuid,p_scope text)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid;v_revision integer;v_owner uuid;v_scope text;v_handoff jsonb;v_anchor text;
BEGIN
 IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN RETURN false; END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
 CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE' WHEN 'STATIONARY' THEN 'ON_SITE'
 WHEN 'POINT_TO_POINT' THEN 'ON_SITE' WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' END,d.handoff
 ,n.execution_location_mode INTO v_category,v_revision,v_owner,v_scope,v_handoff,v_anchor FROM public.needs n
 LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL OR v_scope IS NULL
 OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE')
 OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true) THEN RETURN false; END IF;
 -- A current receipt cannot admit a detached service or one below a retired
 -- ancestor. Use the same rooted path authority as the worker scope matcher.
 IF NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,p_scope) path
 WHERE path.depth=0 AND path.mode_supported) THEN RETURN false; END IF;
 RETURN EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_snapshots s
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=s.need_id AND b.need_revision=s.need_revision
   AND b.category_id=s.category_id AND b.catalog_version=s.catalog_version AND b.owner_account_id=v_owner
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id
   AND batch.purpose='NEED_SERVICE' AND batch.catalog_version=b.catalog_version
  JOIN private.ai_task_review_commands cmd ON cmd.review_id=b.source_review_id AND cmd.account_id=b.owner_account_id
   AND cmd.client_request_id=b.request_key AND cmd.need_id=b.need_id AND cmd.need_revision=b.need_revision
  WHERE s.need_id=p_need_id AND s.need_revision=v_revision AND s.category_id=v_category
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes' IN ('["ON_SITE"]'::jsonb,'["REMOTE"]'::jsonb,'["ON_SITE","REMOTE"]'::jsonb)
   AND b.result->'executionScopes' ? p_scope
   AND b.result->'executionScopes' ? v_scope
   AND (v_scope<>'REMOTE' OR b.result->'executionScopes'='["REMOTE"]'::jsonb)
   AND (v_anchor NOT IN ('POINT_TO_POINT','MULTI_STOP') OR b.result->'executionScopes'='["ON_SITE"]'::jsonb)
   AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
    WHERE item->>'categoryId'=v_category::text AND item->>'mode'=p_scope
     AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM v_handoff))
   AND cmd.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
 );
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid,p_worker_account_id uuid,p_scope text)
 RETURNS text
 LANGUAGE plpgsql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid; v_revision integer; v_owner uuid; v_scope text; v_handoff jsonb; v_depth integer;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
  CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
   WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
   WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' ELSE NULL END,
  d.handoff
 INTO v_category,v_revision,v_owner,v_scope,v_handoff
 FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL
  OR v_owner=p_worker_account_id OR v_scope IS NULL
  OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 IF p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 -- The existing revision snapshot, binding receipt, committed typed batch
 -- and owner command must all refer to the SAME task/revision/category.
 IF private.taxonomy_need_scope_admitted_v2(p_need_id,p_scope) IS NOT TRUE THEN RETURN 'NO_SAFE_MATCH'; END IF;
 -- One directional path computation for this task. Match exact first,
 -- otherwise the closest currently valid ancestor with a frozen reviewed
 -- path, active saved mode and no explicit exclusion along that route.
 WITH path AS MATERIALIZED (
  SELECT * FROM private.taxonomy_service_path_witness_v2(v_category,p_scope)
 )
 SELECT min(w.depth) INTO v_depth
 FROM path w
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=w.category_id
  AND m.worker_account_id=p_worker_account_id AND m.execution_scope=p_scope AND m.active
 JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
  AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
  AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
  AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=m.worker_account_id
  AND batch.request_key=m.source_request_key AND batch.source_review_id=m.source_review_id
  AND batch.purpose='WORKER_CAPABILITY'
 JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=m.worker_account_id
  AND b.request_key=m.source_request_key AND b.source_review_id=m.source_review_id
  AND b.catalog_version=batch.catalog_version AND b.bound_at=m.confirmed_at
 JOIN public.app_profiles profile ON profile.id=b.profile_id AND profile.account_id=m.worker_account_id
  AND profile.kind='WORKER' AND profile.profile_status='ACTIVE'
 JOIN private.worker_execution_mode_choices choice ON choice.worker_profile_id=b.profile_id
  AND choice.worker_account_id=m.worker_account_id
 WHERE w.mode_supported AND choice.consent_source='EXPLICIT_PROFILE_REVIEW'
  AND choice.confirmed_at=m.confirmed_at AND p_scope=ANY(choice.modes)
  AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  AND saved.receipt->>'profileStatus'='ACTIVE' AND saved.receipt->>'profileId'=b.profile_id::text
  AND b.bound_at>=saved.created_at
  AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
  AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=saved.account_id AND newer.review_id<>saved.review_id
    AND newer.receipt->>'profileId'=b.profile_id::text AND newer.created_at>=saved.created_at)
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=p_scope
    AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff)
    AND item->'scopeWitness' @> jsonb_build_array(jsonb_build_object(
     'categoryId',v_category,'pathFingerprint',w.path_fingerprint)))
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN private.work_taxonomy_worker_capabilities exclusion
    ON exclusion.category_id=blocked.category_id AND exclusion.worker_account_id=p_worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(v_handoff,m.handoff) IS TRUE);
 RETURN CASE WHEN v_depth=0 THEN 'EXACT' WHEN v_depth>0 THEN 'INHERITED_STANDARD' ELSE 'NO_SAFE_MATCH' END;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_v2(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai15_owned_bindings_v2.candidate.sql =====
-- AI-15 owned binding candidate, source only. Existing function identities and ACLs.
-- Not a migration. Requires coordinated Prepare/Save/Accept, activation, outbox,
-- matching and mixed NEED persistence. Never run in hosted DEV or PROD as-is.

DO $ai15_owned_binding_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_signed_binding_requeue_v1()'::regprocedure)) IS DISTINCT FROM 'ce3044e3291ae866b15a4d2dfa0396fc' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: taxonomy_signed_binding_requeue_v1'; END IF;
 IF md5(pg_get_functiondef('private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])'::regprocedure)) IS DISTINCT FROM 'bbd0d3a199055f16243f979166dd6fca' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: sync_worker_skills_to_taxonomy_capabilities'; END IF;
 IF md5(pg_get_functiondef('private.worker_provider_capacity_bind_review_v1()'::regprocedure)) IS DISTINCT FROM 'cb508756b0ba1906281e6bd3bc167723' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: worker_provider_capacity_bind_review_v1'; END IF;
 IF md5(pg_get_functiondef('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'::regprocedure)) IS DISTINCT FROM '0c5cf755ad921c9d2c972a2cb12b6909' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: worker_bind_confirmed_review_v1'; END IF;
 IF md5(pg_get_functiondef('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '16824efb883e56289a9f083733b38945' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: worker_provider_capacity_review_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)'::regprocedure)) IS DISTINCT FROM '14c0dc2908edc5c341359cbb14fadc13' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: rpc_taxonomy_bind_reviewed_need_service'; END IF;
 IF has_function_privilege('anon','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','EXECUTE')
  OR has_function_privilege('authenticated','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','EXECUTE') THEN RAISE EXCEPTION 'AI15_NEED_BINDER_ACL_DRIFT'; END IF;
END $ai15_owned_binding_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_reviewed_need_service(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_need_id uuid, p_need_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_existing private.work_taxonomy_need_bindings_v1%ROWTYPE;
 v_batch private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review private.ai_task_reviews%ROWTYPE;
 v_command private.ai_task_review_commands%ROWTYPE;
 v_need public.needs%ROWTYPE;
 v_plan jsonb;v_item jsonb;v_category uuid;v_scope text;v_service text;v_category_version bigint;
 v_expected_digest text;v_result jsonb;v_v2 boolean;v_handoff jsonb;
 v_facts jsonb;v_seen_modes text[]:=ARRAY[]::text[];v_item_mode text;
 v_current_category uuid;v_item_count integer;v_index integer;v_service_role boolean;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 v_service_role:=coalesce(auth.jwt()->>'role','')='service_role';
 -- Existing public ACL stays service-only. An owned V2 Accept running as
 -- SECURITY DEFINER may call internally; the same signed owner checks apply.
 IF NOT v_service_role AND (auth.uid() IS NULL OR auth.uid() IS DISTINCT FROM p_owner_account_id) THEN
   RAISE EXCEPTION 'NEED_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501';
 END IF;
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
    OR p_need_id IS NULL OR coalesce(p_need_revision,0)<1 THEN
   RAISE EXCEPTION 'NEED_BINDER_INPUT_INVALID' USING errcode='22023';
 END IF;
 SELECT * INTO v_existing FROM private.work_taxonomy_need_bindings_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
   IF v_existing.source_review_id<>p_source_review_id OR v_existing.need_id<>p_need_id
     OR v_existing.need_revision<>p_need_revision THEN
     RAISE EXCEPTION 'NEED_BINDER_REQUEST_KEY_REUSED' USING errcode='22023';
   END IF;
   IF NOT v_service_role AND v_existing.result->>'status' IS DISTINCT FROM 'BOUND_NEED_REVISION_V2' THEN
    RAISE EXCEPTION 'NEED_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
   RETURN v_existing.result;
 END IF;
 SELECT * INTO v_batch FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key
    AND source_review_id=p_source_review_id AND purpose='NEED_SERVICE' FOR SHARE;
 v_v2:=v_batch.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'NEED_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 IF NOT v_service_role AND NOT v_v2 THEN
  RAISE EXCEPTION 'NEED_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF NOT FOUND OR v_batch.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   OR v_batch.result->'requiresBinding' IS DISTINCT FROM 'true'::jsonb
   OR v_batch.result->'capabilityAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR v_batch.result->'notificationAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR jsonb_typeof(v_batch.result->'items') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_batch.plans) IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'NEED_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501';
 END IF;
 v_item_count:=jsonb_array_length(v_batch.result->'items');
 IF (v_v2 AND v_item_count NOT BETWEEN 1 AND 2) OR (NOT v_v2 AND v_item_count<>1)
   OR jsonb_array_length(v_batch.plans)<>v_item_count
 THEN RAISE EXCEPTION 'NEED_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 SELECT * INTO v_review FROM private.ai_task_reviews r
  WHERE r.id=p_source_review_id AND r.account_id=p_owner_account_id FOR SHARE;
 IF NOT FOUND OR (v_review.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
   OR v_review.envelope->>'classificationState'<>'READY'
   OR v_review.envelope->>'displayedContentDigest' IS DISTINCT FROM v_batch.review_digest
   OR v_review.envelope->'classificationCandidates' IS DISTINCT FROM v_batch.plans
   OR jsonb_array_length(coalesce(v_review.envelope->'classificationCandidates','[]'::jsonb))<>v_item_count THEN
   RAISE EXCEPTION 'NEED_BINDER_REVIEW_NOT_BOUND' USING errcode='42501';
 END IF;
 v_expected_digest:=encode(extensions.digest(jsonb_build_object('envelope',
   v_review.envelope-'displayedContentDigest','policy',v_review.policy_binding)::text,'sha256'),'hex');
 IF v_expected_digest<>v_batch.review_digest THEN
   RAISE EXCEPTION 'NEED_BINDER_REVIEW_DIGEST_INVALID' USING errcode='42501';
 END IF;
 SELECT * INTO v_command FROM private.ai_task_review_commands c
  WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
    AND c.client_request_id=p_request_key AND c.need_id=p_need_id
    AND c.need_revision=p_need_revision
    AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_BINDER_SAVE_REQUIRED' USING errcode='42501'; END IF;
 IF v_v2 THEN
  v_facts:=private.taxonomy_need_review_facts_v2(v_review.envelope);
  IF jsonb_array_length(v_facts->'slots')<>v_item_count
  THEN RAISE EXCEPTION 'NEED_BINDER_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
  v_handoff:=NULLIF(v_facts->'handoff','null'::jsonb);
 END IF;
 FOR v_index IN 0..v_item_count-1 LOOP
  v_plan:=v_batch.plans->v_index;
  v_item:=v_batch.result->'items'->v_index;
  v_item_mode:=v_item->>'mode';
  IF v_plan->>'mode' IS DISTINCT FROM v_item_mode
   OR coalesce(v_item_mode,'') NOT IN ('ON_SITE','REMOTE')
   OR v_item_mode=ANY(v_seen_modes)
   OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM private.taxonomy_normalize_v1(v_item->>'service')
   OR coalesce(v_plan->>'action','') NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
   OR jsonb_typeof(v_item->'categoryId') IS DISTINCT FROM 'string'
  THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
  v_current_category:=(v_item->>'categoryId')::uuid;
  IF v_index=0 THEN v_category:=v_current_category;v_service:=v_item->>'service'; END IF;
  IF v_current_category IS DISTINCT FROM v_category OR v_item->>'service' IS DISTINCT FROM v_service
  THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
  IF v_v2 AND (
   NOT (v_facts->'slots' @> jsonb_build_array(jsonb_build_object('service',v_item->'service','mode',v_item->'mode')))
   OR (v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND v_plan->>'categoryId' IS DISTINCT FROM v_category::text)
   OR (v_item_mode='REMOTE' AND v_item->'handoff' IS DISTINCT FROM v_handoff)
   OR (v_item_mode='ON_SITE' AND v_item?'handoff'))
  THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
  v_seen_modes:=array_append(v_seen_modes,v_item_mode);
 END LOOP;
 v_category_version:=v_batch.catalog_version;
 SELECT * INTO v_need FROM public.needs n WHERE n.id=p_need_id FOR UPDATE;
 IF NOT FOUND OR v_need.requester_account_id<>p_owner_account_id OR
    v_need.revision<>p_need_revision OR v_need.status NOT IN ('DRAFT','PUBLISHED','SELECTION') THEN
   RAISE EXCEPTION 'NEED_BINDER_CURRENT_REVISION_REQUIRED' USING errcode='PT409';
 END IF;
 v_scope:=private.taxonomy_execution_scope_v1(v_need.execution_location_mode);
 IF v_scope IS NULL OR NOT (v_scope=ANY(v_seen_modes))
   OR private.taxonomy_normalize_v1(v_need.category) IS DISTINCT FROM private.taxonomy_normalize_v1(v_service)
   OR (v_v2 AND v_need.execution_location_mode IS DISTINCT FROM v_facts->>'geographyMode')
 THEN RAISE EXCEPTION 'NEED_BINDER_SERVICE_OR_MODE_STALE' USING errcode='PT409'; END IF;
 -- All selected modes belong to the same task revision. The physical anchor
 -- is not a reason to drop the independently signed REMOTE alternative.
 IF NOT v_v2 THEN v_handoff:=v_plan->'handoff'; END IF;
 IF ('REMOTE'=ANY(v_seen_modes) AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true)
    OR (SELECT d.handoff FROM public.need_requirement_details d WHERE d.need_id=p_need_id)
      IS DISTINCT FROM v_handoff THEN
   RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409';
 END IF;
 IF EXISTS(SELECT 1 FROM unnest(v_seen_modes) m(scope)
  WHERE NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
   WHERE c.id=v_category AND c.state='ESTABLISHED' AND cm.execution_scope=m.scope
    AND (NOT v_v2 OR c.node_kind='SERVICE')))
 THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RETIRED' USING errcode='42501'; END IF;
 IF v_need.category_id IS NOT NULL AND v_need.category_id<>v_category THEN
   RAISE EXCEPTION 'NEED_BINDER_CONFLICTING_EXISTING_CATEGORY' USING errcode='PT409'; END IF;
 PERFORM 1 FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision FOR UPDATE;
 IF FOUND THEN RAISE EXCEPTION 'NEED_BINDER_EXISTING_SNAPSHOT_REVIEW_REQUIRED' USING errcode='PT409'; END IF;
 -- Same transaction: category reference + single authoritative revision
 -- snapshot + durable replay receipt. A failed write rolls all three back.
 UPDATE public.needs SET category_id=v_category WHERE id=p_need_id
    AND revision=p_need_revision AND category_id IS DISTINCT FROM v_category;
 INSERT INTO private.work_taxonomy_need_snapshots
  (need_id,need_revision,category_id,catalog_version,reviewed_by_requester,
   source,classification_state,original_category)
 VALUES(p_need_id,p_need_revision,v_category,v_category_version,true,
   'OWNER_REVIEWED_BATCH','CONFIRMED',v_need.category);
 v_result:=jsonb_build_object('status',CASE WHEN v_v2 THEN 'BOUND_NEED_REVISION_V2' ELSE 'BOUND_NEED_REVISION' END,
   'needId',p_need_id,'needRevision',p_need_revision,'categoryId',v_category,
   'catalogVersion',v_category_version,
   'dispatchAuthority','NONE','notificationAuthority','NONE');
 IF v_v2 THEN v_result:=v_result||jsonb_build_object('executionScopes',v_facts->'scopes'); END IF;
 INSERT INTO private.work_taxonomy_need_bindings_v1
  (owner_account_id,request_key,source_review_id,need_id,need_revision,
   category_id,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_source_review_id,p_need_id,
   p_need_revision,v_category,v_category_version,v_result);
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_bind_confirmed_review_v1(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_existing private.work_taxonomy_worker_bindings_v1%ROWTYPE;
 v_batch private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review private.worker_ai_reviews%ROWTYPE;
 v_save private.worker_ai_saves%ROWTYPE;
 v_profile public.app_profiles%ROWTYPE;
 v_digest text;v_item jsonb;v_plan jsonb;v_category uuid;
 v_key text;v_mode text;v_seen text[]:=ARRAY[]::text[];
 v_modes text[]:=ARRAY[]::text[];v_onsite boolean:=false;v_remote boolean:=false;
 v_result jsonb;v_count integer:=0;v_skills jsonb;v_v2 boolean;v_handoff jsonb;v_bound_at timestamptz;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 IF coalesce(auth.jwt()->>'role','')<>'service_role' AND auth.uid() IS DISTINCT FROM p_owner_account_id THEN
  RAISE EXCEPTION 'WORKER_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501';
 END IF;
 IF p_owner_account_id IS NULL OR p_request_key IS NULL
   OR p_source_review_id IS NULL OR p_profile_id IS NULL THEN
  RAISE EXCEPTION 'WORKER_BINDER_INPUT_INVALID' USING errcode='22023';
 END IF;
 -- Replays are read-only and bound to the very same worker/review/request.
 SELECT * INTO v_existing FROM private.work_taxonomy_worker_bindings_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.source_review_id<>p_source_review_id OR v_existing.profile_id<>p_profile_id
  THEN RAISE EXCEPTION 'WORKER_BINDER_REQUEST_KEY_REUSED' USING errcode='22023'; END IF;
  RETURN v_existing.result;
 END IF;
 SELECT * INTO v_batch FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key
   AND source_review_id=p_source_review_id AND purpose='WORKER_CAPABILITY'
  FOR SHARE;
 v_v2:=v_batch.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'WORKER_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 IF NOT FOUND OR v_batch.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   OR v_batch.result->'requiresBinding' IS DISTINCT FROM 'true'::jsonb
   OR v_batch.result->'capabilityAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR v_batch.result->'notificationAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR jsonb_typeof(v_batch.plans)<>'array'
   OR jsonb_typeof(v_batch.result->'items')<>'array'
   OR jsonb_array_length(v_batch.plans) NOT BETWEEN 1 AND 24
   OR jsonb_array_length(v_batch.result->'items')<>jsonb_array_length(v_batch.plans)
 THEN RAISE EXCEPTION 'WORKER_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 SELECT * INTO v_review FROM private.worker_ai_reviews
  WHERE id=p_source_review_id AND account_id=p_owner_account_id FOR SHARE;
 IF NOT FOUND OR (v_review.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
   OR v_review.envelope->>'classificationState'<>'READY'
   OR v_review.envelope->>'displayedContentDigest' IS DISTINCT FROM v_batch.review_digest
   OR v_review.envelope->'classificationCandidates' IS DISTINCT FROM v_batch.plans
   OR v_review.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
   OR jsonb_typeof(v_review.envelope->'reviewedServiceModes')<>'array'
   OR jsonb_array_length(v_review.envelope->'reviewedServiceModes')
       <>jsonb_array_length(v_batch.plans)
   OR v_review.envelope->>'profileId' IS DISTINCT FROM p_profile_id::text
 THEN RAISE EXCEPTION 'WORKER_BINDER_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
 v_digest:=encode(extensions.digest(
  ((v_review.envelope-'displayedContentDigest')
    ||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex');
 IF v_digest IS DISTINCT FROM v_batch.review_digest THEN
   RAISE EXCEPTION 'WORKER_BINDER_REVIEW_DIGEST_INVALID' USING errcode='42501'; END IF;
 SELECT * INTO v_save FROM private.worker_ai_saves
  WHERE review_id=p_source_review_id AND account_id=p_owner_account_id
    AND client_request_id=p_request_key FOR SHARE;
 IF NOT FOUND OR v_save.created_at<v_review.created_at OR v_save.created_at>v_review.expires_at
   OR (v_v2 AND (v_save.receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
    OR v_save.receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
    OR v_save.receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text))
   OR v_save.receipt->'saved' IS DISTINCT FROM 'true'::jsonb
   OR v_save.receipt->>'profileId' IS DISTINCT FROM p_profile_id::text
   OR coalesce(v_save.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
   OR (v_save.receipt->>'profileStatus'='DRAFT' AND v_review.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1')
 THEN RAISE EXCEPTION 'WORKER_BINDER_SAVE_OR_ACTIVATION_REQUIRED' USING errcode='42501'; END IF;
 -- A delayed outbox command from an OLD Save must never re-enable modes
 -- superseded by a newer user-confirmed worker review for this same profile.
 IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=p_owner_account_id
     AND newer.created_at>v_save.created_at
     AND newer.receipt->>'profileId'=p_profile_id::text)
 THEN RAISE EXCEPTION 'WORKER_BINDER_NEWER_SAVE_EXISTS' USING errcode='PT409'; END IF;
 -- Hold current worker profile throughout the transaction. Reject any edit
 -- after the reviewed Save, even if the new skill text happens to be identical.
 SELECT * INTO v_profile FROM public.app_profiles
  WHERE id=p_profile_id AND account_id=p_owner_account_id AND kind='WORKER'
  FOR UPDATE;
 v_skills:=v_review.envelope#>'{profile,skills}';
 IF NOT FOUND OR v_profile.profile_status IS DISTINCT FROM v_save.receipt->>'profileStatus'
   OR v_profile.updated_at>v_save.created_at
   OR jsonb_typeof(v_skills)<>'array'
   OR to_jsonb(v_profile.skills) IS DISTINCT FROM v_skills
 THEN RAISE EXCEPTION 'WORKER_BINDER_CURRENT_PROFILE_REQUIRED' USING errcode='PT409'; END IF;
 -- Make every scope and category EXACT. A related branch never certifies ability.
 FOR v_count IN 0..jsonb_array_length(v_batch.plans)-1 LOOP
   v_plan:=v_batch.plans->v_count;
   v_item:=v_batch.result->'items'->v_count;
   v_key:=private.taxonomy_normalize_v1(v_item->>'service');
   v_mode:=v_item->>'mode';
   IF v_plan->>'mode' IS DISTINCT FROM v_mode
     OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM v_key
     OR v_plan->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
     OR coalesce(v_mode,'') NOT IN ('ON_SITE','REMOTE')
     OR jsonb_typeof(v_item->'categoryId')<>'string'
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_skills) offered(value)
       WHERE private.taxonomy_normalize_v1(offered.value#>>'{}')=v_key)
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(
        v_review.envelope->'reviewedServiceModes') m(value)
       WHERE private.taxonomy_normalize_v1(m.value->>'service')=v_key
         AND m.value->>'mode'=v_mode)
     OR v_key||'|'||v_mode=ANY(v_seen)
   THEN RAISE EXCEPTION 'WORKER_BINDER_SERVICE_OR_MODE_NOT_REVIEWED' USING errcode='42501'; END IF;
   v_seen:=array_append(v_seen,v_key||'|'||v_mode);
   v_category:=(v_item->>'categoryId')::uuid;
   IF v_v2 THEN
    -- Typed canonical IDs come from the signed batch, never a lexical fallback.
    -- A selectable parent is valid; its frozen exact witness must still match.
    IF (v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND v_plan->>'categoryId' IS DISTINCT FROM v_category::text)
     OR NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,v_mode) p
       WHERE p.depth=0 AND p.category_id=v_category AND p.mode_supported
        AND v_item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',v_category,'pathFingerprint',p.path_fingerprint)))
     OR (v_item->'handoff' IS DISTINCT FROM v_plan->'handoff')
     OR (v_item ? 'handoff' AND (v_mode<>'REMOTE' OR private.taxonomy_handoff_valid_v1(v_item->'handoff') IS DISTINCT FROM true))
    THEN RAISE EXCEPTION 'WORKER_BINDER_CATEGORY_STALE' USING errcode='42501'; END IF;
   ELSE
   IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
      WHERE c.id=v_category AND c.state='ESTABLISHED'
        AND cm.execution_scope=v_mode
        AND (
          c.canonical_key=v_key OR EXISTS(
            SELECT 1 FROM private.work_taxonomy_aliases a
            WHERE a.category_id=c.id AND a.normalized_key=v_key)
          OR (
            -- Signed category witness: not model authority, but the same
            -- human-reviewed COMMITTED plan and Save already checked above.
            v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
            AND v_plan ? 'categoryLabel'
            AND v_plan ? 'categoryParentId'
          )
        )
        AND (
          -- Metadata supplied by an exact/alias or semantic plan is binding.
          -- Do not bypass a rename merely because canonical_key stayed intact.
          NOT (v_plan ? 'categoryLabel' OR v_plan ? 'categoryParentId')
          OR (
            v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
            AND v_plan ? 'categoryLabel'
            AND v_plan ? 'categoryParentId'
            AND jsonb_typeof(v_plan->'categoryLabel')='string'
            AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
            AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
                IS NOT DISTINCT FROM v_plan->'categoryParentId'
            AND NOT EXISTS(
              SELECT 1 FROM private.work_taxonomy_categories child
              WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
            AND private.taxonomy_category_path_valid_v1(c.id)
          )
        ))
   THEN RAISE EXCEPTION 'WORKER_BINDER_CATEGORY_STALE' USING errcode='42501'; END IF;
   END IF;
   -- A past withdrawal (excluded=true) is NOT permanent: the owner may
   -- deliberately offer this service again in a NEW signed Save. ONLY this
   -- binder may restore it, with zero inherited related-offer consent.
   IF v_mode='ON_SITE' THEN v_onsite:=true; ELSE v_remote:=true; END IF;
 END LOOP;
 -- A recent explicit global-mode change must not be overwritten by a delayed
 -- binder from an older review. All updates below are ONE DB transaction.
 IF EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
   WHERE choice.worker_profile_id=p_profile_id AND choice.updated_at>v_save.created_at)
 THEN RAISE EXCEPTION 'WORKER_BINDER_NEWER_GLOBAL_MODE' USING errcode='PT409'; END IF;
 -- Use one actual binding instant after the Save receipt for all derived rows.
 v_bound_at:=clock_timestamp();
 IF v_bound_at<v_save.created_at THEN
  RAISE EXCEPTION 'WORKER_BINDER_TIME_ORDER_INVALID' USING errcode='PT409'; END IF;
 IF v_onsite THEN v_modes:=array_append(v_modes,'ON_SITE'); END IF;
 IF v_remote THEN v_modes:=array_append(v_modes,'REMOTE'); END IF;
 INSERT INTO private.worker_execution_mode_choices(
   worker_profile_id,worker_account_id,modes,consent_source,confirmed_at,updated_at)
 VALUES(p_profile_id,p_owner_account_id,v_modes,'EXPLICIT_PROFILE_REVIEW',
   v_bound_at,v_bound_at)
 ON CONFLICT(worker_profile_id) DO UPDATE
   SET modes=excluded.modes,consent_source='EXPLICIT_PROFILE_REVIEW',
       confirmed_at=v_bound_at,updated_at=v_bound_at;
 -- Catalog identities and per-service scope are granted only AFTER the
 -- signed review, saved receipt and current profile all passed.
 FOR v_count IN 0..jsonb_array_length(v_batch.plans)-1 LOOP
   v_item:=v_batch.result->'items'->v_count;
   v_category:=(v_item->>'categoryId')::uuid;v_mode:=v_item->>'mode';
   v_handoff:=CASE WHEN v_v2 THEN v_item->'handoff' ELSE v_batch.plans->v_count->'handoff' END;
   INSERT INTO private.work_taxonomy_worker_capabilities(
      worker_account_id,category_id,confirmed_at,updated_at,allow_related_offers,excluded,origin)
   VALUES(p_owner_account_id,v_category,v_bound_at,v_bound_at,false,false,'WORKER_CONFIRMED')
   ON CONFLICT(worker_account_id,category_id) DO UPDATE
     SET confirmed_at=v_bound_at,updated_at=v_bound_at,
         excluded=false,allow_related_offers=false,origin='WORKER_CONFIRMED';
   INSERT INTO private.taxonomy_confirmed_worker_modes_v1(
     worker_account_id,category_id,execution_scope,source_review_id,source_request_key,
     confirmed_at,active,handoff)
   VALUES(p_owner_account_id,v_category,v_mode,p_source_review_id,p_request_key,
     v_bound_at,true,v_handoff)
   ON CONFLICT(worker_account_id,category_id,execution_scope) DO UPDATE
    SET source_review_id=excluded.source_review_id,
        source_request_key=excluded.source_request_key,
        confirmed_at=v_bound_at,active=true,handoff=excluded.handoff;
 END LOOP;
 -- The CURRENT complete review replaces old per-service permission. Retain
 -- history, but deactivate obsolete modes; never manufacture a related opt-in.
 UPDATE private.taxonomy_confirmed_worker_modes_v1 old
 SET active=false
 WHERE old.worker_account_id=p_owner_account_id AND old.active
   AND NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(v_batch.result->'items') item(value)
     WHERE (item.value->>'categoryId')::uuid=old.category_id
       AND item.value->>'mode'=old.execution_scope);
 v_result:=jsonb_build_object('status',CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END,
   'workerProfileId',p_profile_id,'serviceModeCount',jsonb_array_length(v_batch.plans),
   'catalogVersion',v_batch.catalog_version,'dispatchAuthority','NONE',
   'notificationAuthority','NONE','relatedOfferAuthority','NONE');
 INSERT INTO private.work_taxonomy_worker_bindings_v1(
   owner_account_id,request_key,source_review_id,profile_id,catalog_version,bound_at,result)
 VALUES(p_owner_account_id,p_request_key,p_source_review_id,p_profile_id,
   v_batch.catalog_version,v_bound_at,v_result);
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_bind_review_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 r private.worker_ai_reviews%ROWTYPE;
 s private.worker_ai_saves%ROWTYPE;
 b private.work_taxonomy_review_batches_v1%ROWTYPE;
 d private.provider_capacity_declarations_v1%ROWTYPE;
 v_rows jsonb; v_skills jsonb; v_item jsonb; v_service text;
 v_category uuid; v_ids uuid[] := ARRAY[]::uuid[];
 v_labels text[] := ARRAY[]::text[];
 v_expected integer; v_latest integer; v_next integer; v_v2 boolean;
BEGIN
 SELECT * INTO r FROM private.worker_ai_reviews
 WHERE id=NEW.source_review_id AND account_id=NEW.owner_account_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'CAPACITY_REVIEW_NOT_OWNED' USING ERRCODE='42501'; END IF;
 -- Final paired rollout is fail-closed, including pre-rollout pending reviews.
 IF NOT (r.envelope ? 'providerCapacityPolicy' OR r.envelope ? 'reviewedProviderCapacities')
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->>'profileId' IS DISTINCT FROM NEW.profile_id::text
 OR r.envelope->>'accountId' IS DISTINCT FROM NEW.owner_account_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM NEW.source_review_id::text
 OR r.envelope->>'displayedContentDigest' IS DISTINCT FROM encode(extensions.digest(
 ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM private.worker_ai_saves WHERE review_id=r.id
 AND account_id=NEW.owner_account_id AND client_request_id=NEW.request_key;
 IF NOT FOUND OR s.created_at<r.created_at OR s.created_at>r.expires_at
 OR s.receipt->>'profileId' IS DISTINCT FROM NEW.profile_id::text
 OR s.receipt->>'accountId' IS DISTINCT FROM NEW.owner_account_id::text
 OR s.receipt->>'reviewId' IS DISTINCT FROM r.id::text
 OR s.receipt->'saved' IS DISTINCT FROM 'true'::jsonb
 OR s.receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
 OR coalesce(s.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
 THEN RAISE EXCEPTION 'CAPACITY_SAVE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=s.account_id
 AND newer.receipt->>'profileId'=NEW.profile_id::text
 AND newer.review_id<>s.review_id AND newer.created_at>=s.created_at)
 THEN RAISE EXCEPTION 'CAPACITY_NEWER_SAVE_EXISTS' USING ERRCODE='PT409'; END IF;
 SELECT * INTO b FROM private.work_taxonomy_review_batches_v1 WHERE owner_account_id=NEW.owner_account_id
 AND request_key=NEW.request_key AND source_review_id=r.id AND purpose='WORKER_CAPABILITY';
 v_v2:=b.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT FOUND OR (r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
 OR b.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
 OR b.review_digest IS DISTINCT FROM r.envelope->>'displayedContentDigest'
 OR b.plans IS DISTINCT FROM r.envelope->'classificationCandidates'
 OR b.catalog_version IS DISTINCT FROM NEW.catalog_version
 OR NEW.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
 OR NEW.result->>'workerProfileId' IS DISTINCT FROM NEW.profile_id::text
 OR jsonb_typeof(b.result->'items') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_BINDING_REQUIRED' USING ERRCODE='42501'; END IF;
 v_rows:=r.envelope->'reviewedProviderCapacities'; v_skills:=r.envelope#>'{profile,skills}';
 IF jsonb_typeof(v_rows) IS DISTINCT FROM 'array' OR jsonb_typeof(v_skills) IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
 IF jsonb_array_length(v_rows) NOT BETWEEN 1 AND 12
 OR jsonb_array_length(v_rows)<>jsonb_array_length(v_skills)
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INCOMPLETE' USING ERRCODE='22023'; END IF;
 -- Same account-wide lock as the existing declaration RPCs; preserve all
 -- historical versions and serialize revision allocation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||NEW.owner_account_id::text,0));
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_rows) LOOP
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
  OR NOT (v_item ?& ARRAY['service','categoryId','capacity','previousRevision'])
  OR v_item-ARRAY['service','categoryId','capacity','previousRevision']<>'{}'::jsonb
  OR jsonb_typeof(v_item->'service') IS DISTINCT FROM 'string'
  OR coalesce(v_item->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
  OR jsonb_typeof(v_item->'previousRevision') IS DISTINCT FROM 'number'
  OR coalesce(v_item->>'previousRevision','') !~ '^(0|[1-9][0-9]{0,9})$'
  THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
  v_service:=v_item->>'service'; v_expected:=(v_item->>'previousRevision')::integer;
  IF v_service=ANY(v_labels) OR NOT (v_skills ? v_service)
  THEN RAISE EXCEPTION 'CAPACITY_SERVICE_NOT_REVIEWED' USING ERRCODE='22023'; END IF;
  v_labels:=array_append(v_labels,v_service);
  -- Resolve BOTH modes to exactly one canonical category through the committed
  -- batch, never a model-supplied ID or a label-only guess.
  SELECT min(x.value->>'categoryId')::uuid INTO v_category
  FROM jsonb_array_elements(b.result->'items') x
  WHERE x.value->>'service'=v_service
  HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT x.value->>'categoryId')=1
  AND count(x.value->>'categoryId')=count(*);
  IF v_category IS NULL OR v_category=ANY(v_ids)
  OR NOT EXISTS(SELECT 1 FROM private.provider_service_categories_v1(NEW.owner_account_id) c WHERE c.category_id=v_category)
  THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  v_ids:=array_append(v_ids,v_category);
  IF v_item->'categoryId'='null'::jsonb THEN
   IF v_expected<>0 OR EXISTS(SELECT 1 FROM jsonb_array_elements(b.plans) plan
      WHERE plan->>'service'=v_service AND coalesce(plan->>'action','') NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH'))
   THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  ELSIF jsonb_typeof(v_item->'categoryId') IS DISTINCT FROM 'string'
    OR (v_item->>'categoryId')::uuid IS DISTINCT FROM v_category
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(b.plans) plan WHERE plan->>'service'=v_service
      AND (coalesce(plan->>'action','') NOT IN ('REUSE_EXISTING','EXTEND_MODE')
      OR plan->>'categoryId' IS DISTINCT FROM v_category::text))
  THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  SELECT * INTO d FROM private.provider_capacity_declarations_v1
    WHERE account_id=NEW.owner_account_id AND category_id=v_category ORDER BY revision DESC LIMIT 1;
  v_latest:=coalesce(d.revision,0);
  IF v_latest<>v_expected THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
  -- Repeated review of unchanged capacity is not a new declaration/version.
  IF d.capacity IS DISTINCT FROM v_item->>'capacity' OR d.declaration_scope IS DISTINCT FROM 'PROFILE' THEN
   SELECT coalesce(max(revision),0)+1 INTO v_next FROM private.provider_capacity_declarations_v1 WHERE account_id=NEW.owner_account_id;
   INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id,declared_at)
   VALUES(NEW.owner_account_id,v_category,v_item->>'capacity',v_next,v_latest,gen_random_uuid(),s.created_at);
  END IF;
 END LOOP;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_review_v1(a uuid, c uuid, doc jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; name text; rows jsonb:='[]'; cap jsonb; cat text; rev integer;
 capacity text; missing jsonb:=coalesce(doc->'missingRequired','[]'::jsonb); n integer; existing_count integer; distinct_count integer; unresolved boolean:=false;
 v_application_source jsonb:=doc->'applicationServiceSource';
BEGIN
 -- A conversation draft is allowed; a profile Save never bypasses completeness.
 IF jsonb_typeof(doc#>'{profile,skills}') IS DISTINCT FROM 'array' THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Usluge"'::jsonb,'canAccept',false);
 END IF;
 IF jsonb_array_length(doc#>'{profile,skills}') NOT BETWEEN 1 AND 12
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc#>'{profile,skills}') x
   WHERE jsonb_typeof(x) IS DISTINCT FROM 'string' OR length(btrim(x#>>'{}')) NOT BETWEEN 3 AND 120)
 OR (SELECT count(DISTINCT private.taxonomy_normalize_v1(x)) FROM jsonb_array_elements_text(doc#>'{profile,skills}') x)
      <>jsonb_array_length(doc#>'{profile,skills}') THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Usluge"'::jsonb,'canAccept',false);
 END IF;
 IF length(btrim(coalesce(doc#>>'{profile,displayName}','')))<2 THEN
  missing:=missing||'"Ime"'::jsonb;
 END IF;
 IF doc->>'classificationState' IS DISTINCT FROM 'READY'
 OR jsonb_typeof(doc->'reviewedServiceModes') IS DISTINCT FROM 'array'
 OR jsonb_typeof(doc->'classificationCandidates') IS DISTINCT FROM 'array' THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
    'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Svojstvo pružaoca usluge"'::jsonb,'canAccept',false);
 END IF;
 -- Every offered service has at least one explicit mode; no extra or duplicate modes.
 IF jsonb_array_length(doc->'reviewedServiceModes') NOT BETWEEN 1 AND 24
 OR jsonb_array_length(doc->'reviewedServiceModes')<>jsonb_array_length(doc->'classificationCandidates')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m
   WHERE coalesce(m->>'mode','') NOT IN ('ON_SITE','REMOTE')
    OR NOT coalesce((doc#>'{profile,skills}') ? (m->>'service'),false)
    OR (SELECT count(*) FROM jsonb_array_elements(doc->'reviewedServiceModes') d
      WHERE d->>'service'=m->>'service' AND d->>'mode'=m->>'mode')<>1
    OR (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=m->>'service' AND p->>'mode'=m->>'mode')<>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(doc#>'{profile,skills}') skill
   WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'service'=skill))
 THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Način rada"'::jsonb,'canAccept',false);
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode'='ON_SITE')
 AND (length(btrim(coalesce(doc#>>'{profile,location,city}','')))<2
      OR length(btrim(coalesce(doc#>>'{profile,location,operatingCountryCode}','')))<>2)
 AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(doc#>'{profile,workAreas}','[]'::jsonb)))=0
 THEN missing:=missing||'"Područje rada"'::jsonb; END IF;
 -- Explicit application provenance is a signed review fact, not a taxonomy
 -- reason. Its selected slots must be existing category reuse, never admission
 -- of a new service identity or a mode inferred from the task's geography.
 IF doc?'applicationServiceSource' THEN
   IF jsonb_typeof(v_application_source) IS DISTINCT FROM 'object'
     OR doc->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     OR v_application_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR doc->'activate' IS DISTINCT FROM 'false'::jsonb
     OR jsonb_typeof(v_application_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_application_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_application_source))<>11
     OR coalesce(v_application_source->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
     OR coalesce(v_application_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
     OR NOT coalesce((doc#>'{profile,skills}') ? (v_application_source->>'service'),false)
     OR jsonb_array_length(v_application_source->'selectedModes') NOT BETWEEN 1 AND 2
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements_text(v_application_source->'selectedModes') x)<>jsonb_array_length(v_application_source->'selectedModes')
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'action' IS DISTINCT FROM 'REUSE_EXISTING')
     OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_application_source->'selectedModes') m
       WHERE m NOT IN ('ON_SITE','REMOTE') OR NOT EXISTS(
         SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
         WHERE p->>'service'=v_application_source->>'service' AND p->>'categoryId'=v_application_source->>'categoryId' AND p->>'mode'=m))
     -- The newly added identity must have EXACTLY the explicitly selected modes.
     -- Other previously confirmed services remain outside this restriction.
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
       WHERE (p->>'service'=v_application_source->>'service' OR p->>'categoryId'=v_application_source->>'categoryId')
         AND (p->>'service' IS DISTINCT FROM v_application_source->>'service'
           OR p->>'categoryId' IS DISTINCT FROM v_application_source->>'categoryId'
           OR NOT coalesce((v_application_source->'selectedModes') ? (p->>'mode'),false)))
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 ctx:=private.worker_provider_capacity_context_v1(a,c,private.worker_ai_service_mode_context_v1(a,c));
 FOR name IN SELECT value FROM jsonb_array_elements_text(doc#>'{profile,skills}') LOOP
  SELECT count(*),count(*) FILTER (WHERE x->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')),
   count(DISTINCT x->>'categoryId'),min(x->>'categoryId') INTO n,existing_count,distinct_count,cat
   FROM jsonb_array_elements(doc->'classificationCandidates') x WHERE x->>'service'=name;
  IF n NOT BETWEEN 1 AND 2 OR (existing_count>0 AND (existing_count<>n OR distinct_count<>1))
   THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023'; END IF;
  SELECT value INTO cap FROM jsonb_array_elements(ctx->'services') WHERE value->>'service'=name;
  -- Only the existing owner-confirmed application addition may reuse an
  -- application declaration. A normal Gemini review cannot manufacture one.
  IF v_application_source IS NOT NULL AND v_application_source->>'service'=name THEN
   -- The declaration is the explicit choice carried by the owned Prepare.
   -- The existing latest-revision comparison below still decides freshness.
   SELECT jsonb_build_object('service',name,'categoryId',category.id,'capacity',v_application_source->>'capacity','previousRevision',v_application_source->'previousRevision')
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
   JOIN private.work_taxonomy_categories category ON category.id=task.category_id AND category.label=name AND category.node_kind='SERVICE' AND category.state='ESTABLISHED'
   WHERE ses.account_id=a AND ses.conversation_id=c AND category.id::text=cat
    AND v_application_source->>'applicationId'=app.id::text AND v_application_source->'applicationVersion'=to_jsonb(app.current_version)
    AND v_application_source->>'needId'=task.id::text AND v_application_source->'needRevision'=to_jsonb(task.revision)
    AND v_application_source->>'categoryId'=category.id::text
    AND snap.provider_capacity_category_id=category.id AND snap.worker_profile_id=ses.profile_id
    AND (snap.execution_scope=v_application_source->>'applicationScope' OR (snap.execution_scope IS NULL
      AND NOT private.taxonomy_need_mixed_declared_v2(task.id)
      AND private.taxonomy_need_scope_admitted_v2(task.id,v_application_source->>'applicationScope') IS TRUE
      AND private.taxonomy_need_scope_admitted_v2(task.id,CASE v_application_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE))
    AND private.taxonomy_need_scope_admitted_v2(task.id,v_application_source->>'applicationScope') IS TRUE
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=c);
  ELSIF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
     WHERE p->>'service'=name AND p->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT jsonb_build_object('service',name,'categoryId',d.category_id,'capacity',d.capacity,'previousRevision',d.revision)
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
   JOIN private.provider_capacity_declarations_v1 d ON d.account_id=a AND d.category_id=task.category_id
     AND d.revision=snap.provider_capacity_revision AND d.capacity=snap.provider_capacity
   JOIN private.work_taxonomy_categories category ON category.id=d.category_id AND category.label=name
   WHERE ses.account_id=a AND ses.conversation_id=c AND d.category_id::text=cat
    AND snap.provider_capacity_category_id=d.category_id AND snap.worker_profile_id=ses.profile_id
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'reason' LIKE 'APPLICATION_SERVICE:%')=1
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=name AND p->>'categoryId'=cat AND p->>'action'='REUSE_EXISTING'
       AND p->>'reason'='APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text
       AND p->>'mode'=CASE WHEN task.execution_location_mode='REMOTE' THEN 'REMOTE'
        WHEN task.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=c);
  END IF;
  -- Raw model wire uses an empty categoryId for a new path, but the
  -- canonical V2 capture omits that key. Never declare a provisional ID.
  IF doc->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
   IF existing_count=0 THEN
    IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') x
     WHERE x->>'service'=name AND (coalesce(x->>'action','') NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH') OR x ? 'categoryId'))
    THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023'; END IF;
    cat:=NULL;
   ELSIF cat IS NULL OR cat='' THEN
    RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023';
   END IF;
  END IF;
  rev:=0;capacity:='UNKNOWN';
  IF cat IS NOT NULL THEN
   SELECT coalesce(max(revision),0) INTO rev FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND category_id=cat::uuid;
  END IF;
  IF cap->>'capacity' IN ('PRIVATE','BUSINESS') AND cap->'previousRevision'=to_jsonb(rev)
    AND (cap->>'categoryId' IS NOT DISTINCT FROM cat OR (cap->'categoryId'='null'::jsonb AND rev=0))
   THEN capacity:=cap->>'capacity'; END IF;
  unresolved:=unresolved OR capacity='UNKNOWN';
  rows:=rows||jsonb_build_array(jsonb_build_object('service',name,'categoryId',cat,'capacity',capacity,
     'previousRevision',CASE WHEN capacity='UNKNOWN' THEN 0 ELSE rev END));
 END LOOP;
 IF unresolved THEN missing:=missing||'"Svojstvo pružaoca usluge"'::jsonb; END IF;
 RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1','reviewedProviderCapacities',rows,
   'missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
END $function$;
-- Existing profile trigger and service-only revocation entry point retain
-- their identities; this replaces only the lexical V2 retention path.
CREATE OR REPLACE FUNCTION private.sync_worker_skills_to_taxonomy_capabilities(p_account_id uuid, p_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_saved_skills text[];v_profile_id uuid;
 v_skill text;v_norm text;v_cat_id uuid;v_match_count integer;
 v_retained_ids uuid[]:=ARRAY[]::uuid[];
 v_unmapped_labels text[]:=ARRAY[]::text[];
 v_revoked integer:=0;v_revoked_acceptances integer:=0;
BEGIN
 IF private.closure_taxonomy_profile_erasing_v1(p_account_id) THEN
 RETURN jsonb_build_object('success',true,'workerAccountId',p_account_id,'assignedCount',0,'assignedCategoryIds','[]'::jsonb,
 'retainedExistingCategoryCount',0,'retainedExistingCategoryIds','[]'::jsonb,'revokedCount',0,'revokedRelatedAcceptances',0,
 'unmappedSkillLabels','[]'::jsonb,'openNeedsRequeued',0,'newCapabilityAuthority','NONE','notificationAuthority','NONE');END IF;
 PERFORM private.closure_assert_open(p_account_id);
 IF p_account_id IS NULL THEN
   RAISE EXCEPTION 'WORKER_ACCOUNT_REQUIRED' USING errcode='22023';
 END IF;
 SELECT COALESCE(p.skills,ARRAY[]::text[]),p.id INTO v_saved_skills,v_profile_id
 FROM public.app_profiles p
 WHERE p.account_id=p_account_id AND p.kind='WORKER'
 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_PROFILE_REQUIRED' USING errcode='55000'; END IF;
 IF v_saved_skills IS DISTINCT FROM COALESCE(p_skills,ARRAY[]::text[]) THEN
   RAISE EXCEPTION 'TAXONOMY_PROFILE_SKILLS_MISMATCH' USING errcode='22023';
 END IF;
 -- A canonical/registered-alias match is used ONLY to decide which already
 -- confirmed capability is still mentioned by the worker. This is not consent.
 -- No invented ON_SITE mode, no nearest-parent inference and no new records.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
  -- The signed binding is the only identity source for V2. Current profile
  -- labels can remove an already-bound competence, never choose or revive it.
  -- No canonical-name/alias lookup, no inferred mode, no new authority.
  WITH retained AS (
   SELECT item->>'service' AS service,cap.category_id
   FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id
    AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at
   JOIN private.worker_ai_saves s ON s.account_id=m.worker_account_id
    AND s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
   JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=s.account_id
    AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
    AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=s.account_id
    AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id
    AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=b.catalog_version
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE cap.worker_account_id=p_account_id AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded
    AND cap.updated_at<=m.confirmed_at
    AND s.receipt->>'profileId'=v_profile_id::text AND s.receipt->>'accountId'=p_account_id::text
    AND s.receipt->>'reviewId'=r.id::text AND s.receipt->'saved'='true'::jsonb
    AND s.receipt->'authoritative'='true'::jsonb
    AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
    AND r.envelope->>'classificationState'='READY' AND r.envelope->'canAccept'='true'::jsonb
    AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=p_account_id::text
    AND r.envelope->>'reviewId'=r.id::text AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
    AND r.envelope->>'displayedContentDigest'=batch.review_digest
    AND batch.review_digest=encode(extensions.digest(
      ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
    AND batch.plans=r.envelope->'classificationCandidates'
    AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
    AND batch.result->'requiresBinding'='true'::jsonb
    AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
    AND item->>'categoryId'=cap.category_id::text AND item->>'mode'=m.execution_scope
    AND item->'handoff' IS NOT DISTINCT FROM m.handoff
    AND item->>'service'=ANY(v_saved_skills)
    AND (r.envelope#>'{profile,skills}') ? (item->>'service')
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedServiceModes') mode
      WHERE mode->>'service'=item->>'service' AND mode->>'mode'=m.execution_scope)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
      WHERE newer.account_id=s.account_id AND newer.review_id<>s.review_id
       AND newer.receipt->>'profileId'=v_profile_id::text AND newer.created_at>=s.created_at)
  ), unambiguous AS (
   SELECT min(category_id::text)::uuid AS category_id FROM retained
   GROUP BY service HAVING count(DISTINCT category_id)=1
  )
  SELECT coalesce((SELECT array_agg(DISTINCT category_id) FROM unambiguous),ARRAY[]::uuid[]),
    coalesce((SELECT array_agg(skill) FROM unnest(v_saved_skills) skill
      WHERE NOT EXISTS(SELECT 1 FROM retained r WHERE r.service=skill)),ARRAY[]::text[])
  INTO v_retained_ids,v_unmapped_labels;
 ELSE
 FOREACH v_skill IN ARRAY v_saved_skills LOOP
   v_skill:=btrim(COALESCE(v_skill,''));
   IF char_length(v_skill) NOT BETWEEN 3 AND 120 THEN
     v_unmapped_labels:=array_append(v_unmapped_labels,v_skill);
     CONTINUE;
   END IF;
   v_norm:=private.taxonomy_normalize_v1(v_skill);
   SELECT count(DISTINCT c.id),min(c.id::text)::uuid
      INTO v_match_count,v_cat_id
   FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED'
     AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
       WHERE m.category_id=c.id)
     AND (c.canonical_key=v_norm OR EXISTS(
       SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=v_norm));
   -- Retain only an ALREADY ACTIVE capability certified by this owner's
   -- saved review and successful binder. Natural wording is local to that
   -- signed service, never a global alias or permission to create/revive skills.
   -- Keep canonical/alias ambiguity fail-closed; fallback applies to no match.
   IF v_match_count=0 THEN
     SELECT count(DISTINCT c.id),min(c.id::text)::uuid
       INTO v_match_count,v_cat_id
     FROM private.work_taxonomy_worker_capabilities cap
     JOIN private.taxonomy_confirmed_worker_modes_v1 mode
       ON mode.worker_account_id=cap.worker_account_id AND mode.category_id=cap.category_id
     JOIN private.work_taxonomy_categories c ON c.id=cap.category_id
     JOIN private.work_taxonomy_category_modes cm
       ON cm.category_id=c.id AND cm.execution_scope=mode.execution_scope
     JOIN private.worker_ai_saves saved
       ON saved.account_id=mode.worker_account_id AND saved.review_id=mode.source_review_id
       AND saved.client_request_id=mode.source_request_key
     JOIN private.work_taxonomy_worker_bindings_v1 binding
       ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
       AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile_id
     JOIN private.worker_ai_reviews review
       ON review.id=saved.review_id AND review.account_id=saved.account_id
     JOIN private.work_taxonomy_review_batches_v1 batch
       ON batch.owner_account_id=saved.account_id AND batch.request_key=saved.client_request_id
       AND batch.source_review_id=saved.review_id AND batch.purpose='WORKER_CAPABILITY'
     CROSS JOIN LATERAL jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
     WHERE cap.worker_account_id=p_account_id AND cap.excluded IS FALSE
       AND cap.origin='WORKER_CONFIRMED' AND mode.active IS TRUE
       AND mode.confirmed_at=cap.confirmed_at AND mode.confirmed_at=binding.bound_at
       AND c.state='ESTABLISHED' AND private.taxonomy_category_path_valid_v1(c.id)
       AND binding.result->>'status'='BOUND_WORKER_SERVICES'
       AND saved.receipt->>'profileId'=v_profile_id::text
       AND saved.receipt->>'profileStatus'='ACTIVE'
       AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
       AND saved.created_at<=review.expires_at
       AND review.envelope->>'profileId'=v_profile_id::text
       AND review.envelope->'canAccept'='true'::jsonb
       AND review.envelope->>'classificationState'='READY'
       AND review.envelope->'classificationCandidates'=batch.plans
       AND review.envelope->>'displayedContentDigest'=batch.review_digest
       AND batch.review_digest=encode(extensions.digest(
         ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,'sha256'),'hex')
       AND batch.result->>'status'='COMMITTED'
       AND batch.result->'requiresBinding'='true'::jsonb
       AND plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
       AND plan.value->>'categoryId'=c.id::text
       AND plan.value->>'mode'=mode.execution_scope
       AND private.taxonomy_normalize_v1(plan.value->>'service')=v_norm
       AND plan.value ? 'categoryLabel' AND plan.value ? 'categoryParentId'
       AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
       AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
           IS NOT DISTINCT FROM plan.value->'categoryParentId'
       AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
         WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
       AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
       AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=mode.execution_scope
       AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=v_norm
       AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(review.envelope#>'{profile,skills}') skill(value)
         WHERE private.taxonomy_normalize_v1(skill.value)=v_norm)
       AND EXISTS(SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedServiceModes') consent(value)
         WHERE private.taxonomy_normalize_v1(consent.value->>'service')=v_norm
           AND consent.value->>'mode'=mode.execution_scope);
   END IF;
   IF v_match_count<>1 OR v_cat_id IS NULL THEN
     v_unmapped_labels:=array_append(v_unmapped_labels,v_skill);
     CONTINUE;
   END IF;
   IF NOT v_cat_id=ANY(v_retained_ids) THEN
     v_retained_ids:=array_append(v_retained_ids,v_cat_id);
   END IF;
 END LOOP;
 END IF;
 -- Explicitly removed or now-ambiguous worker services lose existing legacy
 -- eligibility and related opt-ins. Retained rows are NOT refreshed/revived.
 UPDATE private.work_taxonomy_worker_capabilities w
 SET excluded=true,allow_related_offers=false,updated_at=statement_timestamp()
 WHERE w.worker_account_id=p_account_id
   AND NOT (w.category_id=ANY(v_retained_ids))
   AND (NOT w.excluded OR w.allow_related_offers);
 GET DIAGNOSTICS v_revoked=ROW_COUNT;
 DELETE FROM private.work_taxonomy_related_acceptances a
 WHERE a.worker_account_id=p_account_id
   AND NOT (a.source_category_id=ANY(v_retained_ids));
 GET DIAGNOSTICS v_revoked_acceptances=ROW_COUNT;
 -- Deliberately NO requeue: Save is not a taxonomy binder receipt. A signed
 -- reconciler may later schedule matching only after both sides are bound.
 RETURN jsonb_build_object(
   'success',true,'workerAccountId',p_account_id,
   'assignedCount',0,'assignedCategoryIds','[]'::jsonb,
   'retainedExistingCategoryCount',cardinality(v_retained_ids),
   'retainedExistingCategoryIds',to_jsonb(v_retained_ids),
   'revokedCount',v_revoked,
   'revokedRelatedAcceptances',v_revoked_acceptances,
   'unmappedSkillLabels',to_jsonb(v_unmapped_labels),
   'openNeedsRequeued',0,
   'newCapabilityAuthority','NONE',
   'notificationAuthority','NONE'
 );
END $function$;
-- Existing AFTER INSERT binding trigger is the single V2 queue entry.
CREATE OR REPLACE FUNCTION private.taxonomy_signed_binding_requeue_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_valid boolean:=false;
BEGIN
  IF TG_OP<>'INSERT'
    OR NEW.result->>'dispatchAuthority'<>'NONE'
    OR NEW.result->>'notificationAuthority'<>'NONE' THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME='work_taxonomy_need_bindings_v1' THEN
    IF NEW.result->>'status'<>'BOUND_NEED_REVISION' THEN RETURN NEW; END IF;
    -- Recheck CURRENT requester revision and category. The binder holds the
    -- same Need row lock and has just inserted the signed snapshot.
    SELECT EXISTS(
      SELECT 1 FROM public.needs n
      JOIN private.work_taxonomy_need_snapshots snap
        ON snap.need_id=n.id AND snap.need_revision=n.revision
       AND snap.category_id=n.category_id
      WHERE n.id=NEW.need_id AND n.requester_account_id=NEW.owner_account_id
        AND n.revision=NEW.need_revision AND n.category_id=NEW.category_id
        AND n.status IN ('PUBLISHED','SELECTION')
        AND n.remaining_search_closed_at IS NULL
        AND (n.response_deadline IS NULL OR n.response_deadline>statement_timestamp())
        AND snap.reviewed_by_requester AND snap.classification_state='CONFIRMED'
    ) INTO v_valid;
    IF v_valid THEN
      -- Requeue, not dispatch. The next scheduler tick still enforces every
      -- signed service/scope, capacity, area, time, budget and duplicate gate.
      PERFORM private.enqueue_dispatch(NEW.need_id,statement_timestamp());
    END IF;
  ELSIF TG_TABLE_NAME='work_taxonomy_worker_bindings_v1' THEN
    IF coalesce(NEW.result->>'status','') NOT IN ('BOUND_WORKER_SERVICES','BOUND_WORKER_SERVICES_V2') THEN RETURN NEW; END IF;
    IF NEW.result->>'status'='BOUND_WORKER_SERVICES_V2' AND NOT EXISTS(
      SELECT 1 FROM private.worker_ai_saves s
      JOIN private.work_taxonomy_review_batches_v1 b
       ON b.owner_account_id=s.account_id AND b.request_key=s.client_request_id
       AND b.source_review_id=s.review_id AND b.purpose='WORKER_CAPABILITY'
      WHERE s.account_id=NEW.owner_account_id AND s.review_id=NEW.source_review_id
       AND s.client_request_id=NEW.request_key AND s.receipt->>'profileId'=NEW.profile_id::text
       AND s.receipt->>'profileStatus'='ACTIVE'
       AND s.receipt->'authoritative'='true'::jsonb AND s.receipt->'saved'='true'::jsonb
       AND b.catalog_version=NEW.catalog_version
       AND b.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND b.result->>'status'='COMMITTED_V2'
    ) THEN RETURN NEW; END IF;
    SELECT EXISTS(
      SELECT 1 FROM public.app_profiles p
      JOIN private.taxonomy_confirmed_worker_modes_v1 m
        ON m.worker_account_id=p.account_id
       AND m.source_review_id=NEW.source_review_id
       AND m.source_request_key=NEW.request_key
       AND m.active
      WHERE p.id=NEW.profile_id AND p.account_id=NEW.owner_account_id
        AND p.kind='WORKER' AND p.profile_status='ACTIVE'
    ) INTO v_valid;
    IF v_valid THEN
      -- Existing bounded/idempotent world-scoped requeue (max 200 Need rows).
      -- Nothing here grants an ability or emits a notification.
      PERFORM private.requeue_open_needs_for_worker_v5(NEW.owner_account_id);
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Queue failures must never undo a verified owner Save/UUID receipt.
  -- Only a sanitized SQLSTATE; no account IDs, addresses, skills or task text.
  RAISE LOG 'TAXONOMY_BOUND_REQUEUE_FAILED:%',SQLSTATE;
  RETURN NEW;
END
$function$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai15_worker_save_v2.candidate.sql =====
-- Consolidation: run only after AI12 cleanup postimage; never restore retired availability writes.
-- AI-15.4 existing Save and activation candidate. Not a migration.
-- Requires AI-15.3 binders, V2 Prepare/reader/activation integration, NEED
-- persistence, outbox commit and dispatch qualification. Do not deploy alone.

DO $ai15_save_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.worker_remote_only_activation_ready_v1(uuid,text[])'::regprocedure)) IS DISTINCT FROM '935bd52f260fb62c699ad30feb5588fe' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: worker_remote_only_activation_ready_v1'; END IF;
 IF md5(pg_get_functiondef('private.complete_worker_profile_v1(uuid,uuid,text)'::regprocedure)) IS DISTINCT FROM '4196f97074547f0a639efd794feb97b8' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: complete_worker_profile_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'a22c89ea51142ec3c09ae0bc22ae3eda' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: rpc_save_worker_ai_review (AI12 cleanup must precede)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_bind_ready_reviews_service(integer)'::regprocedure)) IS DISTINCT FROM '1afbb477451d1a7ce6c1367560a56f43' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: rpc_taxonomy_bind_ready_reviews_service'; END IF;
 IF md5(pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '0ad06a48c28404fb5171c1530de5285e' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: worker_ai_service_mode_context_v1'; END IF;
END $ai15_save_preimage$;

-- Pending canonical V2 direct offer port: no new V1 Prepare or draft
-- after typed cutover. Ownership/version checks and passive read stay intact.
-- Coordinate writer pause at cutover; do not invert existing lock order.
DO $legacy_application_prepare$
DECLARE r record; target regprocedure; d text; original jsonb;
 anchor text:=$old$  IF NOT FOUND OR profile.profile_status<>'ACTIVE' THEN
    RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING errcode='42501';
  END IF;$old$;
 replacement text;
BEGIN
 FOR r IN SELECT * FROM (VALUES
  ('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)','f34071223df9b206bf37417b292d6f9b','{postgres=X/postgres}'),
  ('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)','2aa38f415ccb719bf3b4713a093b457c','{postgres=X/postgres,authenticated=X/postgres}')
 ) AS v(signature,definition_md5,expected_acl)
 LOOP
  target:=to_regprocedure(r.signature);
  IF target IS NULL OR (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p
    WHERE p.oid=target AND p.proacl::text=r.expected_acl AND p.provolatile='v'
      AND p.prosecdef AND pg_get_userbyid(p.proowner)='postgres')
      IS DISTINCT FROM r.definition_md5
  THEN RAISE EXCEPTION 'AI15_LEGACY_APPLICATION_PREPARE_PREIMAGE_DRIFT: %',r.signature; END IF;
  SELECT pg_get_functiondef(p.oid),to_jsonb(p)-'prosrc' INTO d,original FROM pg_proc p WHERE p.oid=target;
  IF array_length(string_to_array(d,anchor),1) IS DISTINCT FROM 2
  THEN RAISE EXCEPTION 'AI15_LEGACY_APPLICATION_PREPARE_ANCHOR_DRIFT: %',r.signature; END IF;
  replacement:=anchor||$guard$
  IF p_prepare AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories AS root_category
      WHERE root_category.state='ESTABLISHED' AND root_category.node_kind='ROOT') THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;$guard$;
  EXECUTE replace(d,anchor,replacement);
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
  THEN RAISE EXCEPTION 'AI15_LEGACY_APPLICATION_PREPARE_METADATA_DRIFT: %',r.signature; END IF;
 END LOOP;
END $legacy_application_prepare$;
CREATE OR REPLACE FUNCTION private.worker_ai_service_mode_context_v1(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_session private.worker_ai_sessions; v_profile_id uuid;
 v_item jsonb; v_projection jsonb; v_hints jsonb; v_source text; v_turn_resolved boolean:=false;
 v_saved_services jsonb:='[]';v_draft_services jsonb:='[]';v_unresolved jsonb:='[]';
 v_prior_review jsonb;v_prior_draft jsonb:='[]';v_prior_valid boolean:=false;
 v_typed boolean;v_profile_status text;

BEGIN
 SELECT * INTO v_session FROM private.worker_ai_sessions
 WHERE account_id=p_account_id AND conversation_id=p_conversation_id;
 IF NOT FOUND OR v_session.base_hash IS DISTINCT FROM private.worker_ai_source_hash(p_account_id)
    OR jsonb_typeof(v_session.candidate->'skills') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'WORKER_AI_NOT_EDITABLE' USING errcode='55000'; END IF;
 v_profile_id:=v_session.profile_id;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 SELECT p.profile_status INTO v_profile_status FROM public.app_profiles p
 WHERE p.id=v_profile_id AND p.account_id=p_account_id AND p.kind='WORKER';
 -- Read durable signed choices for independently surviving services. V2 DRAFT
 -- Save has a real binding too: this is persisted intent, NOT ACTIVE status
 -- or matching permission. The actual fit still requires an ACTIVE profile.
 -- A newer pending addition is not authority to erase an older bound service.
 -- Source hash above still ties this context to the current owned profile.
 WITH names AS (
  SELECT skill AS service,private.taxonomy_normalize_v1(skill) AS service_key
  FROM jsonb_array_elements_text(v_session.candidate->'skills') n(skill)
  WHERE EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=v_profile_id
    AND p.account_id=p_account_id AND p.kind='WORKER'
    AND (p.profile_status='ACTIVE' OR (v_typed AND p.profile_status='DRAFT'))
    AND (SELECT count(*) FROM unnest(p.skills) saved_skill
      WHERE private.taxonomy_normalize_v1(saved_skill)=private.taxonomy_normalize_v1(skill))=1)
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=p_account_id AND s.receipt->>'profileId'=v_profile_id::text
   AND (v_profile_status='ACTIVE' OR (v_typed AND v_profile_status='DRAFT'
     AND s.receipt->>'profileStatus'='DRAFT'
     AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
       WHERE newer.account_id=p_account_id AND newer.receipt->>'profileId'=v_profile_id::text
         AND newer.review_id<>s.review_id AND newer.created_at>=s.created_at)))
   AND (EXISTS(
    SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m WHERE m.worker_account_id=p_account_id
     AND m.active AND m.source_review_id=s.review_id AND m.source_request_key=s.client_request_id))
   AND s.receipt->>'accountId'=p_account_id::text AND s.receipt->>'reviewId'=r.id::text
   AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
   AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=p_account_id::text
   AND r.envelope->>'reviewId'=r.id::text AND r.envelope->'canAccept'='true'::jsonb
   AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
   AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
     ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')

 ), bound AS (
  SELECT n.service,m.execution_scope AS mode,m.handoff,c.id AS category_id
  FROM names n JOIN private.work_taxonomy_categories c ON c.state='ESTABLISHED'
  JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=c.id AND m.execution_scope=cm.execution_scope
   AND m.worker_account_id=p_account_id AND m.active
  JOIN private.work_taxonomy_worker_capabilities cap ON cap.category_id=c.id AND cap.worker_account_id=p_account_id
   AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
  JOIN saved s ON s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   AND s.envelope->>'classificationState'='READY'
  JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=p_account_id
   AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
   AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   AND b.result->>'status'=(CASE WHEN s.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
   AND b.result->>'workerProfileId'=v_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=p_account_id
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'=(CASE WHEN s.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   AND (s.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' OR batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2')
   AND batch.result->'requiresBinding'='true'::jsonb
   AND batch.catalog_version=b.catalog_version AND batch.plans=s.envelope->'classificationCandidates'
   AND batch.review_digest=s.envelope->>'displayedContentDigest'
   AND jsonb_typeof(batch.plans)='array' AND jsonb_typeof(batch.result->'items')='array'
   AND b.result->'serviceModeCount'=to_jsonb(jsonb_array_length(batch.plans))
   AND jsonb_array_length(batch.result->'items')=jsonb_array_length(batch.plans)
   AND jsonb_array_length(s.envelope->'reviewedServiceModes')=jsonb_array_length(batch.plans)
  WHERE m.execution_scope IN ('ON_SITE','REMOTE')
   AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
    WHERE choice.worker_profile_id=v_profile_id AND choice.worker_account_id=p_account_id
     AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at IS NOT NULL
     AND m.execution_scope=ANY(choice.modes))
   -- Compare the saved service key, preserving n.service for display. Formatting
   -- changes are not a new skill; arbitrary synonyms still require signed IDs.
   AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(s.envelope#>'{profile,skills}') skill(value)
     WHERE private.taxonomy_normalize_v1(skill.value)=n.service_key)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(s.envelope->'reviewedServiceModes') selected(value)
     WHERE private.taxonomy_normalize_v1(selected.value->>'service')=n.service_key
       AND selected.value->>'mode'=m.execution_scope)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') result(value)
     WHERE private.taxonomy_normalize_v1(result.value->>'service')=n.service_key
       AND result.value->>'mode'=m.execution_scope AND result.value->>'categoryId'=c.id::text)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) plan WHERE private.taxonomy_normalize_v1(plan->>'service')=n.service_key
    AND plan->>'mode'=m.execution_scope AND (plan->'handoff') IS NOT DISTINCT FROM m.handoff)
   AND (m.handoff IS NULL OR (m.execution_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(m.handoff)))
   AND (SELECT count(*) FROM names same WHERE same.service_key=n.service_key)=1
   AND (
    -- A V2 saved identity is the same signed canonical ID and frozen path,
    -- not a new lexical guess. Selectable parents remain selectable.
    (s.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' AND c.node_kind='SERVICE'
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') item
      JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) path ON path.depth=0 AND path.category_id=c.id AND path.mode_supported
      WHERE item->>'service'=n.service AND item->>'mode'=m.execution_scope
       AND item->>'categoryId'=c.id::text AND item->'handoff' IS NOT DISTINCT FROM m.handoff
       AND item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',c.id,'pathFingerprint',path.path_fingerprint))))
    OR (s.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' AND (
    -- Preserve exact/registered-alias resolution, including ambiguity refusal.
    ((c.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=n.service_key))
     AND (SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=1)
    OR
    -- A local signed service may name an already-bound ID without a global alias.
    -- This branch only describes existing active authority; it never grants it.
    ((SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=0
     AND s.receipt->>'profileStatus'='ACTIVE'
     AND private.taxonomy_category_path_valid_v1(c.id)
     AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
       WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
       WHERE plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
        AND private.taxonomy_normalize_v1(plan.value->>'service')=n.service_key AND plan.value->>'mode'=m.execution_scope
        AND (plan.value->'handoff') IS NOT DISTINCT FROM m.handoff
        AND plan.value->>'categoryId'=c.id::text
        AND jsonb_typeof(plan.value->'categoryLabel')='string'
        AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
        AND plan.value ? 'categoryParentId'
        AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
            IS NOT DISTINCT FROM plan.value->'categoryParentId'
        AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
        AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=m.execution_scope
        AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=n.service_key))
    ))
   )

 ) SELECT coalesce(jsonb_agg(DISTINCT (jsonb_build_object('service',service,'mode',mode,
   'categoryId',category_id)||CASE WHEN handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff)
     ELSE '{}'::jsonb END)),'[]'::jsonb) INTO v_saved_services FROM bound;


 -- Reopen only the latest unchanged owned DRAFT Save as proposals. These rows
 -- stay draftServices: they grant no active capability or notification consent.
 IF NOT v_typed AND v_session.revision=0 AND v_session.candidate=private.worker_ai_initial(p_account_id)
   AND EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=v_profile_id
     AND p.account_id=p_account_id AND p.kind='WORKER' AND p.profile_status='DRAFT')
   AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=p_conversation_id)
   AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 h
     WHERE h.account_id=p_account_id AND h.conversation_id=p_conversation_id)
 THEN
   WITH latest AS (
     SELECT s.* FROM private.worker_ai_saves s WHERE s.account_id=p_account_id
       AND s.receipt->>'profileId'=v_profile_id::text
     ORDER BY s.created_at DESC,s.review_id DESC LIMIT 1
   )
   SELECT r.envelope INTO v_prior_review FROM latest s
   JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
   JOIN private.worker_ai_sessions prior ON prior.conversation_id=r.conversation_id
     AND prior.account_id=p_account_id AND prior.profile_id=v_profile_id
   JOIN public.ai_conversations conv ON conv.id=r.conversation_id
     AND conv.account_id=p_account_id AND conv.purpose='PROFILE' AND conv.status='COMPLETED'
   WHERE s.receipt->>'accountId'=p_account_id::text
     AND s.receipt->>'reviewId'=r.id::text AND s.receipt->>'conversationId'=r.conversation_id::text
     AND s.receipt->>'profileStatus'='DRAFT'
     AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
     AND r.envelope->>'accountId'=p_account_id::text AND r.envelope->>'profileId'=v_profile_id::text
     AND r.envelope->>'reviewId'=r.id::text AND r.envelope->>'conversationId'=r.conversation_id::text
     AND r.envelope->'revision'=to_jsonb(r.revision) AND prior.revision=r.revision
     AND prior.base_hash=v_session.base_hash AND prior.candidate=v_session.candidate
     AND prior.safety NOT IN ('BLOCK','REVIEW')
     AND r.envelope->'profile'=v_session.candidate
     AND r.envelope->'activate'='false'::jsonb AND r.envelope->'canAccept'='true'::jsonb
     AND r.envelope->>'classificationState'='READY'
     AND r.envelope->'classificationCatalogVersion'=
       (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
     AND r.envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
     AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
     AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
       ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
     AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves other WHERE other.account_id=p_account_id
       AND other.receipt->>'profileId'=v_profile_id::text AND other.created_at=s.created_at
       AND other.review_id<>s.review_id);
   IF jsonb_typeof(v_prior_review->'classificationCandidates')='array'
      AND jsonb_typeof(v_prior_review->'reviewedServiceModes')='array'
      AND jsonb_array_length(v_prior_review->'classificationCandidates') BETWEEN 1 AND 12
      AND jsonb_array_length(v_prior_review->'classificationCandidates')=
          jsonb_array_length(v_prior_review->'reviewedServiceModes')
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_session.candidate->'skills') skill
        WHERE (SELECT count(*) FROM jsonb_array_elements_text(v_session.candidate->'skills') other
          WHERE private.taxonomy_normalize_v1(other)=private.taxonomy_normalize_v1(skill))<>1)
   THEN
     v_prior_valid:=true;
     FOR v_item IN SELECT value FROM jsonb_array_elements(v_prior_review->'classificationCandidates') LOOP
       -- Exact/alias plans intentionally omit semantic label/parent witnesses.
       -- Re-run their exact projection; semantic synonyms retain signed IDs.
       v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
         jsonb_build_array(v_item->>'service'),jsonb_build_array(jsonb_build_object(
           'service',v_item->>'service','mode',v_item->>'mode')));
       IF v_item->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
         OR v_item->>'mode' IS NULL OR v_item->>'mode' NOT IN ('ON_SITE','REMOTE')
         OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_session.candidate->'skills') skill
           WHERE skill=v_item->>'service')
         OR (SELECT count(*) FROM jsonb_array_elements(v_prior_review->'classificationCandidates') p
           WHERE p->>'service'=v_item->>'service' AND p->>'mode'=v_item->>'mode')<>1
         OR (SELECT count(*) FROM jsonb_array_elements(v_prior_review->'reviewedServiceModes') m
           WHERE m->>'service'=v_item->>'service' AND m->>'mode'=v_item->>'mode')<>1
         OR private.taxonomy_risk_triage_v1(v_item->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
         OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
           JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=v_item->>'mode'
           WHERE c.id::text=v_item->>'categoryId' AND c.state='ESTABLISHED'
             AND ((v_projection->>'status'='READY'
               AND v_projection#>>'{classificationCandidates,0,categoryId}'=c.id::text)
              OR (v_item?'categoryParentId' AND c.label=v_item->>'categoryLabel'
               AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)=v_item->'categoryParentId'))
             AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
             AND private.taxonomy_category_path_valid_v1(c.id)
             AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
               WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
         OR (v_item?'handoff' AND (v_item->>'mode'<>'REMOTE'
           OR private.taxonomy_handoff_valid_v1(v_item->'handoff') IS NOT TRUE))
         OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_prior_review->'classificationCandidates') other
           WHERE other->>'categoryId'=v_item->>'categoryId' AND other->>'mode'=v_item->>'mode'
             AND other->'handoff' IS DISTINCT FROM v_item->'handoff')
       THEN v_prior_valid:=false;EXIT; END IF;
       v_prior_draft:=v_prior_draft||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode','categoryId',v_item->>'categoryId')
         ||CASE WHEN v_item?'handoff' THEN jsonb_build_object('handoff',v_item->'handoff') ELSE '{}'::jsonb END);
     END LOOP;
     IF v_prior_valid AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_session.candidate->'skills') skill
       WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_prior_draft) p WHERE p->>'service'=skill))
     THEN v_draft_services:=v_prior_draft; END IF;
   END IF;
 END IF;

 -- Latest current-source hints are separate proposals. Even an exact category
 -- and mode here are not saved consent and must never replace the baseline.
 v_source:=encode(extensions.digest(convert_to(
   v_session.candidate::text||'|'||v_session.revision::text||'|'||v_session.base_hash,'UTF8'),'sha256'),'hex');
 IF v_typed THEN
   -- A typed receipt is still draft intent. Preserve the actual proposal (including
   -- a new path without an ID), never route it through the retired leaf resolver.
   -- The Edge revalidates against the current snapshot before carrying it forward.
   SELECT coalesce(jsonb_agg(jsonb_build_object(
      'service',p->>'service','mode',p->>'mode','categoryId',p->'categoryId','proposal',p-'handoff')
      ||CASE WHEN p?'handoff' THEN jsonb_build_object('handoff',p->'handoff') ELSE '{}'::jsonb END),'[]'::jsonb)
     INTO v_prior_draft
   FROM private.work_taxonomy_gemini_turn_hints_v1 h
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(h.proposals)='array' THEN h.proposals ELSE '[]'::jsonb END) p
   WHERE h.id=(SELECT latest.id FROM private.work_taxonomy_gemini_turn_hints_v1 latest
     WHERE latest.purpose='WORKER_CAPABILITY' AND latest.account_id=p_account_id
       AND latest.conversation_id=p_conversation_id AND latest.source_fingerprint=v_source
     ORDER BY latest.created_at DESC,latest.id DESC LIMIT 1)
     AND h.catalog_resolution->>'schema'='CATALOG_CAPTURE_V2'
     AND h.catalog_resolution->>'state'='RESOLVED'
     AND p->>'schema'='CATALOG_PROPOSAL_V2'
     AND p->>'catalogFingerprint'=h.catalog_resolution->>'catalogFingerprint'
     AND p->'version'=to_jsonb(h.catalog_version)
     AND p->>'mode' IN ('ON_SITE','REMOTE')
     AND (v_session.candidate->'skills') ? (p->>'service');
   IF jsonb_array_length(v_prior_draft)>0 THEN v_draft_services:=v_prior_draft; END IF;
 ELSE
 SELECT h.proposals,coalesce(h.catalog_resolution->>'state'='RESOLVED',false) INTO v_hints,v_turn_resolved FROM private.work_taxonomy_turn_hints_resolved_v1 h
 WHERE h.purpose='WORKER_CAPABILITY' AND h.account_id=p_account_id
   AND h.conversation_id=p_conversation_id AND h.source_fingerprint=v_source
   AND h.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton=true)
 ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 IF jsonb_typeof(v_hints)='array' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(v_hints) LOOP
     IF v_item->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
        OR v_item->>'mode' NOT IN ('ON_SITE','REMOTE')
        OR v_item->>'categoryId' IS NULL
        OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_session.candidate->'skills') skill(value)
          WHERE skill.value=to_jsonb(v_item->>'service'))
        OR (SELECT count(*) FROM jsonb_array_elements(v_session.candidate->'skills') skill(value)
            WHERE private.taxonomy_normalize_v1(skill.value#>>'{}')=
                  private.taxonomy_normalize_v1(v_item->>'service'))<>1
     THEN CONTINUE; END IF;
     v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
       jsonb_build_array(v_item->>'service'),jsonb_build_array(
         jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode')));
     IF v_turn_resolved OR (v_projection->>'status'='READY'
        AND v_projection#>>'{classificationCandidates,0,categoryId}'=v_item->>'categoryId')
     THEN v_draft_services:=v_draft_services||jsonb_build_array(jsonb_build_object(
       'service',v_item->>'service','mode',v_item->>'mode','categoryId',v_item->>'categoryId')
        ||case when v_item ? 'handoff' then jsonb_build_object('handoff',v_item->'handoff') else '{}'::jsonb end);
     END IF;
   END LOOP;
 END IF;
 END IF;
 SELECT coalesce(jsonb_agg(value ORDER BY value->>'service',value->>'mode',value->>'categoryId'),'[]'::jsonb)
 INTO v_saved_services FROM (SELECT DISTINCT value FROM jsonb_array_elements(v_saved_services)) rows;
 SELECT coalesce(jsonb_agg(value ORDER BY value->>'service',value->>'mode',value->>'categoryId'),'[]'::jsonb)
 INTO v_draft_services FROM (SELECT DISTINCT value FROM jsonb_array_elements(v_draft_services)) rows;
 SELECT coalesce(jsonb_agg(value ORDER BY value#>>'{}'),'[]'::jsonb) INTO v_unresolved
 FROM (SELECT DISTINCT skill.value FROM jsonb_array_elements(v_session.candidate->'skills') skill(value)
   WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_saved_services||v_draft_services) known(value)
     WHERE known.value->>'service'=skill.value#>>'{}')) unresolved;
 RETURN jsonb_build_object('schemaVersion','WORKER_SERVICE_MODE_CONTEXT_V1','revision',v_session.revision,
   'savedServices',v_saved_services,'draftServices',v_draft_services,'unresolvedServices',v_unresolved);
END $function$;

CREATE OR REPLACE FUNCTION private.worker_remote_only_activation_ready_v1(p_account uuid, p_skills text[])
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_skill text;v_norm text;v_category uuid;v_matches bigint;v_profile uuid;
BEGIN
 IF p_account IS NULL OR p_skills IS NULL OR cardinality(p_skills)=0 THEN RETURN false; END IF;
 SELECT id INTO v_profile FROM public.app_profiles
 WHERE account_id=p_account AND kind='WORKER' AND skills=p_skills;
 IF v_profile IS NULL THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
   JOIN private.work_taxonomy_worker_capabilities cap
    ON cap.worker_account_id=m.worker_account_id AND cap.category_id=m.category_id
   WHERE m.worker_account_id=p_account AND m.active
    AND cap.excluded IS FALSE AND m.execution_scope IS DISTINCT FROM 'REMOTE')
 THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   -- Use the same current owned signed identity as matching; spelling is
   -- only an exact comparison to the saved display slot, not a classifier.
   -- Every current skill needs one certified REMOTE identity.
   RETURN EXISTS (
    SELECT 1 FROM private.worker_ai_saves saved
    JOIN private.worker_ai_reviews review ON review.id=saved.review_id AND review.account_id=saved.account_id
    JOIN private.work_taxonomy_worker_bindings_v1 binding ON binding.owner_account_id=saved.account_id
     AND binding.source_review_id=saved.review_id AND binding.request_key=saved.client_request_id
     AND binding.profile_id=v_profile
    JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=saved.account_id
     AND batch.request_key=saved.client_request_id AND batch.source_review_id=saved.review_id
     AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=binding.catalog_version
    JOIN private.worker_execution_mode_choices choice ON choice.worker_profile_id=v_profile
     AND choice.worker_account_id=p_account
    WHERE saved.account_id=p_account
     AND saved.receipt->>'profileId'=v_profile::text
     AND saved.receipt->>'accountId'=p_account::text AND saved.receipt->>'reviewId'=review.id::text
     AND saved.receipt->>'profileStatus'='ACTIVE'
     AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
     AND review.envelope->>'profileId'=v_profile::text
     AND review.envelope->>'accountId'=p_account::text AND review.envelope->>'reviewId'=review.id::text
     AND review.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     AND review.envelope->>'classificationState'='READY' AND review.envelope->'canAccept'='true'::jsonb
     AND review.envelope#>'{profile,skills}'=to_jsonb(p_skills)
     AND review.created_at<=saved.created_at AND saved.created_at<=review.expires_at
     AND batch.review_digest=review.envelope->>'displayedContentDigest'
     AND batch.review_digest=encode(extensions.digest(
       ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,'sha256'),'hex')
     AND batch.plans=review.envelope->'classificationCandidates'
     AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
     AND batch.result->'requiresBinding'='true'::jsonb
     AND binding.result->>'status'='BOUND_WORKER_SERVICES_V2' AND binding.bound_at>=saved.created_at
     AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at IS NOT NULL
     AND choice.modes=ARRAY['REMOTE']::text[]
     AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=p_account
       AND newer.review_id<>saved.review_id AND newer.receipt->>'profileId'=v_profile::text
       AND newer.created_at>=saved.created_at)
     AND jsonb_typeof(batch.result->'items')='array'
     AND jsonb_array_length(batch.result->'items')=cardinality(p_skills)
     AND jsonb_array_length(batch.plans)=cardinality(p_skills)
     AND jsonb_array_length(review.envelope->'reviewedServiceModes')=cardinality(p_skills)
     AND binding.result->'serviceModeCount'=to_jsonb(cardinality(p_skills))
     AND NOT EXISTS(SELECT 1 FROM unnest(p_skills) skill
       WHERE (SELECT count(*) FROM jsonb_array_elements(batch.result->'items') item
        JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id::text=item->>'categoryId'
         AND m.worker_account_id=p_account AND m.active AND m.execution_scope='REMOTE'
         AND m.source_review_id=saved.review_id AND m.source_request_key=saved.client_request_id
         AND m.confirmed_at=binding.bound_at
        JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
         AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
         AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
        JOIN private.taxonomy_service_path_witness_v2(m.category_id,'REMOTE') path
         ON path.category_id=m.category_id AND path.depth=0 AND path.mode_supported
        WHERE item->>'service'=skill AND item->>'mode'='REMOTE'
         AND item->'handoff' IS NOT DISTINCT FROM m.handoff
         AND item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',m.category_id,'pathFingerprint',path.path_fingerprint))
         AND EXISTS(SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedServiceModes') slot
           WHERE slot->>'service'=skill AND slot->>'mode'='REMOTE')
       )<>1)
   );
 END IF;
 FOREACH v_skill IN ARRAY p_skills LOOP
  IF v_skill IS NULL OR char_length(btrim(v_skill)) NOT BETWEEN 3 AND 120 THEN RETURN false; END IF;
  v_norm:=private.taxonomy_normalize_v1(v_skill);
  IF v_norm IS NULL OR v_norm='' THEN RETURN false; END IF;
  SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_matches,v_category
  FROM private.work_taxonomy_categories c
  WHERE c.state='ESTABLISHED' AND
    (c.canonical_key=v_norm OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
      WHERE a.category_id=c.id AND a.normalized_key=v_norm));

  IF v_matches=0 THEN
   -- No spelling authority exists. Resolve only the same service/mode at the
   -- same ordinal in the immutable reviewed plan and its committed result.
   -- Existing/ambiguous canonical or alias matches cannot take this fallback.
   SELECT count(*),min(c.id::text)::uuid INTO v_matches,v_category
   FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m
    ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id
   JOIN private.work_taxonomy_categories c ON c.id=cap.category_id
   JOIN private.work_taxonomy_category_modes cm
    ON cm.category_id=m.category_id AND cm.execution_scope=m.execution_scope
   JOIN private.worker_ai_saves saved
    ON saved.account_id=m.worker_account_id AND saved.review_id=m.source_review_id
    AND saved.client_request_id=m.source_request_key
   JOIN private.worker_ai_reviews review
    ON review.id=saved.review_id AND review.account_id=saved.account_id
   JOIN private.work_taxonomy_worker_bindings_v1 binding
    ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
    AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile
   JOIN private.work_taxonomy_review_batches_v1 batch
    ON batch.owner_account_id=saved.account_id AND batch.source_review_id=saved.review_id
    AND batch.request_key=saved.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.plans)='array'
     THEN batch.plans ELSE '[]'::jsonb END) WITH ORDINALITY plan(value,ord)
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
     THEN batch.result->'items' ELSE '[]'::jsonb END) WITH ORDINALITY item(value,ord)
   WHERE cap.worker_account_id=p_account
    AND cap.excluded IS FALSE AND cap.origin='WORKER_CONFIRMED'
    AND m.active IS TRUE AND m.execution_scope='REMOTE'
    AND m.confirmed_at=cap.confirmed_at AND m.confirmed_at=binding.bound_at
    AND binding.result->>'status'='BOUND_WORKER_SERVICES'
    AND binding.result->>'workerProfileId'=v_profile::text
    AND binding.bound_at>=saved.created_at
    AND saved.receipt->>'accountId'=p_account::text
    AND saved.receipt->>'reviewId'=review.id::text
    AND saved.receipt->>'profileId'=v_profile::text
    AND saved.receipt->>'profileStatus'='ACTIVE'
    AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
    AND review.envelope->>'accountId'=p_account::text
    AND review.envelope->>'reviewId'=review.id::text
    AND review.envelope->>'profileId'=v_profile::text
    AND review.envelope->>'classificationState'='READY'
    AND review.envelope->'canAccept'='true'::jsonb
    AND review.created_at<=saved.created_at AND saved.created_at<=review.expires_at
    AND review.envelope->>'displayedContentDigest'=encode(extensions.digest(
      ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,
      'sha256'),'hex')
    AND batch.review_digest=review.envelope->>'displayedContentDigest'
    AND batch.plans=review.envelope->'classificationCandidates'
    AND batch.plans_digest=encode(extensions.digest(convert_to(batch.plans::text,'UTF8'),'sha256'),'hex')
    AND batch.result->>'status'='COMMITTED' AND batch.result->'requiresBinding'='true'::jsonb
    AND batch.result->>'capabilityAuthority'='NONE'
    AND batch.result->>'notificationAuthority'='NONE'
    AND batch.catalog_version=binding.catalog_version
    AND jsonb_array_length(CASE WHEN jsonb_typeof(batch.plans)='array'
      THEN batch.plans ELSE '[]'::jsonb END) BETWEEN 1 AND 24
    AND binding.result->'serviceModeCount'=to_jsonb(jsonb_array_length(CASE
      WHEN jsonb_typeof(batch.plans)='array' THEN batch.plans ELSE '[]'::jsonb END))
    AND jsonb_array_length(CASE WHEN jsonb_typeof(batch.result->'items')='array'
      THEN batch.result->'items' ELSE '[]'::jsonb END)=jsonb_array_length(CASE
      WHEN jsonb_typeof(batch.plans)='array' THEN batch.plans ELSE '[]'::jsonb END)
    AND jsonb_array_length(CASE WHEN jsonb_typeof(review.envelope->'reviewedServiceModes')='array'
      THEN review.envelope->'reviewedServiceModes' ELSE '[]'::jsonb END)=jsonb_array_length(CASE
      WHEN jsonb_typeof(batch.plans)='array' THEN batch.plans ELSE '[]'::jsonb END)
    AND (SELECT count(*) FROM jsonb_array_elements_text(CASE
      WHEN jsonb_typeof(review.envelope#>'{profile,skills}')='array'
      THEN review.envelope#>'{profile,skills}' ELSE '[]'::jsonb END) skill(value)
      WHERE private.taxonomy_normalize_v1(skill.value)=v_norm)=1
    AND (SELECT count(*) FROM jsonb_array_elements(CASE
      WHEN jsonb_typeof(review.envelope->'reviewedServiceModes')='array'
      THEN review.envelope->'reviewedServiceModes' ELSE '[]'::jsonb END) selected(value)
      WHERE private.taxonomy_normalize_v1(selected.value->>'service')=v_norm
        AND selected.value->>'mode'='REMOTE')=1
    AND plan.ord=item.ord AND plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
    AND plan.value->>'mode'='REMOTE' AND item.value->>'mode'='REMOTE'
    AND private.taxonomy_normalize_v1(plan.value->>'service')=v_norm
    AND private.taxonomy_normalize_v1(item.value->>'service')=v_norm
    AND plan.value->>'categoryId'=c.id::text AND item.value->>'categoryId'=c.id::text
    AND (plan.value->'handoff') IS NOT DISTINCT FROM m.handoff
    AND (NOT(plan.value?'handoff') OR private.taxonomy_handoff_valid_v1(plan.value->'handoff') IS TRUE)
    AND jsonb_typeof(plan.value->'categoryLabel')='string'
    AND plan.value?'categoryParentId'
    AND c.state='ESTABLISHED' AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
    AND coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM plan.value->'categoryParentId'
    AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
      WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
    AND private.taxonomy_category_path_valid_v1(c.id);
  END IF;

  IF v_matches<>1 OR v_category IS NULL THEN RETURN false; END IF;
  IF NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m
    ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id
   JOIN private.work_taxonomy_category_modes cm
    ON cm.category_id=m.category_id AND cm.execution_scope=m.execution_scope
   JOIN private.worker_ai_saves saved
    ON saved.account_id=m.worker_account_id AND saved.review_id=m.source_review_id
    AND saved.client_request_id=m.source_request_key
   JOIN private.work_taxonomy_worker_bindings_v1 binding
    ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
    AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile
   WHERE cap.worker_account_id=p_account AND cap.category_id=v_category
    AND cap.excluded IS FALSE AND cap.origin='WORKER_CONFIRMED'
    AND m.active IS TRUE AND m.execution_scope='REMOTE'
    AND m.confirmed_at=cap.confirmed_at AND m.confirmed_at=binding.bound_at
    AND binding.result->>'status'='BOUND_WORKER_SERVICES'
    AND saved.receipt->>'profileId'=v_profile::text
    AND saved.receipt->>'profileStatus'='ACTIVE'
    AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  ) THEN RETURN false; END IF;
 END LOOP;
 RETURN true;
END; $function$;

CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1(p_profile_id uuid, p_review_id uuid, p_displayed_digest text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_review private.worker_ai_reviews;
  v_session private.worker_ai_sessions;
  v_profile public.app_profiles%rowtype;
  v_capture jsonb; v_typed boolean;
  v_previous_token text :=
    coalesce(current_setting('uskoci.profile_mutation', true), '');
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select *
    into v_profile
    from public.app_profiles
   where id = p_profile_id
   for update;

  if not found then
    raise exception 'PROFILE_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_profile.account_id <> v_uid or v_profile.kind <> 'WORKER' then
    raise exception 'NOT_WORKER_PROFILE_OWNER' using errcode = '42501';
  end if;

  if v_profile.profile_status = 'ACTIVE' then
    return;
  end if;

  if v_profile.profile_status <> 'DRAFT' then
    raise exception 'PROFILE_NOT_ACTIVATABLE'
      using errcode = 'P0001',
            detail = v_profile.profile_status;
  end if;

  if char_length(btrim(v_profile.display_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = 'P0001';
  end if;


  v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
  if v_typed OR (char_length(btrim(v_profile.city)) < 2
    and private.worker_remote_only_activation_ready_v1(v_uid,v_profile.skills) IS NOT TRUE) then
    if p_review_id is null or p_displayed_digest is null then
      raise exception 'CITY_REQUIRED' using errcode='P0001';
    end if;
    select * into v_review from private.worker_ai_reviews
     where id=p_review_id and account_id=v_uid;
    if not found or v_review.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then
      raise exception 'WORKER_AI_DENIED' using errcode='42501';
    end if;
    select * into v_session from private.worker_ai_sessions
     where conversation_id=v_review.conversation_id and account_id=v_uid for update;
    -- Save checked the live source hash BEFORE its own writes. Those writes
    -- change the hash: bind to the locked original session, not a new hash.
    if not found or v_session.profile_id is distinct from p_profile_id
      or v_review.revision is distinct from v_session.revision
      or v_review.base_hash is distinct from v_session.base_hash
      or v_review.envelope->'profile' is distinct from v_session.candidate
      or v_review.envelope->>'profileId' is distinct from p_profile_id::text
      or v_review.envelope->>'accountId' is distinct from v_uid::text
      or v_review.envelope->>'reviewId' is distinct from p_review_id::text
      or v_review.envelope->>'conversationId' is distinct from v_session.conversation_id::text
      or v_review.envelope->'revision' is distinct from to_jsonb(v_session.revision)
      or v_review.envelope->'activate' is distinct from 'true'::jsonb
      or v_review.envelope->'canAccept' is distinct from 'true'::jsonb
      or v_review.expires_at<clock_timestamp()
      or v_session.safety in ('BLOCK','REVIEW')
      or v_profile.display_name is distinct from v_session.candidate->>'displayName'
      or to_jsonb(v_profile.skills) is distinct from v_session.candidate->'skills'
      or p_displayed_digest is distinct from encode(extensions.digest(
        ((v_review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex')
      or exists(select 1 from private.worker_ai_turns where conversation_id=v_session.conversation_id and state='PROCESSING')
    then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
    perform 1 from private.work_taxonomy_control where singleton=true for share;
    IF v_typed AND v_review.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
      RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409';
    END IF;
    IF v_review.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
      -- The original owned session, digest, revision and expiry checks above
      -- remain mandatory. No city exception from raw model output.
      IF jsonb_typeof(v_review.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope#>'{profile,skills}') IS DISTINCT FROM 'array'
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      IF jsonb_array_length(v_review.envelope->'reviewedServiceModes') NOT BETWEEN 1 AND 24
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m
         WHERE NOT coalesce((v_review.envelope#>'{profile,skills}') ? (m->>'service'),false))
       OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_review.envelope#>'{profile,skills}') s
         WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'service'=s))
       OR (EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
        AND char_length(btrim(coalesce(v_profile.city,'')))<2
        AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))=0)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') p
         WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR private.taxonomy_handoff_valid_v1(p->'handoff') IS DISTINCT FROM true))
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
        'catalogVersion',v_review.envelope->'classificationCatalogVersion',
        'catalogFingerprint',v_review.envelope->'classificationCatalogFingerprint',
        'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
      INTO v_capture FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
      PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_review.envelope->'reviewedServiceModes');
    ELSE
    if private.worker_remote_review_ready_v1(v_review.envelope) IS NOT TRUE
      and (v_review.envelope->>'classificationState'='READY'
        and v_review.envelope->'classificationCatalogVersion'=
          (select to_jsonb(catalog_version) from private.work_taxonomy_control where singleton)
        and v_review.envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
        and jsonb_array_length(private.validate_worker_areas_v1(
          coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))>0) IS NOT TRUE then
      raise exception 'WORKER_AI_STALE' using errcode='PT409';
    end if;
    END IF;
  end if;


  if cardinality(v_profile.skills) < 1 then
    raise exception 'SKILL_REQUIRED' using errcode = 'P0001';
  end if;

  perform set_config(
    'uskoci.profile_mutation',
    'COMPLETE_WORKER_PROFILE',
    true
  );

  update public.app_profiles
     set profile_status = 'ACTIVE'
   where id = p_profile_id
     and profile_status = 'DRAFT';

  if not found then
    raise exception 'PROFILE_ACTIVATION_RACE' using errcode = 'P0001';
  end if;

  -- V2 binding's existing AFTER INSERT trigger owns the requeue.
  if not v_typed then perform private.requeue_open_needs_for_worker_v5(v_uid); end if;

  perform set_config(
    'uskoci.profile_mutation',
    v_previous_token,
    true
  );
exception
  when others then
    perform set_config(
      'uskoci.profile_mutation',
      v_previous_token,
      true
    );
    raise;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; cmd private.worker_ai_saves; p public.app_profiles; value jsonb; receipt jsonb; v_checked jsonb; v_batch jsonb; v_binding jsonb;
 v_application public.marketplace_responses; v_task public.needs; v_marker text; v_v2 boolean; v_capture jsonb; v_source jsonb;
 v_initial_profile jsonb; v_existing_slots jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 v_v2:=r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 v_source:=r.envelope->'applicationServiceSource';
 IF r.envelope?'applicationServiceSource' THEN
   IF NOT v_v2 OR jsonb_typeof(v_source) IS DISTINCT FROM 'object'
     OR r.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
     OR v_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR v_source->>'applicationId' IS DISTINCT FROM p_client_request_id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_source))<>11
     OR jsonb_typeof(v_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into s from private.worker_ai_sessions where conversation_id=r.conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into cmd from private.worker_ai_saves where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
 select * into cmd from private.worker_ai_saves where review_id=r.id;
 if found then
  IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'=(CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END))
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF v_source IS NOT NULL OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   v_marker:='APPLICATION_SERVICE:'||v_application.id::text||':'||v_application.current_version::text;
   IF v_source IS NOT NULL THEN
     -- Server-owned origin is checked against locked live facts, not geography
     -- or a reason emitted by the model. No new authorization surface.
     IF v_source->>'applicationId' IS DISTINCT FROM v_application.id::text
       OR v_source->'applicationVersion' IS DISTINCT FROM to_jsonb(v_application.current_version)
       OR v_source->>'needId' IS DISTINCT FROM v_task.id::text
       OR v_source->'needRevision' IS DISTINCT FROM to_jsonb(v_task.revision)
       OR v_source->>'categoryId' IS DISTINCT FROM v_task.category_id::text
       OR v_application.need_id IS DISTINCT FROM v_task.id
       OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
       OR v_application.response_kind IS DISTINCT FROM 'OFFER'
       OR v_application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
       OR v_application.withdrawn_at IS NOT NULL OR v_application.submitted_at IS NULL
       OR private.accounts_same_world(v_task.requester_account_id,auth.uid()) IS NOT TRUE
       OR NOT EXISTS(SELECT 1 FROM private.response_application_snapshots snap
         WHERE snap.response_id=v_application.id AND snap.response_version=v_application.current_version
           AND snap.worker_profile_id=s.profile_id AND snap.provider_capacity_category_id=v_task.category_id
           AND (snap.execution_scope=v_source->>'applicationScope'
             OR (snap.execution_scope IS NULL
                 AND NOT private.taxonomy_need_mixed_declared_v2(v_task.id)
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS TRUE
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,CASE v_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE)))
       OR coalesce(v_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
       OR private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS NOT TRUE
       OR EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=s.conversation_id)
     THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   ELSIF v_application.need_id IS DISTINCT FROM v_task.id
     OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
       WHERE plan->>'reason'=v_marker)
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb or s.safety in ('BLOCK','REVIEW')
 -- New V2 writes require the same ALLOW state as the visible review. Historical committed replay returned above.
 or (v_v2 and s.safety is distinct from 'ALLOW')
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 -- The same typed-root cutover used by Prepare/matching is authoritative for
 -- NEW Save writes as well, even for an old direct-offer receipt. Historical
 -- committed Save replay has already returned above without mutation.
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->'classificationCatalogVersion' IS DISTINCT FROM
    (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR (NOT v_v2 AND r.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1())
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 12
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF v_v2 THEN
  -- Server-signed business facts are independently checked by the existing
  -- capacity review below. The raw taxonomy proposal carries no Save authority.
  IF jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
   OR jsonb_typeof(r.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
    'catalogVersion',r.envelope->'classificationCatalogVersion',
    'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
    'proposals',coalesce(jsonb_agg(capture_plan.plan-'handoff' ORDER BY capture_plan.ord),'[]'::jsonb))
  INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY capture_plan(plan,ord);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') AS slot(plan)
   WHERE slot.plan?'handoff' AND (slot.plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(slot.plan->'handoff') IS DISTINCT FROM true))
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',r.envelope->'reviewedServiceModes');
 END IF;
 v_checked:=private.worker_provider_capacity_review_v1(auth.uid(),s.conversation_id,r.envelope-'displayedContentDigest');
 IF v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_checked->'reviewedProviderCapacities' IS DISTINCT FROM r.envelope->'reviewedProviderCapacities'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- Direct application consent adds exactly one missing service. It is not a
 -- general profile edit. Recheck the locked current profile and durable slots
 -- rather than trusting the producer to preserve unrelated facts.
 IF v_source IS NOT NULL THEN
  v_initial_profile:=private.worker_ai_initial(auth.uid());
  IF p.id IS NULL OR p.profile_status IS DISTINCT FROM 'ACTIVE'
   OR jsonb_typeof(v_initial_profile->'skills') IS DISTINCT FROM 'array'
   OR coalesce((v_initial_profile->'skills') ? (v_source->>'service'),false)
   OR value IS DISTINCT FROM jsonb_set(v_initial_profile,'{skills}',
      (v_initial_profile->'skills')||jsonb_build_array(v_source->>'service'))
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_existing_slots:=private.worker_ai_service_mode_context_v1(auth.uid(),s.conversation_id)->'savedServices';
  IF jsonb_typeof(v_existing_slots) IS DISTINCT FROM 'array'
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
      WHERE old_slot->>'categoryId'=v_source->>'categoryId')
   OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_initial_profile->'skills') old_skill
      WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE old_slot->>'service'=old_skill))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
       AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service' IS DISTINCT FROM v_source->>'service' AND NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
       WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
        AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
      WHERE d->>'service' IS DISTINCT FROM v_source->>'service'
       AND d->>'capacity' IS DISTINCT FROM private.provider_service_capacity_snapshot_v1(auth.uid(),(d->>'categoryId')::uuid)->>'capacity')
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- WPP01: legacy keys stay on the wire, but may not request a retired-field change.
 -- Compare the reviewed values exactly with the locked current profile (or bootstrap
 -- defaults). Never silently discard a change the owner just reviewed.
 if value->'tools' is distinct from coalesce(to_jsonb(p.tools),'[]'::jsonb)
  or value->'vehicles' is distinct from coalesce(to_jsonb(p.vehicles),'[]'::jsonb)
  or value->'licenses' is distinct from coalesce(to_jsonb(p.licenses),'[]'::jsonb)
  or value->'teamCapacity' is distinct from to_jsonb(coalesce(p.team_capacity,1))
  or value->'availability' is distinct from private.worker_ai_initial(auth.uid())->'availability'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is null then
  insert into public.app_profiles(id,account_id,kind,display_name,bio,skills)
  values(s.profile_id,auth.uid(),'WORKER',value->>'displayName',value->>'bio',
   array(select jsonb_array_elements_text(value->'skills'))) returning * into p;
 else
  update public.app_profiles set display_name=value->>'displayName',bio=value->>'bio',
   skills=array(select jsonb_array_elements_text(value->'skills')) where id=p.id;
 end if;
 if value->'location'<>private.worker_location_document(p.id)-array['profileId','accountId','revision'] then
  perform public.rpc_save_worker_location(private.worker_location_document(p.id)->>'revision',value->'location',true);
 end if;
 -- WPP01: preserve existing deprecated capacity; new profiles use the stored default.
 if (r.envelope->>'activate')::boolean then perform private.complete_worker_profile_v1(p.id,r.id,p_displayed_digest); end if;
 update public.ai_conversations set status='COMPLETED',completed_at=clock_timestamp() where id=s.conversation_id;
 receipt:=jsonb_build_object('reviewId',r.id,'conversationId',s.conversation_id,'accountId',auth.uid(),'profileId',p.id,
  'profileStatus',(select profile_status from public.app_profiles where id=p.id),'saved',true,'authoritative',true);
 insert into private.worker_ai_saves(review_id,account_id,client_request_id,receipt) values(r.id,auth.uid(),p_client_request_id,receipt);
 -- All profile changes, existing catalog admission, canonical binding,
 -- declaration ledger trigger and receipt are ONE transaction. Any failure
 -- rolls back even the preceding profile writes and the outbox receipt.
 IF v_v2 THEN
  v_batch:=private.taxonomy_commit_signed_capture_v2(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id);
 ELSE
  v_batch:=public.rpc_taxonomy_commit_reviewed_batch_service(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id,r.envelope->'classificationCandidates');
 END IF;
 IF v_batch->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
 THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
 OR v_binding->>'workerProfileId' IS DISTINCT FROM p.id::text
 OR v_binding->'serviceModeCount' IS DISTINCT FROM to_jsonb(jsonb_array_length(r.envelope->'reviewedServiceModes'))
 THEN RAISE EXCEPTION 'WORKER_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- Do not rely solely on a binding receipt or the presence of a trigger.
 -- Every exact reviewed service must now have its confirmed declaration.
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
  LEFT JOIN LATERAL (
   SELECT min(i->>'categoryId') AS category_id
   FROM jsonb_array_elements(v_batch->'items') i
   WHERE i->>'service'=d->>'service'
   HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT i->>'categoryId')=1
     AND count(i->>'categoryId')=count(*)
  ) b ON true
  WHERE b.category_id IS NULL OR
    private.provider_service_capacity_snapshot_v1(auth.uid(),b.category_id::uuid)->>'capacity'
      IS DISTINCT FROM d->>'capacity'
 ) THEN RAISE EXCEPTION 'WORKER_CAPACITY_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- An existing outbox item can only replay the exact committed binding.
 -- Match requeue occurs after the authoritative mode and capacity writes.
 -- V2 requeue already happened through the signed binding trigger. Do not scan again.
 IF NOT v_v2 AND receipt->>'profileStatus'='ACTIVE' THEN PERFORM private.requeue_open_needs_for_worker_v5(auth.uid()); END IF;
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(p_limit integer DEFAULT 3)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_enabled boolean;
 v_q private.work_taxonomy_review_outbox_v1%ROWTYPE;
 v_profile_id uuid;v_need_id uuid;v_need_revision integer;
 v_receipt jsonb;v_sqlstate text;v_attempts integer;v_v2 boolean;
 v_claimed integer:=0;v_bound integer:=0;v_review_required integer:=0;v_retry integer:=0;
 -- WI-32: oldest eligible rows first, skipping held rows and owners under closure, until p_limit are processed.
 c_rows CURSOR FOR SELECT q.* FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND q.state='COMMITTED'
    AND q.binding_state IN ('PENDING','RETRY')
    AND q.binding_retry_after<=statement_timestamp()
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role'
 THEN RAISE EXCEPTION 'BINDING_TICK_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 5
 THEN RAISE EXCEPTION 'BINDING_TICK_LIMIT_INVALID' USING errcode='22023'; END IF;
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_binding_control_v1 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN
  RETURN jsonb_build_object('kind','BINDING_DISABLED','claimed',0,
   'bound',0,'retry',0,'reviewRequired',0,
   'dispatchAuthority','NONE','notificationAuthority','NONE');
 END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN v_claimed>=p_limit;
  FETCH c_rows INTO v_q;
  EXIT WHEN NOT FOUND;
  CONTINUE WHEN NOT private.closure_taxonomy_try_owner_v1(v_q.owner_account_id);
  v_claimed:=v_claimed+1;v_attempts:=v_q.binding_attempts+1;
  BEGIN
   SELECT EXISTS(SELECT 1 FROM private.work_taxonomy_review_batches_v1 b
    WHERE b.owner_account_id=v_q.owner_account_id AND b.request_key=v_q.request_key
     AND b.source_review_id=v_q.source_review_id AND b.purpose=v_q.purpose
     AND b.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND b.result->>'status'='COMMITTED_V2') INTO v_v2;
   IF v_q.purpose='WORKER_CAPABILITY' THEN
    SELECT (r.envelope->>'profileId')::uuid INTO v_profile_id
    FROM private.worker_ai_reviews r
    WHERE r.id=v_q.source_review_id AND r.account_id=v_q.owner_account_id
      AND r.envelope->>'classificationState'='READY';
    IF v_profile_id IS NULL THEN
     RAISE EXCEPTION 'BINDING_SIGNED_WORKER_REVIEW_MISSING' USING errcode='42501';
    END IF;
    -- The binder rechecks original owner, Save receipt, digest, mode and current
    -- profile under lock. Never use an Edge-supplied profile or AI-proposed mode.
    v_receipt:=public.rpc_taxonomy_bind_reviewed_worker_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,v_profile_id);
   ELSIF v_q.purpose='NEED_SERVICE' THEN
    SELECT c.need_id,c.need_revision INTO v_need_id,v_need_revision
    FROM private.ai_task_review_commands c
    WHERE c.review_id=v_q.source_review_id AND c.account_id=v_q.owner_account_id
      AND c.client_request_id=v_q.request_key
      AND c.state IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
    ORDER BY c.created_at DESC LIMIT 1;
    IF v_need_id IS NULL OR v_need_revision IS NULL THEN
     RAISE EXCEPTION 'BINDING_ACCEPTED_NEED_NOT_READY' USING errcode='PT409';
    END IF;
    v_receipt:=public.rpc_taxonomy_bind_reviewed_need_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,
      v_need_id,v_need_revision);
   ELSE
    RAISE EXCEPTION 'BINDING_PURPOSE_INVALID' USING errcode='22023';
   END IF;
   IF v_receipt->>'status' IS DISTINCT FROM
       (CASE WHEN v_q.purpose='WORKER_CAPABILITY' THEN
         CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END
        ELSE CASE WHEN v_v2 THEN 'BOUND_NEED_REVISION_V2' ELSE 'BOUND_NEED_REVISION' END END)
     OR v_receipt->>'notificationAuthority' IS DISTINCT FROM 'NONE'
     OR v_receipt->>'dispatchAuthority' IS DISTINCT FROM 'NONE' THEN
     RAISE EXCEPTION 'BINDING_RECEIPT_PROTOCOL_INVALID' USING errcode='42501';
   END IF;
   UPDATE private.work_taxonomy_review_outbox_v1
    SET binding_state='BOUND',binding_attempts=v_attempts,
      binding_error_code=NULL,binding_result=v_receipt,updated_at=statement_timestamp()
    WHERE id=v_q.id;
   v_bound:=v_bound+1;
  EXCEPTION WHEN OTHERS THEN
   -- Per-item subtransaction rolls back any partly written binder receipt,
   -- capability or snapshot. Catalog commit and prior Save remain untouched.
   GET STACKED DIAGNOSTICS v_sqlstate=RETURNED_SQLSTATE;
   IF v_sqlstate IN('PT409','40001','40P01','55P03','57014') AND v_attempts<5 THEN
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='RETRY',binding_attempts=v_attempts,
       binding_error_code='BINDING_STALE_OR_BUSY',
       binding_retry_after=statement_timestamp()
         +make_interval(secs=>LEAST(900,15*power(2,LEAST(v_attempts,5)))::integer),
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_retry:=v_retry+1;
   ELSE
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='REVIEW_REQUIRED',binding_attempts=v_attempts,
       binding_error_code='BINDING_REVIEW_REQUIRED',
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_review_required:=v_review_required+1;
   END IF;
  END;
 END LOOP;
 CLOSE c_rows;
 RETURN jsonb_build_object('kind','BINDING_ONLY_TICK','claimed',v_claimed,
  'bound',v_bound,'retry',v_retry,'reviewRequired',v_review_required,
  'dispatchAuthority','NONE','notificationAuthority','NONE');
END $function$;

-- WI-23: canonical typed overload, only in this source-fenced integral candidate.
-- Keep the existing four/five-argument historical entry points and their fences.
-- Do not install the historical mixed V1 ten-argument candidate before this.
CREATE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 aid uuid:=auth.uid(); app public.marketplace_responses; task public.needs;
 profile public.app_profiles; ses private.worker_ai_sessions; rev private.worker_ai_reviews;
 saved private.worker_ai_saves; cat private.work_taxonomy_categories;
 cid uuid; scope text; selected_scope text; allowed text[]; chosen text[]; prior_modes text[];
 snapshot jsonb; source jsonb; result jsonb; target jsonb; targets jsonb; initial jsonb;
 slots jsonb; item jsonb; plans jsonb:='[]'; modes jsonb:='[]'; doc jsonb;
 catalog jsonb; version bigint; fingerprint text; capacity text; capacity_revision integer;
 handoff jsonb; v_readback_state text; typed boolean; marker text;
BEGIN
 IF aid IS NULL OR aid IS DISTINCT FROM p_expected_user_id THEN
  RAISE EXCEPTION 'AUTH_ACCOUNT_CHANGED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(aid);
 IF p_application_id IS NULL OR p_worker_profile_id IS NULL OR p_prepare IS NULL
  OR p_expected_application_version IS NULL OR p_expected_application_version<1
  OR p_execution_modes IS NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING ERRCODE='22023'; END IF;
 IF (p_prepare AND cardinality(p_execution_modes) NOT BETWEEN 1 AND 2)
  OR (NOT p_prepare AND cardinality(p_execution_modes)<>0)
  OR EXISTS(SELECT 1 FROM unnest(p_execution_modes) m WHERE m IS NULL OR m NOT IN ('ON_SITE','REMOTE'))
  OR cardinality(p_execution_modes)<>(SELECT count(DISTINCT m) FROM unnest(p_execution_modes) m)
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING ERRCODE='22023'; END IF;
 chosen:=ARRAY(SELECT m FROM unnest(p_execution_modes) m ORDER BY m);
 IF p_prepare THEN
  IF coalesce(p_provider_capacity,'') NOT IN ('PRIVATE','BUSINESS') OR p_expected_capacity_revision IS NULL OR p_expected_capacity_revision<0
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_CAPACITY_REQUIRED' USING ERRCODE='22023'; END IF;
  IF p_expected_category_id IS NULL OR p_expected_service_label IS NULL
   OR char_length(p_expected_service_label) NOT BETWEEN 3 AND 120 OR p_expected_service_label<>btrim(p_expected_service_label)
   OR p_expected_service_label~'[[:cntrl:]]'
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING ERRCODE='22023'; END IF;
 ELSIF p_provider_capacity IS NOT NULL OR p_expected_capacity_revision IS NOT NULL OR p_expected_category_id IS NOT NULL OR p_expected_service_label IS NOT NULL
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING ERRCODE='22023'; END IF;
 SELECT * INTO app FROM public.marketplace_responses
  WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING ERRCODE='42501'; END IF;
 IF app.current_version IS DISTINCT FROM p_expected_application_version THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 SELECT * INTO task FROM public.needs WHERE id=app.need_id;
 IF NOT FOUND OR private.accounts_same_world(task.requester_account_id,aid) IS NOT TRUE THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO profile FROM public.app_profiles WHERE id=p_worker_profile_id AND account_id=aid AND kind='WORKER';
 IF NOT FOUND OR profile.profile_status IS DISTINCT FROM 'ACTIVE' THEN
  RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING ERRCODE='42501'; END IF;
 result:=jsonb_build_object('accountId',aid,'applicationId',app.id,'applicationVersion',app.current_version,'needId',task.id,'profileId',profile.id);
 marker:='APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text;
 -- All writes serialize on the existing open key, then session/conversation,
 -- Need -> Response -> Profile -> declaration/catalog, as shared Save does.
 IF p_prepare THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-open:'||aid::text,0));
  SELECT * INTO ses FROM private.worker_ai_sessions WHERE account_id=aid AND open_request_id=app.id FOR UPDATE;
  IF FOUND THEN
   PERFORM 1 FROM public.ai_conversations WHERE id=ses.conversation_id AND account_id=aid AND purpose='PROFILE' FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
  ELSIF EXISTS(SELECT 1 FROM private.worker_ai_sessions other JOIN public.ai_conversations c ON c.id=other.conversation_id
    WHERE other.account_id=aid AND c.status='OPEN') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_DRAFT_OPEN' USING ERRCODE='PT409';
  END IF;
  SELECT * INTO task FROM public.needs WHERE id=app.need_id FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
  SELECT * INTO app FROM public.marketplace_responses WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id FOR SHARE;
  IF NOT FOUND OR app.need_id IS DISTINCT FROM task.id OR app.current_version IS DISTINCT FROM p_expected_application_version
   OR private.accounts_same_world(task.requester_account_id,aid) IS NOT TRUE
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 ELSE
  SELECT * INTO ses FROM private.worker_ai_sessions WHERE account_id=aid AND open_request_id=app.id;
 END IF;
 -- Readback is an observation, never a new Save. Prefer a completed immutable
 -- receipt for this exact application incarnation; do not select unrelated reviews.
 IF ses.conversation_id IS NOT NULL THEN
  SELECT r.* INTO rev FROM private.worker_ai_reviews r
   WHERE r.account_id=aid AND r.conversation_id=ses.conversation_id
    AND (r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
      AND r.envelope#>>'{applicationServiceSource,applicationId}'=app.id::text
      AND r.envelope#>'{applicationServiceSource,applicationVersion}'=to_jsonb(app.current_version)
      AND r.envelope#>>'{applicationServiceSource,needId}'=task.id::text
      OR r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
      AND EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') p WHERE p->>'reason'=marker))
   ORDER BY EXISTS(SELECT 1 FROM private.worker_ai_saves s WHERE s.account_id=aid AND s.review_id=r.id) DESC,
    r.created_at DESC,r.id DESC LIMIT 1;
  IF FOUND THEN
   typed:=rev.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2';
   source:=rev.envelope->'applicationServiceSource';
   SELECT coalesce(jsonb_agg(p ORDER BY p->>'mode'),'[]'::jsonb) INTO targets
   FROM jsonb_array_elements(rev.envelope->'classificationCandidates') p
   WHERE CASE WHEN typed THEN p->>'categoryId'=source->>'categoryId' AND p->>'service'=source->>'service'
      AND (source->'selectedModes') ? (p->>'mode') ELSE p->>'reason'=marker END;
   prior_modes:=ARRAY(SELECT p->>'mode' FROM jsonb_array_elements(targets) p);
   target:=targets->0;
   IF cardinality(prior_modes) NOT BETWEEN 1 AND 2 OR cardinality(prior_modes)<>(SELECT count(DISTINCT m) FROM unnest(prior_modes) m)
    OR (typed AND source->'selectedModes' IS DISTINCT FROM to_jsonb(prior_modes))
    OR rev.envelope->>'profileId' IS DISTINCT FROM profile.id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO saved FROM private.worker_ai_saves WHERE account_id=aid AND review_id=rev.id;
   IF FOUND THEN
    IF p_prepare AND (NOT typed OR chosen IS DISTINCT FROM prior_modes
      OR source->>'categoryId' IS DISTINCT FROM p_expected_category_id::text OR source->>'service' IS DISTINCT FROM p_expected_service_label
      OR source->>'capacity' IS DISTINCT FROM p_provider_capacity OR source->'previousRevision' IS DISTINCT FROM to_jsonb(p_expected_capacity_revision))
    THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
    v_readback_state:='SAVED';
    IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=aid AND newer.review_id<>rev.id
       AND newer.receipt->>'profileId'=profile.id::text AND newer.created_at>=saved.created_at) THEN v_readback_state:='CHANGED';
    ELSIF saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
      AND saved.receipt->>'profileId'=profile.id::text AND saved.receipt->>'accountId'=aid::text
      AND saved.receipt->>'reviewId'=rev.id::text AND saved.client_request_id=app.id
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(targets) selected WHERE NOT EXISTS(
       SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
       JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id AND cap.category_id=m.category_id
       JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=aid AND b.profile_id=profile.id
        AND b.source_review_id=m.source_review_id AND b.request_key=m.source_request_key AND b.bound_at=m.confirmed_at
       JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=aid AND batch.source_review_id=rev.id
        AND batch.request_key=saved.client_request_id AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=b.catalog_version
       JOIN private.work_taxonomy_categories c ON c.id=m.category_id AND c.state='ESTABLISHED'
       JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
       WHERE m.worker_account_id=aid AND m.category_id::text=selected->>'categoryId' AND m.execution_scope=selected->>'mode'
        AND m.active AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at
        AND cap.updated_at<=m.confirmed_at AND m.source_review_id=rev.id AND m.source_request_key=saved.client_request_id
        AND b.bound_at>=saved.created_at AND batch.plans=rev.envelope->'classificationCandidates'
        AND batch.review_digest=rev.envelope->>'displayedContentDigest'
        AND batch.review_digest=encode(extensions.digest(((rev.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',rev.base_hash))::text,'sha256'),'hex')
        AND batch.result->'requiresBinding'='true'::jsonb
        AND m.handoff IS NOT DISTINCT FROM selected->'handoff' AND selected->>'service'=ANY(profile.skills)
        AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice WHERE choice.worker_profile_id=profile.id
         AND choice.worker_account_id=aid AND choice.consent_source='EXPLICIT_PROFILE_REVIEW'
         AND choice.confirmed_at=m.confirmed_at AND m.execution_scope=ANY(choice.modes))
        AND (typed AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
          AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
          AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') i
           JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) w ON w.depth=0 AND w.category_id=c.id AND w.mode_supported
           WHERE i->>'categoryId'=c.id::text AND i->>'service'=selected->>'service' AND i->>'mode'=m.execution_scope
            AND i->'handoff' IS NOT DISTINCT FROM m.handoff AND i->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',c.id,'pathFingerprint',w.path_fingerprint)))
         OR NOT coalesce(typed,false) AND b.result->>'status'='BOUND_WORKER_SERVICES' AND batch.result->>'status'='COMMITTED'
          AND c.label=selected->>'categoryLabel' AND private.taxonomy_category_path_valid_v1(c.id)
          AND to_jsonb(c.parent_id) IS NOT DISTINCT FROM nullif(selected->'categoryParentId','null'::jsonb)
          AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
      )) THEN v_readback_state:='CONFIRMED'; END IF;
    RETURN result||jsonb_build_object('state',v_readback_state,'service',target->>'service','mode',target->>'mode','categoryId',target->>'categoryId',
     'handoff',target->'handoff','review',rev.envelope,'selectedModes',to_jsonb(prior_modes));
   END IF;
   IF NOT coalesce(typed,false) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  END IF;
 END IF;
 -- The task's selected scope comes only from its immutable application
 -- snapshot and the shared signed Need admission predicate, not geography.
 IF app.response_kind IS DISTINCT FROM 'OFFER' OR app.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
  OR app.withdrawn_at IS NOT NULL OR app.submitted_at IS NULL OR app.submitted_against_need_revision IS DISTINCT FROM task.revision
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 SELECT to_jsonb(s) INTO snapshot FROM private.response_application_snapshots s
  WHERE s.response_id=app.id AND s.response_version=app.current_version AND s.worker_profile_id=profile.id
   AND s.provider_capacity_category_id=task.category_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 scope:=snapshot->>'execution_scope';
 IF scope IS NULL AND NOT private.taxonomy_need_mixed_declared_v2(task.id) THEN
  SELECT CASE WHEN count(*)=1 THEN min(m) END INTO scope FROM unnest(ARRAY['ON_SITE','REMOTE']) m
   WHERE private.taxonomy_need_scope_admitted_v2(task.id,m) IS TRUE;
 END IF;
 IF scope IS NULL OR private.taxonomy_need_scope_admitted_v2(task.id,scope) IS NOT TRUE THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING ERRCODE='22023'; END IF;
 IF p_prepare THEN
  -- Existing open RPC remains the only session producer; rollback on any error.
  IF ses.conversation_id IS NULL THEN
   doc:=public.rpc_open_worker_ai(app.id); cid:=(doc->>'conversationId')::uuid;
   SELECT * INTO ses FROM private.worker_ai_sessions WHERE conversation_id=cid AND account_id=aid FOR UPDATE;
  END IF;
  IF ses.conversation_id IS NULL OR ses.open_request_id IS DISTINCT FROM app.id OR ses.profile_id IS DISTINCT FROM profile.id
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_DRAFT_OPEN' USING ERRCODE='PT409'; END IF;
  PERFORM 1 FROM public.ai_conversations WHERE id=ses.conversation_id AND account_id=aid AND purpose='PROFILE' AND status='OPEN' FOR UPDATE;
  IF NOT FOUND OR ses.safety IS DISTINCT FROM 'ALLOW' OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=ses.conversation_id)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
  SELECT * INTO profile FROM public.app_profiles WHERE id=p_worker_profile_id AND account_id=aid AND kind='WORKER' FOR UPDATE;
  IF NOT FOUND OR profile.profile_status IS DISTINCT FROM 'ACTIVE' THEN RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||aid::text,0));
  PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 END IF;
 SELECT c.* INTO cat FROM private.work_taxonomy_categories c WHERE c.id=task.category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE';
 IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 allowed:=ARRAY(SELECT m.execution_scope FROM private.work_taxonomy_category_modes m WHERE m.category_id=cat.id
  AND m.execution_scope IN ('ON_SITE','REMOTE') ORDER BY m.execution_scope);
 IF NOT coalesce(scope=ANY(allowed),false) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 IF p_prepare AND (cat.id IS DISTINCT FROM p_expected_category_id OR cat.label IS DISTINCT FROM p_expected_service_label
   OR NOT coalesce(allowed @> chosen,false)) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 SELECT coalesce(max(d.revision),0) INTO capacity_revision FROM private.provider_capacity_declarations_v1 d WHERE d.account_id=aid AND d.category_id=cat.id;
 SELECT d.capacity INTO capacity FROM private.provider_capacity_declarations_v1 d WHERE d.account_id=aid AND d.category_id=cat.id
  AND d.revision=capacity_revision AND d.revision::text=snapshot->>'provider_capacity_revision' AND d.capacity=snapshot->>'provider_capacity'
  AND d.capacity IN ('PRIVATE','BUSINESS');
 IF p_prepare AND (p_expected_capacity_revision IS DISTINCT FROM capacity_revision OR (capacity IS NOT NULL AND capacity IS DISTINCT FROM p_provider_capacity))
 THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
 IF EXISTS(SELECT 1 FROM private.provider_service_categories_v1(aid) c WHERE c.category_id=cat.id) THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING ERRCODE='22023'; END IF;
 catalog:=private.taxonomy_catalog_snapshot_v2();
 version:=(catalog#>>'{snapshot,version}')::bigint; fingerprint:=catalog->>'catalogFingerprint';
 IF version IS NULL OR fingerprint IS NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 IF rev.id IS NOT NULL THEN
  IF ses.safety IS DISTINCT FROM 'ALLOW' OR rev.revision IS DISTINCT FROM ses.revision OR rev.base_hash IS DISTINCT FROM private.worker_ai_source_hash(aid)
   OR rev.envelope->'profile' IS DISTINCT FROM ses.candidate OR source->'needRevision' IS DISTINCT FROM to_jsonb(task.revision)
   OR source->>'categoryId' IS DISTINCT FROM cat.id::text OR source->>'service' IS DISTINCT FROM cat.label
   OR source->>'applicationScope' IS DISTINCT FROM scope OR source->'previousRevision' IS DISTINCT FROM to_jsonb(capacity_revision)
   OR (capacity IS NOT NULL AND source->>'capacity' IS DISTINCT FROM capacity)
   OR rev.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM fingerprint
   OR rev.envelope->'classificationCatalogVersion' IS DISTINCT FROM to_jsonb(version)
   OR NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=ses.conversation_id AND account_id=aid AND status='OPEN' AND purpose='PROFILE')
   OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=ses.conversation_id)
   OR (p_prepare AND (chosen IS DISTINCT FROM prior_modes OR source->>'capacity' IS DISTINCT FROM p_provider_capacity))
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
  IF NOT p_prepare OR rev.expires_at>clock_timestamp() THEN
   RETURN result||jsonb_build_object('state',CASE WHEN rev.expires_at>clock_timestamp() THEN 'READY' ELSE 'EXPIRED' END,
    'service',target->>'service','mode',target->>'mode','categoryId',target->>'categoryId','handoff',target->'handoff',
    'review',rev.envelope,'selectedModes',to_jsonb(prior_modes));
  END IF;
 END IF;
 IF NOT p_prepare THEN
  RETURN result||jsonb_build_object('state','NONE','offer',jsonb_build_object('service',cat.label,'categoryId',cat.id,
    'modes',to_jsonb(allowed),'providerCapacity',capacity,'capacityRevision',capacity_revision));
 END IF;
 initial:=private.worker_ai_initial(aid);
 IF ses.base_hash IS DISTINCT FROM private.worker_ai_source_hash(aid) OR jsonb_typeof(initial->'skills') IS DISTINCT FROM 'array'
  OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') s WHERE private.taxonomy_normalize_v1(s)=private.taxonomy_normalize_v1(cat.label))
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 slots:=private.worker_ai_service_mode_context_v1(aid,ses.conversation_id)->'savedServices';
 IF jsonb_typeof(slots) IS DISTINCT FROM 'array' OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') s
  WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(slots) old WHERE old->>'service'=s))
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(slots) old WHERE old->>'categoryId'=cat.id::text OR NOT (initial->'skills') ? (old->>'service'))
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF 'ON_SITE'=ANY(chosen) AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(initial->'workAreas','[]'::jsonb)))=0
  AND (char_length(btrim(coalesce(initial#>>'{location,city}','')))<2 OR char_length(btrim(coalesce(initial#>>'{location,operatingCountryCode}','')))<>2)
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_AREA_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF scope='REMOTE' THEN
  SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=task.id;
  IF private.taxonomy_handoff_valid_v1(handoff) IS DISTINCT FROM true THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 FOREACH selected_scope IN ARRAY chosen LOOP
  slots:=slots||jsonb_build_array(jsonb_build_object('service',cat.label,'mode',selected_scope,'categoryId',cat.id)
   ||CASE WHEN selected_scope='REMOTE' AND handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff) ELSE '{}'::jsonb END);
 END LOOP;
 doc:=jsonb_set(initial,'{skills}',(initial->'skills')||jsonb_build_array(cat.label));
 IF jsonb_array_length(doc->'skills')>12 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_LIMIT' USING ERRCODE='22023'; END IF;
 IF ses.candidate IS DISTINCT FROM initial AND (rev.id IS NULL OR ses.candidate IS DISTINCT FROM doc)
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
 FOR item IN SELECT s FROM jsonb_array_elements(slots) s ORDER BY s->>'service',s->>'mode' LOOP
  plans:=plans||jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',version,'catalogFingerprint',fingerprint,
    'action','REUSE_EXISTING','service',item->>'service','mode',item->>'mode','categoryId',item->>'categoryId')
    ||CASE WHEN item?'handoff' THEN jsonb_build_object('handoff',item->'handoff') ELSE '{}'::jsonb END);
  modes:=modes||jsonb_build_array(jsonb_build_object('service',item->>'service','mode',item->>'mode'));
 END LOOP;
 PERFORM private.taxonomy_validate_capture_v2(jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY','catalogVersion',version,
  'catalogFingerprint',fingerprint,'proposals',(SELECT jsonb_agg(p-'handoff' ORDER BY ord) FROM jsonb_array_elements(plans) WITH ORDINALITY x(p,ord))),
  'WORKER_CAPABILITY',modes);
 UPDATE private.worker_ai_sessions SET candidate=doc,revision=revision+1 WHERE conversation_id=ses.conversation_id AND candidate IS DISTINCT FROM doc;
 SELECT * INTO ses FROM private.worker_ai_sessions WHERE conversation_id=ses.conversation_id;
 rev.id:=extensions.gen_random_uuid(); rev.expires_at:=clock_timestamp()+interval '15 minutes';
 source:=jsonb_build_object('schema','APPLICATION_SERVICE_SOURCE_V2','applicationId',app.id,'applicationVersion',app.current_version,
  'needId',task.id,'needRevision',task.revision,'categoryId',cat.id,'service',cat.label,'applicationScope',scope,
  'selectedModes',to_jsonb(chosen),'capacity',p_provider_capacity,'previousRevision',capacity_revision);
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',rev.id,'conversationId',ses.conversation_id,
  'accountId',aid,'profileId',profile.id,'revision',ses.revision,'profile',ses.candidate,'activate',false,'missingRequired','[]'::jsonb,'canAccept',true,
  'expiresAt',rev.expires_at,'classificationState','READY','classificationCatalogSchema','CATALOG_TREE_V2',
  'classificationCandidates',plans,'reviewedServiceModes',modes,'classificationCatalogVersion',version,'classificationCatalogFingerprint',fingerprint,
  'equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1','workAreaPolicy','SIGNED_WORK_AREAS_V1','applicationServiceSource',source);
 doc:=private.worker_provider_capacity_review_v1(aid,ses.conversation_id,doc);
 IF doc->'canAccept' IS DISTINCT FROM 'true'::jsonb OR doc->'missingRequired' IS DISTINCT FROM '[]'::jsonb
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedProviderCapacities') d
    WHERE d->>'service' IS DISTINCT FROM cat.label
      AND d->>'capacity' IS DISTINCT FROM private.provider_service_capacity_snapshot_v1(aid,(d->>'categoryId')::uuid)->>'capacity')
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',ses.base_hash))::text,'sha256'),'hex'));
 INSERT INTO private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 VALUES(rev.id,aid,ses.conversation_id,ses.revision,ses.base_hash,doc,rev.expires_at);
 SELECT p INTO target FROM jsonb_array_elements(plans) p WHERE p->>'categoryId'=cat.id::text ORDER BY p->>'mode' LIMIT 1;
 RETURN result||jsonb_build_object('state','READY','service',cat.label,'mode',target->>'mode','categoryId',cat.id,
  'handoff',target->'handoff','review',doc,'selectedModes',to_jsonb(chosen));
END $function$;
REVOKE ALL ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text) TO authenticated;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai16_need_acceptance_v2.candidate.sql =====
-- Integrated owned NEED acceptance / publication and legacy outbox fence.
-- Source-only until complete Prepare, Edge, catalog cutover, readback, Discovery,
-- dispatch, application/agreement mode, and integration qualification.

DO $ai16_preimage$ BEGIN
 IF md5(pg_get_functiondef('public.rpc_accept_ai_task_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'dac836da7312493d1049571d646dd269' THEN RAISE EXCEPTION 'AI16_NEED_PREIMAGE_MISMATCH: rpc_accept_ai_task_review'; END IF;
 IF md5(pg_get_functiondef('public.rpc_publish_accepted_ai_task_review(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '5cf841e99e9f418b211768b92ccd9675' THEN RAISE EXCEPTION 'AI16_NEED_PREIMAGE_MISMATCH: rpc_publish_accepted_ai_task_review'; END IF;
 IF md5(pg_get_functiondef('private.needs_sync_taxonomy_category_trigger_fn()'::regprocedure)) IS DISTINCT FROM '1ea39690f64a8eef6c5e8d1d0090b429' THEN RAISE EXCEPTION 'AI16_NEED_PREIMAGE_MISMATCH: needs_sync_taxonomy_category_trigger_fn'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_queue_review_after_save_v1()'::regprocedure)) IS DISTINCT FROM '38dff2c9f6f62d91d97a2db8a172d877' THEN RAISE EXCEPTION 'AI16_NEED_PREIMAGE_MISMATCH: taxonomy_queue_review_after_save_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)'::regprocedure)) IS DISTINCT FROM '882820a8f758f5b6877b123ffe07f27b' THEN RAISE EXCEPTION 'AI16_NEED_PREIMAGE_MISMATCH: rpc_taxonomy_reconcile_reviewed_outbox_service'; END IF;
END $ai16_preimage$;

-- Close the existing service-only V1 admission writer at the same catalog lock.
DO $legacy_catalog_writer$
DECLARE target regprocedure:='public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'::regprocedure; d text; original jsonb;
BEGIN
 IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p WHERE p.oid=target AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}' AND p.provolatile='v' AND p.prosecdef AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM '618de78f92d502e5cb778264ade7355c'
 THEN RAISE EXCEPTION 'AI16_LEGACY_CATALOG_WRITER_PREIMAGE_DRIFT'; END IF;
 SELECT pg_get_functiondef(p.oid),to_jsonb(p)-'prosrc' INTO d,original FROM pg_proc p WHERE p.oid=target;
 IF array_length(string_to_array(d,$old$ WHERE singleton FOR UPDATE;
 IF v_version IS NULL THEN RAISE EXCEPTION 'BATCH_CATALOG_MISSING'; END IF;$old$),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'AI16_LEGACY_CATALOG_WRITER_ANCHOR_DRIFT'; END IF;
 EXECUTE replace(d,$old$ WHERE singleton FOR UPDATE;
 IF v_version IS NULL THEN RAISE EXCEPTION 'BATCH_CATALOG_MISSING'; END IF;$old$,$new$ WHERE singleton FOR UPDATE;
 IF v_version IS NULL THEN RAISE EXCEPTION 'BATCH_CATALOG_MISSING'; END IF;
 -- Once typed catalog is active, old asynchronous admission cannot mutate it.
 -- Exact committed request replay returned above, before this write boundary.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'BATCH_LEGACY_CATALOG_RETIRED' USING errcode='42501'; END IF;$new$);
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'AI16_LEGACY_CATALOG_WRITER_METADATA_DRIFT'; END IF;
END $legacy_catalog_writer$;

-- Remaining legacy catalog mutation boundaries. Preserve their existing
-- lock order, ACL, exact committed replay and pre-cutover behavior. The
-- resolver may still return a previously stored receipt, or defer unsafe
-- input without changing the catalog; no new legacy catalog mutation.
DO $remaining_legacy_catalog_writers$
DECLARE r record; target regprocedure; d text; original jsonb; replacement text;
BEGIN
 FOR r IN SELECT * FROM (VALUES
  ('private.taxonomy_register_low_risk_v1(text,text,boolean)','0d5cfd4bb317e095d3e83d68e6ddc20b','{postgres=X/postgres,service_role=X/postgres}',false,$anchor$ FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;$anchor$,'TAXONOMY_LEGACY_REGISTRATION_RETIRED'),
  ('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)','8dd195ba4fae726a5c43abc76165041c','{postgres=X/postgres}',false,$anchor$   SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;$anchor$,'TURN_LEGACY_CATALOG_RETIRED'),
  ('public.rpc_taxonomy_commit_admission_service(uuid)','e6386a77920c45eaf917d6fbf69afcec','{postgres=X/postgres,service_role=X/postgres}',true,$anchor$  FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;$anchor$,'ADMISSION_LEGACY_CATALOG_RETIRED')
 ) AS v(signature,definition_md5,expected_acl,expected_definer,anchor,error_code)
 LOOP
  target:=to_regprocedure(r.signature);
  IF target IS NULL OR (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p
   WHERE p.oid=target AND p.proacl::text=r.expected_acl AND p.provolatile='v'
    AND p.prosecdef=r.expected_definer AND pg_get_userbyid(p.proowner)='postgres')
    IS DISTINCT FROM r.definition_md5
  THEN RAISE EXCEPTION 'AI16_LEGACY_CATALOG_WRITER_PREIMAGE_DRIFT: %',r.signature; END IF;
  SELECT pg_get_functiondef(p.oid),to_jsonb(p)-'prosrc' INTO d,original FROM pg_proc p WHERE p.oid=target;
  IF array_length(string_to_array(d,r.anchor),1) IS DISTINCT FROM 2
  THEN RAISE EXCEPTION 'AI16_LEGACY_CATALOG_WRITER_ANCHOR_DRIFT: %',r.signature; END IF;
  replacement:=r.anchor||E'\n IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state=''ESTABLISHED'' AND node_kind=''ROOT'')\n THEN RAISE EXCEPTION '||quote_literal(r.error_code)||E' USING errcode=''42501''; END IF;';
  EXECUTE replace(d,r.anchor,replacement);
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
  THEN RAISE EXCEPTION 'AI16_LEGACY_CATALOG_WRITER_METADATA_DRIFT: %',r.signature; END IF;
 END LOOP;
END $remaining_legacy_catalog_writers$;
CREATE OR REPLACE FUNCTION private.needs_sync_taxonomy_category_trigger_fn()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
  v_leaf text;
BEGIN
  -- Typed catalog is a coordinated cutover. The existing owned binder is
  -- then the ONLY category identity writer for reviewed task revisions.
  -- Never select a SERVICE or GROUP by a legacy label/alias/slash fallback.
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
    WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
   NEW.category_id:=NULL;
   RETURN NEW;
  END IF;
  IF NEW.category IS NOT NULL AND btrim(NEW.category) <> '' THEN
    SELECT id INTO NEW.category_id
    FROM private.work_taxonomy_categories
    WHERE canonical_key = private.taxonomy_normalize_v1(NEW.category)
      AND state <> 'RETIRED'
    ORDER BY (parent_id IS NOT NULL) DESC, created_at ASC
    LIMIT 1;

    IF NEW.category_id IS NULL THEN
      SELECT c.id INTO NEW.category_id
      FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_aliases a ON a.category_id = c.id
      WHERE a.normalized_key = private.taxonomy_normalize_v1(NEW.category)
        AND c.state <> 'RETIRED'
      ORDER BY (c.parent_id IS NOT NULL) DESC, c.created_at ASC
      LIMIT 1;
    END IF;

    IF NEW.category_id IS NULL AND NEW.category LIKE '%/%' THEN
      v_leaf := btrim(reverse(split_part(reverse(NEW.category), '/', 1)));
      SELECT id INTO NEW.category_id
      FROM private.work_taxonomy_categories
      WHERE canonical_key = private.taxonomy_normalize_v1(v_leaf)
        AND state <> 'RETIRED'
      ORDER BY (parent_id IS NOT NULL) DESC, created_at ASC
      LIMIT 1;

      IF NEW.category_id IS NULL THEN
        SELECT c.id INTO NEW.category_id
        FROM private.work_taxonomy_categories c
        JOIN private.work_taxonomy_aliases a ON a.category_id = c.id
        WHERE a.normalized_key = private.taxonomy_normalize_v1(v_leaf)
          AND c.state <> 'RETIRED'
        ORDER BY (c.parent_id IS NOT NULL) DESC, c.created_at ASC
        LIMIT 1;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_queue_review_after_save_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_review jsonb;v_purpose text;v_plans jsonb;v_enabled boolean;
BEGIN
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_review_outbox_control_v1
 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='worker_ai_saves' THEN
  v_purpose:='WORKER_CAPABILITY';
  SELECT envelope INTO v_review FROM private.worker_ai_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSIF TG_TABLE_NAME='ai_task_review_commands' THEN
  IF NEW.state NOT IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
   THEN RETURN NEW; END IF;
  v_purpose:='NEED_SERVICE';
  SELECT envelope INTO v_review FROM private.ai_task_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSE RETURN NEW; END IF;
 -- V2 Save and Accept commit synchronously. A second asynchronous catalog
 -- admission must never reinterpret a completed V2 confirmation.
 IF v_review->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN RETURN NEW; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN RETURN NEW; END IF;
 IF v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
    OR jsonb_typeof(v_review->'classificationCandidates')<>'array'
    OR NOT (
       (v_purpose='WORKER_CAPABILITY'
         AND jsonb_array_length(v_review->'classificationCandidates') BETWEEN 1 AND 24)
       OR (v_purpose='NEED_SERVICE'
         AND jsonb_array_length(v_review->'classificationCandidates')=1))
    OR v_review->>'classificationCatalogFingerprint' IS NULL
 THEN RETURN NEW; END IF;
 v_plans:=v_review->'classificationCandidates';
 INSERT INTO private.work_taxonomy_review_outbox_v1
  (owner_account_id,request_key,source_review_id,purpose,plans)
 VALUES(NEW.account_id,NEW.client_request_id,NEW.review_id,v_purpose,v_plans)
 ON CONFLICT(owner_account_id,request_key) DO NOTHING;
 RETURN NEW;
EXCEPTION WHEN OTHERS THEN
 -- Classification cannot veto the person's successful profile/task save.
 -- This is an observable, sanitized failure; recovery worker must reconcile
 -- signed reviews with saved commands and missing outbox records.
 RAISE LOG 'TAXONOMY_OUTBOX_ENQUEUE_FAILURE:%',SQLSTATE;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_taxonomy_reconcile_reviewed_outbox_service(p_limit integer DEFAULT 50)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_enabled boolean;v_count integer;v_repaired integer;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200 THEN
  RAISE EXCEPTION 'OUTBOX_RECOVERY_LIMIT_INVALID' USING errcode='22023'; END IF;
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_review_outbox_control_v1
 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN RETURN 0; END IF;

 -- Match receipts BEFORE limiting: old absent/mismatched receipts cannot starve
 -- later recoverable work. Preserve the existing closure-before-row lock order.
 WITH candidates AS MATERIALIZED (
  SELECT q.id,q.owner_account_id FROM private.work_taxonomy_review_outbox_v1 q
  JOIN private.work_taxonomy_review_batches_v1 b
    ON b.owner_account_id=q.owner_account_id AND b.request_key=q.request_key
   AND b.source_review_id=q.source_review_id AND b.purpose=q.purpose
   AND b.plans IS NOT DISTINCT FROM q.plans
   AND b.plans_digest=encode(extensions.digest(convert_to(q.plans::text,'UTF8'),'sha256'),'hex')
   AND b.result->>'status'='COMMITTED'
  WHERE q.state='REVIEW_REQUIRED'
    AND q.error_code IN('TIMEOUT','NETWORK_UNAVAILABLE','TEMPORARY_UNAVAILABLE')
    AND NOT private.closure_account_restricted(q.owner_account_id)
  ORDER BY q.created_at,q.id LIMIT p_limit
 ),
 admitted AS MATERIALIZED (
  SELECT id FROM candidates WHERE private.closure_taxonomy_try_owner_v1(owner_account_id)
 ),
 selected AS (
  SELECT q.id,b.result FROM private.work_taxonomy_review_outbox_v1 q
  JOIN admitted a ON a.id=q.id
  JOIN private.work_taxonomy_review_batches_v1 b
    ON b.owner_account_id=q.owner_account_id AND b.request_key=q.request_key
   AND b.source_review_id=q.source_review_id AND b.purpose=q.purpose
   AND b.plans IS NOT DISTINCT FROM q.plans
   AND b.plans_digest=encode(extensions.digest(convert_to(q.plans::text,'UTF8'),'sha256'),'hex')
   AND b.result->>'status'='COMMITTED'
  WHERE q.state='REVIEW_REQUIRED'
    AND q.error_code IN('TIMEOUT','NETWORK_UNAVAILABLE','TEMPORARY_UNAVAILABLE')
  FOR UPDATE OF q SKIP LOCKED
 ),
 repaired AS (
  UPDATE private.work_taxonomy_review_outbox_v1 q
  SET state='COMMITTED',result=s.result,error_code=NULL,updated_at=statement_timestamp()
  FROM selected s WHERE q.id=s.id RETURNING q.id
 )
 SELECT count(*)::integer INTO v_repaired FROM repaired;
 -- Existing receipt repair remains readback recovery; do not recreate V1 work
 -- after typed cutover. Uncommitted historic reviews require a fresh review.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN RETURN v_repaired; END IF;

 -- Keep the existing missing-save recovery and share its original mutation
 -- budget; the Edge contract requires total reconciled <= requested limit.
 WITH accepted AS (
   SELECT s.account_id,s.client_request_id,s.review_id,
      'WORKER_CAPABILITY'::text AS purpose,
      w.envelope->'classificationCandidates' AS plans,s.created_at
   FROM private.worker_ai_saves s
   JOIN private.worker_ai_reviews w ON w.id=s.review_id AND w.account_id=s.account_id
   WHERE w.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     AND w.envelope->'canAccept'='true'::jsonb
     AND w.envelope->>'classificationCatalogFingerprint' IS NOT NULL
     AND CASE WHEN jsonb_typeof(w.envelope->'classificationCandidates')='array'
       THEN jsonb_array_length(w.envelope->'classificationCandidates') BETWEEN 1 AND 24
       ELSE false END
   UNION ALL
   SELECT c.account_id,c.client_request_id,c.review_id,
      'NEED_SERVICE'::text AS purpose,
      t.envelope->'classificationCandidates' AS plans,c.created_at
   FROM private.ai_task_review_commands c
   JOIN private.ai_task_reviews t ON t.id=c.review_id AND t.account_id=c.account_id
   WHERE c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
     AND t.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     AND t.envelope->'canAccept'='true'::jsonb
     AND t.envelope->>'classificationCatalogFingerprint' IS NOT NULL
     AND CASE WHEN jsonb_typeof(t.envelope->'classificationCandidates')='array'
       THEN jsonb_array_length(t.envelope->'classificationCandidates')=1
       ELSE false END
 ),
 missing AS MATERIALIZED (
   SELECT a.* FROM accepted a
   WHERE NOT private.closure_account_restricted(a.account_id) AND NOT EXISTS (SELECT 1 FROM private.work_taxonomy_review_outbox_v1 q
     WHERE q.owner_account_id=a.account_id AND q.request_key=a.client_request_id)
   ORDER BY a.created_at,a.review_id LIMIT greatest(0,p_limit-v_repaired)
 ),
 admitted AS MATERIALIZED (SELECT * FROM missing WHERE private.closure_taxonomy_try_owner_v1(account_id)),
 inserted AS (
   INSERT INTO private.work_taxonomy_review_outbox_v1
     (owner_account_id,request_key,source_review_id,purpose,plans)
   SELECT account_id,client_request_id,review_id,purpose,plans FROM admitted
   ON CONFLICT(owner_account_id,request_key) DO NOTHING
   RETURNING id
 )
 SELECT count(*)::integer INTO v_count FROM inserted;
 RETURN v_repaired+v_count;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_accept_ai_task_review(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.ai_task_reviews; c public.ai_conversations; cmd private.ai_task_review_commands;
 source_hash text; f record; saved jsonb; n public.needs;
 v_v2 boolean; v_facts jsonb; v_capture jsonb; v_batch jsonb; v_binding jsonb; v_handoff jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_client_request_id is null or p_displayed_content_digest is null or p_displayed_content_digest !~ '^[a-f0-9]{64}$'
 then raise exception 'TASK_REVIEW_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:task-review-command:'||u::text||':'||p_client_request_id::text,126));
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=u;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 if r.envelope->>'displayedContentDigest' IS DISTINCT FROM p_displayed_content_digest then raise exception 'TASK_REVIEW_DIGEST_MISMATCH' using errcode='PT409'; end if;
 v_v2:=r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 select * into c from public.ai_conversations where id=r.conversation_id and account_id=u for update;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into cmd from private.ai_task_review_commands where account_id=u and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
 select * into cmd from private.ai_task_review_commands where review_id=r.id and account_id=u;
 if found then
  IF v_v2 AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
   WHERE b.owner_account_id=u AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id
    AND b.need_id=cmd.need_id AND b.need_revision=cmd.need_revision AND b.result->>'status'='BOUND_NEED_REVISION_V2')
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  return private.ai_task_review_command_document(r.id);
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'TASK_REVIEW_EXPIRED' using errcode='PT409'; end if;
 if c.bound_need_id is not null then
  select * into n from public.needs where id=c.bound_need_id for update;
  if not found or n.requester_account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  if n.id is distinct from (r.envelope->>'draftId')::uuid or n.revision is distinct from (r.envelope->>'draftRevision')::integer
  then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
  if n.status in ('PUBLISHED','SELECTION') and not (r.envelope ? 'replacement') then
   raise exception 'PUBLISHED_TASK_EDIT_NOT_READY' using errcode='P0001';
  end if;
  if r.envelope ? 'replacement' then
   perform private.assert_task_replacement_source((r.envelope#>>'{replacement,sourceNeedId}')::uuid,
    (r.envelope#>>'{replacement,sourceRevision}')::integer,r.envelope#>>'{replacement,sourceFingerprint}');
  elsif private.task_replacement_origin(n.id) is not null and n.status='DRAFT' then
   raise exception 'TASK_REVIEW_STALE' using errcode='PT409';
  end if;
 end if;
 source_hash:=encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex');
 if source_hash<>r.source_hash then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 if exists(select 1 from jsonb_array_elements(r.envelope->'publicProjection') identity_fact
  where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
 then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 if r.envelope->'canAccept' is distinct from 'true'::jsonb then raise exception 'TASK_REVIEW_INCOMPLETE' using errcode='22023'; end if;
 -- A previously displayed V1 review cannot create a new revision after typed
 -- cutover. Existing ACCEPTED/PUBLISHED command replay stays above this gate.
 -- Serialize with catalog writers at the same point as typed capture validation.
 IF NOT v_v2 THEN
  PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
  THEN RAISE EXCEPTION 'TASK_REVIEW_STALE' USING ERRCODE='PT409'; END IF;
 END IF;
 IF v_v2 THEN
  IF r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
   OR r.envelope->>'accountId' IS DISTINCT FROM u::text
   OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
   OR p_displayed_content_digest IS DISTINCT FROM encode(extensions.digest(jsonb_build_object(
    'envelope',r.envelope-'displayedContentDigest','policy',r.policy_binding)::text,'sha256'),'hex')
   OR jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_facts:=private.taxonomy_need_review_facts_v2(r.envelope);
  v_handoff:=NULLIF(v_facts->'handoff','null'::jsonb);
  SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','NEED_SERVICE',
   'catalogVersion',r.envelope->'classificationCatalogVersion',
   'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
   'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
  -- Same catalog fence as admission; no stale confirmation after draft writes.
  PERFORM private.taxonomy_validate_capture_v2(v_capture,'NEED_SERVICE',v_facts->'slots');
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') p
   WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR p->'handoff' IS DISTINCT FROM v_handoff))
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- Acceptance is confined to the exact server-stored IDs and normalized geography
 -- displayed by this review. No client loop or new/unseen AI turn can be accepted.
 perform public.rpc_save_need_location_review(c.id,r.envelope->>'geographyRevision',r.envelope->'location',true);
 for f in select id from public.ai_structured_facts where conversation_id=c.id and superseded_at is null
  and fact_key not in('need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location') order by fact_key loop
  perform public.rpc_ai_confirm_fact(f.id);
 end loop;
 IF v_v2 AND v_facts->'scopes' ? 'REMOTE' AND
  (SELECT count(*) FROM public.ai_structured_facts fact WHERE fact.conversation_id=c.id AND fact.account_id=u
   AND fact.superseded_at IS NULL AND fact.fact_key='need.handoff' AND fact.status='CONFIRMED' AND fact.fact_value=v_handoff)<>1
 THEN RAISE EXCEPTION 'TASK_REVIEW_HANDOFF_STALE' USING ERRCODE='PT409'; END IF;
 if r.envelope ? 'replacement' and (r.envelope#>>'{replacement,targetBaseRevision}')::integer=0 then
  saved:=private.stage_task_replacement(c.id,r.requester_profile_id,'v5-replacement:'||r.id::text,r.envelope->'replacement');
 elsif c.bound_need_id is null then
  saved:=public.rpc_save_need_draft_from_review(c.id,r.requester_profile_id,'v5-draft:'||r.id::text);
 else
  saved:=public.rpc_confirm_need_edit_from_review_v2(c.bound_need_id,(r.envelope->>'draftRevision')::integer,c.id,'v5-edit:'||r.id::text);
 end if;
 insert into private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 values(r.id,u,p_client_request_id,(saved->>'needId')::uuid,(saved->>'revision')::integer,'ACCEPTED');
 IF v_v2 THEN
  -- The older draft writer stores handoff only for REMOTE geography. A mixed
  -- task keeps its physical anchor, but also stores its signed handoff in
  -- the SAME requirement row. Do not write any address into this receipt.
  IF v_facts->'scopes'='["ON_SITE","REMOTE"]'::jsonb THEN
   INSERT INTO public.need_requirement_details(need_id,critical_conditions,handoff)
    VALUES((saved->>'needId')::uuid,ARRAY['Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)],v_handoff)
    ON CONFLICT(need_id) DO UPDATE SET
     critical_conditions=array_append(array_remove(
       CASE WHEN public.need_requirement_details.handoff IS NULL THEN public.need_requirement_details.critical_conditions
        ELSE array_remove(public.need_requirement_details.critical_conditions,
          'Predaja: '||private.taxonomy_handoff_display_v1(public.need_requirement_details.handoff)) END,
       'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
       'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
     handoff=v_handoff,updated_at=statement_timestamp();
  END IF;
  v_batch:=private.taxonomy_commit_signed_capture_v2(u,p_client_request_id,'NEED_SERVICE',r.id);
  IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED_V2'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_binding:=public.rpc_taxonomy_bind_reviewed_need_service(u,p_client_request_id,r.id,(saved->>'needId')::uuid,(saved->>'revision')::integer);
  IF v_binding->>'status' IS DISTINCT FROM 'BOUND_NEED_REVISION_V2'
   OR v_binding->'executionScopes' IS DISTINCT FROM v_facts->'scopes'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 return private.ai_task_review_command_document(r.id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_publish_accepted_ai_task_review(p_review_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.ai_task_reviews; c private.ai_task_review_commands; v_published jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=u;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into c from private.ai_task_review_commands where review_id=r.id and account_id=u for update;
 if not found or c.client_request_id is distinct from p_client_request_id then raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501'; end if;
 if c.state='PUBLISHED' then return private.ai_task_review_command_document(r.id); end if;
 -- An old ACCEPTED command can be read/replayed, but cannot publish a new
 -- task after the typed catalog becomes authoritative. Already PUBLISHED
 -- commands remain idempotent above; no historical data is removed.
 IF r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
  -- The coordinated cutover pauses old writers; avoid taking catalog-before-Need
  -- locks here (the canonical publisher owns its existing Need lock order).
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
  THEN RAISE EXCEPTION 'TASK_REVIEW_STALE' USING ERRCODE='PT409'; END IF;
 END IF;
 if c.state<>'EVALUATED' or c.evaluation#>>'{decision,outcome}' is distinct from 'ALLOW' then raise exception 'PUBLICATION_DECISION_NOT_ALLOW' using errcode='55000'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 IF r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' AND NOT EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
  JOIN private.work_taxonomy_need_snapshots s ON s.need_id=b.need_id AND s.need_revision=b.need_revision AND s.category_id=b.category_id
  JOIN public.needs n ON n.id=b.need_id AND n.revision=b.need_revision AND n.category_id=b.category_id
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id AND batch.catalog_version=b.catalog_version
  WHERE b.owner_account_id=u AND b.request_key=c.client_request_id AND b.source_review_id=r.id
   AND b.need_id=c.need_id AND b.need_revision=c.need_revision AND n.requester_account_id=u
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2' AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2'
   AND batch.result->>'status'='COMMITTED_V2'
   AND batch.review_digest=r.envelope->>'displayedContentDigest'
   AND b.result->'executionScopes'=private.taxonomy_need_review_facts_v2(r.envelope)->'scopes'
 ) THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 v_published:=public.rpc_publish_need_canonical(c.need_id,c.need_revision,(c.evaluation#>>'{decision,decisionSequence}')::bigint,
  (r.envelope->>'responseDeadline')::timestamptz,'v5-publish:'||r.id::text);
 update private.ai_task_review_commands set state='PUBLISHED',published=v_published where review_id=r.id;
 return private.ai_task_review_command_document(r.id);
end $function$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai16_shared_matching_v2.candidate.sql =====
-- Integral shared matching, Discovery and bounded dispatch candidate.
-- Source only: requires V2 Prepare/Save/Accept, real PostGIS execution,
-- app/application/agreement scope integration, benchmark and release gate.

DO $ai16_match_preimage$ BEGIN
 IF md5(pg_get_functiondef('public.rpc_discovery_v1(jsonb)'::regprocedure)) IS DISTINCT FROM 'a7327aec87009c3cca80efc6cf33edbc' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: rpc_discovery_v1'; END IF;
 IF md5(pg_get_functiondef('private.match_detail_without_calendar(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'a25c754716f2b49a1947ef910158189c' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: match_detail_without_calendar'; END IF;
 IF md5(pg_get_functiondef('private.worker_need_fit_v1(uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM '9b01bb96a56757df31cb1401c6112284' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: worker_need_fit_v1'; END IF;
 IF md5(pg_get_functiondef('private.candidate_profile_ids_v1b(uuid,integer,integer)'::regprocedure)) IS DISTINCT FROM '179cd4c9613144a4896d7ec61ac128f5' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: candidate_profile_ids_v1b'; END IF;
 IF md5(pg_get_functiondef('private.dispatch_remote_wave_v1b(uuid,jsonb,jsonb,text,integer,integer,integer,integer,integer,integer,integer,integer)'::regprocedure)) IS DISTINCT FROM 'd6580755e29736135d5328e73c8cffb4' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: dispatch_remote_wave_v1b'; END IF;
 IF md5(pg_get_functiondef('private.dispatch_next_wave(uuid)'::regprocedure)) IS DISTINCT FROM 'bc88274b1ae857a0e8c7577d9c697afd' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: dispatch_next_wave'; END IF;
 IF md5(pg_get_functiondef('private.candidate_profile_ids(uuid,integer)'::regprocedure)) IS DISTINCT FROM '8f0d0abb7ab0ee758eff4ed2f4f5581b' THEN RAISE EXCEPTION 'AI16_MATCH_PREIMAGE_MISMATCH: candidate_profile_ids'; END IF;
END $ai16_match_preimage$;
CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid, pid uuid, p_first_refusal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; pref public.worker_match_preferences;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  effective_skills text[]; required_skill text; v_saved_areas jsonb;
  v_tax_tier text; v_v2 boolean; v_on_tier text; v_remote_tier text; v_scopes text[]:='{}'; v_match_scope text;
begin
  select * into n from public.needs where id=nid;
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id=pid and kind='WORKER';
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  if p.profile_status<>'ACTIVE' then hard:=array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id=p.account_id then hard:=array_append(hard,'OWN_NEED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- WI-20 / O-01 (owner 2026-12-04): "Za mene" and push candidates come ONLY from a service the worker confirmed in
  -- JA MOGU for this exact execution scope. Unconditional: no runtime switch and no city fallback to free-text skills.
  v_v2:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT');
  IF v_v2 THEN
    v_on_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'ON_SITE');
    v_remote_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE');
  ELSIF NOT private.taxonomy_scope_eligible_v1(n.id,p.account_id) THEN
    RETURN jsonb_build_object('matches',false,'service',false,'area',false,
      'timeTier',null,'distanceKm',null,'effectiveRadiusKm',null,
      'hard',jsonb_build_array('SIGNED_SERVICE_SCOPE_REQUIRED'),
      'taxonomyScope','UNCONFIRMED');
  END IF;

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=CASE WHEN v_v2 THEN v_remote_tier IN ('EXACT','INHERITED_STANDARD') ELSE private.taxonomy_handoff_fit_v1(n.id,p.account_id) END;
  elsif v_v2 AND v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- One owned-area read, reused by the existing geographic predicate.
    v_saved_areas:=private.worker_saved_areas_v1(p.account_id);
    if jsonb_array_length(v_saved_areas)>0 then
      radius:=null; dist:=null;
      area:=private.worker_area_fit_v1(v_saved_areas,n.execution_location_mode,n.task_country_code,n.approximate_city,n.approximate_lat,n.approximate_lng);
    else
      select * into pref from public.worker_match_preferences where worker_profile_id=pid;
      dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
      area:=coalesce(case when dist is not null then dist<=radius
        else n.task_country_code is not null
          and n.task_country_code=p.operating_country_code
          and btrim(coalesce(n.approximate_city,''))<>'' and lower(coalesce(n.approximate_city,''))=lower(coalesce(p.city,'')) end,false);
    end if;
  end if;
  IF v_v2 THEN
    IF v_on_tier IN ('EXACT','INHERITED_STANDARD') AND area IS TRUE AND n.execution_location_mode<>'REMOTE' THEN v_scopes:=array_append(v_scopes,'ON_SITE'); END IF;
    IF v_remote_tier IN ('EXACT','INHERITED_STANDARD') THEN v_scopes:=array_append(v_scopes,'REMOTE'); END IF;
    -- Local preference affects display/score only; application still selects mode.
    v_match_scope:=v_scopes[1];
    IF v_match_scope='REMOTE' THEN dist:=NULL;radius:=NULL; END IF;
    area:=cardinality(v_scopes)>0;
    svc:=v_on_tier IN ('EXACT','INHERITED_STANDARD') OR v_remote_tier IN ('EXACT','INHERITED_STANDARD');
    v_tax_tier:=CASE v_match_scope WHEN 'ON_SITE' THEN v_on_tier WHEN 'REMOTE' THEN v_remote_tier ELSE 'NO_SAFE_MATCH' END;
  END IF;
  if p_first_refusal and area IS NOT TRUE then return jsonb_build_object('matches',false,'area',false); end if;

  -- 2. Service competency matching
  if NOT v_v2 and n.category_id is not null then
    begin
      v_tax_tier := private.taxonomy_requirement_tier_inherited_v1(n.category_id, p.account_id);
      if v_tax_tier in ('EXACT', 'EQUIVALENT', 'RELATED_CONFIRMED', 'INHERITED_STANDARD') then
        svc := true;
      end if;
    exception when others then
      svc := false;
    end;
  end if;

  if NOT v_v2 and not svc and n.category_id is null then
    effective_skills := array_remove(array[n.category]::text[],null);
    svc:=coalesce(private.lower_arr(p.skills) && private.lower_arr(effective_skills),false);
  end if;

  if not private.accounts_same_world(n.requester_account_id,p.account_id) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if NOT v_v2 and not svc and n.category_id is null then
    svc:=exists(
      select 1
      from unnest(private.work_kinds_v5(p.skills)) AS worker_kind(kind)
      join unnest(private.work_kinds_v5(effective_skills)) AS need_kind(kind)
        on worker_kind.kind=need_kind.kind
      where worker_kind.kind <> 'SITNE_POPRAVKE'
    );
  end if;

  if svc and coalesce(cardinality(n.required_skills),0)>0 then
    foreach required_skill in array n.required_skills loop
      if not (
        coalesce(private.lower_arr(p.skills) && private.lower_arr(array[required_skill]),false)
        or coalesce(private.work_kinds_v5(p.skills) && private.work_kinds_v5(array[required_skill]),false)
      ) then
        svc:=false;
        exit;
      end if;
    end loop;
  end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions filter
  if coalesce(cardinality(p.exclusions),0)>0
     and (private.lower_arr(p.exclusions) && private.lower_arr(array_prepend(n.category,n.required_skills))
          or private.work_kinds_v5(p.exclusions) && private.work_kinds_v5(array_prepend(n.category,n.required_skills)))
    then hard:=array_append(hard,'PROFILE_EXCLUSION'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- 4. Time filter
  tier:=private.worker_need_time_tier_v1(nid,pid);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN v_v2 AND cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN v_v2 AND cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$;

CREATE OR REPLACE FUNCTION private.match_detail_without_calendar(nid uuid, pid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; pref public.worker_match_preferences;
  hard text[] := '{}'; disp text[] := '{}'; reasons text[] := '{}';
  tz text; local_day date; fit jsonb; tier integer;
  svc boolean;
  sched boolean; dist numeric; radiusok boolean;
  effective_radius numeric; exposure integer;
  v_worker_rating numeric; v_match_scope text;
  cap numeric := 0; ss numeric := 0; ds numeric := 0; rs numeric := 0;
  rels numeric := 0; fair numeric := 0;
begin
  select * into n from public.needs where id = nid;
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id = pid and kind = 'WORKER';
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  select * into pref from public.worker_match_preferences where worker_profile_id = pid;

  tz := coalesce(nullif(pref.timezone,''), 'Europe/Belgrade');
  local_day := case when n.starts_at is not null then (n.starts_at at time zone tz)::date end;

  fit := private.worker_need_fit_v1(nid,pid,false);
  svc := coalesce((fit->>'service')::boolean,false);
  v_match_scope:=coalesce(fit->>'matchingScope',CASE WHEN n.execution_location_mode='REMOTE' THEN 'REMOTE' ELSE 'ON_SITE' END);
  tier := (fit->>'timeTier')::integer;
  sched := tier is not null;
  effective_radius := (fit->>'effectiveRadiusKm')::numeric;
  dist := (fit->>'distanceKm')::numeric;
  radiusok := coalesce((fit->>'area')::boolean,false);

  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id = p.account_id then hard := array_append(hard,'OWN_NEED'); end if;
  -- The same world is a hard boundary for manual applications as well as
  -- proactive matching, even if the legacy fit stopped before checking it.
  if not private.accounts_same_world(n.requester_account_id,p.account_id)
    then hard := array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard := array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if coalesce(cardinality(p.exclusions),0) > 0 and (private.lower_arr(p.exclusions) && private.lower_arr(array_prepend(n.category, n.required_skills))
     or private.work_kinds_v5(p.exclusions) && private.work_kinds_v5(array_prepend(n.category, n.required_skills)))
    then hard := array_append(hard,'PROFILE_EXCLUSION'); end if;

  if not coalesce(pref.proactive_notifications,true) then disp := array_append(disp,'PROACTIVE_NOTIFICATIONS_PAUSED'); end if;
  if not svc then disp := array_append(disp,'SERVICE_NOT_IN_WORK_PROFILE'); end if;
  if not sched then disp := array_append(disp,'OUTSIDE_AVAILABILITY'); end if;
  if not radiusok then disp := array_append(disp,'OUTSIDE_PREFERRED_RADIUS'); end if;

  if svc then reasons := array_append(reasons,'SERVICE_MATCH'); cap := 30; end if;
  if sched then reasons := array_append(reasons,'SCHEDULE_MATCH'); ss := 25; end if;
  if radiusok then
    reasons := array_append(reasons, case when v_match_scope='REMOTE'
                 then 'REMOTE_LOCATION_NOT_REQUIRED' else 'START_PROXIMITY_MATCH' end);
    ds := case
      when v_match_scope='REMOTE' then 15
      when dist is null or effective_radius is null or effective_radius <= 0 then 10
      else round(15 * (1 - 0.55 * least(1, greatest(0, dist/effective_radius))), 1)
    end;
  end if;

  v_worker_rating := coalesce((private.account_reputation(p.account_id)->>'averageRating')::numeric, p.rating_worker);
  rels := round(greatest(0, least(100, coalesce(v_worker_rating*20, 50)))/10, 1);
  select count(*) into exposure from public.opportunity_deliveries d
   where d.worker_account_id = p.account_id
     and d.created_at > statement_timestamp() - interval '7 days';
  fair := case when v_worker_rating is null then 5 else greatest(0, 5 - least(5, exposure)) end;
  if v_worker_rating is null then reasons := array_append(reasons,'NEWCOMER_FAIRNESS'); end if;

  return jsonb_build_object(
    'workerAccountId', p.account_id,
    'workerProfileId', p.id,
    'responseAllowed', cardinality(hard) = 0,
    'dispatchEligible', cardinality(hard) = 0 and cardinality(disp) = 0
      and coalesce((fit->>'matches')::boolean,false),
    'hardBlockers', to_jsonb(hard),
    'dispatchBlockers', to_jsonb(disp),
    'reasonCodes', to_jsonb(reasons),
    'distanceToStartKm', dist,
    'effectiveRadiusKm', effective_radius,
    'taskLocationMode', n.execution_location_mode,
    'matchingExecutionScopes',coalesce(fit->'matchingExecutionScopes','[]'::jsonb),
    'matchingScope',fit->>'matchingScope',
    'distanceSource', case when dist is null then null else 'GEODESIC' end,
    'routingProvider', null,
    'liveStateDate', local_day,
    'timeTier', tier,
    'score', round(least(100, cap+ss+ds+rs+rels+fair), 1),
    'scoreComponents', jsonb_build_object(
      'capability', cap, 'schedule', ss, 'distanceToStart', ds,
      'resources', rs, 'reliability', rels, 'fairness', fair)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.candidate_profile_ids(nid uuid, p_limit integer)
 RETURNS TABLE(worker_profile_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; admitted integer := 0; c record; task_geog extensions.geography;
begin
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;

  if n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
     and n.approx_geog is not null
     and NOT private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') then
    task_geog := n.approx_geog;

    for c in
      select pref.worker_profile_id as pid
      from public.worker_match_preferences pref
      where pref.approximate_geog is not null
        and extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
      order by pref.approximate_geog OPERATOR(extensions.<->) task_geog, pref.worker_profile_id
    loop
      if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
        worker_profile_id := c.pid; return next;
        admitted := admitted + 1;
        exit when admitted >= p_limit;
      end if;
    end loop;

    if admitted < p_limit then
      for c in
        select p.id as pid
        from public.app_profiles p
        left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
        where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
          and (
            pref.worker_profile_id is null
            or pref.approximate_geog is null
            or (
              not extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
              and jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0
            )
          )
        order by p.id
      loop
        if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
          worker_profile_id := c.pid; return next;
          admitted := admitted + 1;
          exit when admitted >= p_limit;
        end if;
      end loop;
    end if;
    return;
  end if;

  for c in
    select p.id as pid from public.app_profiles p
    where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
    order by case when p.id >= n.id then 0 else 1 end, p.id
  loop
    if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      worker_profile_id := c.pid; return next;
      admitted := admitted + 1;
      exit when admitted >= p_limit;
    end if;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION private.candidate_profile_ids_v1b(nid uuid, p_limit integer, p_cap integer)
 RETURNS TABLE(worker_profile_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; admitted integer := 0; c record; task_geog extensions.geography;
begin
  -- MATCH-V1B (owner 2026-10-07): the candidates of private.candidate_profile_ids, minus the workers who already got p_cap
  -- proactive new-task notifications in the last 24 hours. Such a worker is skipped here and does NOT use up a place of p_limit
  -- (the ceiling), so the next worker takes it; he still sees the task on the map, the list and in "Za mene", and a later wave
  -- takes him when his count has room again. A null cap (an urgent task, or the ladder) is exactly the MATCH-V1 function.
  if p_cap is null then
    return query select * from private.candidate_profile_ids(nid, p_limit);
    return;
  end if;
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;

  if n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
     and n.approx_geog is not null
     and NOT private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') then
    task_geog := n.approx_geog;

    for c in
      select pref.worker_profile_id as pid, pref.worker_account_id as uid
      from public.worker_match_preferences pref
      where pref.approximate_geog is not null
        and extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
      order by pref.approximate_geog OPERATOR(extensions.<->) task_geog, pref.worker_profile_id
    loop
      if private.worker_notify_room_v1b(c.uid, p_cap) and private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
        worker_profile_id := c.pid; return next;
        admitted := admitted + 1;
        exit when admitted >= p_limit;
      end if;
    end loop;

    if admitted < p_limit then
      for c in
        select p.id as pid, p.account_id as uid
        from public.app_profiles p
        left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
        where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
          and (
        pref.worker_profile_id is null
        or pref.approximate_geog is null
        or (
          not extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
          and jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0
        )
      )
        order by p.id
      loop
        if private.worker_notify_room_v1b(c.uid, p_cap) and private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
          worker_profile_id := c.pid; return next;
          admitted := admitted + 1;
          exit when admitted >= p_limit;
        end if;
      end loop;
    end if;
    return;
  end if;

  -- a task without a place: the rotation seeded by the id of the task, so that the same workers are not always first
  for c in
    select p.id as pid, p.account_id as uid from public.app_profiles p
    where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
    order by case when p.id >= n.id then 0 else 1 end, p.id
  loop
    if private.worker_notify_room_v1b(c.uid, p_cap) and private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      worker_profile_id := c.pid; return next;
      admitted := admitted + 1;
      exit when admitted >= p_limit;
    end if;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_next_wave(nid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs;
  cfg jsonb; sizes jsonb; budget jsonb;
  roundno integer; policy_wave_no integer;
  batch integer; target integer; windowm integer;
  candidate_limit integer; budget_source text;
  active integer; active_coverage integer; selected integer; remaining integer;
  roundid uuid := gen_random_uuid();
  inserted integer := 0;
  c record; d jsonb; deadline timestamptz;
  -- MATCH-V1 (owner 2026-10-07): the switch row private.marketplace_config 'match_v1_dispatch' (see below).
  sw jsonb; all_mode boolean := false; sw_ceiling integer; sw_valid integer; delivered integer := 0; valid_until timestamptz;
  -- MATCH-V1B (owner 2026-10-07): the checked knobs of the new layers, whether this task is sent in waves, the per-worker daily cap.
  cfgb jsonb; remote_on boolean := false; daily_cap integer;
  -- MATCH-V1B: the notify budget of one database transaction (the lock table), what the transaction has used, and whether a wave was cut by it.
  tx_budget integer; tx_used integer := 0; chunked boolean := false;
begin
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;

  if n.status not in ('PUBLISHED','SELECTION') then
    return jsonb_build_object('status','STOPPED','reason','NEED_NOT_OPEN','inserted',0);
  end if;

  if n.remaining_search_closed_at is not null then
    return jsonb_build_object('status','STOPPED','reason','REMAINING_SEARCH_CLOSED','inserted',0);
  end if;

  if not private.need_search_time_admitted_v1(n.id, clock_timestamp()) then
    return jsonb_build_object('status','STOPPED','reason','SEARCH_WINDOW_CLOSED','inserted',0);
  end if;

  -- A snapshot alone is not a typed binding. Stop before candidate scans,
  -- round creation and notification budget use until the exact current Need
  -- has a canonical admitted scope. Retain the existing V1 gate before cutover.
  if exists(select 1 from private.work_taxonomy_categories root_category
       where root_category.state='ESTABLISHED' and root_category.node_kind='ROOT') then
    if private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') is not true
       and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true then
      return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
    end if;
  elsif exists(select 1 from private.taxonomy_match_scope_control_v1 ctl where ctl.singleton and ctl.enabled)
     and not exists(select 1 from private.work_taxonomy_need_snapshots snap
       where snap.need_id=n.id and snap.need_revision=n.revision and snap.category_id=n.category_id
         and snap.reviewed_by_requester and snap.classification_state='CONFIRMED') then
    return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
  end if;

  select coalesce(sum(covered_slots),0) into selected
    from public.need_selections where need_id = nid and status = 'SELECTED';
  remaining := greatest(0, n.required_slots - selected);
  if remaining = 0 then
    return jsonb_build_object('status','STOPPED','reason','SLOTS_FILLED','inserted',0,
      'selectedSlots',selected,'remainingSlots',0);
  end if;

  select count(*), coalesce(sum(covered_slots),0) into active, active_coverage
    from public.marketplace_responses
   where need_id = nid and submitted_against_need_revision = n.revision
     and status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED');

    -- retired branch removed
  

  select value into cfg from private.marketplace_config
   where key = 'dispatch_normal';
  if cfg is null then raise exception using errcode='55000', message='DISPATCH_CONFIG_MISSING'; end if;

  sizes := cfg->'waveSizes';
  target := (cfg->>'targetResponses')::integer;
  windowm := (cfg->>'windowMinutes')::integer;
  if jsonb_typeof(sizes) <> 'array' or jsonb_array_length(sizes) = 0
     or target is null or target < 1 or windowm is null or windowm < 1 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;

  -- MATCH-V1 (owner 2026-10-07): HOW does this server dispatch? One switch row decides; turning the ladder on needs no code change.
  --   mode ALL (the default of this package): ONE wave to EVERY worker the shared rule admits, nearest first, in this tick. No group of
  --     5 / 5 / 10 / 20, no waiting window between groups, no stop after N responses (a stop would starve later workers of their
  --     notification). A worker who becomes eligible later (a new or a changed profile) is reached by the next wave of the same task
  --     (the profile re-queue); a worker already notified for this revision is never notified twice. Safety ceiling: at most 'ceiling'
  --     notified workers per task REVISION (default 500). Above it nobody more is notified for that revision: the task stays on the
  --     map and the list for everyone and applying stays open; the wave answers DELIVERY_CEILING_REACHED (the tick records it in
  --     dispatch_schedule.last_reason and keeps its normal back-off check); raising the ceiling continues with the workers not yet
  --     notified, nearest first. Deliveries and their notifications stay valid for 'validMinutes' (default 24 h): the push transport
  --     needs time to reach hundreds of workers and an expired notification would be a worker who never heard of the task.
  --   mode LADDER (or no row): today's waves (dispatch_normal: waveSizes, windowMinutes, targetResponses,
  --     candidate budget). Candidate order is by the common match score; the calendar remains the time-eligibility authority.
  select value into sw from private.marketplace_config where key = 'match_v1_dispatch';
  if sw is not null then
    if jsonb_typeof(sw) <> 'object' or coalesce(sw->>'mode','') not in ('ALL','LADDER') then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
    all_mode := sw->>'mode' = 'ALL';
  end if;
  if all_mode then
    begin
      sw_ceiling := (sw->>'ceiling')::integer;
      sw_valid := (sw->>'validMinutes')::integer;
    exception when others then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end;
    if sw_ceiling is null or sw_ceiling < 1 or sw_ceiling > 10000 or sw_valid is null or sw_valid < 1 or sw_valid > 10080 then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
    -- MATCH-V1B (owner 2026-10-07): three layers on top of mode ALL (the knobs are checked here; a bad one is the named error):
    --   1. a task WITHOUT a place (remote, or without coordinates) is sent in WAVES (private.dispatch_remote_wave_v1b) with its own
    --      ceiling, instead of one wave to everybody;
    --   2. a worker who already got workerDailyCap proactive new-task notifications in the last 24 hours is skipped for this task,
    --      without using up a place of any ceiling;
    --   3. a task WITH a place keeps the one wave and the ceiling of MATCH-V1, but one database transaction (one tick) notifies at most
    --      workerNotifyPerTransaction workers in all (every notified recipient holds two locks of the shared lock table until the end
    --      of the transaction, about 4,800 entries on the whole server): a larger wave is sent in chunks, one per tick.
    -- The ladder (mode LADDER) never reaches this block.
    cfgb := private.dispatch_config_v1b(sw);
    remote_on := (cfgb->>'remoteWaves')::boolean
                 and (private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')
                  or not coalesce((n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED'))
                                  and n.approx_geog is not null, false));
    daily_cap := (cfgb->>'workerDailyCap')::integer;
    tx_budget := (cfgb->>'notifyBudget')::integer;
    tx_used := coalesce(nullif(current_setting('v1b.notified', true), '')::integer, 0);
    select count(*) into delivered from public.opportunity_deliveries where need_id = nid and need_revision = n.revision;
    if delivered >= sw_ceiling and not remote_on then
      return jsonb_build_object('status','STOPPED','reason','DELIVERY_CEILING_REACHED','inserted',0,'mode','ALL','ceiling',sw_ceiling,
        'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
        'selectedSlots',selected,'remainingSlots',remaining);
    end if;
  end if;

  -- MATCH-V1B: a task without a place goes to the waves of the remote function (its own ceiling, pace and stop).
  if remote_on then
    return private.dispatch_remote_wave_v1b(nid, sw, cfgb, 'NORMAL', windowm, target, remaining, selected, active, active_coverage, delivered, tx_budget - tx_used);
  end if;

  if not all_mode and active >= target and active_coverage >= remaining then
    return jsonb_build_object('status','STOPPED','reason','RESPONSE_TARGET_AND_COVERAGE_REACHED',
      'inserted',0,'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  if all_mode then
    -- MATCH-V1: every admitted worker, up to what is left of the ceiling of this task revision ('FIXED' is the allowed budget source).
    candidate_limit := sw_ceiling - delivered;
    budget_source := 'FIXED';
    -- MATCH-V1B: the notify budget of this transaction (the lock table). Nothing left: the wave waits for the next tick, due at once.
    -- More workers than what is left: this wave is a chunk of at most that many; a chunk that comes back full is followed by the next one at the next tick.
    if tx_budget - tx_used < 1 then
      return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET','mode','ALL','ceiling',sw_ceiling,
        'deliveredBefore',delivered,'deadlineAt',statement_timestamp(),'txNotifyBudget',tx_budget,'activeResponses',active,'activeCoverage',active_coverage,
        'selectedSlots',selected,'remainingSlots',remaining);
    end if;
    if candidate_limit > tx_budget - tx_used then
      candidate_limit := tx_budget - tx_used;
      chunked := true;
    end if;
  else
    budget := private.candidate_budget(false, greatest(0, remaining - active_coverage), cfg);
    candidate_limit := (budget->>'limit')::integer;
    budget_source := budget->>'source';
    if candidate_limit is null or candidate_limit < 1 or candidate_limit > 10000 then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
  end if;

  select coalesce(max(round_no),0)+1 into roundno
    from public.dispatch_rounds where need_id = nid and need_revision = n.revision;
  select count(*)+1 into policy_wave_no
    from public.dispatch_rounds
   where need_id = nid and need_revision = n.revision and urgency = 'NORMAL'
     -- PKG-027a: a check that found nobody reached nobody, so it does not use up a wave.
     and not (status = 'STOPPED' and stop_reason = 'NO_ELIGIBLE_CANDIDATES');

  if not all_mode and policy_wave_no > jsonb_array_length(sizes) then
    return jsonb_build_object('status','STOPPED','reason','WAVES_EXHAUSTED','inserted',0,
      'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining,'candidateLimit',candidate_limit);
  end if;

  batch := case when all_mode then candidate_limit else (sizes->>(policy_wave_no-1))::integer end;


  deadline := statement_timestamp() + make_interval(mins => windowm);
  -- MATCH-V1: 'deadline' is when this wave's window ends (the tick checks the task again then). In mode ALL the deliveries and their
  -- notifications outlive it: they stay valid for 'validMinutes' for every task.
  valid_until := deadline;
  if all_mode then
    valid_until := statement_timestamp() + make_interval(mins => sw_valid);
  end if;

  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',batch,target,candidate_limit,budget_source,'SENT',deadline);

  for c in
    with candidate_base as materialized (
      select p.id as pid, p.account_id as uid, pc.candidate_rank
      from private.candidate_profile_ids_v1b(n.id, candidate_limit, daily_cap)
           with ordinality as pc(worker_profile_id, candidate_rank)
      join public.app_profiles p on p.id = pc.worker_profile_id
      order by pc.candidate_rank
    ), scored as materialized (
      select b.pid, b.uid, private.match_detail(n.id, b.pid) as detail from candidate_base b
    )
    select s.pid, s.uid, s.detail from scored s
    where coalesce((s.detail->>'dispatchEligible')::boolean, false)
    -- Common match score, then stable profile identity; no availability-now priority.
    order by (s.detail->>'score')::numeric desc, s.pid
  loop
    exit when inserted >= batch;
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
          'distanceToStartKm', d->'distanceToStartKm',
          'effectiveRadiusKm', d->'effectiveRadiusKm',
          'distanceSource', d->'distanceSource',
          'taskLocationMode', d->'taskLocationMode','matchingExecutionScopes',d->'matchingExecutionScopes'),
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing;

    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Nova prilika koja može da Vam odgovara',
        p_body => left(n.title,140),
        p_dedupe_key => 'opp:'||n.id::text||':'||n.revision::text||':'||c.uid::text,
        p_urgency => 'NORMAL',
        p_payload => jsonb_build_object('needRevision',n.revision,
                       'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
    end if;
  end loop;

  if inserted = 0 then
    update public.dispatch_rounds
       set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES'
     where id = roundid;
  end if;

  -- MATCH-V1B: what this transaction has notified so far (read by the next task of the same tick; a rolled-back task takes its share back with it).
  if all_mode then
    perform set_config('v1b.notified', (tx_used + inserted)::text, true);
    if chunked and inserted >= batch then deadline := statement_timestamp(); end if;
  end if;

  return jsonb_build_object(
    'status', case when inserted > 0 then 'SENT' else 'STOPPED' end,
    'round', roundno, 'policyWaveNo', policy_wave_no, 'urgency', 'NORMAL',
    'inserted', inserted, 'batchSize', batch,
    'deadlineAt', deadline,
    'activeResponses', active, 'activeCoverage', active_coverage,
    'selectedSlots', selected, 'remainingSlots', remaining,
    'candidateLimit', candidate_limit, 'budgetSource', budget_source,
    'routingCallsUsed', 0, 'routingProvider', null,
    'candidateRetrieval', 'CLEAN_STREAMING_BOUNDED_GEO_KNN',
    'authoritative', true)
    || case when all_mode then jsonb_build_object('mode','ALL','ceiling',sw_ceiling,'deliveredBefore',delivered,'validUntil',valid_until)
            else '{}'::jsonb end
    || case when inserted = 0 then jsonb_build_object('reason','NO_ELIGIBLE_CANDIDATES') else '{}'::jsonb end
    || case when chunked and inserted >= batch then jsonb_build_object('chunk',true,'txNotifyBudget',tx_budget) else '{}'::jsonb end;
end;
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_remote_wave_v1b(nid uuid, sw jsonb, cfgb jsonb, urg text, windowm integer, target integer, remaining integer, selected integer, active integer, active_coverage integer, delivered integer, tx_left integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs;
  wave_size integer := (sw->>'remoteWaveSize')::integer;
  next_size integer := (sw->>'remoteNextWaveSize')::integer;
  wave_minutes integer := (sw->>'remoteWaveMinutes')::integer;
  stop_after integer := (sw->>'remoteStopAfterResponses')::integer;
  rem_ceiling integer := (sw->>'remoteCeiling')::integer;
  sw_valid integer := (sw->>'validMinutes')::integer;
  daily_cap integer := (cfgb->>'workerDailyCap')::integer;
  pace_minutes integer; batch integer; roundno integer; roundid uuid := gen_random_uuid();
  lr_no integer; lr_at timestamptz; lr_empty boolean; streak integer := 0; permitted timestamptz;
  deadline timestamptz; valid_until timestamptz; inserted integer := 0; c record; d jsonb;
begin
  -- MATCH-V1B (owner 2026-10-07): one WAVE of a task without a place (remote, or without coordinates).
  -- Called by private.dispatch_next_wave in mode ALL when remoteWaves is on; the task is locked, open and has room, the knobs are checked.
  --   * the first wave notifies at most remoteWaveSize workers, every later wave at most remoteNextWaveSize: always the NEXT workers of the
  --     rotation seeded by the id of the task (the same order as private.candidate_profile_ids), never a worker twice for one revision of
  --     the task (a new revision starts the rotation again);
  --   * the next wave comes remoteWaveMinutes after the previous one, no matter who wakes the task up (a changed profile re-queues it
  --     at once): an early call answers "waiting" with the time it is due;
  --   * waves stop while the task has remoteStopAfterResponses active applications (they go on when applications are withdrawn), and
  --     for good when the task is closed or agreed (the checks of private.dispatch_next_wave before this call);
  --   * at most remoteCeiling workers are notified for one revision of one task: the brake;
  --   * a check that finds nobody new is paced like the tick paces every task that found nobody (5 minutes, growing to 6 hours);
  --   * one transaction (one tick) notifies at most workerNotifyPerTransaction workers in all (every notified recipient holds two locks of
  --     the shared lock table until the transaction ends): a wave that does not fit in what is left of that budget is not started, the
  --     answer is "waiting" and due at once, so the next tick sends it.
  select * into n from public.needs where id = nid;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;

  if delivered >= rem_ceiling then
    return jsonb_build_object('status','STOPPED','reason','DELIVERY_CEILING_REACHED','inserted',0,'mode','ALL','remote',true,
      'ceiling',rem_ceiling,'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  if active >= stop_after and active_coverage >= remaining then
    return jsonb_build_object('status','STOPPED','reason','REMOTE_RESPONSE_TARGET_REACHED','inserted',0,'mode','ALL','remote',true,
      'stopAfterResponses',stop_after,'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  pace_minutes := wave_minutes;

  select r.round_no, r.created_at, (r.status = 'STOPPED' and r.stop_reason = 'NO_ELIGIBLE_CANDIDATES')
    into lr_no, lr_at, lr_empty
    from public.dispatch_rounds r
   where r.need_id = nid and r.need_revision = n.revision
   order by r.round_no desc
   limit 1;
  roundno := coalesce(lr_no, 0) + 1;

  if lr_no is not null then
    if coalesce(lr_empty, false) then
      select count(*) into streak from public.dispatch_rounds r
       where r.need_id = nid and r.need_revision = n.revision
         and r.status = 'STOPPED' and r.stop_reason = 'NO_ELIGIBLE_CANDIDATES'
         and r.round_no > coalesce((select max(x.round_no) from public.dispatch_rounds x
                                     where x.need_id = nid and x.need_revision = n.revision
                                       and not (x.status = 'STOPPED' and x.stop_reason = 'NO_ELIGIBLE_CANDIDATES')), 0);
      permitted := lr_at + make_interval(mins => least(360, greatest(5, (2 ^ least(streak - 1, 9))::integer)));
    else
      permitted := lr_at + make_interval(mins => pace_minutes);
    end if;
    if statement_timestamp() < permitted then
      return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'mode','ALL','remote',true,
        'deadlineAt',permitted,'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
        'selectedSlots',selected,'remainingSlots',remaining);
    end if;
  end if;

  batch := least(case when delivered = 0 then wave_size else next_size end, rem_ceiling - delivered);

  -- the lock table: this transaction has already notified its share, so the wave waits for the next tick (nothing is written)
  if tx_left < batch then
    return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET','mode','ALL','remote',true,
      'deadlineAt',statement_timestamp(),'txNotifyBudget',(cfgb->>'notifyBudget')::integer,'txNotifyLeft',tx_left,'deliveredBefore',delivered,
      'activeResponses',active,'activeCoverage',active_coverage,'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  deadline := statement_timestamp() + make_interval(mins => pace_minutes);
  valid_until := statement_timestamp() + make_interval(mins => sw_valid);

  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',batch,target,batch,'FIXED','SENT',deadline);

  for c in
    select s.pid, s.uid, s.detail from private.remote_wave_candidates_v1b(n.id, batch, daily_cap) s
    -- Common match score, then stable profile identity; no availability-now priority.
    order by (s.detail->>'score')::numeric desc, s.pid
  loop
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
          'distanceToStartKm', d->'distanceToStartKm',
          'effectiveRadiusKm', d->'effectiveRadiusKm',
          'distanceSource', d->'distanceSource',
          'taskLocationMode', d->'taskLocationMode','matchingExecutionScopes',d->'matchingExecutionScopes'),
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing;

    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Nova prilika koja može da Vam odgovara',
        p_body => left(n.title,140),
        p_dedupe_key => 'opp:'||n.id::text||':'||n.revision::text||':'||c.uid::text,
        p_urgency => 'NORMAL',
        p_payload => jsonb_build_object('needRevision',n.revision,
                       'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
    end if;
  end loop;

  -- what this transaction has notified so far (read by the next task of the same tick); a rolled-back task takes its share back with it
  perform set_config('v1b.notified', (coalesce(nullif(current_setting('v1b.notified', true), '')::integer, 0) + inserted)::text, true);

  -- nobody new: the same record as every other check that found nobody (it does not use up a wave), paced by the back-off below
  if inserted = 0 then
    update public.dispatch_rounds
       set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES',
           deadline_at = statement_timestamp() + make_interval(mins => least(360, greatest(5, (2 ^ least(streak, 9))::integer)))
     where id = roundid;
  end if;

  return jsonb_build_object(
    'status', case when inserted > 0 then 'SENT' else 'STOPPED' end,
    'round', roundno, 'urgency', 'NORMAL',
    'inserted', inserted, 'batchSize', batch,
    'deadlineAt', deadline,
    'activeResponses', active, 'activeCoverage', active_coverage,
    'selectedSlots', selected, 'remainingSlots', remaining,
    'candidateLimit', batch, 'budgetSource', 'FIXED',
    'candidateRetrieval', 'REMOTE_ROTATION_WAVES',
    'authoritative', true,
    'mode', 'ALL', 'remote', true, 'waveSize', case when delivered = 0 then wave_size else next_size end, 'ceiling', rem_ceiling,
    'deliveredBefore', delivered, 'deliveredTotal', delivered + inserted,
    'exhausted', inserted < batch, 'validUntil', valid_until, 'workerDailyCap', daily_cap)
    || case when inserted = 0 then jsonb_build_object('reason', 'NO_ELIGIBLE_CANDIDATES') else '{}'::jsonb end;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_discovery_v1(p_request jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
 r jsonb:=p_request; f jsonb; a jsonb; scope jsonb; cursor_doc jsonb; result jsonb;
 min_budget_rsd integer;
 query_text text; locality text; price text; location_mode text; when_mode text; scope_mode text; request_mode text;
 filter_key text; scope_key text; need_id uuid; people integer; page_limit integer; for_me boolean:=false; for_me_doc jsonb;
 now_at timestamptz:=statement_timestamp(); time_at timestamptz; through_at timestamptz; expires_at timestamptz;
 before_at timestamptz; before_id uuid; before_section integer;
 west numeric; south numeric; east numeric; north numeric; point_lat numeric; point_lng numeric;
 grid integer; grid_cells numeric; grid_w numeric; grid_e numeric; grid_s numeric; grid_n numeric; grid_width numeric;
 prefix_text text; facet_area jsonb; before_count bigint; before_text text; before_key text;
 fold_text text; fold_place text; fold_prefix text; place_level text:='AREA';
 range_from text; range_to text; iso_pattern text:='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?(Z|[+-][0-9]{2}:[0-9]{2})$';
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if jsonb_typeof(r) is distinct from 'object' then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
 request_mode:=r->>'mode';
 if request_mode='EXACT_PUBLIC' then
  if r-array['mode','needId']<>'{}' or not(r?&array['mode','needId']) or jsonb_typeof(r->'needId')<>'string'
    or r->>'needId' !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  need_id:=(r->>'needId')::uuid; time_at:=now_at; through_at:=now_at; page_limit:=1;
  f:='{"text":"","price":"all","where":"any","places":1,"when":"any","dates":null,"place":null}';
  scope:='{"kind":"ALL"}';
 elsif request_mode='PAGE' then
  if r-array['mode','filter','anchor','scope','limit','after']<>'{}' or not(r?&array['mode','filter','anchor','scope','limit','after'])
    or jsonb_typeof(r->'limit')<>'number' or (r->>'limit')::numeric<>trunc((r->>'limit')::numeric)
    or (r->>'limit')::numeric not between 1 and 100 then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  page_limit:=(r->>'limit')::integer; f:=r->'filter'; scope:=r->'scope';
 elsif request_mode='MAP' then
  if r-array['mode','filter','anchor','bounds','grid']<>'{}' or not(r?&array['mode','filter','anchor','bounds','grid'])
    or jsonb_typeof(r->'grid') is distinct from 'number' or (r->>'grid')::numeric<>trunc((r->>'grid')::numeric)
    or (r->>'grid')::numeric not between 1 and 24 then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  grid:=(r->>'grid')::integer; f:=r->'filter'; scope:=jsonb_build_object('kind','AREA','bounds',r->'bounds'); page_limit:=1;
 elsif request_mode='PLACES' then
  if r-array['mode','filter','anchor','prefix','facetArea','limit','after','groupBy']<>'{}'
    or not(r?&array['mode','filter','anchor','prefix','facetArea','limit','after'])
    or (r?'groupBy' and (jsonb_typeof(r->'groupBy') is distinct from 'string' or r->>'groupBy' not in ('AREA','CITY')))
    or jsonb_typeof(r->'prefix') is distinct from 'string' or length(r->>'prefix')>500
    or jsonb_typeof(r->'limit') is distinct from 'number' or (r->>'limit')::numeric<>trunc((r->>'limit')::numeric)
    or (r->>'limit')::numeric not between 1 and 30 then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  prefix_text:=public.p6_discovery_key(r->>'prefix'); f:=r->'filter'; page_limit:=(r->>'limit')::integer;
  -- DISCOVERY-GRAD (owner 2026-10-07): the optional groupBy CITY lists cities instead of place texts; absent or AREA is the list of before.
  place_level:=coalesce(r->>'groupBy','AREA'); fold_prefix:=public.discovery_fold_v1(prefix_text);
  facet_area:=r->'facetArea';
  scope:=case when facet_area='null'::jsonb then '{"kind":"ALL"}'::jsonb else jsonb_build_object('kind','AREA','bounds',facet_area) end;
 else raise exception 'P6_MODE_NOT_IMPLEMENTED' using errcode='22023'; end if;
 if jsonb_typeof(f) is distinct from 'object' or f-array['text','price','where','places','when','dates','place','forMe','minBudgetRsd']<>'{}'
   or not(f?&array['text','price','where','places','when','dates','place'])
   or (f?'forMe' and jsonb_typeof(f->'forMe') is distinct from 'boolean')
   or jsonb_typeof(f->'text')<>'string' or octet_length(f->>'text')>16000
   or coalesce(f->>'price','') not in ('all','MY_PRICE','OFFERS') or coalesce(f->>'where','') not in ('any','onsite','remote')
   or coalesce(f->>'when','') not in ('any','today','tomorrow','week','weekend','next7')
   or jsonb_typeof(f->'places')<>'number' or (f->>'places')::numeric<>trunc((f->>'places')::numeric)
   or (f->>'places')::numeric not between 1 and 10 then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
 -- R05: an optional minimum filters the STATED RSD number; it never divides
 -- by people or converts TOTAL/PER_PERSON/HOURLY. OFFERS remain in all mode.
 if f?'minBudgetRsd' then
  if jsonb_typeof(f->'minBudgetRsd') is distinct from 'number' or f->>'price' not in ('all','MY_PRICE')
  then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  if (f->>'minBudgetRsd')::numeric<>trunc((f->>'minBudgetRsd')::numeric)
    or (f->>'minBudgetRsd')::numeric not between 1 and 2147483647
  then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  min_budget_rsd:=(f->>'minBudgetRsd')::integer;
 end if;
 -- DISCOVERY-ZAMENE (owner 2026-10-07): the optional "forMe" key narrows PAGE, MAP, PLACES and their counts to the
 -- caller's "Odgovara mi" (private.worker_need_match_v1: kind of work + area + time), the same rule as the
 -- notifications. Absent or false keeps the request, its filterKey and the response exactly as before.
 for_me:=coalesce((f->>'forMe')::boolean,false);
 if for_me then
  for_me_doc:=public.discovery_for_me_state_v1();
  if for_me_doc->>'state' is distinct from 'ACTIVE' then
   raise exception 'P6_FOR_ME_PROFILE_REQUIRED' using errcode='22023',detail=coalesce(for_me_doc->>'state','MISSING');
  end if;
  -- R05: the existing matcher owns saved work areas, remote handoff and time.
  -- A legacy profile-circle prefilter would discard valid distant saved areas.
 end if;
 query_text:=lower(public.p6_discovery_trim(f->>'text') collate pg_catalog."sr-Latn-RS-x-icu");
 price:=f->>'price'; location_mode:=f->>'where'; people:=(f->>'places')::integer; when_mode:=f->>'when';
 if f->'dates'<>'null'::jsonb then
  if jsonb_typeof(f->'dates')<>'object' or (f->'dates')-array['from','to']<>'{}'
    or not public.p6_discovery_civil(f#>>'{dates,from}') or not public.p6_discovery_civil(f#>>'{dates,to}')
    or f#>>'{dates,from}'>f#>>'{dates,to}' then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  range_from:=f#>>'{dates,from}'; range_to:=f#>>'{dates,to}'; when_mode:='any';
 end if;
 if f->'place'<>'null'::jsonb then
  if jsonb_typeof(f->'place')<>'string' or octet_length(f->>'place')>16000 then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  locality:=nullif(public.p6_discovery_key(f->>'place'),'');
 end if;
 if request_mode='PLACES' then query_text:=''; locality:=null; end if;
 if location_mode='remote' then
  locality:=null;
  if request_mode<>'MAP' then scope:='{"kind":"ALL"}'; facet_area:='null'::jsonb; end if;
 end if;
 -- DISCOVERY-GRAD (owner 2026-10-07): words and places are FOUND through discovery_fold_v1 (Serbian letters and case do not
 -- matter); what the request binds (filterKey, anchors, cursors) and every text that is shown stay exactly as before.
 fold_text:=public.discovery_fold_v1(query_text); fold_place:=public.discovery_fold_v1(locality);
 f:=jsonb_build_object('text',query_text,'price',price,'where',location_mode,'places',people,'when',when_mode,
   'dates',case when range_from is null then null else jsonb_build_object('from',range_from,'to',range_to) end,'place',locality);
 if for_me then f:=f||jsonb_build_object('forMe',true,'forMeAccountId',auth.uid()); end if;
 if min_budget_rsd is not null then f:=f||jsonb_build_object('minBudgetRsd',min_budget_rsd); end if;
 -- PLACES binds its prefix/area too; the documented count/text/key cursor
 -- cannot be reused under another facet context without a fresh anchor.
 filter_key:=md5(case when request_mode='PLACES' then (jsonb_build_object('filter',f,'prefix',prefix_text,'facetArea',facet_area)
   ||case when place_level='CITY' then '{"groupBy":"CITY"}'::jsonb else '{}'::jsonb end)::text else f::text end);
 if request_mode in ('PAGE','MAP','PLACES') then
  if r->'anchor'='null'::jsonb then
   if request_mode<>'MAP' and r->'after'<>'null'::jsonb then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
   time_at:=now_at; through_at:=now_at; expires_at:=now_at+interval '30 minutes';
  else
   a:=r->'anchor';
   if jsonb_typeof(a)<>'object' or a-array['version','filterKey','timeAt','publishedThrough','expiresAt']<>'{}'
     or not(a?&array['version','filterKey','timeAt','publishedThrough','expiresAt'])
     or a->>'version' is distinct from 'DISCOVERY_V1' or a->>'filterKey' is distinct from filter_key
     or coalesce(a->>'timeAt','')!~iso_pattern or coalesce(a->>'publishedThrough','')!~iso_pattern or coalesce(a->>'expiresAt','')!~iso_pattern
     then raise exception 'P6_INVALID_ANCHOR' using errcode='22023'; end if;
   time_at:=(a->>'timeAt')::timestamptz; through_at:=(a->>'publishedThrough')::timestamptz; expires_at:=(a->>'expiresAt')::timestamptz;
   if not isfinite(time_at) or time_at>now_at or through_at<>time_at or expires_at<>time_at+interval '30 minutes' then raise exception 'P6_INVALID_ANCHOR' using errcode='22023'; end if;
   if expires_at<=now_at then raise exception 'P6_ANCHOR_EXPIRED' using errcode='22023'; end if;
  end if;
 end if;
 if jsonb_typeof(scope) is distinct from 'object' then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
 scope_mode:=scope->>'kind';
 if scope_mode='ALL' then
  if scope-array['kind']<>'{}' then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
 elsif scope_mode='AREA' then
  if scope-array['kind','bounds']<>'{}' or jsonb_typeof(scope->'bounds') is distinct from 'array' or jsonb_array_length(scope->'bounds')<>4
    or exists(select 1 from jsonb_array_elements(scope->'bounds') x where jsonb_typeof(x)<>'number') then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  west:=(scope#>>'{bounds,0}')::numeric; south:=(scope#>>'{bounds,1}')::numeric; east:=(scope#>>'{bounds,2}')::numeric; north:=(scope#>>'{bounds,3}')::numeric;
  if abs(west)>180 or abs(east)>180 or south< -90 or north>90 or south>north then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  scope:=jsonb_build_object('kind',scope_mode,'bounds',jsonb_build_array(west::double precision,south::double precision,east::double precision,north::double precision));
 elsif scope_mode in ('POINT_LIST','POINT_MEMBERS') then
  if scope-array['kind','point']<>'{}' or jsonb_typeof(scope->'point') is distinct from 'object' or (scope->'point')-array['lat','lng']<>'{}'
    or jsonb_typeof(scope#>'{point,lat}') is distinct from 'number' or jsonb_typeof(scope#>'{point,lng}') is distinct from 'number' then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  point_lat:=(scope#>>'{point,lat}')::numeric; point_lng:=(scope#>>'{point,lng}')::numeric;
  if abs(point_lat)>90 or abs(point_lng)>180 or point_lat*500<>round(point_lat*500) or point_lng*500<>round(point_lng*500) then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  scope:=jsonb_build_object('kind',scope_mode,'point',jsonb_build_object('lat',point_lat::double precision,'lng',point_lng::double precision));
 else raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
 scope_key:=md5(jsonb_build_object('filterKey',filter_key,'scope',scope,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'))::text);
 cursor_doc:=r->'after';
 if request_mode='PAGE' and cursor_doc<>'null'::jsonb then
  if jsonb_typeof(cursor_doc)<>'object' or cursor_doc-array['scopeKey','section','sortAt','id']<>'{}'
    or not(cursor_doc?&array['scopeKey','section','sortAt','id']) or cursor_doc->>'scopeKey' is distinct from scope_key
    or cursor_doc->'section' not in ('0'::jsonb,'1'::jsonb) or coalesce(cursor_doc->>'sortAt','')!~iso_pattern
    or coalesce(cursor_doc->>'id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
  before_at:=(cursor_doc->>'sortAt')::timestamptz; before_id:=(cursor_doc->>'id')::uuid; before_section:=(cursor_doc->>'section')::integer;
  if before_at>through_at or (scope_mode in ('ALL','POINT_MEMBERS') and before_section<>0) then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
 end if;
 if request_mode='PLACES' and cursor_doc<>'null'::jsonb then
  if jsonb_typeof(cursor_doc) is distinct from 'object' or cursor_doc-array['count','text','key']<>'{}'
    or not(cursor_doc?&array['count','text','key']) or jsonb_typeof(cursor_doc->'count') is distinct from 'number'
    or (cursor_doc->>'count')::numeric<>trunc((cursor_doc->>'count')::numeric)
    or (cursor_doc->>'count')::numeric not between 1 and 9007199254740991
    or jsonb_typeof(cursor_doc->'text') is distinct from 'string' or length(cursor_doc->>'text') not between 1 and 500
    or jsonb_typeof(cursor_doc->'key') is distinct from 'string' or length(cursor_doc->>'key') not between 1 and 500
    or public.p6_discovery_key(cursor_doc->>'text') is distinct from cursor_doc->>'key'
    then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
  before_count:=(cursor_doc->>'count')::bigint; before_text:=cursor_doc->>'text'; before_key:=cursor_doc->>'key';
 end if;
 if request_mode='MAP' then
  -- World-anchored grid covers the whole box; never truncate the first N pins.
  loop
   grid_cells:=power(2::numeric,grid);
   grid_w:=least(grid_cells-1,floor((west+180)/360*grid_cells));
   grid_e:=least(grid_cells-1,floor((east+180)/360*grid_cells));
   grid_s:=least(grid_cells-1,floor((south+90)/180*grid_cells));
   grid_n:=least(grid_cells-1,floor((north+90)/180*grid_cells));
   grid_width:=case when west<=east then grid_e-grid_w+1 else least(grid_cells,grid_cells-grid_w+grid_e+1) end;
   exit when grid_width*(grid_n-grid_s+1)<=256;
   grid:=grid-1;
   if grid<1 then raise exception 'P6_GRID_BOUND_FAILED'; end if;
  end loop;
 end if;
 if request_mode='PLACES' then
  with place_base as materialized (
   select n.id,n.published_at,n.execution_location_mode,n.approximate_city,n.approximate_area,
    n.approximate_lat,n.approximate_lng,n.required_slots,n.mode,n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone,
    case when when_mode='any' and range_from is null then null::text[]
      else public.p6_discovery_days(n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone,time_at) end as days,
    case when n.execution_location_mode='REMOTE' or n.approximate_lat is null or n.approximate_lng is null then false else true end as has_point,
    (time_at at time zone coalesce(n.task_timezone,'UTC'))::date as today
   from public.needs n
   where n.status in ('PUBLISHED','SELECTION') and n.published_at is not null
    and n.remaining_search_closed_at is null and n.published_at<=through_at
    and (price='all' or n.mode=price)
    and (min_budget_rsd is null or n.mode='OFFERS' or (n.mode='MY_PRICE' and n.requester_price_rsd>=min_budget_rsd))
    and (location_mode='any' or location_mode='remote' and (n.execution_location_mode='REMOTE' OR private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))
      or location_mode='onsite' and n.execution_location_mode is not null and n.execution_location_mode<>'REMOTE')
    and (people=1 or greatest(0,coalesce(nullif(n.required_slots,0),1)
      -coalesce(public.covered_slots(jsonb_populate_record(null::public.needs,jsonb_build_object('id',n.id))),0))>=people)
    and (not for_me or public.discovery_for_me_v1(n.id))
  ), place_wanted as materialized (
   select b.*,case when range_from is not null then array[range_from,range_to] else case when_mode
    when 'today' then array[today::text,today::text]
    when 'tomorrow' then array[(today+1)::text,(today+1)::text]
    when 'week' then array[today::text,(today+7-extract(isodow from today)::integer)::text]
    when 'next7' then array[today::text,(today+6)::text]
    when 'weekend' then array[(today+greatest(0,6-extract(isodow from today)::integer))::text,
                              (today+7-extract(isodow from today)::integer)::text]
    else null end end as wanted,
    case when scope_mode='ALL' then true when not has_point then false else
      approximate_lat between south and north and
      (west<=east and approximate_lng between west and east or west>east and (approximate_lng>=west or approximate_lng<=east))
    end as in_area
   from place_base b
  ), place_qualified as materialized (
   select w.*,(wanted is null or days[1]<=wanted[2] and days[2]>=wanted[1]) is true as time_ok
   from place_wanted w
  ), facet_raw_counts as materialized (
   select approximate_area,approximate_city,count(*)::bigint as raw_count
   from place_qualified
   where time_ok and execution_location_mode is distinct from 'REMOTE'
   group by approximate_area,approximate_city
  ), facet_raw_representatives as materialized (
   select distinct on(approximate_area,approximate_city)
    approximate_area,approximate_city,published_at,id
   from place_qualified
   where time_ok and execution_location_mode is distinct from 'REMOTE'
   order by approximate_area,approximate_city,published_at desc,id desc
  ), facet_raw as materialized (
   select c.approximate_area,c.approximate_city,c.raw_count,r.published_at,r.id,
    public.p6_discovery_area(c.approximate_area,c.approximate_city,false) as area_text
   from facet_raw_counts c join facet_raw_representatives r using(approximate_area,approximate_city)
  ), facet_keys as materialized (
   -- DISCOVERY-GRAD: a row is a place text (AREA, as before) or, with groupBy CITY, the task's city: approximate_city, and
   -- for a task that names no city the last part of its place text after a comma. The key stays p6_discovery_key(text).
   select public.p6_discovery_key(p.shown) as key,p.shown as text,public.p6_discovery_key(area_text) as area_key,raw_count,id,published_at
   from facet_raw cross join lateral (select case when place_level='CITY' then coalesce(public.p6_discovery_unquote(approximate_city),
     nullif(public.p6_discovery_trim(substring(area_text from '[^,]*$')),''),area_text) else area_text end as shown) p
  ), facet_members as materialized (
   -- One row per place as people find it: texts that differ only by Serbian letters or case are one place (discovery_fold_v1).
   select k.key,k.text,k.raw_count,k.id,k.published_at,public.discovery_fold_v1(k.key) as fold_key from facet_keys k
   where k.area_key not in ('na daljinu','lokacija nije navedena')
    and (prefix_text='' or strpos(public.discovery_fold_v1(k.key),fold_prefix)>0)
  ), facet_representatives as materialized (
   select distinct on(fold_key) fold_key,key,text from facet_members order by fold_key,published_at desc,id desc
  ), facet_counts as materialized (
   select fold_key,sum(raw_count)::bigint as count from facet_members group by fold_key
  ), facets as materialized (
   select r.key,r.text,c.count from facet_counts c join facet_representatives r using(fold_key)
  ), facet_page as materialized (
   select * from facets
   where before_count is null or count<before_count or count=before_count and
    (text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C")>
    (before_text collate pg_catalog."sr-Latn-RS-x-icu",before_key collate pg_catalog."C")
   order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C"
   limit page_limit+1
  ), facet_shown as materialized (
   select * from facet_page
   order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C"
   limit page_limit
  )
  select jsonb_build_object(
   'version','DISCOVERY_V1','mode','PLACES','asOf',now_at,'filterKey',filter_key,
   'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,
    'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
   'items',coalesce((select jsonb_agg(jsonb_build_object('key',key,'text',text,'count',count)
     order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C") from facet_shown),'[]'::jsonb),
   'hasMore',(select count(*)>page_limit from facet_page),
   'nextCursor',case when (select count(*)>page_limit from facet_page) then
    (select jsonb_build_object('count',count,'text',text,'key',key) from facet_shown
     order by count,text collate pg_catalog."sr-Latn-RS-x-icu" desc,key collate pg_catalog."C" desc limit 1)
    else null end,
   'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,
    'everywhere',(select count(*) from place_qualified where time_ok),
    'inArea',case when scope_mode='ALL' then null else
      (select count(*) from place_qualified where time_ok and has_point and in_area) end)
  ) into result;
  if exists(select 1 from jsonb_array_elements(result->'items') x
    where length(x->>'text')>500 or length(x->>'key')>500)
   then raise exception 'P6_PLACE_LABEL_TOO_LONG' using errcode='22023'; end if;
  return result;
 end if;
 with unfiltered as not materialized (
  select n.execution_location_mode,n.mode,n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone
  from public.needs n where n.status in ('PUBLISHED','SELECTION') and n.published_at is not null and n.remaining_search_closed_at is null
   and (request_mode='EXACT_PUBLIC' and n.id=need_id or request_mode in ('PAGE','MAP','PLACES') and n.published_at<=through_at)
 ), base as materialized (
  select n.id,n.revision,n.published_at,n.title,n.category,n.status,n.schedule_kind,n.starts_at,n.ends_at,n.execution_location_mode,
   n.task_country_code,n.task_timezone,n.verified_identity_required,n.approximate_city,n.approximate_area,n.approximate_lat,n.approximate_lng,
   n.required_slots,n.required_skills,n.required_tools,n.required_vehicles,n.required_licenses,n.minimum_experience_years,n.mode,
   n.requester_price_rsd,n.price_basis,n.requester_profile_id,n.response_deadline,
   case when people>1 then public.covered_slots(jsonb_populate_record(null::public.needs,jsonb_build_object('id',n.id))) else null::integer end as covered_now,
   case when when_mode='any' and range_from is null then null::text[] else public.p6_discovery_days(n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone,time_at) end as days,
   case when request_mode='PLACES'
     or query_text<>''
    then public.p6_discovery_area(n.approximate_area,n.approximate_city,n.execution_location_mode='REMOTE')
    else null::text end as area_text,
   case when n.execution_location_mode='REMOTE' or n.approximate_lat is null or n.approximate_lng is null then false else true end as has_point,
   (time_at at time zone coalesce(n.task_timezone,'UTC'))::date as today
  from public.needs n where n.status in ('PUBLISHED','SELECTION') and n.published_at is not null and n.remaining_search_closed_at is null
   and (request_mode='EXACT_PUBLIC' and n.id=need_id or request_mode in ('PAGE','MAP','PLACES') and n.published_at<=through_at)
   and (price='all' or n.mode=price)
   and (min_budget_rsd is null or n.mode='OFFERS' or (n.mode='MY_PRICE' and n.requester_price_rsd>=min_budget_rsd))
   and (location_mode='any' or location_mode='remote' and (n.execution_location_mode='REMOTE' OR private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))
     or location_mode='onsite' and n.execution_location_mode is not null and n.execution_location_mode<>'REMOTE')
 ), place_keys as materialized (
  -- DISCOVERY-GRAD (owner 2026-10-07): a place is the task's whole place text OR its city (approximate_city; for a task that
  -- names no city, the last part of its place text after a comma), both compared through discovery_fold_v1. Decided once per
  -- distinct (area, city) text of the rows base read (never once per task, never a second read of the tasks); a task then only
  -- looks up its key (length-prefixed, so no two texts share one). OFFSET 0 fences: the test would otherwise be pushed below the
  -- GROUP BY (it reads only grouping columns) and the place text repeated per use. A remote task and a task without a place text
  -- never match a place; a task without a point but with a city does. Both columns are NOT NULL (default ''); coalesce only guards.
  select length(p.place_area)::text||':'||p.place_area||p.place_city as place_key from (
    select coalesce(b.approximate_area,'') as place_area,coalesce(b.approximate_city,'') as place_city from base b
    where locality is not null and b.execution_location_mode is distinct from 'REMOTE' group by 1,2 offset 0) p
   cross join lateral (select public.p6_discovery_area(p.place_area,p.place_city,false) as label offset 0) l
  where public.p6_discovery_key(l.label) not in ('na daljinu','lokacija nije navedena')
   and (public.discovery_fold_v1(public.p6_discovery_key(l.label))=fold_place
    or public.discovery_fold_v1(public.p6_discovery_key(coalesce(public.p6_discovery_unquote(p.place_city),
      nullif(public.p6_discovery_trim(substring(l.label from '[^,]*$')),''),l.label)))=fold_place)
 ), shared as materialized (
  select b.*,case when range_from is not null then array[range_from,range_to] else case when_mode
   when 'today' then array[today::text,today::text] when 'tomorrow' then array[(today+1)::text,(today+1)::text]
   when 'week' then array[today::text,(today+7-extract(isodow from today)::integer)::text]
   when 'next7' then array[today::text,(today+6)::text]
   when 'weekend' then array[(today+greatest(0,6-extract(isodow from today)::integer))::text,(today+7-extract(isodow from today)::integer)::text] else null end end as wanted
  from base b where (price='all' or b.mode=price)
   and (min_budget_rsd is null or b.mode='OFFERS' or (b.mode='MY_PRICE' and b.requester_price_rsd>=min_budget_rsd))
   and (location_mode='any' or location_mode='remote' and (b.execution_location_mode='REMOTE' OR private.taxonomy_need_scope_admitted_v2(b.id,'REMOTE'))
     or location_mode='onsite' and b.execution_location_mode is not null and b.execution_location_mode<>'REMOTE')
   and (people=1 or greatest(0,coalesce(nullif(b.required_slots,0),1)-coalesce(b.covered_now,0))>=people)
   -- DISCOVERY-GRAD: the place (its key among place_keys) and the words, found in the title, the place text and the needed
   -- skills, tools and vehicles through discovery_fold_v1, one fold per task (the title is the start of that text).
   and (locality is null or b.execution_location_mode is distinct from 'REMOTE'
     and length(coalesce(b.approximate_area,''))::text||':'||coalesce(b.approximate_area,'')||coalesce(b.approximate_city,'') in (select place_key from place_keys))
   and (query_text='' or strpos(public.discovery_fold_v1(coalesce(b.title,'')||' '||b.area_text||' '||array_to_string(coalesce(b.required_skills,'{}')||coalesce(b.required_tools,'{}')||coalesce(b.required_vehicles,'{}'),' ')),fold_text)>0)
   and (not for_me or public.discovery_for_me_v1(b.id))
 ), qualified as materialized (
  select s.*,(wanted is null or days[1]<=wanted[2] and days[2]>=wanted[1]) is true as time_ok,
   case when scope_mode='ALL' then true when not has_point then false when scope_mode='AREA' then
    approximate_lat between south and north and (west<=east and approximate_lng between west and east or west>east and (approximate_lng>=west or approximate_lng<=east))
    else approximate_lat=point_lat and approximate_lng=point_lng end as in_area
  from shared s
 ), scoped as materialized (
  select q.*,case when scope_mode in ('AREA','POINT_LIST') and not has_point then 1 else 0 end as section
  from qualified q where in_area or not has_point and scope_mode in ('AREA','POINT_LIST')
 ), page as materialized (
  select * from scoped where request_mode in ('PAGE','EXACT_PUBLIC') and time_ok and (before_id is null or section>before_section or section=before_section and (published_at,id)<(before_at,before_id))
  order by section,published_at desc,id desc limit page_limit+1
 ), shown as materialized (select * from page order by section,published_at desc,id desc limit page_limit),
 shown_covered as materialized (
  select s.*,coalesce(s.covered_now,public.covered_slots(jsonb_populate_record(null::public.needs,jsonb_build_object('id',s.id)))) as projected_covered from shown s
 ), projected as (
  select s.section,s.published_at,s.id,jsonb_build_object(
   'id',s.id,'revision',s.revision,'sortAt',to_char(s.published_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedAt',s.published_at,'title',s.title,'category',s.category,'status',s.status,
   'scheduleKind',s.schedule_kind,'startsAt',s.starts_at,'endsAt',s.ends_at,'executionLocationMode',s.execution_location_mode,
    'executionScopes',CASE WHEN s.execution_location_mode='REMOTE' THEN '["REMOTE"]'::jsonb
      WHEN s.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN CASE WHEN private.taxonomy_need_scope_admitted_v2(s.id,'REMOTE') THEN '["ON_SITE","REMOTE"]'::jsonb ELSE '["ON_SITE"]'::jsonb END ELSE '[]'::jsonb END,
   'taskCountryCode',s.task_country_code,'taskTimezone',s.task_timezone,'verifiedIdentityRequired',s.verified_identity_required,
   'approximateCity',nullif(btrim(s.approximate_city),''),'approximateArea',nullif(btrim(s.approximate_area),''),
   'pin',case when not s.has_point then null else jsonb_build_object('lat',s.approximate_lat,'lng',s.approximate_lng,'precision','COARSE_1KM') end,
   'requiredSlots',s.required_slots,'coveredSlots',s.projected_covered,'requiredSkills',to_jsonb(s.required_skills),'requiredTools',to_jsonb(s.required_tools),
   'requiredVehicles',to_jsonb(s.required_vehicles),'requiredLicenses',to_jsonb(s.required_licenses),'minimumExperienceYears',s.minimum_experience_years,
   'priceMode',s.mode,'requesterPriceRsd',s.requester_price_rsd,'priceBasis',s.price_basis,'requesterProfileId',s.requester_profile_id,
   'responseDeadline',s.response_deadline,'acceptsApplications',s.required_slots>s.projected_covered and (s.response_deadline is null or s.response_deadline>now_at),
   'publicTopology',(select g.public_topology from public.need_geography g where g.need_id=s.id),
   'criticalConditions',(select to_jsonb(d.critical_conditions) from public.need_requirement_details d where d.need_id=s.id)) as item from shown_covered s
 ), map_points as materialized (
  select q.id,q.published_at,q.approximate_lat as lat,q.approximate_lng as lng,
   least(grid_cells-1,floor((q.approximate_lng+180)/360*grid_cells)) as gx,
   least(grid_cells-1,floor((q.approximate_lat+90)/180*grid_cells)) as gy
  from qualified q where request_mode='MAP' and time_ok and has_point and in_area
 ), map_representatives as materialized (
  select distinct on(gx,gy) gx,gy,id,lat,lng from map_points order by gx,gy,published_at desc,id desc
 ), map_groups as (
  select gx,gy,count(*) as tasks,count(distinct (lat,lng)) as points,
   min(lng) as left_edge,min(lat) as bottom_edge,max(lng) as right_edge,max(lat) as top_edge
  from map_points group by gx,gy
 ), map_buckets as (
  select g.gx,g.gy,
   case when g.tasks=1 then jsonb_build_object('kind','TASK','key','task:'||m.id,'point',jsonb_build_object('lat',m.lat,'lng',m.lng),'taskId',m.id)
    when g.points=1 then jsonb_build_object('kind','PLACE','key','place:'||m.lat||':'||m.lng,'point',jsonb_build_object('lat',m.lat,'lng',m.lng),'taskCount',g.tasks)
    else jsonb_build_object('kind','CLUSTER','key','cluster:'||grid||':'||g.gx||':'||g.gy,'point',jsonb_build_object('lat',m.lat,'lng',m.lng),
      'taskCount',g.tasks,'distinctPointCount',g.points,'memberBounds',jsonb_build_array(g.left_edge,g.bottom_edge,g.right_edge,g.top_edge)) end as bucket
  from map_groups g join map_representatives m using(gx,gy)
 ), facet_keys as materialized (
  select public.p6_discovery_key(area_text) as key,area_text as text,id,published_at
  from qualified where request_mode='PLACES' and time_ok and execution_location_mode is distinct from 'REMOTE'
 ), facet_members as materialized (
  select * from facet_keys where key not in ('na daljinu','lokacija nije navedena') and (prefix_text='' or strpos(key,prefix_text)>0)
 ), facet_representatives as materialized (
  select distinct on(key) key,text from facet_members order by key,published_at desc,id desc
 ), facet_counts as (select key,count(*) as count from facet_members group by key), facets as (
  select c.key,r.text,c.count from facet_counts c join facet_representatives r using(key)
 ), facet_page as materialized (
  select * from facets where before_count is null or count<before_count or count=before_count and
   (text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C")>(before_text collate pg_catalog."sr-Latn-RS-x-icu",before_key collate pg_catalog."C")
  order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C" limit page_limit+1
 ), facet_shown as (
  select * from facet_page order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C" limit page_limit
 ) select case when request_mode='MAP' then jsonb_build_object(
  'version','DISCOVERY_V1','mode','MAP','asOf',now_at,'filterKey',filter_key,
  'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
  'coverageBounds',scope->'bounds','effectiveGrid',grid,
  'wholeBounds',(select case when count(*)=0 then null else jsonb_build_array(min(approximate_lng),min(approximate_lat),max(approximate_lng),max(approximate_lat)) end from qualified where time_ok and has_point),
  'buckets',coalesce((select jsonb_agg(bucket order by gx,gy) from map_buckets),'[]'::jsonb),
  'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,'mapped',(select count(*) from qualified where time_ok),
   'withoutPoint',(select count(*) from qualified where time_ok and not has_point)))
 when request_mode='PLACES' then jsonb_build_object(
  'version','DISCOVERY_V1','mode','PLACES','asOf',now_at,'filterKey',filter_key,
  'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
  'items',coalesce((select jsonb_agg(jsonb_build_object('key',key,'text',text,'count',count) order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C") from facet_shown),'[]'::jsonb),
  'hasMore',(select count(*)>page_limit from facet_page),
  'nextCursor',case when (select count(*)>page_limit from facet_page) then
   (select jsonb_build_object('count',count,'text',text,'key',key) from facet_shown
    order by count,text collate pg_catalog."sr-Latn-RS-x-icu" desc,key collate pg_catalog."C" desc limit 1) else null end,
  'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,'everywhere',(select count(*) from qualified where time_ok),
   'inArea',case when scope_mode='ALL' then null else (select count(*) from qualified where time_ok and has_point and in_area) end))
 else jsonb_build_object('version','DISCOVERY_V1','mode',request_mode,'asOf',now_at,'filterKey',filter_key,
  'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
  'items',coalesce((select jsonb_agg(item order by section,published_at desc,id desc) from projected),'[]'::jsonb),
  'hasMore',(select count(*)>page_limit from page),
  'nextCursor',case when (select count(*)>page_limit from page) then (select jsonb_build_object('scopeKey',scope_key,'section',section,
   'sortAt',to_char(published_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'id',id) from shown order by section desc,published_at,id limit 1) else null end,
  'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,
   'mapped',case when scope_mode='POINT_MEMBERS' then (select count(*) from scoped where time_ok) else (select count(*) from qualified where time_ok) end,
   'listed',(select count(*) from scoped where time_ok),'inArea',(select count(*) from scoped where time_ok and in_area),
   'withoutPoint',(select count(*) from scoped where time_ok and section=1),
   'undated',(select count(*) from scoped where wanted is not null and days is null)),
  'availability',case when price='all' and min_budget_rsd is null and location_mode='any'
   then jsonb_build_object('hasKnownWorkMode',exists(select 1 from base where execution_location_mode is not null),
   'hasKnownSchedule',case when when_mode='any' and range_from is null
    then exists(select 1 from unfiltered where public.p6_discovery_days(schedule_kind,starts_at,ends_at,task_timezone,time_at) is not null)
    else exists(select 1 from base where days is not null) end,'priceModes',(select coalesce(jsonb_agg(mode order by mode),'[]') from (select distinct mode from base) modes))
   else jsonb_build_object('hasKnownWorkMode',exists(select 1 from unfiltered where execution_location_mode is not null),
   'hasKnownSchedule',exists(select 1 from unfiltered where (case when request_mode in ('MAP','PLACES') and when_mode='any' and range_from is null then null::text[]
     else public.p6_discovery_days(schedule_kind,starts_at,ends_at,task_timezone,time_at) end) is not null),
   'priceModes',(select coalesce(jsonb_agg(mode order by mode),'[]') from (select distinct mode from unfiltered) modes)) end) end into result;
 if request_mode='EXACT_PUBLIC' then return result-array['anchor','filterKey','counts','availability']; end if;
 if request_mode='MAP' and jsonb_array_length(result->'buckets')>256 then raise exception 'P6_MAP_BOUND_FAILED'; end if;
 if request_mode='PLACES' and exists(select 1 from jsonb_array_elements(result->'items') x
   where length(x->>'text')>500 or length(x->>'key')>500) then raise exception 'P6_PLACE_LABEL_TOO_LONG' using errcode='22023'; end if;
 return result;
exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format or numeric_value_out_of_range then
 raise exception 'P6_INVALID_REQUEST' using errcode='22023';
end $function$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai16_typed_catalog_transport.candidate.sql =====
-- Consolidated existing full/conditional catalog reader. No new endpoint/cache.

DO $typed_transport_preimage$ BEGIN
 IF md5(pg_get_functiondef('public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)'::regprocedure)) IS DISTINCT FROM 'd94d20f95eefb79a60316eab28a0bb0d' OR has_function_privilege('anon','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','EXECUTE') OR has_function_privilege('authenticated','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','EXECUTE') THEN RAISE EXCEPTION 'TYPED_TRANSPORT_PREIMAGE_OR_ACL_DRIFT: rpc_taxonomy_fetch_snapshot_if_changed_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_fetch_snapshot_v1(integer)'::regprocedure)) IS DISTINCT FROM '76a9eb7c34fab1c6623cac093bb4ff27' OR has_function_privilege('anon','public.rpc_taxonomy_fetch_snapshot_v1(integer)','EXECUTE') OR has_function_privilege('authenticated','public.rpc_taxonomy_fetch_snapshot_v1(integer)','EXECUTE') THEN RAISE EXCEPTION 'TYPED_TRANSPORT_PREIMAGE_OR_ACL_DRIFT: rpc_taxonomy_fetch_snapshot_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_query_catalog_service(jsonb)'::regprocedure)) IS DISTINCT FROM 'b0de0dc1c8128bd8835ef7150745a7a0' OR has_function_privilege('anon','public.rpc_taxonomy_query_catalog_service(jsonb)','EXECUTE') OR has_function_privilege('authenticated','public.rpc_taxonomy_query_catalog_service(jsonb)','EXECUTE') THEN RAISE EXCEPTION 'TYPED_TRANSPORT_PREIMAGE_OR_ACL_DRIFT: rpc_taxonomy_query_catalog_service'; END IF;
END $typed_transport_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_fetch_snapshot_v1(p_generation integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE
 v_version bigint; v_fingerprint text; v_items jsonb; v_result jsonb;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'TAXONOMY_SNAPSHOT_DENIED' USING errcode='42501'; END IF;
 IF p_generation IS DISTINCT FROM 1 THEN
  RAISE EXCEPTION 'TAXONOMY_SNAPSHOT_INVALID' USING errcode='22023'; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
  RETURN private.taxonomy_catalog_snapshot_v2();
 END IF;
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_version IS NULL OR v_version<1 OR v_fingerprint IS NULL OR v_fingerprint!~'^[0-9a-f]{32}$' THEN
  RAISE EXCEPTION 'TAXONOMY_SNAPSHOT_CATALOG_UNAVAILABLE' USING errcode='55000'; END IF;

 -- Top-down walk from the roots over ESTABLISHED categories. Ancestry is organisation, not permission to perform a
 -- leaf's mode (the same rule the paged catalogue query states): an item is listed when it has its OWN direct
 -- ON_SITE/REMOTE mode row and an ESTABLISHED chain to a root; ancestors need no mode of their own.
 WITH RECURSIVE modes AS (
   SELECT m.category_id, array_agg(DISTINCT m.execution_scope::text ORDER BY m.execution_scope::text) AS scopes
   FROM private.work_taxonomy_category_modes m
   WHERE m.execution_scope IN('ON_SITE','REMOTE')
   GROUP BY m.category_id
 ), tree(id,label,canonical_key,parent_id,path_labels,path_ids) AS (
   SELECT c.id,c.label,c.canonical_key,c.parent_id,ARRAY[c.label]::text[],ARRAY[c.id]::uuid[]
   FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED' AND c.parent_id IS NULL
  UNION ALL
   SELECT c.id,c.label,c.canonical_key,c.parent_id,t.path_labels||c.label,t.path_ids||c.id
   FROM tree t
   JOIN private.work_taxonomy_categories c ON c.parent_id=t.id AND c.state='ESTABLISHED'
   WHERE NOT c.id=ANY(t.path_ids)
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'categoryId',t.id,'label',t.label,'parentId',t.parent_id,
   'aliases',coalesce((SELECT jsonb_agg(a.label ORDER BY a.label COLLATE "C")
      FROM (SELECT DISTINCT al.label FROM private.work_taxonomy_aliases al WHERE al.category_id=t.id) a),'[]'::jsonb),
   'modes',to_jsonb(mo.scopes),
   'path',to_jsonb(t.path_labels),'pathIds',to_jsonb(t.path_ids),
   'isLeaf',NOT EXISTS(SELECT 1 FROM tree ch JOIN modes cm ON cm.category_id=ch.id WHERE ch.parent_id=t.id)
  ) ORDER BY t.canonical_key COLLATE "C",t.id),'[]'::jsonb)
 INTO v_items FROM tree t JOIN modes mo ON mo.category_id=t.id;

 v_result:=jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_SNAPSHOT_V1','generation',1,
  'catalogVersion',v_version,'catalogFingerprint',v_fingerprint,
  'count',jsonb_array_length(v_items),'categories',v_items,
  'classificationAuthority','NONE','capabilityAuthority','NONE','notificationAuthority','NONE');
 IF octet_length(v_result::text)>4194304 THEN
  RAISE EXCEPTION 'TAXONOMY_SNAPSHOT_TOO_LARGE' USING errcode='54000'; END IF;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_taxonomy_fetch_snapshot_if_changed_v1(p_known_content_stamp text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE
  v_version bigint;
  v_stamp text;
  v_snapshot jsonb;
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_DENIED' USING errcode='42501';
  END IF;
  IF p_known_content_stamp IS NOT NULL AND p_known_content_stamp !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_INVALID' USING errcode='22023';
  END IF;
  SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
  IF v_version IS NULL OR v_version < 1 THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_UNAVAILABLE' USING errcode='55000';
  END IF;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
    v_snapshot:=private.taxonomy_catalog_snapshot_v2();
    v_stamp:=v_snapshot->>'catalogFingerprint';
    RETURN jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
      'contentStamp',v_stamp,'notModified',coalesce(p_known_content_stamp=v_stamp,false),
      'snapshot',CASE WHEN p_known_content_stamp=v_stamp THEN NULL ELSE v_snapshot END);
  END IF;
  -- Include every source attribute that influences the V1 snapshot and its
  -- admission metadata; display labels/aliases are intentionally included.
  -- Conservative extra invalidation (e.g. a retired category change) is safe.
  SELECT encode(sha256(convert_to(jsonb_build_object(
    'schema',1,
    'version',v_version,
    'categories',coalesce((SELECT jsonb_agg(jsonb_build_array(c.id,c.canonical_key,c.label,c.parent_id,c.state,c.catalog_version)
       ORDER BY c.id) FROM private.work_taxonomy_categories c),'[]'::jsonb),
    'modes',coalesce((SELECT jsonb_agg(jsonb_build_array(m.category_id,m.execution_scope)
       ORDER BY m.category_id,m.execution_scope COLLATE "C") FROM private.work_taxonomy_category_modes m),'[]'::jsonb),
    'aliases',coalesce((SELECT jsonb_agg(jsonb_build_array(a.category_id,a.locale,a.normalized_key,a.label)
       ORDER BY a.category_id,a.locale COLLATE "C",a.normalized_key COLLATE "C",a.label COLLATE "C")
       FROM private.work_taxonomy_aliases a),'[]'::jsonb)
  )::text,'UTF8')),'hex') INTO v_stamp;

  IF p_known_content_stamp = v_stamp THEN
    RETURN jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
      'contentStamp',v_stamp,'notModified',true,'snapshot',NULL);
  END IF;
  v_snapshot := public.rpc_taxonomy_fetch_snapshot_v1(1);
  IF v_snapshot IS NULL OR v_snapshot->>'catalogVersion' IS DISTINCT FROM v_version::text THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_INCONSISTENT' USING errcode='55000';
  END IF;
  RETURN jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
    'contentStamp',v_stamp,'notModified',false,'snapshot',v_snapshot);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_taxonomy_query_catalog_service(p_query jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE
 v_operation text;v_scope text;v_text text;v_anchor uuid;v_ids uuid[];
 v_limit integer:=32;v_version bigint;v_fingerprint text;v_query_digest text;
 v_cursor jsonb;v_after_rank integer;v_after_key text;v_after_id uuid;
 v_count integer;v_complete integer;v_total bigint;v_more boolean;v_items jsonb;
 v_next_rank integer;v_next_key text;v_next_id uuid;v_next text;v_result jsonb;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'TAXONOMY_QUERY_DENIED' USING errcode='42501'; END IF;
 IF jsonb_typeof(p_query) IS DISTINCT FROM 'object' OR octet_length(p_query::text)>16384
 OR p_query-array['operation','scope','text','categoryId','categoryIds','limit','cursor','catalogVersion','catalogFingerprint']<>'{}'::jsonb
 OR jsonb_typeof(p_query->'operation') IS DISTINCT FROM 'string' THEN
  RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
 -- Typed cutover uses the existing full and conditional readers. Refuse a
 -- legacy lexical/paged fallback against the new typed tree.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
  RAISE EXCEPTION 'TAXONOMY_LEGACY_QUERY_RETIRED' USING errcode='PT409'; END IF;
 v_operation:=p_query->>'operation';v_scope:=coalesce(p_query->>'scope','ALL');
 IF v_operation NOT IN('META','EXACT','SEARCH','ROOTS','CHILDREN','SIBLINGS','ANCESTORS','RESOLVE')
 OR v_scope NOT IN('ALL','REMOTE','ON_SITE')
 OR (p_query?'scope' AND jsonb_typeof(p_query->'scope') IS DISTINCT FROM 'string')
 OR (v_operation='EXACT' AND v_scope<>'ALL') THEN
  RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
 IF p_query?'limit' THEN
  IF jsonb_typeof(p_query->'limit') IS DISTINCT FROM 'number' OR (p_query->>'limit')!~'^[0-9]{1,3}$' THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
  v_limit:=(p_query->>'limit')::integer;
 END IF;
 IF v_limit NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
 IF v_operation IN('SEARCH','EXACT') THEN
  IF jsonb_typeof(p_query->'text') IS DISTINCT FROM 'string' OR char_length(btrim(p_query->>'text')) NOT BETWEEN 1 AND 256
   OR (p_query->>'text')~'[[:cntrl:]]' THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
  v_text:=private.taxonomy_normalize_v1(p_query->>'text');
  IF v_text='' THEN RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
 ELSIF p_query?'text' THEN RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023';
 END IF;
 IF v_operation IN('CHILDREN','SIBLINGS','ANCESTORS') THEN
  IF jsonb_typeof(p_query->'categoryId') IS DISTINCT FROM 'string'
   OR (p_query->>'categoryId')!~'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
  v_anchor:=(p_query->>'categoryId')::uuid;
 ELSIF p_query?'categoryId' THEN RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023';
 END IF;
 IF v_operation='RESOLVE' THEN
  IF jsonb_typeof(p_query->'categoryIds') IS DISTINCT FROM 'array' OR jsonb_array_length(p_query->'categoryIds') NOT BETWEEN 1 AND 100 THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_query->'categoryIds') x(value)
   WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR (x.value#>>'{}')!~'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
  SELECT array_agg(DISTINCT x.value::uuid ORDER BY x.value::uuid) INTO v_ids FROM jsonb_array_elements_text(p_query->'categoryIds') x(value);
  IF cardinality(v_ids)<>jsonb_array_length(p_query->'categoryIds') THEN RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
 ELSIF p_query?'categoryIds' THEN RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023';
 END IF;

 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_version IS NULL OR v_version<1 OR v_fingerprint IS NULL OR v_fingerprint!~'^[0-9a-f]{32}$' THEN
  RAISE EXCEPTION 'TAXONOMY_QUERY_CATALOG_UNAVAILABLE' USING errcode='55000'; END IF;
 -- The same canonical snapshot pair used by signed reviews. A new request may
 -- establish the snapshot; every supplied pair and cursor must match it exactly.
 IF p_query?'catalogVersion' OR p_query?'catalogFingerprint' THEN
  IF jsonb_typeof(p_query->'catalogVersion') IS DISTINCT FROM 'number'
   OR (p_query->>'catalogVersion')!~'^[1-9][0-9]{0,17}$'
   OR jsonb_typeof(p_query->'catalogFingerprint') IS DISTINCT FROM 'string'
   OR (p_query->>'catalogFingerprint')!~'^[0-9a-f]{32}$' THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_INVALID' USING errcode='22023'; END IF;
  IF (p_query->>'catalogVersion')::bigint<>v_version OR p_query->>'catalogFingerprint'<>v_fingerprint THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_STALE_CATALOG' USING errcode='PT409'; END IF;
 END IF;
 v_query_digest:=md5(jsonb_build_object('operation',v_operation,'scope',v_scope,'text',v_text,'categoryId',v_anchor,'categoryIds',v_ids)::text);
 IF p_query->>'cursor' IS NOT NULL THEN
  IF jsonb_typeof(p_query->'cursor') IS DISTINCT FROM 'string' OR char_length(p_query->>'cursor') NOT BETWEEN 1 AND 2048 OR v_operation='META' THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_CURSOR_INVALID' USING errcode='22023'; END IF;
  BEGIN v_cursor:=convert_from(decode(p_query->>'cursor','base64'),'UTF8')::jsonb;
  EXCEPTION WHEN OTHERS THEN RAISE EXCEPTION 'TAXONOMY_QUERY_CURSOR_INVALID' USING errcode='22023'; END;
  IF jsonb_typeof(v_cursor) IS DISTINCT FROM 'object' OR NOT(v_cursor?&array['schema','query','version','fingerprint','rank','key','id'])
   OR v_cursor-array['schema','query','version','fingerprint','rank','key','id']<>'{}'::jsonb
   OR v_cursor->>'schema' IS DISTINCT FROM '1' OR v_cursor->>'query' IS DISTINCT FROM v_query_digest
   OR jsonb_typeof(v_cursor->'version') IS DISTINCT FROM 'number' OR (v_cursor->>'version')!~'^[1-9][0-9]{0,17}$'
   OR jsonb_typeof(v_cursor->'fingerprint') IS DISTINCT FROM 'string' OR (v_cursor->>'fingerprint')!~'^[0-9a-f]{32}$'
   OR jsonb_typeof(v_cursor->'rank') IS DISTINCT FROM 'number' OR (v_cursor->>'rank')!~'^[0-9]{1,9}$'
   OR jsonb_typeof(v_cursor->'key') IS DISTINCT FROM 'string' OR char_length(v_cursor->>'key') NOT BETWEEN 1 AND 160
   OR jsonb_typeof(v_cursor->'id') IS DISTINCT FROM 'string' OR (v_cursor->>'id')!~'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_CURSOR_INVALID' USING errcode='22023'; END IF;
  IF (v_cursor->>'version')::bigint<>v_version OR v_cursor->>'fingerprint'<>v_fingerprint THEN
   RAISE EXCEPTION 'TAXONOMY_QUERY_STALE_CATALOG' USING errcode='PT409'; END IF;
  v_after_rank:=(v_cursor->>'rank')::integer;v_after_key:=v_cursor->>'key';v_after_id:=(v_cursor->>'id')::uuid;
 END IF;
 IF v_anchor IS NOT NULL AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
  WHERE c.id=v_anchor AND c.state='ESTABLISHED') THEN
  RAISE EXCEPTION 'TAXONOMY_QUERY_ANCHOR_NOT_FOUND' USING errcode='P0002'; END IF;

 IF v_operation='META' THEN
  SELECT count(*) INTO v_total FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED'
   AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id
    AND m.execution_scope IN('ON_SITE','REMOTE') AND (v_scope='ALL' OR m.execution_scope=v_scope));
  v_items:='[]'::jsonb;v_count:=0;
 ELSE
  WITH RECURSIVE ancestry(id,parent_id,visited,distance) AS (
   SELECT c.id,c.parent_id,ARRAY[c.id],0 FROM private.work_taxonomy_categories c WHERE c.id=v_anchor AND c.state='ESTABLISHED'
   UNION ALL SELECT c.id,c.parent_id,a.visited||c.id,a.distance+1 FROM ancestry a
    JOIN private.work_taxonomy_categories c ON c.id=a.parent_id AND c.state='ESTABLISHED' WHERE NOT c.id=ANY(a.visited)
  ), candidates AS (
   SELECT c.id,c.label,c.canonical_key,c.parent_id,
    CASE WHEN v_operation='ANCESTORS' THEN (SELECT a.distance FROM ancestry a WHERE a.id=c.id)
     WHEN v_operation='SEARCH' THEN CASE
      WHEN private.taxonomy_normalize_v1(c.label)=v_text OR c.canonical_key=v_text THEN 0
      WHEN EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND a.normalized_key=v_text) THEN 1
      WHEN starts_with(private.taxonomy_normalize_v1(c.label),v_text) THEN 2
      WHEN EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND starts_with(a.normalized_key,v_text)) THEN 3
      ELSE 4 END ELSE 0 END sort_rank
   FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED' AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
    WHERE m.category_id=c.id AND m.execution_scope IN('ON_SITE','REMOTE') AND (v_scope='ALL' OR m.execution_scope=v_scope))
   AND CASE v_operation
    WHEN 'ROOTS' THEN c.parent_id IS NULL
    WHEN 'CHILDREN' THEN c.parent_id=v_anchor
    WHEN 'SIBLINGS' THEN c.id<>v_anchor AND c.parent_id IS NOT DISTINCT FROM (SELECT parent_id FROM private.work_taxonomy_categories WHERE id=v_anchor)
    WHEN 'ANCESTORS' THEN c.id<>v_anchor AND EXISTS(SELECT 1 FROM ancestry a WHERE a.id=c.id)
    WHEN 'RESOLVE' THEN c.id=ANY(v_ids)
    WHEN 'EXACT' THEN private.taxonomy_normalize_v1(c.label)=v_text OR c.canonical_key=v_text
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND a.normalized_key=v_text)
    WHEN 'SEARCH' THEN strpos(private.taxonomy_normalize_v1(c.label),v_text)>0 OR strpos(c.canonical_key,v_text)>0
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND strpos(a.normalized_key,v_text)>0)
    ELSE false END
  ), selected AS (
   SELECT * FROM candidates c WHERE v_after_id IS NULL OR
    (c.sort_rank,c.canonical_key COLLATE "C",c.id)>(v_after_rank,v_after_key COLLATE "C",v_after_id)
   ORDER BY c.sort_rank,c.canonical_key COLLATE "C",c.id LIMIT(v_limit+1)
  ), page AS (
   SELECT * FROM selected ORDER BY sort_rank,canonical_key COLLATE "C",id LIMIT v_limit
  ), walk(origin_id,parent_id,labels,path_ids,visited) AS (
   SELECT p.id,p.parent_id,ARRAY[p.label],ARRAY[p.id],ARRAY[p.id] FROM page p
   UNION ALL SELECT w.origin_id,c.parent_id,ARRAY[c.label]||w.labels,ARRAY[c.id]||w.path_ids,w.visited||c.id
    FROM walk w JOIN private.work_taxonomy_categories c ON c.id=w.parent_id AND c.state='ESTABLISHED'
    WHERE NOT c.id=ANY(w.visited)
  ), paths AS (
   -- Ancestry is organization, not permission to perform the leaf's mode.
   -- The selected service still requires its own direct category_modes row.
   SELECT w.* FROM walk w WHERE w.parent_id IS NULL
  )
  SELECT (SELECT count(*) FROM page),(SELECT count(*) FROM paths),(SELECT count(*)>v_limit FROM selected),
   (SELECT sort_rank FROM page ORDER BY sort_rank DESC,canonical_key COLLATE "C" DESC,id DESC LIMIT 1),
   (SELECT canonical_key FROM page ORDER BY sort_rank DESC,canonical_key COLLATE "C" DESC,id DESC LIMIT 1),
   (SELECT id FROM page ORDER BY sort_rank DESC,canonical_key COLLATE "C" DESC,id DESC LIMIT 1),
   (SELECT coalesce(jsonb_agg(jsonb_build_object('categoryId',p.id,'label',p.label,'parentId',p.parent_id,
    'aliases',coalesce((SELECT jsonb_agg(a.label ORDER BY a.label COLLATE "C") FROM
     (SELECT DISTINCT a.label FROM private.work_taxonomy_aliases a WHERE a.category_id=p.id) a),'[]'::jsonb),
    'modes',(SELECT jsonb_agg(m.execution_scope ORDER BY m.execution_scope) FROM private.work_taxonomy_category_modes m
     WHERE m.category_id=p.id AND m.execution_scope IN('ON_SITE','REMOTE')),
    'path',path.labels,'pathIds',path.path_ids,'isLeaf',NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
     WHERE child.parent_id=p.id AND child.state='ESTABLISHED' AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes cm
      WHERE cm.category_id=child.id AND cm.execution_scope IN('ON_SITE','REMOTE') AND (v_scope='ALL' OR cm.execution_scope=v_scope))))
    ORDER BY p.sort_rank,p.canonical_key COLLATE "C",p.id),'[]'::jsonb) FROM page p JOIN paths path ON path.origin_id=p.id)
   INTO v_count,v_complete,v_more,v_next_rank,v_next_key,v_next_id,v_items;
  IF v_count<>v_complete THEN RAISE EXCEPTION 'TAXONOMY_QUERY_PARENT_OR_MODE_INTEGRITY' USING errcode='55000'; END IF;
  IF v_more THEN
   v_next:=replace(encode(convert_to(jsonb_build_object('schema',1,'query',v_query_digest,'version',v_version,
    'fingerprint',v_fingerprint,'rank',v_next_rank,'key',v_next_key,'id',v_next_id)::text,'UTF8'),'base64'),E'\n','');
  END IF;
 END IF;
 v_result:=jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_QUERY_V1','action','CATALOG_QUERY',
  'operation',v_operation,'scope',v_scope,'catalogVersion',v_version,'catalogFingerprint',v_fingerprint,
  'items',v_items,'count',v_count,'nextCursor',v_next,
  'classificationAuthority','NONE','capabilityAuthority','NONE','notificationAuthority','NONE',
  'requiresRequesterReview',true,'requiresWorkerConfirmation',true);
 IF v_operation='META' THEN v_result:=v_result||jsonb_build_object('totalCategories',v_total); END IF;
 -- A transport resource failure is explicit, never a partial empty catalogue.
 IF octet_length(v_result::text)>1048576 THEN RAISE EXCEPTION 'TAXONOMY_QUERY_PAGE_TOO_LARGE' USING errcode='54000'; END IF;
 RETURN v_result;
END $function$;
GRANT EXECUTE ON FUNCTION private.taxonomy_catalog_snapshot_v2() TO service_role;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai16_typed_prepared_input.candidate.sql =====
-- Typed immutable provider-input preparation, same existing reservation owner.
-- Source-only until paired Edge parser, completion and review cutover.

DO $typed_prepared_preimage$ BEGIN
 IF md5(pg_get_functiondef('public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure)) IS DISTINCT FROM '8ccfaf9ec7018acd42c5d0b25384d407'
 OR has_function_privilege('anon','public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'TYPED_PREPARED_PREIMAGE_OR_ACL_DRIFT'; END IF;
END $typed_prepared_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_ai_prepare_input_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE owned jsonb;command jsonb;request jsonb;item jsonb;part jsonb;reserved jsonb;material jsonb;digest text;
 reservation_id uuid;input_prepared_at timestamptz;input_text text;hash text;has_inline boolean;has_cached boolean;typed_catalog boolean;typed_schema boolean;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501';END IF;
 IF p_attempt_id IS NULL OR jsonb_typeof(p_input) IS DISTINCT FROM 'object'
  OR p_input-array['schemaVersion','model','userText','providerRequest','catalog','runtime']<>'{}'::jsonb
  OR NOT(p_input?&ARRAY['schemaVersion','model','userText','providerRequest','catalog','runtime'])
  OR p_input->>'schemaVersion' IS DISTINCT FROM 'R06_TEXT_INPUT_V1'
  OR p_input->>'model' IS DISTINCT FROM 'gemini-3.8-flash'
  OR jsonb_typeof(p_input->'userText') IS DISTINCT FROM 'string' OR char_length(btrim(p_input->>'userText')) NOT BETWEEN 1 AND 4000
  OR jsonb_typeof(p_input->'runtime') IS DISTINCT FROM 'object'
  OR jsonb_typeof(p_input#>'{runtime,sourceContext}') IS DISTINCT FROM 'object' OR octet_length(p_input::text)>262144
 THEN RAISE EXCEPTION 'R06_INPUT_INVALID' USING errcode='22023';END IF;
 request:=p_input->'providerRequest';
 has_inline:=false;has_cached:=false;
 IF jsonb_typeof(request)='object' THEN
  has_inline:=request-array['systemInstruction','contents','generationConfig']='{}'::jsonb
   AND request?&ARRAY['systemInstruction','contents','generationConfig']
   AND jsonb_typeof(request->'systemInstruction')='object'
   AND (request->'systemInstruction')-'parts'='{}'::jsonb
   AND jsonb_typeof(request#>'{systemInstruction,parts}')='array';
  has_cached:=request-array['cachedContent','contents','generationConfig']='{}'::jsonb
   AND request?&ARRAY['cachedContent','contents','generationConfig']
   AND jsonb_typeof(request->'cachedContent')='string'
   AND request->>'cachedContent'~'^cachedContents/[A-Za-z0-9_-]{1,200}$';
 END IF;
 IF jsonb_typeof(request) IS DISTINCT FROM 'object' OR NOT(has_inline OR has_cached)
  OR (has_cached AND jsonb_typeof(p_input->'catalog') IS DISTINCT FROM 'object')
  OR jsonb_typeof(request->'contents') IS DISTINCT FROM 'array' OR jsonb_array_length(request->'contents') NOT BETWEEN 1 AND 102
  OR jsonb_typeof(request->'generationConfig') IS DISTINCT FROM 'object'
  OR (request->'generationConfig')-ARRAY['temperature','maxOutputTokens','responseMimeType','responseSchema','thinkingConfig']<>'{}'::jsonb
  OR jsonb_typeof(request#>'{generationConfig,temperature}') IS DISTINCT FROM 'number'
  OR NOT((request#>>'{generationConfig,temperature}')::numeric BETWEEN 0 AND 1)
  OR request#>>'{generationConfig,responseMimeType}' IS DISTINCT FROM 'application/json'
  OR request#>'{generationConfig,maxOutputTokens}' IS DISTINCT FROM '2048'::jsonb
  OR request#>'{generationConfig,thinkingConfig}' IS DISTINCT FROM '{"thinkingBudget":0}'::jsonb
  OR jsonb_typeof(request#>'{generationConfig,responseSchema}') IS DISTINCT FROM 'object'
 THEN RAISE EXCEPTION 'R06_TEXT_REQUEST_INVALID' USING errcode='22023';END IF;
 -- Inline instructions are validated part-by-part. A cache reference is accepted
 -- only as a server-generated immutable Google resource name bound to this snapshot.
 IF has_inline THEN
  FOR part IN SELECT value FROM jsonb_array_elements(request#>'{systemInstruction,parts}') LOOP
   IF jsonb_typeof(part) IS DISTINCT FROM 'object' OR part-'text'<>'{}'::jsonb OR jsonb_typeof(part->'text') IS DISTINCT FROM 'string'
   THEN RAISE EXCEPTION 'R06_TEXT_ONLY_INPUT' USING errcode='22023';END IF;
  END LOOP;
 END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(request->'contents') LOOP
  IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR item-array['role','parts']<>'{}'::jsonb
   OR NOT(item?&ARRAY['role','parts']) OR jsonb_typeof(item->'role') IS DISTINCT FROM 'string'
   OR item->>'role' NOT IN('user','model') OR jsonb_typeof(item->'parts') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'R06_TEXT_REQUEST_INVALID' USING errcode='22023';END IF;
  FOR part IN SELECT value FROM jsonb_array_elements(item->'parts') LOOP
   IF jsonb_typeof(part) IS DISTINCT FROM 'object' OR part-'text'<>'{}'::jsonb OR jsonb_typeof(part->'text') IS DISTINCT FROM 'string'
   THEN RAISE EXCEPTION 'R06_TEXT_ONLY_INPUT' USING errcode='22023';END IF;
  END LOOP;
 END LOOP;
 -- The final provider message is the claimed text itself, not a different
 -- request supplied alongside the correct hash. Location/media use other paths.
 item:=request->'contents'->-1;
 IF item->>'role' IS DISTINCT FROM 'user' OR jsonb_array_length(item->'parts')<>1
  OR item#>>'{parts,0,text}' IS DISTINCT FROM p_input->>'userText'
 THEN RAISE EXCEPTION 'R06_INPUT_REQUEST_MISMATCH' USING errcode='22023';END IF;
 -- Bind the parser protocol to the frozen provider schema as well as the
 -- exact catalog. Recovery must not reinterpret a stored V1 reply as V2.
 typed_catalog:=p_input#>>'{catalog,schema}' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 typed_schema:=coalesce(jsonb_typeof(request#>'{generationConfig,responseSchema,properties,taxonomyDecisions,items,properties,path}')='object',false);
 IF typed_catalog IS DISTINCT FROM typed_schema THEN
  RAISE EXCEPTION 'R06_CATALOG_INPUT_PROTOCOL_MISMATCH' USING errcode='22023';END IF;
 IF typed_catalog THEN
  IF (p_input->'catalog')-ARRAY['schema','snapshot','catalogFingerprint']<>'{}'::jsonb
   OR NOT((p_input->'catalog')?&ARRAY['schema','snapshot','catalogFingerprint'])
   OR jsonb_typeof(p_input#>'{catalog,snapshot}') IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_input#>'{catalog,snapshot,nodes}') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_input#>'{catalog,snapshot,version}') IS DISTINCT FROM 'number'
   OR jsonb_typeof(p_input#>'{catalog,catalogFingerprint}') IS DISTINCT FROM 'string'
   OR (p_input#>>'{catalog,catalogFingerprint}')!~'^[0-9a-f]{64}$'
   OR p_input#>'{runtime,singlePassActive}' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'R06_CATALOG_INPUT_INVALID' USING errcode='22023';END IF;
 ELSIF p_input->'catalog'<>'null'::jsonb AND (jsonb_typeof(p_input->'catalog') IS DISTINCT FROM 'object'
  OR (p_input->'catalog')-ARRAY['catalogVersion','catalogFingerprint','categories']<>'{}'::jsonb
  OR NOT(p_input->'catalog'?&ARRAY['catalogVersion','catalogFingerprint','categories'])
  OR jsonb_typeof(p_input#>'{catalog,catalogVersion}') IS DISTINCT FROM 'number'
  OR (p_input#>>'{catalog,catalogVersion}')!~'^[1-9][0-9]*$'
  OR jsonb_typeof(p_input#>'{catalog,catalogFingerprint}') IS DISTINCT FROM 'string'
  OR (p_input#>>'{catalog,catalogFingerprint}')!~'^[0-9a-f]{32}$'
  OR jsonb_typeof(p_input#>'{catalog,categories}') IS DISTINCT FROM 'array')
 THEN RAISE EXCEPTION 'R06_CATALOG_INPUT_INVALID' USING errcode='22023';END IF;
 owned:=private.r06_prepared_input_owner_v1(p_account_id,p_conversation_id,p_client_request_id,p_purpose);command:=owned->'command';
 IF owned->>'state'<>'READY' OR command->>'attempt_id' IS DISTINCT FROM p_attempt_id::text
 THEN RAISE EXCEPTION 'R06_INPUT_NOT_PREPARABLE' USING errcode='55000';END IF;
 -- Reading current ownership here must not silently bind an older Edge-built
 -- request to a newer context. Both initial preparation and replay keep the
 -- exact context used by that request; retries reconstruct it from the snapshot.
 IF p_input#>'{runtime,sourceContext}' IS DISTINCT FROM owned->'context'
 THEN RAISE EXCEPTION 'R06_INPUT_SOURCE_MISMATCH' USING errcode='55000';END IF;
 input_text:=p_input->>'userText';
 hash:=CASE WHEN p_purpose='NEED_SERVICE' THEN private.ai_location_request_hash(p_conversation_id,input_text,null)
  ELSE encode(extensions.digest(input_text,'sha256'),'hex') END;
 IF hash IS DISTINCT FROM (CASE WHEN p_purpose='NEED_SERVICE' THEN command->>'request_hash' ELSE command->>'body_hash' END)
 THEN RAISE EXCEPTION 'R06_INPUT_REQUEST_MISMATCH' USING errcode='22023';END IF;
 IF command->'prepared_input'<>'null'::jsonb THEN
  IF command#>'{prepared_input,input}' IS DISTINCT FROM p_input
   OR command#>>'{prepared_input,attemptId}' IS DISTINCT FROM p_attempt_id::text
   OR command#>>'{prepared_input,sourceIdentity}' IS DISTINCT FROM owned->>'sourceIdentity'
  THEN RAISE EXCEPTION 'R06_INPUT_IMMUTABLE' USING errcode='55000';END IF;
  IF NOT EXISTS(SELECT 1 FROM private.ai_test_reservations_v5 WHERE id=(command->>'prepared_reservation_id')::uuid
   AND operation_id=p_client_request_id AND account_id=p_account_id AND kind='LLM' AND max_cost_microusd=250000 AND settled_microusd IS NULL)
  THEN RETURN jsonb_build_object('state','READ_ONLY');END IF;
  IF (command->>'lease_expires_at')::timestamptz<=clock_timestamp()
  THEN RAISE EXCEPTION 'R06_INPUT_LEASE_EXPIRED' USING errcode='55000';END IF;
  RETURN jsonb_build_object('state','PREPARED','replay',true,'inputSha256',command->>'prepared_input_sha256');
 END IF;
 IF command->>'prepared_at' IS NOT NULL THEN RAISE EXCEPTION 'R06_INPUT_ERASED' USING errcode='55000';END IF;
 -- New admission must bind the exact server snapshot. Existing immutable
 -- replay above deliberately stays valid after a later catalog change.
 IF typed_catalog AND p_input->'catalog' IS DISTINCT FROM private.taxonomy_catalog_snapshot_v2()
 THEN RAISE EXCEPTION 'R06_CATALOG_INPUT_STALE' USING errcode='PT409';END IF;
 IF (p_purpose='NEED_SERVICE' AND EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE account_id=p_account_id AND client_request_id=p_client_request_id))
  OR (p_purpose='WORKER_CAPABILITY' AND EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE account_id=p_account_id AND client_request_id=p_client_request_id))
 THEN RAISE EXCEPTION 'R06_INPUT_OPERATION_CONFLICT' USING errcode='55000';END IF;
 -- Reserve and persist together. Never adopt/reset an older ambiguous reservation.
 reserved:=public.rpc_ai_test_budget_reserve_service(p_account_id,p_client_request_id,'LLM',250000);
 IF reserved->'admitted' IS DISTINCT FROM 'true'::jsonb OR reserved->'replay' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'R06_INPUT_BUDGET_NOT_ADMITTED' USING errcode='55000';END IF;
 IF (command->>'lease_expires_at')::timestamptz<=clock_timestamp()
 THEN RAISE EXCEPTION 'R06_INPUT_LEASE_EXPIRED' USING errcode='55000';END IF;
 reservation_id:=(reserved->>'reservationId')::uuid;input_prepared_at:=clock_timestamp();
 material:=jsonb_build_object('schemaVersion','R06_PREPARED_TEXT_V1','purpose',p_purpose,
  'accountId',p_account_id,'conversationId',p_conversation_id,'clientRequestId',p_client_request_id,
  'turnId',command->>'turn_id','attemptId',p_attempt_id,'sourceIdentity',owned->>'sourceIdentity',
  'sourceContext',owned->'context','input',p_input,'reservationId',reservation_id,
  'instructionSha256',CASE WHEN has_inline THEN encode(extensions.digest((request->'systemInstruction')::text,'sha256'),'hex') ELSE encode(extensions.digest((request->>'cachedContent'),'sha256'),'hex') END,
  'schemaSha256',encode(extensions.digest((request#>'{generationConfig,responseSchema}')::text,'sha256'),'hex'),
  'catalogSha256',encode(extensions.digest((p_input->'catalog')::text,'sha256'),'hex'));
 IF octet_length(material::text)>524288 THEN RAISE EXCEPTION 'R06_PREPARED_INPUT_TOO_LARGE' USING errcode='22001';END IF;
 digest:=encode(extensions.digest(material::text,'sha256'),'hex');
 IF p_purpose='NEED_SERVICE' THEN
  UPDATE private.ai_need_turn_commands SET prepared_input=material,prepared_input_sha256=digest,
   prepared_at=input_prepared_at,prepared_reservation_id=reservation_id
   WHERE account_id=p_account_id AND client_request_id=p_client_request_id;
 ELSE
  UPDATE private.worker_ai_turns SET prepared_input=material,prepared_input_sha256=digest,
   prepared_at=input_prepared_at,prepared_reservation_id=reservation_id
   WHERE account_id=p_account_id AND client_request_id=p_client_request_id;
 END IF;
 RETURN jsonb_build_object('state','PREPARED','replay',false,'inputSha256',digest);
END $function$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai16_typed_turn_completion.candidate.sql =====
-- Existing turn completion and hint storage, typed catalog cutover.
-- Only one capture writer and first-plan receipt. No new table or RPC.

DO $typed_completion_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'::regprocedure)) IS DISTINCT FROM '0e88345092d21b62c1c140bdaae2e00d' THEN RAISE EXCEPTION 'TYPED_COMPLETION_PREIMAGE_DRIFT: taxonomy_first_plan_complete_receipt_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'::regprocedure)) IS DISTINCT FROM 'c363facdb26d33ae872e25e6a79e4306' THEN RAISE EXCEPTION 'TYPED_COMPLETION_PREIMAGE_DRIFT: rpc_taxonomy_capture_gemini_turn_hints_service'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)'::regprocedure)) IS DISTINCT FROM '547d43c7108780d54f3d2d9d90dd12e4' THEN RAISE EXCEPTION 'TYPED_COMPLETION_PREIMAGE_DRIFT: taxonomy_resolved_turn_proposals_v1'; END IF;
END $typed_completion_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_source text;v_digest text;v_existing private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_row jsonb;v_count integer;v_seen text[]:=ARRAY[]::text[];v_normalized text;v_typed boolean;
BEGIN
 PERFORM private.closure_assert_open(p_account_id);
 -- Definer privileges alone are not authorization; require the actual JWT role.
 IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_DENIED' USING errcode='42501';
 END IF;
 IF p_account_id IS NULL OR p_conversation_id IS NULL OR
    p_client_request_id IS NULL OR p_turn_id IS NULL OR p_attempt_id IS NULL OR
    p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE') OR
    coalesce(p_catalog_version,0) < 1 OR
    jsonb_typeof(p_proposals) IS DISTINCT FROM 'array' OR
    pg_column_size(p_proposals)>18000 THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 v_count:=jsonb_array_length(p_proposals);
 v_typed:=p_proposals#>>'{0,schema}' IS NOT DISTINCT FROM 'CATALOG_PROPOSAL_V2';
 IF (p_purpose='WORKER_CAPABILITY' AND v_count NOT BETWEEN 1 AND 24)
    OR (p_purpose='NEED_SERVICE' AND v_count NOT BETWEEN 1 AND (CASE WHEN v_typed THEN 2 ELSE 6 END)) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 FOR v_row IN SELECT value FROM jsonb_array_elements(p_proposals) LOOP
   IF v_typed THEN
    -- Only a bounded untrusted hint here. Full structural validation belongs
    -- to the existing owned completion and final signed Save, not a second resolver.
    IF jsonb_typeof(v_row) IS DISTINCT FROM 'object'
     OR v_row->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
     OR v_row->'version' IS DISTINCT FROM to_jsonb(p_catalog_version)
     OR jsonb_typeof(v_row->'catalogFingerprint') IS DISTINCT FROM 'string'
     OR (v_row->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
     OR jsonb_typeof(v_row->'service') IS DISTINCT FROM 'string'
     OR char_length(v_row->>'service') NOT BETWEEN 3 AND 120
     OR v_row->>'service'<>btrim(v_row->>'service')
     OR v_row->>'mode' IS NULL OR v_row->>'mode' NOT IN ('ON_SITE','REMOTE')
     OR (v_row?'handoff' AND (v_row->>'mode'<>'REMOTE' OR private.taxonomy_handoff_valid_v1(v_row->'handoff') IS NOT TRUE))
    THEN RAISE EXCEPTION 'TAXONOMY_CAPTURE_PLAN_INVALID' USING errcode='22023'; END IF;
   ELSIF jsonb_typeof(v_row)<>'object'
      OR NOT (v_row ?& array['service','mode','action','categoryId','parentId','proposedPath','reason','catalogVersion'])
      OR (v_row-array['service','mode','action','categoryId','parentId','proposedPath','reason','catalogVersion','handoff'])<>'{}'::jsonb
      OR (v_row?'handoff' AND (v_row->>'mode'<>'REMOTE'
          OR NOT private.taxonomy_handoff_valid_v1(v_row->'handoff')))
      OR jsonb_typeof(v_row->'service') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'reason') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'mode') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'action') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'categoryId') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'parentId') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'catalogVersion') IS DISTINCT FROM 'number'
      OR char_length(btrim(v_row->>'service')) NOT BETWEEN 3 AND 120
      OR char_length(btrim(v_row->>'reason')) NOT BETWEEN 10 AND 1000
      OR v_row->>'mode' NOT IN ('REMOTE','ON_SITE')
      OR v_row->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
      OR (v_row->>'catalogVersion')::bigint IS DISTINCT FROM p_catalog_version
      OR jsonb_typeof(v_row->'proposedPath')<>'array'
      OR (v_row->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND
          (v_row->>'categoryId' IS NULL OR v_row->>'categoryId'=''
           OR v_row->>'parentId'<>'' OR jsonb_array_length(v_row->'proposedPath')<>0))
      OR (v_row->>'action'='CREATE_CHILD' AND
          (v_row->>'categoryId'<>'' OR v_row->>'parentId' IS NULL
           OR v_row->>'parentId'='' OR jsonb_array_length(v_row->'proposedPath')<1))
      OR (v_row->>'action'='CREATE_NEW_BRANCH' AND
          (v_row->>'categoryId'<>'' OR v_row->>'parentId'<>''
           OR jsonb_array_length(v_row->'proposedPath')<1))
   THEN RAISE EXCEPTION 'TAXONOMY_CAPTURE_PLAN_INVALID' USING errcode='22023'; END IF;
   -- Identity duplicates cannot be used to smuggle another mode/service.
   -- The canonical normalizer collapses Serbian Cyrillic/Latin variants.
   v_normalized:=private.taxonomy_normalize_v1(v_row->>'service');
   IF p_purpose='WORKER_CAPABILITY' OR v_typed THEN v_normalized:=v_normalized||'|'||(v_row->>'mode'); END IF;
   IF v_normalized IS NULL OR char_length(v_normalized)<3 OR v_normalized=ANY(v_seen) THEN
     RAISE EXCEPTION 'TAXONOMY_CAPTURE_DUPLICATE_OR_INVALID_SERVICE' USING errcode='22023';
   END IF;
   v_seen:=array_append(v_seen,v_normalized);
 END LOOP;

 -- Only a DURABLY COMPLETED turn with the exact owner/attempt identity
 -- can produce a hint. A claimed/failed/cancelled or forged turn cannot.
 IF p_purpose='WORKER_CAPABILITY' THEN
   -- Completion takes this same lock before revision + 1. Hold it until the
   -- hint is inserted so a later completion cannot lend its source hash to
   -- an older succeeded turn.
   PERFORM 1 FROM private.worker_ai_sessions
    WHERE account_id=p_account_id AND conversation_id=p_conversation_id FOR UPDATE;
   SELECT encode(extensions.digest(
     convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
   INTO v_source
   FROM private.worker_ai_turns t
   JOIN private.worker_ai_sessions s
     ON s.account_id=t.account_id AND s.conversation_id=t.conversation_id
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
     AND t.client_request_id=p_client_request_id
     AND t.turn_id=p_turn_id AND t.attempt_id=p_attempt_id
     AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL
     AND t.completion_hash ~ '^[0-9a-f]{64}$'
     AND t.source_revision+1=s.revision;
 ELSE
   -- Need completion serializes on the owned conversation. Its durable
   -- receipt names the assistant message produced by that exact completion.
   -- Refuse a late capture after another turn/message, or during a new turn.
   PERFORM 1 FROM public.ai_conversations
    WHERE id=p_conversation_id AND account_id=p_account_id FOR UPDATE;
   SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
   INTO v_source
   FROM private.ai_need_turn_commands t
   JOIN public.ai_conversations c ON c.id=t.conversation_id
   JOIN public.ai_messages message ON message.conversation_id=c.id
     AND message.account_id=p_account_id AND message.role='ASSISTANT'
     AND message.id::text=t.receipt->>'assistantMessageId'
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
     AND t.client_request_id=p_client_request_id
     AND t.turn_id=p_turn_id AND t.attempt_id=p_attempt_id
     AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL AND c.account_id=p_account_id
     AND c.purpose='NEED_INTAKE'
     AND t.receipt->'authoritative'='true'::jsonb
     AND t.receipt->>'schemaVersion'='NEED_FACT_V2'
     AND NOT EXISTS(SELECT 1 FROM public.ai_messages newer
       WHERE newer.conversation_id=c.id AND newer.sequence_no>message.sequence_no)
     AND NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands newer
       WHERE newer.conversation_id=c.id AND newer.account_id=p_account_id
         AND (newer.state='PROCESSING' OR
           (newer.state='SUCCEEDED' AND newer.updated_at>t.updated_at)));
 END IF;
 IF v_source IS NULL THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_TURN_UNCONFIRMED' USING errcode='42501';
 END IF;
 -- A succeeded LLM turn is NOT proof that any named service is in the current
 -- worker profile. The candidate's saved skills must contain every proposed
 -- service now, including after a later correction/removal in the same turn.
 -- A partial set is permitted as an untrusted hint, but the eventual owner
 -- review will refuse READY unless it covers ALL current services.
 IF p_purpose='WORKER_CAPABILITY' AND EXISTS(
    SELECT 1 FROM jsonb_array_elements(p_proposals) proposal(value)
    WHERE NOT EXISTS(
      SELECT 1 FROM private.worker_ai_sessions s,
        LATERAL jsonb_array_elements_text(s.candidate->'skills') offered(skill)
      WHERE s.account_id=p_account_id AND s.conversation_id=p_conversation_id
        AND (CASE WHEN v_typed THEN offered.skill=proposal.value->>'service'
          ELSE private.taxonomy_normalize_v1(offered.skill)=private.taxonomy_normalize_v1(proposal.value->>'service') END)
    )
 ) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_WORKER_SERVICE_NOT_OFFERED' USING errcode='22023';
 END IF;
 v_digest:=encode(extensions.digest(p_proposals::text,'sha256'),'hex');
 INSERT INTO private.work_taxonomy_gemini_turn_hints_v1(
   purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,
   source_fingerprint,catalog_version,proposals,payload_digest)
 VALUES(p_purpose,p_account_id,p_conversation_id,p_client_request_id,
   p_turn_id,p_attempt_id,v_source,p_catalog_version,p_proposals,v_digest)
 ON CONFLICT(purpose,account_id,turn_id) DO NOTHING;
 SELECT * INTO v_existing FROM private.work_taxonomy_gemini_turn_hints_v1
   WHERE purpose=p_purpose AND account_id=p_account_id AND turn_id=p_turn_id;
 IF NOT FOUND OR v_existing.client_request_id<>p_client_request_id
   OR v_existing.attempt_id<>p_attempt_id
   OR v_existing.conversation_id<>p_conversation_id
   OR v_existing.source_fingerprint<>v_source
   OR v_existing.catalog_version<>p_catalog_version
   OR v_existing.payload_digest<>v_digest
   OR v_existing.proposals IS DISTINCT FROM p_proposals THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_REPLAY_CONFLICT' USING errcode='22023';
 END IF;
 RETURN jsonb_build_object('action','HINT_CAPTURED','authority','NONE');
END $function$;

-- Classification continuity is narrower than the signed full review source:
-- price, dates, messages, and confirmed pin coordinates do not reclassify work.
-- Reuse this exact projection at capture and Prepare; no new table or grant.
CREATE FUNCTION private.taxonomy_need_classification_digest_v2(p_account_id uuid,p_conversation_id uuid)
RETURNS text LANGUAGE sql STABLE SECURITY INVOKER SET search_path='pg_catalog'
AS $classification$
 WITH facts AS MATERIALIZED (
   SELECT f.fact_key,f.fact_value FROM public.ai_structured_facts f
   WHERE f.account_id=p_account_id AND f.conversation_id=p_conversation_id
     AND f.superseded_at IS NULL AND f.status<>'UNKNOWN'
     AND f.fact_key IN ('need.category','need.description','need.task_geography','need.handoff')
 ), scope AS (
   SELECT CASE
     WHEN g.fact_value?'acceptsRemote' AND jsonb_typeof(g.fact_value->'acceptsRemote') IS DISTINCT FROM 'boolean' THEN NULL
     WHEN g.fact_value->'acceptsRemote'='true'::jsonb THEN
       CASE WHEN g.fact_value->>'mode' IN ('STATIONARY','AREA_BASED') THEN 'BOTH' END
     ELSE private.taxonomy_execution_scope_v1(g.fact_value->>'mode') END AS mode
   FROM facts g WHERE g.fact_key='need.task_geography'
 )
 SELECT encode(extensions.digest(jsonb_build_object(
   'service',(SELECT fact_value FROM facts WHERE fact_key='need.category'),
   'description',coalesce((SELECT fact_value#>>'{}' FROM facts WHERE fact_key='need.description'),''),
   'mode',(SELECT mode FROM scope),
   'handoff',CASE WHEN (SELECT mode FROM scope) IN ('REMOTE','BOTH')
     THEN (SELECT fact_value FROM facts WHERE fact_key='need.handoff') END
 )::text,'sha256'),'hex');
$classification$;
REVOKE ALL ON FUNCTION private.taxonomy_need_classification_digest_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE; captured jsonb;resolved jsonb;
 v_turn_id uuid;v_version bigint;v_proposals jsonb;v_digest text;
 v_input_digest text;
 v_category jsonb;v_geography jsonb;v_handoff jsonb;v_mode text;v_count integer;
 v_typed boolean;v_expected jsonb;v_capture jsonb;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 IF p_turn->>'conversationId' IS DISTINCT FROM p_conversation_id::text
 OR p_turn->>'clientRequestId' IS DISTINCT FROM p_client_request_id::text
 OR (p_purpose='WORKER_CAPABILITY' AND p_turn->>'attemptId' IS DISTINCT FROM p_attempt_id::text) THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_turn->>'state' IS DISTINCT FROM 'SUCCEEDED' THEN
  RETURN jsonb_build_object('state','NOT_ELIGIBLE','authority','NONE'); END IF;
 v_turn_id:=(p_turn->>'turnId')::uuid;
 IF v_turn_id IS NULL OR p_was_completed IS NULL OR p_completion_digest IS NULL
 OR p_completion_digest !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 -- Need's public receipt deliberately has no attemptId. Bind it to the exact
 -- durable command instead of demanding a Worker-only field from the receipt.
 IF p_purpose='NEED_SERVICE' THEN
  IF NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.ai_need_turn_status(p_account_id,p_conversation_id,p_client_request_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSIF p_purpose='WORKER_CAPABILITY' THEN
  IF NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.worker_ai_turn_document(v_turn_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF p_purpose='NEED_SERVICE' AND p_turn#>>'{receipt,safety}' IS DISTINCT FROM p_safety THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_safety IS NULL OR p_safety NOT IN('ALLOW','CLARIFY') THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_SAFETY_INVALID' USING errcode='22023'; END IF;
 v_typed:=p_taxonomy_plan->>'schema' IS NOT DISTINCT FROM 'CATALOG_CAPTURE_V2';
 IF v_typed THEN
  IF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
   OR NOT(p_taxonomy_plan ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
   OR p_taxonomy_plan-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'::jsonb
   OR p_taxonomy_plan->>'purpose' IS DISTINCT FROM p_purpose
   OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
   OR (p_taxonomy_plan->>'catalogVersion')!~'^[1-9][0-9]{0,15}$'
   OR jsonb_typeof(p_taxonomy_plan->'catalogFingerprint') IS DISTINCT FROM 'string'
   OR (p_taxonomy_plan->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
   OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
   OR pg_column_size(p_taxonomy_plan)>18000
  THEN RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 ELSIF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
 OR NOT(p_taxonomy_plan ?& array['catalogVersion','proposals','anchors'])
 OR p_taxonomy_plan-array['catalogVersion','proposals','anchors']<>'{}'::jsonb
 OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
 OR (p_taxonomy_plan->>'catalogVersion') !~ '^[1-9][0-9]*$'
 OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_taxonomy_plan->'anchors') IS DISTINCT FROM 'array'
 OR pg_column_size(p_taxonomy_plan)>18000 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_version:=(p_taxonomy_plan->>'catalogVersion')::bigint;
 v_proposals:=p_taxonomy_plan->'proposals';
 IF jsonb_array_length(v_proposals)<1 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_digest:=encode(extensions.digest(v_proposals::text,'sha256'),'hex');
 v_input_digest:=encode(extensions.digest(p_taxonomy_plan::text,'sha256'),'hex');
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF FOUND THEN
  IF h.conversation_id IS DISTINCT FROM p_conversation_id
  OR h.client_request_id IS DISTINCT FROM p_client_request_id
  OR h.attempt_id IS DISTINCT FROM p_attempt_id
  OR h.catalog_version IS DISTINCT FROM v_version OR h.payload_digest IS DISTINCT FROM v_digest
  OR h.proposals IS DISTINCT FROM v_proposals THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  -- A legacy completed hint cannot acquire new catalog authority on replay.
  IF h.catalog_resolution IS NULL THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM v_input_digest
  OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM p_completion_digest THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  resolved:=h.catalog_resolution;
  RETURN jsonb_build_object('state',resolved->>'state','authority',
   CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
   ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 END IF;
 IF p_was_completed THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
 IF p_purpose='NEED_SERVICE' THEN
  SELECT count(*) INTO v_count FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  IF v_count<>1 OR (NOT v_typed AND jsonb_array_length(v_proposals)<>1) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  SELECT fact_value INTO v_category FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  SELECT fact_value INTO v_geography FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.task_geography';
  SELECT fact_value INTO v_handoff FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.handoff';
  v_mode:=CASE WHEN v_geography->>'mode'='REMOTE' THEN 'REMOTE'
   WHEN v_geography->>'mode' IN('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END;
  IF v_typed THEN
   -- Reuse the already existing explicit geography fact. Neither category
   -- choices nor the model's plan may invent a second execution option.
   IF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
    OR (v_geography?'acceptsRemote' AND jsonb_typeof(v_geography->'acceptsRemote') IS DISTINCT FROM 'boolean')
    OR (v_geography->'acceptsRemote'='true'::jsonb AND v_geography->>'mode' NOT IN ('STATIONARY','AREA_BASED'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
   v_expected:=jsonb_build_array(jsonb_build_object('service',v_category,'mode',v_mode));
   IF v_geography->'acceptsRemote'='true'::jsonb THEN
    v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_category,'mode','REMOTE'));
   END IF;
   IF jsonb_array_length(v_proposals)<>jsonb_array_length(v_expected)
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_proposals) plan
     WHERE NOT v_expected @> jsonb_build_array(jsonb_build_object('service',plan->'service','mode',plan->'mode'))
      OR (plan->>'mode'='REMOTE' AND (private.taxonomy_handoff_valid_v1(v_handoff) IS NOT TRUE
        OR plan->'handoff' IS DISTINCT FROM v_handoff))
      OR (plan->>'mode'='ON_SITE' AND plan?'handoff'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  ELSIF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
  OR private.taxonomy_normalize_v1(v_proposals#>>'{0,service}') IS DISTINCT FROM private.taxonomy_normalize_v1(v_category#>>'{}')
  OR v_proposals#>>'{0,mode}' IS DISTINCT FROM v_mode
  OR coalesce(v_proposals#>'{0,handoff}','null'::jsonb) IS DISTINCT FROM
     coalesce(CASE WHEN v_mode='REMOTE' THEN v_handoff END,'null'::jsonb) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
 END IF;
 IF v_typed AND p_purpose='WORKER_CAPABILITY' THEN
  -- Existing capture writer independently checks current owned offered skills.
  -- These are proposals, never saved mode or legal-capacity consent.
  SELECT coalesce(jsonb_agg(jsonb_build_object('service',p->'service','mode',p->'mode') ORDER BY ord),'[]'::jsonb)
  INTO v_expected FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
 END IF;
 -- Existing writer owns bounded shape, USER-offered worker skills, source hash,
 -- completed attempt, lifecycle lock, idempotency and persistent hint storage.
 captured:=public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id,p_conversation_id,
  p_client_request_id,v_turn_id,p_attempt_id,p_purpose,v_version,v_proposals);
 IF captured->>'action' IS DISTINCT FROM 'HINT_CAPTURED' OR captured->>'authority' IS DISTINCT FROM 'NONE' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_CAPTURE_RECEIPT_INVALID' USING errcode='55000'; END IF;
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF v_typed THEN
  SELECT p_taxonomy_plan||jsonb_build_object('proposals',coalesce(jsonb_agg(p-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
  -- The turn's existing receipt is sufficient: no catalog mutation, aliases,
  -- lexical resolver, new table or provider request before owner confirmation.
  BEGIN
   PERFORM private.taxonomy_validate_capture_v2(v_capture,p_purpose,v_expected);
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
   IF p_purpose='NEED_SERVICE' THEN
    resolved:=resolved||jsonb_build_object('classificationInputDigest',
      private.taxonomy_need_classification_digest_v2(p_account_id,p_conversation_id));
   END IF;
  EXCEPTION WHEN serialization_failure THEN
   IF SQLERRM IS DISTINCT FROM 'CATALOG_V2_BINDING_STALE' THEN RAISE; END IF;
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','DEFERRED','code','CATALOG_CHANGED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
  END;
 ELSE
  resolved:=private.taxonomy_resolve_turn_catalog_v1(h.id,v_input_digest,p_taxonomy_plan->'anchors',p_safety);
 END IF;
 resolved:=resolved||jsonb_build_object('completionDigest',p_completion_digest);
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=resolved WHERE id=h.id;
 RETURN jsonb_build_object('state',resolved->>'state','authority',
  CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
END; $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_resolved_turn_proposals_v1(h private.work_taxonomy_gemini_turn_hints_v1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE version bigint;i integer;p jsonb;item jsonb;v_category_id uuid;answer jsonb:='[]'::jsonb;
BEGIN
 -- V1 readers must not reinterpret a V2 proposal as a resolved leaf ID.
 IF h.proposals#>>'{0,schema}'='CATALOG_PROPOSAL_V2' THEN RETURN '[]'::jsonb; END IF;
 IF h.catalog_resolution IS NULL THEN RETURN h.proposals; END IF;
 IF h.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
 OR jsonb_array_length(h.catalog_resolution->'items') IS DISTINCT FROM jsonb_array_length(h.proposals) THEN RETURN '[]'::jsonb; END IF;
 SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton;
 IF version IS NULL THEN RETURN '[]'::jsonb; END IF;
 FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
  p:=h.proposals->i;item:=h.catalog_resolution->'items'->i;v_category_id:=(item->>'categoryId')::uuid;
  IF private.taxonomy_turn_category_identity_v1(v_category_id) IS DISTINCT FROM item->>'identity'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=v_category_id AND m.execution_scope=p->>'mode')
   OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=v_category_id AND child.state='ESTABLISHED')
   OR private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=v_category_id
      AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE') THEN RETURN '[]'::jsonb; END IF;
  answer:=answer||jsonb_build_array(p||jsonb_build_object('action','REUSE_EXISTING','categoryId',v_category_id,
   'parentId','','proposedPath','[]'::jsonb,'catalogVersion',version));
 END LOOP;
 RETURN answer;
END $function$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai16_owned_review_prepare_v2.candidate.sql =====
-- Consolidated owned review preparation. Candidate only; not a migration.
-- Apply AFTER AI12 cleanup and the existing V2 completion/catalog/Save helpers.

DO $ai16_review_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.normalize_task_geography(jsonb)'::regprocedure)) IS DISTINCT FROM 'f0cfaca252e4598a98abd5b6b05fc0c9' THEN RAISE EXCEPTION 'AI16_REVIEW_PREIMAGE_MISMATCH: private.normalize_task_geography(jsonb)'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure)) IS DISTINCT FROM '5ac5567c469b5fb751380d0720500f66' THEN RAISE EXCEPTION 'AI16_REVIEW_PREIMAGE_MISMATCH: private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_prepare_ai_task_review_taxonomy(uuid,timestamptz,jsonb)'::regprocedure)) IS DISTINCT FROM '1e81c41b5355629630d2d2ac997718ad' THEN RAISE EXCEPTION 'AI16_REVIEW_PREIMAGE_MISMATCH: public.rpc_prepare_ai_task_review_taxonomy(uuid,timestamptz,jsonb)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM '679eb08e23bb7f5624f22011d7ea68e8' THEN RAISE EXCEPTION 'AI16_REVIEW_PREIMAGE_MISMATCH: public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM '2e26115165477919b681c1c7b911ed64' THEN RAISE EXCEPTION 'AI16_REVIEW_PREIMAGE_MISMATCH: public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'; END IF;
END $ai16_review_preimage$;
CREATE OR REPLACE FUNCTION private.normalize_task_geography(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare mode text; a jsonb; b jsonb; area jsonb; points jsonb:='[]'; item jsonb; result jsonb;
begin
  if jsonb_typeof(value) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if value-ARRAY['mode','start','end','waypoints','serviceArea','acceptsRemote']<>'{}'::jsonb
    or jsonb_typeof(value->'mode') is distinct from 'string' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  mode:=value->>'mode';
  if mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE') then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if value?'acceptsRemote' and (jsonb_typeof(value->'acceptsRemote') is distinct from 'boolean'
    or (value->'acceptsRemote'='true'::jsonb and mode not in ('STATIONARY','AREA_BASED'))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  a:=private.normalize_location_point(value->'start');
  b:=private.normalize_location_point(value->'end');
  area:=private.normalize_location_point(value->'serviceArea');
  if value->'waypoints' is not null and value->'waypoints'<>'null'::jsonb then
    if jsonb_typeof(value->'waypoints') is distinct from 'array' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if jsonb_array_length(value->'waypoints')>20 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    for item in select x from jsonb_array_elements(value->'waypoints') x loop
      item:=private.normalize_location_point(item);
      if item is null then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
      points:=points||jsonb_build_array(item);
    end loop;
  end if;
  if (mode='REMOTE' and (a is not null or b is not null or area is not null or points<>'[]'::jsonb))
    or (mode='STATIONARY' and (a is null or b is not null or area is not null or points<>'[]'::jsonb))
    or (mode='POINT_TO_POINT' and (a is null or b is null or area is not null or points<>'[]'::jsonb))
    or (mode='MULTI_STOP' and (a is null or area is not null or (b is null and points='[]'::jsonb)))
    or (mode='AREA_BASED' and (b is not null or points<>'[]'::jsonb or (a is null and area is null))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  result:=jsonb_build_object('mode',mode);
  if a is not null then result:=result||jsonb_build_object('start',a); end if;
  if b is not null then result:=result||jsonb_build_object('end',b); end if;
  if area is not null then result:=result||jsonb_build_object('serviceArea',area); end if;
  if points<>'[]'::jsonb then result:=result||jsonb_build_object('waypoints',points); end if;
  if value?'acceptsRemote' then result:=result||jsonb_build_object('acceptsRemote',value->'acceptsRemote'); end if;
  return result;
end;
$function$;
CREATE OR REPLACE FUNCTION private.taxonomy_review_candidate_projection_v2(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_exact jsonb;v_one jsonb;v_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_source text;v_version bigint;v_fingerprint text;v_item jsonb;v_proposal jsonb;
 v_service text;v_mode text;v_key text;v_parent uuid;v_parent_label text;
 v_category uuid;v_category_parent uuid;v_category_label text;v_plan jsonb;
 v_matches integer;v_path jsonb;v_label text;v_step integer;
 v_plans jsonb:='[]'::jsonb;v_visible jsonb:='[]'::jsonb;
 v_semantic jsonb:='[]'::jsonb;
 v_snapshot jsonb;v_pending jsonb;v_context jsonb;v_saved jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_conversation_id IS NULL
   OR p_owner_account_id IS DISTINCT FROM auth.uid() THEN
   RAISE EXCEPTION 'TAXONOMY_REVIEW_OWNER_MISMATCH' USING errcode='42501';
 END IF;
 -- The typed tree uses the existing completed-turn witness, not a second
 -- semantic classifier. A missing/stale decision is not permission to infer
 -- a category or restore a superseded service/mode choice.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   v_pending:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
    'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
   IF p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
     OR jsonb_typeof(p_services) IS DISTINCT FROM 'array' OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
   THEN RETURN v_pending; END IF;
   IF jsonb_array_length(p_services) NOT BETWEEN 1 AND 12 OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 24
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'string'
       OR char_length(x#>>'{}') NOT BETWEEN 3 AND 120)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_services) x)<>jsonb_array_length(p_services)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_service_modes) x)<>jsonb_array_length(p_service_modes)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'object'
       OR x-ARRAY['service','mode']<>'{}' OR NOT (p_services @> jsonb_build_array(x->'service'))
       OR coalesce(x->>'mode','') NOT IN ('ON_SITE','REMOTE'))
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(p_service_modes) m WHERE m->'service'=x))
   THEN RETURN v_pending; END IF;
   v_snapshot:=private.taxonomy_catalog_snapshot_v2();
   v_version:=(v_snapshot#>>'{snapshot,version}')::bigint;
   v_fingerprint:=v_snapshot->>'catalogFingerprint';
   IF p_purpose='WORKER_CAPABILITY' THEN
     SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
      INTO v_source FROM private.worker_ai_sessions s
      WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id
       AND s.candidate->'skills'=p_services;
     IF v_source IS NOT NULL THEN
       v_context:=private.worker_ai_service_mode_context_v1(p_owner_account_id,p_conversation_id);
     END IF;
   ELSE
     SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
      INTO v_source FROM public.ai_conversations c WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
       AND c.purpose='NEED_INTAKE';
   END IF;
   IF v_source IS NULL THEN RETURN v_pending; END IF;
   SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
    WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
     -- A new price/date/pin or ordinary acknowledgement changes the full
     -- signed review source, not the actual service. Only the newest owned
     -- completed typed witness may survive; never fall back past a stale
     -- or different classification to an older matching label.
     SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
      WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id
      ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
     IF NOT FOUND OR v_hint.catalog_resolution->>'classificationInputDigest'
       IS DISTINCT FROM private.taxonomy_need_classification_digest_v2(p_owner_account_id,p_conversation_id)
     THEN RETURN v_pending; END IF;
   END IF;
   IF FOUND AND (v_hint.catalog_version IS DISTINCT FROM v_version
     OR v_hint.catalog_resolution->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
     OR v_hint.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
     OR v_hint.catalog_resolution->>'catalogFingerprint' IS DISTINCT FROM v_fingerprint
     OR jsonb_typeof(v_hint.proposals) IS DISTINCT FROM 'array')
   THEN RETURN v_pending; END IF;
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     v_service:=v_item->>'service';v_mode:=v_item->>'mode';
     SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_plan FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
     IF v_matches=0 AND p_purpose='WORKER_CAPABILITY' THEN
       -- Only a durable saved ID, with no conflicting conversation decision,
       -- can survive an unrelated edit. Never use label/alias as a substitute.
       IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 h,
         LATERAL jsonb_array_elements(h.proposals) x
         WHERE h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
          AND h.purpose=p_purpose AND x->>'service'=v_service) THEN RETURN v_pending; END IF;
       SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_saved FROM jsonb_array_elements(coalesce(v_context->'savedServices','[]'::jsonb)) x
        WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
       IF v_matches<>1 THEN RETURN v_pending; END IF;
       v_plan:=jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',v_version,'catalogFingerprint',v_fingerprint,
        'action','REUSE_EXISTING','service',v_service,'mode',v_mode,'categoryId',v_saved->>'categoryId');
       IF v_saved?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_saved->'handoff'); END IF;
     ELSIF v_matches<>1 THEN RETURN v_pending; END IF;
     IF v_plan->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2' OR v_plan->'version' IS DISTINCT FROM to_jsonb(v_version)
      OR v_plan->>'catalogFingerprint' IS DISTINCT FROM v_fingerprint
      OR (v_plan?'handoff' AND (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff')))
     THEN RETURN v_pending; END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   END LOOP;
   -- Do not drop a mode from a fresh, completed proposal set.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE NOT p_service_modes @> jsonb_build_array(jsonb_build_object('service',x->'service','mode',x->'mode')))
      OR pg_column_size(v_plans)>16000 THEN RETURN v_pending; END IF;
   RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,'reviewedServiceModes',p_service_modes,
    'visibleServices',p_service_modes,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
 END IF;
 -- The existing projection validates the complete service/mode selection and
 -- returns the trusted exact/alias plan when the entire request already maps.
 v_exact:=private.taxonomy_review_exact_projection_v1(
   p_purpose,p_services,p_service_modes);
 
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control
   WHERE singleton=true;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_version IS NULL OR v_fingerprint IS NULL THEN RETURN v_exact; END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN
   SELECT encode(extensions.digest(
     convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),
     'sha256'),'hex') INTO v_source
   FROM private.worker_ai_sessions s
   WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id;
 ELSE
   SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,
     'sha256'),'hex') INTO v_source
   FROM public.ai_conversations c
   WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
     AND c.purpose='NEED_INTAKE';
 END IF;
 IF v_source IS NULL THEN RETURN v_exact; END IF;
 SELECT * INTO v_hint FROM private.work_taxonomy_turn_hints_resolved_v1 h
   WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
     AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source AND h.catalog_version=v_version
   ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
   -- A later turn without a decision changes the conversation source. Reuse only
   -- the latest server-RESOLVED decision of this owner's conversation that covers
   -- every requested normalized service+mode exactly once. The resolved view
   -- revalidates the bound identity, mode, leaf and risk against the current
   -- catalog (same lineage); an invalid binding yields [] and is skipped.
   SELECT * INTO v_hint FROM private.work_taxonomy_turn_hints_resolved_v1 h
     WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id AND h.catalog_version=v_version
       AND h.catalog_resolution->>'state'='RESOLVED'
       AND jsonb_typeof(h.proposals)='array' AND jsonb_array_length(h.proposals)>0
       AND jsonb_typeof(p_service_modes)='array' AND jsonb_array_length(p_service_modes)>0
       AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) want(value)
         WHERE (SELECT count(*) FROM jsonb_array_elements(h.proposals) p(value)
           WHERE private.taxonomy_normalize_v1(p.value->>'service')
               =private.taxonomy_normalize_v1(want.value->>'service')
             AND p.value->>'mode'=want.value->>'mode')<>1)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND THEN RETURN v_exact; END IF;
   -- Fail closed: any later decision (resolved, deferred or pending) for a
   -- requested service+mode supersedes it, and two resolved decisions with
   -- different categories for the same service+mode are ambiguous.
   IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 later
       CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(later.proposals)='array'
         THEN later.proposals ELSE '[]'::jsonb END) lp(value)
       JOIN jsonb_array_elements(p_service_modes) want(value)
         ON private.taxonomy_normalize_v1(lp.value->>'service')
           =private.taxonomy_normalize_v1(want.value->>'service')
        AND lp.value->>'mode'=want.value->>'mode'
       WHERE later.purpose=p_purpose AND later.account_id=p_owner_account_id
         AND later.conversation_id=p_conversation_id
         AND (later.created_at,later.id)>(v_hint.created_at,v_hint.id))
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_turn_hints_resolved_v1 other
       CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(other.proposals)='array'
         THEN other.proposals ELSE '[]'::jsonb END) op(value)
       JOIN jsonb_array_elements(v_hint.proposals) mine(value)
         ON private.taxonomy_normalize_v1(op.value->>'service')
           =private.taxonomy_normalize_v1(mine.value->>'service')
        AND op.value->>'mode'=mine.value->>'mode'
       WHERE other.purpose=p_purpose AND other.account_id=p_owner_account_id
         AND other.conversation_id=p_conversation_id
         AND other.catalog_resolution->>'state'='RESOLVED'
         AND op.value->>'categoryId' IS DISTINCT FROM mine.value->>'categoryId')
   THEN RETURN v_exact; END IF;
 ELSIF NOT FOUND THEN RETURN v_exact; END IF;
     IF v_hint.catalog_resolution IS NOT NULL AND v_hint.proposals='[]'::jsonb THEN
      RETURN jsonb_build_object('status',CASE
       WHEN v_hint.catalog_resolution->>'state'='RESOLVED'
         OR v_hint.catalog_resolution->>'code'='CATALOG_CHANGED' THEN 'STALE_CATALOG'
       ELSE 'REVIEW_REQUIRED' END,'classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
     END IF;
     IF v_exact->>'status' NOT IN ('READY','PENDING_CLASSIFICATION') THEN RETURN v_exact; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
   v_mode:=v_item->>'mode';
   v_key:=private.taxonomy_normalize_v1(v_item->>'service');
   SELECT x.value#>>'{}' INTO v_service FROM jsonb_array_elements(p_services) x(value)
     WHERE private.taxonomy_normalize_v1(x.value#>>'{}')=v_key LIMIT 1;
   v_visible:=v_visible||jsonb_build_array(jsonb_build_object(
     'service',v_service,'mode',v_mode));
   SELECT count(*),(jsonb_agg(p.value))->0 INTO v_matches,v_proposal
     FROM jsonb_array_elements(v_hint.proposals) p(value)
     WHERE private.taxonomy_normalize_v1(p.value->>'service')=v_key
       AND p.value->>'mode'=v_mode;
   -- Preserve the exact source-bound handoff value even for canonical/alias reuse.
   -- No default shipping or profile-city inference is permitted.
   IF v_matches=1 AND v_proposal?'handoff' AND
      (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_proposal->'handoff'))
   THEN RAISE EXCEPTION 'TAXONOMY_REVIEW_HANDOFF_INVALID' USING errcode='42501'; END IF;
   v_one:=private.taxonomy_review_exact_projection_v1(p_purpose,
     jsonb_build_array(v_service),jsonb_build_array(
       jsonb_build_object('service',v_service,'mode',v_mode)));
   IF v_one->>'status'='READY' THEN
     v_plan:=v_one#>'{classificationCandidates,0}';
     IF v_hint.catalog_resolution->>'state'='RESOLVED' AND (v_matches<>1 OR
       v_plan->>'categoryId' IS DISTINCT FROM v_proposal->>'categoryId') THEN
      RETURN jsonb_build_object('status','STALE_CATALOG','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
     END IF;
     -- The same worker skill cannot have two different leaf IDs across modes.
     IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_semantic) x(value)
       WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
         AND x.value->>'categoryId' IS DISTINCT FROM v_plan->>'categoryId')
     THEN RETURN v_exact; END IF;
     IF v_matches=1 AND v_proposal?'handoff' THEN
       v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff');
     END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
     CONTINUE;
   END IF;
   IF v_one->>'status'<>'PENDING_CLASSIFICATION' THEN RETURN v_exact; END IF;
   -- Model-proposed unregistered semantic reuse is verified against safety screening.
   -- Low-risk candidates form a valid plan; sensitive/regulated items enter semantic comparison.
   IF v_matches=1 AND v_proposal->>'action'='REUSE_EXISTING' THEN
     IF jsonb_typeof(v_proposal->'catalogVersion') IS DISTINCT FROM 'number'
       OR (v_proposal->>'catalogVersion')::bigint IS DISTINCT FROM v_version
       OR jsonb_typeof(v_proposal->'categoryId') IS DISTINCT FROM 'string'
       OR (v_proposal->>'categoryId') !~
         '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       OR v_proposal->>'parentId' IS DISTINCT FROM ''
       OR v_proposal->'proposedPath' IS DISTINCT FROM '[]'::jsonb
       OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
       OR private.taxonomy_risk_triage_v1(v_service) IN ('BLOCKED','NEEDS_CLARIFICATION')
     THEN RETURN v_exact; END IF;
     v_category:=(v_proposal->>'categoryId')::uuid;
     -- A canonical/alias spelling anywhere is not a new synonym; it must go
     -- through exact identity or the existing explicit EXTEND_MODE path.
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS(
         SELECT 1 FROM private.work_taxonomy_aliases a
           WHERE a.category_id=c.id AND a.normalized_key=v_key)))
     THEN RETURN v_exact; END IF;
     v_category_label:=NULL;v_category_parent:=NULL;
     SELECT c.label,c.parent_id INTO v_category_label,v_category_parent
       FROM private.work_taxonomy_categories c
       JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
         AND m.execution_scope=v_mode
       WHERE c.id=v_category AND c.state='ESTABLISHED'
         AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
           WHERE child.parent_id=c.id AND child.state='ESTABLISHED');
     IF v_category_label IS NULL
       OR private.taxonomy_risk_triage_v1(v_category_label) IN ('BLOCKED','NEEDS_CLARIFICATION')
       OR NOT private.taxonomy_category_path_valid_v1(v_category)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_semantic) x(value)
         WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
           AND x.value->>'categoryId' IS DISTINCT FROM v_category::text)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plans) x(value)
         WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
           AND x.value->>'categoryId' IS DISTINCT FROM v_category::text)
     THEN RETURN v_exact; END IF;
     IF private.taxonomy_risk_triage_v1(v_service) = 'REVIEW_REQUIRED'
        OR private.taxonomy_risk_triage_v1(v_category_label) = 'REVIEW_REQUIRED' THEN
       v_semantic:=v_semantic||jsonb_build_array(jsonb_build_object(
         'service',v_service,'mode',v_mode,'categoryId',v_category,
         'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
         'reason',v_proposal->>'reason','catalogVersion',v_version));
     ELSE
       v_plan:=jsonb_build_object('action','REUSE_EXISTING','service',v_service,'mode',v_mode,
         'categoryId',v_category,'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
         'reason',v_proposal->>'reason','catalogVersion',v_version);
       IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
       v_plans:=v_plans||jsonb_build_array(v_plan);
     END IF;
     CONTINUE;
   END IF;
   IF v_matches=1 AND v_proposal->>'action'='EXTEND_MODE' THEN
     IF (v_proposal->>'catalogVersion')::bigint<>v_version
       OR v_proposal->>'categoryId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       OR v_proposal->>'parentId'<>''
       OR v_proposal->'proposedPath' IS DISTINCT FROM '[]'::jsonb
       OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
       OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
     THEN RETURN v_exact; END IF;
     v_category:=(v_proposal->>'categoryId')::uuid;
     SELECT count(DISTINCT c.id) INTO v_matches FROM private.work_taxonomy_categories c
       WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS(
         SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND a.normalized_key=v_key));
     SELECT c.label,c.parent_id INTO v_category_label,v_category_parent
       FROM private.work_taxonomy_categories c WHERE c.id=v_category AND c.state='ESTABLISHED'
       AND (v_matches=0 OR c.canonical_key=v_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
         WHERE a.category_id=c.id AND a.normalized_key=v_key));
     -- An explicit current-source ID may extend a semantic synonym too. A
     -- conflicting/ambiguous canonical or alias identity still cannot be replaced.
     IF v_matches NOT IN (0,1) OR v_category_label IS NULL
       OR private.taxonomy_risk_triage_v1(v_category_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR NOT private.taxonomy_category_path_valid_v1(v_category)
       OR (v_matches=0 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
         WHERE child.parent_id=v_category AND child.state='ESTABLISHED'))
       OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
         WHERE category_id=v_category AND execution_scope=v_mode)
     THEN RETURN v_exact; END IF;
     -- Proposal only: admission still requires the exact signed Save below.
     v_plan:=jsonb_build_object('action','EXTEND_MODE','service',v_service,'mode',v_mode,
       'categoryId',v_category,'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
       'reason',v_proposal->>'reason','catalogVersion',v_version);
     IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
     CONTINUE;
   END IF;
   IF v_matches<>1 OR v_proposal->>'action' NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH')
      OR v_proposal->>'categoryId'<>''
      OR (v_proposal->>'catalogVersion')::bigint<>v_version
      OR (v_proposal->>'action'='CREATE_CHILD' AND (v_proposal->>'parentId') !~
        '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
      OR (v_proposal->>'action'='CREATE_NEW_BRANCH' AND v_proposal->>'parentId'<>'')
   THEN RETURN v_exact; END IF;
   v_path:=v_proposal->'proposedPath';
   IF jsonb_typeof(v_path)<>'array' OR jsonb_array_length(v_path)<1
      OR private.taxonomy_normalize_v1(v_path->>(jsonb_array_length(v_path)-1))<>v_key
      OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
   THEN RETURN v_exact; END IF;
   -- Store the exact owner-reviewed wording as the leaf. The model may have
   -- used another Serbian script, but it cannot change the visible meaning.
   v_path:=jsonb_set(v_path,ARRAY[(jsonb_array_length(v_path)-1)::text],
     to_jsonb(v_service),false);
   IF v_proposal->>'action'='CREATE_CHILD' THEN
     v_parent:=(v_proposal->>'parentId')::uuid;
     SELECT c.label INTO v_parent_label FROM private.work_taxonomy_categories c
       WHERE c.id=v_parent AND c.state='ESTABLISHED';
     IF v_parent_label IS NULL OR NOT private.taxonomy_category_path_valid_v1(v_parent)
     THEN RETURN v_exact; END IF;
   ELSE
     v_parent:=NULL;v_parent_label:=NULL;
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.canonical_key=private.taxonomy_normalize_v1(v_path->>0))
     THEN RETURN v_exact; END IF;
   END IF;
   FOR v_step IN 0..jsonb_array_length(v_path)-1 LOOP
     v_label:=btrim(v_path->>v_step);
     IF jsonb_typeof(v_path->v_step) IS DISTINCT FROM 'string'
        OR char_length(v_label) NOT BETWEEN 3 AND 120
        OR v_label ~ '[<>{}\\]' OR v_label ~ '[[:cntrl:]]'
        OR private.taxonomy_risk_triage_v1(v_label) IN ('BLOCKED','REVIEW_REQUIRED')
        OR (v_step=jsonb_array_length(v_path)-1 AND
            private.taxonomy_risk_triage_v1(v_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
        OR char_length(private.taxonomy_normalize_v1(v_label)) NOT BETWEEN 3 AND 160
        OR private.taxonomy_normalize_v1(v_label) !~ '[[:alpha:]]'
        OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.normalized_key=private.taxonomy_normalize_v1(v_label))
     THEN RETURN v_exact; END IF;
   END LOOP;
   v_plan:=jsonb_build_object(
     'action',v_proposal->>'action','service',v_service,'mode',v_mode,
     'parentId',v_parent,'parentLabel',v_parent_label,'path',v_path,
     'reason',v_proposal->>'reason','catalogVersion',v_version);
   IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
   v_plans:=v_plans||jsonb_build_array(v_plan);
 END LOOP;
 -- A deep path is bounded by the writer's byte budget, not an arbitrary
 -- number of levels. Never display READY for a batch the writer cannot accept.
 IF pg_column_size(v_plans)>16000 THEN RETURN v_exact; END IF;
 -- The batch writer checks the same fingerprint under a catalog row lock.
 -- Here it protects the owner from accepting a mixed-version review.
 IF v_version IS DISTINCT FROM (SELECT catalog_version
      FROM private.work_taxonomy_control WHERE singleton=true)
    OR v_fingerprint IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 THEN RETURN v_exact; END IF;
 IF v_semantic<>'[]'::jsonb THEN
   -- Never present a sensitive semantic comparison as accepted. The user must compare and
   -- expressly confirm the exact meaning in a separately signed review.
   RETURN jsonb_build_object('status','REVIEW_REQUIRED',
     'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'semanticReviewCandidates',v_semantic,'visibleServices',v_visible,
     'classificationCatalogVersion',v_version,
     'classificationCatalogFingerprint',v_fingerprint,
     'classificationAuthority','NONE','capabilityAuthority','NONE',
     'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,
   'reviewedServiceModes',CASE WHEN p_purpose='WORKER_CAPABILITY'
     THEN v_visible ELSE '[]'::jsonb END,
   'visibleServices',v_visible,'classificationCatalogVersion',v_version,
   'classificationCatalogFingerprint',v_fingerprint);
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_prepare_ai_task_review_taxonomy(p_conversation_id uuid, p_response_deadline timestamp with time zone DEFAULT NULL::timestamp with time zone, p_location jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); c public.ai_conversations; n public.needs; profile_id uuid; source jsonb; source_fingerprint text;
 replacement jsonb; origin jsonb; old_location jsonb; location jsonb; review jsonb; facts jsonb:='[]'; item jsonb; k text; val jsonb;
 missing jsonb; policy jsonb; envelope jsonb; v_service text; v_mode text; v_scope text; v_projection jsonb; v_handoff jsonb; rid uuid:=extensions.gen_random_uuid(); expires timestamptz:=clock_timestamp()+interval '15 minutes';
 v_typed boolean;v_mixed boolean;v_slots jsonb;v_capture jsonb;
 geo_keys text[]:=array['need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location'];
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into c from public.ai_conversations where id=p_conversation_id for update;
 if not found or c.account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 if c.status<>'OPEN' or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2'
 then raise exception 'TASK_REVIEW_NOT_EDITABLE' using errcode='55000'; end if;
 if c.bound_need_id is not null then
  -- Match the canonical edit writer's conversation -> Need lock order.
  select * into n from public.needs where id=c.bound_need_id for update;
  if not found or n.requester_account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  if n.status not in('DRAFT','PUBLISHED','SELECTION') then raise exception 'NEED_NOT_EDITABLE_PUBLIC_STATE' using errcode='55000'; end if;
  if c.need_edit_base_fingerprint is distinct from private.need_edit_base_marker(n.id) then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 end if;
 if n.id is not null then
  origin:=private.task_replacement_origin(n.id);
  if origin is not null and n.status='DRAFT' then
   replacement:=origin||jsonb_build_object('targetBaseRevision',n.revision);
  elsif n.status in ('PUBLISHED','SELECTION') then
   replacement:=jsonb_build_object('version','TASK_REPLACEMENT_V1','sourceNeedId',n.id,
    'sourceRevision',n.revision,'sourceFingerprint',private.need_edit_base_marker(n.id),
    'targetNeedId',extensions.gen_random_uuid(),'targetBaseRevision',0);
  end if;
  if replacement is not null then
   perform private.assert_task_replacement_source((replacement->>'sourceNeedId')::uuid,
    (replacement->>'sourceRevision')::integer,replacement->>'sourceFingerprint');
  end if;
 end if;
 select id into profile_id from public.app_profiles where account_id=u and kind='REQUESTER' and profile_status='ACTIVE' for share;
 if profile_id is null then raise exception 'REQUESTER_PROFILE_NOT_READY' using errcode='42501'; end if;
 source:=private.ai_task_review_source(c.id);
 source_fingerprint:=encode(extensions.digest(source::text,'sha256'),'hex');
 review:=public.rpc_ai_need_review_v2(c.id);
 -- Current conversation facts take precedence over a stale older-client argument.
 -- No known fact preserves the legacy caller's deadline unchanged.
 if exists(select 1 from jsonb_array_elements(review->'facts') f
   where f->>'key'='need.response_deadline' and f->>'status'<>'UNKNOWN') then
  p_response_deadline:=private.ai_task_response_deadline_v1(review->'facts');
 end if;
 if p_response_deadline is not null and p_response_deadline<=clock_timestamp() then raise exception 'RESPONSE_DEADLINE_INVALID' using errcode='22023'; end if;
 if jsonb_array_length(review->'facts')>(select count(*) from private.need_fact_registry) then raise exception 'TASK_REVIEW_INPUT_INVALID' using errcode='22023'; end if;
 old_location:=private.need_location_review_document(c.id);
 if p_location is not null and p_location<>'null'::jsonb then
  if jsonb_typeof(p_location)<>'object' or p_location-array['expectedRevision','value']<>'{}'::jsonb
   or not(p_location ?& array['expectedRevision','value']) or p_location->>'expectedRevision' is distinct from old_location->>'revision'
  then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='PT409'; end if;
  location:=private.normalize_need_location(p_location->'value');
 elsif old_location#>>'{value,taskCountryCode}' is not null and old_location#>'{value,geography}'<>'null'::jsonb then
  location:=private.normalize_need_location(old_location->'value');
 end if;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 v_mixed:=coalesce(location#>'{geography,acceptsRemote}'='true'::jsonb,false);
 if v_mixed and not v_typed then raise exception 'TASK_REVIEW_MIXED_UNAVAILABLE' using errcode='PT409'; end if;
 for item in select x from jsonb_array_elements(review->'facts') x loop
  k:=item->>'key'; perform private.validate_need_v2_fact(k,item->'value');
  if location is not null and k=any(geo_keys) then continue; end if;
  if k='need.handoff' then
    if location#>>'{geography,mode}' is distinct from 'REMOTE' and not v_mixed then continue; end if;
    item:=item||jsonb_build_object('displayValue',private.taxonomy_handoff_display_v1(item->'value'));
  end if;
  facts:=facts||jsonb_build_array(item-array['schemaVersion','valueType','requiredForDraft','material','evidence']);
 end loop;
 if location is not null then
  foreach k in array geo_keys loop
   val:=location->case k when 'need.task_country_code' then 'taskCountryCode' when 'need.task_geography' then 'geography'
    when 'need.exact_address' then 'exactAddress' when 'need.access_notes' then 'accessNotes' else 'resolvedLocation' end;
   if val is null or val='null'::jsonb then continue; end if;
   item:=null;
   if p_location is null or p_location='null'::jsonb then
    select f into item from jsonb_array_elements(review->'facts') f where f->>'key'=k and f->'value'=val;
   end if;
   facts:=facts||jsonb_build_array(jsonb_build_object('id',item->'id','key',k,'value',val,
    'displayValue',case when k='need.resolved_location' then 'Privatne tačke lokacije' when k='need.task_geography'
     then case when val->>'mode'='REMOTE' then 'Rad na daljinu' when v_mixed then 'Na lokaciji ili na daljinu' else coalesce(val#>>'{start,city}',val#>>'{serviceArea,city}',val->>'mode') end
     else val#>>'{}' end,'status',coalesce(item->>'status','NEEDS_CONFIRMATION'),'source',coalesce(item->>'source','EXPLICIT_USER_ANSWER'),
    'privacyClass',case when k in('need.exact_address','need.access_notes','need.resolved_location') then 'PRIVATE' else 'PUBLIC' end));
  end loop;
 end if;
 select coalesce(jsonb_agg(r.fact_key order by r.fact_key),'[]'::jsonb) into missing from private.need_fact_registry r
  where r.required_for_draft and not exists(select 1 from jsonb_array_elements(facts) f where f->>'key'=r.fact_key and f->>'status'<>'UNKNOWN');
 -- Cross-field requirements already enforced by the draft writer, now visible before acceptance.
 if exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.price_mode' and f->>'status'<>'UNKNOWN' and f->>'value'='MY_PRICE')
 and not exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.price_rsd' and f->>'status'<>'UNKNOWN' and jsonb_typeof(f->'value')='number' and (f->>'value')::numeric>0)
 then missing:=missing||jsonb_build_array('need.price_rsd');end if;
 if exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.schedule_kind' and f->>'status'<>'UNKNOWN' and f->>'value'='FIXED_WINDOW') then
  if not exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.starts_at' and f->>'status'<>'UNKNOWN' and isfinite((f->>'value')::timestamptz))
  then missing:=missing||jsonb_build_array('need.starts_at');
  elsif exists(select 1 from jsonb_array_elements(facts) e where e->>'key'='need.ends_at' and e->>'status'<>'UNKNOWN'
   and (not isfinite((e->>'value')::timestamptz) or (e->>'value')::timestamptz <=
    (select (s->>'value')::timestamptz from jsonb_array_elements(facts) s where s->>'key'='need.starts_at' and s->>'status'<>'UNKNOWN' limit 1)))
  then missing:=missing||jsonb_build_array('need.ends_at');end if;
 end if;
 if (location#>>'{geography,mode}'='REMOTE' or v_mixed) and not exists(select 1 from jsonb_array_elements(facts) f
  where f->>'key'='need.handoff' and f->>'status'<>'UNKNOWN' and private.taxonomy_handoff_valid_v1(f->'value'))
 then missing:=missing||jsonb_build_array('need.handoff');end if;
 select coalesce(jsonb_agg(x order by x),'[]'::jsonb) into missing from (select distinct value x from jsonb_array_elements(missing)) keys;
 policy:=private.ai_task_review_policy(location->>'taskCountryCode');
 -- Identical refreshes reuse the same immutable review without extending expiry.
 select r.envelope into envelope from private.ai_task_reviews r where r.account_id=u and r.conversation_id=c.id
  and r.source_hash=source_fingerprint and r.policy_binding=policy and r.expires_at>clock_timestamp()
  and r.envelope->'missingRequired'=missing
  and (jsonb_array_length(missing)=0 or r.envelope->'canAccept'='false'::jsonb)
  and ((r.envelope->'replacement')-'targetNeedId') is not distinct from (replacement-'targetNeedId')
  and (not exists(select 1 from jsonb_array_elements(facts) identity_fact
 where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb) or r.envelope->'canAccept'='false'::jsonb)
  and r.envelope ? 'classificationState'
  and r.envelope->>'classificationState'='READY'
  and (location#>>'{geography,mode}' is distinct from 'REMOTE' or exists(
    select 1 from jsonb_array_elements(r.envelope->'publicProjection') f
    where f->>'key'='need.handoff' and f->>'status'<>'UNKNOWN'
      and private.taxonomy_handoff_valid_v1(f->'value')))
  and r.envelope->>'classificationCatalogFingerprint'=CASE WHEN v_typed THEN private.taxonomy_catalog_snapshot_v2()->>'catalogFingerprint' ELSE private.taxonomy_admission_fingerprint_v1() END
  and r.envelope->'location' is not distinct from coalesce(location,'null'::jsonb)
  and (r.envelope->>'responseDeadline')::timestamptz is not distinct from p_response_deadline
  order by r.created_at desc,r.id limit 1;
 if found then return envelope; end if;
 envelope:=jsonb_build_object('reviewId',rid,'accountId',u,'conversationId',c.id,'schemaVersion','NEED_FACT_V2',
  'draftId',c.bound_need_id,'draftRevision',coalesce(n.revision,0),
  'factsRevision',source_fingerprint,'sourceTurnRevision',coalesce((select max(sequence_no) from public.ai_messages where conversation_id=c.id),0),
  'geographyRevision',old_location->>'revision','expiresAt',expires,'responseDeadline',p_response_deadline,
  'publicProjection',coalesce((select jsonb_agg(f order by f->>'key') from jsonb_array_elements(facts) f where f->>'privacyClass'='PUBLIC'),'[]'::jsonb),
  'ownerPrivateProjection',coalesce((select jsonb_agg(f order by f->>'key') from jsonb_array_elements(facts) f where f->>'privacyClass'='PRIVATE'),'[]'::jsonb),
  'location',location,'missingRequired',missing,'safety',review->>'safety',
  'canAccept',jsonb_array_length(missing)=0 and location is not null and review->>'safety'<>'BLOCK'
   and not exists(select 1 from jsonb_array_elements(facts) identity_fact
 where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
   and not exists(select 1 from private.ai_need_turn_commands where conversation_id=c.id and state='PROCESSING'));
 -- The published Need review owns the exact service text and geography mode.
 -- Gemini hints are revalidated against current source and catalog by the
 -- private projection before they enter the signed owner review.
 select f->>'value' into v_service from jsonb_array_elements(facts) f
   where f->>'key'='need.category' and f->>'status'<>'UNKNOWN'
   order by f->>'id' limit 1;
 v_scope:=location#>>'{geography,mode}';
 v_mode:=case when v_scope='REMOTE' then 'REMOTE'
   when v_scope in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') then 'ON_SITE'
   else null end;
 if v_service is not null and v_mode is not null then
   v_slots:=jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_mode));
   if v_mixed then v_slots:=v_slots||jsonb_build_array(jsonb_build_object('service',v_service,'mode','REMOTE')); end if;
   v_projection:=private.taxonomy_review_candidate_projection_v2('NEED_SERVICE',jsonb_build_array(v_service),v_slots,u,c.id);
 else
   v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION',
     'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
 end if;
 -- The typed owner fact is the only task handoff authority. Hints cannot add a
 -- hidden routing constraint; conflicts stay unresolved before the digest.
 select f->'value' into v_handoff from jsonb_array_elements(facts) f
   where f->>'key'='need.handoff' and f->>'status'<>'UNKNOWN';
 if v_typed and v_projection->>'status'='READY' then
   if (v_mode='REMOTE' or v_mixed) and (v_handoff is null or not private.taxonomy_handoff_valid_v1(v_handoff)) then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb);
   elsif exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') x
       where x->>'mode'='REMOTE' and x->'handoff' is distinct from v_handoff) then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb);
   else
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','NEED_SERVICE','catalogVersion',v_projection->'classificationCatalogVersion',
       'catalogFingerprint',v_projection->'classificationCatalogFingerprint','proposals',
       (select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'NEED_SERVICE',v_slots);
   end if;
 elsif v_mode='REMOTE' and (v_handoff is null or not private.taxonomy_handoff_valid_v1(v_handoff)) then
   v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   envelope:=envelope||jsonb_build_object('canAccept',false,'missingRequired',missing);
 elsif v_projection->>'status'='READY' and v_mode='REMOTE' then
   if v_projection#>'{classificationCandidates,0,handoff}' is not null
      and v_projection#>'{classificationCandidates,0,handoff}' is distinct from v_handoff then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
     envelope:=envelope||jsonb_build_object('canAccept',false);
   elsif v_handoff is not null then
     v_projection:=jsonb_set(v_projection,'{classificationCandidates,0,handoff}',v_handoff,true);
   end if;
 end if;
 -- Owner sees service and geography in the *existing* publicProjection + location.
 -- Additive signed keys are computed BEFORE the original digest, never after.
 envelope:=envelope||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint',
   'reviewedServiceModes',v_projection->'reviewedServiceModes');
 if v_typed then
   envelope:=envelope||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
   if v_projection->>'status' is distinct from 'READY' then
     envelope:=envelope||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 if replacement is not null then envelope:=envelope||jsonb_build_object('replacement',replacement);end if;
 envelope:=envelope||jsonb_build_object('displayedContentDigest',encode(extensions.digest(jsonb_build_object('envelope',envelope,'policy',policy)::text,'sha256'),'hex'));
 insert into private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,expires_at)
 values(rid,u,c.id,profile_id,source_fingerprint,policy,envelope,expires);
 return envelope;
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_source text;v_hints jsonb;v_modes jsonb:='[]'::jsonb;v_item jsonb;v_projection jsonb;
 v_context jsonb;v_retained jsonb:='[]'::jsonb;v_plans jsonb:='[]'::jsonb;v_one jsonb;v_saved_item jsonb;v_plan jsonb;
 v_version bigint;v_fingerprint text;
 v_initial jsonb;v_typed boolean;v_capture jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 -- V2 review admission agrees with the client: unresolved CLARIFY is not consent to Save.
 -- V1 compatibility stays unchanged until the typed cutover.
 if v_typed and s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- AI-12: frozen V1 legacy values are read-only, never normalized or edited.
 if exists(select 1 from unnest(array['tools','vehicles','licenses','teamCapacity','availability']) as retired(key)
   where s.candidate->retired.key is distinct from v_initial->retired.key)
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 -- Always construct a fresh owned review and recompute current declarations.
 -- The previous-review SELECT had no consumer; do not evaluate a legacy fingerprint for a discarded row.
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Use only hints bound to the authenticated worker, this conversation, and
 -- the exact CURRENT candidate/revision/base_hash. They are suggestions only.
 v_source:=encode(extensions.digest(
   convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex');
 if v_typed then
  select h.proposals into v_hints from private.work_taxonomy_gemini_turn_hints_v1 h
   where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
    and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
   order by h.created_at desc,h.id desc limit 1;
 else
 select h.proposals into v_hints from private.work_taxonomy_turn_hints_resolved_v1 h
 where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
   and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
   and h.catalog_version=(select catalog_version from private.work_taxonomy_control where singleton=true)
 order by h.created_at desc,h.id desc limit 1;
 end if;
 if jsonb_typeof(v_hints)='array' then
   for v_item in select value from jsonb_array_elements(v_hints) loop
     if v_item->>'mode' in ('ON_SITE','REMOTE')
       and v_item->>'action' in ('REUSE_EXISTING','REUSE_ALIAS','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH') then
       v_modes:=v_modes||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode'));
     end if;
   end loop;
 end if;

 -- Reuse only independently bound, unchanged services from this owner's
 -- current profile. Any current hint for a service (including invalid/null
 -- modes or actions) takes precedence and prevents silent old-mode fallback.
 perform 1 from private.work_taxonomy_worker_bindings_v1 binding
   where binding.owner_account_id=auth.uid() and binding.profile_id=s.profile_id for share;
 perform 1 from private.worker_execution_mode_choices choice
   where choice.worker_profile_id=s.profile_id for share;
 perform 1 from private.taxonomy_confirmed_worker_modes_v1 mode
   where mode.worker_account_id=auth.uid() for share;
 perform 1 from private.work_taxonomy_worker_capabilities capability
   where capability.worker_account_id=auth.uid() for share;
 v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
 -- An untouched new session may also reuse the current DRAFT Save witness
 -- validated by context. Any user turn/edit or hint excludes this fallback.
 for v_item in select value from jsonb_array_elements((v_context->'savedServices')||
   case when s.revision=0 and s.candidate=private.worker_ai_initial(auth.uid())
     and not exists(select 1 from private.worker_ai_turns t where t.conversation_id=p_conversation_id)
     and not exists(select 1 from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.account_id=auth.uid() and h.conversation_id=p_conversation_id)
   then v_context->'draftServices' else '[]'::jsonb end) loop
   if not exists(select 1 from jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
     where private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
   and not exists(
     -- Absence in the newest turn cannot undo a prior explicit change in this
     -- conversation. A stale proposal may prevent fallback, never grant it.
     select 1 from (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and h.source_fingerprint is distinct from v_source
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
       order by h.created_at desc,h.id desc limit 1) previous
     where exists(select 1 from jsonb_array_elements(previous.proposals) p
       where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
       and (p->>'action' is distinct from 'REUSE_EXISTING' or not exists(
         select 1 from jsonb_array_elements(v_context->'savedServices') saved
         where saved->>'service'=v_item->>'service' and saved->>'mode'=p->>'mode'
           and saved->>'categoryId'=p->>'categoryId' and saved->'handoff' is not distinct from p->'handoff')))
     or exists(select 1 from jsonb_array_elements(v_context->'savedServices') saved
       where saved->>'service'=v_item->>'service' and not exists(
         select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
           and saved->>'mode'=p->>'mode' and saved->>'categoryId'=p->>'categoryId'
           and saved->'handoff' is not distinct from p->'handoff')))
   then
     v_modes:=v_modes||jsonb_build_array(jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode'));
     v_retained:=v_retained||jsonb_build_array(v_item);
   end if;
 end loop;
 select coalesce(jsonb_agg(m.value ORDER BY skill.ord,m.value->>'mode'),'[]'::jsonb) into v_modes
 from jsonb_array_elements(v_modes) m(value) join jsonb_array_elements(s.candidate->'skills') with ordinality skill(value,ord)
   on skill.value=to_jsonb(m.value->>'service');
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 if not v_typed and v_projection->>'status' in ('READY','PENDING_CLASSIFICATION') and v_retained<>'[]'::jsonb then
   select catalog_version into v_version from private.work_taxonomy_control where singleton;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   -- Existing per-service projection validates every new plan. Only a verified
   -- saved semantic ID may fill a missing old synonym, without a new model call.
   for v_item in select value from jsonb_array_elements(v_modes) loop
     v_one:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',
       jsonb_build_array(v_item->>'service'),jsonb_build_array(v_item),auth.uid(),p_conversation_id);
     select value into v_saved_item from jsonb_array_elements(v_retained) x(value)
       where value->>'service'=v_item->>'service' and value->>'mode'=v_item->>'mode';
     if v_one->>'status'='READY' then
       v_plan:=v_one#>'{classificationCandidates,0}';
       if v_saved_item is not null and v_plan->>'categoryId' is distinct from v_saved_item->>'categoryId' then
         v_plans:='[]'::jsonb;exit;
       end if;
     elsif v_one->>'status'='PENDING_CLASSIFICATION' and v_saved_item is not null then
       select jsonb_build_object('action','REUSE_EXISTING','service',v_item->>'service','mode',v_item->>'mode',
         'categoryId',c.id,'categoryLabel',c.label,'categoryParentId',c.parent_id,
         'reason','Previously signed and saved service identity','catalogVersion',v_version)
       into v_plan from private.work_taxonomy_categories c where c.id::text=v_saved_item->>'categoryId'
         and c.state='ESTABLISHED' and private.taxonomy_category_path_valid_v1(c.id)
         and private.taxonomy_risk_triage_v1(v_item->>'service')='LOW_RISK_CANDIDATE'
         and private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE';
       if v_plan is null then v_plans:='[]'::jsonb;exit;end if;
     else v_plans:='[]'::jsonb;exit;end if;
     if v_saved_item ? 'handoff' then v_plan:=v_plan||jsonb_build_object('handoff',v_saved_item->'handoff');end if;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   end loop;
   if jsonb_array_length(v_plans)=jsonb_array_length(v_modes) and pg_column_size(v_plans)<=16000
      and v_version=(select catalog_version from private.work_taxonomy_control where singleton)
      and v_fingerprint=private.taxonomy_admission_fingerprint_v1() then
     v_projection:=v_projection||jsonb_build_object('status','READY','classificationCandidates',v_plans,
       'reviewedServiceModes',v_modes,'visibleServices',v_modes,
       'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
   else v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',s.candidate->'skills','[]'::jsonb);end if;
 end if;
 -- A projected mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 if v_typed then
   if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',(select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
   doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 else
   v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 end if;
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (CASE WHEN v_typed THEN doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
      ELSE private.worker_remote_review_ready_v1(doc) END) IS NOT TRUE
    and (doc->>'classificationState'='READY'
      and jsonb_array_length(private.validate_worker_areas_v1(
        coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 if v_typed and doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_modes jsonb;v_projection jsonb;v_ordinary jsonb;v_context jsonb;
 v_initial jsonb;v_typed boolean;v_capture jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 -- V2 review admission agrees with the client: unresolved CLARIFY is not consent to Save.
 -- V1 compatibility stays unchanged until the typed cutover.
 if v_typed and s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- AI-12: frozen V1 legacy values are read-only, never normalized or edited.
 if exists(select 1 from unnest(array['tools','vehicles','licenses','teamCapacity','availability']) as retired(key)
   where s.candidate->retired.key is distinct from v_initial->retired.key)
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 -- Always construct a fresh owned review and recompute current declarations.
 -- The previous-review SELECT had no consumer; do not evaluate a legacy fingerprint for a discarded row.
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Reject missing or unbounded selections. Never infer a mode from skills,
 -- location, model hints or the global worker execution-mode default.
 IF jsonb_typeof(p_selected_modes) IS DISTINCT FROM 'array'
 OR jsonb_array_length(p_selected_modes) NOT BETWEEN 1 AND 24
 OR pg_column_size(p_selected_modes)>8000
 THEN RAISE EXCEPTION 'WORKER_EXPLICIT_MODES_INVALID' USING errcode='22023'; END IF;
 v_modes:=p_selected_modes;
 -- Exact/alias reuse or a validated new child. The signed review contains the
 -- proposed parent and full path, which the owner sees before saving.
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 -- Selecting a mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 -- Reuse the ordinary owner's fresh signed continuity only for the identical
 -- complete selection. A changed mode, stale source/catalog or unresolved plan
 -- must continue through this explicit selection's original result.
 if v_projection->>'status'='PENDING_CLASSIFICATION' then
   v_ordinary:=public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate);
   if v_ordinary->>'classificationState'='READY' and v_ordinary->'canAccept'='true'::jsonb
      and v_ordinary->'reviewedServiceModes'=p_selected_modes then
     return v_ordinary;
   end if;
 end if;
 if v_typed then
   if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',(select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
   doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 else
   v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 end if;
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (CASE WHEN v_typed THEN doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
      ELSE private.worker_remote_review_ready_v1(doc) END) IS NOT TRUE
    and (doc->>'classificationState'='READY' and jsonb_array_length(private.validate_worker_areas_v1(coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 if v_typed and doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

RESET lock_timeout; RESET statement_timeout;
-- ===== need_mixed_execution_application_candidate.sql =====
-- SOURCE ONLY: qualify after the canonical typed catalog, owned review/binding and shared matcher.
-- Reuse the existing application scope candidate; do not install superseded mixed foundation columns.

SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
ALTER TABLE private.response_application_snapshots ADD COLUMN execution_scope text;
ALTER TABLE private.response_application_snapshots ADD CONSTRAINT response_execution_scope_chk
 CHECK(execution_scope IS NULL OR execution_scope IN ('ON_SITE','REMOTE'));
COMMENT ON COLUMN private.response_application_snapshots.execution_scope IS
 'Explicit reviewed execution alternative on this immutable response version. NULL preserves old single-mode receipts.';
-- Reuse current WI-17 privacy authority. Preserve grant/revoke/reveal public functions.
DO $privacy_preimage$ BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.agreement_exact_location_applicable_v1(uuid)'::regprocedure) IS DISTINCT FROM 'a410292861ff465f65ee38ed48d1115c'
 OR (SELECT proacl::text FROM pg_proc WHERE oid='private.agreement_exact_location_applicable_v1(uuid)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres}'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_set_contact_grant(uuid,text,boolean)'::regprocedure) IS DISTINCT FROM '46e7ebefd667c6ed169e73a7a91e14cc'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_reveal_contact(uuid,text)'::regprocedure) IS DISTINCT FROM 'c7748353bbe914d8e6b78cf4e233ba32'
 THEN RAISE EXCEPTION 'MIXED_WI17_PRIVACY_PREIMAGE_DRIFT'; END IF;
END $privacy_preimage$;
-- Manual application uses the reviewed task alternatives, not proactive matching.
-- Existing hard admission is supplied by the caller; no profile service/area is
-- added or inferred. REMOTE must have the task's current signed handoff; a
-- manual applicant explicitly chooses that offered alternative without needing
-- a saved profile service or its proactive matching witness.
CREATE FUNCTION private.application_execution_scopes_v1(p_need_id uuid,p_worker_account_id uuid,p_match jsonb)
RETURNS text[] LANGUAGE sql STABLE SET search_path='pg_catalog'
AS $scope$
 SELECT CASE WHEN coalesce((p_match->>'responseAllowed')::boolean,false) THEN
   ARRAY(SELECT s.scope FROM unnest(ARRAY['ON_SITE','REMOTE']::text[]) WITH ORDINALITY s(scope,ord)
     WHERE private.taxonomy_need_scope_admitted_v2(p_need_id,s.scope)
     ORDER BY s.ord)
 ELSE ARRAY[]::text[] END;
$scope$;
REVOKE ALL ON FUNCTION private.application_execution_scopes_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.assert_application_execution_scope_v1(p_need_id uuid,p_worker_account_id uuid,p_mode text,p_mixed boolean,p_scope text,p_match jsonb)
RETURNS void LANGUAGE plpgsql STABLE SET search_path='pg_catalog'
AS $scope$
BEGIN
 IF p_mixed IS TRUE OR private.taxonomy_need_mixed_declared_v2(p_need_id) THEN
  IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE')
   OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)
  THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_REQUIRED' USING errcode='22023'; END IF;
 ELSIF p_scope IS NOT NULL AND (p_scope IS DISTINCT FROM (CASE WHEN p_mode='REMOTE' THEN 'REMOTE'
  WHEN p_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
  OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)) THEN
  -- An explicitly scoped receipt remains bound to the current typed admission,
  -- even when a former mixed task no longer admits its REMOTE alternative.
  RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_INVALID' USING errcode='22023';
 END IF;
END $scope$;
REVOKE ALL ON FUNCTION private.assert_application_execution_scope_v1(uuid,uuid,text,boolean,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(p_agreement_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='pg_catalog'
AS $location$
 SELECT EXISTS(SELECT 1 FROM public.agreements a JOIN public.needs n ON n.id=a.need_id
  LEFT JOIN public.agreement_versions first_version ON first_version.agreement_id=a.id AND first_version.version=1
  LEFT JOIN public.agreement_versions current_version ON current_version.agreement_id=a.id AND current_version.version=a.current_version
  WHERE a.id=p_agreement_id AND n.execution_location_mode IS DISTINCT FROM 'REMOTE'
   AND coalesce((SELECT e.mode='PHYSICAL' FROM public.agreement_execution e WHERE e.agreement_id=a.id),
       n.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED'),false)
   AND NOT EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.mode='REMOTE')
   AND CASE WHEN (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')) OR first_version.terms ? 'executionScope' OR current_version.terms ? 'executionScope'
      THEN first_version.terms->>'executionScope'='ON_SITE' AND current_version.terms->>'executionScope'='ON_SITE'
       AND EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.agreement_version=a.current_version AND e.mode='PHYSICAL')
      ELSE true END);
$location$;
REVOKE ALL ON FUNCTION private.agreement_exact_location_applicable_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
DO $preimage$ DECLARE target regprocedure:=to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text, text, integer)'); BEGIN IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM 'f06fbea1b35c3c95485cb96f221c872f' THEN RAISE EXCEPTION 'MIXED_SCOPE_RPC_PREIMAGE_DRIFT'; END IF; END $preimage$;
CREATE FUNCTION public.rpc_submit_response_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_location_ready boolean := false;
  u uuid := auth.uid();
  n public.needs;
  v_profile public.app_profiles;
  v_resp public.marketplace_responses;
  v_command private.response_submit_commands;
  v_match jsonb;
  v_content_hash text;
  v_capacity jsonb;
  v_request_hash text;
  v_result jsonb;
  v_version integer;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
begin
  if u is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;

  if p_client_request_id is null
     or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception using errcode='22023', message='INVALID_CLIENT_REQUEST_ID';
  end if;

  -- Contacts are exchanged after the Agreement, never in an application note.
  if private.text_has_contact_v1(p_scope_note) then
    raise exception using errcode='22023', message='APPLICATION_NOTE_CONTACT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(u::text || ':' || p_client_request_id, 7241)
  );

  -- Bind only the semantic client command. Server-derived profile/Need snapshot
  -- intentionally does not enter the request hash, so a retry after a committed
  -- response replays the exact first result even if current context later moves.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

  select * into v_command
    from private.response_submit_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- Shared mutation lock order remains Need first.
  select * into n
    from public.needs
   where id = p_need_id
   for update;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  if not private.accounts_same_world(n.requester_account_id, u) then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  select * into v_command
    from private.response_submit_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id
   for update;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  if n.status not in ('PUBLISHED','SELECTION') then
    raise exception using errcode='22023', message='NEED_NOT_OPEN';
  end if;

  if n.requester_account_id = u then
    raise exception using errcode='42501', message='OWN_NEED';
  end if;

  -- Owner decision 2026-11-20: a withdrawn application is final for this task. The newest sent application
  -- decides, the same row rpc_get_my_task_relations shows; a replay of an earlier command already returned above.
  if (select r.status from public.marketplace_responses r
       where r.need_id = p_need_id and r.worker_account_id = u and r.status <> 'DRAFT'
       order by r.created_at desc, r.id desc limit 1) = 'WITHDRAWN' then
    raise exception using errcode='P0001', message='APPLICATION_WITHDRAWN_FINAL',
      hint='Povukli ste prijavu za ovaj zadatak. Ponovna prijava nije moguća.';
  end if;

  -- O-31 (owner, 06.12.2026): a cancelled Dogovor is final for this worker on this task, as a withdrawal is (owner, 20.11.2026).
  -- rpc_cancel_agreement returns the chosen application to NOT_SELECTED, so without this a new application could be sent and chosen.
  if exists (select 1 from public.agreements a
              where a.need_id = p_need_id and a.worker_account_id = u and a.status = 'CANCELLED') then
    raise exception using errcode='P0001', message='AGREEMENT_CANCELLED_FINAL',
      hint='Saradnja na ovom zadatku je otkazana. Ponovna prijava nije moguća.';
  end if;

  if n.response_deadline is not null
     and n.response_deadline <= statement_timestamp() then
    raise exception using errcode='22023', message='RESPONSE_WINDOW_EXPIRED';
  end if;

  -- New work uses the same actual task-time boundary as search/dispatch.
  -- Replay already returned above; evaluate after the Need lock was acquired.
  if not private.need_search_time_admitted_v1(n.id,clock_timestamp()) then
    raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
      hint='Vreme za ovaj zadatak je isteklo.';
  end if;

  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  -- Lock the current Worker profile after the Need. ACTIVE alone is not enough
  -- for legacy rows: P0C-02 rechecks the exact RU-1 minimum readiness facts.
  select * into v_profile
    from public.app_profiles p
   where p.id = p_worker_profile_id
   for update;

  if not found
     or v_profile.account_id <> u
     or v_profile.kind <> 'WORKER' then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  IF v_profile.profile_status='ACTIVE'
    AND char_length(btrim(coalesce(v_profile.display_name,'')))>=2
    AND cardinality(coalesce(v_profile.skills,'{}'))>=1 THEN
  -- An ACTIVE worker can have saved work areas without a legacy city.
  -- Read only the existing owned Save projection; invalid areas fail closed.
  v_location_ready := char_length(btrim(coalesce(v_profile.city,''))) >= 2
    OR private.worker_remote_only_activation_ready_v1(v_profile.account_id,v_profile.skills) IS TRUE;
  IF v_location_ready IS NOT TRUE THEN
    BEGIN
      v_location_ready := jsonb_array_length(private.validate_worker_areas_v1(
        private.worker_saved_areas_v1(v_profile.account_id))) > 0;
    EXCEPTION WHEN SQLSTATE '22023' THEN
      v_location_ready := false;
    END;
  END IF;
  END IF;
  if v_profile.profile_status <> 'ACTIVE'
     or char_length(btrim(v_profile.display_name)) < 2
     or v_location_ready IS NOT TRUE
     or cardinality(v_profile.skills) < 1 then
    raise exception using errcode='P0001', message='WORKER_PROFILE_NOT_READY';
  end if;

  select coalesce(sum(s.covered_slots), 0)::integer
    into v_selected_slots
    from public.need_selections s
   where s.need_id = n.id
     and s.status = 'SELECTED';

  v_remaining_slots := greatest(0, n.required_slots - v_selected_slots);

  if v_remaining_slots < 1 then
    raise exception using errcode='P0001', message='NEED_FULL';
  end if;

  if p_covered_slots is null or p_covered_slots < 1 then
    raise exception using errcode='22023', message='INVALID_COVERED_SLOTS';
  end if;

  -- WPP01: people are committed per offer; the personal profile is not a team limit.
  -- Existing remaining-slot and pricing checks below remain authoritative.

  if p_covered_slots > v_remaining_slots then
    raise exception using
      errcode='22023',
      message='NEED_REMAINING_CAPACITY_EXCEEDED',
      detail=format('covered=%s,remaining=%s', p_covered_slots, v_remaining_slots);
  end if;

  perform private.assert_application_price_v5(n, p_covered_slots, p_price_rsd);

  if (p_proposed_start_at is null) <> (p_proposed_end_at is null)
     or (
       p_proposed_start_at is not null
       and p_proposed_end_at is not null
       and p_proposed_start_at >= p_proposed_end_at
     ) then
    raise exception using errcode='22023', message='INVALID_PROPOSED_INTERVAL';
  end if;

  if exists (
    select 1
      from public.marketplace_responses r
     where r.need_id = p_need_id
       and r.worker_account_id = u
       and (
         r.status = 'SELECTED'
         or exists (
           select 1
             from public.agreements a
            where a.selected_response_id = r.id
              and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
         )
       )
  ) then
    raise exception using errcode='P0001', message='RESPONSE_ALREADY_SELECTED';
  end if;

  if p_proposed_start_at is null and n.schedule_kind='FIXED_WINDOW'
    and (n.starts_at is null or not isfinite(n.starts_at)
      or (n.ends_at is not null and (not isfinite(n.ends_at) or n.starts_at>=n.ends_at))) then
    raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
  end if;
  -- Start-only appointment cannot accept a new offer after its start while lifecycle tick catches up.
  if n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
     and n.starts_at is not null and n.starts_at<=statement_timestamp() then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;
  v_match := private.match_detail_for_calendar_interval(p_need_id, p_worker_profile_id,
    coalesce(p_proposed_start_at,case when n.schedule_kind='FIXED_WINDOW' and n.ends_at is not null then n.starts_at end),
    coalesce(p_proposed_end_at,case when n.schedule_kind='FIXED_WINDOW' and n.ends_at is not null then n.ends_at end));
  if not coalesce((v_match->>'responseAllowed')::boolean, false) then
    raise exception using
      errcode='P0001',
      message='WORKER_NOT_ELIGIBLE',
      detail=coalesce((v_match->'hardBlockers')::text, '[]');
  end if;

  PERFORM private.assert_application_execution_scope_v1(n.id,u,n.execution_location_mode,(n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')),p_execution_scope,v_match);
  select * into v_resp
    from public.marketplace_responses r
   where r.need_id = p_need_id
     and r.worker_account_id = u
     and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
   order by r.created_at desc
   limit 1
   for update;

  -- Content identity includes the server-derived self-declared capability/team
  -- snapshot. It is not public trust/verification and is never copied into the
  -- global public profile DTO.
  -- Preserve the existing profile/matching eligibility. This is a legal fact
  -- for the exact application and never adds a service, mode or work area.
  PERFORM private.closure_assert_open(u);
  PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);
  IF v_capacity IS NOT NULL THEN
    IF (p_provider_capacity IS NOT NULL AND p_provider_capacity IS DISTINCT FROM v_capacity->>'capacity') OR (p_expected_capacity_revision IS NOT NULL AND p_expected_capacity_revision IS DISTINCT FROM (v_capacity->>'revision')::integer) THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';
    END IF;
  ELSE
    IF p_expected_capacity_revision IS NULL THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023'; END IF;
    IF p_expected_capacity_revision <> 0 THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
    v_capacity := private.application_capacity_declare_v1(u,n.category_id,p_provider_capacity);
  END IF;
  v_content_hash := encode(sha256(convert_to((jsonb_build_object(
    'needRevision', n.revision,
    'pricingMode', n.mode,
    'applicationPriceBasis', (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'priceRsd', p_price_rsd,
    'coveredSlots', p_covered_slots,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(btrim(p_scope_note), ''),
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'workerTeamCapacity', v_profile.team_capacity,
    'workerSkills', to_jsonb(v_profile.skills),
    'workerTools', '[]'::jsonb,
    'workerLicenses', to_jsonb(v_profile.licenses),
    'workerVehicles', '[]'::jsonb
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

  if v_resp.id is null then
    insert into public.marketplace_responses (
      need_id, worker_account_id, worker_profile_id, response_kind, status,
      submitted_against_need_revision, current_version, covered_slots,
      price_rsd, price_basis, proposed_start_at, proposed_end_at, scope_note, submitted_at
    ) values (
      p_need_id, u, p_worker_profile_id, 'OFFER', 'SUBMITTED', n.revision, 1,
      p_covered_slots, p_price_rsd, (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end), p_proposed_start_at, p_proposed_end_at,
      coalesce(p_scope_note, ''), statement_timestamp()
    )
    returning * into v_resp;
    v_version := 1;
  else
    v_version := v_resp.current_version + 1;
    update public.marketplace_responses
       set current_version = v_version,
           status = 'SUBMITTED',
           submitted_against_need_revision = n.revision,
           covered_slots = p_covered_slots,
           price_rsd = p_price_rsd,
           price_basis = (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
           proposed_start_at = p_proposed_start_at,
           proposed_end_at = p_proposed_end_at,
           scope_note = coalesce(p_scope_note, ''),
           submitted_at = statement_timestamp(),
           withdrawn_at = null
     where id = v_resp.id
     returning * into v_resp;
  end if;

  insert into public.marketplace_response_versions (
    response_id, version, need_revision, covered_slots, price_rsd, price_basis,
    proposed_start_at, proposed_end_at, scope_note, content_hash
  ) values (
    v_resp.id, v_version, n.revision, p_covered_slots, p_price_rsd, (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    p_proposed_start_at, p_proposed_end_at, coalesce(p_scope_note, ''),
    v_content_hash
  );

  insert into private.response_application_snapshots (
    response_id, response_version, snapshot_schema,
    worker_profile_id, worker_team_capacity, covered_slots,
    need_required_slots, need_selected_slots_before_submit,
    need_remaining_slots_before_submit, pricing_mode, requester_price_rsd,
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id, execution_scope
  ) values (
    v_resp.id, v_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, p_covered_slots,
    n.required_slots, v_selected_slots, v_remaining_slots,
    n.mode, n.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid, p_execution_scope
  );

  update public.opportunity_deliveries
     set status = 'RESPONDED',
         responded_at = statement_timestamp()
   where need_id = p_need_id
     and need_revision = n.revision
     and worker_account_id = u
     and status in ('READY','SEEN');

  v_result := jsonb_build_object(
    'responseId', v_resp.id,
    'applicationId', v_resp.id,
    'version', v_version,
    'needRevision', n.revision,
    'contentHash', v_content_hash,
    'status', v_resp.status,
    'pricingMode', n.mode,
    'applicationPriceBasis', (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'providerCapacity', v_capacity,
    'authoritative', true,
    'idempotentReplay', false
  ) || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END;

  insert into private.response_submit_commands (
    worker_account_id, client_request_id, request_hash,
    response_id, response_version, result
  ) values (
    u, p_client_request_id, v_request_hash,
    v_resp.id, v_version, v_result
  );

  -- PRE-V3: persisted version trigger owns Application semantic events.

  return v_result;
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) TO authenticated;
DO $preimage$ DECLARE target regprocedure:=to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text, text, integer)'); BEGIN IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '37c01cd28eb1f97eb4b3f1c610787f9c' THEN RAISE EXCEPTION 'MIXED_SCOPE_RPC_PREIMAGE_DRIFT'; END IF; END $preimage$;
CREATE FUNCTION public.rpc_read_response_submit_result_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_request_hash text;
  v_command private.response_submit_commands%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;
  -- The exact submit command hash, without reading today's task or profile.
  -- This owner-only receipt lookup never attempts the uncertain write again.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');
  select * into v_command from private.response_submit_commands
    where worker_account_id=u and client_request_id=p_client_request_id;
  if not found then
    return jsonb_build_object('found',false,'authoritative',true,'result',null);
  end if;
  if v_command.request_hash <> v_request_hash then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
  end if;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) TO authenticated;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text, text, integer)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM 'f06fbea1b35c3c95485cb96f221c872f' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_submit_response_with_capacity_v1'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_submit_response_with_scope_v2(p_need_id,p_need_revision,p_worker_profile_id,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_client_request_id,p_provider_capacity,p_expected_capacity_revision,NULL::text);
END;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_submit_response_with_capacity_v1'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_select_response(uuid, integer, uuid, integer, text, text)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.proconfig=ARRAY['search_path=public, pg_temp']::text[]) IS DISTINCT FROM '520a6a17151661d4eba8fa930636c407' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_select_response'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_select_response(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_location_ready boolean := false;
  uid uuid := auth.uid();
  v_need public.needs%rowtype;
  v_resp public.marketplace_responses%rowtype;
  v_ver public.marketplace_response_versions%rowtype;
  v_price_snapshot private.response_application_snapshots%rowtype;
  v_requested_ver public.marketplace_response_versions%rowtype;
  v_profile public.app_profiles%rowtype;
  v_command private.selection_commands%rowtype;
  v_policy private.connection_policy_versions%rowtype;
  v_selection_id uuid;
  v_agreement_id uuid;
  v_covered integer;
  v_terms jsonb;
  v_match jsonb;
  v_execution_scope text;
  v_request_hash text;
  v_legacy_selected_by uuid;
  v_legacy_need_revision integer;
  v_legacy_response_id uuid;
  v_legacy_covered_slots integer;
  v_legacy_agreement_id uuid;
  v_legacy_response_version integer;
  v_legacy_content_hash text;
begin
  if uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  if p_client_request_id is null
     or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode = '22023';
  end if;

  select * into v_requested_ver
    from public.marketplace_response_versions
   where response_id = p_response_id
     and version = p_response_version;

  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'requesterAccountId', uid,
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'responseId', p_response_id,
    'responseVersion', p_response_version,
    'contentHash', p_content_hash,
    'coveredSlots', v_requested_ver.covered_slots
  )::text, 'UTF8')), 'hex');

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(uid::text || ':' || p_client_request_id, 7242)
  );

  select * into v_command
    from private.selection_commands c
   where c.requester_account_id = uid
     and c.client_request_id = p_client_request_id;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode = '22023';
    end if;
    return v_command.agreement_id;
  end if;

  -- Pre-P0D-02/P0D-03 historical rows remain authoritative and are not
  -- retroactively charged or given fabricated activation receipts.
  select s.selected_by_account_id,
         s.need_revision,
         s.response_id,
         s.covered_slots,
         a.id,
         nullif(av.terms->>'response_version','')::integer,
         av.content_hash
    into v_legacy_selected_by,
         v_legacy_need_revision,
         v_legacy_response_id,
         v_legacy_covered_slots,
         v_legacy_agreement_id,
         v_legacy_response_version,
         v_legacy_content_hash
    from public.need_selections s
    join public.agreements a on a.selection_id = s.id
    left join public.agreement_versions av
      on av.agreement_id = a.id and av.version = 1
   where s.need_id = p_need_id
     and s.client_request_id = p_client_request_id;

  if found then
    if v_legacy_selected_by <> uid then
      raise exception 'NOT_REQUESTER' using errcode = '42501';
    end if;
    if v_legacy_need_revision <> p_need_revision
       or v_legacy_response_id is distinct from p_response_id
       or (v_requested_ver.response_id is not null
           and v_legacy_covered_slots <> v_requested_ver.covered_slots)
       or (v_legacy_response_version is not null
           and v_legacy_response_version <> p_response_version)
       or (v_legacy_content_hash is not null
           and v_legacy_content_hash <> p_content_hash) then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode = '22023';
    end if;
    return v_legacy_agreement_id;
  end if;

  select * into v_need from public.needs where id = p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_need.requester_account_id <> uid then raise exception 'NOT_REQUESTER' using errcode = '42501'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then
    raise exception 'NEED_NOT_OPEN' using errcode = 'P0001', detail = v_need.status; end if;

  if v_need.response_deadline is not null
     and v_need.response_deadline <= statement_timestamp() then
    raise exception 'RESPONSE_WINDOW_EXPIRED' using errcode = 'P0001', hint = 'Rok za prijave je istekao.';
  end if;

  -- Existing agreements and idempotent selection receipts returned above.
  -- Only a NEW selection is refused after the actual task-time boundary.
  if not private.need_search_time_admitted_v1(v_need.id,clock_timestamp()) then
    raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
      hint='Vreme za ovaj zadatak je isteklo.';
  end if;

  if v_need.revision <> p_need_revision then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'need_revision',
      hint = 'Potreba je izmenjena. Pogledajte prijave ponovo.'; end if;

  select * into v_resp from public.marketplace_responses where id = p_response_id for update;
  if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_resp.need_id <> p_need_id then raise exception 'RESPONSE_NEED_MISMATCH' using errcode = 'P0001'; end if;
  if v_resp.status not in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then
    raise exception 'RESPONSE_NOT_SELECTABLE' using errcode = 'P0001', detail = v_resp.status; end if;

  if v_resp.current_version <> p_response_version then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'response_version',
      hint = 'Uskocer je izmenio prijavu. Proverite je ponovo.'; end if;

  select * into v_ver from public.marketplace_response_versions
   where response_id = p_response_id and version = p_response_version;
  if not found then raise exception 'RESPONSE_VERSION_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_ver.content_hash <> p_content_hash then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'content_hash',
      hint = 'Uslovi prijave su izmenjeni.'; end if;
  if v_ver.need_revision <> v_need.revision then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'response_need_revision'; end if;

  select * into v_profile
    from public.app_profiles p
   where p.id = v_resp.worker_profile_id
   for share;

  IF FOUND AND v_profile.kind='WORKER' AND v_profile.account_id=v_resp.worker_account_id AND v_profile.profile_status='ACTIVE'
    AND char_length(btrim(coalesce(v_profile.display_name,'')))>=2
    AND cardinality(coalesce(v_profile.skills,'{}'))>=1 THEN
  -- An ACTIVE worker can have saved work areas without a legacy city.
  -- Read only the existing owned Save projection; invalid areas fail closed.
  v_location_ready := char_length(btrim(coalesce(v_profile.city,''))) >= 2
    OR private.worker_remote_only_activation_ready_v1(v_profile.account_id,v_profile.skills) IS TRUE;
  IF v_location_ready IS NOT TRUE THEN
    BEGIN
      v_location_ready := jsonb_array_length(private.validate_worker_areas_v1(
        private.worker_saved_areas_v1(v_profile.account_id))) > 0;
    EXCEPTION WHEN SQLSTATE '22023' THEN
      v_location_ready := false;
    END;
  END IF;
  END IF;
  if not found
     or v_profile.kind <> 'WORKER'
     or v_profile.account_id <> v_resp.worker_account_id
     or v_profile.profile_status <> 'ACTIVE'
     or char_length(btrim(v_profile.display_name)) < 2
     or v_location_ready IS NOT TRUE
     or cardinality(v_profile.skills) < 1 then
    raise exception 'WORKER_PROFILE_NOT_READY' using errcode = 'P0001',
      hint = 'Uskocer vise nema vazeci spreman profil za izbor.';
  end if;

  -- WPP01: accept the people committed by this offer, subject to the
  -- existing task remaining-slot, calendar and price checks below.

  if (v_ver.proposed_start_at is null)<>(v_ver.proposed_end_at is null) then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  if v_ver.proposed_start_at is null and v_need.schedule_kind='FIXED_WINDOW'
    and (v_need.starts_at is null or not isfinite(v_need.starts_at)
      or (v_need.ends_at is not null and (not isfinite(v_need.ends_at) or v_need.starts_at>=v_need.ends_at))) then
    raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
  end if;
  -- An old start-only task cannot be selected after its precise beginning.
  if v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is null
     and v_need.starts_at is not null and v_need.starts_at<=statement_timestamp() then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;
  v_match := private.match_detail_for_calendar_interval(p_need_id, v_resp.worker_profile_id,
    coalesce(v_ver.proposed_start_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.starts_at end),
    coalesce(v_ver.proposed_end_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.ends_at end));
  if not coalesce((v_match->>'responseAllowed')::boolean, false) then
    raise exception 'WORKER_NO_LONGER_ELIGIBLE' using errcode = 'P0001',
      detail = coalesce((v_match->'hardBlockers')::text,'[]'),
      hint = 'Uskocer vise ne ispunjava uslove Potrebe.';
  end if;

  -- Start-only selection must still reject an existing confirmed Dogovor
  -- that blocks the precise declared start. One microsecond is only a
  -- point-overlap probe, NOT a booked duration or task finish.
  if v_ver.proposed_start_at is null and v_need.schedule_kind='FIXED_WINDOW'
     and v_need.ends_at is null and
     private.worker_calendar_conflict(v_resp.worker_profile_id,v_need.starts_at,
       v_need.starts_at+interval '1 microsecond',null) then
    raise exception 'WORKER_CALENDAR_CONFLICT' using errcode='P0001';
  end if;
  v_covered := public.fn_need_covered_slots(p_need_id);
  if v_covered + v_resp.covered_slots > v_need.required_slots then
    raise exception 'OVERFILL' using errcode = 'P0001', hint = 'Ta prijava pokriva vise mesta nego sto je preostalo.'; end if;

  -- PKG-033: historical/reconfirmed offers cannot bypass today's fixed-price rule at selection.
  perform private.assert_application_price_v5(v_need, v_ver.covered_slots, v_ver.price_rsd);
  -- Selection consumes the reviewed immutable application, never a guess
  -- from today's task. Committed old selection receipts already replayed.
  if v_ver.price_basis is null or v_resp.price_basis is null then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  elsif v_ver.price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end)
     or v_resp.price_basis is distinct from v_ver.price_basis then
    raise exception 'APPLICATION_PRICE_BASIS_CHANGED' using errcode='PT409';
  end if;
  select * into v_price_snapshot from private.response_application_snapshots
    where response_id=v_ver.response_id and response_version=v_ver.version;
  if not found or v_price_snapshot.pricing_mode is distinct from v_need.mode
     or v_price_snapshot.covered_slots is distinct from v_ver.covered_slots
     or v_price_snapshot.need_required_slots is distinct from v_need.required_slots then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  end if;

  -- Consume the immutable declaration on the exact selected application
  -- version, not today's classification or provider declaration. Do not
  -- rewrite previous applications or agreements when a worker changes status.
  IF NOT coalesce(v_price_snapshot.provider_capacity IN ('PRIVATE','BUSINESS'),false)
    OR coalesce(v_price_snapshot.provider_capacity_revision,0)<=0
    OR v_price_snapshot.provider_capacity_category_id IS NULL
    OR v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id
  THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;

  v_execution_scope:=v_price_snapshot.execution_scope;
  PERFORM private.assert_application_execution_scope_v1(v_need.id,v_resp.worker_account_id,v_need.execution_location_mode,(v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE')),v_execution_scope,v_match);
  select * into v_policy
    from private.connection_policy_versions
   where policy_key='REQUESTER_SELECTION_V1' and version=1;
  if not found
     or v_policy.beneficiary_role <> 'REQUESTER'
     or v_policy.activation_reason <> 'SELECTION'
     or v_policy.charge_mode <> 'PROMOTIONAL_FREE'
     or v_policy.unit_basis <> 'HEADCOUNT'
     or v_policy.platform_cost_rsd <> 0 then
    raise exception 'CONNECTION_POLICY_NOT_READY' using errcode='55000';
  end if;

  insert into public.need_selections(
    need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,
    response_id,worker_account_id,worker_profile_id,selection_mode,status
  ) values (
    p_need_id,v_need.revision,uid,p_client_request_id,v_resp.covered_slots,
    p_response_id,v_resp.worker_account_id,v_resp.worker_profile_id,
    case when v_need.mode='FASTEST' then 'AUTO_FILL' else 'REQUESTER_SELECTS' end,
    'SELECTED'
  ) returning id into v_selection_id;

  v_terms := jsonb_build_object(
    'price_rsd',v_ver.price_rsd,'priceBasis',v_ver.price_basis,'currency','RSD',
    'pricingMode',v_price_snapshot.pricing_mode,
    'required_slots',v_price_snapshot.need_required_slots,'covered_slots',v_ver.covered_slots,
    -- Agreement calendar terms stay an honest complete pair or BOTH NULL.
    -- A declared start-only moment stays authoritative on the task; it is
    -- not a fabricated booking in private.agreement_calendar_interval().
    'proposed_start_at',coalesce(v_ver.proposed_start_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.starts_at end),
    'proposed_end_at',coalesce(v_ver.proposed_end_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.ends_at end),
    'schedule_source',case when v_ver.proposed_start_at is not null then 'APPLICATION_PROPOSAL'
      when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then 'NEED_FIXED_WINDOW' else 'UNSCHEDULED' end,
    'scope_note',v_ver.scope_note,'need_revision',v_need.revision,
    'response_version',v_ver.version,
    'providerCapacity',jsonb_build_object('capacity',v_price_snapshot.provider_capacity,
      'revision',v_price_snapshot.provider_capacity_revision,'categoryId',v_price_snapshot.provider_capacity_category_id)
  );
  IF v_execution_scope IS NOT NULL THEN
    v_terms:=v_terms||jsonb_build_object('executionScope',v_execution_scope);
  END IF;
  -- Snapshot the requested exact start separately from the calendar reservation.
  -- Calendar interval uses ONLY a complete proposed_start_at/proposed_end_at pair.
  if v_ver.proposed_start_at is null and v_need.schedule_kind='FIXED_WINDOW'
     and v_need.ends_at is null and v_need.starts_at is not null then
    v_terms:=v_terms||jsonb_build_object('declared_start_at',v_need.starts_at);
  end if;

  insert into public.agreements(
    need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,
    worker_account_id,worker_profile_id,current_version,status
  ) values (
    p_need_id,v_selection_id,p_response_id,v_need.requester_account_id,v_need.requester_profile_id,
    v_resp.worker_account_id,v_resp.worker_profile_id,1,'CONFIRMED'
  ) returning id into v_agreement_id;

  insert into public.agreement_versions(
    agreement_id,version,status,terms,content_hash,created_by_account_id
  ) values (v_agreement_id,1,'CONFIRMED',v_terms,v_ver.content_hash,uid);

  insert into public.agreement_execution(agreement_id,agreement_version,mode,state)
  values (
    v_agreement_id,1,
    -- PKG-029b (deep read 12.7): remote or physical follows the place; the schedule decides only for a task
    -- written before the place had a mode.
    case when coalesce(v_execution_scope='REMOTE',v_need.execution_location_mode = 'REMOTE', v_need.schedule_kind = 'REMOTE_ANYTIME')
      then 'REMOTE' else 'PHYSICAL' end,
    'CONFIRMED'
  );

  IF (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE')) AND private.agreement_exact_location_applicable_v1(v_agreement_id) THEN
    INSERT INTO public.access_grants(agreement_id,channel,granted_by_account_id,granted_to_account_id,status,granted_at,revoked_at,expires_at)
    SELECT v_agreement_id,'EXACT_LOCATION',v_need.requester_account_id,v_resp.worker_account_id,'GRANTED',statement_timestamp(),NULL,NULL
    FROM public.need_sensitive ns WHERE ns.need_id=v_need.id
      AND (ns.exact_address IS NOT NULL OR ns.resolved_location IS NOT NULL OR ns.exact_lat IS NOT NULL)
    ON CONFLICT (agreement_id,channel,granted_by_account_id,granted_to_account_id) DO NOTHING;
  END IF;
  insert into private.connection_activations(
    requester_account_id,beneficiary_account_id,client_request_id,request_hash,
    policy_key,policy_version,policy_snapshot,activation_reason,
    need_id,need_revision,selection_id,agreement_id,response_id,response_version,
    response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state
  ) values (
    uid,uid,p_client_request_id,v_request_hash,
    v_policy.policy_key,v_policy.version,v_policy.policy_snapshot,'SELECTION',
    p_need_id,p_need_revision,v_selection_id,v_agreement_id,p_response_id,p_response_version,
    p_content_hash,v_resp.worker_account_id,v_resp.worker_profile_id,v_ver.covered_slots,0,'SATISFIED'
  );

  update public.marketplace_responses
     set status='SELECTED',selected_at=statement_timestamp()
   where id=p_response_id;

  perform set_config('uskoci.need_lifecycle','SELECT',true);
  update public.needs
     set status=case when v_covered+v_resp.covered_slots >= v_need.required_slots
                     then 'ACTIVE' else 'SELECTION' end
   where id=p_need_id;

  insert into private.selection_commands(
    requester_account_id,client_request_id,request_hash,
    need_id,need_revision,response_id,response_version,
    response_content_hash,covered_slots,selection_id,agreement_id
  ) values (
    uid,p_client_request_id,v_request_hash,
    p_need_id,p_need_revision,p_response_id,p_response_version,
    p_content_hash,v_ver.covered_slots,v_selection_id,v_agreement_id
  );

  -- N02: domain event shares the Selection/Agreement/activation transaction.
  -- Preferences, suppression and channel dedupe remain owned by emit_event.
  perform private.emit_event(
    v_resp.worker_account_id, 'WORKER', 'RESPONSE_SELECTED',
    'RESPONSE', v_resp.id, v_ver.version,
    'Vaša prijava je izabrana', 'Otvorite Dogovor za detalje zadatka.',
    'response_selected:' || v_selection_id::text,
    'NORMAL', jsonb_build_object('agreement_id', v_agreement_id, 'need_id', v_need.id)
  );

  return v_agreement_id;
end;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_select_response'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('private.auto_grant_exact_location_on_agreement()'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM NULL AND p.proconfig=ARRAY['search_path=public, private, pg_temp']::text[]) IS DISTINCT FROM '4c0edf98250b4d20cdfce94657ab665d' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: auto_grant_exact_location_on_agreement'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
begin
  if new.status in ('CONFIRMED', 'AWAITING_REQUESTER') then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    )
    select
      new.id,
      'EXACT_LOCATION',
      new.requester_account_id,
      new.worker_account_id,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    from public.needs n
    join public.need_sensitive ns on ns.need_id = n.id
    where n.id = new.need_id
      and not (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))
      and n.execution_location_mode is distinct from 'REMOTE'
      and (ns.exact_address is not null or ns.resolved_location is not null or ns.exact_lat is not null)
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do nothing;
  end if;
  return new;
end;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: auto_grant_exact_location_on_agreement'; END IF;
END $scope_patch$;


DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.fn_safety_need_grant_valid(uuid)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '8bb4f1ea8e76a9345fd910bb319620ed' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: fn_safety_need_grant_valid'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.fn_safety_need_grant_valid(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select auth.uid() is not null and exists(select 1 from public.agreements a join public.access_grants g on g.agreement_id=a.id
 where a.need_id=p_need_id and a.status='CONFIRMED' and a.worker_account_id=auth.uid()
 and private.agreement_exact_location_applicable_v1(a.id)
 and g.channel='EXACT_LOCATION' and g.status='GRANTED' and g.granted_to_account_id=auth.uid() and g.granted_by_account_id=a.requester_account_id
 and (g.expires_at is null or g.expires_at>statement_timestamp()) and private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at)); $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: fn_safety_need_grant_valid'; END IF;
END $scope_patch$;
CREATE FUNCTION public.rpc_resolve_stale_response_with_scope_v2(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_location_ready boolean := false;
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id,''));
  v_action text := upper(btrim(coalesce(p_action,'')));
  v_request_hash text;
  v_existing private.response_revision_resolution_commands%rowtype;
  v_need_id uuid;
  v_need public.needs%rowtype;
  v_response public.marketplace_responses%rowtype;
  v_match jsonb;
  v_profile public.app_profiles;
  v_selected_slots integer;
  v_remaining_slots integer;
  v_new_version integer;
  v_covered integer;
  v_price integer;
  v_start timestamptz;
  v_end timestamptz;
  v_note text;
  v_content_hash text;
  v_capacity jsonb;
  v_result jsonb;
  v_price_review boolean := false;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_response_id is null or p_expected_response_version is null or p_expected_response_version < 1
     or p_expected_need_revision is null or p_expected_need_revision < 1 then
    raise exception 'RESPONSE_VERSION_NEED_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023'; end if;
  if v_action not in ('KEEP','UPDATE','WITHDRAW') then raise exception 'STALE_RESPONSE_ACTION_INVALID' using errcode='22023'; end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to((jsonb_build_object(
        'responseId', p_response_id,
        'expectedResponseVersion', p_expected_response_version,
        'expectedNeedRevision', p_expected_need_revision,
        'action', v_action,
        'coveredSlots', p_covered_slots,
        'priceRsd', p_price_rsd,
        'proposedStartAt', p_proposed_start_at,
        'proposedEndAt', p_proposed_end_at,
        'scopeNote', coalesce(p_scope_note,'')
      ) || CASE WHEN p_provider_capacity IS NULL AND p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity,'expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8'),
      'sha256'
    ),
    'hex'
  );

  IF v_action='WITHDRAW' AND p_execution_scope IS NOT NULL THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_INVALID' USING ERRCODE='22023'; END IF;
  IF v_action='WITHDRAW' AND (p_provider_capacity IS NOT NULL OR p_expected_capacity_revision IS NOT NULL) THEN
    RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_INVALID' USING ERRCODE='22023';
  END IF;
  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4405));

  select * into v_existing
    from private.response_revision_resolution_commands c
   where c.worker_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay', true);
  end if;

  select r.need_id into v_need_id from public.marketplace_responses r where r.id = p_response_id;
  if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;

  select * into v_need from public.needs n where n.id = v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into v_response from public.marketplace_responses r where r.id = p_response_id for update;
  if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;

  if v_response.worker_account_id <> v_actor then raise exception 'RESPONSE_NOT_OWNED' using errcode='42501'; end if;
  if v_response.current_version <> p_expected_response_version then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  if v_need.revision <> p_expected_need_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  -- A missing immutable unit needs an explicit review even when the task
  -- revision did not change. This is a read state, never a data backfill.
  v_price_review := v_response.price_basis is null
    and v_response.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE','STALE_REVIEW_REQUIRED')
    and v_response.submitted_against_need_revision <= v_need.revision;
  if v_response.status <> 'STALE_REVIEW_REQUIRED' and not v_price_review then
    raise exception 'RESPONSE_NOT_AWAITING_REVIEW' using errcode='P0001';
  end if;
  if v_response.submitted_against_need_revision >= v_need.revision and not v_price_review then
    raise exception 'RESPONSE_ALREADY_CURRENT' using errcode='P0001';
  end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_OPEN' using errcode='P0001'; end if;
  if exists (select 1 from public.agreements a where a.selected_response_id = v_response.id) then
    raise exception 'RESPONSE_ALREADY_SELECTED' using errcode='P0001';
  end if;

  if v_action = 'WITHDRAW' then
    update public.notification_deliveries d set state='EXPIRED'
      from public.user_activity_events e
      where d.event_id=e.id and e.entity_type='RESPONSE' and e.entity_id=v_response.id
        and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');
    update public.marketplace_responses
       set status = 'WITHDRAWN', withdrawn_at = statement_timestamp(), selected_at = null
     where id = v_response.id
     returning * into v_response;

    perform private.emit_event(v_need.requester_account_id,'REQUESTER','RESPONSE_WITHDRAWN',
      'RESPONSE',v_response.id,v_response.current_version,
      'Prijava je povučena','Prijava za tvoj zadatak je povučena.',
      'response-withdrawn:'||v_response.id::text||':'||v_response.current_version::text,
      'NORMAL',jsonb_build_object('needId',v_need.id,'needRevision',v_need.revision),null);
    if (v_need.response_deadline is null or v_need.response_deadline > statement_timestamp())
       and public.fn_need_covered_slots(v_need.id) < v_need.required_slots then
      perform private.enqueue_dispatch(v_need.id,statement_timestamp());
    end if;

    v_result := jsonb_build_object(
      'responseId', v_response.id,
      'needId', v_need.id,
      'needRevision', v_need.revision,
      'version', v_response.current_version,
      'status', v_response.status,
      'action', v_action,
      'idempotentReplay', false,
      'authoritative', true
    );
  else
    -- PKG-033: reconfirmation is an application to today's task, not a bypass.
    -- Withdrawal stays possible without a ready profile or matching world.
    if not private.accounts_same_world(v_need.requester_account_id, v_actor) then
      raise exception 'NEED_NOT_FOUND' using errcode='P0002';
    end if;
    if v_need.response_deadline is not null and v_need.response_deadline <= statement_timestamp() then
      raise exception 'RESPONSE_WINDOW_EXPIRED' using errcode='22023';
    end if;
    -- KEEP/UPDATE is a new application to the current task. WITHDRAW and
    -- committed idempotent replays remain outside this admission check.
    if not private.need_search_time_admitted_v1(v_need.id,clock_timestamp()) then
      raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
        hint='Vreme za ovaj zadatak je isteklo.';
    end if;
    select * into v_profile from public.app_profiles p
      where p.id = v_response.worker_profile_id for update;
    if not found or v_profile.account_id <> v_actor or v_profile.kind <> 'WORKER' then
      raise exception 'PROFILE_NOT_OWNED_BY_ACCOUNT' using errcode='42501';
    end if;
  IF v_profile.profile_status='ACTIVE'
    AND char_length(btrim(coalesce(v_profile.display_name,'')))>=2
    AND cardinality(coalesce(v_profile.skills,'{}'))>=1 THEN
  -- An ACTIVE worker can have saved work areas without a legacy city.
  -- Read only the existing owned Save projection; invalid areas fail closed.
  v_location_ready := char_length(btrim(coalesce(v_profile.city,''))) >= 2
    OR private.worker_remote_only_activation_ready_v1(v_profile.account_id,v_profile.skills) IS TRUE;
  IF v_location_ready IS NOT TRUE THEN
    BEGIN
      v_location_ready := jsonb_array_length(private.validate_worker_areas_v1(
        private.worker_saved_areas_v1(v_profile.account_id))) > 0;
    EXCEPTION WHEN SQLSTATE '22023' THEN
      v_location_ready := false;
    END;
  END IF;
  END IF;
    if v_profile.profile_status is distinct from 'ACTIVE'
       or char_length(btrim(coalesce(v_profile.display_name,''))) < 2
       or v_location_ready IS NOT TRUE
       or cardinality(coalesce(v_profile.skills,'{}')) < 1 then
      raise exception 'WORKER_PROFILE_NOT_READY' using errcode='P0001';
    end if;
    select coalesce(sum(s.covered_slots),0)::integer into v_selected_slots
      from public.need_selections s where s.need_id=v_need.id and s.status='SELECTED';
    v_remaining_slots := greatest(0, v_need.required_slots-v_selected_slots);
    if v_remaining_slots < 1 then raise exception 'NEED_FULL' using errcode='P0001'; end if;

    if v_action = 'KEEP' then
      -- KEEP never interprets an unknown unit or agrees to a changed unit.
      -- UPDATE is a fresh, user-reviewed version of the same application.
      if v_response.price_basis is null then
        raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
      elsif v_response.price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end) then
        raise exception 'APPLICATION_PRICE_BASIS_CHANGED' using errcode='PT409';
      end if;
      v_covered := v_response.covered_slots;
      v_price := v_response.price_rsd;
      v_start := v_response.proposed_start_at;
      v_end := v_response.proposed_end_at;
      v_note := v_response.scope_note;
    else
      v_covered := p_covered_slots;
      v_price := p_price_rsd;
      v_start := p_proposed_start_at;
      v_end := p_proposed_end_at;
      v_note := coalesce(p_scope_note,'');
    end if;

    if v_covered is null or v_covered < 1 then
      raise exception 'INVALID_COVERED_SLOTS' using errcode='22023';
    end if;
    -- WPP01: no personal-profile team limit; keep the task remaining-slot bound.
    if v_covered > v_remaining_slots then
      raise exception 'NEED_REMAINING_CAPACITY_EXCEEDED' using errcode='22023';
    end if;
    perform private.assert_application_price_v5(v_need, v_covered, v_price);
    if (v_start is null) <> (v_end is null)
       or (v_start is not null and v_end is not null and v_start >= v_end) then
      raise exception 'INVALID_PROPOSED_INTERVAL' using errcode='22023';
    end if;
    if char_length(coalesce(v_note,'')) > 1200 then raise exception 'SCOPE_NOTE_TOO_LONG' using errcode='22023'; end if;
    if v_start is null and v_need.schedule_kind='FIXED_WINDOW'
      and (v_need.starts_at is null or not isfinite(v_need.starts_at)
        or (v_need.ends_at is not null and (not isfinite(v_need.ends_at) or v_need.starts_at>=v_need.ends_at))) then
      raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
    end if;
    v_match := private.match_detail_for_calendar_interval(v_need.id, v_response.worker_profile_id,
      coalesce(v_start,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.starts_at end),
      coalesce(v_end,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.ends_at end));
    if not coalesce((v_match->>'responseAllowed')::boolean,false) then
      raise exception 'WORKER_NOT_ELIGIBLE' using errcode='P0001', detail=coalesce((v_match->'hardBlockers')::text,'[]');
    end if;

  PERFORM private.closure_assert_open(v_actor);
  PERFORM private.assert_application_execution_scope_v1(v_need.id,v_actor,v_need.execution_location_mode,(v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE')),p_execution_scope,v_match);
   PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||v_actor::text,0));
  v_capacity := private.stale_response_capacity_v1(v_actor,v_response.id,v_response.current_version,v_need.category_id);
  IF v_capacity IS NOT NULL THEN
    IF p_provider_capacity IS NOT NULL OR (p_expected_capacity_revision IS NOT NULL
       AND p_expected_capacity_revision IS DISTINCT FROM (v_capacity->>'revision')::integer) THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';
    END IF;
  ELSE
    IF p_expected_capacity_revision IS DISTINCT FROM 0 THEN
      RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023';
    END IF;
    v_capacity := private.application_capacity_declare_v1(v_actor,v_need.category_id,p_provider_capacity);
  END IF;
  v_content_hash := encode(sha256(convert_to((jsonb_build_object(
    'needRevision', v_need.revision,
    'pricingMode', v_need.mode,
    'applicationPriceBasis', (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'priceRsd', v_price,
    'coveredSlots', v_covered,
    'proposedStartAt', v_start,
    'proposedEndAt', v_end,
    'scopeNote', coalesce(btrim(v_note), ''),
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'workerTeamCapacity', v_profile.team_capacity,
    'workerSkills', to_jsonb(v_profile.skills),
    'workerTools', '[]'::jsonb,
    'workerLicenses', to_jsonb(v_profile.licenses),
    'workerVehicles', '[]'::jsonb
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

    v_new_version := v_response.current_version + 1;

    update public.marketplace_responses
       set current_version = v_new_version,
           status = 'SUBMITTED',
           submitted_against_need_revision = v_need.revision,
           covered_slots = v_covered,
           price_rsd = v_price,
           price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
           proposed_start_at = v_start,
           proposed_end_at = v_end,
           scope_note = coalesce(v_note,''),
           submitted_at = statement_timestamp(),
           withdrawn_at = null,
           selected_at = null
     where id = v_response.id
     returning * into v_response;

    insert into public.marketplace_response_versions(
      response_id, version, need_revision, covered_slots, price_rsd, price_basis,
      proposed_start_at, proposed_end_at, scope_note, content_hash
    ) values (
      v_response.id, v_new_version, v_need.revision, v_covered, v_price, (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
      v_start, v_end, coalesce(v_note,''), v_content_hash
    );

  insert into private.response_application_snapshots (
    response_id, response_version, snapshot_schema,
    worker_profile_id, worker_team_capacity, covered_slots,
    need_required_slots, need_selected_slots_before_submit,
    need_remaining_slots_before_submit, pricing_mode, requester_price_rsd,
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id, execution_scope
  ) values (
    v_response.id, v_new_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, v_covered,
    v_need.required_slots, v_selected_slots, v_remaining_slots,
    v_need.mode, v_need.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid, p_execution_scope
  );


    v_result := jsonb_build_object(
      'responseId', v_response.id,
      'needId', v_need.id,
      'needRevision', v_need.revision,
      'version', v_new_version,
      'contentHash', v_content_hash,
      'providerCapacity', v_capacity,
      'applicationPriceBasis', (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
      'currency', 'RSD',
      'pricingMode', v_need.mode,
      'priceRsd', v_price,
      'coveredSlots', v_covered,
      'status', v_response.status,
      'action', v_action,
      'idempotentReplay', false,
      'authoritative', true
    ) || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END;
  end if;

  perform private.audit_marketplace(
    v_actor,
    case when v_action='WITHDRAW' then 'STALE_RESPONSE_WITHDRAWN' else 'STALE_RESPONSE_RECONFIRMED' end,
    'RESPONSE',
    v_response.id,
    v_response.current_version,
    jsonb_build_object('needId',v_need.id,'needRevision',v_need.revision,'action',v_action)
  );

  insert into private.response_revision_resolution_commands(
    worker_account_id, client_request_id, request_hash, response_id, result
  ) values (v_actor, v_request_id, v_request_hash, v_response.id, v_result);

  return v_result;
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_resolve_stale_response_with_scope_v2(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_resolve_stale_response_with_scope_v2(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer,text) TO authenticated,service_role;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text, text, integer)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM 'd35a2cccc789cb70677bf11cc9fe5ae3' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_resolve_stale_response_after_need_edit'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_resolve_stale_response_after_need_edit(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_resolve_stale_response_with_scope_v2(p_response_id,p_expected_response_version,p_expected_need_revision,p_client_request_id,p_action,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_provider_capacity,p_expected_capacity_revision,NULL::text);
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_resolve_stale_response_after_need_edit'; END IF;
END $scope_patch$;
DO $scope_read$
DECLARE target regprocedure:=to_regprocedure('public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)'); original jsonb;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM '8068f9139b125e0a626761142d1173b5'
 THEN RAISE EXCEPTION 'MIXED_SCOPE_READ_PREIMAGE_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_get_application_provider_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); n public.needs; cap jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=p_worker_profile_id AND p.account_id=u AND p.kind='WORKER' AND p.profile_status='ACTIVE')
 THEN RAISE EXCEPTION 'PROFILE_NOT_OWNED_BY_ACCOUNT' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=p_need_id AND status IN ('PUBLISHED','SELECTION') AND requester_account_id<>u
 AND private.accounts_same_world(requester_account_id,u)
 AND NOT (requester_account_id=ANY(coalesce(rls_private.viewer_block_counterparties(),ARRAY[]::uuid[])));
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 IF n.revision IS DISTINCT FROM p_need_revision THEN RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='P0001'; END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.provider_service_capacity_snapshot_v1(u,n.category_id);
 RETURN jsonb_build_object('accountId',u,'needId',n.id,'needRevision',n.revision,'profileId',p_worker_profile_id,
 'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true) || CASE WHEN (private.taxonomy_need_mixed_declared_v2(n.id) OR (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))) THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,u,private.match_detail_without_calendar(n.id,p_worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'MIXED_SCOPE_READ_METADATA_DRIFT'; END IF;
END $scope_read$;
DO $stale_scope_read$
DECLARE target regprocedure:=to_regprocedure('public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)'); original jsonb;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM 'd1ea91e4f1b853df3647e4abf687ff41'
 THEN RAISE EXCEPTION 'MIXED_STALE_SCOPE_READ_PREIMAGE_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_get_stale_response_capacity_v1(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE a uuid:=auth.uid(); r public.marketplace_responses; n public.needs; cap jsonb;
BEGIN
 IF a IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000'; END IF;
 PERFORM private.closure_assert_open(a);
 SELECT * INTO r FROM public.marketplace_responses WHERE id=p_response_id AND worker_account_id=a;
 IF NOT FOUND THEN RAISE EXCEPTION 'RESPONSE_NOT_OWNED' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=r.need_id;
 IF NOT FOUND OR r.current_version IS DISTINCT FROM p_expected_response_version
   OR n.revision IS DISTINCT FROM p_expected_need_revision THEN
   RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='PT409';
 END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.stale_response_capacity_v1(a,r.id,r.current_version,n.category_id);
 RETURN jsonb_build_object('responseId',r.id,'responseVersion',r.current_version,'needRevision',n.revision,
   'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),
   'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true)
   || CASE WHEN (private.taxonomy_need_mixed_declared_v2(n.id) OR (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))) THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,a,private.match_detail_without_calendar(n.id,r.worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'MIXED_STALE_SCOPE_READ_METADATA_DRIFT'; END IF;
END $stale_scope_read$;
-- Owner-only whole-list and keyset projections consume the immutable application
-- version. Existing owner/block/calendar/price guards and private helper ACLs stay.
DO $candidate_scope$
DECLARE target regprocedure; expected text; expected_acl text; patches text[][]; patch text[]; original jsonb; d text;
BEGIN
 FOR target,expected,expected_acl,patches IN SELECT v.sig::regprocedure,v.hash,v.acl,v.replacements FROM (VALUES
 ('private.need_candidate_states_v5(uuid,uuid[])','7b10a953cf2e7ae7b1da64055d1a169e','{postgres=X/postgres}',ARRAY[
  ARRAY[$old$or (n.execution_location_mode='REMOTE'
          and private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE)$old$,$new$or private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE$new$]
 ]),
 ('private.need_candidate_states_v5(uuid)','53e10b28a4c784f5d0866d58db80a94b','{postgres=X/postgres}',ARRAY[
  ARRAY[$old$or (n.execution_location_mode='REMOTE'
          and private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE)$old$,$new$or private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE$new$]
 ]),
 ('public.rpc_list_need_candidates_page(uuid,integer,timestamp with time zone,uuid)','5312172815c171aaf6d553d7fd73d907','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old$r.worker_profile_id,
      r.current_version,$old$,$new$r.worker_profile_id,
      r.worker_account_id,
      r.current_version,$new$],
  ARRAY[$old$snap.provider_capacity_revision,$old$,$new$snap.provider_capacity_revision,
      snap.execution_scope,$new$],
  ARRAY[$old$states.candidate_state
    from candidate_rows c$old$,$new$states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN (private.taxonomy_need_mixed_declared_v2(v_need.id) OR (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE'))) THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN c.execution_scope IS DISTINCT FROM (CASE WHEN v_need.execution_location_mode='REMOTE' THEN 'REMOTE'
          WHEN v_need.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
          OR NOT coalesce(c.execution_scope=ANY(private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c$new$],
  ARRAY[$old$'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,$old$,$new$'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,$new$],
  ARRAY[$old$'canSelect', c.candidate_state = 'SELECTABLE' and coalesce($old$,$new$'canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce($new$]
 ]),
 ('public.rpc_list_need_candidates(uuid)','b97b31c842cf31df120579a443679cc5','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old$r.worker_profile_id,
      r.status as raw_response_status,$old$,$new$r.worker_profile_id,
      r.worker_account_id,
      r.status as raw_response_status,$new$],
  ARRAY[$old$snap.provider_capacity_revision,$old$,$new$snap.provider_capacity_revision,
      snap.execution_scope,$new$],
  ARRAY[$old$states.candidate_state
    from candidate_rows c$old$,$new$states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN (private.taxonomy_need_mixed_declared_v2(v_need.id) OR (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE'))) THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN c.execution_scope IS DISTINCT FROM (CASE WHEN v_need.execution_location_mode='REMOTE' THEN 'REMOTE'
          WHEN v_need.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
          OR NOT coalesce(c.execution_scope=ANY(private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c$new$],
  ARRAY[$old$'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,$old$,$new$'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,$new$],
  ARRAY[$old$'canSelect', c.candidate_state = 'SELECTABLE' and coalesce($old$,$new$'canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce($new$]
 ])
 ) v(sig,hash,acl,replacements) LOOP
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true
    AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(p.proowner)='postgres'
    AND p.proacl::text=expected_acl) IS DISTINCT FROM expected
   THEN RAISE EXCEPTION 'MIXED_CANDIDATE_SCOPE_PREIMAGE_DRIFT: %',target; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'MIXED_CANDIDATE_SCOPE_ANCHOR_DRIFT: %',target; END IF;
   d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
   RAISE EXCEPTION 'MIXED_CANDIDATE_SCOPE_METADATA_DRIFT: %',target; END IF;
 END LOOP;
END $candidate_scope$;
-- The accepted agreement execution, not the source task's alternative, controls
-- whether a physical location belongs in any participant projection. Redact even
-- on an inconsistent explicit REMOTE snapshot; never change existing party guards.
DO $agreement_scope_read$
DECLARE target regprocedure; expected text; expected_acl text; patches text[][]; patch text[]; original jsonb; d text;
BEGIN
 FOR target,expected,expected_acl,patches IN SELECT v.sig::regprocedure,v.hash,v.acl,v.replacements FROM (VALUES
 ('public.rpc_get_agreement_workspace(uuid)','3884817e3fcc4717f9d3143d715305b5','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}',ARRAY[
  ARRAY[$old$'approximateArea', n.approximate_area,$old$,$new$'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,$new$],
  ARRAY[$old$'approximateCity', n.approximate_city,$old$,$new$'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,$new$]
 ]),
 ('public.rpc_list_my_agreement_groups_page(jsonb,integer,jsonb)','fe2b116fe123050137830dcf0be25e8b','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old$CASE WHEN c.mode='REMOTE' THEN 'Na daljinu' ELSE concat_ws(', ',c.approximate_area,c.approximate_city) END$old$,$new$CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN 'Na daljinu' ELSE concat_ws(', ',c.approximate_area,c.approximate_city) END$new$],
  ARRAY[$old$'approximateArea',c.approximate_area,$old$,$new$'approximateArea', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_area END,$new$],
  ARRAY[$old$'approximateCity',c.approximate_city,$old$,$new$'approximateCity', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_city END,$new$]
 ]),
 ('public.rpc_list_my_agreements_page(text,integer,timestamp with time zone,uuid)','68bc9f48e105852e24c24f36402c25b9','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old$'approximateArea', n.approximate_area,$old$,$new$'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,$new$],
  ARRAY[$old$'approximateCity', n.approximate_city,$old$,$new$'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,$new$]
 ]),
 ('public.rpc_list_my_agreements()','06489ae3fe13b822cb3d026381ac3899','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}',ARRAY[
  ARRAY[$old$'approximateArea', n.approximate_area,$old$,$new$'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,$new$],
  ARRAY[$old$'approximateCity', n.approximate_city,$old$,$new$'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,$new$]
 ])
 ) v(sig,hash,acl,replacements) LOOP
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true
    AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(p.proowner)='postgres'
    AND p.proacl::text=expected_acl) IS DISTINCT FROM expected
   THEN RAISE EXCEPTION 'MIXED_AGREEMENT_READ_PREIMAGE_DRIFT: %',target; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'MIXED_AGREEMENT_READ_ANCHOR_DRIFT: %',target; END IF;
   d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
   RAISE EXCEPTION 'MIXED_AGREEMENT_READ_METADATA_DRIFT: %',target; END IF;
 END LOOP;
END $agreement_scope_read$;
-- Read only the caller's own current response and its immutable snapshot in one statement.
CREATE FUNCTION public.rpc_read_own_application_command_state_v1(p_response_id uuid,p_need_id uuid)
-- The closure guard takes a shared transaction lock; keep a fresh read snapshot after it.
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='pg_catalog'
AS $own_command$
DECLARE u uuid:=auth.uid(); result jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(u);
 SELECT jsonb_build_object('id',r.id,'need_id',r.need_id,'worker_account_id',r.worker_account_id,
  'current_version',r.current_version,'submitted_against_need_revision',r.submitted_against_need_revision,
  'status',r.status,'price_rsd',r.price_rsd,'price_basis',r.price_basis,'covered_slots',r.covered_slots,
  'scope_note',r.scope_note,'proposed_start_at',r.proposed_start_at,'proposed_end_at',r.proposed_end_at,
  'execution_scope',s.execution_scope) INTO result
 FROM public.marketplace_responses r LEFT JOIN private.response_application_snapshots s
  ON s.response_id=r.id AND s.response_version=r.current_version
 WHERE r.id=p_response_id AND r.need_id=p_need_id AND r.worker_account_id=u;
 RETURN result;
END $own_command$;
REVOKE ALL ON FUNCTION public.rpc_read_own_application_command_state_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_own_application_command_state_v1(uuid,uuid) TO authenticated;
-- Preserve each owned application's chosen execution scope in both list readers.
DO $own_scope_read$
DECLARE target regprocedure; expected text; patches text[][]; patch text[]; original jsonb; d text;
BEGIN
 FOR target,expected,patches IN SELECT v.sig::regprocedure,v.hash,v.replacements FROM (VALUES
 ('public.rpc_list_my_applications()','c10facf02e711f85373458edc3cde10c',ARRAY[
  ARRAY[$old$snap.pricing_mode as application_price_mode,$old$,$new$snap.pricing_mode as application_price_mode,
      snap.execution_scope,$new$],
  ARRAY[$old$'applicationPriceMode', m.application_price_mode,$old$,$new$'applicationPriceMode', m.application_price_mode,
        'executionScope', m.execution_scope,$new$]
 ]),
 ('public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','28e460ff8b0f140bc9b41d50fc8a7640',ARRAY[
  ARRAY[$old$snap.pricing_mode as application_price_mode
    from private.own_application_rows$old$,$new$snap.pricing_mode as application_price_mode, snap.execution_scope
    from private.own_application_rows$new$],
  ARRAY[$old$'applicationPriceMode', p.application_price_mode, 'currency', 'RSD',$old$,$new$'applicationPriceMode', p.application_price_mode, 'executionScope', p.execution_scope, 'currency', 'RSD',$new$]
 ])
 ) v(sig,hash,replacements) LOOP
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true
    AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(p.proowner)='postgres'
    AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}') IS DISTINCT FROM expected
   THEN RAISE EXCEPTION 'MIXED_OWN_APPLICATION_READ_PREIMAGE_DRIFT: %',target; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'MIXED_OWN_APPLICATION_READ_ANCHOR_DRIFT: %',target; END IF;
   d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
   RAISE EXCEPTION 'MIXED_OWN_APPLICATION_READ_METADATA_DRIFT: %',target; END IF;
 END LOOP;
END $own_scope_read$;

RESET lock_timeout; RESET statement_timeout;
-- ===== ai13_catalog_v2_seed_cutover.sql =====
-- AI-13 catalog cutover to the curated V2 seed (384 typed nodes, seed version 1).
-- Generated by scripts/catalog/build_catalog_v2_cutover.mjs from scripts/catalog/uskoci_catalog_v2_seed.candidate.json.
-- Owner, 08.12.2026: all DEV business data are test data; one final V2 architecture, no parallel V1 catalog.
-- Requires ai13_catalog_structure_v2 (node_kind). Nothing is deleted: every previous node is RETIRED and keeps its id,
-- so historical references stay valid; a retired label gets the existing "[arh <id>]" convention (last 12 hex digits: the older system ids share their first 8) only where its
-- canonical key collides with the seed or the node was still in use. One transaction; postflight is the V2 snapshot itself.

SET LOCAL lock_timeout='5s';
DO $preflight$
BEGIN
 IF to_regclass('private.work_taxonomy_categories') IS NULL OR NOT EXISTS(SELECT 1 FROM pg_attribute
   WHERE attrelid='private.work_taxonomy_categories'::regclass AND attname='node_kind' AND NOT attisdropped)
   OR to_regprocedure('private.taxonomy_catalog_snapshot_v2()') IS NULL
 THEN RAISE EXCEPTION 'CATALOG_V2_CUTOVER_REQUIRES_AI13_STRUCTURE'; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_control WHERE singleton AND auto_registration_enabled)
 THEN RAISE EXCEPTION 'CATALOG_V2_CUTOVER_AUTO_REGISTRATION_ENABLED'; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id='a1300000-0000-4000-8000-000000000001'::uuid)
 THEN RAISE EXCEPTION 'CATALOG_V2_CUTOVER_ALREADY_APPLIED'; END IF;
END
$preflight$;
CREATE TEMP TABLE catalog_v2_seed(id uuid PRIMARY KEY,parent_id uuid,node_kind text NOT NULL,label text NOT NULL,depth int NOT NULL) ON COMMIT DROP;
INSERT INTO catalog_v2_seed VALUES
('a1300000-0000-4000-8000-000000000001'::uuid,NULL::uuid,'ROOT','USKOČI',0),
('a1300000-0000-4000-8000-000000000002'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Dom, gradnja i popravke',1),
('a1300000-0000-4000-8000-000000000080'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Čišćenje i održavanje',1),
('a1300000-0000-4000-8000-000000000101'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Selidbe, prevoz i fizička pomoć',1),
('a1300000-0000-4000-8000-000000000126'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Dvorište, bašta i poljoprivreda',1),
('a1300000-0000-4000-8000-000000000145'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Podučavanje i razvoj veština',1),
('a1300000-0000-4000-8000-000000000187'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Računari, tehnologija i digitalni proizvodi',1),
('a1300000-0000-4000-8000-000000000215'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Dizajn, mediji i stvaralaštvo',1),
('a1300000-0000-4000-8000-000000000241'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Pisanje, jezici i poslovna podrška',1),
('a1300000-0000-4000-8000-000000000273'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Događaji, ugostiteljstvo i hrana',1),
('a1300000-0000-4000-8000-000000000289'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Kućni ljubimci',1),
('a1300000-0000-4000-8000-000000000298'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Pomoć ljudima i domaćinstvu',1),
('a1300000-0000-4000-8000-000000000305'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Vozila i oprema',1),
('a1300000-0000-4000-8000-000000000321'::uuid,'a1300000-0000-4000-8000-000000000001'::uuid,'GROUP','Lične usluge i zanati',1),
('a1300000-0000-4000-8000-000000000003'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Završni građevinski radovi',2),
('a1300000-0000-4000-8000-000000000021'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Zidanje i konstrukcije',2),
('a1300000-0000-4000-8000-000000000027'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Instalacije',2),
('a1300000-0000-4000-8000-000000000042'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Podovi, vrata i prozori',2),
('a1300000-0000-4000-8000-000000000055'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Krov i spoljašnji radovi',2),
('a1300000-0000-4000-8000-000000000061'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Nameštaj i montaža',2),
('a1300000-0000-4000-8000-000000000075'::uuid,'a1300000-0000-4000-8000-000000000002'::uuid,'GROUP','Tehničko planiranje',2),
('a1300000-0000-4000-8000-000000000081'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Čišćenje stambenog prostora',2),
('a1300000-0000-4000-8000-000000000085'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Čišćenje nakon renoviranja',2),
('a1300000-0000-4000-8000-000000000086'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Čišćenje poslovnog prostora',2),
('a1300000-0000-4000-8000-000000000087'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Čišćenje zajedničkih prostorija zgrade',2),
('a1300000-0000-4000-8000-000000000088'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Pranje prozora',2),
('a1300000-0000-4000-8000-000000000089'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Dubinsko čišćenje nameštaja i dušeka',2),
('a1300000-0000-4000-8000-000000000092'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Pranje tepiha',2),
('a1300000-0000-4000-8000-000000000093'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Pranje i peglanje veša',2),
('a1300000-0000-4000-8000-000000000094'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Pranje pod pritiskom',2),
('a1300000-0000-4000-8000-000000000095'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Organizovanje prostora',2),
('a1300000-0000-4000-8000-000000000096'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Čišćenje podruma i tavana',2),
('a1300000-0000-4000-8000-000000000097'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Čišćenje snega',2),
('a1300000-0000-4000-8000-000000000098'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Održavanje bazena',2),
('a1300000-0000-4000-8000-000000000099'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Dezinsekcija',2),
('a1300000-0000-4000-8000-000000000100'::uuid,'a1300000-0000-4000-8000-000000000080'::uuid,'SERVICE','Deratizacija',2),
('a1300000-0000-4000-8000-000000000102'::uuid,'a1300000-0000-4000-8000-000000000101'::uuid,'GROUP','Fizička pomoć',2),
('a1300000-0000-4000-8000-000000000110'::uuid,'a1300000-0000-4000-8000-000000000101'::uuid,'GROUP','Prevoz i selidbe',2),
('a1300000-0000-4000-8000-000000000117'::uuid,'a1300000-0000-4000-8000-000000000101'::uuid,'GROUP','Dostava i svakodnevne obaveze',2),
('a1300000-0000-4000-8000-000000000127'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Održavanje travnjaka',2),
('a1300000-0000-4000-8000-000000000131'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Orezivanje žive ograde',2),
('a1300000-0000-4000-8000-000000000132'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Orezivanje voćaka',2),
('a1300000-0000-4000-8000-000000000133'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Sadnja biljaka',2),
('a1300000-0000-4000-8000-000000000134'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Plevljenje i održavanje leja',2),
('a1300000-0000-4000-8000-000000000135'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Zalivanje biljaka',2),
('a1300000-0000-4000-8000-000000000136'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Sakupljanje lišća',2),
('a1300000-0000-4000-8000-000000000137'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Uređenje dvorišta',2),
('a1300000-0000-4000-8000-000000000138'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Montaža sistema za zalivanje',2),
('a1300000-0000-4000-8000-000000000139'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Priprema zemljišta',2),
('a1300000-0000-4000-8000-000000000140'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Berba voća',2),
('a1300000-0000-4000-8000-000000000141'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Berba povrća',2),
('a1300000-0000-4000-8000-000000000142'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Pomoć pri setvi',2),
('a1300000-0000-4000-8000-000000000143'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Cepanje i slaganje drva',2),
('a1300000-0000-4000-8000-000000000144'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Seča stabala',2),
('a1300000-0000-4000-8000-000000000146'::uuid,'a1300000-0000-4000-8000-000000000145'::uuid,'GROUP','Školski predmeti',2),
('a1300000-0000-4000-8000-000000000158'::uuid,'a1300000-0000-4000-8000-000000000145'::uuid,'GROUP','Strani jezici',2),
('a1300000-0000-4000-8000-000000000168'::uuid,'a1300000-0000-4000-8000-000000000145'::uuid,'GROUP','Digitalne veštine',2),
('a1300000-0000-4000-8000-000000000173'::uuid,'a1300000-0000-4000-8000-000000000145'::uuid,'GROUP','Muzika i umetnost',2),
('a1300000-0000-4000-8000-000000000181'::uuid,'a1300000-0000-4000-8000-000000000145'::uuid,'GROUP','Praktične i sportske veštine',2),
('a1300000-0000-4000-8000-000000000188'::uuid,'a1300000-0000-4000-8000-000000000187'::uuid,'GROUP','Tehnička podrška',2),
('a1300000-0000-4000-8000-000000000199'::uuid,'a1300000-0000-4000-8000-000000000187'::uuid,'GROUP','Razvoj softvera',2),
('a1300000-0000-4000-8000-000000000216'::uuid,'a1300000-0000-4000-8000-000000000215'::uuid,'GROUP','Vizuelni dizajn',2),
('a1300000-0000-4000-8000-000000000228'::uuid,'a1300000-0000-4000-8000-000000000215'::uuid,'GROUP','Fotografija',2),
('a1300000-0000-4000-8000-000000000234'::uuid,'a1300000-0000-4000-8000-000000000215'::uuid,'GROUP','Video i zvuk',2),
('a1300000-0000-4000-8000-000000000242'::uuid,'a1300000-0000-4000-8000-000000000241'::uuid,'GROUP','Tekst i prevodi',2),
('a1300000-0000-4000-8000-000000000256'::uuid,'a1300000-0000-4000-8000-000000000241'::uuid,'GROUP','Administracija i poslovanje',2),
('a1300000-0000-4000-8000-000000000267'::uuid,'a1300000-0000-4000-8000-000000000241'::uuid,'GROUP','Marketing',2),
('a1300000-0000-4000-8000-000000000274'::uuid,'a1300000-0000-4000-8000-000000000273'::uuid,'GROUP','Organizacija događaja',2),
('a1300000-0000-4000-8000-000000000283'::uuid,'a1300000-0000-4000-8000-000000000273'::uuid,'GROUP','Priprema i posluživanje hrane',2),
('a1300000-0000-4000-8000-000000000290'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Šetanje pasa',2),
('a1300000-0000-4000-8000-000000000291'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Čuvanje pasa',2),
('a1300000-0000-4000-8000-000000000292'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Čuvanje mačaka',2),
('a1300000-0000-4000-8000-000000000293'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Hranjenje kućnih ljubimaca',2),
('a1300000-0000-4000-8000-000000000294'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Prevoz kućnih ljubimaca',2),
('a1300000-0000-4000-8000-000000000295'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Kupanje i nega pasa',2),
('a1300000-0000-4000-8000-000000000296'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Obuka pasa',2),
('a1300000-0000-4000-8000-000000000297'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Čišćenje prostora za ljubimce',2),
('a1300000-0000-4000-8000-000000000299'::uuid,'a1300000-0000-4000-8000-000000000298'::uuid,'SERVICE','Pomoć u svakodnevnim kućnim obavezama',2),
('a1300000-0000-4000-8000-000000000300'::uuid,'a1300000-0000-4000-8000-000000000298'::uuid,'SERVICE','Druženje i pratnja odraslih osoba',2),
('a1300000-0000-4000-8000-000000000302'::uuid,'a1300000-0000-4000-8000-000000000298'::uuid,'SERVICE','Pomoć pri korišćenju telefona',2),
('a1300000-0000-4000-8000-000000000303'::uuid,'a1300000-0000-4000-8000-000000000298'::uuid,'SERVICE','Čuvanje kuće',2),
('a1300000-0000-4000-8000-000000000306'::uuid,'a1300000-0000-4000-8000-000000000305'::uuid,'GROUP','Održavanje vozila',2),
('a1300000-0000-4000-8000-000000000315'::uuid,'a1300000-0000-4000-8000-000000000305'::uuid,'GROUP','Kućni uređaji',2),
('a1300000-0000-4000-8000-000000000322'::uuid,'a1300000-0000-4000-8000-000000000321'::uuid,'GROUP','Nega i stil',2),
('a1300000-0000-4000-8000-000000000328'::uuid,'a1300000-0000-4000-8000-000000000321'::uuid,'GROUP','Tekstil, koža i predmeti',2),
('a1300000-0000-4000-8000-000000000339'::uuid,'a1300000-0000-4000-8000-000000000321'::uuid,'GROUP','Metal i specijalizovani zanati',2),
('a1300000-0000-4000-8000-000000000347'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Pomoć pri radu u plasteniku',2),
('a1300000-0000-4000-8000-000000000348'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Sortiranje i pakovanje poljoprivrednih proizvoda',2),
('a1300000-0000-4000-8000-000000000349'::uuid,'a1300000-0000-4000-8000-000000000126'::uuid,'SERVICE','Okopavanje i održavanje useva',2),
('a1300000-0000-4000-8000-000000000351'::uuid,'a1300000-0000-4000-8000-000000000298'::uuid,'SERVICE','Pomoć pri zakazivanju termina',2),
('a1300000-0000-4000-8000-000000000376'::uuid,'a1300000-0000-4000-8000-000000000289'::uuid,'SERVICE','Čuvanje kunića',2),
('a1300000-0000-4000-8000-000000000004'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Molerski radovi',3),
('a1300000-0000-4000-8000-000000000009'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Gipsarski radovi',3),
('a1300000-0000-4000-8000-000000000013'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Keramičarski radovi',3),
('a1300000-0000-4000-8000-000000000017'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Malterisanje',3),
('a1300000-0000-4000-8000-000000000018'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Fasaderski radovi',3),
('a1300000-0000-4000-8000-000000000019'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Hidroizolacija',3),
('a1300000-0000-4000-8000-000000000020'::uuid,'a1300000-0000-4000-8000-000000000003'::uuid,'SERVICE','Termoizolacija',3),
('a1300000-0000-4000-8000-000000000022'::uuid,'a1300000-0000-4000-8000-000000000021'::uuid,'SERVICE','Zidarski radovi',3),
('a1300000-0000-4000-8000-000000000023'::uuid,'a1300000-0000-4000-8000-000000000021'::uuid,'SERVICE','Betonski radovi',3),
('a1300000-0000-4000-8000-000000000024'::uuid,'a1300000-0000-4000-8000-000000000021'::uuid,'SERVICE','Tesarski radovi',3),
('a1300000-0000-4000-8000-000000000025'::uuid,'a1300000-0000-4000-8000-000000000021'::uuid,'SERVICE','Rušenje nenosećih pregrada',3),
('a1300000-0000-4000-8000-000000000026'::uuid,'a1300000-0000-4000-8000-000000000021'::uuid,'SERVICE','Izrada i popravka ograda',3),
('a1300000-0000-4000-8000-000000000028'::uuid,'a1300000-0000-4000-8000-000000000027'::uuid,'SERVICE','Vodoinstalaterski radovi',3),
('a1300000-0000-4000-8000-000000000033'::uuid,'a1300000-0000-4000-8000-000000000027'::uuid,'SERVICE','Elektroinstalaterski radovi',3),
('a1300000-0000-4000-8000-000000000037'::uuid,'a1300000-0000-4000-8000-000000000027'::uuid,'SERVICE','Radovi na grejanju',3),
('a1300000-0000-4000-8000-000000000038'::uuid,'a1300000-0000-4000-8000-000000000027'::uuid,'SERVICE','Radovi na klima-uređajima',3),
('a1300000-0000-4000-8000-000000000041'::uuid,'a1300000-0000-4000-8000-000000000027'::uuid,'SERVICE','Ventilacioni radovi',3),
('a1300000-0000-4000-8000-000000000043'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Parketarski radovi',3),
('a1300000-0000-4000-8000-000000000046'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Postavljanje laminata',3),
('a1300000-0000-4000-8000-000000000047'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Postavljanje vinilnih podova',3),
('a1300000-0000-4000-8000-000000000048'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Postavljanje tepiha',3),
('a1300000-0000-4000-8000-000000000049'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Montaža unutrašnjih vrata',3),
('a1300000-0000-4000-8000-000000000050'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Popravka vrata',3),
('a1300000-0000-4000-8000-000000000051'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Montaža prozora',3),
('a1300000-0000-4000-8000-000000000052'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Popravka prozora',3),
('a1300000-0000-4000-8000-000000000053'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Servis roletni',3),
('a1300000-0000-4000-8000-000000000054'::uuid,'a1300000-0000-4000-8000-000000000042'::uuid,'SERVICE','Montaža komarnika',3),
('a1300000-0000-4000-8000-000000000056'::uuid,'a1300000-0000-4000-8000-000000000055'::uuid,'SERVICE','Krovopokrivački radovi',3),
('a1300000-0000-4000-8000-000000000057'::uuid,'a1300000-0000-4000-8000-000000000055'::uuid,'SERVICE','Limarski radovi na krovu',3),
('a1300000-0000-4000-8000-000000000058'::uuid,'a1300000-0000-4000-8000-000000000055'::uuid,'SERVICE','Popravka oluka',3),
('a1300000-0000-4000-8000-000000000059'::uuid,'a1300000-0000-4000-8000-000000000055'::uuid,'SERVICE','Čišćenje oluka',3),
('a1300000-0000-4000-8000-000000000060'::uuid,'a1300000-0000-4000-8000-000000000055'::uuid,'SERVICE','Popločavanje dvorišta',3),
('a1300000-0000-4000-8000-000000000062'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Sastavljanje nameštaja',3),
('a1300000-0000-4000-8000-000000000067'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Rastavljanje nameštaja',3),
('a1300000-0000-4000-8000-000000000068'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Montaža polica',3),
('a1300000-0000-4000-8000-000000000069'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Montaža televizora na zid',3),
('a1300000-0000-4000-8000-000000000070'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Montaža garnišni',3),
('a1300000-0000-4000-8000-000000000071'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Kačenje slika i ogledala',3),
('a1300000-0000-4000-8000-000000000072'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Popravka nameštaja',3),
('a1300000-0000-4000-8000-000000000073'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Stolarski radovi',3),
('a1300000-0000-4000-8000-000000000074'::uuid,'a1300000-0000-4000-8000-000000000061'::uuid,'SERVICE','Tapaciranje nameštaja',3),
('a1300000-0000-4000-8000-000000000076'::uuid,'a1300000-0000-4000-8000-000000000075'::uuid,'SERVICE','Arhitektonsko projektovanje',3),
('a1300000-0000-4000-8000-000000000077'::uuid,'a1300000-0000-4000-8000-000000000075'::uuid,'SERVICE','Dizajn enterijera',3),
('a1300000-0000-4000-8000-000000000078'::uuid,'a1300000-0000-4000-8000-000000000075'::uuid,'SERVICE','Tehničko crtanje',3),
('a1300000-0000-4000-8000-000000000079'::uuid,'a1300000-0000-4000-8000-000000000075'::uuid,'SERVICE','Izrada predmera radova',3),
('a1300000-0000-4000-8000-000000000082'::uuid,'a1300000-0000-4000-8000-000000000081'::uuid,'SERVICE','Redovno čišćenje stana',3),
('a1300000-0000-4000-8000-000000000083'::uuid,'a1300000-0000-4000-8000-000000000081'::uuid,'SERVICE','Generalno čišćenje stana',3),
('a1300000-0000-4000-8000-000000000084'::uuid,'a1300000-0000-4000-8000-000000000081'::uuid,'SERVICE','Čišćenje nakon selidbe',3),
('a1300000-0000-4000-8000-000000000090'::uuid,'a1300000-0000-4000-8000-000000000089'::uuid,'SERVICE','Dubinsko čišćenje sofa',3),
('a1300000-0000-4000-8000-000000000091'::uuid,'a1300000-0000-4000-8000-000000000089'::uuid,'SERVICE','Dubinsko čišćenje dušeka',3),
('a1300000-0000-4000-8000-000000000103'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Pomoć pri nošenju stvari',3),
('a1300000-0000-4000-8000-000000000104'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Utovar i istovar',3),
('a1300000-0000-4000-8000-000000000105'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Pakovanje stvari za selidbu',3),
('a1300000-0000-4000-8000-000000000106'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Raspakivanje stvari',3),
('a1300000-0000-4000-8000-000000000107'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Pomoć pri premeštanju nameštaja',3),
('a1300000-0000-4000-8000-000000000108'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Pomoć pri raščišćavanju prostora',3),
('a1300000-0000-4000-8000-000000000111'::uuid,'a1300000-0000-4000-8000-000000000110'::uuid,'SERVICE','Organizovana selidba',3),
('a1300000-0000-4000-8000-000000000112'::uuid,'a1300000-0000-4000-8000-000000000110'::uuid,'SERVICE','Prevoz nameštaja',3),
('a1300000-0000-4000-8000-000000000113'::uuid,'a1300000-0000-4000-8000-000000000110'::uuid,'SERVICE','Prevoz kućnih aparata',3),
('a1300000-0000-4000-8000-000000000114'::uuid,'a1300000-0000-4000-8000-000000000110'::uuid,'SERVICE','Prevoz robe',3),
('a1300000-0000-4000-8000-000000000115'::uuid,'a1300000-0000-4000-8000-000000000110'::uuid,'SERVICE','Odvoz kabastih stvari',3),
('a1300000-0000-4000-8000-000000000116'::uuid,'a1300000-0000-4000-8000-000000000110'::uuid,'SERVICE','Odvoz građevinskog otpada',3),
('a1300000-0000-4000-8000-000000000118'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Dostava paketa',3),
('a1300000-0000-4000-8000-000000000119'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Dostava dokumenata',3),
('a1300000-0000-4000-8000-000000000120'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Dostava namirnica',3),
('a1300000-0000-4000-8000-000000000121'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Dostava hrane',3),
('a1300000-0000-4000-8000-000000000122'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Kupovina po spisku',3),
('a1300000-0000-4000-8000-000000000123'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Preuzimanje i vraćanje stvari',3),
('a1300000-0000-4000-8000-000000000124'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Čekanje u redu',3),
('a1300000-0000-4000-8000-000000000125'::uuid,'a1300000-0000-4000-8000-000000000117'::uuid,'SERVICE','Pomoć pri odlasku u ustanovu',3),
('a1300000-0000-4000-8000-000000000128'::uuid,'a1300000-0000-4000-8000-000000000127'::uuid,'SERVICE','Košenje trave',3),
('a1300000-0000-4000-8000-000000000129'::uuid,'a1300000-0000-4000-8000-000000000127'::uuid,'SERVICE','Sejanje trave',3),
('a1300000-0000-4000-8000-000000000130'::uuid,'a1300000-0000-4000-8000-000000000127'::uuid,'SERVICE','Obnova travnjaka',3),
('a1300000-0000-4000-8000-000000000147'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi matematike',3),
('a1300000-0000-4000-8000-000000000151'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi fizike',3),
('a1300000-0000-4000-8000-000000000152'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi hemije',3),
('a1300000-0000-4000-8000-000000000153'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi biologije',3),
('a1300000-0000-4000-8000-000000000154'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi geografije',3),
('a1300000-0000-4000-8000-000000000155'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi istorije',3),
('a1300000-0000-4000-8000-000000000156'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi srpskog jezika i književnosti',3),
('a1300000-0000-4000-8000-000000000157'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi ekonomije',3),
('a1300000-0000-4000-8000-000000000159'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi engleskog jezika',3),
('a1300000-0000-4000-8000-000000000162'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi nemačkog jezika',3),
('a1300000-0000-4000-8000-000000000163'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi francuskog jezika',3),
('a1300000-0000-4000-8000-000000000164'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi italijanskog jezika',3),
('a1300000-0000-4000-8000-000000000165'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi španskog jezika',3),
('a1300000-0000-4000-8000-000000000166'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi ruskog jezika',3),
('a1300000-0000-4000-8000-000000000167'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Srpski jezik za strance',3),
('a1300000-0000-4000-8000-000000000169'::uuid,'a1300000-0000-4000-8000-000000000168'::uuid,'SERVICE','Časovi rada na računaru',3),
('a1300000-0000-4000-8000-000000000170'::uuid,'a1300000-0000-4000-8000-000000000168'::uuid,'SERVICE','Časovi programiranja',3),
('a1300000-0000-4000-8000-000000000171'::uuid,'a1300000-0000-4000-8000-000000000168'::uuid,'SERVICE','Časovi rada u Excelu',3),
('a1300000-0000-4000-8000-000000000172'::uuid,'a1300000-0000-4000-8000-000000000168'::uuid,'SERVICE','Časovi grafičkog dizajna',3),
('a1300000-0000-4000-8000-000000000174'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi klavira',3),
('a1300000-0000-4000-8000-000000000175'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi gitare',3),
('a1300000-0000-4000-8000-000000000176'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi violine',3),
('a1300000-0000-4000-8000-000000000177'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi pevanja',3),
('a1300000-0000-4000-8000-000000000178'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi solfeđa',3),
('a1300000-0000-4000-8000-000000000179'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi crtanja',3),
('a1300000-0000-4000-8000-000000000180'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi slikanja',3),
('a1300000-0000-4000-8000-000000000182'::uuid,'a1300000-0000-4000-8000-000000000181'::uuid,'SERVICE','Kulinarske radionice',3),
('a1300000-0000-4000-8000-000000000183'::uuid,'a1300000-0000-4000-8000-000000000181'::uuid,'SERVICE','Individualni fitnes trening',3),
('a1300000-0000-4000-8000-000000000184'::uuid,'a1300000-0000-4000-8000-000000000181'::uuid,'SERVICE','Časovi plivanja',3),
('a1300000-0000-4000-8000-000000000185'::uuid,'a1300000-0000-4000-8000-000000000181'::uuid,'SERVICE','Časovi plesa',3),
('a1300000-0000-4000-8000-000000000186'::uuid,'a1300000-0000-4000-8000-000000000181'::uuid,'SERVICE','Časovi šaha',3),
('a1300000-0000-4000-8000-000000000189'::uuid,'a1300000-0000-4000-8000-000000000188'::uuid,'SERVICE','Računarska tehnička podrška',3),
('a1300000-0000-4000-8000-000000000193'::uuid,'a1300000-0000-4000-8000-000000000188'::uuid,'SERVICE','Servis računara',3),
('a1300000-0000-4000-8000-000000000195'::uuid,'a1300000-0000-4000-8000-000000000188'::uuid,'SERVICE','Servis mobilnih telefona',3),
('a1300000-0000-4000-8000-000000000196'::uuid,'a1300000-0000-4000-8000-000000000188'::uuid,'SERVICE','Servis štampača',3),
('a1300000-0000-4000-8000-000000000197'::uuid,'a1300000-0000-4000-8000-000000000188'::uuid,'SERVICE','Podešavanje kućne mreže',3),
('a1300000-0000-4000-8000-000000000198'::uuid,'a1300000-0000-4000-8000-000000000188'::uuid,'SERVICE','Migracija i rezervne kopije podataka',3),
('a1300000-0000-4000-8000-000000000200'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Izrada veb-sajtova',3),
('a1300000-0000-4000-8000-000000000203'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Razvoj mobilnih aplikacija',3),
('a1300000-0000-4000-8000-000000000204'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Razvoj veb-aplikacija',3),
('a1300000-0000-4000-8000-000000000205'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Programiranje serverskih sistema',3),
('a1300000-0000-4000-8000-000000000206'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Integracija API-ja',3),
('a1300000-0000-4000-8000-000000000207'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Automatizacija poslovnih procesa',3),
('a1300000-0000-4000-8000-000000000208'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Testiranje softvera',3),
('a1300000-0000-4000-8000-000000000209'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Održavanje veb-sajtova',3),
('a1300000-0000-4000-8000-000000000210'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Razvoj baza podataka',3),
('a1300000-0000-4000-8000-000000000211'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Analiza podataka',3),
('a1300000-0000-4000-8000-000000000212'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Izrada izveštaja i kontrolnih tabli',3),
('a1300000-0000-4000-8000-000000000213'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Priprema i čišćenje podataka',3),
('a1300000-0000-4000-8000-000000000214'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Tehnička dokumentacija softvera',3),
('a1300000-0000-4000-8000-000000000217'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','Grafički dizajn',3),
('a1300000-0000-4000-8000-000000000223'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','Dizajn korisničkog interfejsa',3),
('a1300000-0000-4000-8000-000000000224'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','Ilustracija',3),
('a1300000-0000-4000-8000-000000000225'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','3D modelovanje',3),
('a1300000-0000-4000-8000-000000000226'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','Animacija',3),
('a1300000-0000-4000-8000-000000000227'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','Priprema za štampu',3),
('a1300000-0000-4000-8000-000000000229'::uuid,'a1300000-0000-4000-8000-000000000228'::uuid,'SERVICE','Portretna fotografija',3),
('a1300000-0000-4000-8000-000000000230'::uuid,'a1300000-0000-4000-8000-000000000228'::uuid,'SERVICE','Fotografisanje proizvoda',3),
('a1300000-0000-4000-8000-000000000231'::uuid,'a1300000-0000-4000-8000-000000000228'::uuid,'SERVICE','Fotografisanje nekretnina',3),
('a1300000-0000-4000-8000-000000000232'::uuid,'a1300000-0000-4000-8000-000000000228'::uuid,'SERVICE','Fotografisanje događaja',3),
('a1300000-0000-4000-8000-000000000233'::uuid,'a1300000-0000-4000-8000-000000000228'::uuid,'SERVICE','Obrada fotografija',3),
('a1300000-0000-4000-8000-000000000235'::uuid,'a1300000-0000-4000-8000-000000000234'::uuid,'SERVICE','Snimanje video-materijala',3),
('a1300000-0000-4000-8000-000000000236'::uuid,'a1300000-0000-4000-8000-000000000234'::uuid,'SERVICE','Video-montaža',3),
('a1300000-0000-4000-8000-000000000237'::uuid,'a1300000-0000-4000-8000-000000000234'::uuid,'SERVICE','Izrada titlova',3),
('a1300000-0000-4000-8000-000000000238'::uuid,'a1300000-0000-4000-8000-000000000234'::uuid,'SERVICE','Obrada zvuka',3),
('a1300000-0000-4000-8000-000000000239'::uuid,'a1300000-0000-4000-8000-000000000234'::uuid,'SERVICE','Snimanje naracije',3),
('a1300000-0000-4000-8000-000000000240'::uuid,'a1300000-0000-4000-8000-000000000234'::uuid,'SERVICE','Izrada originalne muzike',3),
('a1300000-0000-4000-8000-000000000243'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'SERVICE','Pisanje tekstova',3),
('a1300000-0000-4000-8000-000000000247'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'SERVICE','Lektura tekstova',3),
('a1300000-0000-4000-8000-000000000248'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'SERVICE','Korektura tekstova',3),
('a1300000-0000-4000-8000-000000000249'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'GROUP','Prevođenje tekstova',3),
('a1300000-0000-4000-8000-000000000253'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'SERVICE','Transkripcija snimaka',3),
('a1300000-0000-4000-8000-000000000254'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'GROUP','Usmeno prevođenje',3),
('a1300000-0000-4000-8000-000000000255'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'SERVICE','Izrada biografije za posao',3),
('a1300000-0000-4000-8000-000000000257'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Administrativna podrška',3),
('a1300000-0000-4000-8000-000000000261'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Izrada tabela i obrazaca',3),
('a1300000-0000-4000-8000-000000000262'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Izrada prezentacija',3),
('a1300000-0000-4000-8000-000000000263'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Organizacija dokumentacije',3),
('a1300000-0000-4000-8000-000000000264'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Istraživanje javno dostupnih podataka',3),
('a1300000-0000-4000-8000-000000000265'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Knjigovodstvene usluge',3),
('a1300000-0000-4000-8000-000000000266'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Poslovno savetovanje',3),
('a1300000-0000-4000-8000-000000000268'::uuid,'a1300000-0000-4000-8000-000000000267'::uuid,'SERVICE','Upravljanje sadržajem društvenih mreža',3),
('a1300000-0000-4000-8000-000000000269'::uuid,'a1300000-0000-4000-8000-000000000267'::uuid,'SERVICE','Planiranje marketinških kampanja',3),
('a1300000-0000-4000-8000-000000000270'::uuid,'a1300000-0000-4000-8000-000000000267'::uuid,'SERVICE','Optimizacija sajtova za pretraživače',3),
('a1300000-0000-4000-8000-000000000271'::uuid,'a1300000-0000-4000-8000-000000000267'::uuid,'SERVICE','Upravljanje digitalnim oglasima',3),
('a1300000-0000-4000-8000-000000000272'::uuid,'a1300000-0000-4000-8000-000000000267'::uuid,'SERVICE','Podešavanje biltena',3),
('a1300000-0000-4000-8000-000000000275'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Planiranje događaja',3),
('a1300000-0000-4000-8000-000000000276'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Postavljanje opreme za događaje',3),
('a1300000-0000-4000-8000-000000000277'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Dekoracija prostora za događaj',3),
('a1300000-0000-4000-8000-000000000278'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Pomoć pri dočeku gostiju',3),
('a1300000-0000-4000-8000-000000000279'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Rasklanjanje nakon događaja',3),
('a1300000-0000-4000-8000-000000000280'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','DJ nastup',3),
('a1300000-0000-4000-8000-000000000281'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Muzički nastup',3),
('a1300000-0000-4000-8000-000000000282'::uuid,'a1300000-0000-4000-8000-000000000274'::uuid,'SERVICE','Vođenje događaja',3),
('a1300000-0000-4000-8000-000000000284'::uuid,'a1300000-0000-4000-8000-000000000283'::uuid,'SERVICE','Priprema obroka',3),
('a1300000-0000-4000-8000-000000000285'::uuid,'a1300000-0000-4000-8000-000000000283'::uuid,'SERVICE','Priprema torti i kolača',3),
('a1300000-0000-4000-8000-000000000286'::uuid,'a1300000-0000-4000-8000-000000000283'::uuid,'SERVICE','Priprema keteringa',3),
('a1300000-0000-4000-8000-000000000287'::uuid,'a1300000-0000-4000-8000-000000000283'::uuid,'SERVICE','Posluživanje hrane i pića',3),
('a1300000-0000-4000-8000-000000000288'::uuid,'a1300000-0000-4000-8000-000000000283'::uuid,'SERVICE','Pomoć u kuhinji',3),
('a1300000-0000-4000-8000-000000000307'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Pranje automobila',3),
('a1300000-0000-4000-8000-000000000308'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Dubinsko čišćenje automobila',3),
('a1300000-0000-4000-8000-000000000309'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Poliranje automobila',3),
('a1300000-0000-4000-8000-000000000310'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Servis automobila',3),
('a1300000-0000-4000-8000-000000000311'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Zamena pneumatika',3),
('a1300000-0000-4000-8000-000000000312'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Servis motocikala',3),
('a1300000-0000-4000-8000-000000000313'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Servis bicikala',3),
('a1300000-0000-4000-8000-000000000314'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Servis električnih trotineta',3),
('a1300000-0000-4000-8000-000000000316'::uuid,'a1300000-0000-4000-8000-000000000315'::uuid,'SERVICE','Servis veš-mašina',3),
('a1300000-0000-4000-8000-000000000317'::uuid,'a1300000-0000-4000-8000-000000000315'::uuid,'SERVICE','Servis mašina za sudove',3),
('a1300000-0000-4000-8000-000000000318'::uuid,'a1300000-0000-4000-8000-000000000315'::uuid,'SERVICE','Servis frižidera',3),
('a1300000-0000-4000-8000-000000000319'::uuid,'a1300000-0000-4000-8000-000000000315'::uuid,'SERVICE','Servis šporeta',3),
('a1300000-0000-4000-8000-000000000320'::uuid,'a1300000-0000-4000-8000-000000000315'::uuid,'SERVICE','Servis malih kućnih aparata',3),
('a1300000-0000-4000-8000-000000000323'::uuid,'a1300000-0000-4000-8000-000000000322'::uuid,'SERVICE','Frizerske usluge',3),
('a1300000-0000-4000-8000-000000000324'::uuid,'a1300000-0000-4000-8000-000000000322'::uuid,'SERVICE','Šminkanje',3),
('a1300000-0000-4000-8000-000000000325'::uuid,'a1300000-0000-4000-8000-000000000322'::uuid,'SERVICE','Manikir',3),
('a1300000-0000-4000-8000-000000000326'::uuid,'a1300000-0000-4000-8000-000000000322'::uuid,'SERVICE','Pedikir',3),
('a1300000-0000-4000-8000-000000000327'::uuid,'a1300000-0000-4000-8000-000000000322'::uuid,'SERVICE','Savetovanje o ličnom stilu',3),
('a1300000-0000-4000-8000-000000000329'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Krojačke usluge',3),
('a1300000-0000-4000-8000-000000000332'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Izrada odeće po meri',3),
('a1300000-0000-4000-8000-000000000333'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Obućarske popravke',3),
('a1300000-0000-4000-8000-000000000334'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Popravka torbi',3),
('a1300000-0000-4000-8000-000000000335'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Popravka satova',3),
('a1300000-0000-4000-8000-000000000336'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Uramljivanje slika',3),
('a1300000-0000-4000-8000-000000000337'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Graviranje predmeta',3),
('a1300000-0000-4000-8000-000000000338'::uuid,'a1300000-0000-4000-8000-000000000328'::uuid,'SERVICE','Izrada predmeta 3D štampom',3),
('a1300000-0000-4000-8000-000000000340'::uuid,'a1300000-0000-4000-8000-000000000339'::uuid,'SERVICE','Bravarski radovi',3),
('a1300000-0000-4000-8000-000000000341'::uuid,'a1300000-0000-4000-8000-000000000339'::uuid,'SERVICE','Zavarivanje',3),
('a1300000-0000-4000-8000-000000000342'::uuid,'a1300000-0000-4000-8000-000000000339'::uuid,'SERVICE','Obrada metala',3),
('a1300000-0000-4000-8000-000000000343'::uuid,'a1300000-0000-4000-8000-000000000339'::uuid,'SERVICE','Restauracija predmeta',3),
('a1300000-0000-4000-8000-000000000344'::uuid,'a1300000-0000-4000-8000-000000000339'::uuid,'SERVICE','Popravka nakita',3),
('a1300000-0000-4000-8000-000000000345'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Pomoć pri sortiranju i pakovanju robe',3),
('a1300000-0000-4000-8000-000000000346'::uuid,'a1300000-0000-4000-8000-000000000102'::uuid,'SERVICE','Pomoć pri slaganju robe na police',3),
('a1300000-0000-4000-8000-000000000350'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Pomoć pri popunjavanju obrazaca',3),
('a1300000-0000-4000-8000-000000000352'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi mađarskog jezika',3),
('a1300000-0000-4000-8000-000000000353'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi slovačkog jezika',3),
('a1300000-0000-4000-8000-000000000354'::uuid,'a1300000-0000-4000-8000-000000000158'::uuid,'SERVICE','Časovi kineskog jezika',3),
('a1300000-0000-4000-8000-000000000355'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi elektrotehnike',3),
('a1300000-0000-4000-8000-000000000356'::uuid,'a1300000-0000-4000-8000-000000000146'::uuid,'SERVICE','Časovi statistike',3),
('a1300000-0000-4000-8000-000000000357'::uuid,'a1300000-0000-4000-8000-000000000173'::uuid,'SERVICE','Časovi harmonike',3),
('a1300000-0000-4000-8000-000000000358'::uuid,'a1300000-0000-4000-8000-000000000168'::uuid,'SERVICE','Obuka za korišćenje AI alata',3),
('a1300000-0000-4000-8000-000000000359'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Izrada AI asistenata',3),
('a1300000-0000-4000-8000-000000000360'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Integracija AI funkcija u softver',3),
('a1300000-0000-4000-8000-000000000362'::uuid,'a1300000-0000-4000-8000-000000000267'::uuid,'SERVICE','Deljenje promotivnog materijala',3),
('a1300000-0000-4000-8000-000000000373'::uuid,'a1300000-0000-4000-8000-000000000315'::uuid,'SERVICE','Servis mašina za sušenje veša',3),
('a1300000-0000-4000-8000-000000000374'::uuid,'a1300000-0000-4000-8000-000000000306'::uuid,'SERVICE','Popravka i krpljenje pneumatika',3),
('a1300000-0000-4000-8000-000000000375'::uuid,'a1300000-0000-4000-8000-000000000322'::uuid,'SERVICE','Oblikovanje obrva',3),
('a1300000-0000-4000-8000-000000000379'::uuid,'a1300000-0000-4000-8000-000000000228'::uuid,'SERVICE','Digitalizacija štampanih fotografija',3),
('a1300000-0000-4000-8000-000000000381'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Formatiranje dokumenata',3),
('a1300000-0000-4000-8000-000000000382'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Konverzija formata dokumenata',3),
('a1300000-0000-4000-8000-000000000383'::uuid,'a1300000-0000-4000-8000-000000000256'::uuid,'SERVICE','Sređivanje tabela i formula',3),
('a1300000-0000-4000-8000-000000000384'::uuid,'a1300000-0000-4000-8000-000000000242'::uuid,'SERVICE','Uređivanje i preoblikovanje tekstova',3),
('a1300000-0000-4000-8000-000000000385'::uuid,'a1300000-0000-4000-8000-000000000216'::uuid,'SERVICE','Izrada tehničkih crteža i CAD dokumentacije',3),
('a1300000-0000-4000-8000-000000000386'::uuid,'a1300000-0000-4000-8000-000000000199'::uuid,'SERVICE','Podešavanje i održavanje veb-hostinga',3),
('a1300000-0000-4000-8000-000000000005'::uuid,'a1300000-0000-4000-8000-000000000004'::uuid,'SERVICE','Krečenje zidova',4),
('a1300000-0000-4000-8000-000000000006'::uuid,'a1300000-0000-4000-8000-000000000004'::uuid,'SERVICE','Gletovanje zidova',4),
('a1300000-0000-4000-8000-000000000007'::uuid,'a1300000-0000-4000-8000-000000000004'::uuid,'SERVICE','Postavljanje tapeta',4),
('a1300000-0000-4000-8000-000000000008'::uuid,'a1300000-0000-4000-8000-000000000004'::uuid,'SERVICE','Dekorativno krečenje',4),
('a1300000-0000-4000-8000-000000000010'::uuid,'a1300000-0000-4000-8000-000000000009'::uuid,'SERVICE','Montaža gipsanih ploča',4),
('a1300000-0000-4000-8000-000000000011'::uuid,'a1300000-0000-4000-8000-000000000009'::uuid,'SERVICE','Izrada pregradnih zidova od gipsa',4),
('a1300000-0000-4000-8000-000000000012'::uuid,'a1300000-0000-4000-8000-000000000009'::uuid,'SERVICE','Izrada spuštenih plafona od gipsa',4),
('a1300000-0000-4000-8000-000000000014'::uuid,'a1300000-0000-4000-8000-000000000013'::uuid,'SERVICE','Postavljanje zidnih pločica',4),
('a1300000-0000-4000-8000-000000000015'::uuid,'a1300000-0000-4000-8000-000000000013'::uuid,'SERVICE','Postavljanje podnih pločica',4),
('a1300000-0000-4000-8000-000000000016'::uuid,'a1300000-0000-4000-8000-000000000013'::uuid,'SERVICE','Fugovanje pločica',4),
('a1300000-0000-4000-8000-000000000029'::uuid,'a1300000-0000-4000-8000-000000000028'::uuid,'SERVICE','Popravka slavina',4),
('a1300000-0000-4000-8000-000000000030'::uuid,'a1300000-0000-4000-8000-000000000028'::uuid,'SERVICE','Montaža sanitarija',4),
('a1300000-0000-4000-8000-000000000031'::uuid,'a1300000-0000-4000-8000-000000000028'::uuid,'SERVICE','Otpušavanje odvoda',4),
('a1300000-0000-4000-8000-000000000032'::uuid,'a1300000-0000-4000-8000-000000000028'::uuid,'SERVICE','Popravka curenja vode',4),
('a1300000-0000-4000-8000-000000000034'::uuid,'a1300000-0000-4000-8000-000000000033'::uuid,'SERVICE','Zamena utičnica i prekidača',4),
('a1300000-0000-4000-8000-000000000035'::uuid,'a1300000-0000-4000-8000-000000000033'::uuid,'SERVICE','Montaža rasvete',4),
('a1300000-0000-4000-8000-000000000036'::uuid,'a1300000-0000-4000-8000-000000000033'::uuid,'SERVICE','Popravka električnih instalacija',4),
('a1300000-0000-4000-8000-000000000039'::uuid,'a1300000-0000-4000-8000-000000000038'::uuid,'SERVICE','Čišćenje klima-uređaja',4),
('a1300000-0000-4000-8000-000000000040'::uuid,'a1300000-0000-4000-8000-000000000038'::uuid,'SERVICE','Montaža klima-uređaja',4),
('a1300000-0000-4000-8000-000000000044'::uuid,'a1300000-0000-4000-8000-000000000043'::uuid,'SERVICE','Postavljanje parketa',4),
('a1300000-0000-4000-8000-000000000045'::uuid,'a1300000-0000-4000-8000-000000000043'::uuid,'SERVICE','Brušenje i lakiranje parketa',4),
('a1300000-0000-4000-8000-000000000063'::uuid,'a1300000-0000-4000-8000-000000000062'::uuid,'SERVICE','Sastavljanje ormara',4),
('a1300000-0000-4000-8000-000000000064'::uuid,'a1300000-0000-4000-8000-000000000062'::uuid,'SERVICE','Sastavljanje kreveta',4),
('a1300000-0000-4000-8000-000000000065'::uuid,'a1300000-0000-4000-8000-000000000062'::uuid,'SERVICE','Sastavljanje stolova',4),
('a1300000-0000-4000-8000-000000000066'::uuid,'a1300000-0000-4000-8000-000000000062'::uuid,'SERVICE','Sastavljanje komoda',4),
('a1300000-0000-4000-8000-000000000109'::uuid,'a1300000-0000-4000-8000-000000000104'::uuid,'SERVICE','Pomoć pri istovaru građevinskog materijala',4),
('a1300000-0000-4000-8000-000000000148'::uuid,'a1300000-0000-4000-8000-000000000147'::uuid,'SERVICE','Matematika za osnovnu školu',4),
('a1300000-0000-4000-8000-000000000149'::uuid,'a1300000-0000-4000-8000-000000000147'::uuid,'SERVICE','Matematika za srednju školu',4),
('a1300000-0000-4000-8000-000000000150'::uuid,'a1300000-0000-4000-8000-000000000147'::uuid,'SERVICE','Matematika za fakultet',4),
('a1300000-0000-4000-8000-000000000160'::uuid,'a1300000-0000-4000-8000-000000000159'::uuid,'SERVICE','Konverzacijski engleski',4),
('a1300000-0000-4000-8000-000000000161'::uuid,'a1300000-0000-4000-8000-000000000159'::uuid,'SERVICE','Poslovni engleski',4),
('a1300000-0000-4000-8000-000000000190'::uuid,'a1300000-0000-4000-8000-000000000189'::uuid,'SERVICE','Instalacija softvera',4),
('a1300000-0000-4000-8000-000000000191'::uuid,'a1300000-0000-4000-8000-000000000189'::uuid,'SERVICE','Podešavanje operativnog sistema',4),
('a1300000-0000-4000-8000-000000000192'::uuid,'a1300000-0000-4000-8000-000000000189'::uuid,'SERVICE','Podešavanje korisničkih naloga',4),
('a1300000-0000-4000-8000-000000000194'::uuid,'a1300000-0000-4000-8000-000000000193'::uuid,'SERVICE','Servis laptopova',4),
('a1300000-0000-4000-8000-000000000201'::uuid,'a1300000-0000-4000-8000-000000000200'::uuid,'SERVICE','Izrada prezentacionih sajtova',4),
('a1300000-0000-4000-8000-000000000202'::uuid,'a1300000-0000-4000-8000-000000000200'::uuid,'SERVICE','Izrada internet prodavnica',4),
('a1300000-0000-4000-8000-000000000218'::uuid,'a1300000-0000-4000-8000-000000000217'::uuid,'SERVICE','Dizajn logotipa',4),
('a1300000-0000-4000-8000-000000000219'::uuid,'a1300000-0000-4000-8000-000000000217'::uuid,'SERVICE','Dizajn vizitkarti',4),
('a1300000-0000-4000-8000-000000000220'::uuid,'a1300000-0000-4000-8000-000000000217'::uuid,'SERVICE','Dizajn letaka i plakata',4),
('a1300000-0000-4000-8000-000000000221'::uuid,'a1300000-0000-4000-8000-000000000217'::uuid,'SERVICE','Dizajn ambalaže',4),
('a1300000-0000-4000-8000-000000000222'::uuid,'a1300000-0000-4000-8000-000000000217'::uuid,'SERVICE','Dizajn grafike za društvene mreže',4),
('a1300000-0000-4000-8000-000000000244'::uuid,'a1300000-0000-4000-8000-000000000243'::uuid,'SERVICE','Pisanje tekstova za sajtove',4),
('a1300000-0000-4000-8000-000000000245'::uuid,'a1300000-0000-4000-8000-000000000243'::uuid,'SERVICE','Pisanje marketinških tekstova',4),
('a1300000-0000-4000-8000-000000000246'::uuid,'a1300000-0000-4000-8000-000000000243'::uuid,'SERVICE','Pisanje opisa proizvoda',4),
('a1300000-0000-4000-8000-000000000250'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i engleskog',4),
('a1300000-0000-4000-8000-000000000251'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i nemačkog',4),
('a1300000-0000-4000-8000-000000000252'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i francuskog',4),
('a1300000-0000-4000-8000-000000000258'::uuid,'a1300000-0000-4000-8000-000000000257'::uuid,'SERVICE','Unos podataka',4),
('a1300000-0000-4000-8000-000000000259'::uuid,'a1300000-0000-4000-8000-000000000257'::uuid,'SERVICE','Sređivanje evidencija',4),
('a1300000-0000-4000-8000-000000000260'::uuid,'a1300000-0000-4000-8000-000000000257'::uuid,'SERVICE','Digitalizacija dokumenata',4),
('a1300000-0000-4000-8000-000000000330'::uuid,'a1300000-0000-4000-8000-000000000329'::uuid,'SERVICE','Skraćivanje odeće',4),
('a1300000-0000-4000-8000-000000000331'::uuid,'a1300000-0000-4000-8000-000000000329'::uuid,'SERVICE','Popravka odeće',4),
('a1300000-0000-4000-8000-000000000361'::uuid,'a1300000-0000-4000-8000-000000000207'::uuid,'SERVICE','Automatizacija poslovnih procesa uz AI',4),
('a1300000-0000-4000-8000-000000000363'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i italijanskog',4),
('a1300000-0000-4000-8000-000000000364'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i španskog',4),
('a1300000-0000-4000-8000-000000000365'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i ruskog',4),
('a1300000-0000-4000-8000-000000000366'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i mađarskog',4),
('a1300000-0000-4000-8000-000000000367'::uuid,'a1300000-0000-4000-8000-000000000249'::uuid,'SERVICE','Prevođenje tekstova između srpskog i slovačkog',4),
('a1300000-0000-4000-8000-000000000368'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid,'SERVICE','Usmeno prevođenje između srpskog i engleskog',4),
('a1300000-0000-4000-8000-000000000369'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid,'SERVICE','Usmeno prevođenje između srpskog i nemačkog',4),
('a1300000-0000-4000-8000-000000000370'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid,'SERVICE','Usmeno prevođenje između srpskog i francuskog',4),
('a1300000-0000-4000-8000-000000000371'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid,'SERVICE','Usmeno prevođenje između srpskog i mađarskog',4),
('a1300000-0000-4000-8000-000000000372'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid,'SERVICE','Usmeno prevođenje između srpskog i ruskog',4),
('a1300000-0000-4000-8000-000000000377'::uuid,'a1300000-0000-4000-8000-000000000233'::uuid,'SERVICE','Retuširanje fotografija',4),
('a1300000-0000-4000-8000-000000000378'::uuid,'a1300000-0000-4000-8000-000000000233'::uuid,'SERVICE','Digitalna restauracija fotografija',4),
('a1300000-0000-4000-8000-000000000380'::uuid,'a1300000-0000-4000-8000-000000000262'::uuid,'SERVICE','Dizajn i redizajn prezentacija',4);
CREATE TEMP TABLE catalog_v2_seed_modes(category_id uuid,execution_scope text,PRIMARY KEY(category_id,execution_scope)) ON COMMIT DROP;
INSERT INTO catalog_v2_seed_modes VALUES
('a1300000-0000-4000-8000-000000000081'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000085'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000086'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000087'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000088'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000089'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000092'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000093'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000094'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000095'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000096'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000097'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000098'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000099'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000100'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000127'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000131'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000132'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000133'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000134'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000135'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000136'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000137'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000138'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000139'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000140'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000141'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000142'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000143'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000144'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000290'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000291'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000292'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000293'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000294'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000295'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000296'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000297'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000299'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000300'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000302'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000302'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000303'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000347'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000348'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000349'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000351'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000351'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000376'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000004'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000009'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000013'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000017'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000018'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000019'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000020'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000022'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000023'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000024'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000025'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000026'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000028'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000033'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000037'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000038'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000041'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000043'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000046'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000047'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000048'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000049'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000050'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000051'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000052'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000053'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000054'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000056'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000057'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000058'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000059'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000060'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000062'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000067'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000068'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000069'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000070'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000071'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000072'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000073'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000074'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000076'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000076'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000077'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000077'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000078'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000078'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000079'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000079'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000082'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000083'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000084'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000090'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000091'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000103'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000104'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000105'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000106'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000107'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000108'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000111'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000112'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000113'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000114'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000115'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000116'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000118'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000119'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000120'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000121'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000122'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000123'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000124'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000125'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000128'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000129'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000130'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000147'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000147'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000151'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000151'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000152'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000152'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000153'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000153'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000154'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000154'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000155'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000155'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000156'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000156'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000157'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000157'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000159'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000159'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000162'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000162'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000163'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000163'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000164'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000164'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000165'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000165'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000166'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000166'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000167'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000167'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000169'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000169'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000170'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000170'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000171'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000171'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000172'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000172'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000174'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000174'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000175'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000175'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000176'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000176'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000177'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000177'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000178'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000178'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000179'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000179'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000180'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000180'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000182'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000182'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000183'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000183'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000184'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000185'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000185'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000186'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000186'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000189'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000189'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000193'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000195'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000196'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000197'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000197'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000198'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000198'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000200'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000203'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000204'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000205'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000206'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000207'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000208'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000209'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000210'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000211'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000212'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000213'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000214'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000217'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000223'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000224'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000225'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000226'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000227'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000229'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000230'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000231'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000232'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000233'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000235'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000236'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000237'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000238'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000239'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000240'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000243'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000247'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000248'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000253'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000255'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000257'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000257'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000261'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000262'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000263'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000263'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000264'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000265'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000265'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000266'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000266'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000268'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000269'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000270'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000271'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000272'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000275'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000275'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000276'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000277'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000278'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000279'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000280'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000281'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000282'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000284'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000285'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000286'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000287'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000288'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000307'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000308'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000309'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000310'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000311'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000312'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000313'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000314'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000316'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000317'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000318'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000319'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000320'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000323'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000324'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000325'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000326'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000327'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000327'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000329'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000332'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000333'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000334'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000335'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000336'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000337'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000338'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000340'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000341'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000342'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000343'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000344'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000345'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000346'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000350'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000350'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000352'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000352'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000353'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000353'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000354'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000354'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000355'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000355'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000356'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000356'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000357'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000357'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000358'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000358'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000359'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000360'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000362'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000373'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000374'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000375'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000379'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000381'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000382'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000383'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000384'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000385'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000386'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000005'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000006'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000007'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000008'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000010'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000011'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000012'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000014'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000015'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000016'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000029'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000030'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000031'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000032'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000034'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000035'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000036'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000039'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000040'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000044'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000045'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000063'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000064'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000065'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000066'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000109'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000148'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000148'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000149'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000149'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000150'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000150'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000160'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000160'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000161'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000161'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000190'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000190'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000191'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000191'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000192'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000192'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000194'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000201'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000202'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000218'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000219'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000220'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000221'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000222'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000244'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000245'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000246'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000250'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000251'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000252'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000258'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000258'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000259'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000259'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000260'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000260'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000330'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000331'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000361'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000363'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000364'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000365'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000366'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000367'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000368'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000368'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000369'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000369'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000370'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000370'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000371'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000371'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000372'::uuid,'ON_SITE'),
('a1300000-0000-4000-8000-000000000372'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000377'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000378'::uuid,'REMOTE'),
('a1300000-0000-4000-8000-000000000380'::uuid,'REMOTE');
DO $cutover$
DECLARE v_version bigint;
BEGIN
 -- The existing catalog writer fence: every catalog writer takes this row lock first.
 SELECT catalog_version+1 INTO STRICT v_version FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 UPDATE private.work_taxonomy_categories c
   SET label=left(c.label,100)||' [arh '||right(c.id::text,12)||']',
       canonical_key=private.taxonomy_normalize_v1(left(c.label,100)||' [arh '||right(c.id::text,12)||']'),
       state='RETIRED',updated_at=clock_timestamp()
 WHERE c.label NOT LIKE '%[arh %]' AND (c.state<>'RETIRED' OR c.canonical_key IN (
   SELECT private.taxonomy_normalize_v1(s.label) FROM catalog_v2_seed s));
 UPDATE private.work_taxonomy_categories SET state='RETIRED',updated_at=clock_timestamp() WHERE state<>'RETIRED';
 INSERT INTO private.work_taxonomy_categories(id,parent_id,node_kind,label,canonical_key,state,source,catalog_version)
 SELECT s.id,s.parent_id,s.node_kind,s.label,private.taxonomy_normalize_v1(s.label),'ESTABLISHED','SYSTEM',v_version
 FROM catalog_v2_seed s ORDER BY s.depth,s.id;
 INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
 SELECT m.category_id,m.execution_scope,'AI13_CATALOG_V2_SEED_1' FROM catalog_v2_seed_modes m;
 UPDATE private.work_taxonomy_control SET catalog_version=v_version,updated_at=clock_timestamp() WHERE singleton;
 -- Postflight: the V2 contract itself must accept the complete catalog.
 IF jsonb_array_length(private.taxonomy_catalog_snapshot_v2()->'snapshot'->'nodes')<>384
 THEN RAISE EXCEPTION 'CATALOG_V2_CUTOVER_POSTFLIGHT'; END IF;
END
$cutover$;

RESET lock_timeout; RESET statement_timeout;
COMMIT;
