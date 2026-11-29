-- SOURCE CANDIDATE ONLY. Paired deployment with the tested complete signed
-- Worker interview and saved-service read projection. DEV currently has no
-- declarations; applying this alone would block all existing workers.
-- Preserve existing matching, ranking, notification clock and application rules.
-- No new tables, classifiers, RPCs, or model calls.
DO $capacity_eligibility$
DECLARE d text;
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_need_fit_v1(uuid,uuid,boolean)')) IS DISTINCT FROM 'fd81bdd1a86946a43399e136d5534e99'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_1'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('private.worker_need_fit_v1(uuid,uuid,boolean)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  IF char_length(btrim(coalesce(p.city,'')))<2 OR EXISTS$anchor$,'')))/length($anchor$  IF char_length(btrim(coalesce(p.city,'')))<2 OR EXISTS$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_1'; END IF;
  EXECUTE replace(d,$anchor$  IF char_length(btrim(coalesce(p.city,'')))<2 OR EXISTS$anchor$,$replacement$  -- Existing shared matching rule: the exact offered service must carry
  -- an explicit provider declaration. No new semantic classification.
  IF NOT coalesce(private.provider_service_capacity_snapshot_v1(p.account_id,n.category_id)->>'capacity' IN ('PRIVATE','BUSINESS'),false) THEN
    RETURN jsonb_build_object('matches',false,'service',false,'area',false,
      'timeTier',null,'distanceKm',null,'effectiveRadiusKm',null,
      'hard',to_jsonb(array_append(hard,'PROVIDER_CAPACITY_REQUIRED')));
  END IF;

  IF char_length(btrim(coalesce(p.city,'')))<2 OR EXISTS$replacement$);

  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.match_detail_without_calendar(uuid,uuid)')) IS DISTINCT FROM '2f9e140d4e938f6c7dda8829d41dd04a'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_2'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('private.match_detail_without_calendar(uuid,uuid)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;$anchor$,'')))/length($anchor$  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_2'; END IF;
  EXECUTE replace(d,$anchor$  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;$anchor$,$replacement$  -- Do not turn unrelated legacy recommendation filters into hard blockers.
  -- Propagate only the newly required declaration to manual applications.
  IF coalesce(fit->'hard' ? 'PROVIDER_CAPACITY_REQUIRED',false) THEN
    hard:=array_append(hard,'PROVIDER_CAPACITY_REQUIRED');
  END IF;
  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;$replacement$);

  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)')) IS DISTINCT FROM 'b1a5edcba87bb880b998bca681344274'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_3'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);$anchor$,'')))/length($anchor$  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_3'; END IF;
  EXECUTE replace(d,$anchor$  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);$anchor$,$replacement$  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);
  IF NOT coalesce(v_capacity->>'capacity' IN ('PRIVATE','BUSINESS'),false) THEN
    RAISE EXCEPTION USING MESSAGE='WORKER_NOT_ELIGIBLE', ERRCODE='P0001',
      DETAIL='["PROVIDER_CAPACITY_REQUIRED"]';
  END IF;$replacement$);

  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)')) IS DISTINCT FROM 'b427a00c3f10b651954e865fc3b62316'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_4'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  v_capacity := private.provider_service_capacity_snapshot_v1(v_actor,v_need.category_id);$anchor$,'')))/length($anchor$  v_capacity := private.provider_service_capacity_snapshot_v1(v_actor,v_need.category_id);$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_4'; END IF;
  EXECUTE replace(d,$anchor$  v_capacity := private.provider_service_capacity_snapshot_v1(v_actor,v_need.category_id);$anchor$,$replacement$  v_capacity := private.provider_service_capacity_snapshot_v1(v_actor,v_need.category_id);
  IF NOT coalesce(v_capacity->>'capacity' IN ('PRIVATE','BUSINESS'),false) THEN
    RAISE EXCEPTION USING MESSAGE='WORKER_NOT_ELIGIBLE', ERRCODE='P0001',
      DETAIL='["PROVIDER_CAPACITY_REQUIRED"]';
  END IF;$replacement$);

  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_select_response(uuid,integer,uuid,integer,text,text)')) IS DISTINCT FROM '44ae50092bad09e66438afec2715c1db'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_5'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('public.rpc_select_response(uuid,integer,uuid,integer,text,text)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$,'')))/length($anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_5'; END IF;
  EXECUTE replace(d,$anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$,$replacement$  -- Consume the immutable declaration on the exact selected application
  -- version, not today's classification or provider declaration. Do not
  -- rewrite previous applications or agreements when a worker changes status.
  IF NOT coalesce(v_price_snapshot.provider_capacity IN ('PRIVATE','BUSINESS'),false)
    OR coalesce(v_price_snapshot.provider_capacity_revision,0)<=0
    OR v_price_snapshot.provider_capacity_category_id IS NULL
    OR v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id
  THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;

  select * into v_policy
    from private.connection_policy_versions$replacement$);
END $capacity_eligibility$;
