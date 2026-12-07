-- Integrated owned NEED acceptance / publication and legacy outbox fence.
-- Source-only until complete Prepare, Edge, catalog cutover, readback, Discovery,
-- dispatch, application/agreement mode, and integration qualification.
BEGIN;
DO $ai16_source_only$ BEGIN RAISE EXCEPTION 'AI16_INTEGRAL_REVIEW_REQUIRED'; END $ai16_source_only$;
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
COMMIT;
