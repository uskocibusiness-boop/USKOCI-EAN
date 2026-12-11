-- SOURCE ONLY. One ordered, reviewable V2 replay. Requires typed ROOT seed,
-- current-schema/R10 rebaseline, and fresh/upgrade integration before execution.
-- Worker-definition lineage into the captured baseline (not a whole-schema
-- migration manifest): v2_integral_dev_20261208.sql ->
-- classification_contract_v2_20261209.sql -> worker_service_limit_20261209.sql ->
-- scope_witness_rationalization_20261209.sql -> dispatch_all_relevant_20261210.sql
-- -> THIS PACKAGE LAST. The last three writers reproduce the exact captured
-- Worker preimages. Do not rerun the historical AI12/15/16 specimens or the
-- superseded need_mixed_execution_profile_offer_candidate.sql afterward.
-- Their old SOURCE ONLY headers do not establish current deployment status.
-- Worker initial/review/Save carry only active profile facts; typed-only
-- context precedes its V2 projection/review callers, then Save follows activation.
-- V1 Save receipt replay and reason-marker application readback are retired.
-- R10 Worker export uses the same five active profile fields, including for
-- historical candidate JSON. This projection does not mutate stored rows or
-- grant an export. worker_v2_review_activation_integrated_20261211.rollback.sql
-- restores all twelve exact captured definitions and the retired helper. Neither
-- file changes business rows, configuration, migration history or R10 pins.
-- Retires only private.worker_remote_review_ready_v1 after its three external
-- callers below are replaced; all other V1 helpers remain pending wider work.
DO $source_only$ BEGIN
  RAISE EXCEPTION 'WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED';
END $source_only$;

BEGIN;
DO $preimage$ BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.worker_remote_review_ready_v1(jsonb)')))
      IS DISTINCT FROM '131796d67f0451c68760806e6b385a2b' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.worker_remote_review_ready_v1';
  END IF;
  IF md5(pg_get_functiondef('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)'::regprocedure))
     IS DISTINCT FROM '219e7b0a76e1ae56cad37f4f87b1d7d3' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_worker_service_from_application';
  END IF;
  IF md5(pg_get_functiondef('private.worker_ai_initial(uuid)'::regprocedure))
      IS DISTINCT FROM 'e74f666d636b83d53e5795450a774202' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.worker_ai_initial(uuid)';
  END IF;
  IF md5(pg_get_functiondef('private.worker_ai_source(uuid)'::regprocedure))
      IS DISTINCT FROM '80b68ae6f3ab164eee3d9f3faad11b0d' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.worker_ai_source(uuid)';
  END IF;
  IF md5(pg_get_functiondef('private.worker_ai_document(uuid)'::regprocedure))
      IS DISTINCT FROM '8d796caef6b4039c89c6bf16a9e6c020' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.worker_ai_document(uuid)';
  END IF;
  IF md5(pg_get_functiondef('public.rpc_read_worker_ai_taxonomy(uuid)'::regprocedure))
      IS DISTINCT FROM 'a6e7e1c87b1863a92a1095f252777c7f' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_read_worker_ai_taxonomy(uuid)';
  END IF;
  IF md5(pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure))
      IS DISTINCT FROM '9fcec389546775370e140dbe59956fe3' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)';
  END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure))
      IS DISTINCT FROM '849ab0e7a7234886df50419867e7db93' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)';
  END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure))
      IS DISTINCT FROM '7b11d5a60d017ec429be734c0ed8822f' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)';
  END IF;
  IF md5(pg_get_functiondef('private.complete_worker_profile_v1(uuid,uuid,text)'::regprocedure))
      IS DISTINCT FROM '5a0c4377b6c390476b0e226c3b445ce8' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.complete_worker_profile_v1(uuid,uuid,text)';
  END IF;
  IF md5(pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure))
      IS DISTINCT FROM '5a9ad6ac5c1e448a9eb46de3e30175e2' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: private.worker_ai_service_mode_context_v1(uuid,uuid)';
  END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure))
      IS DISTINCT FROM 'e80ae7a203e67d6b8418c88553c9f06f' THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_PREIMAGE_MISMATCH: public.rpc_save_worker_ai_review(uuid,text,uuid)';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories
      WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED';
  END IF;
