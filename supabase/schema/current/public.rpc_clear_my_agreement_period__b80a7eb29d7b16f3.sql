CREATE OR REPLACE FUNCTION public.rpc_clear_my_agreement_period(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode = '28000'; END IF;
  PERFORM private.closure_assert_open(v_uid, NULL);
  DELETE FROM private.agreement_personal_periods WHERE agreement_id = p_agreement_id AND account_id = v_uid;
  RETURN jsonb_build_object('authoritative', true, 'agreementId', p_agreement_id, 'cleared', true);
END $function$
