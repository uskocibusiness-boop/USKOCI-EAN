-- One optional summary for all visible tabs. Opening or dismissing a
-- notification is independent of seeing the last post in its conversation.
-- Match messages.list participation, permissions and the 99+ display cap.
create or replace function private.navigation_activity(actor uuid) returns jsonb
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
  -- due_at schedules automatic completion. The owner may still object
  -- or confirm until the transition runs. Only cancel_until expires a choice.
  select coalesce(jsonb_agg(jsonb_build_object('agreementId',a.id,
      'until',a.deadline) order by a.id),'[]') into decisions
  from (
    select g.id,null::timestamptz as deadline from private.agreements g
      where g.owner_id=actor and g.state='AWAITING'
    union all
    select g.id,g.cancel_until from private.agreements g
      where (g.owner_id=actor or g.worker_id=actor) and g.state='CANCEL_PENDING'
        and g.cancel_by<>actor and g.cancel_until>now()
  ) a;
  return jsonb_build_object('threads',threads,'decisions',decisions);
end $$;

revoke all on function private.navigation_activity(uuid) from public,anon,authenticated;
