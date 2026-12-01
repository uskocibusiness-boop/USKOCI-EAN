-- PREPARED, NOT QUALIFIED OR APPLIED. DEV leqcwgzvjsxugfgzdmth only.
-- Run complete operation atomically in one transaction, after full qualification and coordinated Edge rollout.
-- No legal/export/closure activation or user-data reset.
BEGIN;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';
DO $capacity_release_preflight$
BEGIN
 IF EXISTS(SELECT 1 FROM (VALUES ('public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)','13ca82b747c934706ca230b837ee87ab','{postgres=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_patch_worker_ai(uuid,integer,jsonb)','6d9a43f4de9a5510688cd3abfcd9611e','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)','77d1f1620b0eebf3c4d8511a081bc656','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)','19be5fcc361ad0b4f79872ac8cd4166d','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_read_worker_ai_context_service(uuid,uuid)','584ca4ae2d02e33823d9d75a92c14649','{postgres=X/postgres,service_role=X/postgres}','postgres',true,'s'),
('public.rpc_complete_worker_profile(uuid)','972b73c283ec7036257ac301ff04597a','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_declare_my_provider_capacity_v1(text,integer,uuid)','07bc3e1afd6359e38c74219e82ca124f','{postgres=X/postgres,authenticated=X/postgres}','postgres',true,'v'),
('public.rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid)','65e290cfd0eb50c777c42191797276c1','{postgres=X/postgres,authenticated=X/postgres}','postgres',true,'v'),
('public.rpc_prepare_worker_ai_review(uuid,integer,boolean)','b521d11f93593472a29dc033e13e0d15','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_save_worker_ai_review(uuid,text,uuid)','ad4940745638fb0e3b2204763595974f','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_save_worker_availability(text,jsonb)','e35340586e6e7ea41f4d8b98a000f36f','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_save_worker_capacity(text,jsonb)','54736d1ab234507e137066e6553ce334','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_save_worker_location(text,jsonb,boolean)','fce3b8b96bbf2e0f35bd4dc9f5c8d6dc','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_set_worker_execution_modes(uuid,text[])','e4b1896c45aeed5c76ce98eac749fa43','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)','2144b976268327b361b955b267583a48','{postgres=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_get_worker_execution_modes(uuid)','0542f05ac69faa91e1c35c41be76bbe0','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'s'),
('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)','f7e9160f6467549680dfc7633315c41c','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'s'),
('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)','b1a5edcba87bb880b998bca681344274','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','postgres',true,'v'),
('public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','156107382ec4aea5fda5348a6fc86f2d','{postgres=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)','5166aa0e568cb7010ffd522f71c9aafb','{postgres=X/postgres,authenticated=X/postgres}','postgres',true,'v'),
('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','8d4acf1776eee37bd396001e1f1f6654','{postgres=X/postgres}','postgres',true,'s'),
('private.provider_service_capacity_snapshot_v1(uuid,uuid)','d8316161abe5a57663ac66400dfe4f01','{postgres=X/postgres}','postgres',false,'s'),
('public.rpc_list_my_service_capacity_v1()','10c1287116e68487bbeb16ccae625a79','{postgres=X/postgres,authenticated=X/postgres}','postgres',true,'v'),
('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)','b427a00c3f10b651954e865fc3b62316','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('public.rpc_select_response(uuid,integer,uuid,integer,text,text)','44ae50092bad09e66438afec2715c1db','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'v'),
('private.data_export_dataset_catalog()','c4d5c8d5e240447b500f3ddb3fcd1648','{postgres=X/postgres}','postgres',true,'i'),
('private.data_export_policy_binding()','58fa14627a29c699129a6701bc20e4dd','{postgres=X/postgres}','postgres',true,'s'),
('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)','39d3494b7851e96366102e6ab75c80de','{postgres=X/postgres}','postgres',true,'s'),
('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)','e4c37cb681951329f6c91028074fc93c','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'s'),
('public.rpc_list_need_candidates(uuid)','61040ecff99c332b462949b8622e9c1f','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres',true,'s')) v(signature,digest,acl,owner,definer,volatility) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v.signature) WHERE md5(p.prosrc) IS DISTINCT FROM v.digest OR p.proacl::text IS DISTINCT FROM v.acl OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v.owner OR p.prosecdef IS DISTINCT FROM v.definer OR p.provolatile::text IS DISTINCT FROM v.volatility) THEN RAISE EXCEPTION 'CAPACITY_RELEASE_PREIMAGE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('private.worker_provider_capacity_bind_review_v1()'),('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'),('private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)'),('private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)'),('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'),('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)'),('public.rpc_get_worker_execution_modes(uuid,boolean)'),('private.application_capacity_declare_v1(uuid,uuid,text)'),('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)'),('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)'),('public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)'),('private.stale_response_capacity_v1(uuid,uuid,integer,uuid)'),('public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)'),('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)'),('private.data_export_worker_provider_capacities_v1(jsonb)')) v(signature) WHERE to_regprocedure(v.signature) IS NOT NULL) THEN RAISE EXCEPTION 'CAPACITY_RELEASE_NEW_FUNCTION_ALREADY_PRESENT'; END IF;
 IF EXISTS(SELECT 1 FROM information_schema.columns WHERE (table_schema,table_name,column_name) IN (('private','worker_ai_sessions','provider_capacity_draft'),('private','provider_capacity_declarations_v1','declaration_scope'))) THEN RAISE EXCEPTION 'CAPACITY_RELEASE_COLUMN_ALREADY_PRESENT'; END IF;
 IF EXISTS(SELECT 1 FROM private.provider_capacity_declarations_v1) OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE state='PROCESSING') OR EXISTS(SELECT 1 FROM private.worker_ai_reviews r JOIN public.ai_conversations c ON c.id=r.conversation_id WHERE c.status='OPEN' AND r.expires_at>now()) THEN RAISE EXCEPTION 'CAPACITY_RELEASE_ACTIVE_WORK_OR_DECLARATIONS'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR (SELECT sha256 FROM private.closure_source_v5 WHERE singleton) IS NOT DISTINCT FROM private.closure_source_digest_v5() OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS NOT DISTINCT FROM private.closure_erasure_program_digest_v5() THEN RAISE EXCEPTION 'CAPACITY_RELEASE_PRIVACY_GATE_OPEN'; END IF;
 IF (SELECT md5(coalesce(string_agg(n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||'):'||md5(p.prosrc)||':'||coalesce(p.proacl::text,''),E'\n' ORDER BY n.nspname,p.proname,pg_get_function_identity_arguments(p.oid)),'')) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('public','private') AND p.prokind='f' AND p.proname ~* '(matching|match_|discovery|discover|dispatch|push|search_need|need_search)' AND p.oid NOT IN (SELECT to_regprocedure(v.signature) FROM (VALUES ('public.rpc_read_worker_ai_context_service(uuid,uuid)'),('public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)'),('public.rpc_patch_worker_ai(uuid,integer,jsonb)'),('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'),('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'),('public.rpc_save_worker_ai_review(uuid,text,uuid)'),('public.rpc_prepare_worker_ai_review(uuid,integer,boolean)'),('public.rpc_complete_worker_profile(uuid)'),('public.rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid)'),('public.rpc_declare_my_provider_capacity_v1(text,integer,uuid)'),('public.rpc_save_worker_location(text,jsonb,boolean)'),('public.rpc_save_worker_capacity(text,jsonb)'),('public.rpc_save_worker_availability(text,jsonb)'),('public.rpc_set_worker_execution_modes(uuid,text[])'),('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'),('public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)'),('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)'),('public.rpc_get_worker_execution_modes(uuid)'),('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)'),('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)'),('private.provider_service_capacity_snapshot_v1(uuid,uuid)'),('public.rpc_list_my_service_capacity_v1()'),('public.rpc_select_response(uuid,integer,uuid,integer,text,text)'),('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)'),('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'),('private.data_export_dataset_catalog()'),('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)'),('private.data_export_policy_binding()'),('public.rpc_list_need_candidates(uuid)'),('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)')) v(signature))) IS DISTINCT FROM 'a041e2ebbca447acc4ed393c1c67d036' THEN RAISE EXCEPTION 'CAPACITY_RELEASE_MATCHING_DRIFT'; END IF;
END $capacity_release_preflight$;

-- SOURCE ONLY. Do not apply independently of the signed-review writer,
-- privacy admission, matching/application gates, and reviewed rollout.
-- Extend the existing canonical taxonomy binding transaction. No new ledger,
-- public endpoint, or independent declaration write is introduced here.
ALTER TABLE private.provider_capacity_declarations_v1
 ADD COLUMN declaration_scope text NOT NULL DEFAULT 'PROFILE'
 CHECK (declaration_scope IN ('PROFILE','APPLICATION'));

CREATE FUNCTION private.worker_provider_capacity_bind_review_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog' AS $$
DECLARE
 r private.worker_ai_reviews%ROWTYPE;
 s private.worker_ai_saves%ROWTYPE;
 b private.work_taxonomy_review_batches_v1%ROWTYPE;
 d private.provider_capacity_declarations_v1%ROWTYPE;
 v_rows jsonb; v_skills jsonb; v_item jsonb; v_service text;
 v_category uuid; v_ids uuid[] := ARRAY[]::uuid[];
 v_labels text[] := ARRAY[]::text[];
 v_expected integer; v_latest integer; v_next integer;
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
 IF NOT FOUND OR b.result->>'status' IS DISTINCT FROM 'COMMITTED'
 OR b.review_digest IS DISTINCT FROM r.envelope->>'displayedContentDigest'
 OR b.plans IS DISTINCT FROM r.envelope->'classificationCandidates'
 OR b.catalog_version IS DISTINCT FROM NEW.catalog_version
 OR NEW.result->>'status' IS DISTINCT FROM 'BOUND_WORKER_SERVICES'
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
END $$;
REVOKE ALL ON FUNCTION private.worker_provider_capacity_bind_review_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER worker_provider_capacity_bind_review_v1
BEFORE INSERT ON private.work_taxonomy_worker_bindings_v1
FOR EACH ROW EXECUTE FUNCTION private.worker_provider_capacity_bind_review_v1();


