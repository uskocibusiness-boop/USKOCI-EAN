CREATE TEMP TABLE m02_whole_fit_plan(plan jsonb) ON COMMIT DROP;
DO $m02opt_explain$
DECLARE sql_body text;plan jsonb;
BEGIN
 SELECT prosrc INTO STRICT sql_body FROM pg_proc WHERE oid='private.worker_need_fit_batch_v1(uuid,uuid[])'::regprocedure;
 sql_body:=regexp_replace(sql_body,'^\s*BEGIN\s+RETURN QUERY\s*','','i');
 sql_body:=regexp_replace(sql_body,'\s*END;\s*$','','i');
 sql_body:=regexp_replace(sql_body,'\mnid\M',quote_literal(md5('m02-bench-need'))||'::uuid','g');
 sql_body:=regexp_replace(sql_body,'\mp_profile_ids\M','NULL::uuid[]','g');
 EXECUTE 'EXPLAIN(ANALYZE,BUFFERS,FORMAT JSON,SUMMARY) '||sql_body INTO plan;
 INSERT INTO m02_whole_fit_plan VALUES(plan);
END $m02opt_explain$;
