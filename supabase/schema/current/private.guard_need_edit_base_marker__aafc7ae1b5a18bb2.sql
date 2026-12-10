CREATE OR REPLACE FUNCTION private.guard_need_edit_base_marker()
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

  if tg_op='UPDATE' then
    if new.need_edit_base_fingerprint is distinct from old.need_edit_base_fingerprint
       or (old.need_edit_base_fingerprint is not null and (
         new.bound_need_id is distinct from old.bound_need_id or new.account_id is distinct from old.account_id
         or new.purpose is distinct from old.purpose or new.fact_schema_version is distinct from old.fact_schema_version)) then
      raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501';
    end if;
    return new;
  end if;
  if new.need_edit_base_fingerprint is not null then raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501'; end if;
  if new.bound_need_id is not null and new.purpose='NEED_INTAKE' and new.fact_schema_version='NEED_FACT_V2' then
    select * into n from public.needs where id=new.bound_need_id for update;
    if found and n.status in('DRAFT','PUBLISHED','SELECTION') then
      if auth.uid() is null or n.requester_account_id is distinct from auth.uid() or new.account_id is distinct from auth.uid()
         or new.status<>'OPEN' then raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501'; end if;
      perform 1 from public.need_geography where need_id=n.id for share;
      perform 1 from public.need_sensitive where need_id=n.id for share;
      perform 1 from public.need_requirement_details where need_id=n.id for share;
      new.need_edit_base_fingerprint:=private.need_edit_base_marker(n.id);
    end if;
  end if;
  return new;
end;
$function$