-- SOURCE CANDIDATE ONLY. Not a DEV migration; requires full privacy, closure,
-- compatibility, binding and marketplace gate verification before promotion.
-- Preflight: exact currently observed public worker functions, no blind rewrite.
DO $preflight$ BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_worker_ai_context_service(uuid,uuid)')) IS DISTINCT FROM '584ca4ae2d02e33823d9d75a92c14649' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: rpc_read_worker_ai_context_service(uuid,uuid)'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)')) IS DISTINCT FROM '13ca82b747c934706ca230b837ee87ab' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_patch_worker_ai(uuid,integer,jsonb)')) IS DISTINCT FROM '6d9a43f4de9a5510688cd3abfcd9611e' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: rpc_patch_worker_ai(uuid,integer,jsonb)'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)')) IS DISTINCT FROM '19be5fcc361ad0b4f79872ac8cd4166d' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)')) IS DISTINCT FROM '77d1f1620b0eebf3c4d8511a081bc656' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid,text,uuid)')) IS DISTINCT FROM 'ad4940745638fb0e3b2204763595974f' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: rpc_save_worker_ai_review(uuid,text,uuid)'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review(uuid,integer,boolean)')) IS DISTINCT FROM 'b521d11f93593472a29dc033e13e0d15' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: legacy review'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_worker_profile(uuid)')) IS DISTINCT FROM '972b73c283ec7036257ac301ff04597a' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: legacy activation'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid)')) IS DISTINCT FROM '65e290cfd0eb50c777c42191797276c1' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: direct service capacity'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_declare_my_provider_capacity_v1(text,integer,uuid)')) IS DISTINCT FROM '07bc3e1afd6359e38c74219e82ca124f' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: direct global capacity'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_location(text,jsonb,boolean)')) IS DISTINCT FROM 'fce3b8b96bbf2e0f35bd4dc9f5c8d6dc' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: direct location'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_capacity(text,jsonb)')) IS DISTINCT FROM '54736d1ab234507e137066e6553ce334' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: direct team capacity'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_availability(text,jsonb)')) IS DISTINCT FROM 'e35340586e6e7ea41f4d8b98a000f36f' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: direct availability'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_set_worker_execution_modes(uuid,text[])')) IS DISTINCT FROM 'e4b1896c45aeed5c76ce98eac749fa43' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: direct modes'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)')) IS DISTINCT FROM '2144b976268327b361b955b267583a48' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: reviewed batch'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)')) IS DISTINCT FROM '156107382ec4aea5fda5348a6fc86f2d' THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: reviewed binder'; END IF;
END $preflight$;
-- Reuse the existing binder body, with an internal owner-bound entry point.
-- No new classification, no service-role claim impersonation, no AI call.
-- The old service-role endpoint becomes a wrapper over the SAME implementation.
DO $reuse_binder$
DECLARE d text; original text;
BEGIN
 SELECT pg_get_functiondef('public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)'::regprocedure) INTO original;
 d:=replace(original,'public.rpc_taxonomy_bind_reviewed_worker_service(','private.worker_bind_confirmed_review_v1(');
 d:=replace(d,
  $old$IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN$old$,
  $new$IF coalesce(auth.jwt()->>'role','')<>'service_role' AND auth.uid() IS DISTINCT FROM p_owner_account_id THEN$new$);
 d:=replace(d,
  $old$OR v_save.receipt->>'profileStatus'<>'ACTIVE'$old$,
  $new$OR coalesce(v_save.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
   OR (v_save.receipt->>'profileStatus'='DRAFT' AND v_review.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1')$new$);
 d:=replace(d,
  $old$IF NOT FOUND OR v_profile.profile_status<>'ACTIVE'$old$,
  $new$IF NOT FOUND OR v_profile.profile_status IS DISTINCT FROM v_save.receipt->>'profileStatus'$new$);
 IF d=original OR position('private.worker_bind_confirmed_review_v1(' in d)=0
 OR position('auth.uid() IS DISTINCT FROM p_owner_account_id' in d)=0
 OR position('v_profile.profile_status IS DISTINCT FROM v_save.receipt' in d)=0
 OR position('SIGNED_PROVIDER_CAPACITY_V1' in d)=0
 THEN RAISE EXCEPTION 'WORKER_BINDER_REUSE_ANCHOR_DRIFT'; END IF;
 EXECUTE d;
END $reuse_binder$;
REVOKE ALL ON FUNCTION private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_reviewed_worker_service(p_owner_account_id uuid,p_request_key uuid,p_source_review_id uuid,p_profile_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $worker_bind_wrapper$
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN RAISE EXCEPTION 'WORKER_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 RETURN private.worker_bind_confirmed_review_v1(p_owner_account_id,p_request_key,p_source_review_id,p_profile_id);
END $worker_bind_wrapper$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid) TO service_role;
ALTER TABLE private.worker_ai_sessions ADD COLUMN provider_capacity_draft jsonb NOT NULL DEFAULT '[]'::jsonb
 CHECK (jsonb_typeof(provider_capacity_draft)='array' AND jsonb_array_length(provider_capacity_draft)<=12);
-- Only the existing owned Worker session stores proposed facts. Quotes remain
-- in the existing conversation, not in a second declaration/evidence ledger.
CREATE FUNCTION private.worker_provider_capacity_context_v1(a uuid,c uuid,modes jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog' AS $$
DECLARE s private.worker_ai_sessions; name text; cat uuid; saved boolean; prior jsonb;
 latest private.provider_capacity_declarations_v1; rev integer; capacity text; rows jsonb:='[]';
BEGIN
 SELECT * INTO s FROM private.worker_ai_sessions WHERE account_id=a AND conversation_id=c;
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING ERRCODE='42501'; END IF;
 FOR name IN SELECT value FROM jsonb_array_elements_text(s.candidate->'skills') LOOP
  SELECT CASE WHEN count(DISTINCT x->>'categoryId')=1 THEN min(x->>'categoryId')::uuid ELSE NULL END INTO cat
   FROM jsonb_array_elements(coalesce(modes->'savedServices','[]')||coalesce(modes->'draftServices','[]')) x WHERE x->>'service'=name;
  SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(modes->'savedServices','[]')) x
   WHERE x->>'service'=name AND x->>'categoryId'=cat::text) INTO saved;
  SELECT * INTO latest FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND category_id=cat ORDER BY revision DESC LIMIT 1;
  rev:=coalesce(latest.revision,0);capacity:='UNKNOWN';
  SELECT value INTO prior FROM jsonb_array_elements(s.provider_capacity_draft) WHERE value->>'service'=name;
  IF prior IS NOT NULL THEN
   IF (prior->>'categoryId' IS NOT DISTINCT FROM cat::text OR (prior->'categoryId'='null'::jsonb AND rev=0))
    AND prior->'previousRevision'=to_jsonb(rev) AND prior->>'capacity' IN ('PRIVATE','BUSINESS')
   THEN capacity:=prior->>'capacity'; END IF;
  ELSIF saved THEN capacity:=coalesce(private.provider_service_capacity_snapshot_v1(a,cat)->>'capacity','UNKNOWN'); END IF;
  rows:=rows||jsonb_build_array(jsonb_build_object('service',name,'categoryId',cat,'capacity',capacity,'previousRevision',rev));
 END LOOP;
 RETURN jsonb_build_object('schemaVersion','WORKER_PROVIDER_CAPACITY_CONTEXT_V1','revision',s.revision,'services',rows);
END $$;
REVOKE ALL ON FUNCTION private.worker_provider_capacity_context_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.worker_provider_capacity_draft_next_v1(old_draft jsonb,skills jsonb,ctx jsonb,changes jsonb,body text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO 'pg_catalog' AS $$
DECLARE result jsonb; item jsonb; service text; seen text[]:=ARRAY[]::text[]; baseline jsonb;
BEGIN
 SELECT coalesce(jsonb_agg(value),'[]') INTO result FROM jsonb_array_elements(old_draft)
 WHERE skills ? (value->>'service');
 IF jsonb_typeof(changes) IS DISTINCT FROM 'array' OR jsonb_array_length(changes)>12
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROPOSAL_INVALID' USING ERRCODE='22023'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(changes) LOOP
  IF jsonb_typeof(item) IS DISTINCT FROM 'object'
   OR NOT (item ?& ARRAY['service','capacity','evidence','categoryId','previousRevision'])
   OR item-ARRAY['service','capacity','evidence','categoryId','previousRevision']<>'{}'::jsonb
   OR jsonb_typeof(item->'service') IS DISTINCT FROM 'string'
   OR coalesce(item->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
   OR jsonb_typeof(item->'evidence') IS DISTINCT FROM 'string'
   OR length(btrim(item->>'evidence')) NOT BETWEEN 1 AND 1000
   OR body IS NULL OR strpos(body,item->>'evidence')=0
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROPOSAL_INVALID' USING ERRCODE='22023'; END IF;
  service:=item->>'service';
  IF NOT (skills ? service) OR service=ANY(seen)
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROPOSAL_INVALID' USING ERRCODE='22023'; END IF;
  seen:=array_append(seen,service);
  SELECT value INTO baseline FROM jsonb_array_elements(ctx->'services') WHERE value->>'service'=service;
  IF item->'categoryId' IS DISTINCT FROM coalesce(baseline->'categoryId','null'::jsonb)
   OR item->'previousRevision' IS DISTINCT FROM coalesce(baseline->'previousRevision','0'::jsonb)
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
  SELECT coalesce(jsonb_agg(value),'[]') INTO result FROM jsonb_array_elements(result)
   WHERE value->>'service'<>service;
  result:=result||jsonb_build_array(item-'evidence');
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- Project the exact current signed taxonomy plan, then sign the declaration
-- in the same existing review digest. New categories have no invented UUID.
CREATE FUNCTION private.worker_provider_capacity_review_v1(a uuid,c uuid,doc jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog' AS $$
DECLARE ctx jsonb; name text; rows jsonb:='[]'; cap jsonb; cat text; rev integer;
 capacity text; missing jsonb:=coalesce(doc->'missingRequired','[]'::jsonb); n integer; existing_count integer; distinct_count integer; unresolved boolean:=false;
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
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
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
END $$;
REVOKE ALL ON FUNCTION private.worker_provider_capacity_review_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_context_service(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare doc jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if not exists(select 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id)
 then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 doc:=private.worker_ai_document(p_conversation_id);
 if doc is null or doc->>'status'<>'OPEN' or doc->>'safety' in ('BLOCK','REVIEW') or doc->'stale'='true'::jsonb then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Keep owned history intact. Only the exact USER message attached by a new
 -- claim and subsequently cancelled before dispatch is excluded from provider
 -- context. Legacy rows have no fabricated timestamp-based association.
 return jsonb_set(doc-array['review','saved'],'{messages}',coalesce((
  select jsonb_agg(m.value order by m.ordinality) from jsonb_array_elements(doc->'messages') with ordinality m(value,ordinality)
  where not exists(select 1 from private.worker_ai_turns t where t.account_id=p_account_id and t.conversation_id=p_conversation_id
   and t.cancelled_at is not null and t.user_message_id=(m.value->>'id')::uuid)), '[]'::jsonb)) || jsonb_build_object('serviceModeContext',
   private.worker_ai_service_mode_context_v1(p_account_id,p_conversation_id)) || jsonb_build_object('providerCapacityContext',private.worker_provider_capacity_context_v1(p_account_id,p_conversation_id,private.worker_ai_service_mode_context_v1(p_account_id,p_conversation_id)));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; hash text; next_candidate jsonb; v_context jsonb; v_body text; v_draft jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=p_account_id and purpose='PROFILE' for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or t.conversation_id is distinct from p_conversation_id or t.attempt_id is distinct from p_attempt_id then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 if t.cancelled_at is not null then return private.worker_ai_turn_document(t.turn_id);end if;
 hash:=encode(extensions.digest(p_output::text,'sha256'),'hex');
 if t.state='SUCCEEDED' then
  if t.completion_hash is distinct from hash then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  return private.worker_ai_turn_document(t.turn_id);
 end if;
 if t.state<>'PROCESSING' or not t.provider_dispatched or t.cancelled_at is not null or t.lease_expires_at<clock_timestamp() or t.source_revision<>s.revision
 then raise exception 'WORKER_AI_TURN_STALE' using errcode='PT409'; end if;
 v_context:=public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id);
 if jsonb_typeof(p_output) is distinct from 'object' or p_output-array['assistantMessage','safety','patch','providerCapacityChanges']<>'{}'::jsonb
  or not(p_output?&array['assistantMessage','safety','patch'])
  or jsonb_typeof(p_output->'assistantMessage') is distinct from 'string'
  or length(btrim(p_output->>'assistantMessage')) not between 1 and 1200
  or coalesce(p_output->>'safety','') not in ('ALLOW','CLARIFY','REVIEW','BLOCK')
 then raise exception 'WORKER_AI_OUTPUT_INVALID' using errcode='22023'; end if;
 next_candidate:=private.worker_ai_patch(s.candidate,p_output->'patch',s.profile_id,s.account_id,false);
 if p_output->>'safety' in ('BLOCK','REVIEW') then next_candidate:=s.candidate; end if;
 select body into v_body from public.ai_messages where id=t.user_message_id and account_id=p_account_id and conversation_id=p_conversation_id and role='USER';
 if p_output->>'safety' in ('ALLOW','CLARIFY') then
  v_draft:=private.worker_provider_capacity_draft_next_v1(s.provider_capacity_draft,next_candidate->'skills',v_context->'providerCapacityContext',coalesce(p_output->'providerCapacityChanges','[]'::jsonb),v_body);
 else v_draft:=s.provider_capacity_draft; end if;
 update private.worker_ai_sessions set candidate=next_candidate,provider_capacity_draft=v_draft,revision=revision+1,safety=p_output->>'safety' where conversation_id=p_conversation_id;
 insert into public.ai_messages(account_id,conversation_id,role,body,safety)
 values(p_account_id,p_conversation_id,'ASSISTANT',p_output->>'assistantMessage',p_output->>'safety');
 update private.worker_ai_turns set state='SUCCEEDED',completion_hash=hash where turn_id=t.turn_id;
 return private.worker_ai_turn_document(t.turn_id);
end $function$;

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
 next_candidate:=private.worker_ai_patch(s.candidate,p_patch,s.profile_id,s.account_id,true);
 if next_candidate<>s.candidate then update private.worker_ai_sessions set candidate=next_candidate,provider_capacity_draft=private.worker_provider_capacity_draft_next_v1(s.provider_capacity_draft,next_candidate->'skills','{"services":[]}'::jsonb,'[]'::jsonb,null),revision=revision+1 where conversation_id=p_conversation_id; end if;
 return private.worker_ai_document(p_conversation_id);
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
 if (s.candidate->'location')<> (private.worker_ai_initial(auth.uid())->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 if s.candidate->'tools' is distinct from private.worker_ai_initial(auth.uid())->'tools'
  or s.candidate->'vehicles' is distinct from private.worker_ai_initial(auth.uid())->'vehicles'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 perform private.normalize_worker_ai_availability(s.profile_id,s.account_id,s.candidate->'availability');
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
 if (s.candidate->'location')<> (private.worker_ai_initial(auth.uid())->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 if s.candidate->'tools' is distinct from private.worker_ai_initial(auth.uid())->'tools'
  or s.candidate->'vehicles' is distinct from private.worker_ai_initial(auth.uid())->'vehicles'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 perform private.normalize_worker_ai_availability(s.profile_id,s.account_id,s.candidate->'availability');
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
 perform public.rpc_save_worker_availability(private.worker_availability_document(p.id)->>'revision',value->'availability');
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

-- SOURCE ONLY: paired rollout after replacing all client call sites and proving
-- pending/outbox atomicity. Legacy review cannot issue a separate unsigned path.
CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review(p_conversation_id uuid,p_expected_revision integer,p_activate boolean DEFAULT false)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $$ SELECT public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate) $$;
REVOKE EXECUTE ON FUNCTION public.rpc_complete_worker_profile(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE EXECUTE ON FUNCTION public.rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE EXECUTE ON FUNCTION public.rpc_declare_my_provider_capacity_v1(text,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE EXECUTE ON FUNCTION public.rpc_set_worker_execution_modes(uuid,text[]) FROM PUBLIC,anon,authenticated,service_role;
-- Keep the existing owner RLS for requesters. The authenticated API may no
-- longer create or directly edit WORKER rows. The owned SECURITY DEFINER
-- signed Save retains its existing validated access; service maintenance is
-- not granted any new permissions. No matching functions are modified.
CREATE POLICY worker_signed_save_insert_only_v1 ON public.app_profiles
 AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (kind <> 'WORKER');
CREATE POLICY worker_signed_save_update_only_v1 ON public.app_profiles
 AS RESTRICTIVE FOR UPDATE TO authenticated USING (kind <> 'WORKER') WITH CHECK (kind <> 'WORKER');
REVOKE EXECUTE ON FUNCTION public.rpc_save_worker_location(text,jsonb,boolean) FROM PUBLIC,anon,authenticated;
REVOKE EXECUTE ON FUNCTION public.rpc_save_worker_capacity(text,jsonb) FROM PUBLIC,anon,authenticated;
REVOKE EXECUTE ON FUNCTION public.rpc_save_worker_availability(text,jsonb) FROM PUBLIC,anon,authenticated;
REVOKE EXECUTE ON FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb) FROM PUBLIC,anon,authenticated;
-- Replace the legacy application shortcut with the receipt-bound signed path.
DO $retire_app_service$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)')) IS DISTINCT FROM '5166aa0e568cb7010ffd522f71c9aafb'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PREIMAGE_DRIFT: application service shortcut'; END IF;
END $retire_app_service$;
-- Paired exception approved by owner: explicit opt-in from a confirmed
-- application, reusing its exact category, mode and declaration. No Gemini.
-- Retire the unversioned endpoint; no silent fallback.
REVOKE ALL ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  aid uuid := auth.uid();
  application public.marketplace_responses;
  task public.needs;
  profile public.app_profiles;
  session private.worker_ai_sessions;
  review private.worker_ai_reviews;
  saved private.worker_ai_saves;
  category private.work_taxonomy_categories;
  initial jsonb; context jsonb; services jsonb; plans jsonb := '[]'; modes jsonb := '[]';
  item jsonb; target jsonb; handoff jsonb; doc jsonb; result jsonb;
  v_service text; scope text; marker text; state text;
  version bigint; fingerprint text; cid uuid; existing_service text; count_ids integer;
BEGIN
  IF aid IS NULL OR aid IS DISTINCT FROM p_expected_user_id THEN
    RAISE EXCEPTION 'AUTH_ACCOUNT_CHANGED' USING errcode='42501';
  END IF;
  PERFORM private.closure_assert_open(aid);
  IF p_application_id IS NULL OR p_worker_profile_id IS NULL OR p_prepare IS NULL
    OR p_expected_application_version IS NULL OR p_expected_application_version<1 THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING errcode='22023';
  END IF;
  SELECT * INTO application FROM public.marketplace_responses
    WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING errcode='42501'; END IF;
  IF application.current_version IS DISTINCT FROM p_expected_application_version THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
  SELECT * INTO task FROM public.needs WHERE id=application.need_id;
  IF NOT FOUND OR private.accounts_same_world(task.requester_account_id,aid) IS NOT TRUE THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING errcode='42501';
  END IF;
  SELECT * INTO profile FROM public.app_profiles
    WHERE id=p_worker_profile_id AND account_id=aid AND kind='WORKER';
  IF NOT FOUND OR profile.profile_status<>'ACTIVE' THEN
    RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING errcode='42501';
  END IF;
  result:=jsonb_build_object('accountId',aid,'applicationId',application.id,
    'needId',application.need_id,'profileId',profile.id,'applicationVersion',p_expected_application_version);
  marker:='APPLICATION_SERVICE:'||application.id::text||':'||p_expected_application_version::text;

  -- The owned response ID is a stable prepare identity, also after remount/lost ACK.
  -- Ordinary worker intake may already have an open draft. Never merge into it.
  SELECT * INTO session FROM private.worker_ai_sessions
    WHERE account_id=aid AND open_request_id=application.id;
  IF FOUND THEN
    SELECT r.* INTO review FROM private.worker_ai_reviews r
      WHERE r.account_id=aid AND r.conversation_id=session.conversation_id
      ORDER BY EXISTS(SELECT 1 FROM private.worker_ai_saves s
        WHERE s.review_id=r.id AND s.account_id=aid) DESC,
        r.created_at DESC,r.id DESC LIMIT 1;
    IF FOUND THEN
      SELECT value INTO target FROM jsonb_array_elements(review.envelope->'classificationCandidates')
        WHERE value->>'reason'=marker;
      IF target IS NULL THEN
        RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409';
      END IF;
      SELECT * INTO saved FROM private.worker_ai_saves WHERE account_id=aid AND review_id=review.id;
      IF FOUND THEN
        -- Save is not yet a capability. Only its current exact binder/mode is confirmation.
        state:=CASE WHEN EXISTS(
          SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
          JOIN private.work_taxonomy_worker_capabilities cap
            ON cap.worker_account_id=m.worker_account_id AND cap.category_id=m.category_id
          JOIN private.work_taxonomy_worker_bindings_v1 b
            ON b.owner_account_id=m.worker_account_id AND b.source_review_id=m.source_review_id
            AND b.request_key=m.source_request_key AND b.profile_id=profile.id
          JOIN private.work_taxonomy_categories c ON c.id=m.category_id
          JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
          WHERE m.worker_account_id=aid AND m.category_id=(target->>'categoryId')::uuid
            AND m.execution_scope=target->>'mode' AND m.active AND NOT cap.excluded
            AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at
            AND cap.updated_at<=m.confirmed_at AND b.bound_at=m.confirmed_at
            AND m.source_review_id=review.id AND m.source_request_key=saved.client_request_id
            AND b.result->>'status'='BOUND_WORKER_SERVICES'
            AND c.state='ESTABLISHED' AND c.label=target->>'categoryLabel'
            AND to_jsonb(c.parent_id) IS NOT DISTINCT FROM nullif(target->'categoryParentId','null'::jsonb)
            AND private.taxonomy_category_path_valid_v1(c.id)
            AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
            AND m.handoff IS NOT DISTINCT FROM target->'handoff'
            AND target->>'service'=ANY(profile.skills)
            AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
              WHERE choice.worker_profile_id=profile.id AND choice.worker_account_id=aid
                AND m.execution_scope=ANY(choice.modes) AND choice.confirmed_at IS NOT NULL)
        ) THEN 'CONFIRMED' WHEN EXISTS(SELECT 1 FROM private.worker_ai_saves newer
          WHERE newer.account_id=aid AND newer.created_at>saved.created_at)
          THEN 'CHANGED' ELSE 'SAVED' END;
        RETURN result||jsonb_build_object('state',state,'service',target->>'service','mode',target->>'mode',
          'categoryId',target->>'categoryId','handoff',target->'handoff','review',review.envelope);
      END IF;
      IF review.revision<>session.revision OR review.base_hash<>private.worker_ai_source_hash(aid)
        OR review.envelope->'profile' IS DISTINCT FROM session.candidate
        OR NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=session.conversation_id AND status='OPEN')
      THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409'; END IF;
      -- One-click opt-in still refers to the task of this submitted application.
      -- Never reuse a prepared document for an application/task changed meanwhile.
      IF p_prepare AND (application.response_kind IS DISTINCT FROM 'OFFER'
        OR application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
        OR application.withdrawn_at IS NOT NULL OR application.submitted_at IS NULL
        OR application.submitted_against_need_revision IS DISTINCT FROM task.revision) THEN
        RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
      END IF;
      IF NOT p_prepare OR review.expires_at>clock_timestamp() THEN
        RETURN result||jsonb_build_object('state',CASE WHEN review.expires_at>clock_timestamp() THEN 'READY' ELSE 'EXPIRED' END,
          'service',target->>'service','mode',target->>'mode','categoryId',target->>'categoryId',
          'handoff',target->'handoff','review',review.envelope);
      END IF;
    END IF;
  END IF;

  IF application.response_kind IS DISTINCT FROM 'OFFER'
    OR application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    OR application.withdrawn_at IS NOT NULL OR application.submitted_at IS NULL
    OR application.submitted_against_need_revision IS DISTINCT FROM task.revision
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
  IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_need_snapshots n
    WHERE n.need_id=task.id AND n.need_revision=task.revision AND n.category_id=task.category_id
      AND n.reviewed_by_requester AND n.classification_state='CONFIRMED')
    OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
      WHERE b.need_id=task.id AND b.need_revision=task.revision AND b.category_id=task.category_id
        AND b.owner_account_id=task.requester_account_id) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
  END IF;
  scope:=CASE task.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
    WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
    WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' END;
  SELECT * INTO category FROM private.work_taxonomy_categories WHERE id=task.category_id;
  IF NOT FOUND OR category.state<>'ESTABLISHED' OR scope IS NULL
    OR NOT private.taxonomy_category_path_valid_v1(category.id)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.parent_id=category.id AND c.state='ESTABLISHED')
    OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=category.id AND m.execution_scope=scope)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;

  -- Existing service means no offer, even if the task has a different mode.
  -- The original area is preserved; adding a new area remains in JA MOGU.
  IF EXISTS(SELECT 1 FROM private.provider_service_categories_v1(aid) c WHERE c.category_id=task.category_id) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING errcode='22023';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM private.response_application_snapshots snap
    JOIN private.provider_capacity_declarations_v1 d ON d.account_id=aid AND d.category_id=task.category_id
      AND d.revision=snap.provider_capacity_revision AND d.capacity=snap.provider_capacity
    WHERE snap.response_id=application.id AND snap.response_version=application.current_version
      AND snap.worker_profile_id=profile.id AND snap.provider_capacity_category_id=task.category_id
      AND d.capacity IN ('PRIVATE','BUSINESS')
      AND d.revision=(SELECT max(latest.revision) FROM private.provider_capacity_declarations_v1 latest
        WHERE latest.account_id=aid AND latest.category_id=task.category_id)
  ) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409'; END IF;
  -- A passive receipt read only admits an eligible offer; never creates a draft.
  IF NOT p_prepare THEN RETURN result||jsonb_build_object('state','NONE'); END IF;

  -- Serialize creation/reuse with the existing open RPC. It locks Profile when
  -- creating a new session, so acquire Need/Response BEFORE calling it. If a
  -- session already exists, lock it and its conversation first, as Save does.
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-open:'||aid::text,0));
  SELECT * INTO session FROM private.worker_ai_sessions
    WHERE account_id=aid AND open_request_id=application.id FOR UPDATE;
  IF FOUND THEN
    PERFORM 1 FROM public.ai_conversations WHERE id=session.conversation_id
      AND account_id=aid AND status='OPEN' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409'; END IF;
  ELSIF EXISTS(SELECT 1 FROM private.worker_ai_sessions other
    JOIN public.ai_conversations conv ON conv.id=other.conversation_id
    WHERE other.account_id=aid AND conv.status='OPEN') THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_DRAFT_OPEN' USING errcode='PT409';
  END IF;
  SELECT * INTO task FROM public.needs WHERE id=application.need_id FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
  SELECT * INTO application FROM public.marketplace_responses
    WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id FOR SHARE;
  IF NOT FOUND OR application.need_id IS DISTINCT FROM task.id
    OR application.current_version IS DISTINCT FROM p_expected_application_version
    OR application.submitted_against_need_revision IS DISTINCT FROM task.revision
    OR application.response_kind IS DISTINCT FROM 'OFFER'
    OR application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    OR application.withdrawn_at IS NOT NULL OR application.submitted_at IS NULL
    OR task.category_id IS DISTINCT FROM category.id
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
  doc:=public.rpc_open_worker_ai(application.id);
  cid:=(doc->>'conversationId')::uuid;
  SELECT * INTO session FROM private.worker_ai_sessions WHERE conversation_id=cid AND account_id=aid FOR UPDATE;
  IF NOT FOUND OR session.open_request_id<>application.id OR session.profile_id<>profile.id THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_DRAFT_OPEN' USING errcode='PT409';
  END IF;
  PERFORM 1 FROM public.ai_conversations WHERE id=cid AND account_id=aid AND status='OPEN' FOR UPDATE;
  IF NOT FOUND OR session.safety<>'ALLOW'
    OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=cid)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409'; END IF;
  SELECT * INTO profile FROM public.app_profiles WHERE id=p_worker_profile_id AND account_id=aid FOR UPDATE;
  PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||aid::text,0));
  -- Recheck after locking the profile; a concurrent profile confirmation wins.
  IF EXISTS(SELECT 1 FROM private.provider_service_categories_v1(aid) c WHERE c.category_id=task.category_id) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING errcode='22023';
  END IF;
  initial:=private.worker_ai_initial(aid);
  IF profile.profile_status<>'ACTIVE' OR session.base_hash<>private.worker_ai_source_hash(aid)
    OR (session.candidate-'skills') IS DISTINCT FROM (initial-'skills') THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409';
  END IF;
  -- Another device may have completed prepare while rpc_open_worker_ai waited.
  -- Reuse that immutable review instead of creating a second confirmation.
  SELECT * INTO review FROM private.worker_ai_reviews r
    WHERE r.account_id=aid AND r.conversation_id=cid AND r.revision=session.revision
      AND r.base_hash=session.base_hash AND r.envelope->'profile'=session.candidate
      AND r.expires_at>clock_timestamp()
      AND EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') p WHERE p->>'reason'=marker)
    ORDER BY r.created_at DESC,r.id DESC LIMIT 1;
  IF FOUND THEN
    SELECT value INTO target FROM jsonb_array_elements(review.envelope->'classificationCandidates') WHERE value->>'reason'=marker;
    RETURN result||jsonb_build_object('state','READY','service',target->>'service','mode',target->>'mode',
      'categoryId',target->>'categoryId','handoff',target->'handoff','review',review.envelope);
  END IF;
  context:=private.worker_ai_service_mode_context_v1(aid,cid);
  services:=context->'savedServices';
  -- Do not drop an existing unconfirmed service or invent its mode to save this addition.
  IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') old(service)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(services) s WHERE s->>'service'=old.service)) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;
  SELECT count(DISTINCT value->>'service'),min(value->>'service') INTO count_ids,existing_service
    FROM jsonb_array_elements(services) WHERE value->>'categoryId'=category.id::text;
  IF count_ids>1 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409'; END IF;
  v_service:=coalesce(existing_service,category.label);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(services) s
    WHERE s->>'categoryId'=category.id::text AND s->>'mode'=scope) THEN
    -- Roll back a newly opened empty draft as well. No profile mutation is needed.
    RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING errcode='22023';
  END IF;
  IF existing_service IS NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') old(service)
    WHERE private.taxonomy_normalize_v1(old.service)=private.taxonomy_normalize_v1(v_service)) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;
  IF scope='ON_SITE' AND jsonb_array_length(coalesce(initial->'workAreas','[]'::jsonb))=0
    AND char_length(btrim(coalesce(initial#>>'{location,city}','')))<2 THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_AREA_REQUIRED' USING errcode='PT409';
  END IF;
  SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=task.id;
  IF handoff IS NOT NULL AND (scope<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(handoff)) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
  END IF;
  IF existing_service IS NULL THEN initial:=jsonb_set(initial,'{skills}',(initial->'skills')||to_jsonb(v_service)); END IF;
  IF jsonb_array_length(initial->'skills')>12 THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_LIMIT' USING errcode='22023';
  END IF;
  -- A prior prepare may contain exactly this addition, never other unsaved edits.
  IF session.candidate IS DISTINCT FROM private.worker_ai_initial(aid) AND session.candidate IS DISTINCT FROM initial THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409';
  END IF;
  SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton;
  fingerprint:=private.taxonomy_admission_fingerprint_v1();
  IF version IS NULL OR fingerprint IS NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
  services:=services||jsonb_build_array(jsonb_build_object('service',v_service,'mode',scope,'categoryId',category.id)
    ||CASE WHEN handoff IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('handoff',handoff) END);
  FOR item IN SELECT value FROM jsonb_array_elements(services) LOOP
    SELECT * INTO category FROM private.work_taxonomy_categories WHERE id=(item->>'categoryId')::uuid;
    IF NOT FOUND OR category.state<>'ESTABLISHED' OR NOT private.taxonomy_category_path_valid_v1(category.id)
      OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=category.id AND m.execution_scope=item->>'mode')
      OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.parent_id=category.id AND c.state='ESTABLISHED') THEN
      RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
    END IF;
    target:=jsonb_build_object('action','REUSE_EXISTING','service',item->>'service','mode',item->>'mode',
      'categoryId',category.id,'categoryLabel',category.label,'categoryParentId',category.parent_id,
      'catalogVersion',version,'reason',CASE WHEN category.id=task.category_id AND item->>'mode'=scope
        THEN marker ELSE 'PRESERVE_CONFIRMED_SERVICE' END)
      ||CASE WHEN item ? 'handoff' THEN jsonb_build_object('handoff',item->'handoff') ELSE '{}'::jsonb END;
    plans:=plans||jsonb_build_array(target);
    modes:=modes||jsonb_build_array(jsonb_build_object('service',item->>'service','mode',item->>'mode'));
  END LOOP;
  IF jsonb_array_length(plans)>24 OR pg_column_size(plans)>16000
    OR fingerprint IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1() THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
  END IF;
  UPDATE private.worker_ai_sessions SET candidate=initial,revision=revision+1
    WHERE conversation_id=cid AND candidate IS DISTINCT FROM initial;
  SELECT * INTO session FROM private.worker_ai_sessions WHERE conversation_id=cid;
  review.id:=extensions.gen_random_uuid(); review.expires_at:=clock_timestamp()+interval '15 minutes';
  doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',review.id,'conversationId',cid,
    'accountId',aid,'profileId',profile.id,'revision',session.revision,'profile',session.candidate,
    'activate',false,'missingRequired','[]'::jsonb,'canAccept',true,'expiresAt',review.expires_at,
    'classificationState','READY','classificationCandidates',plans,'reviewedServiceModes',modes,
    'classificationCatalogVersion',version,'classificationCatalogFingerprint',fingerprint,
    'equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1','workAreaPolicy','SIGNED_WORK_AREAS_V1');
  doc:=private.worker_provider_capacity_review_v1(aid,cid,doc);
  IF doc->'canAccept' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;
  doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest(
    (doc||jsonb_build_object('baseHash',session.base_hash))::text,'sha256'),'hex'));
  INSERT INTO private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
    VALUES(review.id,aid,cid,session.revision,session.base_hash,doc,review.expires_at);
  SELECT value INTO target FROM jsonb_array_elements(plans) WHERE value->>'reason'=marker;
  RETURN result||jsonb_build_object('state','READY','service',v_service,'mode',scope,
    'categoryId',task.category_id,'handoff',target->'handoff','review',doc);
