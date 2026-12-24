-- No policy change on deployment. Only an explicit operator setting above
-- 42000 can opt interviews in. All other features retain the old ceiling.
create or replace function private.can_reserve_model(
  member_id uuid, feature text, model_name text, amount bigint, reserving boolean default true
) returns boolean
language plpgsql volatile security invoker set search_path = '' as $$
declare
  limits private.model_limits;
  day_start timestamptz;
begin
  if member_id is null or amount is null or amount < 1 or model_name is null or reserving is null
    or feature is null or feature not in ('interview','question','dictation','speech','photo')
    then return false; end if;
  select * into limits from private.model_limits where singleton;
  if limits.day_tokens is not null and reserving then
    -- Only bounded plans must serialize reservations across features.
    select * into limits from private.model_limits where singleton for update;
  end if;
  if limits.enabled is not true or amount>limits.max_turn_tokens
     or amount>(case when feature='interview' then 65536 else 42000 end)
    then return false; end if;
  if feature='speech' then
    if not limits.live_dictation or model_name<>'gemini-3.5-transcribe-live' then return false; end if;
  elsif feature='photo' then
    -- Photo screening has its own independently authorized model.
    if not exists(select from private.photo_settings where singleton and enabled and model=model_name)
      then return false; end if;
  elsif limits.model is distinct from model_name then return false;
  end if;
  if limits.day_tokens is null then return true; end if;

  day_start:=date_trunc('day',clock_timestamp(),'UTC');
  return (select coalesce(sum(charged),0)+amount<=limits.day_tokens
        and coalesce(sum(charged) filter (where user_id=member_id),0)+amount<=limits.user_day_tokens
      from private.model_usage where started_at>=day_start);
end $$;
revoke all on function private.can_reserve_model(uuid,text,text,bigint,boolean)
  from public,anon,authenticated,service_role;

create or replace function gateway.interview_clarification(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  receipt jsonb;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid;
  sent boolean;
  hint text;
  expanded_limit integer;
begin
  if step='fail' then
    -- A replay cannot turn an already FAILED receipt into permission. Do
    -- not lock a turn before its draft. The authorized step takes both locks.
    if args @> '{"mayClarify":true}' then
      select t.state='SENT' into sent from private.turns t
      where t.owner_id=actor and t.draft_id=draft_key and t.request_id=rid;
    end if;
    receipt:=gateway.focused_interview_step(actor,session_key,step,args);
    if sent and receipt->>'state'='FAILED' then
      update private.turns t set may_clarify=true
      from private.model_usage u, private.model_limits l, private.drafts d
      where t.owner_id=actor and t.draft_id=draft_key and t.request_id=rid
        and t.state='FAILED' and t.finished_at=now() and t.answer is null and not t.provider_reply
        and t.edit_focus is null and t.chat_media_digest is null and not t.map_lookup
        and t.map_answer_id is null and t.map_spans is null
        and d.id=draft_key and d.owner_id=actor and d.version=t.version
        and d.stage in ('EMPTY','ASK','READY') and (d.kind='WORKER' or t.location_shared)
        and u.user_id=actor and u.request_id=coalesce(t.correction_id,rid)
        and u.metering is not null and u.charged<=u.reserved and l.singleton and l.enabled and l.model=u.model;
    end if;
    return receipt;
  end if;
  if step is distinct from 'begin' then perform private.fail('UNKNOWN_OPERATION'); end if;
  receipt:=case when args->>'role'='NEED' then gateway.interview_with_localities(actor,session_key,args)
    else gateway.focused_interview_step(actor,session_key,step,args) end;
  -- Only a fresh, authorized turn can receive a larger allowance. The
  -- reservation rechecks the actual policy if it changes after begin.
  if receipt->>'state' is distinct from 'ACQUIRED' then return receipt; end if;
  select least(max_turn_tokens,65536) into expanded_limit
    from private.model_limits where singleton and enabled and max_turn_tokens>42000;
  if found then receipt:=receipt||jsonb_build_object('turnLimit',expanded_limit); end if;
  if receipt?'focus'
      or receipt->'chatFiles'<>'[]'::jsonb
      or (receipt->>'role'='NEED' and args->'locationAllowed' is distinct from 'true'::jsonb)
      or receipt->'facts' ?| array['partialRoute','pendingStreet','locationChange','mapNext'] then return receipt; end if;

  -- Look at exactly one predecessor, including attempts with inadequate
  -- evidence. Never search past a newer decision for an eligible older one.
  select prev.question into hint from (
    select t.may_clarify,t.state,t.version,t.question,t.started_at,t.finished_at from private.turns t
    where t.owner_id=actor and t.draft_id=draft_key and t.request_id<>rid
    order by t.started_at desc,t.request_id desc limit 1
  ) prev join private.drafts d on d.id=draft_key and d.owner_id=actor
  where prev.may_clarify and prev.state='FAILED' and prev.version=(args->>'version')::int
    and d.stage in ('EMPTY','ASK','READY') and d.version=prev.version
    and char_length(prev.question)+char_length(receipt->>'text')<=8192
    and prev.finished_at>now()-interval '15 minutes'
    and (prev.started_at at time zone (receipt->>'timeZone'))::date=
        (now() at time zone (receipt->>'timeZone'))::date
    and lower(private.clean_line(prev.question))<>lower(private.clean_line(receipt->>'text'));
  if hint is not null then receipt:=receipt||jsonb_build_object('unappliedText',hint); end if;
  return receipt;
end $$;
revoke all on function gateway.interview_clarification(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.interview_clarification(uuid,uuid,text,jsonb) to service_role;
