CREATE OR REPLACE FUNCTION public.rpc_get_public_profiles_batch(p_expected_user_id uuid, p_profile_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_profile_id uuid;
  v_profiles jsonb := '[]'::jsonb;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE = '42501'; END IF;
  IF p_expected_user_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING ERRCODE = '42501';
  END IF;
  IF p_profile_ids IS NULL OR cardinality(p_profile_ids) > 100
    OR array_ndims(p_profile_ids) > 1
    OR EXISTS (SELECT 1 FROM unnest(p_profile_ids) value WHERE value IS NULL)
    OR cardinality(p_profile_ids) <> (SELECT count(DISTINCT value) FROM unnest(p_profile_ids) value) THEN
    RAISE EXCEPTION 'PUBLIC_PROFILE_BATCH_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;
  FOREACH v_profile_id IN ARRAY p_profile_ids LOOP
    v_profiles := v_profiles || jsonb_build_array(jsonb_build_object(
      'profileId', v_profile_id,
      'profile', public.rpc_get_public_profile(v_profile_id)
    ));
  END LOOP;
  RETURN jsonb_build_object('schema', 'PUBLIC_PROFILES_BATCH_V1', 'accountId', v_actor,
    'profiles', v_profiles, 'asOf', statement_timestamp(), 'authoritative', true);
END;
$function$