END $function$;
REVOKE ALL ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean) TO authenticated;
-- Promotion still blocked pending execution proof of atomic rollback, lock order,
-- inactive/active matching isolation, privacy coverage and client rollout.


-- SOURCE ONLY. Paired rollout with signed capacity review, privacy and admission.
-- One owned projection implementation, negotiated legacy wire shape.
DO $$ BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_worker_execution_modes(uuid)')) IS DISTINCT FROM '0542f05ac69faa91e1c35c41be76bbe0'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROFILE_PREIMAGE_DRIFT'; END IF;
END $$;
CREATE OR REPLACE FUNCTION public.rpc_get_worker_execution_modes(p_worker_profile_id uuid,p_include_provider_capacity boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_account uuid:=auth.uid(); v_profile public.app_profiles; v_modes text[]; v_at timestamptz; v_services jsonb;
BEGIN
 IF v_account IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
 SELECT p.* INTO v_profile FROM public.app_profiles p
 WHERE p.id=p_worker_profile_id AND p.account_id=v_account AND p.kind='WORKER';
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_PROFILE_NOT_OWNED' USING errcode='42501'; END IF;
 SELECT m.modes,m.confirmed_at INTO v_modes,v_at
 FROM private.worker_execution_mode_choices m
 WHERE m.worker_profile_id=p_worker_profile_id AND m.worker_account_id=v_account;

 WITH names AS (
  SELECT skill AS service,private.taxonomy_normalize_v1(skill) AS service_key,min(ord) AS ord
  FROM unnest(v_profile.skills) WITH ORDINALITY n(skill,ord) GROUP BY skill
 ), latest AS (
  -- A malformed/newer Save must not silently fall back to an older review.
  SELECT s.* FROM private.worker_ai_saves s
  WHERE s.account_id=v_account AND s.receipt->>'profileId'=p_worker_profile_id::text
  ORDER BY s.created_at DESC,s.review_id DESC LIMIT 1
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=v_account AND s.receipt->>'profileId'=p_worker_profile_id::text
   AND (s.review_id IN (SELECT review_id FROM latest) OR EXISTS(
    SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m WHERE m.worker_account_id=v_account
     AND m.active AND m.source_review_id=s.review_id AND m.source_request_key=s.client_request_id))
   AND s.receipt->>'accountId'=v_account::text AND s.receipt->>'reviewId'=r.id::text
   AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
   AND r.envelope->>'profileId'=p_worker_profile_id::text AND r.envelope->>'accountId'=v_account::text
   AND r.envelope->>'reviewId'=r.id::text AND r.envelope->'canAccept'='true'::jsonb
   AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
   AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
     ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 ), current_saved AS (
  SELECT s.* FROM saved s JOIN latest l ON l.review_id=s.review_id
  WHERE NOT EXISTS(SELECT 1 FROM private.worker_ai_saves tie WHERE tie.account_id=v_account
   AND tie.receipt->>'profileId'=p_worker_profile_id::text AND tie.created_at=s.created_at AND tie.review_id<>s.review_id)
 ), requested AS (
  SELECT n.service,m.value->>'mode' AS mode,
   CASE WHEN m.value->>'mode'='REMOTE' AND private.taxonomy_handoff_valid_v1(plan.value->'handoff')
    THEN plan.value->'handoff' ELSE NULL END AS handoff,
   s.review_id,s.client_request_id
  FROM names n JOIN current_saved s ON s.envelope#>'{profile,skills}' @> jsonb_build_array(n.service)
  CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(s.envelope->'reviewedServiceModes')='array'
   THEN s.envelope->'reviewedServiceModes' ELSE '[]'::jsonb END) m(value)
  LEFT JOIN LATERAL (SELECT p.value FROM jsonb_array_elements(CASE
   WHEN jsonb_typeof(s.envelope->'classificationCandidates')='array' THEN s.envelope->'classificationCandidates'
   ELSE '[]'::jsonb END) p(value) WHERE p.value->>'service'=n.service AND p.value->>'mode'=m.value->>'mode'
   LIMIT 1) plan ON true
  WHERE m.value->>'service'=n.service AND m.value->>'mode' IN ('ON_SITE','REMOTE')
   AND (SELECT count(*) FROM names same WHERE same.service_key=n.service_key)=1
   AND (SELECT count(*) FROM jsonb_array_elements(s.envelope->'reviewedServiceModes') duplicate
    WHERE duplicate->>'service'=n.service AND duplicate->>'mode'=m.value->>'mode')=1
 ), bound AS (
  -- Per-service survival is independent of newer unrelated edits. Current mode
  -- and capability rows remain the authority; a pending addition cannot erase them.
  SELECT n.service,m.execution_scope AS mode,m.handoff,c.id AS category_id
  FROM names n JOIN private.work_taxonomy_categories c ON c.state='ESTABLISHED'
  JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=c.id AND m.execution_scope=cm.execution_scope
   AND m.worker_account_id=v_account AND m.active
  JOIN private.work_taxonomy_worker_capabilities cap ON cap.category_id=c.id AND cap.worker_account_id=v_account
   AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
  JOIN saved s ON s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   AND s.envelope->>'classificationState'='READY'
  JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=v_account
   AND b.profile_id=p_worker_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
   AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   AND b.result->>'status'='BOUND_WORKER_SERVICES' AND b.result->>'workerProfileId'=p_worker_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=v_account
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'='COMMITTED' AND batch.result->'requiresBinding'='true'::jsonb
   AND batch.catalog_version=b.catalog_version AND batch.plans=s.envelope->'classificationCandidates'
   AND batch.review_digest=s.envelope->>'displayedContentDigest'
   AND jsonb_typeof(batch.plans)='array' AND jsonb_typeof(batch.result->'items')='array'
   AND b.result->'serviceModeCount'=to_jsonb(jsonb_array_length(batch.plans))
   AND jsonb_array_length(batch.result->'items')=jsonb_array_length(batch.plans)
   AND jsonb_array_length(s.envelope->'reviewedServiceModes')=jsonb_array_length(batch.plans)
  WHERE m.execution_scope IN ('ON_SITE','REMOTE')
   AND v_at IS NOT NULL AND m.execution_scope=ANY(v_modes)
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
     AND s.receipt->>'profileStatus' IN ('ACTIVE','DRAFT')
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
   )
 ), mode_rows AS (
  SELECT b.service,b.mode,'CONFIRMED'::text AS status,b.handoff FROM bound b
  UNION ALL
  SELECT r.service,r.mode,CASE WHEN EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b
   WHERE b.owner_account_id=v_account AND b.profile_id=p_worker_profile_id
    AND b.source_review_id=r.review_id AND b.request_key=r.client_request_id)
   THEN 'UNCONFIRMED' ELSE 'PENDING' END,r.handoff
  FROM requested r WHERE NOT EXISTS(SELECT 1 FROM bound b WHERE b.service=r.service AND b.mode=r.mode
   AND b.handoff IS NOT DISTINCT FROM r.handoff)
 ), projected AS (
  SELECT n.service,n.ord,coalesce((SELECT jsonb_agg(jsonb_build_object('mode',m.mode,'status',m.status,'handoff',m.handoff)
   ORDER BY m.mode,m.status) FROM mode_rows m WHERE m.service=n.service),'[]'::jsonb) AS modes,
   CASE WHEN EXISTS(SELECT 1 FROM mode_rows m WHERE m.service=n.service AND m.status='PENDING') THEN 'PENDING'
    WHEN EXISTS(SELECT 1 FROM mode_rows m WHERE m.service=n.service AND m.status='UNCONFIRMED') THEN 'UNCONFIRMED'
    WHEN EXISTS(SELECT 1 FROM mode_rows m WHERE m.service=n.service AND m.status='CONFIRMED') THEN 'CONFIRMED'
    WHEN EXISTS(SELECT 1 FROM current_saved s WHERE s.envelope#>'{profile,skills}' @> jsonb_build_array(n.service)
     AND s.envelope->>'classificationState' IN ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED',
      'REVIEW_REQUIRED','CATALOG_UNAVAILABLE','STALE_CATALOG')) THEN 'PENDING'
    ELSE 'UNCONFIRMED' END AS status
  FROM names n
 ) SELECT coalesce(jsonb_agg(jsonb_build_object('service',p.service,'modes',p.modes,'status',p.status)
   || CASE WHEN p_include_provider_capacity IS TRUE THEN jsonb_build_object('providerCapacity',coalesce(cap.snapshot,
      jsonb_build_object('capacity','UNKNOWN','revision',0))) ELSE '{}'::jsonb END ORDER BY p.ord),'[]'::jsonb)
 INTO v_services FROM projected p
 LEFT JOIN LATERAL (
   SELECT private.provider_service_capacity_snapshot_v1(v_account,min(b.category_id::text)::uuid)-'categoryId' AS snapshot
   FROM bound b WHERE b.service=p.service HAVING count(DISTINCT b.category_id)=1
 ) cap ON p_include_provider_capacity IS TRUE;
 RETURN jsonb_build_object('workerProfileId',p_worker_profile_id,'modes',to_jsonb(coalesce(v_modes,ARRAY[]::text[])),
  'confirmed',v_at IS NOT NULL,'confirmedAt',v_at,'matchingAuthority','NONE','notificationAuthority','NONE',
  'servicesVersion',CASE WHEN p_include_provider_capacity IS TRUE THEN 'WORKER_SAVED_SERVICES_V2' ELSE 'WORKER_SAVED_SERVICES_V1' END,'services',v_services);
