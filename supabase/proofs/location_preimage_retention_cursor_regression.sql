-- DEV/disposable: no live data mutation; synthetic cursor fixtures roll back.
DO $test$
DECLARE a uuid:=gen_random_uuid();b uuid:=gen_random_uuid();c uuid:=gen_random_uuid();d uuid:=gen_random_uuid();g uuid:=gen_random_uuid();x record;v jsonb;own jsonb;peer jsonb;global_row jsonb;before_c bigint;before_geo bigint;
config jsonb:='{"delivery":{"datasets":[{"key":"ownLocationMigrationPreimage","mode":"INCLUDE","fields":["needId","capturedAt","confirmedAt","points"]},{"key":"ownRetentionCursor","mode":"INCLUDE","fields":["abandonedAt","conversationId"]}]}}';
BEGIN
 SELECT count(*) INTO before_geo FROM private.geo_privacy_20261121_preimage;
 SELECT count(*) INTO before_c FROM private.retention_scan_cursors;
 -- Existing location rows: read-only tests; never return personal values.
 FOR x IN SELECT p.*,n.requester_account_id owner FROM private.geo_privacy_20261121_preimage p JOIN public.needs n ON n.id=p.need_id LOOP
  IF private.closure_redaction_patch_v5('private.geo_privacy_20261121_preimage',to_jsonb(x),a,g) IS NOT NULL THEN RAISE EXCEPTION 'GEO_CROSS_OWNER_PATCH';END IF;
  v:=private.data_export_snapshot(x.owner,gen_random_uuid(),config,clock_timestamp())::jsonb;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v#>'{datasets,ownLocationMigrationPreimage}') j WHERE j->>'needId'=x.need_id::text) THEN RAISE EXCEPTION 'GEO_OWNER_PROJECTION';END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(v#>'{datasets,ownLocationMigrationPreimage}') j CROSS JOIN LATERAL jsonb_array_elements(j->'points') p WHERE p-ARRAY['slot','address','latitudeE6','longitudeE6']<>'{}'::jsonb) THEN RAISE EXCEPTION 'GEO_FIELD_LEAK';END IF;
 END LOOP;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 PERFORM set_config('request.jwt.claim.role','service_role',true);
 INSERT INTO public.ai_conversations(id,account_id,purpose,fact_schema_version) VALUES(c,a,'NEED_INTAKE','NEED_FACT_V2'),(d,b,'NEED_INTAKE','NEED_FACT_V2');
 INSERT INTO private.retention_scan_cursors(scope_id,abandoned_at,conversation_id) VALUES(a,clock_timestamp(),c),(b,clock_timestamp(),d);
 SELECT to_jsonb(t) INTO own FROM private.retention_scan_cursors t WHERE scope_id=a;
 SELECT to_jsonb(t) INTO peer FROM private.retention_scan_cursors t WHERE scope_id=b;
 global_row:=own||jsonb_build_object('scope_id','00000000-0000-0000-0000-000000000000');
 IF private.closure_redaction_patch_v5('private.retention_scan_cursors',own,a,g) IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb OR private.closure_redaction_patch_v5('private.retention_scan_cursors',peer,a,g) IS NOT NULL THEN RAISE EXCEPTION 'CURSOR_SCOPE';END IF;
 IF private.closure_redaction_patch_v5('private.retention_scan_cursors',global_row,a,g) IS DISTINCT FROM '{"operation":"UPDATE","patch":{"abandoned_at":null,"conversation_id":null}}'::jsonb OR private.closure_redaction_patch_v5('private.retention_scan_cursors',global_row,b,g) IS NOT NULL THEN RAISE EXCEPTION 'GLOBAL_CURSOR_SCOPE';END IF;
 v:=private.data_export_snapshot(a,gen_random_uuid(),config,clock_timestamp())::jsonb;
 IF (v#>>'{datasetCounts,ownRetentionCursor}')::int IS DISTINCT FROM 1 OR v#>>'{datasets,ownRetentionCursor,0,conversationId}' IS DISTINCT FROM c::text OR (v#>>'{datasetCounts,ownLocationMigrationPreimage}')::int IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'CURSOR_OR_GEO_EXPORT_SCOPE';END IF;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.retention_scan_cursors)<>before_c OR (SELECT count(*) FROM private.geo_privacy_20261121_preimage)<>before_geo THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: location owner projection and field scope, foreign erasure refusal, scoped and global cursor plans, no peer disclosure, rollback' result;