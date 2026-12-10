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
END $function$
