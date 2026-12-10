CREATE OR REPLACE FUNCTION private.guard_need_resolved_location_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and new.resolved_location is not null) or (tg_op='UPDATE' and new.resolved_location is distinct from old.resolved_location) then
    select * into n from public.needs where id=new.need_id;
    if auth.uid() is null or n.requester_account_id is distinct from auth.uid() or n.status is distinct from 'DRAFT'
      or exists(select 1 from public.agreements where need_id=new.need_id) or exists(select 1 from public.need_selections where need_id=new.need_id) then
      raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='42501'; end if;
  end if;
  return new;
end;
$function$
