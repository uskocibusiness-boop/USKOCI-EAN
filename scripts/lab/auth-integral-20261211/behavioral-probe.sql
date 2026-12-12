-- Real Auth triggers, profile constraints and authenticated admission; all data rolls back.
SELECT set_config('request.jwt.claims','{}',true);
DO $email_rejections$ DECLARE item jsonb; BEGIN
 FOREACH item IN ARRAY ARRAY['{}'::jsonb,'{"adult_self_attested_v1":false}'::jsonb,
  '{"adult_self_attested_v1":"true"}'::jsonb,'{"provider":"google"}'::jsonb] LOOP
  BEGIN
   INSERT INTO auth.users(id,email,raw_app_meta_data,raw_user_meta_data)
   VALUES(gen_random_uuid(),'unadmitted@lab.uskoci.invalid','{"provider":"email","providers":["email"]}',item);
   RAISE EXCEPTION 'AUTH_PROBE_UNDECLARED_EMAIL_ACCEPTED';
  EXCEPTION WHEN check_violation THEN
   IF SQLERRM<>'AGE_18_DECLARATION_REQUIRED' THEN RAISE; END IF;
  END;
 END LOOP;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts) THEN
  RAISE EXCEPTION 'AUTH_PROBE_REJECTION_LEFT_DATA'; END IF;
END $email_rejections$;

INSERT INTO auth.users(id,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('00000000-0000-4000-8000-00000000ab01','adult@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}',
  '{"adult_self_attested_v1":true,"full_name":"LAB Adult","skills":["Selidbe"],"initial_skills":["Selidbe"]}'),
 ('00000000-0000-4000-8000-00000000ab02','google@lab.uskoci.invalid',null,
  '{"provider":"google","providers":["google"]}','{"full_name":"LAB Google","skills":["Selidbe"]}');
DO $pending_and_email$ BEGIN
 IF (SELECT count(*) FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab01')<>2
  OR EXISTS(SELECT 1 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab01' AND cardinality(skills)>0)
  OR EXISTS(SELECT 1 FROM public.app_accounts WHERE id='00000000-0000-4000-8000-00000000ab02')
  OR EXISTS(SELECT 1 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab02')
  OR private.ai_account_eligible_v1('00000000-0000-4000-8000-00000000ab02') THEN
  RAISE EXCEPTION 'AUTH_PROBE_ACCOUNT_ADMISSION_BYPASS'; END IF;
END $pending_and_email$;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ab02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $pending_refusals$ BEGIN
 BEGIN
  INSERT INTO public.app_accounts(id,email) VALUES('00000000-0000-4000-8000-00000000ab02','google@lab.uskoci.invalid');
  RAISE EXCEPTION 'AUTH_PROBE_DIRECT_ACCOUNT_INSERT';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM private.initialize_auth_account_v1('00000000-0000-4000-8000-00000000ab02',true);
  RAISE EXCEPTION 'AUTH_PROBE_PRIVATE_INITIALIZER_GRANTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab01',true);
  RAISE EXCEPTION 'AUTH_PROBE_FOREIGN_ACCOUNT_ADMISSION';
 EXCEPTION WHEN invalid_authorization_specification THEN
  IF SQLERRM<>'AUTH_CONTEXT_CHANGED' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',false);
  RAISE EXCEPTION 'AUTH_PROBE_MISSING_GOOGLE_DECLARATION';
 EXCEPTION WHEN check_violation THEN
  IF SQLERRM<>'AGE_18_DECLARATION_REQUIRED' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',true);
  RAISE EXCEPTION 'AUTH_PROBE_UNVERIFIED_GOOGLE_ADMISSION';
 EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM<>'GOOGLE_IDENTITY_REQUIRED' THEN RAISE; END IF; END;
END $pending_refusals$;
RESET ROLE;
UPDATE auth.users SET email_confirmed_at=statement_timestamp() WHERE id='00000000-0000-4000-8000-00000000ab02';
SET LOCAL ROLE authenticated;
DO $google_admission$ DECLARE first_result jsonb; replay jsonb; BEGIN
 first_result:=public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',true);
 replay:=public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',true);
 IF first_result->>'schema'<>'GOOGLE_ACCOUNT_ADMISSION_V1'
  OR first_result->>'accountId'<>'00000000-0000-4000-8000-00000000ab02'
  OR first_result->'ready' IS DISTINCT FROM 'true'::jsonb OR first_result->'created' IS DISTINCT FROM 'true'::jsonb
  OR replay->'ready' IS DISTINCT FROM 'true'::jsonb OR replay->'created' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'AUTH_PROBE_GOOGLE_RECEIPT_OR_REPLAY'; END IF;
END $google_admission$;
RESET ROLE;
DO $google_readback$ BEGIN
 IF (SELECT count(*) FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab02')<>2
  OR EXISTS(SELECT 1 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab02' AND cardinality(skills)>0)
  OR (SELECT profile_status FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab02' AND kind='WORKER')<>'DRAFT'
  OR (SELECT count(*) FROM private.marketplace_audit_log WHERE actor_user_id='00000000-0000-4000-8000-00000000ab02'
    AND event_type='AGE_18_SELF_ATTESTED_V1')<>1 THEN RAISE EXCEPTION 'AUTH_PROBE_GOOGLE_STATE'; END IF;
END $google_readback$;

-- Seed an existing profile as the fixture owner; this checks admission replay,
-- not the separate requester/worker identity writer. RESET ROLE does not clear
-- request.jwt.claims, so explicitly leave the previous authenticated context.
SELECT set_config('request.jwt.claims','{}',true);
UPDATE public.app_profiles SET display_name='Sačuvano ime' WHERE account_id='00000000-0000-4000-8000-00000000ab02';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ab02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',true);
RESET ROLE;
DO $profile_preserved$ BEGIN
 IF EXISTS(SELECT 1 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ab02' AND display_name<>'Sačuvano ime') THEN
  RAISE EXCEPTION 'AUTH_PROBE_REPLAY_RESET_PROFILE'; END IF;
END $profile_preserved$;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ab01","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $email_cannot_impersonate_google$ BEGIN
 BEGIN
  PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab01',true);
  RAISE EXCEPTION 'AUTH_PROBE_NON_GOOGLE_ADMITTED';
 EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM<>'GOOGLE_IDENTITY_REQUIRED' THEN RAISE; END IF; END;
END $email_cannot_impersonate_google$;
RESET ROLE;
INSERT INTO private.account_closure_requests(account_id,state,revision)
 VALUES('00000000-0000-4000-8000-00000000ab02','READY',1);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ab02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $closing_refusal$ BEGIN
 BEGIN PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',true);
  RAISE EXCEPTION 'AUTH_PROBE_CLOSING_ACCOUNT_ADMITTED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE; END IF; END;
END $closing_refusal$;
RESET ROLE;
SET LOCAL ROLE anon;
DO $anon_refusal$ BEGIN
 BEGIN PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ab02',true);
  RAISE EXCEPTION 'AUTH_PROBE_ANON_GRANTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $anon_refusal$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
DO $no_external_effect$ BEGIN
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM storage.objects) THEN
  RAISE EXCEPTION 'AUTH_PROBE_EXTERNAL_EFFECT'; END IF;
END $no_external_effect$;
