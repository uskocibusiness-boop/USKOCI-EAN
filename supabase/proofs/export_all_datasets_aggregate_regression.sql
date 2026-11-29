-- Aggregate projection proof only. No export artifact, public policy or personal data output.
DO $test$
DECLARE a uuid; b jsonb; v jsonb; n int:=0; rows_count bigint:=0;
BEGIN
 SELECT jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_agg(jsonb_build_object('key',d->>'key','mode','INCLUDE','fields',d->'fields')))) INTO b FROM jsonb_array_elements(private.data_export_dataset_catalog()) d;
 FOR a IN SELECT id FROM public.app_accounts LOOP
   v:=private.data_export_snapshot(a,gen_random_uuid(),b,clock_timestamp())::jsonb;
   IF (select count(*) from jsonb_object_keys(v->'datasets'))<>jsonb_array_length(private.data_export_dataset_catalog()) THEN RAISE EXCEPTION 'DATASET_COUNT';END IF;
   IF EXISTS(SELECT 1 FROM jsonb_each(v->'datasets') e JOIN jsonb_array_elements(private.data_export_dataset_catalog()) c ON c->>'key'=e.key CROSS JOIN LATERAL jsonb_array_elements(e.value) r WHERE EXISTS(SELECT 1 FROM jsonb_object_keys(r) f WHERE NOT ((c->'fields') ? f))) THEN RAISE EXCEPTION 'UNDECLARED_FIELD';END IF;
   IF EXISTS(SELECT 1 FROM jsonb_each(v->'datasets') e WHERE jsonb_array_length(e.value) IS DISTINCT FROM (v->'datasetCounts'->>e.key)::int) THEN RAISE EXCEPTION 'ROW_COUNT_MISMATCH';END IF;
   n:=n+1; rows_count:=rows_count+(SELECT coalesce(sum(value::text::bigint),0) FROM jsonb_each(v->'datasetCounts'));
 END LOOP;
 PERFORM set_config('uskoci.proof.export_aggregate',jsonb_build_object('accounts_pass',n,'rows_projected',rows_count,'result','PASS')::text,true);
END $test$;
SELECT current_setting('uskoci.proof.export_aggregate',true)::jsonb result;