END $preimage$;

DO $worker_integrated_metadata_preflight$
DECLARE expected record;
BEGIN
  FOR expected IN SELECT * FROM (VALUES
    ('private.worker_ai_source(uuid)','80b68ae6f3ab164eee3d9f3faad11b0d','{postgres=X/postgres}'),
    ('private.worker_ai_initial(uuid)','e74f666d636b83d53e5795450a774202','{postgres=X/postgres}'),
    ('private.worker_ai_document(uuid)','8d796caef6b4039c89c6bf16a9e6c020','{postgres=X/postgres}'),
    ('public.rpc_read_worker_ai_taxonomy(uuid)','a6e7e1c87b1863a92a1095f252777c7f','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
    ('private.worker_ai_service_mode_context_v1(uuid,uuid)','5a9ad6ac5c1e448a9eb46de3e30175e2','{postgres=X/postgres}'),
    ('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)','9fcec389546775370e140dbe59956fe3','{postgres=X/postgres}'),
    ('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)','849ab0e7a7234886df50419867e7db93','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
    ('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)','7b11d5a60d017ec429be734c0ed8822f','{postgres=X/postgres,service_role=X/postgres}'),
    ('private.complete_worker_profile_v1(uuid,uuid,text)','5a0c4377b6c390476b0e226c3b445ce8','{postgres=X/postgres}'),
    ('public.rpc_save_worker_ai_review(uuid,text,uuid)','e80ae7a203e67d6b8418c88553c9f06f','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
    ('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)','219e7b0a76e1ae56cad37f4f87b1d7d3','{postgres=X/postgres,authenticated=X/postgres}'),
    ('private.worker_remote_review_ready_v1(jsonb)','131796d67f0451c68760806e6b385a2b','{postgres=X/postgres}')
  ) AS rows(signature,definition_md5,acl) LOOP
    IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(expected.signature)
      AND md5(pg_get_functiondef(p.oid))=expected.definition_md5
      AND p.proowner='postgres'::regrole AND p.proacl::text=expected.acl) THEN
      RAISE EXCEPTION 'WORKER_V2_INTEGRATED_METADATA_MISMATCH: %', expected.signature;
    END IF;
  END LOOP;
END $worker_integrated_metadata_preflight$;

DO $worker_export_preflight$ BEGIN
  IF md5(pg_get_functiondef('private.data_export_worker_candidate_v5(jsonb)'::regprocedure))
      IS DISTINCT FROM 'dab482e2cf98b49813d13e79e9898db2' THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_PREIMAGE_MISMATCH';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM pg_proc p
      WHERE p.oid='private.data_export_worker_candidate_v5(jsonb)'::regprocedure
        AND p.proowner='postgres'::regrole
        AND p.proacl::text='{postgres=X/postgres}'
        AND NOT p.prosecdef AND NOT p.proisstrict AND p.provolatile='i'
        AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_METADATA_MISMATCH';
  END IF;
END $worker_export_preflight$;

CREATE OR REPLACE FUNCTION private.data_export_worker_candidate_v5(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object(
   'displayName',private.data_export_scalar_v5(v->'displayName','string'),
   'bio',private.data_export_scalar_v5(v->'bio','string'),
   'skills',private.data_export_array_v5(v->'skills','string'),
   'workAreas',private.data_export_worker_areas_v5(v->'workAreas'),
   'location',jsonb_build_object(
     'operatingCountryCode',private.data_export_scalar_v5(v#>'{location,operatingCountryCode}','string'),
     'city',private.data_export_scalar_v5(v#>'{location,city}','string'),
     'radiusKm',private.data_export_scalar_v5(v#>'{location,radiusKm}','number'),
     'approximatePosition',jsonb_build_object(
       'latitude',private.data_export_scalar_v5(v#>'{location,approximatePosition,latitude}','number'),
       'longitude',private.data_export_scalar_v5(v#>'{location,approximatePosition,longitude}','number'))));
$function$;

DO $worker_export_postflight$ BEGIN
  IF md5(pg_get_functiondef('private.data_export_worker_candidate_v5(jsonb)'::regprocedure))
      IS DISTINCT FROM '01ce86010f5c31e1ab1e0c7f9825b1fd' THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_POSTIMAGE_MISMATCH';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM pg_proc p
      WHERE p.oid='private.data_export_worker_candidate_v5(jsonb)'::regprocedure
        AND p.proowner='postgres'::regrole
        AND p.proacl::text='{postgres=X/postgres}'
        AND NOT p.prosecdef AND NOT p.proisstrict AND p.provolatile='i'
        AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'WORKER_V2_EXPORT_METADATA_MISMATCH';
  END IF;
END $worker_export_postflight$;

-- Only persisted facts that this conversation can edit or relies on for
-- activation make a review stale. The old whole-row witness also included
-- retired equipment, availability, team capacity and unrelated profile data.
CREATE OR REPLACE FUNCTION private.worker_ai_source(aid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object(
   'profile',jsonb_build_object('id',p.id,'accountId',p.account_id,
     'status',p.profile_status,'displayName',p.display_name,'bio',p.bio,'skills',p.skills),
   'location',private.worker_location_document(p.id)-'revision',
   'workAreas',private.worker_saved_areas_v1(aid))
 from public.app_profiles p where p.account_id=aid and p.kind='WORKER';
$function$;

CREATE OR REPLACE FUNCTION private.worker_ai_initial(aid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 select * into p from public.app_profiles where account_id=aid and kind='WORKER';
 if found and p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 return jsonb_build_object('displayName',coalesce(p.display_name,''),'bio',coalesce(p.bio,''),
  'skills',coalesce(to_jsonb(p.skills),'[]'::jsonb),'workAreas',private.worker_saved_areas_v1(aid),
  'location',coalesce(private.worker_location_document(p.id)-array['profileId','accountId','revision'],
    jsonb_build_object('operatingCountryCode',null,'city','','radiusKm',15,'approximatePosition',null)));
end $function$;

-- Every snapshot caller uses this same owned V2 review and its exact receipt.
-- The service context also calls this helper and removes review/saved before
-- returning model input, so ownership is tied to the session, not auth.uid().
CREATE OR REPLACE FUNCTION private.worker_ai_document(cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','conversationId',s.conversation_id,'accountId',s.account_id,
  'profileId',s.profile_id,'status',c.status,'profileStatus',coalesce((select p.profile_status from public.app_profiles p where p.id=s.profile_id),'DRAFT'),
  'revision',s.revision,'candidate',s.candidate,'safety',s.safety,
  'stale',s.base_hash<>private.worker_ai_source_hash(s.account_id),
  'messages',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'role',m.role,'body',m.body,'sequence',m.sequence_no) order by m.sequence_no)
    from (select * from public.ai_messages where conversation_id=cid order by sequence_no desc limit 100) m),'[]'::jsonb),
  'turn',(select private.worker_ai_turn_document(t.turn_id) from private.worker_ai_turns t where t.conversation_id=cid order by t.created_at desc,t.turn_id desc limit 1),
  'review',review.envelope,'saved',review.receipt)
 from private.worker_ai_sessions s join public.ai_conversations c on c.id=s.conversation_id and c.account_id=s.account_id and c.purpose='PROFILE'
 left join lateral (
   select r.envelope,saved.receipt
   from private.worker_ai_reviews r
   left join private.worker_ai_saves saved on saved.review_id=r.id and saved.account_id=s.account_id
   where r.conversation_id=s.conversation_id and r.account_id=s.account_id
     and r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
   order by (saved.review_id is not null) desc,r.created_at desc,r.id desc limit 1
 ) review on true
 where s.conversation_id=cid;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_taxonomy(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_document jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.worker_ai_sessions
  WHERE conversation_id=p_conversation_id AND account_id=auth.uid())
 THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING errcode='42501'; END IF;
 v_document:=private.worker_ai_document(p_conversation_id);
 IF v_document IS NULL THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING errcode='42501'; END IF;
 RETURN v_document;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_ai_service_mode_context_v1(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_session private.worker_ai_sessions; v_profile_id uuid;
 v_source text;
 v_saved_services jsonb:='[]';v_draft_services jsonb:='[]';v_unresolved jsonb:='[]';
 v_prior_draft jsonb:='[]';
 v_profile_status text;

BEGIN
 SELECT * INTO v_session FROM private.worker_ai_sessions
 WHERE account_id=p_account_id AND conversation_id=p_conversation_id;
 IF NOT FOUND OR v_session.base_hash IS DISTINCT FROM private.worker_ai_source_hash(p_account_id)
    OR jsonb_typeof(v_session.candidate->'skills') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'WORKER_AI_NOT_EDITABLE' USING errcode='55000'; END IF;
 v_profile_id:=v_session.profile_id;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
 END IF;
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
    AND p.profile_status IN ('ACTIVE','DRAFT')
    AND (SELECT count(*) FROM unnest(p.skills) saved_skill
      WHERE private.taxonomy_normalize_v1(saved_skill)=private.taxonomy_normalize_v1(skill))=1)
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=p_account_id AND s.receipt->>'profileId'=v_profile_id::text
   AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
   AND (v_profile_status='ACTIVE' OR (v_profile_status='DRAFT'
     AND s.receipt->>'profileStatus'='DRAFT'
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
   AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
   AND b.result->>'workerProfileId'=v_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=p_account_id
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'='COMMITTED_V2'
   AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2'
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
   -- Saved authority is the signed V2 canonical ID and frozen path.
   AND c.node_kind='SERVICE'
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') item
    JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) path
      ON path.depth=0 AND path.category_id=c.id AND path.mode_supported
    WHERE item->>'service'=n.service AND item->>'mode'=m.execution_scope
      AND item->>'categoryId'=c.id::text AND item->'handoff' IS NOT DISTINCT FROM m.handoff
      AND (item->>'pathFingerprint'=path.path_fingerprint OR item->'scopeWitness' @> jsonb_build_array(
        jsonb_build_object('categoryId',c.id,'pathFingerprint',path.path_fingerprint))))

 ) SELECT coalesce(jsonb_agg(DISTINCT (jsonb_build_object('service',service,'mode',mode,
   'categoryId',category_id)||CASE WHEN handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff)
     ELSE '{}'::jsonb END)),'[]'::jsonb) INTO v_saved_services FROM bound;


 -- Latest current-source hints are separate proposals. Even an exact category
 -- and mode here are not saved consent and must never replace the baseline.
 v_source:=encode(extensions.digest(convert_to(
   v_session.candidate::text||'|'||v_session.revision::text||'|'||v_session.base_hash,'UTF8'),'sha256'),'hex');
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
CREATE OR REPLACE FUNCTION private.taxonomy_review_candidate_projection_v2(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_source text;v_version bigint;v_fingerprint text;v_item jsonb;
 v_service text;v_mode text;v_plan jsonb;
 v_matches integer;
 v_plans jsonb:='[]'::jsonb;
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
   IF jsonb_array_length(p_services) NOT BETWEEN 1 AND 100 OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 200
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
   IF FOUND AND (v_hint.catalog_version>v_version
     OR v_hint.catalog_resolution->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
     OR v_hint.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
     OR jsonb_typeof(v_hint.proposals) IS DISTINCT FROM 'array')
   THEN RETURN v_pending; END IF;
   -- 09.12.2026: a later, unrelated catalog change does not retire a classification.
   -- The batch keeps the version its plans were made for; each referenced ID,
   -- parent and mode is checked against the current catalog below and again at commit.
   IF FOUND THEN
     v_version:=v_hint.catalog_version;
     v_fingerprint:=v_hint.catalog_resolution->>'catalogFingerprint';
   END IF;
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
     IF (CASE WHEN v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') THEN NOT EXISTS(
          SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'categoryId'
           AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
           AND (v_plan->>'action'='EXTEND_MODE' OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
             WHERE m.category_id=c.id AND m.execution_scope=v_mode)))
        ELSE NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'parentId'
           AND c.state='ESTABLISHED')
          OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan->'path') part, private.work_taxonomy_categories c
           WHERE c.canonical_key=private.taxonomy_normalize_v1(part->>'label')) END)
     THEN RETURN v_pending; END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   END LOOP;
   -- Do not drop a mode from a fresh, completed proposal set.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE NOT p_service_modes @> jsonb_build_array(jsonb_build_object('service',x->'service','mode',x->'mode')))
      OR pg_column_size(v_plans)>262144 THEN RETURN v_pending; END IF;
   RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,'reviewedServiceModes',p_service_modes,
    'visibleServices',p_service_modes,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
 END IF;
 RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_source text;v_hints jsonb;v_modes jsonb:='[]'::jsonb;v_item jsonb;v_projection jsonb;
 v_context jsonb;v_initial jsonb;v_capture jsonb;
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
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
 END IF;
 -- Unresolved CLARIFY is not consent to Save.
 if s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- The signed V2 profile has one bounded active-fact shape. Older drafts
 -- require a fresh open/review rather than carrying retired fields forward.
 if jsonb_typeof(s.candidate) is distinct from 'object'
   or s.candidate-array['displayName','bio','skills','workAreas','location']<>'{}'::jsonb
   or not(s.candidate ?& array['displayName','bio','skills','workAreas','location'])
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
 select h.proposals into v_hints from private.work_taxonomy_gemini_turn_hints_v1 h
  where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
   and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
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
   end if;
 end loop;
 select coalesce(jsonb_agg(m.value ORDER BY skill.ord,m.value->>'mode'),'[]'::jsonb) into v_modes
 from jsonb_array_elements(v_modes) m(value) join jsonb_array_elements(s.candidate->'skills') with ordinality skill(value,ord)
   on skill.value=to_jsonb(m.value->>'service');
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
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
 if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',(select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
 doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')) IS NOT TRUE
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
 if doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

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
 v_initial jsonb;v_capture jsonb;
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
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
 END IF;
 -- Unresolved CLARIFY is not consent to Save.
 if s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- The signed V2 profile has one bounded active-fact shape. Older drafts
 -- require a fresh open/review rather than carrying retired fields forward.
 if jsonb_typeof(s.candidate) is distinct from 'object'
   or s.candidate-array['displayName','bio','skills','workAreas','location']<>'{}'::jsonb
   or not(s.candidate ?& array['displayName','bio','skills','workAreas','location'])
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
 OR jsonb_array_length(p_selected_modes) NOT BETWEEN 1 AND 200
 OR pg_column_size(p_selected_modes)>65536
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
 if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',(select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
 doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')) IS NOT TRUE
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
 if doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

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
  v_capture jsonb;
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


  IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories
    WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
  END IF;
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
    IF v_review.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
      RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409';
    END IF;
      -- The original owned session, digest, revision and expiry checks above
      -- remain mandatory. No city exception from raw model output.
      IF jsonb_typeof(v_review.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope#>'{profile,skills}') IS DISTINCT FROM 'array'
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      IF jsonb_array_length(v_review.envelope->'reviewedServiceModes') NOT BETWEEN 1 AND 200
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
 v_application public.marketplace_responses; v_task public.needs; v_capture jsonb; v_source jsonb;
 v_initial_profile jsonb; v_existing_slots jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 if r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' then
  raise exception 'WORKER_AI_STALE' using errcode='PT409';
 end if;
 v_source:=r.envelope->'applicationServiceSource';
 IF r.envelope?'applicationServiceSource' THEN
   IF jsonb_typeof(v_source) IS DISTINCT FROM 'object'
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
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'='BOUND_WORKER_SERVICES_V2')
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF v_source IS NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements(
   CASE WHEN jsonb_typeof(r.envelope->'classificationCandidates')='array'
     THEN r.envelope->'classificationCandidates' ELSE '[]'::jsonb END) plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409';
 END IF;
 IF v_source IS NOT NULL THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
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
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb
  or s.safety is distinct from 'ALLOW'
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING ERRCODE='55000'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 100
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- A global catalog version increase is not staleness by itself. The capture
 -- validator below checks the bound version and every referenced live ID,
 -- parent and mode under this same catalog lock.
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
 -- A signed pre-cutover envelope must not silently carry retired profile facts.
 if jsonb_typeof(value) is distinct from 'object'
  or value-array['displayName','bio','skills','workAreas','location']<>'{}'::jsonb
  or not(value ?& array['displayName','bio','skills','workAreas','location'])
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
 v_batch:=private.taxonomy_commit_signed_capture_v2(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id);
 IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED_V2'
 THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM 'BOUND_WORKER_SERVICES_V2'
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
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;
-- Active application-origin V2 review uses the same reduced signed profile.
CREATE OR REPLACE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 aid uuid:=auth.uid(); app public.marketplace_responses; task public.needs;
 profile public.app_profiles; ses private.worker_ai_sessions; rev private.worker_ai_reviews;
 saved private.worker_ai_saves; cat private.work_taxonomy_categories;
 cid uuid; scope text; selected_scope text; allowed text[]; chosen text[]; prior_modes text[];
 snapshot jsonb; source jsonb; result jsonb; target jsonb; targets jsonb; initial jsonb;
 slots jsonb; item jsonb; plans jsonb:='[]'; modes jsonb:='[]'; doc jsonb;
 catalog jsonb; version bigint; fingerprint text; capacity text; capacity_revision integer;
 handoff jsonb; v_readback_state text;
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
    AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
      AND r.envelope#>>'{applicationServiceSource,applicationId}'=app.id::text
      AND r.envelope#>'{applicationServiceSource,applicationVersion}'=to_jsonb(app.current_version)
      AND r.envelope#>>'{applicationServiceSource,needId}'=task.id::text
   ORDER BY EXISTS(SELECT 1 FROM private.worker_ai_saves s WHERE s.account_id=aid AND s.review_id=r.id) DESC,
    r.created_at DESC,r.id DESC LIMIT 1;
  IF FOUND THEN
   source:=rev.envelope->'applicationServiceSource';
   SELECT coalesce(jsonb_agg(p ORDER BY p->>'mode'),'[]'::jsonb) INTO targets
   FROM jsonb_array_elements(rev.envelope->'classificationCandidates') p
   WHERE p->>'categoryId'=source->>'categoryId' AND p->>'service'=source->>'service'
      AND (source->'selectedModes') ? (p->>'mode');
   prior_modes:=ARRAY(SELECT p->>'mode' FROM jsonb_array_elements(targets) p);
   target:=targets->0;
   IF cardinality(prior_modes) NOT BETWEEN 1 AND 2 OR cardinality(prior_modes)<>(SELECT count(DISTINCT m) FROM unnest(prior_modes) m)
    OR source->'selectedModes' IS DISTINCT FROM to_jsonb(prior_modes)
    OR rev.envelope->>'profileId' IS DISTINCT FROM profile.id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO saved FROM private.worker_ai_saves WHERE account_id=aid AND review_id=rev.id;
   IF FOUND THEN
    IF p_prepare AND (chosen IS DISTINCT FROM prior_modes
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
        AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
          AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
          AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') i
           JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) w ON w.depth=0 AND w.category_id=c.id AND w.mode_supported
           WHERE i->>'categoryId'=c.id::text AND i->>'service'=selected->>'service' AND i->>'mode'=m.execution_scope
            AND i->'handoff' IS NOT DISTINCT FROM m.handoff AND (i->>'pathFingerprint'=w.path_fingerprint OR i->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',c.id,'pathFingerprint',w.path_fingerprint))))
      )) THEN v_readback_state:='CONFIRMED'; END IF;
    RETURN result||jsonb_build_object('state',v_readback_state,'service',target->>'service','mode',target->>'mode','categoryId',target->>'categoryId',
     'handoff',target->'handoff','review',rev.envelope,'selectedModes',to_jsonb(prior_modes));
   END IF;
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
 IF jsonb_array_length(doc->'skills')>100 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_LIMIT' USING ERRCODE='22023'; END IF;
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
  'workAreaPolicy','SIGNED_WORK_AREAS_V1','applicationServiceSource',source);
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
-- Read-only live dependency preflight after the replacement definitions.
-- pg_proc catches PL/pgSQL body references that pg_depend may not record;
-- RESTRICT catches catalog dependencies from views, rules and SQL routines.
DO $retirement_preflight$ BEGIN
  IF to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NULL THEN
    RAISE EXCEPTION 'WORKER_REMOTE_REVIEW_HELPER_MISSING';
  END IF;
  IF EXISTS(SELECT 1 FROM pg_proc p
    WHERE p.oid <> 'private.worker_remote_review_ready_v1(jsonb)'::regprocedure
      AND p.prosrc ILIKE '%worker_remote_review_ready_v1%') THEN
    RAISE EXCEPTION 'WORKER_REMOTE_REVIEW_HELPER_STILL_REFERENCED';
  END IF;
END $retirement_preflight$;
DROP FUNCTION private.worker_remote_review_ready_v1(jsonb) RESTRICT;

DO $worker_integrated_postflight$
DECLARE expected record;
BEGIN
  IF to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NOT NULL THEN
    RAISE EXCEPTION 'WORKER_V2_INTEGRATED_POSTIMAGE_MISMATCH: retired helper state';
  END IF;
  FOR expected IN SELECT * FROM (VALUES
    ('private.data_export_worker_candidate_v5(jsonb)','01ce86010f5c31e1ab1e0c7f9825b1fd','{postgres=X/postgres}'),
    ('private.worker_ai_source(uuid)','fd9b2f0e982016647251848740ba6b86','{postgres=X/postgres}'),
    ('private.worker_ai_initial(uuid)','70dc67f07c511a5f6a50395424ff8fbf','{postgres=X/postgres}'),
    ('private.worker_ai_document(uuid)','90f72b2b26ccb70ff6948770a68e12bc','{postgres=X/postgres}'),
    ('public.rpc_read_worker_ai_taxonomy(uuid)','d665178dc995c2bcf4ac190c8736e47e','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
    ('private.worker_ai_service_mode_context_v1(uuid,uuid)','1d961cb45abd5ca9e2f16746deec8996','{postgres=X/postgres}'),
    ('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)','94fbf49647c826f70c26f5991d47e255','{postgres=X/postgres}'),
    ('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)','10376e73f6d2701df821f38deddc7b9e','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
    ('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)','460e12a3514f75d0c28bf49c1da66cab','{postgres=X/postgres,service_role=X/postgres}'),
    ('private.complete_worker_profile_v1(uuid,uuid,text)','82e7dcdfc1a132240aa69b83379b3c7b','{postgres=X/postgres}'),
    ('public.rpc_save_worker_ai_review(uuid,text,uuid)','22207ca7c6a27c9d46c1a166acc45a90','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'),
    ('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)','367686db733e13cba69a6e7245da8be3','{postgres=X/postgres,authenticated=X/postgres}')
  ) AS rows(signature,definition_md5,acl) LOOP
    IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(expected.signature)
      AND md5(pg_get_functiondef(p.oid))=expected.definition_md5
      AND p.proowner='postgres'::regrole AND p.proacl::text=expected.acl) THEN
      RAISE EXCEPTION 'WORKER_V2_INTEGRATED_POSTIMAGE_MISMATCH: %', expected.signature;
    END IF;
  END LOOP;
END $worker_integrated_postflight$;
COMMIT;
