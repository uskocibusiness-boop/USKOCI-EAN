CREATE OR REPLACE FUNCTION public.rpc_get_application_provider_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); n public.needs; cap jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=p_worker_profile_id AND p.account_id=u AND p.kind='WORKER' AND p.profile_status='ACTIVE')
 THEN RAISE EXCEPTION 'PROFILE_NOT_OWNED_BY_ACCOUNT' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=p_need_id AND status IN ('PUBLISHED','SELECTION') AND requester_account_id<>u
 AND private.accounts_same_world(requester_account_id,u)
 AND NOT (requester_account_id=ANY(coalesce(rls_private.viewer_block_counterparties(),ARRAY[]::uuid[])));
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 IF n.revision IS DISTINCT FROM p_need_revision THEN RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='P0001'; END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.provider_service_capacity_snapshot_v1(u,n.category_id);
 RETURN jsonb_build_object('accountId',u,'needId',n.id,'needRevision',n.revision,'profileId',p_worker_profile_id,
 'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true) || CASE WHEN (private.taxonomy_need_mixed_declared_v2(n.id) OR (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))) THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,u,private.match_detail_without_calendar(n.id,p_worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$
