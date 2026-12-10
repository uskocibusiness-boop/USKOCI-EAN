CREATE OR REPLACE FUNCTION private.guard_resolved_location_fact()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.fact_key<>'need.resolved_location' then return new; end if;
  if tg_op='UPDATE' then
    -- Existing immutable-content/subject-binding/supersession guard remains the owner.
    if new.status is distinct from old.status or new.source is distinct from old.source
      or new.confirmed_by_user_id is distinct from old.confirmed_by_user_id or new.confirmed_at is distinct from old.confirmed_at then
      raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
    return new;
  end if;
  select * into c from public.ai_conversations where id=new.conversation_id for update;
  if auth.uid() is null or new.account_id is distinct from auth.uid() or c.account_id is distinct from auth.uid()
    or c.status is distinct from 'OPEN' or c.purpose is distinct from 'NEED_INTAKE'
    or new.fact_schema_version<>'NEED_FACT_V2' or new.status<>'CONFIRMED' or new.source<>'EXPLICIT_USER_ANSWER'
    or new.confirmed_by_user_id is distinct from auth.uid() or new.confirmed_at is null
    or new.confirmed_at>statement_timestamp() or new.evidence_excerpt is not null then
    raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
  return new;
end;
$function$
