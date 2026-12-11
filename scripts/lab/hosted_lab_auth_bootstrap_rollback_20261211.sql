-- LAB-only database trigger/RLS probe. Direct SQL bypasses GoTrue and SMTP.
-- Every synthetic row is rolled back; no real signup is implied.
BEGIN;
SET LOCAL statement_timeout='15s';
DO $guard$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS (SELECT 1 FROM auth.users)
  OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
  OR md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
      IS DISTINCT FROM 'cd040e6e6282cdaa99971867f66c494f'
 THEN RAISE EXCEPTION 'LAB_AUTH_BOOTSTRAP_PREFLIGHT'; END IF;
END $guard$;

INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
VALUES ('00000000-0000-4000-8000-000000000112',
        'synthetic-rls@lab.uskoci.invalid',now(),
        '{"full_name":"Sintetički korisnik"}'::jsonb);

DO $post$ BEGIN
 IF (SELECT count(*) FROM public.app_accounts
      WHERE id='00000000-0000-4000-8000-000000000112') <> 1
  OR (SELECT count(*) FROM public.app_profiles
      WHERE account_id='00000000-0000-4000-8000-000000000112') <> 2
  OR (SELECT count(*) FROM public.app_profiles
      WHERE account_id='00000000-0000-4000-8000-000000000112'
        AND kind='WORKER' AND profile_status='DRAFT') <> 1
  OR private.worker_ai_initial('00000000-0000-4000-8000-000000000112')
       IS DISTINCT FROM
       '{"displayName":"Sintetički korisnik","bio":"","skills":[],"workAreas":[],
         "location":{"city":"","radiusKm":15,"approximatePosition":null,
                     "operatingCountryCode":null}}'::jsonb
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'LAB_AUTH_BOOTSTRAP_POSTFLIGHT'; END IF;
END $post$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000000112","role":"authenticated"}',true);
DO $reader$ DECLARE profile jsonb; BEGIN
 profile := public.rpc_get_worker_profile_for_edit();
 IF profile->>'account_id' <> '00000000-0000-4000-8000-000000000112'
  OR profile->>'kind' <> 'WORKER'
  OR profile->>'profile_status' <> 'DRAFT'
  OR (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(profile) key)
      IS DISTINCT FROM ARRAY[
       'account_id','bio','city','display_name','id','kind','profile_status',
       'radius_km','skills','work_areas']::text[]
 THEN RAISE EXCEPTION 'LAB_WORKER_READER_CONTRACT_FAILED'; END IF;
END $reader$;
DO $rls$ DECLARE affected integer; BEGIN
 IF auth.uid() IS DISTINCT FROM '00000000-0000-4000-8000-000000000112'::uuid
 THEN RAISE EXCEPTION 'LAB_AUTH_CONTEXT_NOT_SET'; END IF;
 BEGIN
  UPDATE public.app_profiles SET bio='Neodobrena direktna izmena'
   WHERE account_id='00000000-0000-4000-8000-000000000112'
     AND kind='WORKER';
  GET DIAGNOSTICS affected=ROW_COUNT;
  IF affected<>0 THEN RAISE EXCEPTION 'DIRECT_WORKER_PROFILE_EDIT_APPLIED'; END IF;
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $rls$;
RESET ROLE;

DO $final$ BEGIN
 IF (SELECT count(*) FROM public.app_profiles
      WHERE account_id='00000000-0000-4000-8000-000000000112'
       AND kind='WORKER' AND bio='') <> 1
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'LAB_AUTH_BOOTSTRAP_RLS_OR_OUTBOUND_FAILED'; END IF;
END $final$;
SELECT 1 AS accounts, 2 AS profiles, 1 AS worker_drafts,
       1 AS valid_worker_initial,
       0 AS direct_worker_edits, 0 AS outbound_requests,
       'ROLLBACK_PENDING' AS transaction_state;
ROLLBACK;
