CREATE OR REPLACE FUNCTION private.guard_closed_remaining_search_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('READY','SEEN')
     and exists (
       select 1 from public.needs n
        where n.id = new.need_id
          and n.remaining_search_closed_at is not null
     ) then
    raise exception 'NEED_REMAINING_SEARCH_CLOSED' using errcode='P0001';
  end if;
  return new;
end;
$function$
