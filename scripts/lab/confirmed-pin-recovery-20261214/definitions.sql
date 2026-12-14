-- Existing AI04 result owner only. Apply through the integrated R10 rebind package,
-- never alone on a source-bound LAB/production database. No table/signature/ACL change.
CREATE OR REPLACE FUNCTION public.rpc_ai_confirmed_pin_context_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; saved private.ai_confirmed_pin_results; old_geo jsonb; title_value text; description_value text; stale_prepared boolean:=false;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id and location_revision=p_location_revision) then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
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
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if found then
    if saved.account_id is distinct from p_account_id then
      raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
    if saved.context_hash is not distinct from source->>'sha256' then
      return jsonb_build_object('state','PREPARED','contextHash',saved.context_hash,
        'assistantMessage',saved.assistant_message,'titleDepends',saved.title_depends,'title',saved.title,
        'descriptionDepends',saved.description_depends,'description',saved.description);
    end if;
    -- The confirmed pin is still exact; a later ordinary turn changed its context.
    -- Keep the old result until a validated explicit retry stores its current successor.
    stale_prepared:=true;
  end if;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'requiresExplicitRetry',stale_prepared,
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_store_confirmed_pin_result_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text, p_context_hash text, p_assistant_message text, p_title_depends boolean, p_title text, p_description_depends boolean, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; review jsonb; source jsonb; saved private.ai_confirmed_pin_results; existing uuid;
  current_geo public.ai_structured_facts; previous_geo jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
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
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  review:=private.need_location_review_document(c.id);source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or review->>'revision' is distinct from p_location_revision or review->'confirmed' is distinct from 'true'::jsonb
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
  -- The current context was re-read under the existing account/conversation locks.
  -- Replace only an obsolete context of this same owned pin. Two answers for the
  -- same current context still keep the first durable result and recover it.
  insert into private.ai_confirmed_pin_results as prior(conversation_id,location_revision,account_id,context_hash,
    assistant_message,title_depends,title,description_depends,description)
    values(c.id,p_location_revision,p_account_id,p_context_hash,btrim(p_assistant_message),p_title_depends,p_title,
      p_description_depends,p_description)
    on conflict(conversation_id,location_revision) do update set
      context_hash=excluded.context_hash,assistant_message=excluded.assistant_message,
      title_depends=excluded.title_depends,title=excluded.title,
      description_depends=excluded.description_depends,description=excluded.description,
      created_at=clock_timestamp()
    where prior.account_id=excluded.account_id and prior.context_hash is distinct from excluded.context_hash;
  select * into saved from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('state','PREPARED');
end $function$;

