CREATE OR REPLACE FUNCTION private.enqueue_dispatch(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Dopuna 10 t.10: a publication is distributed once. When its revision already reached everybody (DISTRIBUTION_COMPLETE),
  -- a later re-queue (a cancelled Dogovor, a reopened search, a status change) is not a new publication and adds nothing.
  insert into private.dispatch_schedule (need_id, next_run_at)
  select p_need_id, p_at
   where not exists (select 1 from public.dispatch_rounds r join public.needs n on n.id = r.need_id and n.revision = r.need_revision
                      where r.need_id = p_need_id and r.stop_reason = 'DISTRIBUTION_COMPLETE')
  on conflict (need_id) do update
    set next_run_at = least(private.dispatch_schedule.next_run_at, excluded.next_run_at),
        updated_at = statement_timestamp();
$function$
