CREATE OR REPLACE FUNCTION public.rpc_get_stale_response_capacity_v1(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE a uuid:=auth.uid(); r public.marketplace_responses; n public.needs; cap jsonb;
BEGIN
 IF a IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000'; END IF;
 PERFORM private.closure_assert_open(a);
 SELECT * INTO r FROM public.marketplace_responses WHERE id=p_response_id AND worker_account_id=a;
 IF NOT FOUND THEN RAISE EXCEPTION 'RESPONSE_NOT_OWNED' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=r.need_id;
 IF NOT FOUND OR r.current_version IS DISTINCT FROM p_expected_response_version
   OR n.revision IS DISTINCT FROM p_expected_need_revision THEN
   RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='PT409';
 END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.stale_response_capacity_v1(a,r.id,r.current_version,n.category_id);
 RETURN jsonb_build_object('responseId',r.id,'responseVersion',r.current_version,'needRevision',n.revision,
   'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),
   'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true)
   || CASE WHEN (private.taxonomy_need_mixed_declared_v2(n.id) OR (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))) THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,a,private.match_detail_without_calendar(n.id,r.worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$
