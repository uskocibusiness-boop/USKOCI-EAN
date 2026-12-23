-- A confirmed route is a user action, never a chat message. The original
-- Gemini turn owns at most one follow-up reservation across all devices.
-- Its private claim is not part of the draft projection or the transcript.
alter table private.turns add column map_followup jsonb;

create function gateway.map_followup_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  d private.drafts;
  t private.turns;
  m private.markets;
  bill private.model_usage;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid; -- the original drafts.points receipt
  expected int:=(args->>'version')::int;
  anchor text;
  topic text;
  eligible boolean;
  claim uuid;
  event_state text;
  tokens bigint;
  metered jsonb;
  known jsonb;
  label text;
  reply text;
begin
  if actor is null or session_key is null or rid is null or draft_key is null or
    auth.jwt()->>'role' is distinct from 'service_role' or not exists (
      select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now())
    ) then perform private.fail('SESSION_EXPIRED'); end if;
  if expected is null or expected<1 or step is null or step not in ('map.begin','map.reserve','map.finish','map.fail')
    then perform private.fail('INVALID_INPUT'); end if;
  perform private.check_account(actor);

  -- The same order as an ordinary interview. No lock spans the network.
  -- A delayed completion can settle its own bill, never overwrite newer work.
  select * into d from private.drafts where id=draft_key and owner_id=actor and kind='NEED'
    and market='RS' and stage<>'DELETED' for update;
  if not found or not exists (
    select from private.receipts r where r.user_id=actor and r.request_id=rid and r.operation='drafts.points'
      and r.result->>'id'=draft_key::text and r.result->'version'=to_jsonb(expected)
  ) then return '{"state":"SKIP"}'::jsonb; end if;

  -- One revision from the model, then exactly one complete point save.
  -- A new pin edit, photo update or unrelated turn cannot authorize a reply.
  anchor:=case when step='map.begin'
    then coalesce(d.facts#>>'{mapNext,turnId}',d.facts#>>'{afterMap,turnId}')
    else args->>'turnId' end;
  select * into t from private.turns where owner_id=actor and draft_id=draft_key
    and request_id::text=anchor and version=expected-2 and state='DONE' and provider_reply
    and method='GEMINI' for update;
  if not found then return '{"state":"SKIP"}'::jsonb; end if;
  if t.map_followup is not null and t.map_followup->>'requestId' is distinct from rid::text
    then return '{"state":"SKIP"}'::jsonb; end if;
  event_state:=t.map_followup->>'state';
  if event_state in ('DONE','FAILED') then return jsonb_build_object('state',event_state); end if;
  topic:=d.facts#>>'{mapNext,topic}';
  eligible:=d.version=expected and d.stage='ASK' and d.facts->>'intent'='REQUEST'
    and d.facts->'mapNext'=jsonb_build_object('turnId',t.request_id,'topic',topic)
    and topic in ('details','time','payment','duration','people','service')
    and not (d.facts ?| array['afterMap','partialRoute','mapRequest','locationChange'])
    and t.after_map_reply is null and d.facts#>'{services,0,modes}'='["ON_SITE"]'::jsonb
    and jsonb_array_length(d.points) between 1 and 12
    and jsonb_array_length(d.points)=jsonb_array_length(d.facts->'locations')
    and not exists(select from jsonb_array_elements(d.points) p where p->'confirmed' is distinct from 'true'::jsonb)
    and not exists(select from private.turns n where n.draft_id=d.id and n.owner_id=actor
      and n.version>t.version and n.state in ('STARTED','SENT','DONE'));
  if step in ('map.finish','map.fail') then
    if event_state is distinct from 'PENDING' or t.map_followup->>'claim' is distinct from args->>'claim'
      then return '{"state":"SKIP"}'::jsonb; end if;
    claim:=(t.map_followup->>'claim')::uuid;
    select * into bill from private.model_usage where user_id=actor and request_id=claim for update;
    if not found or bill.metering is not null or bill.charged<>bill.reserved
      then perform private.fail('INVALID_DRAFT'); end if;
    metered:=private.interview_metering(args->'usage');
    tokens:=(metered->>'totalTokenCount')::bigint;
    reply:=args->>'reply';
    event_state:='FAILED';
    if metered is not null and tokens<=bill.reserved then
      update private.model_usage set charged=tokens,metering=metered where user_id=actor and request_id=claim;
      if step='map.finish' and eligible and bill.started_at>clock_timestamp()-interval '90 seconds'
        and exists(select from private.model_limits where singleton and enabled and model=bill.model)
        and jsonb_typeof(args->'reply')='string' and char_length(reply) between 1 and 600
        and private.clean_line(reply)<>'' and reply<>t.answer then
        event_state:='DONE';
        -- Keep the existing response format. The active follow-up is displayed
        -- from facts only. Once replaced it stays on the original Gemini turn.
        -- This is still the pin receipt's revision, including on lost replies.
        update private.drafts set facts=(facts-'mapNext')||jsonb_build_object('afterMap',
          jsonb_build_object('turnId',t.request_id,'topic',topic,'reply',reply)) where id=draft_key;
      end if;
    end if;
    update private.turns set map_followup=t.map_followup||jsonb_build_object('state',event_state),
      after_map_reply=case when event_state='DONE' then reply end
      where owner_id=actor and request_id=t.request_id;
    return jsonb_build_object('state',event_state);
  end if;

  if eligible is not true then return '{"state":"SKIP"}'::jsonb; end if;
  if event_state='PENDING' then
    -- A lost acknowledgement is never another grant, even after timeout.
    if exists(select from private.model_usage where user_id=actor
        and request_id=(t.map_followup->>'claim')::uuid and started_at>clock_timestamp()-interval '90 seconds')
      then return '{"state":"PENDING"}'::jsonb; end if;
    update private.turns set map_followup=t.map_followup||jsonb_build_object('state','FAILED')
      where owner_id=actor and request_id=t.request_id;
    return '{"state":"FAILED"}'::jsonb;
  end if;
  if step='map.reserve' then
    if coalesce(args->>'model','')!~'^gemini-[a-z0-9.-]{2,55}$' or jsonb_typeof(args->'reserve') is distinct from 'number'
      or (args->>'reserve')!~'^[1-9][0-9]{0,9}$' then return '{"state":"DENIED"}'::jsonb; end if;
    tokens:=(args->>'reserve')::bigint;
    if not private.can_reserve_model(actor,'interview',args->>'model',tokens)
      then return '{"state":"DENIED"}'::jsonb; end if;
    claim:=gen_random_uuid();
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,claim,args->>'model',tokens,tokens);
    update private.turns set map_followup=jsonb_build_object('requestId',rid,'claim',claim,'state','PENDING')
      where owner_id=actor and request_id=t.request_id;
    return jsonb_build_object('state','RESERVED','claim',claim);
  end if;

  -- No raw transcripts, place names, notes, coordinates, files, private
  -- labels or internal identifiers in the context sent to the model.
  select * into m from private.markets where id=d.market and state<>'CLOSED';
  if not found then return '{"state":"SKIP"}'::jsonb; end if;
  label:=d.facts#>>'{services,0,label}';
  known:=jsonb_strip_nulls(jsonb_build_object(
    'service',case when jsonb_typeof(d.facts#>'{services,0,label}')='string' and char_length(label)<=120
      and private.public_text_reason(label,'TASK') is null then label end,
    'title',case when jsonb_typeof(d.facts->'title')='string' and char_length(d.facts->>'title')<=160
      and private.public_text_reason(d.facts->>'title','TASK') is null then d.facts->>'title' end,
    'description',case when jsonb_typeof(d.facts->'description')='string' and char_length(d.facts->>'description')<=4000
      and private.public_text_reason(d.facts->>'description','TASK') is null then d.facts->>'description' end,
    'people',case when jsonb_typeof(d.facts->'people')='number' then d.facts->'people' end,
    'durationMinutes',case when jsonb_typeof(d.facts->'durationMinutes')='number' then d.facts->'durationMinutes' end,
    'schedule',case when d.facts#>>'{schedule,kind}' in ('FLEXIBLE','FIXED_WINDOW') then jsonb_build_object(
      'kind',d.facts#>>'{schedule,kind}',
      'startsAt',case when d.facts#>>'{schedule,startsAt}' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.+-]+Z?$'
        then d.facts#>>'{schedule,startsAt}' end,
      'endsAt',case when d.facts#>>'{schedule,endsAt}' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.+-]+Z?$'
        then d.facts#>>'{schedule,endsAt}' end) end,
    'priceMode',case when d.facts->>'priceMode' in ('MY_PRICE','OFFERS') then d.facts->>'priceMode' end,
    'priceBasis',case when d.facts->>'priceBasis' in ('TOTAL','PER_PERSON','HOURLY') then d.facts->>'priceBasis' end,
    'price',case when jsonb_typeof(d.facts#>'{price,minor}')='number' and d.facts#>>'{price,currency}'=m.currency
      then jsonb_build_object('minor',d.facts#>'{price,minor}','currency',m.currency) end));
  return jsonb_build_object('state','ACQUIRED','turnId',t.request_id,'topic',topic,'market',m.id,
    'language',(select language from private.accounts where id=actor),
    'timeZone',m.zone,'currency',m.currency,'now',now(),'known',known);
end $$;
revoke all on function gateway.map_followup_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.map_followup_step(uuid,uuid,text,jsonb) to service_role;

create or replace function public.uskoci_interview_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql security invoker set search_path='' as $$
  select case when step in ('service.read','service.reserve','service.finish')
    then gateway.service_review_step(actor,session_key,step,args)
    when step in ('map.begin','map.reserve','map.finish','map.fail')
    then gateway.map_followup_step(actor,session_key,step,args)
    else gateway.focused_interview_step(actor,session_key,step,args) end
$$;
revoke all on function public.uskoci_interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.uskoci_interview_step(uuid,uuid,text,jsonb) to service_role;
notify pgrst,'reload schema';
