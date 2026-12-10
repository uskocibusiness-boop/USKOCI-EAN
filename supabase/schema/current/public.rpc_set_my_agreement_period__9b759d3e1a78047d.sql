CREATE OR REPLACE FUNCTION public.rpc_set_my_agreement_period(p_agreement_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_agreement public.agreements;
  v_overlaps jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode = '28000'; END IF;
  -- Take account closure lock before locking agreement rows.
  PERFORM private.closure_assert_open(v_uid, NULL);
  IF p_agreement_id IS NULL OR p_starts_at IS NULL OR p_ends_at IS NULL OR NOT isfinite(p_starts_at) OR NOT isfinite(p_ends_at)
    OR p_ends_at <= p_starts_at OR p_ends_at - p_starts_at > interval '14 days' THEN
    RAISE EXCEPTION 'PERIOD_INVALID' USING errcode = '22023';
  END IF;
  SELECT * INTO v_agreement FROM public.agreements WHERE id = p_agreement_id FOR UPDATE;
  IF NOT FOUND OR v_uid NOT IN (v_agreement.requester_account_id, v_agreement.worker_account_id) THEN
    RAISE EXCEPTION 'AGREEMENT_NOT_FOUND' USING errcode = '42501';
  END IF;
  IF v_agreement.status <> 'CONFIRMED' THEN RAISE EXCEPTION 'AGREEMENT_NOT_ACTIVE' USING errcode = '22023'; END IF;
  INSERT INTO private.agreement_personal_periods (agreement_id, account_id, starts_at, ends_at, updated_at)
  VALUES (p_agreement_id, v_uid, p_starts_at, p_ends_at, now())
  ON CONFLICT (agreement_id, account_id) DO UPDATE SET starts_at = excluded.starts_at, ends_at = excluded.ends_at, updated_at = now();
  -- Only a warning: the person's other marked periods that overlap this one.
  SELECT coalesce(jsonb_agg(p.agreement_id ORDER BY p.starts_at), '[]'::jsonb) INTO v_overlaps
  FROM private.agreement_personal_periods p
  JOIN public.agreements a ON a.id = p.agreement_id AND a.status = 'CONFIRMED'
  WHERE p.account_id = v_uid AND p.agreement_id <> p_agreement_id AND p.starts_at < p_ends_at AND p.ends_at > p_starts_at;
  RETURN jsonb_build_object('authoritative', true, 'agreementId', p_agreement_id, 'startsAt', p_starts_at, 'endsAt', p_ends_at,
    'overlaps', v_overlaps);
END $function$
