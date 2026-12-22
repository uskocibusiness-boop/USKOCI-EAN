-- A removed object can still arrive after the storage deletion was
-- acknowledged. Check an indexed page on idle passes instead of scanning
-- the entire media history or invoking Edge unconditionally.
alter table private.rs_worker_routes add column media_after uuid;
create index rs_media_recheck on private.media(id) where state='REMOVED' and purged_at is not null;

create function private.rs_late_upload() returns boolean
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
  if after_id is distinct from next_id then
    update private.rs_worker_routes set media_after=next_id where lane='maintenance';
  end if;
  return late;
end $$;
revoke all on function private.rs_late_upload() from public,anon,authenticated,service_role;

create or replace function private.rs_work_due(kind text, at_time timestamptz) returns boolean
language plpgsql set search_path='' as $$
begin
  if kind='push' then
    return exists(select from private.push_queue where state='READY' and due_at<=at_time+interval '2 seconds')
        or exists(select from private.push_queue where state='RECEIPT' and due_at<=at_time)
        or exists(select from private.push_queue where state in ('SENDING','CHECKING') and lease_until<=at_time)
        or exists(select from private.push_queue where quiet_since is not null and due_at<=at_time)
        or exists(select from private.push_queue where state='SUPPRESSED' and reason='VISIBLE' and due_at<=at_time);
  elsif kind='maintenance' then
    if exists(select from private.media where state in ('PENDING','READY') and expires_at<=at_time)
        or exists(select from private.media where state='REMOVED' and purged_at is null and purge_after<=at_time)
        or exists(select from private.photo_reviews where phase in ('STARTED','SENT') and retry_at<=at_time)
        or exists(select from private.account_closures where completed_at is null and scrubbed_at is not null
                    and coalesce(auth_next_at,requested_at)<=at_time
                    and private.account_auth_ready(user_id,id)) then return true; end if;
    return private.rs_late_upload();
  end if;
  return false;
end $$;
