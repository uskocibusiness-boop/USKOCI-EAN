-- AI-04 UNQUALIFIED SOURCE-ONLY CANDIDATE. DO NOT APPLY.
-- Follow-up to 20261211010000_need_confirmed_pin_event.sql.
-- R10 integration must first add AF-D22 closure relation/scope/patch,
-- owner export projection/catalog, retention coverage, and digest/readback tests
-- for both new private tables. Apply only after the base pin migration, as one release.
begin;

create table private.ai_confirmed_pin_pending (
  conversation_id uuid primary key references public.ai_conversations(id) on delete cascade,
  account_id uuid not null,
  location_revision text not null check (location_revision ~ '^[0-9a-f]{64}$'),
  changed_at timestamptz not null default clock_timestamp()
);
create table private.ai_confirmed_pin_results (
  conversation_id uuid not null references public.ai_conversations(id) on delete cascade,
  location_revision text not null check (location_revision ~ '^[0-9a-f]{64}$'),
  account_id uuid not null,
  context_hash text not null check (context_hash ~ '^[0-9a-f]{64}$'),
  assistant_message text not null,
  title_depends boolean not null,
  title text,
  description_depends boolean not null,
  description text,
  created_at timestamptz not null default clock_timestamp(),
  primary key (conversation_id,location_revision),
  check (char_length(btrim(assistant_message)) between 2 and 1000),
  check ((title_depends and title is not null and char_length(btrim(title)) between 2 and 140)
    or (not title_depends and title is null)),
  check ((description_depends and description is not null and char_length(btrim(description)) between 2 and 6000)
    or (not description_depends and description is null))
);
revoke all on private.ai_confirmed_pin_pending,private.ai_confirmed_pin_results from public,anon,authenticated,service_role;

