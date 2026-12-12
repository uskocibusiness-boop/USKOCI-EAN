-- WI-23: current 10-argument Prepare -> signed Save -> profile readback.
-- Synthetic LAB-only transaction. Run as postgres; the final ROLLBACK is part
-- of this one request. This is SQL qualification, not HTTP/Auth qualification.
BEGIN;
SET LOCAL statement_timeout = '90s';
SET LOCAL session_replication_role = replica;
CREATE TEMP TABLE wi23_ids(k text PRIMARY KEY, v uuid NOT NULL);
INSERT INTO wi23_ids SELECT k, gen_random_uuid() FROM unnest(ARRAY[
  'requester','worker','requester_profile','worker_profile','need','application',
  'need_review','need_key']) k;
CREATE FUNCTION pg_temp.wi23_id(k text) RETURNS uuid LANGUAGE sql AS $$
 SELECT v FROM wi23_ids WHERE wi23_ids.k = $1 $$;
CREATE TEMP TABLE wi23_category AS
 SELECT c.id,c.label,(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton) AS catalog_version
 FROM private.work_taxonomy_categories c
 WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE'
  AND EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'REMOTE') w WHERE w.depth=0 AND w.mode_supported)
 ORDER BY c.id LIMIT 1;
DO $$ BEGIN IF (SELECT count(*) FROM wi23_category)<>1 THEN RAISE EXCEPTION 'WI23_REMOTE_CATEGORY_MISSING'; END IF; END $$;
INSERT INTO auth.users(id,email,raw_user_meta_data)
 SELECT v,k||'-'||v||'@wi23.invalid',jsonb_build_object('full_name','WI23 Synthetic '||k,'adult_self_attested_v1',true)
 FROM wi23_ids WHERE k IN ('requester','worker');
INSERT INTO public.app_accounts(id,email)
 SELECT v,k||'-'||v||'@wi23.invalid' FROM wi23_ids WHERE k IN ('requester','worker');
INSERT INTO public.app_profiles(id,account_id,display_name,kind,profile_status,city,operating_country_code,skills,radius_km)
 VALUES (pg_temp.wi23_id('requester_profile'),pg_temp.wi23_id('requester'),'WI23 Requester','REQUESTER','ACTIVE','Beograd','RS','{}',15),
 (pg_temp.wi23_id('worker_profile'),pg_temp.wi23_id('worker'),'WI23 Worker','WORKER','ACTIVE','Beograd','RS','{}',15);
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,category_id,
 schedule_kind,required_slots,mode,requester_price_rsd,price_basis,revision,published_at,execution_location_mode,task_country_code,task_timezone)
SELECT pg_temp.wi23_id('need'),pg_temp.wi23_id('requester'),pg_temp.wi23_id('requester_profile'),'PUBLISHED',
 'WI23 synthetic remote task','Synthetic direct service qualification.',c.label,c.id,
 'FLEXIBLE',1,'MY_PRICE',3000,'TOTAL',1,now()-interval '1 minute','REMOTE','RS','Europe/Belgrade'
FROM wi23_category c;
INSERT INTO public.need_requirement_details(need_id,handoff)
 VALUES(pg_temp.wi23_id('need'),' {"required":false}'::jsonb);
INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,catalog_version,reviewed_by_requester,source,classification_state)
 SELECT pg_temp.wi23_id('need'),1,id,catalog_version,true,'AI_PROPOSED','CONFIRMED' FROM wi23_category;
INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,created_at,expires_at)
 VALUES(pg_temp.wi23_id('need_review'),pg_temp.wi23_id('requester'),gen_random_uuid(),pg_temp.wi23_id('requester_profile'),
 repeat('a',64),'{}','{}',now()-interval '1 hour',now()+interval '1 day');
INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 VALUES(pg_temp.wi23_id('need_review'),pg_temp.wi23_id('requester'),pg_temp.wi23_id('need_key'),pg_temp.wi23_id('need'),1,'ACCEPTED');
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT pg_temp.wi23_id('requester'),pg_temp.wi23_id('need_key'),'NEED_SERVICE',pg_temp.wi23_id('need_review'),
 repeat('a',64),repeat('b',64),'[]'::jsonb,catalog_version,
 jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2',
  'items',jsonb_build_array(jsonb_build_object('categoryId',id,'mode','REMOTE','handoff',jsonb_build_object('required',false))))
 FROM wi23_category;
INSERT INTO private.work_taxonomy_need_bindings_v1(owner_account_id,request_key,source_review_id,need_id,need_revision,category_id,catalog_version,result)
 SELECT pg_temp.wi23_id('requester'),pg_temp.wi23_id('need_key'),pg_temp.wi23_id('need_review'),pg_temp.wi23_id('need'),1,
 id,catalog_version,'{"status":"BOUND_NEED_REVISION_V2","executionScopes":["REMOTE"]}'::jsonb FROM wi23_category;
INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,
 submitted_against_need_revision,current_version,covered_slots,price_rsd,scope_note,bounded_message,submitted_at,created_at,updated_at,price_basis)
 VALUES(pg_temp.wi23_id('application'),pg_temp.wi23_id('need'),pg_temp.wi23_id('worker'),pg_temp.wi23_id('worker_profile'),
 'OFFER','SUBMITTED',1,1,1,2500,'','',now(),now(),now(),'TOTAL');
INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,scope_note,content_hash,created_at,price_basis)
 VALUES(pg_temp.wi23_id('application'),1,1,2500,1,'',repeat('c',64),now(),'TOTAL');
INSERT INTO private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id,declared_at,category_id,previous_revision,declaration_scope)
 SELECT pg_temp.wi23_id('worker'),1,'PRIVATE',pg_temp.wi23_id('application'),now(),id,0,'APPLICATION' FROM wi23_category;
INSERT INTO private.response_application_snapshots(response_id,response_version,snapshot_schema,worker_profile_id,worker_team_capacity,
 covered_slots,need_required_slots,need_selected_slots_before_submit,need_remaining_slots_before_submit,pricing_mode,
 requester_price_rsd,worker_skills,worker_tools,worker_licenses,worker_vehicles,created_at,
 provider_capacity,provider_capacity_revision,provider_capacity_category_id,execution_scope)
 SELECT pg_temp.wi23_id('application'),1,'APPLICATION_V1_SELF_DECLARED',pg_temp.wi23_id('worker_profile'),1,
 1,1,0,1,'MY_PRICE',3000,'{}','{}','{}','{}',now(),'PRIVATE',1,id,'REMOTE' FROM wi23_category;
SET LOCAL session_replication_role = origin;
CREATE TEMP TABLE wi23_result(ok boolean, stage text, detail jsonb);
DO $wi23$
DECLARE aid uuid:=pg_temp.wi23_id('worker'); app uuid:=pg_temp.wi23_id('application');
 profile uuid:=pg_temp.wi23_id('worker_profile'); category uuid; service text;
 prepared jsonb; saved jsonb; observed jsonb; initial_skills text[];
BEGIN
 SELECT id,label INTO category,service FROM wi23_category;
 IF private.taxonomy_need_scope_admitted_v2(pg_temp.wi23_id('need'),'REMOTE') IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'WI23_NEED_SCOPE_NOT_ADMITTED'; END IF;
 SELECT skills INTO initial_skills FROM public.app_profiles WHERE id=profile;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',aid,'role','authenticated')::text,true);
 SET LOCAL ROLE authenticated;
 prepared:=public.rpc_worker_service_from_application(aid,app,profile,1,true,ARRAY['REMOTE']::text[],'PRIVATE',1,category,service);
 IF prepared->>'state' IS DISTINCT FROM 'READY'
  OR (prepared->'review' ? 'equipmentPolicy' AND prepared#>>'{review,equipmentPolicy}' IS DISTINCT FROM 'PRESERVE_LEGACY_NO_WRITE_V1')
  OR prepared#>>'{review,applicationServiceSource,applicationId}' IS DISTINCT FROM app::text
  OR prepared#>>'{review,classificationCatalogSchema}' IS DISTINCT FROM 'CATALOG_TREE_V2'
 THEN RAISE EXCEPTION 'WI23_PREPARE_REVIEW_INVALID'; END IF;
 saved:=public.rpc_save_worker_ai_review((prepared#>>'{review,reviewId}')::uuid,prepared#>>'{review,displayedContentDigest}',app);
 observed:=public.rpc_worker_service_from_application(aid,app,profile,1,false,ARRAY[]::text[],NULL,NULL,NULL,NULL);
 RESET ROLE;
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR saved->'authoritative' IS DISTINCT FROM 'true'::jsonb
  OR observed->>'state' IS DISTINCT FROM 'CONFIRMED' OR observed#>>'{review,reviewId}' IS DISTINCT FROM prepared#>>'{review,reviewId}'
  OR (SELECT skills FROM public.app_profiles WHERE id=profile) IS DISTINCT FROM array_append(initial_skills,service)
  OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b
   WHERE b.owner_account_id=aid AND b.profile_id=profile AND b.source_review_id=(prepared#>>'{review,reviewId}')::uuid
    AND b.result->>'status'='BOUND_WORKER_SERVICES_V2')
 THEN RAISE EXCEPTION 'WI23_SAVE_OR_READBACK_INVALID'; END IF;
 INSERT INTO wi23_result VALUES(true,'PREPARE_SAVE_PROFILE_READBACK',jsonb_build_object(
  'prepareState',prepared->>'state','readbackState',observed->>'state','reviewSchema',prepared#>>'{review,classificationCatalogSchema}',
  'equipmentPolicyPresent',prepared->'review' ? 'equipmentPolicy',
  'equipmentPolicy',prepared#>>'{review,equipmentPolicy}','saved',saved->'saved','authoritative',saved->'authoritative',
  'profileSkillAdded',true,'boundV2',true));
EXCEPTION WHEN OTHERS THEN
 RESET ROLE;
 INSERT INTO wi23_result VALUES(false,'FAILED',jsonb_build_object('sqlstate',SQLSTATE,'message',SQLERRM));
END $wi23$;
SELECT jsonb_build_object('status',CASE WHEN ok THEN 'PASS_IN_TRANSACTION' ELSE 'FAIL_IN_TRANSACTION' END,
 'stage',stage,'detail',detail,'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1),
 'syntheticAuthRowsInTransaction',(SELECT count(*) FROM auth.users WHERE email LIKE '%@wi23.invalid')) AS wi23_proof FROM wi23_result;
ROLLBACK;
