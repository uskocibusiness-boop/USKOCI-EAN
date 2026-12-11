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
  current_geo public.ai_structured_facts; old_geo jsonb; title_value text; description_value text;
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
  select fact_value#>>'{}' into title_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.title' and superseded_at is null;
  select fact_value#>>'{}' into description_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.description' and superseded_at is null;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $f$;

create function public.rpc_ai_complete_confirmed_pin_event_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text,p_context_hash text,
  p_assistant_message text,p_title_depends boolean,p_title text,
  p_description_depends boolean,p_description text
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; existing uuid; source jsonb; assistant_id uuid;
  previous_geo jsonb; current_geo public.ai_structured_facts; key text; value_text text;
  old_fact public.ai_structured_facts; new_id uuid; value_type text; affected uuid[]:='{}'::uuid[];
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000
    or p_title_depends is null or p_description_depends is null
    or (p_title_depends and (p_title is null or char_length(btrim(p_title)) not between 2 and 140))
    or (not p_title_depends and p_title is not null)
    or (p_description_depends and (p_description is null or char_length(btrim(p_description)) not between 2 and 6000))
    or (not p_description_depends and p_description is not null) then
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
  if p_title_depends or p_description_depends then
    select * into current_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
    select fact_value into previous_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
      order by superseded_at desc limit 1;
    if previous_geo is null or previous_geo=current_geo.fact_value then
      raise exception 'PIN_EVENT_REWRITE_INVALID' using errcode='22023'; end if;
  end if;
  foreach key in array array['need.title','need.description'] loop
    value_text:=case key when 'need.title' then p_title else p_description end;
    if value_text is null then continue; end if;
    select * into old_fact from public.ai_structured_facts
      where conversation_id=c.id and fact_key=key and superseded_at is null for update;
    if not found or old_fact.fact_value=to_jsonb(value_text) then continue; end if;
    perform private.validate_need_v2_fact(key,to_jsonb(value_text));
    select r.value_type into value_type from private.need_fact_registry r where r.fact_key=key;
    update public.ai_structured_facts set superseded_at=statement_timestamp() where id=old_fact.id;
    new_id:=extensions.gen_random_uuid();
    insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,
      status,source,scope,confidence,evidence_excerpt,fact_schema_version,value_type,display_value)
    values(new_id,p_account_id,c.id,c.bound_need_id,key,to_jsonb(value_text),'NEEDS_CONFIRMATION','AI_INFERENCE',
      'NEED_DRAFT',1,'Potvrđeno novo javno mesto','NEED_FACT_V2',value_type,left(value_text,1000));
    update public.ai_structured_facts set superseded_by=new_id where id=old_fact.id;
    affected:=array_append(affected,new_id);
  end loop;
  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids,pin_event_revision)
  values(p_account_id,c.id,'ASSISTANT',btrim(p_assistant_message),'ALLOW',affected,p_location_revision)
  returning id into assistant_id;
  return jsonb_build_object('state','DONE','assistantMessageId',assistant_id,'idempotentReplay',false);
end $f$;

revoke all on function public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text),
  public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)
  from public,anon,authenticated,service_role;
grant execute on function public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text),
  public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text) to service_role;