END $function$;
REVOKE ALL ON FUNCTION public.rpc_get_worker_execution_modes(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_get_worker_execution_modes(uuid,boolean) TO authenticated,service_role;
CREATE OR REPLACE FUNCTION public.rpc_get_worker_execution_modes(p_worker_profile_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $$ SELECT public.rpc_get_worker_execution_modes(p_worker_profile_id,false) $$;


-- SOURCE ONLY. Approved 2026-11-29: manual application outside profile is
-- allowed, explicit legal declaration when missing, profile addition separate
-- and optional. Never modify matching/Discovery/push. No Gemini call.
DO $preimage$ BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)')) IS DISTINCT FROM 'b1a5edcba87bb880b998bca681344274' THEN RAISE EXCEPTION 'APPLICATION_CAPACITY_PREIMAGE_DRIFT_0'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)')) IS DISTINCT FROM 'f7e9160f6467549680dfc7633315c41c' THEN RAISE EXCEPTION 'APPLICATION_CAPACITY_PREIMAGE_DRIFT_1'; END IF;
END $preimage$;
DO $capacity_scope_preimage$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.provider_service_capacity_snapshot_v1(uuid,uuid)')) IS DISTINCT FROM 'd8316161abe5a57663ac66400dfe4f01'
 THEN RAISE EXCEPTION 'APPLICATION_CAPACITY_SCOPE_PREIMAGE_DRIFT'; END IF;