-- The existing confirmed location writer is replaced below. It records only
-- its own exact saved revision when a real resolved pin is confirmed.
create or replace function public.rpc_save_need_location_review(p_conversation_id uuid,p_expected_revision text,p_value jsonb,p_confirmed boolean)
returns jsonb language plpgsql security definer set search_path=pg_catalog
as $f$
declare c public.ai_conversations; before_doc jsonb; after_doc jsonb; wanted jsonb; k text; fv jsonb;
  old_fact public.ai_structured_facts; new_id uuid; display text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_confirmed is distinct from true then raise exception 'LOCATION_CONFIRMATION_REQUIRED' using errcode='22023'; end if;
  if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  wanted:=private.normalize_need_location(p_value);
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid() for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501';
  end if;
  if c.status<>'OPEN' then raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='55000'; end if;
  -- The conversation lock is also taken by the existing AI turn and reviewed-save
  -- commands. Each accepted write updates that row, fencing stale RR snapshots.
  before_doc:=private.need_location_review_document(c.id);
  if before_doc->'confirmed'='true'::jsonb and before_doc->'value'=wanted then
    return jsonb_build_object('saved',true,'idempotentReplay',true,'review',before_doc);
  end if;
  if before_doc->>'revision'<>p_expected_revision then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='40001'; end if;
  update public.ai_conversations set status='OPEN' where id=c.id;
  foreach k in array ARRAY['need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location'] loop
    fv:=wanted->case k when 'need.task_country_code' then 'taskCountryCode' when 'need.task_geography' then 'geography' when 'need.exact_address' then 'exactAddress' when 'need.resolved_location' then 'resolvedLocation' else 'accessNotes' end;
    select * into old_fact from public.ai_structured_facts where conversation_id=c.id and fact_key=k and superseded_at is null for update;
    if found and old_fact.fact_value=fv and old_fact.status='CONFIRMED' then continue; end if;
    if old_fact.id is not null then
      update public.ai_structured_facts set superseded_at=statement_timestamp() where id=old_fact.id;
    end if;
    if fv='null'::jsonb then continue; end if;
    perform private.validate_need_v2_fact(k,fv);
    display:=case when k='need.resolved_location' then 'Potvrđene tačke: '||jsonb_array_length(fv->'points')::text when k='need.task_geography' then
      case when fv->>'mode'='REMOTE' then 'Rad na daljinu' else
        coalesce(fv#>>'{start,city}',fv#>>'{serviceArea,city}',fv#>>'{start,area}',fv#>>'{serviceArea,area}',fv#>>'{start,label}',fv#>>'{serviceArea,label}') end
      else left(fv#>>'{}',1000) end;
    new_id:=extensions.gen_random_uuid();
    insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
      confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
    values(new_id,auth.uid(),c.id,c.bound_need_id,k,fv,'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,auth.uid(),statement_timestamp(),
      'NEED_FACT_V2',case when k in ('need.task_geography','need.resolved_location') then 'OBJECT' else 'TEXT' end,display);
    if old_fact.id is not null then update public.ai_structured_facts set superseded_by=new_id where id=old_fact.id; end if;
  end loop;
  after_doc:=private.need_location_review_document(c.id);
  if after_doc->'confirmed'='true'::jsonb
    and jsonb_typeof(wanted#>'{resolvedLocation,points}')='array'
    and jsonb_array_length(wanted#>'{resolvedLocation,points}')>0 then
    insert into private.ai_confirmed_pin_pending(conversation_id,account_id,location_revision)
      values(c.id,c.account_id,after_doc->>'revision')
      on conflict(conversation_id) do update set account_id=excluded.account_id,
        location_revision=excluded.location_revision,changed_at=clock_timestamp();
  end if;
  return jsonb_build_object('saved',true,'idempotentReplay',false,'review',after_doc);
end;
$f$;

-- Both a new signed review and an already prepared review command must wait.
-- The review/command writers already hold the conversation lock; completion
-- takes that same lock before deleting the pending marker.
create function private.ai_pin_guard_review() returns trigger language plpgsql security definer set search_path=pg_catalog as $f$
declare cid uuid;
begin
  if tg_table_name='ai_task_reviews' then
    cid:=(to_jsonb(new)->>'conversation_id')::uuid;
  else
    select r.conversation_id into cid from private.ai_task_reviews r
      where r.id=(to_jsonb(new)->>'review_id')::uuid;
  end if;
  if exists(select 1 from private.ai_confirmed_pin_pending p where p.conversation_id=cid) then
    raise exception 'PIN_EVENT_PENDING' using errcode='PT409';
  end if;
  return new;
end $f$;
create trigger ai_pin_guard_review_insert before insert on private.ai_task_reviews
  for each row execute function private.ai_pin_guard_review();
create trigger ai_pin_guard_command_insert before insert or update of state on private.ai_task_review_commands
  for each row execute function private.ai_pin_guard_review();
revoke all on function private.ai_pin_guard_review() from public,anon,authenticated,service_role;

create function public.rpc_get_ai_confirmed_pin_state(p_conversation_id uuid) returns jsonb
language plpgsql stable security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; review jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid();
  if not found or c.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id) then
    return jsonb_build_object('state','SETTLED');
  end if;
  review:=private.need_location_review_document(c.id);
  return jsonb_build_object('state','PENDING','revision',case when review->'confirmed'='true'::jsonb
    and review->>'revision'=(select p.location_revision from private.ai_confirmed_pin_pending p where p.conversation_id=c.id)
    then review->>'revision' else null end);
end $f$;
revoke all on function public.rpc_get_ai_confirmed_pin_state(uuid) from public,anon,authenticated,service_role;
grant execute on function public.rpc_get_ai_confirmed_pin_state(uuid) to authenticated;

create function public.rpc_ai_store_confirmed_pin_result_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text,p_context_hash text,
  p_assistant_message text,p_title_depends boolean,p_title text,
  p_description_depends boolean,p_description text
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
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
  insert into private.ai_confirmed_pin_results(conversation_id,location_revision,account_id,context_hash,
    assistant_message,title_depends,title,description_depends,description)
    values(c.id,p_location_revision,p_account_id,p_context_hash,btrim(p_assistant_message),p_title_depends,p_title,
      p_description_depends,p_description) on conflict do nothing;
  select * into saved from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('state','PREPARED');
end $f$;
revoke all on function public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)
  from public,anon,authenticated,service_role;
grant execute on function public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text) to service_role;

create or replace function public.rpc_ai_confirmed_pin_context_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text
) returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; saved private.ai_confirmed_pin_results; old_geo jsonb; title_value text; description_value text;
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
    if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from source->>'sha256' then
      raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
    return jsonb_build_object('state','PREPARED','contextHash',saved.context_hash,
      'assistantMessage',saved.assistant_message,'titleDepends',saved.title_depends,'title',saved.title,
      'descriptionDepends',saved.description_depends,'description',saved.description);
  end if;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $f$;
create or replace function public.rpc_ai_complete_confirmed_pin_event_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text,p_context_hash text,
  p_assistant_message text,p_title_depends boolean,p_title text,
  p_description_depends boolean,p_description text
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; existing uuid; source jsonb; assistant_id uuid;
  previous_geo jsonb; current_geo public.ai_structured_facts; key text; value_text text;
  old_fact public.ai_structured_facts; saved private.ai_confirmed_pin_results; new_id uuid; value_type text; affected uuid[]:='{}'::uuid[];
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
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if not found or saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_NOT_PREPARED' using errcode='PT409'; end if;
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
  delete from private.ai_confirmed_pin_pending where conversation_id=c.id and location_revision=p_location_revision;
  delete from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  return jsonb_build_object('state','DONE','assistantMessageId',assistant_id,'idempotentReplay',false);
end $f$;
commit;
