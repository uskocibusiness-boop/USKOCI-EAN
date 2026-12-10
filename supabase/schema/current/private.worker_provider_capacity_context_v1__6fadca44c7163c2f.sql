CREATE OR REPLACE FUNCTION private.worker_provider_capacity_context_v1(a uuid, c uuid, modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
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
END $function$