END $capacity_scope_preimage$;
CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1(a uuid, cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id)
 FROM private.provider_capacity_declarations_v1 d
 WHERE d.account_id=a AND d.category_id=cid AND d.declaration_scope='PROFILE'
 AND EXISTS(SELECT 1 FROM private.provider_service_categories_v1(a) c WHERE c.category_id=cid)
 ORDER BY d.revision DESC LIMIT 1;
$function$;

-- Keep the legacy owner-only reader compatible without promoting application
-- declarations into the profile projection (even if a category is now present).
DO $legacy_capacity_reader_preimage$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_my_service_capacity_v1()')) IS DISTINCT FROM '10c1287116e68487bbeb16ccae625a79'
 THEN RAISE EXCEPTION 'APPLICATION_LEGACY_READER_PREIMAGE_DRIFT'; END IF;
END $legacy_capacity_reader_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_list_my_service_capacity_v1()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $legacy_capacity_reader$
DECLARE u uuid:=private.provider_capacity_actor_v1(); rows jsonb;
BEGIN
 SELECT coalesce(jsonb_agg(jsonb_build_object('categoryId',c.category_id,'label',c.label,'capacity',coalesce(d.capacity,'UNKNOWN'),'revision',coalesce(d.revision,0),'declaredAt',d.declared_at) ORDER BY c.label,c.category_id),'[]'::jsonb) INTO rows
 FROM private.provider_service_categories_v1(u) c LEFT JOIN LATERAL
 (SELECT x.capacity,x.revision,x.declared_at FROM private.provider_capacity_declarations_v1 x WHERE x.account_id=u AND x.category_id=c.category_id AND x.declaration_scope='PROFILE' ORDER BY x.revision DESC LIMIT 1) d ON true;
 RETURN jsonb_build_object('accountId',u,'services',rows,'authoritative',true);
