CREATE OR REPLACE FUNCTION private.taxonomy_preserve_review_handoff_v1(p jsonb, account_id uuid, conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE context jsonb;plans jsonb:='[]';plan jsonb;saved jsonb;
BEGIN
 IF p->>'status' IS DISTINCT FROM 'READY' THEN RETURN p; END IF;
 context:=private.worker_ai_service_mode_context_v1(account_id,conversation_id);
 FOR plan IN SELECT value FROM jsonb_array_elements(p->'classificationCandidates') LOOP
  IF plan->>'mode'='REMOTE' AND NOT(plan ? 'handoff') THEN
   SELECT value INTO saved FROM jsonb_array_elements(context->'savedServices')
    WHERE value->>'categoryId'=plan->>'categoryId' AND value->>'mode'=plan->>'mode';
   IF saved ? 'handoff' THEN plan:=plan||jsonb_build_object('handoff',saved->'handoff'); END IF;
  END IF;
  plans:=plans||jsonb_build_array(plan);
 END LOOP;
 RETURN p||jsonb_build_object('classificationCandidates',plans);
END $function$
