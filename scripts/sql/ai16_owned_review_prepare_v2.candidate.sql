-- Consolidated owned review preparation. Candidate only; not a migration.
-- Apply AFTER AI12 cleanup and the existing V2 completion/catalog/Save helpers.
BEGIN;
DO $ai16_review_source_only$ BEGIN RAISE EXCEPTION 'AI16_REVIEW_INTEGRAL_REVIEW_REQUIRED'; END $ai16_review_source_only$;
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
COMMIT;
