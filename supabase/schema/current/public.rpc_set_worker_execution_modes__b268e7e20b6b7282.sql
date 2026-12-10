CREATE OR REPLACE FUNCTION public.rpc_set_worker_execution_modes(p_worker_profile_id uuid, p_modes text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_account uuid:=auth.uid(); v_profile public.app_profiles; v_modes text[];
BEGIN
 PERFORM private.closure_assert_open(auth.uid());
 IF v_account IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
 IF p_worker_profile_id IS NULL OR p_modes IS NULL OR cardinality(p_modes) NOT BETWEEN 1 AND 2
   OR array_position(p_modes,NULL) IS NOT NULL
   OR NOT (p_modes <@ ARRAY['ON_SITE','REMOTE']::text[])
   OR (SELECT count(DISTINCT x) FROM unnest(p_modes) AS x)<>cardinality(p_modes)
 THEN RAISE EXCEPTION 'WORKER_EXECUTION_MODES_INVALID' USING errcode='22023'; END IF;
 SELECT p.* INTO v_profile FROM public.app_profiles p
 WHERE p.id=p_worker_profile_id
 FOR UPDATE;
 IF NOT FOUND OR v_profile.account_id IS DISTINCT FROM v_account
   OR v_profile.kind IS DISTINCT FROM 'WORKER'
 THEN RAISE EXCEPTION 'WORKER_PROFILE_NOT_OWNED' USING errcode='42501'; END IF;
 IF v_profile.profile_status NOT IN ('DRAFT','ACTIVE')
 THEN RAISE EXCEPTION 'WORKER_PROFILE_NOT_EDITABLE' USING errcode='42501'; END IF;
 v_modes:=CASE WHEN 'ON_SITE'=ANY(p_modes) AND 'REMOTE'=ANY(p_modes)
  THEN ARRAY['ON_SITE','REMOTE']::text[]
  WHEN 'ON_SITE'=ANY(p_modes) THEN ARRAY['ON_SITE']::text[]
  ELSE ARRAY['REMOTE']::text[] END;
 INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes)
 VALUES(p_worker_profile_id,v_account,v_modes)
 ON CONFLICT(worker_profile_id) DO UPDATE SET modes=excluded.modes,
   confirmed_at=statement_timestamp(),updated_at=statement_timestamp()
 WHERE private.worker_execution_mode_choices.worker_account_id=v_account
   AND private.worker_execution_mode_choices.modes IS DISTINCT FROM excluded.modes;
 IF NOT EXISTS (SELECT 1 FROM private.worker_execution_mode_choices x
   WHERE x.worker_profile_id=p_worker_profile_id
   AND x.worker_account_id=v_account AND x.modes=v_modes) THEN
  RAISE EXCEPTION 'WORKER_MODE_CHOICE_CONSISTENCY_FAILED' USING errcode='42501';
 END IF;
 RETURN jsonb_build_object('workerProfileId',p_worker_profile_id,
  'modes',to_jsonb(v_modes),'confirmed',true,
  'matchingAuthority','NONE','notificationAuthority','NONE',
  'note','PREFERENCE_ONLY_UNTIL_MATCHER_INTEGRATION');
END $function$
