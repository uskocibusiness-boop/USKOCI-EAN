CREATE OR REPLACE FUNCTION private.guard_ai_fact_schema()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conversation_schema text;
  v_registry_type text;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  select fact_schema_version
    into v_conversation_schema
    from public.ai_conversations
   where id=new.conversation_id;

  if not found then
    raise exception 'AI_CONVERSATION_NOT_FOUND' using errcode='23503';
  end if;

  if v_conversation_schema is distinct from new.fact_schema_version then
    raise exception 'AI_FACT_SCHEMA_MISMATCH' using errcode='22023';
  end if;

  if new.fact_schema_version='NEED_FACT_V2' then
    select value_type into v_registry_type
      from private.need_fact_registry
     where fact_key=new.fact_key;
    if not found or v_registry_type is distinct from new.value_type then
      raise exception 'V2_FACT_REGISTRY_MISMATCH' using errcode='22023',detail=new.fact_key;
    end if;
    if coalesce(char_length(btrim(new.display_value)),0)<1 then
      raise exception 'V2_FACT_DISPLAY_REQUIRED' using errcode='22023',detail=new.fact_key;
    end if;
    perform private.validate_need_v2_fact(new.fact_key,new.fact_value);
    if new.fact_key='need.verified_identity_required' and new.fact_value='true'::jsonb
     and (tg_op='INSERT' or new.fact_key is distinct from old.fact_key or new.fact_value is distinct from old.fact_value
      or new.conversation_id is distinct from old.conversation_id or new.fact_schema_version is distinct from old.fact_schema_version)
     and (tg_op='INSERT' and new.source='SYSTEM_DERIVED' and new.status='CONFIRMED'
      and new.confirmed_by_user_id=new.account_id and new.confirmed_at is not null
      and exists(select 1 from public.ai_conversations c join public.needs n on n.id=c.bound_need_id
       where c.id=new.conversation_id and c.account_id=new.account_id and n.requester_account_id=c.account_id
        and n.id=new.subject_need_id and n.verified_identity_required and c.purpose='NEED_INTAKE'
        and c.fact_schema_version='NEED_FACT_V2' and c.status='OPEN')) is not true
    then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
  end if;

  return new;
end
$function$
