-- Only the service can attest that a textual edit reached the model and
-- failed ordinary field validation. A missing flag (including old failures)
-- is never evidence of that. The user's original message already lives in
-- turns; no additional text, rejected proposal or error is persisted.
alter table private.turns add column may_clarify boolean not null default false;

create function gateway.interview_clarification(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  receipt jsonb;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid;
  sent boolean;
  hint text;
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
  if receipt->>'state' is distinct from 'ACQUIRED' or receipt?'focus'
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

create or replace function public.uskoci_interview_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql security invoker set search_path='' as $$
  select case when step in ('service.read','service.reserve','service.finish')
    then gateway.service_review_step(actor,session_key,step,args)
    when step='map.begin' and args?'catalogVersion'
    then gateway.confirmed_map_context(actor,session_key,args)
    when step in ('map.begin','map.reserve','map.finish','map.fail')
    then gateway.map_followup_step(actor,session_key,step,args)
    when step in ('begin','fail')
    then gateway.interview_clarification(actor,session_key,step,args)
    else gateway.focused_interview_step(actor,session_key,step,args) end
$$;
revoke all on function public.uskoci_interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.uskoci_interview_step(uuid,uuid,text,jsonb) to service_role;
notify pgrst,'reload schema';
