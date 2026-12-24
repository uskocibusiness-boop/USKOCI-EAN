-- Reuse one failed ordinary user turn inside the active owner draft. A
-- change in wall clock alone must not discard context. Date relative
-- expressions against the original local send time, never today's date.
create or replace function gateway.interview_clarification(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  receipt jsonb;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid;
  sent boolean;
  hint text;
  hint_at text;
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
  select prev.question,to_char(prev.started_at at time zone (receipt->>'timeZone'),'YYYY-MM-DD"T"HH24:MI')
    into hint,hint_at from (
    select t.may_clarify,t.state,t.version,t.question,t.started_at,t.finished_at from private.turns t
    where t.owner_id=actor and t.draft_id=draft_key and t.request_id<>rid
    order by t.started_at desc,t.version desc,(t.state='FAILED'),t.request_id desc limit 1
  ) prev join private.drafts d on d.id=draft_key and d.owner_id=actor
  where prev.may_clarify and prev.state='FAILED' and prev.version=(args->>'version')::int
    and d.stage in ('EMPTY','ASK','READY') and d.version=prev.version
    and prev.finished_at is not null and char_length(prev.question) between 1 and 8192
    and lower(private.clean_line(prev.question))<>lower(private.clean_line(receipt->>'text'));
  if hint is not null then receipt:=receipt||jsonb_build_object('unappliedText',hint,'unappliedAt',hint_at); end if;
  return receipt;
end $$;
revoke all on function gateway.interview_clarification(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.interview_clarification(uuid,uuid,text,jsonb) to service_role;
