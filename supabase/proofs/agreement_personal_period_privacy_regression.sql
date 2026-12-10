-- DEV/disposable database: synthetic fixture is rolled back in a subtransaction.
DO $test$
DECLARE
 a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); g uuid:=gen_random_uuid();
 v_result jsonb; f record; before_count bigint;
BEGIN
 SELECT count(*) INTO before_count FROM private.agreement_personal_periods;
 IF (SELECT count(*) FROM private.closure_dataset_catalog_v5 c,unnest(c.relations) rel WHERE rel='private.agreement_personal_periods')<>1
 OR NOT ('private.agreement_personal_periods'=ANY(private.closure_redaction_relations_v5()))
 OR private.closure_redaction_scope_v5('private.agreement_personal_periods') IS DISTINCT FROM 't.account_id=$1'
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.data_export_dataset_catalog()) item WHERE item->>'key'='ownAgreementPersonalPeriods')
 THEN RAISE EXCEPTION 'CATALOG_MISMATCH'; END IF;
 v_result:=private.closure_redaction_patch_v5('private.agreement_personal_periods',jsonb_build_object('account_id',a),a,g);
 IF v_result IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb THEN RAISE EXCEPTION 'OWN_PATCH_MISSING'; END IF;
 IF private.closure_redaction_patch_v5('private.agreement_personal_periods',jsonb_build_object('account_id',b),a,g) IS NOT NULL
 THEN RAISE EXCEPTION 'CROSS_ACCOUNT_PATCH'; END IF;
 BEGIN
  INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
  VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  PERFORM set_config('request.jwt.claim.role','authenticated',true);
  v_result:=public.rpc_get_my_agreement_periods(clock_timestamp()-interval '1 day',clock_timestamp()+interval '1 day');
  IF v_result->'periods' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'NEW_ACCOUNT_READ_LEAK'; END IF;
  INSERT INTO private.account_closure_requests(account_id,state,revision) VALUES(a,'READY',1);
  FOR f IN SELECT * FROM (VALUES
    ('read','select public.rpc_get_my_agreement_periods(clock_timestamp()-interval ''1 day'',clock_timestamp()+interval ''1 day'')'),
    ('set','select public.rpc_set_my_agreement_period(gen_random_uuid(),clock_timestamp(),clock_timestamp()+interval ''1 hour'')'),
    ('clear','select public.rpc_clear_my_agreement_period(gen_random_uuid())'),
    ('insert','insert into private.agreement_personal_periods(agreement_id,account_id,starts_at,ends_at) values(gen_random_uuid(),auth.uid(),clock_timestamp(),clock_timestamp()+interval ''1 hour'')')
  ) as t(name,stmt)
  LOOP
    BEGIN
      EXECUTE f.stmt;
      RAISE EXCEPTION 'CLOSURE_GUARD_BYPASSED: %',f.name;
    EXCEPTION WHEN insufficient_privilege THEN
      IF SQLERRM IS DISTINCT FROM 'ACCOUNT_CLOSING' THEN RAISE; END IF;
    END;
  END LOOP;
  RAISE EXCEPTION 'rollback synthetic account' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id=a) OR (SELECT count(*) FROM private.agreement_personal_periods) IS DISTINCT FROM before_count
 THEN RAISE EXCEPTION 'FIXTURE_ROLLBACK_FAILED'; END IF;
END $test$;
SELECT 'PASS: personal periods catalog, owner-only patch, cross-owner rejection, synthetic read, closing read/set/clear/insert, rollback' result;