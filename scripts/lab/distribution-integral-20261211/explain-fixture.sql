-- The generator PREPAREs the exact canonical batch SQL body as a generic plan.
-- Diagnostic only: SET LOCAL rolls back; PREPARE is explicitly deallocated
-- on both the success and exception paths because it is session scoped.
SET LOCAL plan_cache_mode='force_generic_plan';
DO $m02_explain$
DECLARE scalar_plan jsonb; all_plan jsonb; summaries jsonb;
BEGIN
 EXECUTE 'EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) EXECUTE m02_taxonomy_explain(md5(''m02-bench-need'')::uuid,ARRAY[md5(''m02-bench-account-1'')::uuid],''ON_SITE'')' INTO scalar_plan;
 EXECUTE 'EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) EXECUTE m02_taxonomy_explain(md5(''m02-bench-need'')::uuid,NULL,''ON_SITE'')' INTO all_plan;
 WITH RECURSIVE nodes(kind,doc) AS (
  SELECT 'scalar',scalar_plan->0->'Plan' UNION ALL SELECT 'all',all_plan->0->'Plan'
  UNION ALL SELECT n.kind,p.value FROM nodes n CROSS JOIN LATERAL jsonb_array_elements(coalesce(n.doc->'Plans','[]'::jsonb)) p
 ), compact AS (
  SELECT kind,jsonb_build_object('node',doc->>'Node Type','relation',doc->>'Relation Name','index',doc->>'Index Name',
   'estimatedRows',doc->'Plan Rows','actualRows',doc->'Actual Rows','loops',doc->'Actual Loops',
   'actualTotalMs',doc->'Actual Total Time','filterRemoved',doc->'Rows Removed by Filter',
   'joinRemoved',doc->'Rows Removed by Join Filter','tempReadBlocks',doc->'Temp Read Blocks','tempWrittenBlocks',doc->'Temp Written Blocks') node
  FROM nodes WHERE coalesce((doc->>'Actual Total Time')::numeric,0)>=1
   OR coalesce((doc->>'Plan Rows')::numeric,0)>=10000
 ) SELECT jsonb_build_object('scalarExecutionMs',scalar_plan->0->'Execution Time',
  'scalarPlanningMs',scalar_plan->0->'Planning Time','allExecutionMs',all_plan->0->'Execution Time',
  'allPlanningMs',all_plan->0->'Planning Time','costlyNodes',coalesce(jsonb_agg(jsonb_build_object('scope',kind,'plan',node)),'[]'::jsonb)) INTO summaries FROM compact;
 UPDATE m02_bench_result SET result=result||jsonb_build_object('taxonomyGenericPlan',summaries);
 DEALLOCATE m02_taxonomy_explain;
EXCEPTION WHEN OTHERS THEN
 DEALLOCATE m02_taxonomy_explain;
 RAISE;
END $m02_explain$;
