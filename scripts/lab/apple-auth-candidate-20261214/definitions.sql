-- CANDIDATE ONLY: NOT APPLIED. Apple provider/UI remain disabled.
-- Existing signatures, owner, ACL and Google receipt stay compatible.
-- Before any deployment: complete Apple token revocation, native/full parity,
-- and existing R10 source/erasure rebinding in a reviewed atomic package.
-- Do not run these definitions directly against LAB or production.

CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_created()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF NEW.raw_user_meta_data->'adult_self_attested_v1'='true'::jsonb THEN
  PERFORM private.initialize_auth_account_v1(NEW.id,true);
 ELSIF NEW.raw_app_meta_data->>'provider' IN ('google','apple') AND NOT coalesce(NEW.is_anonymous,false) THEN
  -- raw_app_meta_data is set by Auth, not the client-controlled user metadata.
  -- Social OAuth does not forward our checkbox. Await the own authenticated admission RPC.
  RETURN NEW;
 ELSE
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_google_registration_v1(p_expected_account_id uuid, p_adult_self_attested boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
  OR NOT (coalesce(u.raw_app_meta_data->>'provider' IN ('google','apple'),false)
   OR coalesce(u.raw_app_meta_data->'providers' ?| ARRAY['google','apple'],false)) THEN
  RAISE EXCEPTION 'GOOGLE_IDENTITY_REQUIRED' USING ERRCODE='42501'; END IF;
 IF private.closure_account_restricted(uid) THEN
  RAISE EXCEPTION 'ACCOUNT_CLOSING' USING ERRCODE='42501'; END IF;
 created:=private.initialize_auth_account_v1(uid,true);
 RETURN jsonb_build_object('schema','GOOGLE_ACCOUNT_ADMISSION_V1','accountId',uid,'ready',true,'created',created);
END;
$function$;
