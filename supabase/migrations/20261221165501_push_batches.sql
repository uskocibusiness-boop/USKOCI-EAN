-- Wake bounded groups once per batch. Calling the interactive entry point
-- 100 times would scan up to 2,500 quiet deliveries before Expo sees 100.
-- Keep the per-item authorization and preview identical on both paths.
create function private.claim_push(check_receipt boolean) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb; item private.alert_events; level text; affected integer;
begin
  result:=private.lease_delivery(check_receipt);
  if check_receipt or result is null or result?'skipped' then return result; end if;
  select * into item from private.alert_events e where e.id=(result->>'eventId')::uuid;
  select d.preview into level from private.push_queue q join private.push_devices d
    on d.id=q.device_id and d.generation=q.generation and d.owner_id=item.recipient_id
    where q.event_id=item.id and d.token=result->>'token' and private.push_session_active(d);
  if not found then
    update private.push_queue q set state='SUPPRESSED',reason='DEVICE_CHANGED',lease=null,lease_until=null,
      updated_at=clock_timestamp() where q.event_id=item.id and q.lease=(result->>'lease')::uuid returning attempts into affected;
    update private.push_attempts a set outcome='DEVICE_CHANGED',resolved_at=clock_timestamp()
      where a.event_id=item.id and a.attempt=affected;
    return jsonb_build_object('skipped',true);
  end if;
  return result||jsonb_build_object('summary',private.alert_summary(item,level),'preview',level,
    'groupId',item.message_group);
end $$;

create or replace function private.next_push(check_receipt boolean) returns jsonb
language plpgsql set search_path = '' as $$
begin
  if not check_receipt then perform private.reconsider_messages(); end if;
  return private.claim_push(check_receipt);
end $$;

-- Reuse the per-event lease, privacy checks, receipt watchdog and attempt
-- journal. Only the service can claim work or reconcile provider responses.
create or replace function gateway.push_service(action text,body jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  amount integer;
  item jsonb;
  outcome jsonb;
  results jsonb[]:=array[]::jsonb[];
begin
  if action='send' then return private.next_push(false);
  elsif action='receipt' then return private.next_push(true);
  elsif action='finish' then return private.finish_push(body);
  elsif action is null or action not in ('send_batch','receipt_batch','finish_batch') then
    perform private.fail('UNKNOWN_OPERATION');
  end if;
  if auth.jwt()->>'role' is distinct from 'service_role' then perform private.fail('UNAVAILABLE'); end if;
  if jsonb_typeof(body) is distinct from 'object' or octet_length(body::text)>49152
    then perform private.fail('INVALID_INPUT'); end if;

  if action in ('send_batch','receipt_batch') then
    if body-'limit'<>'{}'::jsonb or jsonb_typeof(body->'limit') is distinct from 'number'
      or body->>'limit' !~ '^([1-9][0-9]?|100)$' then perform private.fail('INVALID_INPUT'); end if;
    amount:=(body->>'limit')::integer;
    if action='send_batch' then
      for i in 1..((amount+24)/25) loop
        perform private.reconsider_messages();
      end loop;
    end if;
    for i in 1..amount loop
      outcome:=private.claim_push(action='receipt_batch');
      exit when outcome is null;
      results:=array_append(results,outcome);
    end loop;
  else
    if body-'items'<>'{}'::jsonb or jsonb_typeof(body->'items') is distinct from 'array'
      then perform private.fail('INVALID_INPUT'); end if;
    if jsonb_array_length(body->'items') not between 1 and 100 then perform private.fail('INVALID_INPUT'); end if;
    for item in select value from jsonb_array_elements(body->'items') loop
      if jsonb_typeof(item)<>'object' or item-array['eventId','lease','result','ticket']<>'{}'::jsonb
        or coalesce(item->>'eventId','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
        or coalesce(item->>'lease','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
        or coalesce(item->>'result','') not in ('TICKET','PENDING','PROVIDER_ACCEPTED','RATE_LIMIT','DEVICE_GONE',
          'CREDENTIALS','PAYLOAD','REJECTED','UNCERTAIN')
        or (case when item->>'result'='TICKET' then jsonb_typeof(item->'ticket') is distinct from 'string'
          or item->>'ticket' !~ '^[a-zA-Z0-9_-]{8,160}$' else item?'ticket' end)
        then perform private.fail('INVALID_INPUT'); end if;
      begin
        -- An old lease is a no-op. A repeated ticket must not roll back
        -- unrelated acknowledgements or cause the same message to be resent.
        outcome:=private.finish_push(item);
      exception
        when unique_violation then outcome:='{"recorded":false}';
        when raise_exception then
          if sqlerrm<>'INVALID_INPUT' then raise; end if;
          outcome:='{"recorded":false}';
      end;
      results:=array_append(results,outcome);
    end loop;
  end if;
  return to_jsonb(results);
end $$;
revoke all on function public.uskoci_push_service(text,jsonb),gateway.push_service(text,jsonb)
  from public,anon,authenticated;
grant execute on function public.uskoci_push_service(text,jsonb),gateway.push_service(text,jsonb) to service_role;
