CREATE OR REPLACE FUNCTION private.mutual_cancel_effective_status_v1(m private.agreement_mutual_cancellations_v1)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select case when m.status <> 'PENDING' then m.status
    when not exists (select 1 from public.agreements a join public.agreement_execution x on x.agreement_id = a.id
                      where a.id = m.agreement_id and a.status = 'CONFIRMED' and a.current_version = m.agreement_version
                        and x.state = 'CONFIRMED') then 'SUPERSEDED'
    when statement_timestamp() >= m.expires_at then 'EXPIRED'
    else 'PENDING' end;
$function$
