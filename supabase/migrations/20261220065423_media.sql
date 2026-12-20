-- Uploads are staged. Only an authorized domain transaction may attach one.
-- No direct Storage reads, listings, client writes, URL signing or upserts.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('uskoci-media','uskoci-media',false,5242880,array['image/jpeg','audio/mp4']);
create policy protect_uskoci_files on storage.objects as restrictive for all to anon,authenticated
  using (bucket_id <> 'uskoci-media') with check (bucket_id <> 'uskoci-media');
create policy protect_uskoci_bucket on storage.buckets as restrictive for all to anon,authenticated
  using (id <> 'uskoci-media') with check (id <> 'uskoci-media');

create table private.media (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references private.accounts(id),
  kind text not null check (kind in ('AVATAR','TASK_PHOTO','MESSAGE_PHOTO','MESSAGE_VOICE','SUPPORT_PHOTO')),
  object_path text generated always as (id::text ||
    case when kind='MESSAGE_VOICE' then '.m4a' else '.jpg' end) stored unique,
  mime text not null,
  bytes bigint not null check (bytes between 1 and 5242880),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  duration_ms integer,
  state text not null default 'PENDING' check (state in ('PENDING','READY','ATTACHED','REMOVED')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '24 hours'),
  attached_at timestamptz,
  purge_after timestamptz,
  purge_token uuid,
  purged_at timestamptz,
  check (case when kind='MESSAGE_VOICE' then mime='audio/mp4' and bytes<=4194304 and
           (duration_ms is null or duration_ms between 1 and 120000) and
           (state in ('PENDING','REMOVED') or duration_ms is not null)
         else mime='image/jpeg' and duration_ms is null end),
  check (state<>'ATTACHED' or attached_at is not null),
  check ((state='REMOVED') = (purge_after is not null or purged_at is not null))
);
alter table private.media enable row level security;
revoke all on private.media from public,anon,authenticated,service_role;
create index media_by_owner on private.media(owner_id,state,created_at);
create index media_pending_expiry on private.media(expires_at) where state in ('PENDING','READY');
create index media_purge_queue on private.media(purge_after) where state='REMOVED' and purged_at is null;
alter table private.accounts add constraint accounts_avatar_ref foreign key (avatar_id) references private.media(id);
create index accounts_avatar on private.accounts(avatar_id) where avatar_id is not null;

-- A later domain migration expands visibility after checking live membership,
-- blocks and the reference from the current parent row.
create function private.media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (select from private.media m where m.id=media_id and m.owner_id=actor and m.state='ATTACHED')
$$;

create function private.attach_media(actor uuid,media_id uuid,expected_kind text) returns void
language plpgsql set search_path = '' as $$
begin
  perform private.check_account(actor);
  update private.media m set state='ATTACHED',attached_at=clock_timestamp()
    where m.id=media_id and m.owner_id=actor and m.kind=expected_kind and m.state='READY'
      and m.expires_at>clock_timestamp();
  if not found then perform private.fail('UNAVAILABLE'); end if;
end $$;

-- Internal only. The caller must first lock and authorize the parent record.
create function private.retire_media(media_id uuid) returns void
language sql set search_path = '' as $$
  update private.media m set state='REMOVED',purge_after=clock_timestamp()+interval '5 minutes'
    where m.id=media_id and m.state='ATTACHED'
$$;

