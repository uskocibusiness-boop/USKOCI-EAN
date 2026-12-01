-- SOURCE ONLY: requires foundation + binding + matching + Edge + downstream qualification.
BEGIN;
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
CREATE FUNCTION private.need_mixed_plan_identity_v1(p jsonb, signed boolean)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = 'pg_catalog'
AS $identity$
DECLARE a jsonb; b jsonb;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p)<>2 THEN RETURN false; END IF;
 a:=p->0;b:=p->1;
 IF jsonb_typeof(a) IS DISTINCT FROM 'object' OR jsonb_typeof(b) IS DISTINCT FROM 'object'
  OR a->>'service' IS NULL OR a->>'service' IS DISTINCT FROM b->>'service'
  OR NOT coalesce((a->>'mode'='ON_SITE' AND b->>'mode'='REMOTE') OR (a->>'mode'='REMOTE' AND b->>'mode'='ON_SITE'),false)
 THEN RETURN false; END IF;
 IF a->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND b->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') THEN
  RETURN coalesce(a->>'categoryId' ~* '^[0-9a-f-]{36}$' AND lower(a->>'categoryId')=lower(b->>'categoryId'),false);
 END IF;
 IF a->>'action' IN ('CREATE_CHILD','CREATE_NEW_BRANCH') AND a->>'action'=b->>'action'
   AND a->'parentId' IS NOT DISTINCT FROM b->'parentId' THEN
  IF signed THEN RETURN coalesce(jsonb_typeof(a->'path')='array' AND a->'path' IS NOT DISTINCT FROM b->'path',false); END IF;
  RETURN coalesce(jsonb_typeof(a->'proposedPath')='array' AND a->'proposedPath' IS NOT DISTINCT FROM b->'proposedPath',false);
 END IF;
 RETURN false;
