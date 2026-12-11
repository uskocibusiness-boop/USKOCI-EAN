-- A confirmed map pin is an owned event in the existing NEED conversation. It
-- may add one assistant reply, never a fabricated USER turn. The source revision
-- makes an interrupted acknowledgement idempotent without another message store.
alter table public.ai_messages add column if not exists pin_event_revision text;
alter table public.ai_messages add constraint ai_messages_pin_event_revision_shape
  check (pin_event_revision is null or (role='ASSISTANT' and pin_event_revision ~ '^[0-9a-f]{64}$'));
create unique index ai_messages_pin_event_once on public.ai_messages(conversation_id,pin_event_revision)
  where pin_event_revision is not null;

create function public.rpc_ai_confirmed_pin_context_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text
) returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; old_geo jsonb;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  current_review:=private.need_location_review_document(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or current_review#>'{value,resolvedLocation,points}' is null then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  source:=private.ai_need_turn_context(c.id);
  select * into current_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value into old_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
    order by superseded_at desc limit 1;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point));
end $f$;

create function public.rpc_ai_complete_confirmed_pin_event_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text,p_context_hash text,
  p_assistant_message text
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; existing uuid; source jsonb; assistant_id uuid;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000 then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing,'idempotentReplay',true); end if;
  current_review:=private.need_location_review_document(c.id); source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids,pin_event_revision)
  values(p_account_id,c.id,'ASSISTANT',btrim(p_assistant_message),'ALLOW','{}'::uuid[],p_location_revision)
  returning id into assistant_id;
  return jsonb_build_object('state','DONE','assistantMessageId',assistant_id,'idempotentReplay',false);
end $f$;

revoke all on function public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text),
  public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text)
  from public,anon,authenticated,service_role;
grant execute on function public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text),
  public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text) to service_role;
