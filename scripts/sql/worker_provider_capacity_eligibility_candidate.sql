-- SOURCE CANDIDATE ONLY. Paired with the complete signed Worker interview.
-- Provider capacity is mandatory at profile confirmation, never an input
-- to matching, discovery, push or ranking. The three transactional writers
-- below only protect the legal snapshot of the specific application version.
-- Do not re-check a historical application's declaration against today's one.
-- No new tables, classifiers, RPCs or model calls.
DO $capacity_eligibility$
DECLARE d text;
BEGIN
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