END $legacy_capacity_reader$;
REVOKE ALL ON FUNCTION public.rpc_list_my_service_capacity_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_list_my_service_capacity_v1() TO authenticated;

-- Caller holds the same per-account capacity advisory lock as the signed binder.
-- This never creates or changes a confirmed profile declaration.
CREATE FUNCTION private.application_capacity_declare_v1(a uuid,c uuid,declared text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog' AS $application_only$
DECLARE d private.provider_capacity_declarations_v1; result jsonb;
BEGIN
 IF c IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF declared IS NULL OR declared NOT IN ('PRIVATE','BUSINESS') THEN
   RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023';
 END IF;
 SELECT * INTO d FROM private.provider_capacity_declarations_v1
 WHERE account_id=a AND category_id=c ORDER BY revision DESC LIMIT 1;
 IF d.capacity IS NOT DISTINCT FROM declared AND d.declaration_scope='APPLICATION' THEN
   RETURN jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id);
 END IF;
 WITH ins AS (
   INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id,declaration_scope)
   VALUES(a,c,declared,(SELECT coalesce(max(revision),0)+1 FROM private.provider_capacity_declarations_v1 WHERE account_id=a),
     coalesce(d.revision,0),gen_random_uuid(),'APPLICATION')
   RETURNING capacity,revision,category_id
 ) SELECT jsonb_build_object('capacity',capacity,'revision',revision,'categoryId',category_id) INTO result FROM ins;
 RETURN result;
