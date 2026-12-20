-- Review corrections stay in the same interview. Bind their field and index
-- to the original attempt in the same transaction that acquires the lock.
alter table private.turns add column edit_focus jsonb
  check (edit_focus is null or jsonb_typeof(edit_focus) = 'object');

create function gateway.focused_interview_step(actor uuid, session_key uuid, step text, args jsonb)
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
begin
  -- The original step owns authorization, account / session checks, throttles,
  -- version checks, token reservations and the lock for (actor, request_id).
  receipt := gateway.interview_step(actor, session_key, step, args);
  if step <> 'begin' then return receipt; end if;

  if receipt->>'state' <> 'ACQUIRED' then
    select t.edit_focus, d.kind::text into previous_focus, previous_role
      from private.turns t join private.drafts d on d.id = t.draft_id
      where t.owner_id = actor and t.request_id = (args->>'requestId')::uuid;
    if not found or previous_focus is distinct from focus or previous_role is distinct from supplied_role
      then perform private.fail('REQUEST_REUSED'); end if;
    return receipt;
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
      or (focus->>'placeIndex') !~ '^(0|[1-9]|1[01])$' then perform private.fail('INVALID_INPUT'); end if;
    place_field := case when supplied_role = 'NEED' then 'locations' else 'areas' end;
    idx := (focus->>'placeIndex')::int;
    if idx >= coalesce(jsonb_array_length(receipt->'facts'->place_field),0) then perform private.fail('INVALID_INPUT'); end if;
  end if;
  update private.turns set edit_focus = focus
    where owner_id = actor and request_id = (args->>'requestId')::uuid and state = 'STARTED';
  if not found then perform private.fail('STALE'); end if;
  return receipt || jsonb_build_object('focus',focus);
end
$$;

revoke all on function gateway.interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
revoke all on function gateway.focused_interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.focused_interview_step(uuid,uuid,text,jsonb) to service_role;

create or replace function public.uskoci_interview_step(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language sql security invoker set search_path = '' as $$
  select gateway.focused_interview_step(actor,session_key,step,args)
$$;
revoke all on function public.uskoci_interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.uskoci_interview_step(uuid,uuid,text,jsonb) to service_role;
