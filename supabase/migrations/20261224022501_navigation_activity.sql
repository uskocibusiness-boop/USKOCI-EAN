-- One optional summary for all visible tabs. Opening or dismissing a
-- notification is independent of seeing the last post in its conversation.
-- Match messages.list participation, permissions and the 99+ display cap.
create function private.navigation_activity(actor uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  threads jsonb;
  decisions jsonb;
begin
  with participant as (
    select t.id from private.jobs j join private.threads t on t.job_id=j.id where j.owner_id=actor
    union all select a.id from private.applications a where a.worker_id=actor
    union all select g.job_id from private.agreements g where g.worker_id=actor and g.state<>'CANCELLED'
  ), pending as materialized (
    select t as room, coalesce(r.position,0) as seen
    from participant i join private.threads t on t.id=i.id
    left join private.read_positions r on r.thread_id=t.id and r.user_id=actor
    where t.last_position>coalesce(r.position,0)
  ), permitted as materialized (
    -- Sending does not mark a thread as read. Skip the full access
    -- check only when there is no incoming post after the read cursor.
    select * from pending p
    where case when exists (
      select from private.posts incoming where incoming.thread_id=(p.room).id
        and incoming.position>p.seen and incoming.author_id<>actor
    ) then private.can_chat(actor,p.room,false) else false end
  )
  select coalesce(jsonb_agg(jsonb_build_object('threadId',(k.room).id,
      'taskId',(k.room).job_id,'count',n.total) order by (k.room).id),'[]') into threads
  from permitted k cross join lateral (
    select count(*) as total from (
      select from private.posts p where p.thread_id=(k.room).id
        and p.position>k.seen and p.author_id<>actor and private.post_allowed(actor,k.room,p)
      limit 100
    ) unseen
  ) n where n.total>0;

  -- Only an actual decision by this viewer, never a count of all agreements.
  -- Include the deadline to retire a stale badge between maintenance passes.
  select coalesce(jsonb_agg(jsonb_build_object('agreementId',a.id,
      'until',a.deadline) order by a.id),'[]') into decisions
  from (
    select g.id,g.due_at as deadline from private.agreements g
      where g.owner_id=actor and g.state='AWAITING' and (g.due_at is null or g.due_at>now())
    union all
    select g.id,g.cancel_until from private.agreements g
      where (g.owner_id=actor or g.worker_id=actor) and g.state='CANCEL_PENDING'
        and g.cancel_by<>actor and g.cancel_until>now()
  ) a;
  return jsonb_build_object('threads',threads,'decisions',decisions);
end $$;

revoke all on function private.navigation_activity(uuid) from public,anon,authenticated;

-- Keep the existing account check, alert grouping and list cursor intact.
create or replace function private.read_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  item private.alert_events; level text; result jsonb;
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  cursor_id uuid:=(body->>'before')::uuid;
  through_id uuid:=(body->>'through')::uuid;
  cursor_at timestamptz; through_at timestamptz;
  page_size integer:=greatest(1,least(coalesce((body->>'limit')::integer,30),50));
  rows jsonb; unread integer;
  requested_hash bytea;
begin
  perform private.check_account(actor);
  if op='alerts.device' then
    if body?'installationKey' then
      if jsonb_typeof(body->'installationKey') is distinct from 'string'
         or body->>'installationKey' !~ '^[0-9a-f]{64}$' then perform private.fail('INVALID_INPUT'); end if;
      requested_hash:=extensions.digest(body->>'installationKey','sha256');
    end if;
    select d.preview into level from private.push_devices d where d.owner_id=actor and d.session_id=sid
      and (requested_hash is null or d.installation_hash=requested_hash)
      and private.push_session_active(d) order by d.registered_at desc,d.id limit 1;
    return jsonb_build_object('enabled',level is not null,'preview',coalesce(level,'SUMMARY'));
  elsif op='alerts.open' then
    result:=private.read_event(actor,op,body);
    select * into strict item from private.alert_events e where e.id=(result->>'id')::uuid and e.recipient_id=actor;
    return result||jsonb_build_object('present',private.alert_suppression(item) is null and exists(
      select from private.push_queue q join private.push_devices d on d.id=q.device_id and d.generation=q.generation
      where q.event_id=item.id and q.send_until>now() and q.state in
        ('SENDING','RECEIPT','CHECKING','PROVIDER_ACCEPTED','UNCERTAIN')
        and d.owner_id=actor and d.session_id=sid and private.push_session_active(d)));
  elsif op in ('alerts.unread','alerts.list') then
    select count(*) into unread from (select from private.alert_events e where e.recipient_id=actor
      and e.read_at is null and private.alert_visible(e) and private.alert_head(e,null,null,true) limit 100) n;
    if op='alerts.unread' then
      result:=jsonb_build_object('unread',unread);
      if body->'navigation'='true'::jsonb then
        result:=result||private.navigation_activity(actor);
      end if;
      return result;
    end if;
    if cursor_id is not null then
      select e.created_at into cursor_at from private.alert_events e where e.id=cursor_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;
    if through_id is not null then
      select e.created_at into through_at from private.alert_events e where e.id=through_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    else
      select a.created_at,a.id into through_at,through_id from (
        select e as item,e.created_at,e.id from private.alert_events e where e.recipient_id=actor
        order by e.created_at desc,e.id desc offset 0) a
        where private.alert_visible(a.item) order by a.created_at desc,a.id desc limit 1;
    end if;
    select coalesce(jsonb_agg(private.alert_row(x.item) order by x.created_at desc,x.id desc),'[]') into rows
      from (select a.* from (
          select e as item,e.id,e.created_at from private.alert_events e
          where e.recipient_id=actor and (e.created_at,e.id)<=(through_at,through_id)
            and (cursor_id is null or (e.created_at,e.id)<(cursor_at,cursor_id))
          order by e.created_at desc,e.id desc offset 0) a
        where private.alert_visible(a.item) and private.alert_head(a.item,through_at,through_id,false)
        order by a.created_at desc,a.id desc limit (page_size+1)) x;
    return jsonb_build_object('items',rows-page_size,'through',through_id,
      'hasMore',jsonb_array_length(rows)>page_size,'unread',unread);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
