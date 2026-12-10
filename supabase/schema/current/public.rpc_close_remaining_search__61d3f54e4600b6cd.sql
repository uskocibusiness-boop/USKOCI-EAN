CREATE OR REPLACE FUNCTION public.rpc_close_remaining_search(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id,''));
  v_reason text := left(btrim(coalesce(p_reason,'')),500);
  v_request_hash text;
  v_existing private.remaining_search_close_commands%rowtype;
  v_need public.needs%rowtype;
  v_selected_slots integer := 0;
  v_remaining integer := 0;
  v_affected integer := 0;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'NEED_ID_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to(jsonb_build_object(
        'needId',p_need_id,
        'expectedRevision',p_expected_revision,
        'reason',v_reason
      )::text,'UTF8'),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4410));

  select * into v_existing
    from private.remaining_search_close_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;

  select * into v_need
    from public.needs n
   where n.id = p_need_id
   for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id <> v_actor then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision <> p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;

  if v_need.remaining_search_closed_at is not null then
    return jsonb_build_object(
      'needId',v_need.id,
      'revision',v_need.revision,
      'requiredSlots',v_need.required_slots,
      'remainingSearchClosed',true,
      'closedAt',v_need.remaining_search_closed_at,
      'idempotentReplay',true,
      'authoritative',true
    );
  end if;

  if not exists (select 1 from public.agreements a where a.need_id = v_need.id) then
    raise exception 'REMAINING_SEARCH_CLOSE_REQUIRES_DOGOVOR' using errcode='P0001';
  end if;

  if v_need.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    raise exception 'NEED_REMAINING_SEARCH_NOT_OPEN' using errcode='P0001';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
    into v_selected_slots
    from public.need_selections s
   where s.need_id = v_need.id
     and s.status = 'SELECTED';

  v_remaining := greatest(v_need.required_slots - v_selected_slots,0);
  if v_selected_slots < 1 then
    raise exception 'REMAINING_SEARCH_CLOSE_REQUIRES_SELECTED_CAPACITY' using errcode='P0001';
  end if;
  if v_remaining < 1 then
    raise exception 'NO_REMAINING_SEARCH' using errcode='P0001';
  end if;

  perform set_config('uskoci.need_lifecycle','CLOSE_REMAINING_SEARCH',true);
  update public.needs
     set remaining_search_closed_at = statement_timestamp(),
         remaining_search_closed_by_account_id = v_actor,
         remaining_search_close_reason = nullif(v_reason,''),
         updated_at = statement_timestamp()
   where id = v_need.id;
  perform set_config('uskoci.need_lifecycle','',true);

  update public.dispatch_rounds
     set status = 'STOPPED', stop_reason = 'REMAINING_SEARCH_CLOSED'
   where need_id = v_need.id
     and status in ('PLANNED','SENT');

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = v_need.id
     and status in ('READY','SEEN');

  delete from private.dispatch_schedule where need_id = v_need.id;

  -- PKG-029a (deep read 12.9): every applicant whose application closes here is told, as rpc_cancel_need does.
  with closed as (
    update public.marketplace_responses
       set status = 'EXPIRED'
     where need_id = v_need.id
       and status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE','STALE_REVIEW_REQUIRED')
     returning worker_account_id
  )
  select count(*)::integer into v_affected
    from closed c
    cross join lateral (select private.emit_event(c.worker_account_id, 'WORKER', 'NEED_CANCELLED', 'NEED', v_need.id,
      v_need.revision, 'Potraga je zatvorena',
      'Onaj ko je objavio zadatak zatvorio je potragu. Tvoja prijava više nije aktivna.',
      'search-closed:' || v_need.id::text || ':' || v_need.revision::text || ':worker:' || c.worker_account_id::text,
      'NORMAL', jsonb_build_object('reason', 'REMAINING_SEARCH_CLOSED'), null)) e;

  perform private.audit_marketplace(
    v_actor,
    'REMAINING_SEARCH_CLOSED',
    'NEED',
    v_need.id,
    v_need.revision,
    jsonb_build_object(
      'requiredSlots',v_need.required_slots,
      'selectedSlots',v_selected_slots,
      'closedRemainingSlots',v_remaining,
      'affectedResponses',v_affected,
      'reasonProvided',v_reason<>''
    )
  );

  select * into v_need from public.needs where id = v_need.id;

  v_result := jsonb_build_object(
    'needId',v_need.id,
    'revision',v_need.revision,
    'status',v_need.status,
    'requiredSlots',v_need.required_slots,
    'selectedSlots',v_selected_slots,
    'closedRemainingSlots',v_remaining,
    'affectedResponses',v_affected,
    'remainingSearchClosed',true,
    'closedAt',v_need.remaining_search_closed_at,
    'idempotentReplay',false,
    'authoritative',true
  );

  insert into private.remaining_search_close_commands(
    requester_account_id,client_request_id,request_hash,need_id,need_revision,result
  ) values (
    v_actor,v_request_id,v_request_hash,v_need.id,v_need.revision,v_result
  );

  return v_result;
end;
$function$
