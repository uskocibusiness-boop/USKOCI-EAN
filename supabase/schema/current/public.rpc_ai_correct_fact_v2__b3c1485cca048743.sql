CREATE OR REPLACE FUNCTION public.rpc_ai_correct_fact_v2(p_fact_id uuid, p_value jsonb, p_display_value text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_old public.ai_structured_facts%rowtype;
  v_conv public.ai_conversations%rowtype;
  v_display text:=nullif(btrim(p_display_value),'');
  v_new_id uuid:=extensions.gen_random_uuid();
  v_previous_ids uuid[];
  v_value_type text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if v_display is null or char_length(v_display)>1000 then raise exception 'V2_FACT_DISPLAY_INVALID' using errcode='22023'; end if;

  select * into v_old from public.ai_structured_facts where id=p_fact_id;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  select * into v_conv from public.ai_conversations where id=v_old.conversation_id for update;
  if not found or v_conv.account_id<>v_uid then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select * into v_old from public.ai_structured_facts where id=p_fact_id and conversation_id=v_conv.id for update;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_old.fact_key in('need.resolved_location','need.public_photo_paths') then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
  if v_old.superseded_at is not null then raise exception 'SUPERSEDED' using errcode='P0001'; end if;
  if v_old.fact_schema_version<>'NEED_FACT_V2' then raise exception 'V2_FACT_REQUIRED' using errcode='P0001'; end if;
  if v_old.scope<>'NEED_DRAFT' then raise exception 'FACT_SCOPE_NOT_EDITABLE' using errcode='P0001'; end if;


  if v_conv.purpose<>'NEED_INTAKE' or v_conv.status<>'OPEN' or v_conv.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_EDITABLE' using errcode='P0001';
  end if;

  select value_type into v_value_type from private.need_fact_registry where fact_key=v_old.fact_key;
  if not found then raise exception 'V2_FACT_KEY_INVALID' using errcode='22023'; end if;
  perform private.validate_need_v2_fact(v_old.fact_key,p_value);

  with superseded as (
    update public.ai_structured_facts
       set superseded_at=statement_timestamp(),superseded_by=null
     where conversation_id=v_old.conversation_id
       and fact_key=v_old.fact_key
       and superseded_at is null
     returning id
  )
  select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

  insert into public.ai_structured_facts(
    id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
    confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,
    fact_schema_version,value_type,display_value
  ) values (
    v_new_id,v_uid,v_old.conversation_id,v_old.subject_need_id,v_old.fact_key,p_value,
    'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,v_uid,statement_timestamp(),
    'NEED_FACT_V2',v_value_type,v_display
  );

  if cardinality(v_previous_ids)>0 then
    update public.ai_structured_facts set superseded_by=v_new_id where id=any(v_previous_ids);
  end if;

  return v_new_id;
end
$function$
