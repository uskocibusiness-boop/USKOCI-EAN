-- SOURCE ONLY. Requires mixed foundation and immutable application scope.
BEGIN;
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $checked$
DECLARE target regprocedure:=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'); original jsonb;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.provolatile='s' AND p.prosecdef=false
 AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM '4b0731463bc0efc2ccdc8123a8a52f19' THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PREIMAGE_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION private.worker_provider_capacity_review_v1(a uuid, c uuid, doc jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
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
   SELECT coalesce(explicit.value,jsonb_build_object('service',name,'categoryId',d.category_id,'capacity',d.capacity,'previousRevision',d.revision))
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.work_taxonomy_categories category ON category.id=task.category_id AND category.label=name
   LEFT JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
     AND snap.provider_capacity_category_id=task.category_id AND snap.worker_profile_id=ses.profile_id
   LEFT JOIN private.provider_capacity_declarations_v1 d ON d.account_id=a AND d.category_id=task.category_id
     AND d.revision=snap.provider_capacity_revision AND d.capacity=snap.provider_capacity
   LEFT JOIN LATERAL (SELECT value FROM jsonb_array_elements(ses.provider_capacity_draft) WHERE value->>'service'=name
     AND value->>'categoryId'=task.category_id::text AND value->>'capacity' IN ('PRIVATE','BUSINESS') LIMIT 1) explicit ON true
   WHERE ses.account_id=a AND ses.conversation_id=c AND task.category_id::text=cat
    AND (explicit.value IS NOT NULL OR d.capacity IN ('PRIVATE','BUSINESS'))
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'reason' LIKE 'APPLICATION_SERVICE:%') BETWEEN 1 AND 2
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=name AND p->>'categoryId'=cat AND p->>'action'='REUSE_EXISTING'
       AND p->>'reason'='APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text
       AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
         WHERE m.category_id=task.category_id AND m.execution_scope=p->>'mode'))
    AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'reason' LIKE 'APPLICATION_SERVICE:%' AND
       (p->>'service' IS DISTINCT FROM name OR p->>'categoryId' IS DISTINCT FROM cat
        OR p->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
        OR p->>'reason' IS DISTINCT FROM 'APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text
        OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
          WHERE m.category_id=task.category_id AND m.execution_scope=p->>'mode')))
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
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'APPLICATION_SERVICE_METADATA_DRIFT'; END IF;
END $checked$;

