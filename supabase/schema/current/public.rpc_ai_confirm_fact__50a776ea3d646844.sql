CREATE OR REPLACE FUNCTION public.rpc_ai_confirm_fact(p_fact_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); v_fact public.ai_structured_facts%rowtype; v_conv public.ai_conversations%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into v_fact from public.ai_structured_facts where id=p_fact_id;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_fact.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  select * into v_conv from public.ai_conversations where id=v_fact.conversation_id for update;
  if not found or v_conv.account_id<>v_uid then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select * into v_fact from public.ai_structured_facts where id=p_fact_id and conversation_id=v_conv.id for update;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_fact.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_fact.fact_key='need.resolved_location' then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
  if v_fact.superseded_at is not null then raise exception 'SUPERSEDED' using errcode='P0001'; end if;

  if v_conv.status<>'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;
  if v_fact.status='CONFIRMED' then
    if v_fact.confirmed_at is null or v_fact.confirmed_by_user_id is null then raise exception 'CONFIRMED_PROVENANCE_INVALID' using errcode='P0001'; end if;
    return p_fact_id;
  end if;
  update public.ai_structured_facts set status='CONFIRMED',confirmed_at=statement_timestamp(),confirmed_by_user_id=v_uid where id=p_fact_id;
  return p_fact_id;
end;
$function$