END $identity$;
REVOKE ALL ON FUNCTION private.need_mixed_plan_identity_v1(jsonb,boolean) FROM PUBLIC,anon,authenticated,service_role;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('private.normalize_task_geography(jsonb)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='i'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=false
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') IS DISTINCT FROM '988e84439b21361e679d12b6f5733e7c'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: normalize_task_geography'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$value-ARRAY['mode','start','end','waypoints','serviceArea']$old$,$new$value-ARRAY['mode','start','end','waypoints','serviceArea','acceptsRemote']$new$],
  ARRAY[$old$  a:=private.normalize_location_point(value->'start');$old$,$new$  if value ? 'acceptsRemote' and (jsonb_typeof(value->'acceptsRemote') is distinct from 'boolean'
    or (value->'acceptsRemote'='true'::jsonb and mode not in ('STATIONARY','AREA_BASED'))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  a:=private.normalize_location_point(value->'start');$new$],
  ARRAY[$old$  return result;$old$,$new$  if value ? 'acceptsRemote' then result:=result||jsonb_build_object('acceptsRemote',value->'acceptsRemote'); end if;
  return result;$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: normalize_task_geography'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: normalize_task_geography'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_confirm_need_edit_from_review(uuid, integer, uuid, text)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') IS DISTINCT FROM '82a6a99c52610f31232461b0e8e19741'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: rpc_confirm_need_edit_from_review'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$v_handoff:=case when v_exec_mode='REMOTE' then v_facts->'need.handoff' else null end;$old$,$new$v_handoff:=case when v_exec_mode='REMOTE' or v_geo->'acceptsRemote'='true'::jsonb then v_facts->'need.handoff' else null end;$new$],
  ARRAY[$old$if v_exec_mode='REMOTE' and v_handoff is null then$old$,$new$if (v_exec_mode='REMOTE' or v_geo->'acceptsRemote'='true'::jsonb) and v_handoff is null then$new$],
  ARRAY[$old$execution_location_mode=v_exec_mode,task_country_code=v_country,task_timezone=v_timezone,$old$,$new$execution_location_mode=v_exec_mode,accepts_remote=coalesce(v_geo->'acceptsRemote'='true'::jsonb,false),task_country_code=v_country,task_timezone=v_timezone,$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: rpc_confirm_need_edit_from_review'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: rpc_confirm_need_edit_from_review'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_prepare_ai_task_review(uuid, timestamp with time zone, jsonb)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}') IS DISTINCT FROM '63ecc5618f857fa2ccc9a4132f206dea'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: rpc_prepare_ai_task_review'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$ for item in select x from jsonb_array_elements(review->'facts') x loop$old$,$new$ if location#>'{geography,acceptsRemote}'='true'::jsonb then
  raise exception 'MIXED_EXECUTION_SIGNED_REVIEW_REQUIRED' using errcode='22023';
 end if;
 for item in select x from jsonb_array_elements(review->'facts') x loop$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: rpc_prepare_ai_task_review'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: rpc_prepare_ai_task_review'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_prepare_ai_task_review_taxonomy(uuid, timestamp with time zone, jsonb)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}') IS DISTINCT FROM '039bb7bd4e309e9568e39400f03078ad'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: rpc_prepare_ai_task_review_taxonomy'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$v_scope text; v_projection jsonb; v_handoff jsonb;$old$,$new$v_scope text; v_projection jsonb; v_handoff jsonb; v_modes text[]; v_remote_index integer;$new$],
  ARRAY[$old$ for item in select x from jsonb_array_elements(review->'facts') x loop$old$,$new$ v_modes:=private.need_execution_scopes_v1(location#>>'{geography,mode}',coalesce(location#>'{geography,acceptsRemote}'='true'::jsonb,false));
 if cardinality(v_modes)=2 and not exists(select 1 from jsonb_array_elements(review->'facts') f
  where f->>'key'='need.task_geography' and f->>'status'<>'UNKNOWN'
   and f#>'{value,acceptsRemote}'='true'::jsonb and f#>>'{value,mode}'=location#>>'{geography,mode}')
 then raise exception 'MIXED_EXECUTION_CONVERSATION_REQUIRED' using errcode='22023'; end if;
 for item in select x from jsonb_array_elements(review->'facts') x loop$new$],
  ARRAY[$old$if location#>>'{geography,mode}' is distinct from 'REMOTE' then continue; end if;$old$,$new$if not ('REMOTE'=ANY(v_modes)) then continue; end if;$new$],
  ARRAY[$old$if location#>>'{geography,mode}'='REMOTE' and not exists$old$,$new$if 'REMOTE'=ANY(v_modes) and not exists$new$],
  ARRAY[$old$and (location#>>'{geography,mode}' is distinct from 'REMOTE' or exists($old$,$new$and (not ('REMOTE'=ANY(v_modes)) or exists($new$],
  ARRAY[$old$jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_mode)),u,c.id);$old$,$new$(select jsonb_agg(jsonb_build_object('service',v_service,'mode',m) order by o) from unnest(v_modes) with ordinality x(m,o)),u,c.id);$new$],
  ARRAY[$old$ if v_mode='REMOTE' and (v_handoff is null or not private.taxonomy_handoff_valid_v1(v_handoff)) then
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
$old$,$new$ if 'REMOTE'=ANY(v_modes) and (v_handoff is null or not private.taxonomy_handoff_valid_v1(v_handoff)) then
   v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   envelope:=envelope||jsonb_build_object('canAccept',false,'missingRequired',missing);
 elsif v_projection->>'status'='READY' and 'REMOTE'=ANY(v_modes) then
   select ordinality-1 into v_remote_index from jsonb_array_elements(v_projection->'classificationCandidates') with ordinality x(plan,ordinality) where plan->>'mode'='REMOTE';
   if v_remote_index is null or (v_projection#>array['classificationCandidates',v_remote_index::text,'handoff'] is not null
      and v_projection#>array['classificationCandidates',v_remote_index::text,'handoff'] is distinct from v_handoff) then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
     envelope:=envelope||jsonb_build_object('canAccept',false);
   else
     v_projection:=jsonb_set(v_projection,array['classificationCandidates',v_remote_index::text,'handoff'],v_handoff,true);
   end if;
 end if;
 if cardinality(v_modes)=2 and (v_projection->>'status' is distinct from 'READY'
   or not private.need_mixed_plan_identity_v1(v_projection->'classificationCandidates',true)) then
   v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
     'reviewedServiceModes','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   envelope:=envelope||jsonb_build_object('canAccept',false);
 end if;
$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: rpc_prepare_ai_task_review_taxonomy'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: rpc_prepare_ai_task_review_taxonomy'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_save_need_draft_from_review(uuid, uuid, text)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}') IS DISTINCT FROM 'ffa8678d643a72ace3cad2c321a4210b'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: rpc_save_need_draft_from_review'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$v_handoff:=case when v_exec_mode='REMOTE' then v_facts->'need.handoff' else null end;$old$,$new$v_handoff:=case when v_exec_mode='REMOTE' or v_geo->'acceptsRemote'='true'::jsonb then v_facts->'need.handoff' else null end;$new$],
  ARRAY[$old$if v_exec_mode='REMOTE' and v_handoff is null then$old$,$new$if (v_exec_mode='REMOTE' or v_geo->'acceptsRemote'='true'::jsonb) and v_handoff is null then$new$],
  ARRAY[$old$execution_location_mode,public_photo_paths,task_country_code,task_timezone,price_basis$old$,$new$execution_location_mode,accepts_remote,public_photo_paths,task_country_code,task_timezone,price_basis$new$],
  ARRAY[$old$v_exec_mode,v_photos,v_country,v_timezone,case when v_mode='MY_PRICE'$old$,$new$v_exec_mode,coalesce(v_geo->'acceptsRemote'='true'::jsonb,false),v_photos,v_country,v_timezone,case when v_mode='MY_PRICE'$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: rpc_save_need_draft_from_review'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: rpc_save_need_draft_from_review'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid, uuid, uuid, uuid, uuid, text, bigint, jsonb)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog, private']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') IS DISTINCT FROM '2e8a861398c36a4efc23fa961b45897b'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: rpc_taxonomy_capture_gemini_turn_hints_service'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$IF p_purpose='WORKER_CAPABILITY' THEN v_normalized:=v_normalized||'|'||(v_row->>'mode'); END IF;$old$,$new$IF p_purpose='WORKER_CAPABILITY' OR (p_purpose='NEED_SERVICE' AND v_count=2 AND private.need_mixed_plan_identity_v1(p_proposals,false)) THEN v_normalized:=v_normalized||'|'||(v_row->>'mode'); END IF;$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: rpc_taxonomy_capture_gemini_turn_hints_service'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: rpc_taxonomy_capture_gemini_turn_hints_service'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid, uuid, text, uuid, jsonb)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog, private']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') IS DISTINCT FROM '2144b976268327b361b955b267583a48'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: rpc_taxonomy_commit_reviewed_batch_service'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$(p_purpose='NEED_SERVICE' AND jsonb_array_length(p_plans)<>1)$old$,$new$(p_purpose='NEED_SERVICE' AND jsonb_array_length(p_plans) NOT BETWEEN 1 AND 2)$new$],
  ARRAY[$old$ v_review_fingerprint:=v_review->>'classificationCatalogFingerprint';$old$,$new$ IF p_purpose='NEED_SERVICE' THEN
  IF cardinality(private.need_execution_scopes_v1(v_review#>>'{location,geography,mode}',
    coalesce(v_review#>'{location,geography,acceptsRemote}'='true'::jsonb,false))) IS DISTINCT FROM jsonb_array_length(p_plans)
    OR (jsonb_array_length(p_plans)=2 AND NOT private.need_mixed_plan_identity_v1(p_plans,true))
  THEN RAISE EXCEPTION 'BATCH_SERVICE_OR_MODE_NOT_REVIEWED' USING errcode='42501'; END IF;
 END IF;
 v_review_fingerprint:=v_review->>'classificationCatalogFingerprint';$new$],
  ARRAY[$old$    v_visible_mode:=(CASE v_review#>>'{location,geography,mode}'
      WHEN 'REMOTE' THEN 'REMOTE'
      WHEN 'STATIONARY' THEN 'ON_SITE'
      WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
      WHEN 'MULTI_STOP' THEN 'ON_SITE'
      WHEN 'AREA_BASED' THEN 'ON_SITE'
      ELSE 'UNCONFIRMED' END)=v_mode;$old$,$new$    v_visible_mode:=v_mode=ANY(private.need_execution_scopes_v1(v_review#>>'{location,geography,mode}',
      coalesce(v_review#>'{location,geography,acceptsRemote}'='true'::jsonb,false)));$new$],
  ARRAY[$old$  v_items:=v_items||jsonb_build_array(jsonb_build_object($old$,$new$  IF p_purpose='NEED_SERVICE' AND jsonb_array_length(p_plans)=2 AND v_index>0
     AND v_items#>>'{0,categoryId}' IS DISTINCT FROM v_category::text THEN
    RAISE EXCEPTION 'BATCH_MIXED_CANONICAL_ID_MISMATCH' USING errcode='42501'; END IF;
  v_items:=v_items||jsonb_build_array(jsonb_build_object($new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: rpc_taxonomy_commit_reviewed_batch_service'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: rpc_taxonomy_commit_reviewed_batch_service'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('private.stage_task_replacement(uuid, uuid, text, jsonb)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') IS DISTINCT FROM '0aafb04eceffd3c9d1efbb329028210e'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: stage_task_replacement'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$v_handoff:=case when v_exec_mode='REMOTE' then v_facts->'need.handoff' else null end;$old$,$new$v_handoff:=case when v_exec_mode='REMOTE' or v_geo->'acceptsRemote'='true'::jsonb then v_facts->'need.handoff' else null end;$new$],
  ARRAY[$old$if v_exec_mode='REMOTE' and v_handoff is null then$old$,$new$if (v_exec_mode='REMOTE' or v_geo->'acceptsRemote'='true'::jsonb) and v_handoff is null then$new$],
  ARRAY[$old$execution_location_mode,public_photo_paths,task_country_code,task_timezone,price_basis$old$,$new$execution_location_mode,accepts_remote,public_photo_paths,task_country_code,task_timezone,price_basis$new$],
  ARRAY[$old$v_exec_mode,v_photos,v_country,v_timezone,case when v_mode='MY_PRICE'$old$,$new$v_exec_mode,coalesce(v_geo->'acceptsRemote'='true'::jsonb,false),v_photos,v_country,v_timezone,case when v_mode='MY_PRICE'$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: stage_task_replacement'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: stage_task_replacement'; END IF;
END $mixed_patch$;
DO $mixed_patch$
DECLARE target regprocedure:=to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid, uuid, uuid, uuid, text, text, jsonb, jsonb, text, boolean)'); original jsonb; d text; patch text[];
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.prosecdef=false
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') IS DISTINCT FROM '1fd600075014202a6cc719c262af6e5e'
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_PREIMAGE_DRIFT: taxonomy_first_plan_complete_receipt_v1'; END IF;
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
 FOREACH patch SLICE 1 IN ARRAY ARRAY[
  ARRAY[$old$v_handoff jsonb;v_mode text;v_count integer;$old$,$new$v_handoff jsonb;v_mode text;v_count integer;v_modes text[];v_plan jsonb;v_seen text[]:=ARRAY[]::text[];$new$],
  ARRAY[$old$IF v_count<>1 OR jsonb_array_length(v_proposals)<>1 THEN$old$,$new$IF v_count<>1 OR jsonb_array_length(v_proposals) NOT BETWEEN 1 AND 2 THEN$new$],
  ARRAY[$old$  v_mode:=CASE WHEN v_geography->>'mode'='REMOTE' THEN 'REMOTE'
   WHEN v_geography->>'mode' IN('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END;
  IF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
  OR private.taxonomy_normalize_v1(v_proposals#>>'{0,service}') IS DISTINCT FROM private.taxonomy_normalize_v1(v_category#>>'{}')
  OR v_proposals#>>'{0,mode}' IS DISTINCT FROM v_mode
  OR coalesce(v_proposals#>'{0,handoff}','null'::jsonb) IS DISTINCT FROM
     coalesce(CASE WHEN v_mode='REMOTE' THEN v_handoff END,'null'::jsonb) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;$old$,$new$  v_modes:=private.need_execution_scopes_v1(v_geography->>'mode',coalesce(v_geography->'acceptsRemote'='true'::jsonb,false));
  IF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR cardinality(v_modes) IS DISTINCT FROM jsonb_array_length(v_proposals)
    OR (cardinality(v_modes)=2 AND NOT private.need_mixed_plan_identity_v1(v_proposals,false)) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  FOR v_plan IN SELECT value FROM jsonb_array_elements(v_proposals) LOOP
   v_mode:=v_plan->>'mode';
   IF v_mode IS NULL OR NOT v_mode=ANY(v_modes) OR v_mode=ANY(v_seen)
    OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM private.taxonomy_normalize_v1(v_category#>>'{}')
    OR coalesce(v_plan->'handoff','null'::jsonb) IS DISTINCT FROM coalesce(CASE WHEN v_mode='REMOTE' THEN v_handoff END,'null'::jsonb)
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
   v_seen:=array_append(v_seen,v_mode);
  END LOOP;$new$]
 ] LOOP
 IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_ANCHOR_DRIFT: taxonomy_first_plan_complete_receipt_v1'; END IF;
 d:=replace(d,patch[1],patch[2]);
 END LOOP;
 EXECUTE d;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
 THEN RAISE EXCEPTION 'MIXED_UPSTREAM_METADATA_DRIFT: taxonomy_first_plan_complete_receipt_v1'; END IF;
END $mixed_patch$;
COMMIT;
