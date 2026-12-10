CREATE OR REPLACE FUNCTION private.taxonomy_need_classification_digest_v2(p_account_id uuid, p_conversation_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH facts AS MATERIALIZED (
   SELECT f.fact_key,f.fact_value FROM public.ai_structured_facts f
   WHERE f.account_id=p_account_id AND f.conversation_id=p_conversation_id
     AND f.superseded_at IS NULL AND f.status<>'UNKNOWN'
     AND f.fact_key IN ('need.category','need.task_geography','need.handoff')
 ), scope AS (
   SELECT CASE
     WHEN g.fact_value?'acceptsRemote' AND jsonb_typeof(g.fact_value->'acceptsRemote') IS DISTINCT FROM 'boolean' THEN NULL
     WHEN g.fact_value->'acceptsRemote'='true'::jsonb THEN
       CASE WHEN g.fact_value->>'mode' IN ('STATIONARY','AREA_BASED') THEN 'BOTH' END
     ELSE private.taxonomy_execution_scope_v1(g.fact_value->>'mode') END AS mode
   FROM facts g WHERE g.fact_key='need.task_geography'
 )
 SELECT encode(extensions.digest(jsonb_build_object(
   'service',(SELECT fact_value FROM facts WHERE fact_key='need.category'),
   'mode',(SELECT mode FROM scope),
   'handoff',CASE WHEN (SELECT mode FROM scope) IN ('REMOTE','BOTH')
     THEN (SELECT fact_value FROM facts WHERE fact_key='need.handoff') END
 )::text,'sha256'),'hex');
$function$
