CREATE OR REPLACE FUNCTION private.home_agreement_facts_v1()
 RETURNS TABLE(id uuid, need_id uuid, current_version integer, created_at timestamp with time zone, title text, state text, mine_role text, counterpart_profile_id uuid, counterpart_name text, terms_known boolean, start_at timestamp with time zone, end_at timestamp with time zone, change_id uuid, change_mine boolean, rating_due boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT a.id,a.need_id,a.current_version,a.created_at,n.title,coalesce(ae.state,a.status),
    CASE WHEN a.requester_account_id=auth.uid() THEN 'narucilac' ELSE 'uskocer' END,
    CASE WHEN a.requester_account_id=auth.uid() THEN a.worker_profile_id ELSE a.requester_profile_id END,
    CASE WHEN a.requester_account_id=auth.uid() THEN wp.display_name ELSE rp.display_name END,
    jsonb_typeof(av.terms)='object',
    coalesce(private.agreement_list_instant_v1(av.terms->>'proposed_start_at'),
      private.agreement_list_instant_v1(av.terms->>'declared_start_at')),
    CASE WHEN private.agreement_list_instant_v1(av.terms->>'proposed_start_at')
      < private.agreement_list_instant_v1(av.terms->>'proposed_end_at')
      THEN private.agreement_list_instant_v1(av.terms->>'proposed_end_at') END,
    change.id,change.proposed_by_account_id=auth.uid(),
    coalesce(a.status='COMPLETED' AND ae.state='COMPLETED'
      AND NOT private.closure_account_restricted(auth.uid())
      AND statement_timestamp()<private.agreement_review_deadline_v1(a.id)
      AND NOT EXISTS(SELECT 1 FROM private.agreement_reviews rv
        WHERE rv.agreement_id=a.id AND rv.reviewer_account_id=auth.uid()),false)
  FROM public.agreements a
  JOIN public.agreement_versions av ON av.agreement_id=a.id AND av.version=a.current_version
  JOIN public.needs n ON n.id=a.need_id
  JOIN public.app_profiles rp ON rp.id=a.requester_profile_id
  JOIN public.app_profiles wp ON wp.id=a.worker_profile_id
  LEFT JOIN public.agreement_execution ae ON ae.agreement_id=a.id
  LEFT JOIN LATERAL (SELECT c.id,c.proposed_by_account_id FROM public.agreement_change_proposals c
    WHERE c.agreement_id=a.id AND c.status='PENDING' ORDER BY c.created_at DESC,c.id DESC LIMIT 1) change ON true
  WHERE auth.uid() IN (a.requester_account_id,a.worker_account_id);
$function$
