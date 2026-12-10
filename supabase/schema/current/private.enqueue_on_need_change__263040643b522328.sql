CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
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

  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$
