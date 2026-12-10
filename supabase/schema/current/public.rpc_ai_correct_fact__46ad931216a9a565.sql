CREATE OR REPLACE FUNCTION public.rpc_ai_correct_fact(p_fact_id uuid, p_value text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid(); v_old public.ai_structured_facts%rowtype; v_conv public.ai_conversations%rowtype;
  v_value text:=nullif(btrim(p_value),''); v_new_id uuid:=extensions.gen_random_uuid(); v_previous_ids uuid[];
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if v_value is null or char_length(v_value)>2000 then raise exception 'FACT_VALUE_INVALID' using errcode='22023'; end if;
  select * into v_old from public.ai_structured_facts where id=p_fact_id;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  select * into v_conv from public.ai_conversations where id=v_old.conversation_id for update;
  if not found or v_conv.account_id<>v_uid then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select * into v_old from public.ai_structured_facts where id=p_fact_id and conversation_id=v_conv.id for update;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_old.superseded_at is not null then raise exception 'SUPERSEDED' using errcode='P0001'; end if;
  if v_old.scope<>'NEED_DRAFT' then raise exception 'FACT_SCOPE_NOT_EDITABLE' using errcode='P0001'; end if;

  if v_conv.purpose<>'NEED_INTAKE' or v_conv.status<>'OPEN' then raise exception 'CONVERSATION_NOT_EDITABLE' using errcode='P0001'; end if;

  with superseded as (
    update public.ai_structured_facts set superseded_at=statement_timestamp(),superseded_by=null
     where conversation_id=v_old.conversation_id and fact_key=v_old.fact_key and superseded_at is null
     returning id
  ) select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

  insert into public.ai_structured_facts(
    id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at
  ) values (
    v_new_id,v_uid,v_old.conversation_id,v_old.subject_need_id,v_old.fact_key,to_jsonb(v_value),'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,v_uid,statement_timestamp()
  );
  if cardinality(v_previous_ids)>0 then update public.ai_structured_facts set superseded_by=v_new_id where id=any(v_previous_ids); end if;
  return v_new_id;
end;
$function$
