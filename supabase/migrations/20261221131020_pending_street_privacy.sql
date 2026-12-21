-- Keep the existing authenticated, idempotent interview gate. Mark the
-- original question as private in the same transaction as its pending
-- street offsets. No extra address column, history copy or client RPC.
create or replace function gateway.focused_interview_step(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  receipt jsonb;
  focus jsonb := nullif(args->'focus','null'::jsonb);
  field_name text := focus->>'field';
  supplied_role text := args->>'role';
  previous_focus jsonb;
  previous_role text;
  idx int;
  place_field text;
  marker jsonb;
  prior_question text;
begin
  -- The original step owns authorization, account / session checks, throttles,
  -- version checks, token reservations and the lock for (actor, request_id).
  receipt := gateway.interview_step(actor, session_key, step, args);
  if step='finish' and receipt#>'{draft,facts,pendingStreet}' is not null
      and receipt#>>'{draft,role}'='NEED' and receipt->>'state'='DONE' then
    update private.turns t set map_lookup=true
      where t.owner_id=actor and t.request_id=(args->>'requestId')::uuid
        and t.draft_id=(args->>'draftId')::uuid and t.state='DONE' and t.provider_reply
        and t.version+1=(receipt#>>'{draft,version}')::int and not t.map_lookup;
  end if;
  if step <> 'begin' then return receipt; end if;

  if receipt->>'state' <> 'ACQUIRED' then
    select t.edit_focus, d.kind::text into previous_focus, previous_role
      from private.turns t join private.drafts d on d.id = t.draft_id
      where t.owner_id = actor and t.request_id = (args->>'requestId')::uuid;
    if not found or previous_focus is distinct from focus or previous_role is distinct from supplied_role
      then perform private.fail('REQUEST_REUSED'); end if;
    return receipt;
  end if;
  -- Never grant the exception on a receipt replay. The underlying step
  -- has already locked the draft and inserted this one STARTED turn.
  marker:=receipt#>'{facts,pendingStreet}';
  if marker is not null then
    if supplied_role='NEED' and args->'locationAllowed'='true'::jsonb
        and marker->'stop'='1'::jsonb and marker->>'expiresAt' ~ '^[0-9]{13}$'
        and marker->>'start' ~ '^[0-9]{1,3}$' and marker->>'size' ~ '^[0-9]{1,3}$'
        and marker->>'length' ~ '^[0-9]{1,3}$'
        and receipt#>>'{history,-1,0,text}'='' then
      select prev.question into prior_question
      from private.turns cur join private.turns prev
        on prev.draft_id=cur.draft_id and prev.owner_id=cur.owner_id and prev.version=cur.version-1
      where cur.owner_id=actor and cur.request_id=(args->>'requestId')::uuid and cur.state='STARTED'
        and prev.state='DONE' and prev.provider_reply and prev.map_lookup
        and char_length(prev.question)<=900 and prev.started_at>clock_timestamp()-interval '15 minutes'
        and left(prev.answer,420)=receipt#>>'{history,-1,1,text}'
        and (marker->>'expiresAt')::bigint>floor(extract(epoch from clock_timestamp())*1000)
        and (marker->>'size')::int between 3 and 120
        and (marker->>'length')::int between (marker->>'start')::int+(marker->>'size')::int and 900
        -- A fresh ID after a failed request is safe only for an identical
        -- previously authorized continuation. A new answer cannot reuse it.
        and not exists (
          select from private.turns attempt
          where attempt.owner_id=cur.owner_id and attempt.draft_id=cur.draft_id
            and attempt.version=cur.version and attempt.request_id<>cur.request_id
            and (attempt.state<>'FAILED' or not attempt.map_lookup or attempt.question<>cur.question
              or attempt.edit_focus is distinct from focus
              or attempt.chat_media_digest is distinct from cur.chat_media_digest)
        );
    end if;
    if prior_question is null then
      receipt:=receipt #- '{facts,pendingStreet}';
    else
      -- This flag survives FAILED for retry checks. A successful finish
      -- replaces it with that turn's actual map usage as before.
      update private.turns set map_lookup=true
        where owner_id=actor and request_id=(args->>'requestId')::uuid and state='STARTED';
      receipt:=jsonb_set(receipt,'{history,-1,0,text}',to_jsonb(prior_question),false);
    end if;
  end if;
  if focus is null then return receipt; end if;

  -- A failed validation rolls back acquisition. A client cannot bind an index
  -- to a different saved revision or invent entries by passing an extra key.
  if (args->>'version')::int <= 0 or jsonb_typeof(focus) <> 'object'
    or coalesce(field_name,'') not in ('title','description','service','mode','handoff','places',
      'people','time','duration','price','bio','capacity','radius')
    or (supplied_role = 'NEED' and field_name in ('bio','capacity','radius'))
    or (supplied_role = 'WORKER' and field_name in ('title','description','people','time','duration','price'))
  then perform private.fail('INVALID_INPUT'); end if;
  if focus - 'field' - 'serviceIndex' - 'placeIndex' <> '{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;

  if focus ? 'serviceIndex' then
    if field_name not in ('service','mode','capacity','handoff')
      or jsonb_typeof(focus->'serviceIndex') <> 'number'
      or (focus->>'serviceIndex') !~ '^(0|[1-9][0-9]?)$' then perform private.fail('INVALID_INPUT'); end if;
    idx := (focus->>'serviceIndex')::int;
    if (supplied_role = 'NEED' and idx <> 0)
      or idx >= coalesce(jsonb_array_length(receipt#>'{facts,services}'),0) then perform private.fail('INVALID_INPUT'); end if;
  end if;
  if focus ? 'placeIndex' then
    if field_name <> 'places' or jsonb_typeof(focus->'placeIndex') <> 'number'
      or (focus->>'placeIndex') !~ '^(0|[1-9][0-9]{0,8})$' then perform private.fail('INVALID_INPUT'); end if;
    place_field := case when supplied_role = 'NEED' then 'locations' else 'areas' end;
    idx := (focus->>'placeIndex')::int;
    if (idx>=12 and (supplied_role<>'WORKER' or not (receipt->'facts'?'territoryIds')))
      or idx >= coalesce(jsonb_array_length(receipt->'facts'->place_field),0) then perform private.fail('INVALID_INPUT'); end if;
  end if;
  update private.turns set edit_focus = focus
    where owner_id = actor and request_id = (args->>'requestId')::uuid and state = 'STARTED';
  if not found then perform private.fail('STALE'); end if;
  return receipt || jsonb_build_object('focus',focus);
end
$$;