CREATE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text)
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
  allowed text[]; chosen text[]; reviewed text[]; requested_scope text; targets jsonb; v_capacity text; v_capacity_revision integer; v_draft jsonb;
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
  -- Null is the compatibility call from the old single-mode client. The new
  -- passive read sends an empty array; a prepare must carry the explicit choice.
  IF p_execution_modes IS NOT NULL THEN
    IF (p_prepare AND cardinality(p_execution_modes) NOT BETWEEN 1 AND 2)
       OR (NOT p_prepare AND cardinality(p_execution_modes)<>0)
       OR EXISTS(SELECT 1 FROM unnest(p_execution_modes) m WHERE m IS NULL OR m NOT IN ('ON_SITE','REMOTE'))
       OR cardinality(p_execution_modes)<>(SELECT count(DISTINCT m) FROM unnest(p_execution_modes) m)
    THEN RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING errcode='22023'; END IF;
    chosen:=ARRAY(SELECT m FROM unnest(p_execution_modes) m ORDER BY m);
  END IF;
  IF (p_execution_modes IS NULL OR NOT p_prepare) AND (p_provider_capacity IS NOT NULL OR p_expected_capacity_revision IS NOT NULL OR p_expected_category_id IS NOT NULL OR p_expected_service_label IS NOT NULL) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING errcode='22023'; END IF;
  IF p_prepare AND p_execution_modes IS NOT NULL AND (coalesce(p_provider_capacity,'') NOT IN ('PRIVATE','BUSINESS') OR p_expected_capacity_revision IS NULL OR p_expected_capacity_revision<0) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_CAPACITY_REQUIRED' USING errcode='22023'; END IF;
  IF p_prepare AND p_execution_modes IS NOT NULL AND (p_expected_category_id IS NULL OR p_expected_service_label IS NULL OR btrim(p_expected_service_label)='' OR length(p_expected_service_label)>120) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING errcode='22023'; END IF;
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
  -- Bind the current canonical identity before even reusing a prepared review.
  IF p_prepare AND p_execution_modes IS NOT NULL AND (task.category_id IS DISTINCT FROM p_expected_category_id OR NOT EXISTS(
    SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=task.category_id AND c.state='ESTABLISHED' AND c.label=p_expected_service_label)) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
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
      SELECT coalesce(jsonb_agg(value ORDER BY value->>'mode'),'[]'::jsonb) INTO targets
        FROM jsonb_array_elements(review.envelope->'classificationCandidates') WHERE value->>'reason'=marker;
      reviewed:=ARRAY(SELECT value->>'mode' FROM jsonb_array_elements(targets));
      IF cardinality(reviewed) NOT BETWEEN 1 AND 2 OR
        (p_execution_modes IS NULL AND cardinality(reviewed)<>1) OR
        (p_prepare AND p_execution_modes IS NOT NULL AND (chosen IS DISTINCT FROM reviewed OR NOT EXISTS(
        SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedProviderCapacities') cap
        WHERE cap->>'categoryId'=task.category_id::text AND cap->>'capacity'=p_provider_capacity
          AND cap->'previousRevision'=to_jsonb(p_expected_capacity_revision))))
      THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409'; END IF;
      IF p_prepare AND p_execution_modes IS NOT NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements(targets) plan WHERE plan->>'categoryId' IS DISTINCT FROM p_expected_category_id::text OR plan->>'categoryLabel' IS DISTINCT FROM p_expected_service_label OR plan->>'service' IS DISTINCT FROM p_expected_service_label) THEN
        RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
      target:=targets->0;
      IF p_execution_modes IS NOT NULL THEN result:=result||jsonb_build_object('selectedModes',to_jsonb(reviewed)); END IF;
      IF target IS NULL THEN
        RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409';
      END IF;
      SELECT * INTO saved FROM private.worker_ai_saves WHERE account_id=aid AND review_id=review.id;
      IF FOUND THEN
        -- Save is not yet a capability. Only its current exact binder/mode is confirmation.
        state:=CASE WHEN NOT EXISTS(SELECT 1 FROM jsonb_array_elements(targets) selected(plan) WHERE NOT EXISTS(
          SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
          JOIN private.work_taxonomy_worker_capabilities cap
            ON cap.worker_account_id=m.worker_account_id AND cap.category_id=m.category_id
          JOIN private.work_taxonomy_worker_bindings_v1 b
            ON b.owner_account_id=m.worker_account_id AND b.source_review_id=m.source_review_id
            AND b.request_key=m.source_request_key AND b.profile_id=profile.id
          JOIN private.work_taxonomy_categories c ON c.id=m.category_id
          JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
          WHERE m.worker_account_id=aid AND m.category_id=(selected.plan->>'categoryId')::uuid
            AND m.execution_scope=selected.plan->>'mode' AND m.active AND NOT cap.excluded
            AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at
            AND cap.updated_at<=m.confirmed_at AND b.bound_at=m.confirmed_at
            AND m.source_review_id=review.id AND m.source_request_key=saved.client_request_id
            AND b.result->>'status'='BOUND_WORKER_SERVICES'
            AND c.state='ESTABLISHED' AND c.label=selected.plan->>'categoryLabel'
            AND to_jsonb(c.parent_id) IS NOT DISTINCT FROM nullif(selected.plan->'categoryParentId','null'::jsonb)
            AND private.taxonomy_category_path_valid_v1(c.id)
            AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
            AND m.handoff IS NOT DISTINCT FROM selected.plan->'handoff'
            AND selected.plan->>'service'=ANY(profile.skills)
            AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
              WHERE choice.worker_profile_id=profile.id AND choice.worker_account_id=aid
                AND m.execution_scope=ANY(choice.modes) AND choice.confirmed_at IS NOT NULL)
        )) THEN 'CONFIRMED' WHEN EXISTS(SELECT 1 FROM private.worker_ai_saves newer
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
  SELECT snap.execution_scope INTO scope FROM private.response_application_snapshots snap
    WHERE snap.response_id=application.id AND snap.response_version=application.current_version;
  IF scope IS NULL AND NOT task.accepts_remote THEN
    scope:=CASE task.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
      WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
      WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' END;
  END IF;
  IF scope IS NULL OR NOT coalesce(scope=ANY(private.need_execution_scopes_v1(task.execution_location_mode,task.accepts_remote)),false)
    OR (p_prepare AND p_execution_modes IS NULL AND task.accepts_remote)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING errcode='22023'; END IF;
  SELECT * INTO category FROM private.work_taxonomy_categories WHERE id=task.category_id;
  IF NOT FOUND OR category.state<>'ESTABLISHED' OR scope IS NULL
    OR NOT private.taxonomy_category_path_valid_v1(category.id)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.parent_id=category.id AND c.state='ESTABLISHED')
    OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=category.id AND m.execution_scope=scope)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;

  IF p_prepare AND p_execution_modes IS NOT NULL AND (category.id IS DISTINCT FROM p_expected_category_id OR category.label IS DISTINCT FROM p_expected_service_label) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;

  -- Existing service means no offer, even if the task has a different mode.
  -- The original area is preserved; adding a new area remains in JA MOGU.
  IF EXISTS(SELECT 1 FROM private.provider_service_categories_v1(aid) c WHERE c.category_id=task.category_id) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING errcode='22023';
  END IF;
  SELECT d.capacity INTO v_capacity FROM private.response_application_snapshots snap
    JOIN private.provider_capacity_declarations_v1 d ON d.account_id=aid AND d.category_id=task.category_id
      AND d.revision=snap.provider_capacity_revision AND d.capacity=snap.provider_capacity
    WHERE snap.response_id=application.id AND snap.response_version=application.current_version
      AND snap.worker_profile_id=profile.id AND snap.provider_capacity_category_id=task.category_id
      AND d.capacity IN ('PRIVATE','BUSINESS')
      AND d.revision=(SELECT max(latest.revision) FROM private.provider_capacity_declarations_v1 latest
        WHERE latest.account_id=aid AND latest.category_id=task.category_id)
