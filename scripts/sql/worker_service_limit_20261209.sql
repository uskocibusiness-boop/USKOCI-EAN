-- 09.12.2026 — ROOT MASTER (osnovni tekst + Dopune 1–3): bez proizvoljnog limita od 12 usluga u JA MOGU profilu.
-- Jedna tehnička granica profila za Edge, SQL i aplikaciju: 100 usluga, 200 kombinacija usluga×način rada,
-- 256 KB za tipizovani capture/plan; ista promena u Capture, Review, Save, Binding, direktnom dodavanju,
-- prijavama, outbox-u i aktivaciji (24 funkcije, 2 CHECK ograničenja). Skrivene granice: worker_ai_patch >50,
-- exact projekcija 4000/8000 B, potvrđeni modovi 8000 B, provider_capacity_draft ≤12, hintovi ≤24.
-- Edge (uskoci-worker-interview i uskoci-ai-interview sa istim _shared/workerRegions.mjs) postaviti PRE ili ODMAH
-- POSLE ovog paketa: stari Edge i dalje odbija >12, što je samo uže, nikad neispravno.
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)'::regprocedure)) IS DISTINCT FROM 'c8dc1b5aa54f3096ce3986c271ff5c30'
  OR md5(pg_get_functiondef('private.worker_provider_capacity_bind_review_v1()'::regprocedure)) IS DISTINCT FROM 'b1f8bad01b02efaa4e8187d5c4a04055'
  OR md5(pg_get_functiondef('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '4f0fb68373dc16ba61b3b007f566f4bf'
  OR md5(pg_get_functiondef('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'::regprocedure)) IS DISTINCT FROM '3e52d4f3f99b5ac52587c58530af8835'
  OR md5(pg_get_functiondef('rpc_worker_service_from_application(uuid,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM '6d2378af1b67f8d124f354e4ee9130e0'
  OR md5(pg_get_functiondef('rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM '7f5815f2a30585ae2022ae6bca8434b3'
  OR md5(pg_get_functiondef('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'::regprocedure)) IS DISTINCT FROM 'b24fa58791dc533aef955d7786d05526'
  OR md5(pg_get_functiondef('private.complete_worker_profile_v1(uuid,uuid,text)'::regprocedure)) IS DISTINCT FROM '68fe15b8b416f44cbb3e15e9fe9dab2e'
  OR md5(pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure)) IS DISTINCT FROM '51fdbdc0146b1d13b68129a5d7edb50f'
  OR md5(pg_get_functiondef('private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM '3272cae2628b4dee2a303b3275e77680'
  OR md5(pg_get_functiondef('rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)'::regprocedure)) IS DISTINCT FROM 'fa82cd738aca590118cae289bae6e8bd'
  OR md5(pg_get_functiondef('private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM 'b52c17f42c68260e109d83c41839de85'
  OR md5(pg_get_functiondef('rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM '8743a67a8406e2d4c5bc46efe2064810'
  OR md5(pg_get_functiondef('rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'::regprocedure)) IS DISTINCT FROM '47c3d26078ff271116d1cdf6e32271c5'
  OR md5(pg_get_functiondef('rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM 'b0988125e71b1e74f89f15f18b39fefe'
  OR md5(pg_get_functiondef('rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '9cd2884c12fdb66b9764f706fc640b27'
  OR md5(pg_get_functiondef('private.taxonomy_queue_review_after_save_v1()'::regprocedure)) IS DISTINCT FROM '266a24969cbbc1d5357dfae2c16a6657'
  OR md5(pg_get_functiondef('rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM 'ce837bba9b42a49bece721b0e75bba54'
  OR md5(pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'a4fadab22ce8a65ecd0c3d3a86e7e0fb'
  OR md5(pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '3edff1a795580eb6f1ffbc9088c4210c'
  OR md5(pg_get_functiondef('private.worker_remote_only_activation_ready_v1(uuid,text[])'::regprocedure)) IS DISTINCT FROM '444f7412a4b712770199d45262ff8446'
  OR md5(pg_get_functiondef('private.worker_remote_review_ready_v1(jsonb)'::regprocedure)) IS DISTINCT FROM 'eff4bf5c05164fe1bf08599b1eefa36c'
  OR md5(pg_get_functiondef('rpc_taxonomy_reconcile_reviewed_outbox_service(integer)'::regprocedure)) IS DISTINCT FROM '0737fbd2a05b7633f7f52e9e10336374'
  OR md5(pg_get_functiondef('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '159a3f289a67f56f221d3bc7a78b51c3'
 THEN RAISE EXCEPTION 'WORKER_SERVICE_LIMIT_PREIMAGE_MISMATCH'; END IF;
END $pre$;
DO $cpre$ BEGIN
 IF (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='work_taxonomy_gemini_turn_hints_v1_proposals_check' AND conrelid='private.work_taxonomy_gemini_turn_hints_v1'::regclass) IS DISTINCT FROM 'CHECK (((jsonb_typeof(proposals) = ''array''::text) AND ((jsonb_array_length(proposals) >= 1) AND (jsonb_array_length(proposals) <= 24))))'
  OR (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='worker_ai_sessions_provider_capacity_draft_check' AND conrelid='private.worker_ai_sessions'::regclass) IS DISTINCT FROM 'CHECK (((jsonb_typeof(provider_capacity_draft) = ''array''::text) AND (jsonb_array_length(provider_capacity_draft) <= 12)))'
 THEN RAISE EXCEPTION 'WORKER_SERVICE_LIMIT_CONSTRAINT_PREIMAGE_MISMATCH'; END IF;
END $cpre$;
CREATE OR REPLACE FUNCTION private.worker_provider_capacity_draft_next_v1(old_draft jsonb, skills jsonb, ctx jsonb, changes jsonb, body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE result jsonb; item jsonb; service text; seen text[]:=ARRAY[]::text[]; baseline jsonb;
BEGIN
 SELECT coalesce(jsonb_agg(value),'[]') INTO result FROM jsonb_array_elements(old_draft)
 WHERE skills ? (value->>'service');
 IF jsonb_typeof(changes) IS DISTINCT FROM 'array' OR jsonb_array_length(changes)>100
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
 IF jsonb_array_length(v_rows) NOT BETWEEN 1 AND 100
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
 IF jsonb_array_length(doc#>'{profile,skills}') NOT BETWEEN 1 AND 100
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
 IF jsonb_array_length(doc->'reviewedServiceModes') NOT BETWEEN 1 AND 200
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
   OR jsonb_array_length(v_batch.plans) NOT BETWEEN 1 AND 200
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
CREATE OR REPLACE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_prepare boolean DEFAULT false)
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
  IF p_application_id IS NULL OR p_worker_profile_id IS NULL OR p_prepare IS NULL THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING errcode='22023';
  END IF;
  SELECT * INTO application FROM public.marketplace_responses
    WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING errcode='42501'; END IF;
  SELECT * INTO task FROM public.needs WHERE id=application.need_id;
  IF NOT FOUND OR private.accounts_same_world(task.requester_account_id,aid) IS NOT TRUE THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING errcode='42501';
  END IF;
  SELECT * INTO profile FROM public.app_profiles
    WHERE id=p_worker_profile_id AND account_id=aid AND kind='WORKER';
  IF NOT FOUND OR profile.profile_status<>'ACTIVE' THEN
    RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING errcode='42501';
  END IF;
  IF p_prepare AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories AS root_category
      WHERE root_category.state='ESTABLISHED' AND root_category.node_kind='ROOT') THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;
  result:=jsonb_build_object('accountId',aid,'applicationId',application.id,
    'needId',application.need_id,'profileId',profile.id);
  marker:='APPLICATION_SERVICE:'||application.id::text;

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
  -- This branch never opens a conversation, writes a draft, retries Save or invokes AI.
  IF NOT p_prepare THEN RETURN result||jsonb_build_object('state','NONE'); END IF;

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
  IF jsonb_array_length(initial->'skills')>100 THEN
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
  IF jsonb_array_length(plans)>200 OR pg_column_size(plans)>262144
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
  doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest(
    (doc||jsonb_build_object('baseHash',session.base_hash))::text,'sha256'),'hex'));
  INSERT INTO private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
    VALUES(review.id,aid,cid,session.revision,session.base_hash,doc,review.expires_at);
  SELECT value INTO target FROM jsonb_array_elements(plans) WHERE value->>'reason'=marker;
  RETURN result||jsonb_build_object('state','READY','service',v_service,'mode',scope,
    'categoryId',task.category_id,'handoff',target->'handoff','review',doc);
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean DEFAULT false)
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
  IF p_prepare AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories AS root_category
      WHERE root_category.state='ESTABLISHED' AND root_category.node_kind='ROOT') THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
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
  IF jsonb_array_length(initial->'skills')>100 THEN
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
  IF jsonb_array_length(plans)>200 OR pg_column_size(plans)>262144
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
   OR pg_column_size(p_taxonomy_plan)>262144
  THEN RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 ELSIF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
 OR NOT(p_taxonomy_plan ?& array['catalogVersion','proposals','anchors'])
 OR p_taxonomy_plan-array['catalogVersion','proposals','anchors']<>'{}'::jsonb
 OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
 OR (p_taxonomy_plan->>'catalogVersion') !~ '^[1-9][0-9]*$'
 OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_taxonomy_plan->'anchors') IS DISTINCT FROM 'array'
 OR pg_column_size(p_taxonomy_plan)>262144 THEN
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
CREATE OR REPLACE FUNCTION private.taxonomy_validate_capture_v2(p_capture jsonb, p_purpose text, p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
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
  OR octet_length(p_capture::text)>262144 THEN
  RAISE EXCEPTION 'CATALOG_V2_CAPTURE_INVALID' USING ERRCODE='22023';
 END IF;
 v_count:=jsonb_array_length(p_expected);
 IF v_count NOT BETWEEN 1 AND 200 OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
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
 -- 09.12.2026: a new SERVICE may list every mode the work can be done in, and a
 -- new path may contain a broader SERVICE ancestor. Only the requested slot is
 -- the person's request; catalog structure grants no capability or consent.
 -- Returning the original capture is not a grant or a new signed envelope.
 RETURN p_capture;
END
$function$;
CREATE OR REPLACE FUNCTION private.taxonomy_commit_signed_capture_v2(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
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
  IF jsonb_array_length(v_review#>'{profile,skills}') NOT BETWEEN 1 AND 100
   OR jsonb_array_length(v_review->'reviewedServiceModes') NOT BETWEEN 1 AND 200 THEN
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
  if jsonb_typeof(v) is distinct from 'array' or jsonb_array_length(v)>100
    -- Same bound as review/Save (100 services, a technical bound); growth past it is refused, a reduction from an older over-limit draft is not.
    or (jsonb_array_length(v)>100 and jsonb_array_length(v)>jsonb_array_length(coalesce(base->'skills','[]'::jsonb))) then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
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
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 100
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
    pg_column_size(p_proposals)>262144 THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 v_count:=jsonb_array_length(p_proposals);
 v_typed:=p_proposals#>>'{0,schema}' IS NOT DISTINCT FROM 'CATALOG_PROPOSAL_V2';
 IF (p_purpose='WORKER_CAPABILITY' AND v_count NOT BETWEEN 1 AND 200)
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
   if jsonb_array_length(v_plans)=jsonb_array_length(v_modes) and pg_column_size(v_plans)<=262144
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
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plans jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_id uuid;v_old private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review jsonb;v_review_digest text;v_computed_digest text;
 v_expiry timestamptz;v_saved_at timestamptz;v_review_fingerprint text;
 v_version bigint;v_review_version bigint;v_fingerprint text;v_plans_digest text;
 v_catalog_changed boolean;
 v_plan jsonb;v_service text;v_mode text;v_action text;
 v_parent uuid;v_category uuid;v_canonical uuid;v_current_parent uuid;
 v_label text;v_key text;v_ref text;v_count integer;v_created integer:=0;
 v_index integer;v_step integer;v_duplicate text;
 v_seen_services text[]:=ARRAY[]::text[];
 v_seen_targets text[]:=ARRAY[]::text[];
 v_created_ids uuid[]:=ARRAY[]::uuid[];
 v_bound boolean;v_visible_mode boolean;v_found boolean;
 v_items jsonb:='[]'::jsonb;v_result jsonb;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
    OR p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE')
    OR jsonb_typeof(p_plans)<>'array'
    OR (p_purpose='WORKER_CAPABILITY' AND jsonb_array_length(p_plans) NOT BETWEEN 1 AND 200)
    OR (p_purpose='NEED_SERVICE' AND jsonb_array_length(p_plans)<>1)
    OR pg_column_size(p_plans)>262144
 THEN RAISE EXCEPTION 'BATCH_INPUT_INVALID' USING errcode='22023'; END IF;
 v_plans_digest:=encode(extensions.digest(convert_to(p_plans::text,'UTF8'),'sha256'),'hex');

 SELECT * INTO v_old FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_old.purpose<>p_purpose OR v_old.source_review_id<>p_source_review_id
    OR v_old.plans_digest<>v_plans_digest OR v_old.plans IS DISTINCT FROM p_plans
  THEN RAISE EXCEPTION 'BATCH_REQUEST_KEY_REUSED' USING errcode='22023'; END IF;
  RETURN v_old.result;
 END IF;

 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT w.envelope,w.envelope->>'displayedContentDigest',w.expires_at,
   encode(extensions.digest(((w.envelope-'displayedContentDigest')
     ||jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
    INTO v_review,v_review_digest,v_expiry,v_computed_digest
   FROM private.worker_ai_reviews w
   WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id FOR SHARE;
  SELECT min(s.created_at) INTO v_saved_at FROM private.worker_ai_saves s
    WHERE s.review_id=p_source_review_id AND s.account_id=p_owner_account_id
      AND s.client_request_id=p_request_key;
  v_bound:=v_saved_at IS NOT NULL;
 ELSE
  SELECT t.envelope,t.envelope->>'displayedContentDigest',t.expires_at,
   encode(extensions.digest(jsonb_build_object('envelope',
     t.envelope-'displayedContentDigest','policy',t.policy_binding)::text,'sha256'),'hex')
    INTO v_review,v_review_digest,v_expiry,v_computed_digest
   FROM private.ai_task_reviews t
   WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id FOR SHARE;
  SELECT min(c.created_at) INTO v_saved_at FROM private.ai_task_review_commands c
    WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
      AND c.client_request_id=p_request_key
      AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED');
  v_bound:=v_saved_at IS NOT NULL;
 END IF;
 IF NOT coalesce(v_bound,false) THEN
  RAISE EXCEPTION 'BATCH_EXISTING_USER_SAVE_REQUIRED' USING errcode='42501'; END IF;
 -- Approval must have happened WHILE the review was valid.
 -- Outbox retries may run later; expiring the review AFTER a successful human
 -- Save/Accept must not silently discard a confirmed service.
 IF v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
    OR v_saved_at>v_expiry OR v_review_digest IS NULL
    OR v_review_digest !~ '^[0-9a-f]{64}$'
    OR v_computed_digest IS DISTINCT FROM v_review_digest
    OR v_review->'classificationCandidates' IS DISTINCT FROM p_plans
 THEN RAISE EXCEPTION 'BATCH_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
 v_review_fingerprint:=v_review->>'classificationCatalogFingerprint';
 IF v_review_fingerprint IS NULL OR
    v_review_fingerprint !~ '^[0-9a-f]{32}$' THEN
   RAISE EXCEPTION 'BATCH_CATALOG_FINGERPRINT_REQUIRED' USING errcode='42501'; END IF;

 -- Single serialized admission pass: intermediate catalog bumps do NOT make
 -- later items in the SAME reviewed batch stale.
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control
  WHERE singleton FOR UPDATE;
 IF v_version IS NULL THEN RAISE EXCEPTION 'BATCH_CATALOG_MISSING'; END IF;
 -- Once typed catalog is active, old asynchronous admission cannot mutate it.
 -- Exact committed request replay returned above, before this write boundary.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'BATCH_LEGACY_CATALOG_RETIRED' USING errcode='42501'; END IF;
 -- The immutable signed plan keeps its original version. A successful Save
 -- remains authority after an unrelated catalog write, but every identity,
 -- mode and path below must still validate against the locked CURRENT catalog.
 -- Never rewrite the review, its fingerprint or the reviewed semantic plan.
 IF jsonb_typeof(v_review->'classificationCatalogVersion') IS DISTINCT FROM 'number' THEN
   RAISE EXCEPTION 'BATCH_REVIEW_CATALOG_VERSION_INVALID' USING errcode='42501'; END IF;
 v_review_version:=(v_review->>'classificationCatalogVersion')::bigint;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_review_version<1 OR v_version<v_review_version OR v_fingerprint IS NULL THEN
   RAISE EXCEPTION 'BATCH_STALE_CATALOG' USING errcode='PT409'; END IF;
 v_catalog_changed:=v_fingerprint IS DISTINCT FROM v_review_fingerprint
   OR v_version IS DISTINCT FROM v_review_version;
 FOR v_index IN 0..jsonb_array_length(p_plans)-1 LOOP
  v_plan:=p_plans->v_index;
  IF jsonb_typeof(v_plan)<>'object'
     OR v_plan ?& array['action','service','mode','catalogVersion','reason'] IS NOT TRUE
     OR jsonb_typeof(v_plan->'catalogVersion')<>'number'
     OR (v_plan->>'catalogVersion')::bigint<> (v_review->>'classificationCatalogVersion')::bigint
     OR (v_plan->>'catalogVersion')::bigint<>v_review_version
     OR jsonb_typeof(v_plan->'reason')<>'string'
     OR char_length(btrim(v_plan->>'reason')) NOT BETWEEN 10 AND 1000
  THEN RAISE EXCEPTION 'BATCH_INVALID_OR_STALE_PLAN' USING errcode='22023'; END IF;
  v_service:=btrim(v_plan->>'service');
  v_mode:=v_plan->>'mode';
  v_action:=v_plan->>'action';
  IF char_length(v_service) NOT BETWEEN 3 AND 120 OR
     v_mode NOT IN ('ON_SITE','REMOTE') OR
     v_action NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
  THEN RAISE EXCEPTION 'BATCH_SCOPE_OR_SERVICE_INVALID' USING errcode='22023'; END IF;
  IF v_plan?'handoff' AND (v_mode<>'REMOTE'
     OR NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff')) THEN
    RAISE EXCEPTION 'BATCH_HANDOFF_INVALID' USING errcode='22023'; END IF;
  v_key:=private.taxonomy_normalize_v1(v_service);
  v_duplicate:=v_key||'|'||v_mode;
  IF v_duplicate=ANY(v_seen_services) THEN
   RAISE EXCEPTION 'BATCH_DUPLICATE_SERVICE' USING errcode='22023'; END IF;
  v_seen_services:=array_append(v_seen_services,v_duplicate);

  -- Require the service to be a HUMAN-REVIEWED meaning in the existing
  -- profile/need content. A model may not add undeclared worker skills.
  IF p_purpose='WORKER_CAPABILITY' THEN
    v_found:=EXISTS(SELECT 1 FROM jsonb_array_elements_text(
       coalesce(v_review#>'{profile,skills}','[]'::jsonb)) x(service)
       WHERE private.taxonomy_normalize_v1(x.service)=v_key);
    v_visible_mode:=EXISTS(SELECT 1 FROM jsonb_array_elements(
      coalesce(v_review->'reviewedServiceModes','[]'::jsonb)) x(item)
       WHERE private.taxonomy_normalize_v1(x.item->>'service')=v_key
         AND x.item->>'mode'=v_mode);
  ELSE
    v_found:=EXISTS(SELECT 1 FROM jsonb_array_elements(
       coalesce(v_review->'publicProjection','[]'::jsonb)) x(fact)
       WHERE x.fact->>'key'='need.category'
         AND private.taxonomy_normalize_v1(x.fact->>'value')=v_key);
    v_visible_mode:=(CASE v_review#>>'{location,geography,mode}'
      WHEN 'REMOTE' THEN 'REMOTE'
      WHEN 'STATIONARY' THEN 'ON_SITE'
      WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
      WHEN 'MULTI_STOP' THEN 'ON_SITE'
      WHEN 'AREA_BASED' THEN 'ON_SITE'
      ELSE 'UNCONFIRMED' END)=v_mode;
  END IF;
  IF NOT coalesce(v_found,false) OR NOT coalesce(v_visible_mode,false)
   THEN RAISE EXCEPTION 'BATCH_SERVICE_OR_MODE_NOT_REVIEWED' USING errcode='42501'; END IF;

  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   IF (v_plan->>'categoryId') IS NULL OR
      v_plan ? 'parentId' OR v_plan ? 'path' THEN
    RAISE EXCEPTION 'BATCH_REUSE_STRUCTURE_INVALID' USING errcode='22023'; END IF;
   v_category:=(v_plan->>'categoryId')::uuid;
   PERFORM 1 FROM private.work_taxonomy_categories c
    WHERE c.id=v_category AND c.state='ESTABLISHED'
      AND (v_action='EXTEND_MODE' OR EXISTS(
        SELECT 1 FROM private.work_taxonomy_category_modes m
        WHERE m.category_id=c.id AND m.execution_scope=v_mode));
   IF NOT FOUND THEN RAISE EXCEPTION 'BATCH_CATEGORY_OR_MODE_MISSING' USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END; END IF;

   SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_count,v_canonical
     FROM private.work_taxonomy_categories c
     WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS (
       SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=v_key));

   IF v_action = 'REUSE_EXISTING' AND (v_plan ? 'categoryLabel' OR v_plan ? 'categoryParentId') THEN
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.id = v_category
         AND (NOT v_plan ? 'categoryLabel' OR c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel')
         AND (NOT v_plan ? 'categoryParentId' OR coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId')
         AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
           WHERE child.parent_id = c.id AND child.state = 'ESTABLISHED')
     ) THEN
       RAISE EXCEPTION 'BATCH_CATEGORY_IDENTITY_CHANGED' USING errcode='PT409';
     END IF;
   END IF;

   IF v_count = 1 AND v_canonical = v_category THEN
     NULL;
   ELSIF v_action IN ('REUSE_EXISTING', 'EXTEND_MODE') AND v_count = 0 THEN
     -- Human-reviewed semantic synonym reuse or mode extension of an established leaf.
     -- Verified through safety triage and valid category path.
     -- Logged in audit as EXISTING_REUSED without creating a global alias.
     IF jsonb_typeof(v_plan->'categoryLabel') IS DISTINCT FROM 'string'
       OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
         WHERE c.id = v_category
           AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
           AND (NOT v_plan ? 'categoryParentId' OR coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId')
           AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
             WHERE child.parent_id = c.id AND child.state = 'ESTABLISHED')
       ) THEN
       RAISE EXCEPTION 'BATCH_CATEGORY_IDENTITY_CHANGED' USING errcode='PT409';
     END IF;
     IF private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR private.taxonomy_risk_triage_v1(v_plan->>'categoryLabel') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR NOT private.taxonomy_category_path_valid_v1(v_category) THEN
       RAISE EXCEPTION 'BATCH_SEMANTIC_SAFETY_REVIEW_REQUIRED' USING errcode='42501';
     END IF;
     IF v_action = 'REUSE_EXISTING' THEN
       INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
         VALUES('EXISTING_REUSED',v_category,v_key,v_version,'REVIEWED_BATCH:'||p_request_key::text);
     END IF;
   ELSE
     RAISE EXCEPTION 'BATCH_SEMANTIC_IDENTITY_MISMATCH'
       USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '42501' END;
   END IF;

   IF v_action='EXTEND_MODE' THEN
     IF jsonb_typeof(v_plan->'categoryLabel') IS DISTINCT FROM 'string'
       OR NOT(v_plan?'categoryParentId')
       OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
         WHERE c.id=v_category AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
           AND coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId')
       OR NOT private.taxonomy_category_path_valid_v1(v_category) THEN
       RAISE EXCEPTION 'BATCH_EXTENSION_IDENTITY_CHANGED' USING errcode='PT409'; END IF;
     -- SQL screens risk and signed identity; it does not prove physical
     -- feasibility. The captured AI reason + visible owner review are retained.
     IF private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR private.taxonomy_risk_triage_v1(v_plan->>'categoryLabel') IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
       RAISE EXCEPTION 'BATCH_EXTENSION_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
       WHERE category_id=v_category AND execution_scope=v_mode) THEN
       UPDATE private.work_taxonomy_control
         SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
         WHERE singleton RETURNING catalog_version INTO v_version;
       INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
         VALUES(v_category,v_mode,'REVIEWED_MODE_EXTENSION_V1');
       INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
         VALUES('CORRECTED',v_category,private.taxonomy_normalize_v1(v_plan->>'categoryLabel'),v_version,
           'REVIEWED_MODE_EXTENSION_V1:'||p_request_key::text);
     ELSIF NOT v_catalog_changed THEN
       RAISE EXCEPTION 'BATCH_EXTENSION_MODE_ALREADY_PRESENT' USING errcode='22023';
     END IF;
   END IF;
  ELSE
   IF v_plan ? 'categoryId' OR jsonb_typeof(v_plan->'path')<>'array'
      OR jsonb_array_length(v_plan->'path')<1
      OR (v_action='CREATE_CHILD' AND (v_plan->>'parentId') IS NULL)
      OR (v_action='CREATE_NEW_BRANCH' AND
          (v_plan->'parentId' IS DISTINCT FROM 'null'::jsonb
           OR v_plan->'parentLabel' IS DISTINCT FROM 'null'::jsonb)) THEN
    RAISE EXCEPTION 'BATCH_CHILD_STRUCTURE_INVALID' USING errcode='22023'; END IF;
   -- A newly created leaf must be exactly the reviewed human service meaning.
   IF private.taxonomy_normalize_v1(v_plan->'path'->>(jsonb_array_length(v_plan->'path')-1))
       <>private.taxonomy_normalize_v1(v_service) THEN
      RAISE EXCEPTION 'BATCH_SERVICE_LEAF_MISMATCH' USING errcode='42501'; END IF;
   IF v_action='CREATE_CHILD' THEN
     v_parent:=(v_plan->>'parentId')::uuid;
     PERFORM 1 FROM private.work_taxonomy_categories c
      WHERE c.id=v_parent AND c.state='ESTABLISHED'
        AND private.taxonomy_category_path_valid_v1(c.id);
     IF NOT FOUND THEN RAISE EXCEPTION 'BATCH_PARENT_OR_MODE_MISSING'
       USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END; END IF;
     -- The signed parent label anchors the reviewed organization as well as UUID.
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.id=v_parent AND c.label IS NOT DISTINCT FROM v_plan->>'parentLabel') THEN
       RAISE EXCEPTION 'BATCH_PARENT_IDENTITY_CHANGED' USING errcode='PT409'; END IF;
   ELSE
     v_parent:=NULL;
   END IF;
   FOR v_step IN 0..jsonb_array_length(v_plan->'path')-1 LOOP
    v_label:=btrim(v_plan->'path'->>v_step);
    IF jsonb_typeof(v_plan->'path'->v_step) IS DISTINCT FROM 'string' OR
       char_length(v_label) NOT BETWEEN 3 AND 120 OR
       v_label ~ '[<>{}\\]' OR v_label ~ '[[:cntrl:]]' OR
       private.taxonomy_risk_triage_v1(v_label) IN ('BLOCKED','REVIEW_REQUIRED')
    THEN RAISE EXCEPTION 'BATCH_UNSAFE_CATEGORY' USING errcode='42501'; END IF;
    IF v_step=jsonb_array_length(v_plan->'path')-1 AND
       private.taxonomy_risk_triage_v1(v_label)<>'LOW_RISK_CANDIDATE'
    THEN RAISE EXCEPTION 'BATCH_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
    v_key:=private.taxonomy_normalize_v1(v_label);
    IF char_length(v_key) NOT BETWEEN 3 AND 160 OR v_key !~ '[[:alpha:]]' OR
       EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.normalized_key=v_key)
    THEN RAISE EXCEPTION 'BATCH_ALIAS_OR_KEY_COLLISION'
      USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END; END IF;
    v_category:=NULL;v_current_parent:=NULL;
    SELECT c.id,c.parent_id INTO v_category,v_current_parent
      FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key
      FOR UPDATE;
    IF FOUND THEN
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.id=v_category AND c.state='ESTABLISHED') THEN
       RAISE EXCEPTION 'BATCH_PATH_CATEGORY_RETIRED' USING errcode='PT409'; END IF;
     IF v_current_parent IS DISTINCT FROM v_parent THEN
       RAISE EXCEPTION 'BATCH_SEMANTIC_OR_MODE_COLLISION'
         USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END;
     END IF;
     IF v_step=jsonb_array_length(v_plan->'path')-1 AND
       NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
       WHERE category_id=v_category AND execution_scope=v_mode) THEN
       -- Only nodes born in THIS atomic, owner-signed batch may receive a
       -- second explicitly reviewed scope. Older catalog entries remain closed.
       IF NOT (v_category=ANY(v_created_ids)) THEN
         RAISE EXCEPTION 'BATCH_SEMANTIC_OR_MODE_COLLISION'
         USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END;
       END IF;
       INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
         VALUES(v_category,v_mode,'REVIEWED_BATCH_V1');
     END IF;
    ELSE
     UPDATE private.work_taxonomy_control
      SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
      WHERE singleton RETURNING catalog_version INTO v_version;
     INSERT INTO private.work_taxonomy_categories
       (canonical_key,label,parent_id,state,source,catalog_version)
     VALUES(v_key,v_label,v_parent,'ESTABLISHED','AI_REVIEWED',v_version)
      RETURNING id INTO v_category;
     INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
      VALUES(v_category,v_mode,'REVIEWED_BATCH_V1');
     INSERT INTO private.work_taxonomy_audit
      (action,category_id,normalized_key,catalog_version,source_ref)
      VALUES('AUTO_CREATED',v_category,v_key,v_version,
        'REVIEWED_BATCH_V1:'||p_request_key::text);
     v_created:=v_created+1;
     v_created_ids:=array_append(v_created_ids,v_category);
    END IF;
    v_parent:=v_category;
   END LOOP;
  END IF;
  v_ref:=v_category::text||'|'||v_mode;
  IF v_ref=ANY(v_seen_targets) THEN
    -- Preserve every signed service item. Reuse of one worker capability is
    -- allowed only for distinct safe labels with the SAME existing mode and
    -- handoff; create/extension proposals never receive this exemption.
    IF p_purpose IS DISTINCT FROM 'WORKER_CAPABILITY'
      OR v_action IS DISTINCT FROM 'REUSE_EXISTING'
      OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
      OR NOT private.taxonomy_category_path_valid_v1(v_category)
      OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
        WHERE c.id=v_category AND c.state='ESTABLISHED'
          AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
          AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
            WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
      OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_items)
           WITH ORDINALITY previous(item,ordinal)
        WHERE previous.item->>'categoryId'=v_category::text
          AND previous.item->>'mode'=v_mode
          AND (
            p_plans->(previous.ordinal::integer-1)->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
            OR p_plans->(previous.ordinal::integer-1)->'handoff' IS DISTINCT FROM v_plan->'handoff'
            OR private.taxonomy_risk_triage_v1(previous.item->>'service')
                IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
          ))
    THEN RAISE EXCEPTION 'BATCH_DUPLICATE_CANONICAL_ID' USING errcode='22023'; END IF;
  END IF;
  v_seen_targets:=array_append(v_seen_targets,v_ref);
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
    'service',v_service,'mode',v_mode,'categoryId',v_category));
 END LOOP;
 -- All category changes and ONE receipt share the same DB transaction.
 v_result:=jsonb_build_object('status','COMMITTED','items',v_items,
  'createdCount',v_created,'catalogVersion',v_version,
  'capabilityAuthority','NONE','needRevisionAuthority','NONE',
  'notificationAuthority','NONE','requiresBinding',true);
 INSERT INTO private.work_taxonomy_review_batches_v1
 (owner_account_id,request_key,purpose,source_review_id,review_digest,
  plans_digest,plans,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,
  v_review_digest,v_plans_digest,p_plans,v_version,v_result);
 RETURN v_result;
END $function$;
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
         AND jsonb_array_length(v_review->'classificationCandidates') BETWEEN 1 AND 200)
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
 IF pg_column_size(v_plans)>262144 THEN RETURN v_exact; END IF;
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
      AND jsonb_array_length(v_prior_review->'classificationCandidates') BETWEEN 1 AND 200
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
      THEN batch.plans ELSE '[]'::jsonb END) BETWEEN 1 AND 200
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
CREATE OR REPLACE FUNCTION private.worker_remote_review_ready_v1(p_review jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_exact jsonb;v_plans jsonb;v_plan jsonb;v_service text;v_seen text[]:=ARRAY[]::text[];v_n integer;v_category uuid;v_projection jsonb;v_one jsonb;v_saved_services jsonb;v_profile_id uuid;v_owned uuid;v_source text;v_hints jsonb;
BEGIN
 IF p_review->>'classificationState' IS DISTINCT FROM 'READY'
 OR jsonb_typeof(p_review#>'{profile,skills}') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_review->'reviewedServiceModes') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_review->'classificationCandidates') IS DISTINCT FROM 'array'
 THEN RETURN false; END IF;
 IF jsonb_array_length(p_review->'reviewedServiceModes') NOT BETWEEN 1 AND 200
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'reviewedServiceModes') m
   WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'classificationCandidates') p
   WHERE p?'handoff' AND private.taxonomy_handoff_valid_v1(p->'handoff') IS NOT TRUE)
 THEN RETURN false; END IF;

 -- New catalog work is activation consent only, never an existing capability.
 -- Reuse the exact prepare validator (including source-bound hints and handoff)
 -- instead of introducing a second action/path parser. The Save activation
 -- owner separately checks account/session/revision/digest/expiry atomically.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'classificationCandidates') p
   WHERE p->>'action' IN ('CREATE_CHILD','CREATE_NEW_BRANCH','EXTEND_MODE')) THEN
   IF auth.uid() IS NULL OR p_review->>'accountId' IS DISTINCT FROM auth.uid()::text
     OR jsonb_typeof(p_review->'conversationId') IS DISTINCT FROM 'string'
     OR p_review->>'conversationId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
   THEN RETURN false; END IF;
   v_projection:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',
     p_review#>'{profile,skills}',p_review->'reviewedServiceModes',auth.uid(),
     (p_review->>'conversationId')::uuid);
   -- Activation follows this transaction's own profile writes, so the old
   -- pre-Save source-hash context cannot be re-read here. Preserve only a
   -- separately proven active Save/batch/binding, never supplied JSON alone.
   v_exact:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
     p_review#>'{profile,skills}',p_review->'reviewedServiceModes');
   IF v_exact->>'status' NOT IN ('READY','PENDING_CLASSIFICATION')
      OR p_review->'classificationCatalogVersion' IS DISTINCT FROM
        (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
      OR p_review->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
      OR jsonb_array_length(p_review->'classificationCandidates')<>jsonb_array_length(p_review->'reviewedServiceModes')
   THEN RETURN false; END IF;
   IF v_projection->>'status'='READY'
     AND p_review->'classificationCandidates'=v_projection->'classificationCandidates'
     AND p_review->'reviewedServiceModes'=v_projection->'reviewedServiceModes'
   THEN RETURN true; END IF;
   v_owned:=auth.uid();
   SELECT p.id INTO v_profile_id FROM public.app_profiles p
     WHERE p.account_id=v_owned AND p.kind='WORKER' AND p.id::text=p_review->>'profileId';
   IF v_profile_id IS NULL THEN RETURN false; END IF;
   SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
     INTO v_source FROM private.worker_ai_sessions s WHERE s.account_id=v_owned
       AND s.conversation_id=(p_review->>'conversationId')::uuid;
   SELECT h.proposals INTO v_hints FROM private.work_taxonomy_turn_hints_resolved_v1 h
     WHERE h.purpose='WORKER_CAPABILITY' AND h.account_id=v_owned
       AND h.conversation_id=(p_review->>'conversationId')::uuid AND h.source_fingerprint=v_source
       AND h.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 WITH names AS (
  SELECT skill AS service,private.taxonomy_normalize_v1(skill) AS service_key
  FROM jsonb_array_elements_text(p_review#>'{profile,skills}') n(skill)
  WHERE EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=v_profile_id
    AND p.account_id=v_owned AND p.kind='WORKER' AND p.profile_status='ACTIVE'
    AND (SELECT count(*) FROM unnest(p.skills) saved_skill
      WHERE private.taxonomy_normalize_v1(saved_skill)=private.taxonomy_normalize_v1(skill))=1)
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=v_owned AND s.receipt->>'profileId'=v_profile_id::text
   AND (EXISTS(
    SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m WHERE m.worker_account_id=v_owned
     AND m.active AND m.source_review_id=s.review_id AND m.source_request_key=s.client_request_id))
   AND s.receipt->>'accountId'=v_owned::text AND s.receipt->>'reviewId'=r.id::text
   AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
   AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=v_owned::text
   AND r.envelope->>'reviewId'=r.id::text AND r.envelope->'canAccept'='true'::jsonb
   AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
   AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
     ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')

 ), bound AS (
  SELECT n.service,m.execution_scope AS mode,m.handoff,c.id AS category_id
  FROM names n JOIN private.work_taxonomy_categories c ON c.state='ESTABLISHED'
  JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=c.id AND m.execution_scope=cm.execution_scope
   AND m.worker_account_id=v_owned AND m.active
  JOIN private.work_taxonomy_worker_capabilities cap ON cap.category_id=c.id AND cap.worker_account_id=v_owned
   AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
  JOIN saved s ON s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   AND s.envelope->>'classificationState'='READY'
  JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=v_owned
   AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
   AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   AND b.result->>'status'='BOUND_WORKER_SERVICES' AND b.result->>'workerProfileId'=v_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=v_owned
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'='COMMITTED' AND batch.result->'requiresBinding'='true'::jsonb
   AND batch.catalog_version=b.catalog_version AND batch.plans=s.envelope->'classificationCandidates'
   AND batch.review_digest=s.envelope->>'displayedContentDigest'
   AND jsonb_typeof(batch.plans)='array' AND jsonb_typeof(batch.result->'items')='array'
   AND b.result->'serviceModeCount'=to_jsonb(jsonb_array_length(batch.plans))
   AND jsonb_array_length(batch.result->'items')=jsonb_array_length(batch.plans)
   AND jsonb_array_length(s.envelope->'reviewedServiceModes')=jsonb_array_length(batch.plans)
  WHERE m.execution_scope IN ('ON_SITE','REMOTE')
   AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
    WHERE choice.worker_profile_id=v_profile_id AND choice.worker_account_id=v_owned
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
   )

 ) SELECT coalesce(jsonb_agg(DISTINCT (jsonb_build_object('service',service,'mode',mode,
   'categoryId',category_id)||CASE WHEN handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff)
     ELSE '{}'::jsonb END)),'[]'::jsonb) INTO v_saved_services FROM bound;


   FOR v_plan IN SELECT value FROM jsonb_array_elements(p_review->'classificationCandidates') LOOP
     v_service:=v_plan->>'service';
     IF (SELECT count(*) FROM jsonb_array_elements(p_review->'reviewedServiceModes') m
       WHERE m->>'service'=v_service AND m->>'mode'=v_plan->>'mode')<>1
       OR v_service=ANY(v_seen) THEN RETURN false; END IF;
     v_seen:=array_append(v_seen,v_service);
     v_one:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',jsonb_build_array(v_service),
       jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_plan->>'mode')),v_owned,(p_review->>'conversationId')::uuid);
     IF v_one->>'status'='READY' AND v_one#>'{classificationCandidates,0}'=v_plan THEN CONTINUE; END IF;
     -- No current proposal may be overridden, even when it is invalid or
     -- explicitly clears a previous mode/handoff. Only missing old hints reuse.
     IF v_plan->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
         WHERE private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_service))
       OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_saved_services) saved
         WHERE saved->>'service'=v_service AND saved->>'mode'=v_plan->>'mode'
           AND saved->>'categoryId'=v_plan->>'categoryId'
           AND saved->'handoff' IS NOT DISTINCT FROM v_plan->'handoff')
       OR private.worker_remote_review_ready_v1(p_review||jsonb_build_object(
         'profile',jsonb_build_object('skills',jsonb_build_array(v_service)),
         'reviewedServiceModes',jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_plan->>'mode')),
         'classificationCandidates',jsonb_build_array(v_plan))) IS NOT TRUE
     THEN RETURN false; END IF;
   END LOOP;
   RETURN cardinality(v_seen)=jsonb_array_length(p_review#>'{profile,skills}');
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'classificationCandidates') p
   WHERE p->>'action' IS DISTINCT FROM 'REUSE_EXISTING') THEN RETURN false; END IF;
 -- Only today's complete exact canonical/registered-alias set. User-selected
 -- modes never admit a future category or extend an existing category's scope.
 v_exact:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
   p_review#>'{profile,skills}',p_review->'reviewedServiceModes');
 SELECT jsonb_agg(p.value-'handoff' ORDER BY p.ord) INTO v_plans
 FROM jsonb_array_elements(p_review->'classificationCandidates') WITH ORDINALITY p(value,ord);
 IF v_exact->>'status'='READY'
   AND p_review->'classificationCatalogVersion'=v_exact->'classificationCatalogVersion'
   AND p_review->'classificationCatalogFingerprint'=v_exact->'classificationCatalogFingerprint'
   AND p_review->'reviewedServiceModes'=v_exact->'reviewedServiceModes'
   AND v_plans=v_exact->'classificationCandidates' THEN RETURN true; END IF;

 -- No additional AI authority: complete current signed READY only.
 -- The caller validates the immutable owner/revision/source/digest/expiry
 -- and this helper rechecks the existing exact leaf ID, REMOTE scope, witness,
 -- consented service set and catalog fingerprint. No new/extended category
 -- or global alias is approved here.
 IF p_review->'classificationCatalogVersion' IS DISTINCT FROM
     (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR p_review->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 OR jsonb_array_length(p_review->'classificationCandidates')
    IS DISTINCT FROM jsonb_array_length(p_review#>'{profile,skills}')
 OR jsonb_array_length(p_review->'reviewedServiceModes')
    IS DISTINCT FROM jsonb_array_length(p_review#>'{profile,skills}')
 THEN RETURN false; END IF;
 FOR v_plan IN SELECT value FROM jsonb_array_elements(p_review->'classificationCandidates') LOOP
   IF v_plan->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
     OR v_plan->>'mode' IS DISTINCT FROM 'REMOTE'
     OR jsonb_typeof(v_plan->'service') IS DISTINCT FROM 'string'
     OR length(btrim(v_plan->>'service')) NOT BETWEEN 3 AND 120
     OR v_plan->>'categoryId' IS NULL
     OR char_length(v_plan->>'categoryId') IS DISTINCT FROM 36
     OR v_plan->>'categoryId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
     OR NOT (v_plan ? 'categoryLabel' AND v_plan ? 'categoryParentId')
     OR jsonb_typeof(v_plan->'categoryLabel') IS DISTINCT FROM 'string'
     OR (v_plan ? 'handoff' AND private.taxonomy_handoff_valid_v1(v_plan->'handoff') IS NOT TRUE)
   THEN RETURN false; END IF;
   v_service:=private.taxonomy_normalize_v1(v_plan->>'service');
   IF v_service IS NULL OR v_service=ANY(v_seen)
      OR private.taxonomy_risk_triage_v1(v_plan->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   THEN RETURN false; END IF;
   SELECT count(*) INTO v_n FROM jsonb_array_elements_text(p_review#>'{profile,skills}') s(value)
     WHERE private.taxonomy_normalize_v1(s.value)=v_service;
   IF v_n<>1 THEN RETURN false; END IF;
   SELECT count(*) INTO v_n FROM jsonb_array_elements(p_review->'reviewedServiceModes') m(value)
     WHERE private.taxonomy_normalize_v1(m.value->>'service')=v_service AND m.value->>'mode'='REMOTE';
   IF v_n<>1 THEN RETURN false; END IF;
   v_category:=(v_plan->>'categoryId')::uuid;
   IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope='REMOTE'
      WHERE c.id=v_category AND c.state='ESTABLISHED'
        AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
        AND coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId'
        AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
          WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
        AND private.taxonomy_category_path_valid_v1(c.id))
   THEN RETURN false; END IF;
   v_seen:=array_append(v_seen,v_service);
 END LOOP;
 RETURN cardinality(v_seen)=jsonb_array_length(p_review#>'{profile,skills}');
END; $function$;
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
       THEN jsonb_array_length(w.envelope->'classificationCandidates') BETWEEN 1 AND 200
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
CREATE OR REPLACE FUNCTION private.taxonomy_review_exact_projection_v1(p_purpose text, p_services jsonb, p_service_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_version bigint;v_fingerprint text;v_after text;v_version_after bigint;
 v_item jsonb;v_service text;v_mode text;v_key text;v_identity text;
 v_services text[]:=ARRAY[]::text[];v_modes text[]:=ARRAY[]::text[];
 v_refs text[]:=ARRAY[]::text[];v_plan jsonb;v_results jsonb:='[]'::jsonb;
 v_visible jsonb:='[]'::jsonb;v_reviewed_modes jsonb:='[]'::jsonb;
 v_category uuid;v_matches integer;v_idx integer;v_service_key text;v_scope_count integer;
 v_status text:='READY';
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE')
    OR jsonb_typeof(p_services) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_services) NOT BETWEEN 1 AND 100
    OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 200
    OR pg_column_size(p_services)>32768 OR pg_column_size(p_service_modes)>65536 THEN
   v_status:='REVIEW_REQUIRED';
 ELSE
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_services) LOOP
     IF jsonb_typeof(v_item) <> 'string'
       OR char_length(btrim(v_item#>>'{}')) NOT BETWEEN 3 AND 120
       OR v_item#>>'{}' ~ '[[:cntrl:]<>]' THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_key:=private.taxonomy_normalize_v1(v_item#>>'{}');
     IF v_key=ANY(v_services) OR char_length(v_key) NOT BETWEEN 3 AND 160 THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_services:=array_append(v_services,v_key);
   END LOOP;
   IF p_purpose='NEED_SERVICE' AND jsonb_array_length(p_services)<>1 THEN
     v_status:='REVIEW_REQUIRED';
   END IF;
 END IF;
 IF v_status='READY' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     IF jsonb_typeof(v_item)<>'object'
       OR NOT(v_item ?& array['service','mode'])
       OR (SELECT count(*) FROM jsonb_object_keys(v_item))<>2
       OR jsonb_typeof(v_item->'service')<>'string'
       OR jsonb_typeof(v_item->'mode')<>'string'
       OR (v_item->>'mode') NOT IN('ON_SITE','REMOTE') THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_key:=private.taxonomy_normalize_v1(v_item->>'service');
     v_mode:=v_item->>'mode';
     v_identity:=v_key||'|'||v_mode;
     IF NOT(v_key=ANY(v_services)) OR v_identity=ANY(v_modes) THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_modes:=array_append(v_modes,v_identity);
     v_service:=(
       SELECT x.value#>>'{}' FROM jsonb_array_elements(p_services) AS x(value)
       WHERE private.taxonomy_normalize_v1(x.value#>>'{}')=v_key LIMIT 1);
     v_visible:=v_visible||jsonb_build_array(
       jsonb_build_object('service',v_service,'mode',v_mode));
   END LOOP;
   IF p_purpose='NEED_SERVICE' AND jsonb_array_length(v_visible)<>1 THEN
     v_status:='REVIEW_REQUIRED';
   END IF;
   IF EXISTS (SELECT 1 FROM unnest(v_services) AS s(value)
       WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_visible) AS m(value)
        WHERE private.taxonomy_normalize_v1(m.value->>'service')=s.value)) THEN
     v_status:='SERVICE_MODE_CONFIRMATION_REQUIRED';
   END IF;
 END IF;
 IF v_status='READY' THEN
   SELECT catalog_version INTO v_version
     FROM private.work_taxonomy_control WHERE singleton=true;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   IF v_version IS NULL OR v_fingerprint IS NULL THEN v_status:='CATALOG_UNAVAILABLE'; END IF;
 END IF;
 IF v_status='READY' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(v_visible) LOOP
     v_service:=v_item->>'service';
     v_mode:=v_item->>'mode';
     v_key:=private.taxonomy_normalize_v1(v_service);
     -- Only the server's established canonical identity / stored aliases.
     -- Any semantic relation, parent or AI confidence is NOT an identity.
     SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_matches,v_category
       FROM private.work_taxonomy_categories c
       JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
       WHERE c.state='ESTABLISHED' AND m.execution_scope=v_mode
         AND (c.canonical_key=v_key OR EXISTS(
           SELECT 1 FROM private.work_taxonomy_aliases a
           WHERE a.category_id=c.id AND a.normalized_key=v_key));
     IF v_matches<>1 THEN v_status:='PENDING_CLASSIFICATION';EXIT; END IF;
     v_identity:=v_category::text||'|'||v_mode;
     IF v_identity=ANY(v_refs) THEN
       -- Multiple distinct human offers may resolve to one existing worker
       -- capability. Keep each original label, with independent risk checks.
       -- Literal duplicates were already rejected in v_services/v_modes.
       IF p_purpose IS DISTINCT FROM 'WORKER_CAPABILITY'
         OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
         OR NOT private.taxonomy_category_path_valid_v1(v_category)
         OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
           WHERE c.id=v_category AND c.state='ESTABLISHED'
             AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
             AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
               WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
         OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) previous(plan)
           WHERE previous.plan->>'categoryId'=v_category::text AND previous.plan->>'mode'=v_mode
             AND private.taxonomy_risk_triage_v1(previous.plan->>'service')
                 IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
       THEN v_status:='REVIEW_REQUIRED';EXIT; END IF;
     END IF;
     v_refs:=array_append(v_refs,v_identity);
     v_plan:=jsonb_build_object(
       'action','REUSE_EXISTING','service',v_service,'mode',v_mode,
       'categoryId',v_category,'catalogVersion',v_version,
       'reason','Verified existing canonical identity or registered server alias');
     v_results:=v_results||jsonb_build_array(v_plan);
   END LOOP;
 END IF;
 IF v_status='READY' THEN
   SELECT catalog_version INTO v_version_after FROM private.work_taxonomy_control WHERE singleton=true;
   v_after:=private.taxonomy_admission_fingerprint_v1();
   IF v_version IS DISTINCT FROM v_version_after OR v_fingerprint IS DISTINCT FROM v_after THEN
     v_status:='STALE_CATALOG';
   END IF;
 END IF;
 IF v_status<>'READY' THEN
   -- An incomplete projection cannot produce a half-authoritative subset.
   RETURN jsonb_build_object('status',v_status,'classificationCandidates','[]'::jsonb,
     'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
     'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
 END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN v_reviewed_modes:=v_visible; END IF;
 RETURN jsonb_build_object('status','READY','classificationCandidates',v_results,
   'reviewedServiceModes',v_reviewed_modes,'visibleServices',v_visible,
   'classificationCatalogVersion',v_version,
   'classificationCatalogFingerprint',v_fingerprint);
END $function$;
ALTER TABLE private.work_taxonomy_gemini_turn_hints_v1 DROP CONSTRAINT work_taxonomy_gemini_turn_hints_v1_proposals_check,
 ADD CONSTRAINT work_taxonomy_gemini_turn_hints_v1_proposals_check CHECK (((jsonb_typeof(proposals) = 'array'::text) AND ((jsonb_array_length(proposals) >= 1) AND (jsonb_array_length(proposals) <= 200))));
ALTER TABLE private.worker_ai_sessions DROP CONSTRAINT worker_ai_sessions_provider_capacity_draft_check,
 ADD CONSTRAINT worker_ai_sessions_provider_capacity_draft_check CHECK (((jsonb_typeof(provider_capacity_draft) = 'array'::text) AND (jsonb_array_length(provider_capacity_draft) <= 100)));
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)'::regprocedure)) IS DISTINCT FROM '0ac039217f4692ce675233d7480f433e'
  OR md5(pg_get_functiondef('private.worker_provider_capacity_bind_review_v1()'::regprocedure)) IS DISTINCT FROM 'e737cc5f1e5de27ed03e13774b6ca9db'
  OR md5(pg_get_functiondef('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '532159976e143d0941ea0b1ee2dd5782'
  OR md5(pg_get_functiondef('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'::regprocedure)) IS DISTINCT FROM '296577b94323e11406d65710dea1ad5f'
  OR md5(pg_get_functiondef('rpc_worker_service_from_application(uuid,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM 'c359f3bf0aee5c952de3709ad2594773'
  OR md5(pg_get_functiondef('rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM '3a02c8c8f1def22771c6f3cd286a02da'
  OR md5(pg_get_functiondef('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'::regprocedure)) IS DISTINCT FROM '7e8342ceb347cd2c8cdf306c604c4f1a'
  OR md5(pg_get_functiondef('private.complete_worker_profile_v1(uuid,uuid,text)'::regprocedure)) IS DISTINCT FROM '4dbada8bbc999df7e0a9e59ce28ebaa8'
  OR md5(pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure)) IS DISTINCT FROM '2d2a9d7d2cd5d7f87261813b29079c9e'
  OR md5(pg_get_functiondef('private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'aa7ee90cb088dbfe4accbdf9e1369195'
  OR md5(pg_get_functiondef('rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)'::regprocedure)) IS DISTINCT FROM '6d95758b29dfa60609df13d0f93a83f1'
  OR md5(pg_get_functiondef('private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM 'f5f9dc734a84857c0bbf5876254823c8'
  OR md5(pg_get_functiondef('rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM '45ddedf5c5d76c0d1b76a872ecd1ce6d'
  OR md5(pg_get_functiondef('rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'::regprocedure)) IS DISTINCT FROM '6219f1a3be192e34507e20ee8a5983a7'
  OR md5(pg_get_functiondef('rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM '849ab0e7a7234886df50419867e7db93'
  OR md5(pg_get_functiondef('rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM 'a3c9dc7734dab385d4d538d8ad69d8d0'
  OR md5(pg_get_functiondef('private.taxonomy_queue_review_after_save_v1()'::regprocedure)) IS DISTINCT FROM 'e61e90495ac0c7c697b9a2c00aa8aecf'
  OR md5(pg_get_functiondef('rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM '7b11d5a60d017ec429be734c0ed8822f'
  OR md5(pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure)) IS DISTINCT FROM '9fcec389546775370e140dbe59956fe3'
  OR md5(pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'b6246dd26565fe881ac1c2380adfa20d'
  OR md5(pg_get_functiondef('private.worker_remote_only_activation_ready_v1(uuid,text[])'::regprocedure)) IS DISTINCT FROM '69a4a262b11ea8ab528851d683c556bc'
  OR md5(pg_get_functiondef('private.worker_remote_review_ready_v1(jsonb)'::regprocedure)) IS DISTINCT FROM '131796d67f0451c68760806e6b385a2b'
  OR md5(pg_get_functiondef('rpc_taxonomy_reconcile_reviewed_outbox_service(integer)'::regprocedure)) IS DISTINCT FROM '96bedd5d6c8ea959d2346c299adb93f7'
  OR md5(pg_get_functiondef('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '094cfe33485fb920faa2ced366d458c5'
 THEN RAISE EXCEPTION 'WORKER_SERVICE_LIMIT_POSTIMAGE_MISMATCH'; END IF;
END $post$;
DO $cpost$ BEGIN
 IF (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='work_taxonomy_gemini_turn_hints_v1_proposals_check' AND conrelid='private.work_taxonomy_gemini_turn_hints_v1'::regclass) IS DISTINCT FROM 'CHECK (((jsonb_typeof(proposals) = ''array''::text) AND ((jsonb_array_length(proposals) >= 1) AND (jsonb_array_length(proposals) <= 200))))'
  OR (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='worker_ai_sessions_provider_capacity_draft_check' AND conrelid='private.worker_ai_sessions'::regclass) IS DISTINCT FROM 'CHECK (((jsonb_typeof(provider_capacity_draft) = ''array''::text) AND (jsonb_array_length(provider_capacity_draft) <= 100)))'
 THEN RAISE EXCEPTION 'WORKER_SERVICE_LIMIT_CONSTRAINT_POSTIMAGE_MISMATCH'; END IF;
END $cpost$;
COMMIT;
