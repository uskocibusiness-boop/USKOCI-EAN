CREATE OR REPLACE FUNCTION public.rpc_get_my_agreement_periods(p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_rows jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode = '28000'; END IF;
  PERFORM private.closure_assert_open(v_uid, NULL);
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to OR NOT isfinite(p_from) OR NOT isfinite(p_to) OR p_to - p_from > interval '800 days' THEN
    RAISE EXCEPTION 'PERIOD_RANGE_INVALID' USING errcode = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('agreementId', p.agreement_id, 'startsAt', p.starts_at, 'endsAt', p.ends_at,
    'agreementStatus', a.status) ORDER BY p.starts_at, p.agreement_id), '[]'::jsonb) INTO v_rows
  FROM private.agreement_personal_periods p
  JOIN public.agreements a ON a.id = p.agreement_id AND v_uid IN (a.requester_account_id, a.worker_account_id)
  WHERE p.account_id = v_uid AND p.starts_at < p_to AND p.ends_at > p_from;
  RETURN jsonb_build_object('authoritative', true, 'from', p_from, 'to', p_to, 'periods', v_rows);
END $function$
