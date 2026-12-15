-- Vraćanje paketa lab_retire_unreachable_20261216.sql: tačne definicije i prava pre brisanja.
begin;
CREATE OR REPLACE FUNCTION private.agreement_location_receipt(c private.agreement_location_commands)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'clientRequestId',c.client_request_id,'kind',c.kind,'state',c.state,'inputSha256',c.input_hash,'recordedAt',c.created_at,'authoritative',true);
$function$;
revoke all on function private.agreement_location_receipt(private.agreement_location_commands) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION private.jsonb_text_array(p_value jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(array_agg(x.value), '{}'::text[])
    from jsonb_array_elements_text(coalesce(p_value, '[]'::jsonb)) as x(value)
$function$;
revoke all on function private.jsonb_text_array(jsonb) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.rpc_ai_apply_interview_turn_service(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conv public.ai_conversations%rowtype;
  v_item jsonb;
  v_key text;
  v_value text;
  v_evidence text;
  v_confidence numeric;
  v_fact_id uuid;
  v_fact_ids uuid[] := '{}'::uuid[];
  v_previous_ids uuid[];
  v_user_message_id uuid;
  v_assistant_message_id uuid;
  v_proposals jsonb := coalesce(p_proposals, '[]'::jsonb);
begin
  if p_account_id is null or p_conversation_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22004'; end if;
  if coalesce(char_length(btrim(p_user_message)),0) < 1 or char_length(btrim(p_user_message)) > 4000 then raise exception 'USER_MESSAGE_INVALID' using errcode='22023'; end if;
  if coalesce(char_length(btrim(p_assistant_message)),0) < 1 or char_length(btrim(p_assistant_message)) > 1000 then raise exception 'ASSISTANT_MESSAGE_INVALID' using errcode='22023'; end if;
  if p_safety not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then raise exception 'SAFETY_DECISION_INVALID' using errcode='22023'; end if;
  if jsonb_typeof(v_proposals) <> 'array' or jsonb_array_length(v_proposals) > 10 then raise exception 'PROPOSALS_INVALID' using errcode='22023'; end if;

  select * into v_conv from public.ai_conversations where id=p_conversation_id for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id <> p_account_id then raise exception 'CONVERSATION_OWNER_MISMATCH' using errcode='42501'; end if;
  if v_conv.purpose <> 'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;
  if v_conv.status <> 'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;

  for v_item in select value from jsonb_array_elements(v_proposals)
  loop
    if jsonb_typeof(v_item) <> 'object' then raise exception 'PROPOSAL_OBJECT_REQUIRED' using errcode='22023'; end if;
    v_key := nullif(btrim(v_item->>'key'),'');
    v_value := nullif(btrim(v_item->>'value'),'');
    v_evidence := nullif(btrim(v_item->>'evidence'),'');
    if v_key is null or v_key not in ('naslov','opis','kategorija','datum','vreme','polaziste','odrediste','osoba','vozilo','uslovi','mode','execution_location_mode') then raise exception 'FACT_KEY_INVALID' using errcode='22023',detail=coalesce(v_key,'NULL'); end if;
    if v_value is null or char_length(v_value) > 2000 then raise exception 'FACT_VALUE_INVALID' using errcode='22023',detail=v_key; end if;
    if v_evidence is null or char_length(v_evidence) > 500 then raise exception 'FACT_EVIDENCE_INVALID' using errcode='22023',detail=v_key; end if;
    begin v_confidence := (v_item->>'confidence')::numeric; exception when invalid_text_representation then raise exception 'FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end;
    if v_confidence is null or v_confidence < 0 or v_confidence > 1 then raise exception 'FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end if;

    v_fact_id := extensions.gen_random_uuid();
    with superseded as (
      update public.ai_structured_facts
         set superseded_at=statement_timestamp(), superseded_by=null
       where conversation_id=p_conversation_id and fact_key=v_key and superseded_at is null
       returning id
    ) select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

    insert into public.ai_structured_facts(
      id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,confidence,evidence_excerpt
    ) values (
      v_fact_id,p_account_id,p_conversation_id,v_conv.bound_need_id,v_key,to_jsonb(v_value),'NEEDS_CONFIRMATION','AI_INFERENCE','NEED_DRAFT',v_confidence,v_evidence
    );

    if cardinality(v_previous_ids) > 0 then
      update public.ai_structured_facts set superseded_by=v_fact_id where id=any(v_previous_ids);
    end if;
    v_fact_ids := array_append(v_fact_ids,v_fact_id);
  end loop;

  insert into public.ai_messages(account_id,conversation_id,role,body)
  values(p_account_id,p_conversation_id,'USER',btrim(p_user_message)) returning id into v_user_message_id;
  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids)
  values(p_account_id,p_conversation_id,'ASSISTANT',btrim(p_assistant_message),p_safety,v_fact_ids) returning id into v_assistant_message_id;

  return jsonb_build_object('conversationId',p_conversation_id,'userMessageId',v_user_message_id,'assistantMessageId',v_assistant_message_id,'proposedCount',cardinality(v_fact_ids),'proposedFactIds',to_jsonb(v_fact_ids),'safety',p_safety,'authoritative',true);
end;
$function$;
revoke all on function public.rpc_ai_apply_interview_turn_service(uuid,uuid,text,text,text,jsonb) from public, anon, authenticated, service_role;
grant execute on function public.rpc_ai_apply_interview_turn_service(uuid,uuid,text,text,text,jsonb) to service_role;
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
$function$;
revoke all on function public.rpc_ai_correct_fact(uuid,text) from public, anon, authenticated, service_role;
grant execute on function public.rpc_ai_correct_fact(uuid,text) to service_role;
grant execute on function public.rpc_ai_correct_fact(uuid,text) to authenticated;
CREATE OR REPLACE FUNCTION public.rpc_ai_open_conversation(p_purpose text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare uid uuid := auth.uid(); v_id uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_purpose not in ('NEED_INTAKE','APPLICATION','PROFILE') then
    raise exception 'BAD_PURPOSE' using errcode = 'P0001'; end if;
  insert into public.ai_conversations (account_id, purpose) values (uid, p_purpose) returning id into v_id;
  return v_id;
end;
$function$;
revoke all on function public.rpc_ai_open_conversation(text) from public, anon, authenticated, service_role;
grant execute on function public.rpc_ai_open_conversation(text) to service_role;
grant execute on function public.rpc_ai_open_conversation(text) to authenticated;
CREATE OR REPLACE FUNCTION public.rpc_ai_propose_fact(p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric DEFAULT NULL::numeric, p_evidence text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception using
    errcode = '42501',
    message = 'LEGACY_RPC_RETIRED',
    hint = 'AI proposals are written only by the service-owned interview turn command.';
end
$function$;
revoke all on function public.rpc_ai_propose_fact(uuid,text,jsonb,text,text,numeric,text) from public, anon, authenticated, service_role;
grant execute on function public.rpc_ai_propose_fact(uuid,text,jsonb,text,text,numeric,text) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_ai_publish_need(p_conversation_id uuid, p_profile_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_account_id uuid := auth.uid();
begin
  if v_account_id is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  raise exception 'PACKAGE_4_NOT_READY'
    using
      errcode = 'P0001',
      detail = 'AI publish is fail-closed during PRE-P4 integrity repair.',
      hint = 'Use the canonical non-AI Need flow until human review and safety validation are implemented.';
end;
$function$;
revoke all on function public.rpc_ai_publish_need(uuid,uuid) from public, anon, authenticated, service_role;
grant execute on function public.rpc_ai_publish_need(uuid,uuid) to service_role;
grant execute on function public.rpc_ai_publish_need(uuid,uuid) to authenticated;
CREATE OR REPLACE FUNCTION public.rpc_confirm_need_edit(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id, ''));
  v_request_hash text;
  v_existing private.need_edit_commands%rowtype;
  v_need public.needs%rowtype;
  v_before jsonb;
  v_after jsonb;
  v_event_id uuid;
  v_result jsonb;
  v_private jsonb;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'NEED_ID_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;
  if p_material is null or jsonb_typeof(p_material) <> 'object' then
    raise exception 'MATERIAL_OBJECT_REQUIRED' using errcode='22023';
  end if;

  if (p_material - array[
    'title','description','category','requiredSlots','mode','requesterPriceRsd',
    'requiredSkills','requiredTools','requiredVehicles','requiredLicenses',
    'minimumExperienceYears','verifiedIdentityRequired','scheduleKind','startsAt','endsAt',
    'executionLocationMode','approximateLat','approximateLng','approximateCity','approximateArea',
    'publicPhotoPaths','privateLocation'
  ]) <> '{}'::jsonb then
    raise exception 'UNSUPPORTED_MATERIAL_FIELD' using errcode='22023';
  end if;

  if not (p_material ?& array[
    'title','description','category','requiredSlots','mode','requesterPriceRsd',
    'requiredSkills','requiredTools','requiredVehicles','requiredLicenses',
    'minimumExperienceYears','verifiedIdentityRequired','scheduleKind','startsAt','endsAt',
    'executionLocationMode','approximateLat','approximateLng','approximateCity','approximateArea',
    'publicPhotoPaths','privateLocation'
  ]) then
    raise exception 'FULL_MATERIAL_SNAPSHOT_REQUIRED' using errcode='22023';
  end if;

  if jsonb_typeof(p_material->'requiredSkills') <> 'array'
     or jsonb_typeof(p_material->'requiredTools') <> 'array'
     or jsonb_typeof(p_material->'requiredVehicles') <> 'array'
     or jsonb_typeof(p_material->'requiredLicenses') <> 'array'
     or jsonb_typeof(p_material->'publicPhotoPaths') <> 'array' then
    raise exception 'MATERIAL_ARRAY_FIELD_INVALID' using errcode='22023';
  end if;

  if jsonb_typeof(p_material->'privateLocation') not in ('object','null') then
    raise exception 'PRIVATE_LOCATION_INVALID' using errcode='22023';
  end if;

  if p_material->'privateLocation' ? 'resolvedLocation' then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to(jsonb_build_object(
        'needId', p_need_id,
        'expectedRevision', p_expected_revision,
        'material', p_material
      )::text, 'UTF8'),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4404));

  select * into v_existing
    from private.need_edit_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay', true);
  end if;

  select * into v_need from public.needs n where n.id = p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id <> v_actor then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision <> p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_EDITABLE_PUBLIC_STATE' using errcode='P0001'; end if;

  if exists (select 1 from public.agreements a where a.need_id = v_need.id)
     or exists (select 1 from public.need_selections s where s.need_id = v_need.id)
     or exists (select 1 from public.marketplace_responses r where r.need_id = v_need.id and r.status<>'DRAFT') then
    raise exception 'NEED_EDIT_LOCKED_AFTER_FIRST_APPLICATION' using errcode='P0001';
  end if;

  -- PED01: this legacy writer only edits public tasks; successful replay above remains readable.
  raise exception 'PUBLISHED_TASK_EDIT_NOT_READY' using errcode='P0001';

  v_before := private.need_material_snapshot(v_need.id);
  if v_before is null then raise exception 'NEED_SNAPSHOT_FAILED' using errcode='P0001'; end if;

  v_private := p_material->'privateLocation';

  perform set_config('uskoci.need_lifecycle', 'CONFIRM_EDIT', true);
  update public.needs n
     set title = btrim(p_material->>'title'),
         description = btrim(p_material->>'description'),
         category = btrim(p_material->>'category'),
         required_slots = (p_material->>'requiredSlots')::integer,
         mode = p_material->>'mode',
         requester_price_rsd = (p_material->>'requesterPriceRsd')::integer,
         required_skills = private.jsonb_text_array(p_material->'requiredSkills'),
         required_tools = private.jsonb_text_array(p_material->'requiredTools'),
         required_vehicles = private.jsonb_text_array(p_material->'requiredVehicles'),
         required_licenses = private.jsonb_text_array(p_material->'requiredLicenses'),
         minimum_experience_years = (p_material->>'minimumExperienceYears')::integer,
         verified_identity_required = (p_material->>'verifiedIdentityRequired')::boolean,
         schedule_kind = p_material->>'scheduleKind',
         starts_at = (p_material->>'startsAt')::timestamptz,
         ends_at = (p_material->>'endsAt')::timestamptz,
         execution_location_mode = p_material->>'executionLocationMode',
         approximate_lat = (p_material->>'approximateLat')::numeric,
         approximate_lng = (p_material->>'approximateLng')::numeric,
         approximate_city = coalesce(p_material->>'approximateCity',''),
         approximate_area = coalesce(p_material->>'approximateArea',''),
         public_photo_paths = private.jsonb_text_array(p_material->'publicPhotoPaths'),
         status = 'DRAFT',
         revision = v_need.revision + 1,
         published_at = null,
         urgent = false,
         urgent_activated_at = null,
         urgent_expires_at = null,
         urgent_policy_version = null,
         updated_at = statement_timestamp()
   where n.id = v_need.id
     and n.revision = v_need.revision
     and n.status in ('PUBLISHED','SELECTION')
  returning n.* into v_need;
  perform set_config('uskoci.need_lifecycle', '', true);

  if not found then raise exception 'NEED_EDIT_CONFLICT' using errcode='PT409'; end if;

  insert into public.need_sensitive(need_id, exact_address, access_notes, exact_lat, exact_lng, updated_at)
  values (
    v_need.id,
    case when jsonb_typeof(v_private)='object' then coalesce(v_private->>'exactAddress','') else '' end,
    case when jsonb_typeof(v_private)='object' then coalesce(v_private->>'accessNotes','') else '' end,
    case when jsonb_typeof(v_private)='object' then (v_private->>'exactLat')::numeric else null end,
    case when jsonb_typeof(v_private)='object' then (v_private->>'exactLng')::numeric else null end,
    statement_timestamp()
  )
  on conflict (need_id) do update
    set exact_address = excluded.exact_address,
        access_notes = excluded.access_notes,
        exact_lat = excluded.exact_lat,
        exact_lng = excluded.exact_lng,
        updated_at = excluded.updated_at;

  -- Legacy scalar edit remains available, but cannot attest or retain route pins.
  if exists(select 1 from public.need_sensitive where need_id=v_need.id and resolved_location is not null) then
    update public.needs set approximate_lat=null,approximate_lng=null where id=v_need.id;
  end if;
  update public.need_sensitive set resolved_location=null,exact_lat=null,exact_lng=null where need_id=v_need.id and resolved_location is not null;
  delete from private.dispatch_schedule where need_id = v_need.id;

  v_after := private.need_material_snapshot(v_need.id);
  if v_after is not distinct from v_before then
    raise exception 'NO_MATERIAL_CHANGE' using errcode='22023';
  end if;

  insert into private.need_revision_events(
    need_id, from_revision, to_revision, from_status,
    previous_material_snapshot, new_material_snapshot, created_by_account_id
  ) values (
    v_need.id, p_expected_revision, v_need.revision,
    case when v_need.status='DRAFT' then 'PUBLISHED_OR_SELECTION' else v_need.status end,
    v_before, v_after, v_actor
  ) returning id into v_event_id;

  perform private.audit_marketplace(
    v_actor,
    'NEED_EDIT_CONFIRMED',
    'NEED',
    v_need.id,
    v_need.revision,
    jsonb_build_object('fromRevision', p_expected_revision, 'toRevision', v_need.revision, 'revisionEventId', v_event_id)
  );

  v_result := jsonb_build_object(
    'needId', v_need.id,
    'fromRevision', p_expected_revision,
    'revision', v_need.revision,
    'status', v_need.status,
    'revisionEventId', v_event_id,
    'requiresReadmission', true,
    'idempotentReplay', false,
    'authoritative', true
  );

  insert into private.need_edit_commands(
    requester_account_id, client_request_id, request_hash,
    need_id, from_revision, to_revision, revision_event_id, result
  ) values (
    v_actor, v_request_id, v_request_hash,
    v_need.id, p_expected_revision, v_need.revision, v_event_id, v_result
  );

  return v_result;
end;
$function$;
revoke all on function public.rpc_confirm_need_edit(uuid,integer,text,jsonb) from public, anon, authenticated, service_role;
grant execute on function public.rpc_confirm_need_edit(uuid,integer,text,jsonb) to authenticated;
grant execute on function public.rpc_confirm_need_edit(uuid,integer,text,jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_list_my_agreements()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select coalesce(jsonb_agg(x.payload order by x.created_at desc), '[]'::jsonb)
    into v_result
    from (
      select
        a.created_at,
        jsonb_build_object(
          'id', a.id,
          'currentVersion', a.current_version,
          'status', coalesce(ae.state, a.status),
          'agreementStatus', a.status,
          'title', n.title,
          'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
          'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
          'requiredSlots', n.required_slots,
          'startsAt', n.starts_at,
          'terms', av.terms,
          'requesterAccountId', a.requester_account_id,
          'workerAccountId', a.worker_account_id,
          'requesterName', rp.display_name,
          'workerName', wp.display_name,
          'executionMode', ae.mode,
          'requesterDeadlineAt', ae.requester_deadline_at,
          'problemOpened', (ae.problem_opened_at is not null),
          'myPhoneShared', exists (
            select 1 from public.access_grants g
             where g.agreement_id = a.id
               and g.channel = 'PHONE'
               and g.granted_by_account_id = v_uid
               and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
               and (g.expires_at is null or g.expires_at > statement_timestamp())
          ),
          'theirPhone', case
            when a.status = 'CONFIRMED' and exists (
              select 1 from public.access_grants g
               where g.agreement_id = a.id
                 and g.channel = 'PHONE'
                 and g.granted_to_account_id = v_uid
                 and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
                 and (g.expires_at is null or g.expires_at > statement_timestamp())
            ) then (
              select nullif(btrim(acc.phone), '')
                from public.app_accounts acc
               where acc.id = case when v_uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end
            )
            else null
          end,
          'createdAt', a.created_at
        ) as payload
      from public.agreements a
      join public.agreement_versions av
        on av.agreement_id = a.id and av.version = a.current_version
      join public.needs n on n.id = a.need_id
      join public.app_profiles rp on rp.id = a.requester_profile_id
      join public.app_profiles wp on wp.id = a.worker_profile_id
      left join public.agreement_execution ae on ae.agreement_id = a.id
      where v_uid in (a.requester_account_id, a.worker_account_id)
    ) x;

  return v_result;
end;
$function$;
revoke all on function public.rpc_list_my_agreements() from public, anon, authenticated, service_role;
grant execute on function public.rpc_list_my_agreements() to service_role;
grant execute on function public.rpc_list_my_agreements() to authenticated;
CREATE OR REPLACE FUNCTION public.rpc_propose_agreement_change(p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception using
    errcode = '42501',
    message = 'LEGACY_RPC_RETIRED',
    hint = 'Use rpc_propose_agreement_change_v2 and rpc_respond_agreement_change.';
end
$function$;
revoke all on function public.rpc_propose_agreement_change(uuid,integer,jsonb,text,text) from public, anon, authenticated, service_role;
grant execute on function public.rpc_propose_agreement_change(uuid,integer,jsonb,text,text) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_read_agreement_current_location(p_expected_user_id uuid, p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; e public.agreement_execution; can_use boolean; point jsonb; requested timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'AGREEMENT_NOT_AVAILABLE' using errcode='42501'; end if;
 select * into e from public.agreement_execution where agreement_id=a.id;
 can_use:=coalesce(a.status='CONFIRMED' and e.agreement_version=a.current_version and e.state in('CONFIRMED','AWAITING_REQUESTER')
   and e.mode in('PHYSICAL','PICKUP_DELIVERY') and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,clock_timestamp()),false);
 if can_use then
  select c.created_at into requested from private.agreement_location_commands c
   where c.agreement_id=a.id and c.agreement_version=a.current_version and c.kind='REQUEST' and c.state='COMMITTED'
   and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,c.created_at) order by c.created_at desc,c.client_request_id desc limit 1;
  select jsonb_build_object('latitude',p.latitude,'longitude',p.longitude,'accuracyMeters',p.accuracy_meters,
   'capturedAt',p.captured_at,'sharedAt',p.shared_at) into point
   from private.agreement_location_points p join private.agreement_location_commands c using(actor_account_id,client_request_id)
   where c.agreement_id=a.id and c.agreement_version=a.current_version and c.state='COMMITTED' and c.kind='SHARE'
   and c.actor_account_id=a.worker_account_id and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,p.shared_at)
   order by p.shared_at desc,p.client_request_id desc limit 1;
 end if;
 return jsonb_build_object('agreementId',a.id,'agreementVersion',a.current_version,'role',case when u=a.worker_account_id then 'WORKER' else 'REQUESTER' end,
  'canShare',can_use and u=a.worker_account_id,'canRequest',can_use and u=a.requester_account_id,
  'requestedAt',requested,'point',point,'authoritative',true);
end; $function$;
revoke all on function public.rpc_read_agreement_current_location(uuid,uuid) from public, anon, authenticated, service_role;
grant execute on function public.rpc_read_agreement_current_location(uuid,uuid) to authenticated;
grant execute on function public.rpc_read_agreement_current_location(uuid,uuid) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_read_agreement_location_command(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); c private.agreement_location_commands;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 select * into c from private.agreement_location_commands where actor_account_id=u and agreement_id=p_agreement_id and client_request_id=p_client_request_id;
 return jsonb_build_object('found',found,'command',case when found then private.agreement_location_receipt(c) else null end);
end; $function$;
revoke all on function public.rpc_read_agreement_location_command(uuid,uuid,uuid) from public, anon, authenticated, service_role;
grant execute on function public.rpc_read_agreement_location_command(uuid,uuid,uuid) to authenticated;
grant execute on function public.rpc_read_agreement_location_command(uuid,uuid,uuid) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_assign_worker_skills_service(p_worker_account_id uuid, p_skill_labels text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
  IF auth.role() NOT IN ('service_role', 'authenticated') THEN
    RAISE EXCEPTION 'PERMISSION_DENIED' USING errcode='42501';
  END IF;
  RETURN private.sync_worker_skills_to_taxonomy_capabilities(p_worker_account_id, p_skill_labels);
END $function$;
revoke all on function public.rpc_taxonomy_assign_worker_skills_service(uuid,text[]) from public, anon, authenticated, service_role;
grant execute on function public.rpc_taxonomy_assign_worker_skills_service(uuid,text[]) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_ensure_path_service(p_path text[], p_execution_location_mode text DEFAULT 'STATIONARY'::text, p_related_labels text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
 RAISE EXCEPTION 'LEGACY_AUTO_CATEGORY_PATH_DISABLED_USE_REVIEWED_ADMISSION'
 USING ERRCODE='42501';
END $function$;
revoke all on function public.rpc_taxonomy_ensure_path_service(text[],text,text[]) from public, anon, authenticated, service_role;
grant execute on function public.rpc_taxonomy_ensure_path_service(text[],text,text[]) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_write_agreement_current_location(p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; e public.agreement_execution; c private.agreement_location_commands;
 h text; lat double precision; lon double precision; accuracy double precision; captured timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 if p_agreement_id is null or p_agreement_version is null or p_agreement_version<1 or p_client_request_id is null
 or p_kind is null or p_kind not in('REQUEST','SHARE') or p_input_sha256 is null or p_input_sha256 !~ '^[0-9a-f]{64}$' or p_cancel is null
 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'AGREEMENT_NOT_AVAILABLE' using errcode='42501'; end if;
 perform private.closure_assert_open(a.requester_account_id,a.worker_account_id);
 perform pg_advisory_xact_lock(hashtextextended('uskoci:location-command:'||u::text||':'||p_client_request_id::text,138));
 select * into c from private.agreement_location_commands where actor_account_id=u and client_request_id=p_client_request_id;
 if found then
  if c.agreement_id<>a.id or c.agreement_version<>p_agreement_version or c.kind<>p_kind or c.input_hash<>p_input_sha256
  then raise exception 'LOCATION_KEY_REUSED' using errcode='22023'; end if;
  if p_cancel or c.state='CANCELLED' then return private.agreement_location_receipt(c); end if;
 end if;
 if p_cancel then
  insert into private.agreement_location_commands(actor_account_id,client_request_id,agreement_id,agreement_version,kind,state,input_hash)
  values(u,p_client_request_id,a.id,p_agreement_version,p_kind,'CANCELLED',p_input_sha256) returning * into c;
  return private.agreement_location_receipt(c);
 end if;
 if p_kind='REQUEST' then
  if p_point is not null then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
 else
  if p_point is null or jsonb_typeof(p_point)<>'object' or (select count(*) from jsonb_object_keys(p_point))<>4
  or not p_point ?& array['latitude','longitude','accuracyMeters','capturedAt']
  or jsonb_typeof(p_point->'latitude')<>'number' or jsonb_typeof(p_point->'longitude')<>'number'
  or jsonb_typeof(p_point->'accuracyMeters')<>'number' or jsonb_typeof(p_point->'capturedAt')<>'string'
  then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  begin
   lat:=(p_point->>'latitude')::double precision;lon:=(p_point->>'longitude')::double precision;
   accuracy:=(p_point->>'accuracyMeters')::double precision;captured:=(p_point->>'capturedAt')::timestamptz;
  exception when others then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end;
  if not(lat between -90 and 90) or not(lon between -180 and 180) or not(accuracy>=0 and accuracy<'Infinity'::float8) or not isfinite(captured)
  then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
 end if;
 h:=encode(extensions.digest(jsonb_build_object('agreement',a.id,'version',p_agreement_version,'kind',p_kind,'point',p_point)::text,'sha256'),'hex');
 if c.actor_account_id is not null then
  if c.semantic_hash<>h then raise exception 'LOCATION_KEY_REUSED' using errcode='22023'; end if;
  return private.agreement_location_receipt(c);
 end if;
 select * into a from public.agreements where id=a.id for update;
 select * into e from public.agreement_execution where agreement_id=a.id for update;
 perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 if a.current_version<>p_agreement_version then raise exception 'VERSION_CONFLICT' using errcode='PT409'; end if;
 if a.status<>'CONFIRMED' or e.agreement_id is null or e.agreement_version<>a.current_version
 or e.state not in('CONFIRMED','AWAITING_REQUESTER') or e.mode not in('PHYSICAL','PICKUP_DELIVERY')
 then raise exception 'LOCATION_NOT_AVAILABLE' using errcode='42501'; end if;
 if (p_kind='SHARE' and u<>a.worker_account_id) or (p_kind='REQUEST' and u<>a.requester_account_id)
 then raise exception 'LOCATION_NOT_AVAILABLE' using errcode='42501'; end if;
 insert into private.agreement_location_commands(actor_account_id,client_request_id,agreement_id,agreement_version,kind,state,input_hash,semantic_hash)
 values(u,p_client_request_id,a.id,a.current_version,p_kind,'COMMITTED',p_input_sha256,h) returning * into c;
 if p_kind='SHARE' then
  insert into private.agreement_location_points(actor_account_id,client_request_id,latitude,longitude,accuracy_meters,captured_at)
  values(u,p_client_request_id,lat,lon,accuracy,captured);
 end if;
 return private.agreement_location_receipt(c);
end; $function$;
revoke all on function public.rpc_write_agreement_current_location(uuid,uuid,integer,uuid,text,text,jsonb,boolean) from public, anon, authenticated, service_role;
grant execute on function public.rpc_write_agreement_current_location(uuid,uuid,integer,uuid,text,text,jsonb,boolean) to authenticated;
grant execute on function public.rpc_write_agreement_current_location(uuid,uuid,integer,uuid,text,text,jsonb,boolean) to service_role;
CREATE OR REPLACE FUNCTION private.taxonomy_browse_children_v1(p_scope text, p_parent_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_children jsonb;
 v_total integer;
BEGIN
 IF p_scope NOT IN ('ON_SITE','REMOTE') OR p_scope IS NULL
 OR p_limit IS NULL OR p_limit<1 OR p_limit>100
 OR p_offset IS NULL OR p_offset<0 OR p_offset>100000 THEN
  RETURN jsonb_build_object('action','INVALID_SCOPE_OR_PAGING',
    'notificationAuthority','NONE');
 END IF;
 IF p_parent_id IS NOT NULL AND NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE c.id=p_parent_id AND c.state<>'RETIRED'
     AND m.execution_scope=p_scope
 ) THEN
  RETURN jsonb_build_object('action','PARENT_NOT_IN_SCOPE',
   'scope',p_scope,'notificationAuthority','NONE');
 END IF;
 SELECT count(*) INTO v_total
 FROM private.work_taxonomy_categories c
 JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
 WHERE m.execution_scope=p_scope
   AND c.parent_id IS NOT DISTINCT FROM p_parent_id
   AND c.state<>'RETIRED';
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'categoryId',x.id,'label',x.label,'parentId',x.parent_id,
   'hasChildren',x.has_children
 ) ORDER BY x.label,x.id),'[]'::jsonb) INTO v_children
 FROM (
   SELECT c.id,c.label,c.parent_id,
     EXISTS(SELECT 1 FROM private.work_taxonomy_categories ch
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=ch.id
      WHERE ch.parent_id=c.id AND ch.state<>'RETIRED'
        AND cm.execution_scope=p_scope) AS has_children
   FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE m.execution_scope=p_scope
     AND c.parent_id IS NOT DISTINCT FROM p_parent_id
     AND c.state<>'RETIRED'
   ORDER BY c.label,c.id
   LIMIT p_limit OFFSET p_offset
 ) x;
 RETURN jsonb_build_object(
  'action','BROWSE','scope',p_scope,'parentId',p_parent_id,
  'children',v_children,'count',v_total,'nextOffset',
  CASE WHEN v_total>p_offset+p_limit THEN p_offset+p_limit ELSE NULL END,
  'categoryBrowseOnly',true,'notificationAuthority','NONE');
END $function$;
revoke all on function private.taxonomy_browse_children_v1(text,uuid,integer,integer) from public, anon, authenticated, service_role;
grant execute on function private.taxonomy_browse_children_v1(text,uuid,integer,integer) to service_role;
CREATE OR REPLACE FUNCTION private.viewer_same_world(p_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select auth.uid() is not null and private.accounts_same_world(p_account_id, auth.uid());
$function$;
revoke all on function private.viewer_same_world(uuid) from public, anon, authenticated, service_role;
grant execute on function private.viewer_same_world(uuid) to authenticated;
CREATE OR REPLACE FUNCTION private.worker_area_city_key_v1(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select regexp_replace(translate(replace(replace(replace(lower(btrim(coalesce(value,''))),'љ','lj'),'њ','nj'),'џ','dz'),
 'абвгдђежзијклмнопрстћуфхцчшčćšžđ','abvgddezzijklmnoprstcufhccsccszd'),'\s+',' ','g');
$function$;
revoke all on function private.worker_area_city_key_v1(text) from public, anon, authenticated, service_role;
commit;
