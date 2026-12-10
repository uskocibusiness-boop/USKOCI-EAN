-- WI-21 DEV preimage: public.rpc_cancel_agreement(uuid,text) md5 34a748acb3d86906b2b9ea3a4efe528e; ACL postgres, authenticated, service_role
CREATE OR REPLACE FUNCTION public.rpc_cancel_agreement(p_agreement_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  v_need_id uuid;
  v_agr public.agreements%rowtype;
  v_covered integer;
  v_need public.needs%rowtype;
  v_execution public.agreement_execution%rowtype;
  v_reason text := nullif(btrim(p_reason), '');
  v_part integer;
  v_parts integer;
  v_message_prefix text;
  v_chunk_chars constant integer := 1967;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if v_reason is null or v_reason ~ '^[[:space:]]*$' then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;
  if char_length(v_reason) > 4000 then
    raise exception 'REASON_TOO_LONG' using errcode = '22023';
  end if;

  select a.need_id into v_need_id
    from public.agreements a
   where a.id = p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if not public.fn_is_party(p_agreement_id, uid) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;

  select * into v_need
    from public.needs n
   where n.id = v_need_id
   for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode = 'P0002'; end if;

  select * into v_agr from public.agreements
   where id = p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_agr.need_id is distinct from v_need.id then
    raise exception 'AGREEMENT_NEED_MISMATCH' using errcode = 'P0001';
  end if;
  if not public.fn_is_party(p_agreement_id, uid) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;
  if v_agr.status = 'CANCELLED' then return; end if;
  if v_agr.status = 'COMPLETED' then
    raise exception 'ALREADY_COMPLETED' using errcode = 'P0001';
  end if;

  -- The same Need -> Agreement -> Execution order as completion. The action
  -- projection permits either party while CONFIRMED and only the worker after
  -- marking done. A direct RPC cannot bypass that already-published rule.
  if v_agr.status <> 'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001';
  end if;
  select * into v_execution from public.agreement_execution
   where agreement_id = p_agreement_id for update;
  if not found then
    raise exception 'EXECUTION_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_execution.agreement_version <> v_agr.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode = 'P0001';
  end if;
  if not (v_execution.state = 'CONFIRMED'
      or (v_execution.state = 'AWAITING_REQUESTER' and uid = v_agr.worker_account_id)) then
    raise exception 'AGREEMENT_CANCELLATION_NOT_ALLOWED' using errcode = 'P0001';
  end if;

  update public.agreements set status = 'CANCELLED' where id = p_agreement_id;
  -- A cancelled Dogovor has no open change: a pending proposal can no longer be answered or
  -- withdrawn, so it is closed here, atomically with the cancellation.
  update public.agreement_change_proposals
     set status = 'SUPERSEDED', responded_at = statement_timestamp()
   where agreement_id = p_agreement_id and status = 'PENDING';
  update public.agreement_execution set state = 'CANCELLED'
   where agreement_id = p_agreement_id;
  update public.need_selections set status = 'CANCELLED'
   where id = v_agr.selection_id;
  update public.marketplace_responses
     set status = 'NOT_SELECTED', selected_at = null
   where id = v_agr.selected_response_id;
  update public.access_grants
     set status = 'REVOKED',
         revoked_at = coalesce(revoked_at, statement_timestamp())
   where agreement_id = p_agreement_id and status = 'GRANTED';
  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and e.entity_type = 'AGREEMENT'
     and e.entity_id = p_agreement_id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');

  -- Keep the reason in its existing author-owned ordinary message domain.
  -- These rows are already covered by ownAgreementMessages export and sender
  -- closure redaction. The other party's activity payload must not retain a
  -- second plaintext copy outside that author scope.
  if not private.safety_pair_blocked(v_agr.requester_account_id,v_agr.worker_account_id)
     and not private.closure_account_restricted(v_agr.requester_account_id)
     and not private.closure_account_restricted(v_agr.worker_account_id) then
    if char_length(v_reason) <= 1973 then
      insert into public.agreement_messages(agreement_id,agreement_version,sender_account_id,body)
      values(v_agr.id,v_agr.current_version,uid,'Otkazujem Dogovor. Razlog: '||v_reason);
    else
      -- PostgreSQL character slices preserve complete Unicode code points.
      -- At most three numbered messages preserve all 4,000 accepted characters.
      -- The first canonical prefix remains readable by the existing cancellation
      -- projection; subsequent parts are read in the existing conversation.
      v_parts := (char_length(v_reason)+v_chunk_chars-1)/v_chunk_chars;
      -- One random UUID prefix orders the bounded parts in the existing
      -- (created_at,id) reader while retaining the true shared statement time.
      v_message_prefix := left(gen_random_uuid()::text,35);
      for v_part in 1..v_parts loop
        insert into public.agreement_messages(id,agreement_id,agreement_version,sender_account_id,body)
        values((v_message_prefix||v_part::text)::uuid,v_agr.id,v_agr.current_version,uid,
          case when v_part=1 then 'Otkazujem Dogovor. Razlog: '||format('[%s/%s] ',v_part,v_parts)
            else format('Razlog otkazivanja [%s/%s]: ',v_part,v_parts) end
          ||substr(v_reason,(v_part-1)*v_chunk_chars+1,v_chunk_chars));
      end loop;
    end if;
  end if;

  -- A single safe terminal event identifies who cancelled and when. Existing
  -- notification privacy guards still suppress delivery to a closing account.
  -- Persist it before the closed-search completion branch can return early.
  perform private.emit_event(
    case when uid=v_agr.requester_account_id then v_agr.worker_account_id else v_agr.requester_account_id end,
    case when uid=v_agr.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'AGREEMENT_CANCELLED','AGREEMENT',v_agr.id,v_agr.current_version,
    'Saradnja je otkazana','Otvorite Dogovor da vidite trenutne informacije.',
    'agreement-cancelled:'||v_agr.id::text,'NORMAL',
    jsonb_build_object('cancelledByRole',case when uid=v_agr.requester_account_id then 'REQUESTER' else 'WORKER' end),null);

  if v_need.remaining_search_closed_at is not null then
    if private.sync_need_completion(v_need.id) then
      return;
    end if;
  end if;

  v_covered := public.fn_need_covered_slots(v_agr.need_id);

  if v_covered < v_need.required_slots
     and v_need.status in ('ACTIVE','SELECTION') then
    perform set_config('uskoci.need_lifecycle', 'CANCEL_AGREEMENT', true);
    update public.needs set status = 'SELECTION' where id = v_need.id;
    perform private.enqueue_dispatch(v_need.id, statement_timestamp());
  end if;
end;
$function$