END $application_only$;
REVOKE ALL ON FUNCTION private.application_capacity_declare_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer DEFAULT NULL)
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
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END)::text, 'UTF8')), 'hex');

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
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END)::text, 'UTF8')), 'hex');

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
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id
  ) values (
    v_resp.id, v_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, p_covered_slots,
    n.required_slots, v_selected_slots, v_remaining_slots,
    n.mode, n.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid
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
  );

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

CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer DEFAULT NULL)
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
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END)::text, 'UTF8')), 'hex');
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
REVOKE ALL ON FUNCTION public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer) TO authenticated;
REVOKE ALL ON FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer) TO authenticated;
-- Legacy null argument preserves original request digest and exact replay.
CREATE OR REPLACE FUNCTION public.rpc_submit_response(p_need_id uuid,p_need_revision integer,p_worker_profile_id uuid,p_covered_slots integer,p_price_rsd integer,p_proposed_start_at timestamptz,p_proposed_end_at timestamptz,p_scope_note text,p_client_request_id text)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $legacy_submit$
 SELECT public.rpc_submit_response_with_capacity_v1(p_need_id,p_need_revision,p_worker_profile_id,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_client_request_id,NULL::text)
$legacy_submit$;
DO $capacity_eligibility$
DECLARE d text;
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_select_response(uuid,integer,uuid,integer,text,text)')) IS DISTINCT FROM '44ae50092bad09e66438afec2715c1db'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_5'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('public.rpc_select_response(uuid,integer,uuid,integer,text,text)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$,'')))/length($anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_5'; END IF;
  d:=replace(d,$anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$,$replacement$  -- Consume the immutable declaration on the exact selected application
  -- version, not today's classification or provider declaration. Do not
  -- rewrite previous applications or agreements when a worker changes status.
  IF NOT coalesce(v_price_snapshot.provider_capacity IN ('PRIVATE','BUSINESS'),false)
    OR coalesce(v_price_snapshot.provider_capacity_revision,0)<=0
    OR v_price_snapshot.provider_capacity_category_id IS NULL
    OR v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id
  THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;

  select * into v_policy
    from private.connection_policy_versions$replacement$);
  -- Keep the selected declaration in immutable Agreement terms, not current profile.
  IF (length(d)-length(replace(d,$terms_anchor$    'response_version',v_ver.version$terms_anchor$,'')))/length($terms_anchor$    'response_version',v_ver.version$terms_anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_AGREEMENT_TERMS_ANCHOR_DRIFT'; END IF;
  d:=replace(d,$terms_anchor$    'response_version',v_ver.version$terms_anchor$,$terms_replacement$    'response_version',v_ver.version,
    'providerCapacity',jsonb_build_object('capacity',v_price_snapshot.provider_capacity,
      'revision',v_price_snapshot.provider_capacity_revision,'categoryId',v_price_snapshot.provider_capacity_category_id)$terms_replacement$);
  EXECUTE d;
END $capacity_eligibility$;

-- Keep all candidates visible. Only selection requires an exact declaration.
DO $candidate_capacity_projection$
DECLARE signature text; expected text; d text; a text; b text;
BEGIN
 FOR signature,expected IN SELECT * FROM (VALUES
 ('public.rpc_list_need_candidates(uuid)','61040ecff99c332b462949b8622e9c1f'),
 ('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)','e4c37cb681951329f6c91028074fc93c')
 ) x(sig,digest) LOOP
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure(signature)) IS DISTINCT FROM expected
  THEN RAISE EXCEPTION 'CANDIDATE_CAPACITY_PREIMAGE_DRIFT: %',signature; END IF;
  SELECT pg_get_functiondef(to_regprocedure(signature)) INTO d;
  a:='      snap.provider_capacity_category_id,';
  b:=a||E'\n      snap.provider_capacity_revision,';
  IF (length(d)-length(replace(d,a,'')))/length(a)<>1 THEN RAISE EXCEPTION 'CANDIDATE_CAPACITY_REVISION_ANCHOR_DRIFT'; END IF;
  d:=replace(d,a,b);
  a:=$select_anchor$'canSelect', c.candidate_state = 'SELECTABLE' and coalesce(c.application_price_basis$select_anchor$;
  b:=$select_replacement$'canSelect', c.candidate_state = 'SELECTABLE' and coalesce(c.provider_capacity IN ('PRIVATE','BUSINESS') and c.provider_capacity_revision>0 and c.provider_capacity_category_id=v_need.category_id,false) and coalesce(c.application_price_basis$select_replacement$;
  IF (length(d)-length(replace(d,a,'')))/length(a)<>1 THEN RAISE EXCEPTION 'CANDIDATE_CAPACITY_SELECTION_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,a,b);
 END LOOP;
END $candidate_capacity_projection$;

-- BLOCKED until stale resubmission, mobile journal/UI, optional signed
-- profile addition, privacy projection and SQL/runtime tests are completed.

-- Read only the current task's exact service declaration for the owned profile.
-- No category inference from labels and no disclosure of other people's data.
CREATE FUNCTION public.rpc_get_application_provider_capacity_v1(p_need_id uuid,p_need_revision integer,p_worker_profile_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $application_capacity_read$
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
 'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true);
END $application_capacity_read$;
REVOKE ALL ON FUNCTION public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid) TO authenticated;


CREATE FUNCTION private.stale_response_capacity_v1(a uuid,r uuid,v integer,c uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog' AS $stale_capacity$
DECLARE result jsonb;
BEGIN
 SELECT jsonb_build_object('capacity',s.provider_capacity,'revision',s.provider_capacity_revision,'categoryId',s.provider_capacity_category_id)
 INTO result FROM private.response_application_snapshots s
 JOIN public.marketplace_responses response ON response.id=s.response_id AND response.worker_account_id=a
 WHERE s.response_id=r AND s.response_version=v AND s.provider_capacity_category_id=c
 AND s.provider_capacity IN ('PRIVATE','BUSINESS') AND s.provider_capacity_revision>0;
 RETURN coalesce(result,private.provider_service_capacity_snapshot_v1(a,c));
END $stale_capacity$;
REVOKE ALL ON FUNCTION private.stale_response_capacity_v1(uuid,uuid,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.rpc_get_stale_response_capacity_v1(p_response_id uuid,p_expected_response_version integer,p_expected_need_revision integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $stale_read$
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
   'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true);
END $stale_read$;
REVOKE ALL ON FUNCTION public.rpc_get_stale_response_capacity_v1(uuid,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_get_stale_response_capacity_v1(uuid,integer,integer) TO authenticated;

DO $stale_preimage$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)')) IS DISTINCT FROM 'b427a00c3f10b651954e865fc3b62316'
 THEN RAISE EXCEPTION 'STALE_APPLICATION_CAPACITY_PREIMAGE_DRIFT'; END IF;
END $stale_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_resolve_stale_response_after_need_edit(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer)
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
      ) || CASE WHEN p_provider_capacity IS NULL AND p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity,'expectedCapacityRevision',p_expected_capacity_revision) END)::text, 'UTF8'),
      'sha256'
    ),
    'hex'
  );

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
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END)::text, 'UTF8')), 'hex');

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
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id
  ) values (
    v_response.id, v_new_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, v_covered,
    v_need.required_slots, v_selected_slots, v_remaining_slots,
    v_need.mode, v_need.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid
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
    );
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
REVOKE ALL ON FUNCTION public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer) TO authenticated,service_role;
CREATE OR REPLACE FUNCTION public.rpc_resolve_stale_response_after_need_edit(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_resolve_stale_response_after_need_edit(p_response_id,p_expected_response_version,p_expected_need_revision,p_client_request_id,p_action,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,NULL::text,NULL::integer);
END;
$function$;


-- SOURCE ONLY; paired with provider_capacity_draft column and the signed
-- Worker review. Do not activate export, closure, retention or legal gates.
-- Existing account-owned datasets, existing erasure policy and version binding.
CREATE FUNCTION private.data_export_worker_provider_capacities_v1(v jsonb)
RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path TO 'pg_catalog' AS $capacity_export$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'service',private.data_export_scalar_v5(x->'service','string'),
  'categoryId',private.data_export_scalar_v5(x->'categoryId','string'),
  'capacity',private.data_export_scalar_v5(x->'capacity','string'),
  'previousRevision',private.data_export_scalar_v5(x->'previousRevision','number')
 ) ORDER BY ord),'[]'::jsonb)
 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v)='array' THEN v ELSE '[]'::jsonb END) WITH ORDINALITY AS a(x,ord)
 WHERE jsonb_typeof(x)='object' AND x->>'capacity' IN ('PRIVATE','BUSINESS','UNKNOWN');
