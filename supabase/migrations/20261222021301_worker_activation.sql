-- No switches are enabled by this migration. An operator can keep the
-- two non-secret, per-lane settings in a private row alongside its target.
-- A missing value retains the separate Edge-environment configuration.
alter table private.rs_worker_routes add column activation text
  check(activation is null or (lane='push' and activation='standard')
    or (lane='maintenance' and activation='cleanup'));

create or replace function private.rs_worker_gate(operation text, body jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare target text:=body->>'lane'; code uuid; ack uuid; configured text; accepted timestamptz:=clock_timestamp();
  previous timestamptz; first_due timestamptz; delay_ms integer:=0;
begin
  if auth.jwt()->>'role' is distinct from 'service_role' or target is null or target not in ('push','maintenance')
    or jsonb_typeof(body) is distinct from 'object' or not coalesce(pg_input_is_valid(body->>'ticket','uuid'),false)
    then return 'false'::jsonb; end if;
  code:=(body->>'ticket')::uuid;
  if operation='take_signal' and body-'lane'-'ticket'='{}'::jsonb then
    update private.rs_worker_routes set pending=null,claimed_at=accepted,started=started+1,receipt=gen_random_uuid(),
        retry_at=accepted+interval '90 seconds'
      where lane=target and enabled and pending=code and offered_at>accepted-interval '45 seconds'
      returning receipt,settled_at,activation into ack,previous,configured;
    if ack is null then return 'false'::jsonb; end if;
    if target='push' then
      -- Chats coalesce for two seconds. Sleep at the edge, never inside
      -- the user's transaction. SQL still checks eligibility at send time.
      select min(due_at) into first_due from private.push_queue
        where state='READY' and due_at<=accepted+interval '2 seconds';
      delay_ms:=least(2100,greatest(0,ceil(extract(epoch from
        (greatest(first_due+interval '30 ms',previous+interval '1 second',accepted)-accepted))*1000)::int));
    end if;
    return jsonb_strip_nulls(jsonb_build_object('receipt',ack,'delayMs',delay_ms,'activation',configured));
  elsif operation='settle_signal' and body-'lane'-'ticket'-'ok'='{}'::jsonb
      and jsonb_typeof(body->'ok')='boolean' then
    update private.rs_worker_routes set receipt=null,settled_at=accepted,
      succeeded=succeeded+case when body->'ok'='true' then 1 else 0 end,
      failed=failed+case when body->'ok'='true' then 0 else 1 end,
      problem=case when body->'ok'='true' then null else 'TRANSPORT' end,
      retry_at=accepted+case when body->'ok'='true' then interval '0 seconds' else interval '1 minute' end
      where lane=target and receipt=code and retry_at>accepted returning claimed_at into previous;
    if not found then return 'false'::jsonb; end if;
    -- A newer arrival may have occurred after the worker's last check.
    -- Only a fresh deadline can continue this handoff. Older backlog,
    -- quiet hours and failures rely on the normal minute recovery.
    if target='push' and body->'ok'='true' and exists(
      select from private.push_queue where state='READY' and due_at>previous
        and due_at<=accepted+interval '2 seconds') then
      perform private.rs_signal('push');
    end if;
    return 'true'::jsonb;
  end if;
  return 'false'::jsonb;
end $$;
create or replace function private.rs_late_upload() returns boolean
language plpgsql set search_path='' as $$
declare after_id uuid; next_id uuid; late boolean;
begin
  select media_after into after_id from private.rs_worker_routes where lane='maintenance' and enabled
    and retry_at<=clock_timestamp() for update skip locked;
  if not found then return false; end if;
  with page as materialized(
    select id,object_path from private.media
      where state='REMOVED' and purged_at is not null
        and id>coalesce(after_id,'00000000-0000-0000-0000-000000000000'::uuid)
      order by id limit 256
  )
  select (select id from page order by id offset 255 limit 1),exists(
    select from page p cross join lateral (
      select 1 from storage.objects o where o.bucket_id='uskoci-media' and o.name=p.object_path limit 1
    ) found_object
  ) into next_id,late;
  -- Keep a page containing late arrivals until the usual claim has taken
  -- ownership. A failed signal must not defer recovery for a full sweep.
  if not late and after_id is distinct from next_id then
    update private.rs_worker_routes set media_after=next_id where lane='maintenance';
  end if;
  return late;
end $$;
