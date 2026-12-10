CREATE OR REPLACE FUNCTION private.guard_remaining_search_close_fields()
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

  if new.remaining_search_closed_at is distinct from old.remaining_search_closed_at
     or new.remaining_search_closed_by_account_id is distinct from old.remaining_search_closed_by_account_id
     or new.remaining_search_close_reason is distinct from old.remaining_search_close_reason then
    if current_setting('uskoci.need_lifecycle', true) is distinct from 'CLOSE_REMAINING_SEARCH' then
      raise exception 'REMAINING_SEARCH_STATE_IS_SERVER_OWNED' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$
