-- Restore the captured LAB function only after review; not part of normal install.
begin;
do $guard$ begin
  if to_regprocedure('public.rpc_home_agreement_prompts_page_v1(integer,jsonb)') is not null then
    raise exception 'HOME_PROMPTS_PAGE_ROLLBACK_TARGET_EXISTS';
  end if;
  if private.closure_binding_v5() is not null or private.closure_erasure_binding_v5() is not null then
    raise exception 'HOME_PROMPTS_PAGE_ROLLBACK_R10_BOUND';
  end if;
end $guard$;
CREATE OR REPLACE FUNCTION public.rpc_home_agreement_prompts_page_v1(p_limit integer DEFAULT 20, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_view_at timestamptz;
  v_before_at timestamptz;
  v_before_id uuid;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF NOT public.rpc_storage_account_open() OR private.closure_account_restricted(v_uid) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_OPEN' USING errcode='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>30 THEN RAISE EXCEPTION 'HOME_PROMPTS_INVALID_PAGE' USING errcode='22023'; END IF;
  v_view_at:=v_now;
  IF p_cursor IS NOT NULL THEN
    IF jsonb_typeof(p_cursor)<>'object'
      OR p_cursor-ARRAY['schemaVersion','accountId','viewAt','at','id']<>'{}'::jsonb
      OR NOT(p_cursor ?& ARRAY['schemaVersion','accountId','viewAt','at','id'])
      OR p_cursor->'schemaVersion'<>'1'::jsonb
      OR jsonb_typeof(p_cursor->'accountId')<>'string' OR p_cursor->>'accountId'<>v_uid::text
      OR jsonb_typeof(p_cursor->'id')<>'string'
      OR p_cursor->>'id' !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      OR private.agreement_list_instant_v1(p_cursor->>'viewAt') IS NULL
      OR private.agreement_list_instant_v1(p_cursor->>'at') IS NULL THEN
      RAISE EXCEPTION 'HOME_PROMPTS_INVALID_PAGE' USING errcode='22023';
    END IF;
    v_view_at:=private.agreement_list_instant_v1(p_cursor->>'viewAt');
    v_before_at:=private.agreement_list_instant_v1(p_cursor->>'at');
    v_before_id:=(p_cursor->>'id')::uuid;
    IF v_view_at>v_now OR v_before_at>v_view_at THEN RAISE EXCEPTION 'HOME_PROMPTS_INVALID_PAGE' USING errcode='22023'; END IF;
    IF v_now>v_view_at+interval '30 minutes' THEN RAISE EXCEPTION 'HOME_PROMPTS_EXPIRED' USING errcode='22023'; END IF;
  END IF;
  WITH prompts AS MATERIALIZED (
    SELECT f.*,CASE WHEN change_id IS NOT NULL THEN 'CHANGE' ELSE 'TERM' END AS reason
    FROM private.home_agreement_facts_v1() f WHERE created_at<=v_view_at
      AND state IN('CONFIRMED','AWAITING_REQUESTER')
      AND (change_id IS NOT NULL AND NOT change_mine
        OR state='CONFIRMED' AND terms_known AND start_at IS NULL AND change_id IS NULL)
  ), remaining AS MATERIALIZED (
    SELECT * FROM prompts WHERE p_cursor IS NULL OR (created_at,id)<(v_before_at,v_before_id)
  ), page AS MATERIALIZED (SELECT * FROM remaining ORDER BY created_at DESC,id DESC LIMIT p_limit)
  SELECT jsonb_build_object('schemaVersion',1,'accountId',v_uid,'asOf',v_now,'viewAt',v_view_at,
    'counts',jsonb_build_object('total',(SELECT count(*) FROM prompts),'remaining',(SELECT count(*) FROM remaining)),
    'items',coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'needId',need_id,'version',current_version,
      'title',title,'reason',reason,'changeId',change_id,'createdAt',created_at)
      ORDER BY created_at DESC,id DESC) FROM page),'[]'::jsonb),
    'hasMore',(SELECT count(*)>p_limit FROM remaining),
    'nextCursor',CASE WHEN (SELECT count(*)>p_limit FROM remaining) THEN
      (SELECT jsonb_build_object('schemaVersion',1,'accountId',v_uid,'viewAt',v_view_at,'at',created_at,'id',id)
        FROM page ORDER BY created_at,id LIMIT 1) END) INTO v_result;
  RETURN v_result;
END;
$function$

revoke all on function public.rpc_home_agreement_prompts_page_v1(integer,jsonb) from public, anon;
grant execute on function public.rpc_home_agreement_prompts_page_v1(integer,jsonb) to postgres, authenticated;
do $post$ begin
  if (select md5(prosrc) from pg_proc where oid='public.rpc_home_agreement_prompts_page_v1(integer,jsonb)'::regprocedure)
    is distinct from 'aa07862def7c2fc4a6b9ee7faef6d0f6' then
    raise exception 'HOME_PROMPTS_PAGE_ROLLBACK_POSTCHECK_FAILED';
  end if;
end $post$;
commit;