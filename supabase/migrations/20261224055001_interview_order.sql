-- Two turns can share a transaction timestamp. Order them by draft
-- revision before using opaque request IDs. A successful turn increments
-- the revision, so at the same revision the failed attempts come first.
-- The read window, retry marker, summary, clarification and writer agree.
create or replace function private.initial_draft_view(actor uuid, draft_id uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  return (
    select jsonb_build_object(
      'id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,'version',d.version,
      'facts',private.active_interview_facts(d.facts),'missing',d.missing,'points',d.points,'mediaIds',d.attachments,
      'updatedAt',d.updated_at,'resultId',d.result_id,
      'turns',coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'requestId',t.request_id,
            'state',case when t.state in ('STARTED','SENT') and t.started_at<=now()-interval '90 seconds'
              then 'FAILED' else t.state end,
            'text',t.question,'reply',case when t.provider_reply then t.answer end,
            'placesChanged',t.places_changed,'at',t.started_at
          ) || case when t.state='DONE' and t.accepts_map_ack and t.provider_reply and t.map_lookup
            and t.places_changed and t.answer='' then '{"mapAck":true}'::jsonb else '{}'::jsonb end
            || case when t.repeat_of is null then '{}'::jsonb
            else jsonb_build_object('repeatOf',t.repeat_of) end
            || case when t.state='DONE' and cardinality(t.chat_media_ids)>0
            then jsonb_build_object('chatMediaIds',t.chat_media_ids) else '{}'::jsonb end
            || case when t.after_map_reply is not null and d.facts#>>'{afterMap,turnId}' is distinct from t.request_id::text
              then jsonb_build_object('afterMapReply',t.after_map_reply) else '{}'::jsonb end
            || case when t.edit_focus is null then '{}'::jsonb
            else jsonb_build_object('focus',t.edit_focus,'version',t.version) end
          order by t.started_at,t.version,(t.state='FAILED') desc,t.request_id
        )
        from (
          select r.*,case when d.kind='NEED' and d.stage not in ('BLOCK','REVIEW')
              and r.state in ('DONE','FAILED') and lag(r.state) over w='FAILED'
              and r.question=lag(r.question) over w
              and r.version=lag(r.version) over w
              and r.edit_focus is not distinct from lag(r.edit_focus) over w
              and r.location_shared=lag(r.location_shared) over w
              and r.chat_media_digest is not distinct from lag(r.chat_media_digest) over w
              -- Empty captions only identify a retry with the same ordered attachments.
              and (r.chat_media_digest is not null or
                   (r.question<>'' and cardinality(r.chat_media_ids)=0 and lag(cardinality(r.chat_media_ids)) over w=0))
            then lag(r.request_id) over w end repeat_of
          from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
            order by tr.started_at desc,tr.version desc,(tr.state='FAILED'),tr.request_id desc limit 60) r
          window w as (order by r.started_at,r.version,(r.state='FAILED') desc,r.request_id)
        ) t
      ),'[]'::jsonb)
    ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
  );
end
$$;

create or replace function private.read_drafts(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare v jsonb;
begin
  if op='drafts.get' then
    v:=private.draft_view(actor,(body->>'id')::uuid);
    if v is null then perform private.fail('UNAVAILABLE'); end if;
    return v;
  elsif op='drafts.list' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,
        'baseProfileVersion',d.base_profile_version,'title',coalesce(d.facts->>'title',d.facts#>>'{services,0,label}',
          (select left(t.question,100) from private.turns t where t.draft_id=d.id
            order by t.started_at,t.version,(t.state='FAILED') desc,t.request_id limit 1)),
        'version',d.version,'updatedAt',d.updated_at,'resultId',d.result_id) order by d.updated_at desc,d.id desc)
      from (select * from private.drafts where owner_id=actor and stage<>'DELETED'
        and (body->>'role' is null or kind=body->>'role')
        and (not coalesce((body->>'open')::boolean,false) or stage<>'PUBLISHED')
        and (body->>'before' is null or (updated_at,id)<((body->>'before')::timestamptz,
            coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000')))
        order by updated_at desc,id desc limit 50) d
    ),'[]'::jsonb);
  elsif op='drafts.turn' then
    select jsonb_build_object('id',t.draft_id,'state',case when t.state in ('STARTED','SENT')
      and t.started_at<=now()-interval '90 seconds' then 'FAILED' else t.state end)
      into v from private.turns t where t.owner_id=actor and t.request_id=(body->>'requestId')::uuid;
    return coalesce(v,'{"state":"UNKNOWN"}'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create or replace function private.guard_proposals(actor uuid, op text, body jsonb)
returns void language plpgsql volatile set search_path = '' as $$
declare
  d private.drafts;
  draft_key uuid:=(body->>'draftId')::uuid;
  revision bigint;
  owner_market text;
  current_profile integer;
  last_state text;
begin
  if op='work.accept' then
    -- Same lock order as write_work_profile.
    select a.market into owner_market from private.accounts a where a.id=actor for update;
    select w.version into current_profile from private.work_profiles w where w.user_id=actor for update;
  end if;
  d:=private.lock_draft(actor,draft_key,(body->>'version')::int);
  -- The writer already uses these locks. Check the latest turn under
  -- the same lock, including a timed-out turn finalized by lock_draft.
  if d.stage<>'READY' then return; end if;
  -- Match the owner's transcript order. Updating photos or a pin can
  -- advance the version but cannot answer an outstanding message.
  select t.state into last_state from private.turns t
    where t.draft_id=d.id and t.owner_id=actor
    order by t.started_at desc,t.version desc,(t.state='FAILED'),t.request_id desc limit 1;
  if last_state='FAILED' then
    perform private.fail('STALE');
  end if;
  -- As before, only unpublished services need a catalogue lock.
  if not (d.facts @? '$.services[*] ? (@.id == null || !exists(@.id))') then return; end if;
  if op='work.accept' then
    -- Let the normal writer reject an inapplicable draft. The stored base
    -- cannot be replaced by a client supplying the newest profile version.
    if d.kind<>'WORKER' or d.market is distinct from owner_market then return; end if;
    if d.base_profile_version is distinct from coalesce(current_profile,0)
      then perform private.fail('PROFILE_CHANGED'); end if;
    if d.base_profile_version is distinct from (body->>'profileVersion')::integer
      then perform private.fail('STALE'); end if;
  end if;
  select version into strict revision from private.catalog_state where singleton for update;
  if exists(select from jsonb_array_elements(d.facts->'services') svc
      where private.unresolved_service(svc,revision))
  then
    if op='tasks.publish' and d.kind='NEED' then perform private.check_review_deadline(d.facts); end if;
    perform private.fail('SERVICE_REFRESH');
  end if;
end $$;
revoke all on function private.guard_proposals(uuid,text,jsonb) from public,anon,authenticated,service_role;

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
    order by t.started_at desc,t.version desc,(t.state='FAILED'),t.request_id desc limit 1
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
