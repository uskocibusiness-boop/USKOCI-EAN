CREATE OR REPLACE FUNCTION private.agreement_review_deadline_v1(p_agreement_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Fourteen elapsed days from authoritative current-version completion.
 -- No Agreement/update/message date is a substitute for missing completion.
 select x.completed_at+interval '336 hours'
 from public.agreements a
 join public.agreement_execution x on x.agreement_id=a.id and x.agreement_version=a.current_version
 where a.id=p_agreement_id and a.status='COMPLETED' and x.state='COMPLETED'
  and x.completed_at is not null and isfinite(x.completed_at)
  and x.completed_at<=statement_timestamp();
$function$
