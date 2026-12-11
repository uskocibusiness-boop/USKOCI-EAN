-- Shared admission for email/phone declarations and an authenticated Google return.
-- Identity creation alone never initializes a Google marketplace account.
CREATE OR REPLACE FUNCTION private.initialize_auth_account_v1(p_account_id uuid,p_adult_self_attested boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog'
AS $function$
DECLARE u auth.users; profile_name text; profile_city text; profile_phone text; initial_mode text;
BEGIN
 IF p_adult_self_attested IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514'; END IF;
 SELECT * INTO u FROM auth.users WHERE id=p_account_id FOR UPDATE;
 IF NOT FOUND OR coalesce(u.is_anonymous,false) OR u.deleted_at IS NOT NULL
  OR (u.banned_until IS NOT NULL AND u.banned_until>statement_timestamp()) THEN
  RAISE EXCEPTION 'AUTH_ACCOUNT_UNAVAILABLE' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM public.app_accounts WHERE id=u.id) THEN RETURN false; END IF;
 profile_name:=coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'USKOČI korisnik');
 profile_city:=coalesce(nullif(btrim(u.raw_user_meta_data->>'city'),''),'');
 profile_phone:=coalesce(nullif(btrim(u.phone),''),nullif(btrim(u.raw_user_meta_data->>'phone'),''),'');
 initial_mode:=CASE WHEN u.raw_user_meta_data->>'mode'='worker' THEN 'worker' ELSE 'requester' END;
 INSERT INTO public.app_accounts(id,email,full_name,city,phone,active_mode,onboarding_complete)
 VALUES(u.id,coalesce(u.email,''),profile_name,profile_city,profile_phone,initial_mode,false);
 INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,radius_km)
 VALUES(u.id,'REQUESTER',profile_name,profile_city,'','',10),
       (u.id,'WORKER',profile_name,profile_city,'','',15);
 -- The user statement is not verified birth date or versioned legal acceptance.
 -- Metadata never creates a Worker skill/capability or activates a service.
 PERFORM private.audit_marketplace(u.id,'AGE_18_SELF_ATTESTED_V1','SYSTEM',u.id,1,
  jsonb_build_object('minimumAge',18,'declaration','SELF_ATTESTED_V1'));
 RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION private.initialize_auth_account_v1(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_created()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
BEGIN
 IF NEW.raw_user_meta_data->'adult_self_attested_v1'='true'::jsonb THEN
  PERFORM private.initialize_auth_account_v1(NEW.id,true);
 ELSIF NEW.raw_app_meta_data->>'provider'='google' AND NOT coalesce(NEW.is_anonymous,false) THEN
  -- raw_app_meta_data is set by Auth, not the client-controlled user metadata.
  -- Google does not forward our checkbox. Await the own authenticated admission RPC.
  RETURN NEW;
 ELSE
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_google_registration_v1(p_expected_account_id uuid,p_adult_self_attested boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog'
AS $function$
DECLARE uid uuid:=auth.uid(); u auth.users; created boolean;
BEGIN
 IF uid IS NULL OR p_expected_account_id IS DISTINCT FROM uid THEN
  RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING ERRCODE='28000'; END IF;
 IF p_adult_self_attested IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514'; END IF;
 SELECT * INTO u FROM auth.users WHERE id=uid FOR UPDATE;
 IF NOT FOUND OR u.email_confirmed_at IS NULL OR coalesce(u.is_anonymous,false)
  OR u.deleted_at IS NOT NULL OR (u.banned_until IS NOT NULL AND u.banned_until>statement_timestamp())
  OR NOT (coalesce(u.raw_app_meta_data->>'provider'='google',false)
   OR coalesce(u.raw_app_meta_data->'providers' ? 'google',false)) THEN
  RAISE EXCEPTION 'GOOGLE_IDENTITY_REQUIRED' USING ERRCODE='42501'; END IF;
 IF private.closure_account_restricted(uid) THEN
  RAISE EXCEPTION 'ACCOUNT_CLOSING' USING ERRCODE='42501'; END IF;
 created:=private.initialize_auth_account_v1(uid,true);
 RETURN jsonb_build_object('schema','GOOGLE_ACCOUNT_ADMISSION_V1','accountId',uid,'ready',true,'created',created);
END;
$function$;
REVOKE ALL ON FUNCTION public.rpc_complete_google_registration_v1(uuid,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.rpc_complete_google_registration_v1(uuid,boolean) TO authenticated;
