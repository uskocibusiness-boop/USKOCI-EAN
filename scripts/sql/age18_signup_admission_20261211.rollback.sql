-- SOURCE ONLY. Restore the exact reviewed Auth trigger preimage if the combined
-- R10 migration explicitly chooses rollback. Existing/new account rows and audit
-- evidence are deliberately not erased by a function rollback.
DO $source_only$ BEGIN RAISE EXCEPTION 'AGE18_SIGNUP_ROLLBACK_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres'
  OR md5(pg_get_functiondef('public.handle_uskoci_auth_user_created()'::regprocedure))
    IS DISTINCT FROM '2f10185a348714b5115d954e37644106'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid='public.handle_uskoci_auth_user_created()'::regprocedure)
    IS DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'AGE18_SIGNUP_ROLLBACK_PREIMAGE_OR_R10_CHANGED'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_created()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  -- No email fallback. An email local part is frequently a real name or a handle the
  -- person never chose to publish, and this value is shown to other users.
  profile_name text := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'full_name'), ''), 'USKOČI korisnik');
  -- No invented city. Empty is honest and the app can ask; a guessed city is a false
  -- fact that feeds discovery and matching.
  profile_city text := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'city'), ''), '');
  profile_phone text := COALESCE(NULLIF(trim(NEW.phone), ''), NULLIF(trim(NEW.raw_user_meta_data->>'phone'), ''), '');
  initial_mode text := CASE WHEN NEW.raw_user_meta_data->>'mode' = 'worker' THEN 'worker' ELSE 'requester' END;
  initial_skills text[] := public.metadata_text_array(NEW.raw_user_meta_data->'skills');
BEGIN
  INSERT INTO public.app_accounts(id,email,full_name,city,phone,active_mode,onboarding_complete)
  VALUES(NEW.id,COALESCE(NEW.email,''),profile_name,profile_city,profile_phone,initial_mode,false)
  ON CONFLICT(id) DO UPDATE SET
    email=EXCLUDED.email,
    full_name=CASE WHEN public.app_accounts.full_name='' THEN EXCLUDED.full_name ELSE public.app_accounts.full_name END,
    city=CASE WHEN public.app_accounts.city='' THEN EXCLUDED.city ELSE public.app_accounts.city END,
    phone=CASE WHEN public.app_accounts.phone='' THEN EXCLUDED.phone ELSE public.app_accounts.phone END;

  -- PKG-027d: no headline or bio is written for the person. Other people read these fields as the
  -- person's own words, so they start empty and only the person fills them.
  INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,radius_km,available_now)
  VALUES(NEW.id,'REQUESTER',profile_name,profile_city,'','',10,false)
  ON CONFLICT(account_id,kind) DO NOTHING;

  INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,skills,radius_km,available_now)
  VALUES(NEW.id,'WORKER',profile_name,profile_city,'','',initial_skills,15,false)
  ON CONFLICT(account_id,kind) DO NOTHING;
  RETURN NEW;
END;
$function$;
COMMIT;