;
  SELECT coalesce(max(revision),0) INTO v_capacity_revision FROM private.provider_capacity_declarations_v1 WHERE account_id=aid AND category_id=task.category_id;
  IF p_execution_modes IS NULL AND v_capacity IS NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409'; END IF;
  allowed:=ARRAY(SELECT m.execution_scope FROM private.work_taxonomy_category_modes m
    WHERE m.category_id=category.id AND m.execution_scope IN ('ON_SITE','REMOTE') ORDER BY m.execution_scope);
  IF NOT p_prepare THEN
    RETURN result||jsonb_build_object('state','NONE')||CASE WHEN p_execution_modes IS NULL THEN '{}'::jsonb
      ELSE jsonb_build_object('offer',jsonb_build_object('service',category.label,'categoryId',category.id,
        'modes',to_jsonb(allowed),'providerCapacity',v_capacity,'capacityRevision',v_capacity_revision)) END;
  END IF;
  IF p_execution_modes IS NULL THEN chosen:=ARRAY[scope];
  ELSE
    IF p_expected_capacity_revision IS DISTINCT FROM v_capacity_revision OR (v_capacity IS NOT NULL AND p_provider_capacity IS DISTINCT FROM v_capacity) THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING errcode='PT409'; END IF;
    v_capacity:=p_provider_capacity;
  END IF;
  IF NOT coalesce(allowed @> chosen,false) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING errcode='22023'; END IF;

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
  IF v_capacity_revision IS DISTINCT FROM (SELECT coalesce(max(revision),0) FROM private.provider_capacity_declarations_v1 WHERE account_id=aid AND category_id=task.category_id) THEN
    RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING errcode='PT409'; END IF;
  -- Re-read the actual canonical label/modes after acquiring the existing locks.
  -- A renamed/retired category must not yield a review for the old offer.
  IF (p_execution_modes IS NOT NULL AND (task.category_id IS DISTINCT FROM p_expected_category_id OR category.label IS DISTINCT FROM p_expected_service_label))
    OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=task.category_id
      AND c.state='ESTABLISHED' AND c.label=category.label
      AND private.taxonomy_category_path_valid_v1(c.id)
      AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
    OR allowed IS DISTINCT FROM ARRAY(SELECT m.execution_scope FROM private.work_taxonomy_category_modes m
      WHERE m.category_id=task.category_id AND m.execution_scope IN ('ON_SITE','REMOTE') ORDER BY m.execution_scope)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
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
    SELECT coalesce(jsonb_agg(value ORDER BY value->>'mode'),'[]'::jsonb) INTO targets
      FROM jsonb_array_elements(review.envelope->'classificationCandidates') WHERE value->>'reason'=marker;
    reviewed:=ARRAY(SELECT value->>'mode' FROM jsonb_array_elements(targets));
    IF cardinality(reviewed) NOT BETWEEN 1 AND 2 OR
      (p_execution_modes IS NULL AND cardinality(reviewed)<>1) OR
      (p_prepare AND p_execution_modes IS NOT NULL AND (chosen IS DISTINCT FROM reviewed OR NOT EXISTS(
        SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedProviderCapacities') cap
        WHERE cap->>'categoryId'=task.category_id::text AND cap->>'capacity'=p_provider_capacity
          AND cap->'previousRevision'=to_jsonb(p_expected_capacity_revision))))
    THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING errcode='PT409'; END IF;
    IF p_prepare AND p_execution_modes IS NOT NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements(targets) plan WHERE plan->>'categoryId' IS DISTINCT FROM p_expected_category_id::text OR plan->>'categoryLabel' IS DISTINCT FROM p_expected_service_label OR plan->>'service' IS DISTINCT FROM p_expected_service_label) THEN
        RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
    target:=targets->0;
    IF p_execution_modes IS NOT NULL THEN result:=result||jsonb_build_object('selectedModes',to_jsonb(reviewed)); END IF;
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
  -- This flow adds only a missing canonical category, not a second alias.
  IF existing_service IS NOT NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING errcode='22023'; END IF;
  v_service:=category.label;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(services) s
    WHERE s->>'categoryId'=category.id::text AND (s->>'mode')=ANY(chosen)) THEN
    -- Roll back a newly opened empty draft as well. No profile mutation is needed.
    RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING errcode='22023';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') old(service)
    WHERE private.taxonomy_normalize_v1(old.service)=private.taxonomy_normalize_v1(v_service)) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;
  IF 'ON_SITE'=ANY(chosen) AND jsonb_array_length(coalesce(initial->'workAreas','[]'::jsonb))=0
    AND char_length(btrim(coalesce(initial#>>'{location,city}','')))<2 THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_AREA_REQUIRED' USING errcode='PT409';
  END IF;
  SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=task.id;
  -- A physical application cannot imply a remote delivery arrangement.
  IF scope<>'REMOTE' THEN handoff:=NULL; END IF;
  IF handoff IS NOT NULL AND NOT private.taxonomy_handoff_valid_v1(handoff) THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
  END IF;
  initial:=jsonb_set(initial,'{skills}',(initial->'skills')||to_jsonb(v_service));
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
  FOREACH requested_scope IN ARRAY chosen LOOP
    services:=services||jsonb_build_array(jsonb_build_object('service',v_service,'mode',requested_scope,'categoryId',category.id)
      ||CASE WHEN requested_scope<>'REMOTE' OR handoff IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('handoff',handoff) END);
  END LOOP;
  FOR item IN SELECT value FROM jsonb_array_elements(services) LOOP
    SELECT * INTO category FROM private.work_taxonomy_categories WHERE id=(item->>'categoryId')::uuid;
    IF NOT FOUND OR category.state<>'ESTABLISHED' OR NOT private.taxonomy_category_path_valid_v1(category.id)
      OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=category.id AND m.execution_scope=item->>'mode')
      OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.parent_id=category.id AND c.state='ESTABLISHED') THEN
      RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
    END IF;
    IF category.id=task.category_id AND category.label IS DISTINCT FROM v_service THEN
      RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409'; END IF;
    target:=jsonb_build_object('action','REUSE_EXISTING','service',item->>'service','mode',item->>'mode',
      'categoryId',category.id,'categoryLabel',category.label,'categoryParentId',category.parent_id,
      'catalogVersion',version,'reason',CASE WHEN category.id=task.category_id AND (item->>'mode')=ANY(chosen)
        THEN marker ELSE 'PRESERVE_CONFIRMED_SERVICE' END)
      ||CASE WHEN item ? 'handoff' THEN jsonb_build_object('handoff',item->'handoff') ELSE '{}'::jsonb END;
    plans:=plans||jsonb_build_array(target);
    modes:=modes||jsonb_build_array(jsonb_build_object('service',item->>'service','mode',item->>'mode'));
  END LOOP;
  IF jsonb_array_length(plans)>24 OR pg_column_size(plans)>16000
    OR fingerprint IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1() THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING errcode='PT409';
  END IF;
  SELECT coalesce(jsonb_agg(value),'[]'::jsonb) INTO v_draft FROM jsonb_array_elements(session.provider_capacity_draft) WHERE value->>'service'<>v_service;
  v_draft:=v_draft||jsonb_build_array(jsonb_build_object('service',v_service,'categoryId',task.category_id,'capacity',v_capacity,'previousRevision',v_capacity_revision));
  UPDATE private.worker_ai_sessions SET candidate=initial,provider_capacity_draft=v_draft,revision=revision+1
    WHERE conversation_id=cid AND (candidate IS DISTINCT FROM initial OR provider_capacity_draft IS DISTINCT FROM v_draft);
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
  SELECT value INTO target FROM jsonb_array_elements(plans) WHERE value->>'reason'=marker ORDER BY value->>'mode' LIMIT 1;
  IF p_execution_modes IS NOT NULL THEN result:=result||jsonb_build_object('selectedModes',to_jsonb(chosen)); END IF;
  RETURN result||jsonb_build_object('state','READY','service',v_service,'mode',target->>'mode',
    'categoryId',task.category_id,'handoff',target->'handoff','review',doc);
END $function$;
REVOKE ALL ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text) TO authenticated;
DO $checked$
DECLARE target regprocedure:=to_regprocedure('public.rpc_worker_service_from_application(uuid, uuid, uuid, integer, boolean)'); original jsonb;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
 AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.provolatile='v' AND p.prosecdef=true
 AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM '191026e80e1d380e455d16580e54342c' THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PREIMAGE_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_worker_service_from_application(p_expected_user_id,p_application_id,p_worker_profile_id,p_expected_application_version,p_prepare,NULL::text[],NULL::text,NULL::integer,NULL::uuid,NULL::text);
END;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'APPLICATION_SERVICE_METADATA_DRIFT'; END IF;
END $checked$;

COMMIT;
