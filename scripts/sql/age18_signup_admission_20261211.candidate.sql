-- SOURCE ONLY. The Auth insert trigger admits a newly created account only
-- after a strict, explicit 18+ self-declaration. Existing users are untouched.
-- Terms/Privacy acceptance remains the separate versioned legal command.
-- R10 source digest must be resealed with the final combined migration.
DO $source_only$ BEGIN RAISE EXCEPTION 'AGE18_SIGNUP_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres'
  OR md5(pg_get_functiondef('public.handle_uskoci_auth_user_created()'::regprocedure))
    IS DISTINCT FROM '615ed4cdd12d6c0576a39b1a886c69c6'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid='public.handle_uskoci_auth_user_created()'::regprocedure)
    IS DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'AGE18_SIGNUP_PREIMAGE_OR_R10_CHANGED'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_created()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  profile_name text := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'full_name'), ''), 'USKOČI korisnik');
  profile_city text := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'city'), ''), '');
  profile_phone text := COALESCE(NULLIF(trim(NEW.phone), ''), NULLIF(trim(NEW.raw_user_meta_data->>'phone'), ''), '');
  initial_mode text := CASE WHEN NEW.raw_user_meta_data->>'mode' = 'worker' THEN 'worker' ELSE 'requester' END;
BEGIN
  -- Auth providers and direct Auth API calls share this boundary. String "true",
  -- absent metadata and false are all rejected; a client checkbox alone is not admission.
  IF NEW.raw_user_meta_data->'adult_self_attested_v1' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING errcode='23514';
  END IF;

  INSERT INTO public.app_accounts(id,email,full_name,city,phone,active_mode,onboarding_complete)
  VALUES(NEW.id,COALESCE(NEW.email,''),profile_name,profile_city,profile_phone,initial_mode,false)
  ON CONFLICT(id) DO UPDATE SET
    email=EXCLUDED.email,
    full_name=CASE WHEN public.app_accounts.full_name='' THEN EXCLUDED.full_name ELSE public.app_accounts.full_name END,
    city=CASE WHEN public.app_accounts.city='' THEN EXCLUDED.city ELSE public.app_accounts.city END,
    phone=CASE WHEN public.app_accounts.phone='' THEN EXCLUDED.phone ELSE public.app_accounts.phone END;

  INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,radius_km)
  VALUES(NEW.id,'REQUESTER',profile_name,profile_city,'','',10)
  ON CONFLICT(account_id,kind) DO NOTHING;

  -- User-supplied Auth metadata is not a signed JA MOGU capability review.
  -- The new Worker profile starts empty; the existing profile defaults retain
  -- the legacy columns until the final database cleanup retires them.
  INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,radius_km)
  VALUES(NEW.id,'WORKER',profile_name,profile_city,'','',15)
  ON CONFLICT(account_id,kind) DO NOTHING;

  -- The account creation transaction owns this immutable admission evidence.
  -- It records the statement, not a verified date of birth or legal acceptance.
  -- The export includes event_type but not detail, so encode the declaration
  -- version in the event name as well as the private detail.
  PERFORM private.audit_marketplace(NEW.id,'AGE_18_SELF_ATTESTED_V1','SYSTEM',NEW.id,1,
    jsonb_build_object('minimumAge',18,'declaration','SELF_ATTESTED_V1'));
  RETURN NEW;
END;
$function$;
COMMIT;