$capacity_export$;
REVOKE ALL ON FUNCTION private.data_export_worker_provider_capacities_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
DO $privacy_preimage$
DECLARE d text;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')) IS DISTINCT FROM '8d4acf1776eee37bd396001e1f1f6654'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_1'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')) INTO d;
 IF (length(d)-length(replace(d,$old$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'));$old$,'')))/length($old$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'));$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_1_1'; END IF;
 d:=replace(d,$old$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'));$old$,$new$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);$new$);
 EXECUTE d;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM 'c4d5c8d5e240447b500f3ddb3fcd1648'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_2'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_dataset_catalog()')) INTO d;
 IF (length(d)-length(replace(d,$old$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety"]$old$,'')))/length($old$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety"]$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_2_1'; END IF;
 d:=replace(d,$old$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety"]$old$,$new$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"]$new$);
 IF (length(d)-length(replace(d,$old$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision"]$old$,'')))/length($old$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision"]$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_2_2'; END IF;
 d:=replace(d,$old$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision"]$old$,$new$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"]$new$);
 IF strpos(d,$scope$"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId"]$scope$)=0 THEN RAISE EXCEPTION 'CAPACITY_SCOPE_EXPORT_CATALOG_DRIFT'; END IF;
 d:=replace(d,$scope$"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId"]$scope$,$scope_new$"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"]$scope_new$);
 EXECUTE d;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)')) IS DISTINCT FROM '39d3494b7851e96366102e6ab75c80de'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_3'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)')) INTO d;
 IF (length(d)-length(replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.candidate),'createdAt',t.created_at) as value from private.worker_ai_sessions$old$,'')))/length($old$'profile',private.data_export_worker_candidate_v5(t.candidate),'createdAt',t.created_at) as value from private.worker_ai_sessions$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_3_1'; END IF;
 d:=replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.candidate),'createdAt',t.created_at) as value from private.worker_ai_sessions$old$,$new$'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions$new$);
 IF (length(d)-length(replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'createdAt',t.created_at) as value from private.worker_ai_reviews$old$,'')))/length($old$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'createdAt',t.created_at) as value from private.worker_ai_reviews$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_3_2'; END IF;
 d:=replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'createdAt',t.created_at) as value from private.worker_ai_reviews$old$,$new$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews$new$);
 IF (length(d)-length(replace(d,$old$'projectionVersion','OWN_ACCOUNT_V5_18'$old$,'')))/length($old$'projectionVersion','OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_3_3'; END IF;
 d:=replace(d,$old$'projectionVersion','OWN_ACCOUNT_V5_18'$old$,$new$'projectionVersion','OWN_ACCOUNT_V5_19'$new$);
 IF strpos(d,$scope$'declaredAt',t.declared_at,'categoryId',t.category_id) from private.provider_capacity_declarations_v1$scope$)=0 THEN RAISE EXCEPTION 'CAPACITY_SCOPE_EXPORT_SNAPSHOT_DRIFT'; END IF;
 d:=replace(d,$scope$'declaredAt',t.declared_at,'categoryId',t.category_id) from private.provider_capacity_declarations_v1$scope$,$scope_new$'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1$scope_new$);
 EXECUTE d;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_policy_binding()')) IS DISTINCT FROM '58fa14627a29c699129a6701bc20e4dd'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_4'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_policy_binding()')) INTO d;
 IF (length(d)-length(replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,'')))/length($old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_4_1'; END IF;
 d:=replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,$new$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'$new$);
 EXECUTE d;
END $privacy_preimage$;
-- New projection/policy digest must be approved with the final legal bundle.
-- No legal activation, policy INSERT or old export replay is performed.

DO $capacity_release_postflight$
BEGIN
 IF EXISTS(SELECT 1 FROM (VALUES ('private.worker_provider_capacity_bind_review_v1()'),('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'),('private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)'),('private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)'),('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'),('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)'),('public.rpc_get_worker_execution_modes(uuid,boolean)'),('private.application_capacity_declare_v1(uuid,uuid,text)'),('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)'),('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)'),('public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)'),('private.stale_response_capacity_v1(uuid,uuid,integer,uuid)'),('public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)'),('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)'),('private.data_export_worker_provider_capacities_v1(jsonb)')) v(signature) WHERE to_regprocedure(v.signature) IS NULL) THEN RAISE EXCEPTION 'CAPACITY_RELEASE_FUNCTION_MISSING'; END IF;
 IF (SELECT count(*) FROM information_schema.columns WHERE (table_schema,table_name,column_name) IN (('private','worker_ai_sessions','provider_capacity_draft'),('private','provider_capacity_declarations_v1','declaration_scope')))<>2 THEN RAISE EXCEPTION 'CAPACITY_RELEASE_COLUMN_MISSING'; END IF;
 IF (SELECT count(*) FROM pg_policy WHERE polrelid='public.app_profiles'::regclass AND polname IN ('worker_signed_save_insert_only_v1','worker_signed_save_update_only_v1') AND NOT polpermissive)<>2 THEN RAISE EXCEPTION 'CAPACITY_RELEASE_SIGNED_POLICY_MISSING'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='private.work_taxonomy_worker_bindings_v1'::regclass AND tgname='worker_provider_capacity_bind_review_v1' AND tgenabled='O') THEN RAISE EXCEPTION 'CAPACITY_RELEASE_TRIGGER_MISSING'; END IF;
 IF has_function_privilege('authenticated','public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)','EXECUTE') OR has_function_privilege('anon','public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)','EXECUTE') OR NOT has_function_privilege('authenticated','public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)','EXECUTE') THEN RAISE EXCEPTION 'CAPACITY_RELEASE_RECEIPT_ACL_INVALID'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR (SELECT sha256 FROM private.closure_source_v5 WHERE singleton) IS NOT DISTINCT FROM private.closure_source_digest_v5() OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS NOT DISTINCT FROM private.closure_erasure_program_digest_v5() THEN RAISE EXCEPTION 'CAPACITY_RELEASE_PRIVACY_GATE_OPEN'; END IF;
 IF (SELECT md5(coalesce(string_agg(n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||'):'||md5(p.prosrc)||':'||coalesce(p.proacl::text,''),E'\n' ORDER BY n.nspname,p.proname,pg_get_function_identity_arguments(p.oid)),'')) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('public','private') AND p.prokind='f' AND p.proname ~* '(matching|match_|discovery|discover|dispatch|push|search_need|need_search)' AND p.oid NOT IN (SELECT to_regprocedure(v.signature) FROM (VALUES ('public.rpc_read_worker_ai_context_service(uuid,uuid)'),('public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)'),('public.rpc_patch_worker_ai(uuid,integer,jsonb)'),('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'),('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'),('public.rpc_save_worker_ai_review(uuid,text,uuid)'),('public.rpc_prepare_worker_ai_review(uuid,integer,boolean)'),('public.rpc_complete_worker_profile(uuid)'),('public.rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid)'),('public.rpc_declare_my_provider_capacity_v1(text,integer,uuid)'),('public.rpc_save_worker_location(text,jsonb,boolean)'),('public.rpc_save_worker_capacity(text,jsonb)'),('public.rpc_save_worker_availability(text,jsonb)'),('public.rpc_set_worker_execution_modes(uuid,text[])'),('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'),('public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)'),('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)'),('public.rpc_get_worker_execution_modes(uuid)'),('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)'),('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)'),('private.provider_service_capacity_snapshot_v1(uuid,uuid)'),('public.rpc_list_my_service_capacity_v1()'),('public.rpc_select_response(uuid,integer,uuid,integer,text,text)'),('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)'),('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'),('private.data_export_dataset_catalog()'),('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)'),('private.data_export_policy_binding()'),('public.rpc_list_need_candidates(uuid)'),('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)')) v(signature))) IS DISTINCT FROM 'a041e2ebbca447acc4ed393c1c67d036' THEN RAISE EXCEPTION 'CAPACITY_RELEASE_MATCHING_CHANGED'; END IF;
END $capacity_release_postflight$;
SELECT (SELECT md5(coalesce(string_agg(v.signature||':'||coalesce(md5(p.prosrc),'ABSENT')||':'||coalesce(p.proacl::text,'')||':'||coalesce(pg_get_userbyid(p.proowner),''),E'\n' ORDER BY v.signature),'')) FROM (VALUES ('public.rpc_read_worker_ai_context_service(uuid,uuid)'),('public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)'),('public.rpc_patch_worker_ai(uuid,integer,jsonb)'),('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'),('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'),('public.rpc_save_worker_ai_review(uuid,text,uuid)'),('public.rpc_prepare_worker_ai_review(uuid,integer,boolean)'),('public.rpc_complete_worker_profile(uuid)'),('public.rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid)'),('public.rpc_declare_my_provider_capacity_v1(text,integer,uuid)'),('public.rpc_save_worker_location(text,jsonb,boolean)'),('public.rpc_save_worker_capacity(text,jsonb)'),('public.rpc_save_worker_availability(text,jsonb)'),('public.rpc_set_worker_execution_modes(uuid,text[])'),('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'),('public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)'),('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)'),('public.rpc_get_worker_execution_modes(uuid)'),('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)'),('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)'),('private.provider_service_capacity_snapshot_v1(uuid,uuid)'),('public.rpc_list_my_service_capacity_v1()'),('public.rpc_select_response(uuid,integer,uuid,integer,text,text)'),('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)'),('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'),('private.data_export_dataset_catalog()'),('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)'),('private.data_export_policy_binding()'),('public.rpc_list_need_candidates(uuid)'),('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)'),('private.worker_provider_capacity_bind_review_v1()'),('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'),('private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)'),('private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)'),('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'),('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)'),('public.rpc_get_worker_execution_modes(uuid,boolean)'),('private.application_capacity_declare_v1(uuid,uuid,text)'),('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)'),('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)'),('public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)'),('private.stale_response_capacity_v1(uuid,uuid,integer,uuid)'),('public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)'),('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)'),('private.data_export_worker_provider_capacities_v1(jsonb)')) v(signature) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v.signature)) AS capacity_release_postimage;
COMMIT;