create function private.read_media(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare m private.media;
begin
  if op<>'media.get' then perform private.fail('UNKNOWN_OPERATION'); end if;
  perform private.check_account(actor);
  select * into m from private.media x where x.id=(body->>'mediaId')::uuid;
  if not found or not coalesce(
    case when m.state in ('PENDING','READY') then m.owner_id=actor and m.expires_at>now()
      when m.state='ATTACHED' then private.allowed(m.owner_id) and not private.is_blocked(actor,m.owner_id)
        and private.media_visible(actor,m.id)
      else false end, false)
    then perform private.fail('UNAVAILABLE'); end if;
  return jsonb_build_object('id',m.id,'kind',m.kind,'mime',m.mime,'bytes',m.bytes,
    'durationMs',m.duration_ms,'state',m.state)
    || case when m.owner_id=actor and m.state in ('PENDING','READY') then jsonb_build_object('sha256',m.sha256)
       else '{}'::jsonb end;
end $$;

create function private.write_media(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  media_id uuid := (body->>'mediaId')::uuid;
  account private.accounts;
  ver integer;
begin
  perform private.check_account(actor);
  if op='media.prepare' then
    perform private.throttle(actor,'media.prepare',20,600);
    -- Serialize the outstanding-upload quota per account.
    perform 1 from private.accounts where id=actor for update;
    if (select count(*) from private.media m where m.owner_id=actor
        and m.state in ('PENDING','READY') and m.expires_at>now()) >= 20 then
      perform private.fail('TOO_FAST');
    end if;
    insert into private.media(owner_id,kind,mime,bytes,sha256)
      values(actor,body->>'kind',body->>'mime',(body->>'bytes')::bigint,body->>'sha256')
      returning id into media_id;
    -- A receipt can be replayed. Only return an identifier, never permission.
    return jsonb_build_object('id',media_id);
  elsif op='media.discard' then
    update private.media m set state='REMOVED',purge_after=clock_timestamp()+interval '5 minutes'
      where m.id=media_id and m.owner_id=actor and m.state in ('PENDING','READY');
    if not found then perform private.fail('UNAVAILABLE'); end if;
    return jsonb_build_object('id',media_id);
  elsif op='media.avatar' then
    if not (body?'mediaId') then perform private.fail('INVALID_INPUT'); end if;
    select * into account from private.accounts where id=actor for update;
    if account.version is distinct from (body->>'version')::integer then perform private.fail('STALE'); end if;
    if media_id is not distinct from account.avatar_id then
      return jsonb_build_object('id',actor,'version',account.version);
    end if;
    if media_id is not null then perform private.attach_media(actor,media_id,'AVATAR'); end if;
    update private.accounts set avatar_id=media_id,changed_at=clock_timestamp(),version=version+1
      where id=actor returning version into ver;
    perform private.retire_media(account.avatar_id);
    perform private.signal(actor,'account');
    return jsonb_build_object('id',actor,'version',ver);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

-- Called by Edge after it has re-checked the caller's live session, read the
-- bytes, checked the digest, and validated the JPEG or MPEG-4 audio container.
create function gateway.media_service(action text,body jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  m private.media;
  ready integer;
  batch jsonb;
begin
  if action='accept' then
    select * into m from private.media where id=(body->>'mediaId')::uuid for update;
    if not found or m.state not in ('PENDING','READY') or m.expires_at<=clock_timestamp()
       or not private.allowed(m.owner_id) or m.sha256 is distinct from body->>'sha256'
       or not exists (
         select from storage.objects o where o.bucket_id='uskoci-media' and o.name=m.object_path
          and o.metadata->>'mimetype'=m.mime and (o.metadata->>'size')::bigint=m.bytes
       ) then perform private.fail('UNAVAILABLE'); end if;
    if m.state='PENDING' then
      update private.media set state='READY',duration_ms=(body->>'durationMs')::integer where id=m.id;
    end if;
    return jsonb_build_object('id',m.id);
  elsif action='claim' then
    -- Transition under the same row lock as attach_media. Wait five minutes
    -- before deletion so that an upload which just lost its lease can settle.
    with expired as (
      select id from private.media where state in ('PENDING','READY') and expires_at<=now()
        order by expires_at limit 50 for update skip locked
    )
    update private.media x set state='REMOVED',purge_after=now()+interval '5 minutes'
      from expired where expired.id=x.id;
    -- A late object after a timed-out HTTP upload is eligible again. Restrict
    -- this reconciliation to keys minted by this table in this single bucket.
    with late as (
      select x.id from private.media x join storage.objects o on o.name=x.object_path
        and o.bucket_id='uskoci-media' where x.state='REMOVED' and x.purged_at is not null
        limit 20 for update of x skip locked
    )
    update private.media x set purged_at=null,purge_after=now() from late where x.id=late.id;
    with queue as (
      select id from private.media where state='REMOVED' and purged_at is null and purge_after<=now()
        order by purge_after limit 20 for update skip locked
    ), claimed as (
      update private.media x set purge_token=gen_random_uuid(),purge_after=now()+interval '5 minutes'
        from queue where x.id=queue.id returning x.object_path,x.purge_token
    )
    select coalesce(jsonb_agg(jsonb_build_object('path',object_path,'token',purge_token)),'[]'::jsonb)
      into batch from claimed;
    return batch;
  elsif action='purged' then
    update private.media z set purged_at=clock_timestamp(),purge_after=null,purge_token=null
      from jsonb_to_recordset(body->'batch') as item(path text,token uuid)
      where z.state='REMOVED' and z.object_path=item.path and z.purge_token=item.token
        and not exists (select from storage.objects o where o.bucket_id='uskoci-media' and o.name=z.object_path);
    get diagnostics ready = row_count;
    return jsonb_build_object('purged',ready);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
create function public.uskoci_media_service(action text,body jsonb) returns jsonb
language sql security invoker set search_path = '' as $$ select gateway.media_service(action,body) $$;
revoke all on function public.uskoci_media_service(text,jsonb),gateway.media_service(text,jsonb)
  from public,anon,authenticated;
grant execute on function public.uskoci_media_service(text,jsonb),gateway.media_service(text,jsonb) to service_role;
notify pgrst,'reload schema';
