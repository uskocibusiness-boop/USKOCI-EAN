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
END $function$
