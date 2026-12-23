-- A map receipt can finish the private preview, never publish or amend
-- terms. Edge first runs the regular NEED readiness check. Validate the
-- two public fields against the actual locked terms, not echoed input.
create function private.map_review_valid(f jsonb,points jsonb,review jsonb,currency text)
returns boolean language plpgsql stable strict set search_path='' as $$
declare
  qty int;
  duration int;
  start_at timestamptz;
  end_at timestamptz;
  plan jsonb:=f#>'{services,0}';
  copy text;
  folded text;
begin
  if jsonb_typeof(review)<>'object' then return false; end if;
  if review-array['title','description']<>'{}' or jsonb_typeof(review->'title') is distinct from 'string'
    or jsonb_typeof(review->'description') is distinct from 'string'
    or char_length(review->>'title')>160 or char_length(review->>'description')>4000
    or char_length(private.clean_line(review->>'title')) not between 2 and 160
    or char_length(private.clean_line(review->>'description')) not between 2 and 4000
    or (f?'scope' and f->>'description'=review->>'description') then return false; end if;
  foreach copy in array array[review->>'title',review->>'description'] loop
    folded:=private.service_key(copy);
    if private.public_text_reason(copy,'TASK') is not null
      or folded ~ '\y(?:pin|sifr\w*|lozink\w*|passcode|ulazni kod|kod (?:je |glasi )?[0-9]+|kod za (?:interfon|lift|kapiju))\y'
      or exists(select from jsonb_array_elements(points) p
        where nullif(private.service_key(p->>'privateLabel'),'') is not null
          and strpos(' '||folded||' ',' '||private.service_key(p->>'privateLabel')||' ')>0)
      then return false; end if;
  end loop;

  -- A proposed path does not have to be created to preview a task.
  -- Actual service resolution and catalogue writes belong to publication.
  if jsonb_array_length(f->'services') is distinct from 1 or plan->'modes' is distinct from '["ON_SITE"]'::jsonb
    or not exists(select from private.services s where s.id=coalesce(plan->>'id',plan->>'parentId')::uuid)
    or (plan->>'id' is null and not coalesce(jsonb_typeof(plan->'path')='array' and plan#>'{path,0}' is not null,false))
    or jsonb_typeof(f->'people') is distinct from 'number'
    or coalesce(f#>>'{schedule,kind}','') not in ('FLEXIBLE','FIXED_WINDOW')
    or coalesce(f->>'priceMode','') not in ('MY_PRICE','OFFERS') then return false; end if;
  qty:=(f->>'people')::int;
  duration:=(f->>'durationMinutes')::int;
  start_at:=(f#>>'{schedule,startsAt}')::timestamptz;
  end_at:=(f#>>'{schedule,endsAt}')::timestamptz;
  if qty not between 1 and 50 or duration<=0 or not isfinite(start_at) or not isfinite(end_at)
    or end_at<=start_at or end_at-start_at<duration*interval '1 minute'
    or (case when f#>>'{schedule,kind}'='FIXED_WINDOW' then start_at is null or start_at<=now()
            else end_at<=now() end) then return false; end if;
  if f->>'priceMode'='OFFERS' then return true; end if;
  return coalesce(f#>>'{price,currency}'=currency and jsonb_typeof(f#>'{price,minor}')='number'
    and f->>'priceBasis' in ('TOTAL','PER_PERSON','HOURLY')
    and (f->>'priceBasis'<>'HOURLY' or duration is not null)
    and (f#>>'{price,minor}')::bigint between case when f->>'priceBasis'='TOTAL' then qty else 1 end and 99999999999,false);
exception when data_exception then return false;
end $$;
revoke all on function private.map_review_valid(jsonb,jsonb,jsonb,text) from public,anon,authenticated,service_role;

-- Keep the original event lock, usage accounting and replay contract.
-- The review is accepted only on the first valid finish of this claim.
create or replace function gateway.map_followup_step(actor uuid,session_key uuid,step text,args jsonb)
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
  review jsonb:=args->'review';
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
        and private.clean_line(reply)<>'' and reply<>t.answer
        and (review is null or (topic='details' and private.map_review_valid(d.facts,d.points,review,
          (select currency from private.markets where id=d.market and state<>'CLOSED')))) then
        event_state:='DONE';
        -- Keep the existing response format. The active follow-up is displayed
        -- from facts only. Once replaced it stays on the original Gemini turn.
        -- This is still the pin receipt's revision, including on lost replies.
        update private.drafts set
          facts=((case when review is null then facts else (facts-'scope')||review end)-'mapNext')
            ||jsonb_build_object('afterMap',jsonb_build_object('turnId',t.request_id,'topic',topic,'reply',reply)),
          stage=case when review is null then stage else 'READY' end,
          missing=case when review is null then missing else '[]'::jsonb end
          where id=draft_key;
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
notify pgrst,'reload schema';
