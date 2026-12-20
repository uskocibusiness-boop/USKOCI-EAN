-- A photo in the assistant conversation is private, even if it has
-- passed content review. The user explicitly chooses a subset and order.
alter table private.drafts add column public_photos uuid[] not null default '{}'
  check (cardinality(public_photos)<=6 and public_photos <@ attachments);

-- Covers removal from the draft, deletion, closure of an account and
-- old clients unaware of the separate publication selection.
create function private.trim_photo_selection() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.attachments is distinct from old.attachments then
    new.public_photos:=array(select id from unnest(new.public_photos) with ordinality q(id,n)
      where id=any(new.attachments) order by n);
  end if;
  return new;
end $$;
create trigger trim_photo_selection before update of attachments on private.drafts
  for each row execute function private.trim_photo_selection();
revoke all on function private.trim_photo_selection() from public,anon,authenticated,service_role;

create or replace function private.write_drafts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  selection uuid[];
  result jsonb;
begin
  if op='drafts.photos' and (body->>'version')::int=0 and jsonb_array_length(body->'mediaIds')>0 then
    insert into private.drafts(id,owner_id,kind,market)
      select (body->>'id')::uuid,actor,'NEED',a.market from private.accounts a where a.id=actor
      on conflict(id) do nothing;
  end if;
  -- The version lock remains held and all changes roll back on rejection.
  result:=private.update_drafts(actor,op,body);
  if op='drafts.photos' and body?'publicMediaIds' then
    if jsonb_typeof(body->'publicMediaIds') is distinct from 'array' or jsonb_array_length(body->'publicMediaIds')>6
      then perform private.fail('INVALID_MEDIA'); end if;
    selection:=array(select value::uuid from jsonb_array_elements_text(body->'publicMediaIds'));
    if cardinality(selection)<>(select count(distinct id) from unnest(selection) id)
      then perform private.fail('INVALID_MEDIA'); end if;
    update private.drafts d set public_photos=selection
      where d.id=(result->>'id')::uuid and d.owner_id=actor and d.kind='NEED' and selection <@ d.attachments;
    if not found then perform private.fail('INVALID_MEDIA'); end if;
  end if;
  return result;
end $$;

-- Include the private timeline and state in the same read, independent
-- of the number of previously reviewed files. No storage keys or raw findings.
create or replace function private.draft_view(actor uuid,draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select private.initial_draft_view(actor,draft_id)||jsonb_build_object(
    'baseProfileVersion',d.base_profile_version,'pointHints',d.point_hints,
    'publicMediaIds',d.public_photos,'photoStates',coalesce((
      select jsonb_agg((private.photo_status(f,r,null)-'language')||
        jsonb_build_object('at',coalesce(f.attached_at,f.created_at)) order by x.n)
      from unnest(d.attachments) with ordinality x(id,n)
      join private.media f on f.id=x.id and f.owner_id=d.owner_id and f.kind='TASK_PHOTO' and f.state='ATTACHED'
      left join private.photo_reviews r on r.media_id=f.id and r.owner_id=f.owner_id and r.sha256=f.sha256
        and r.kind=f.kind and r.is_current and r.policy=private.photo_policy()
    ),'[]'::jsonb))
    from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;

create or replace function private.publish_job(actor uuid,body jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  m private.markets;
  j private.jobs;
  f jsonb;
  svc jsonb;
  sid uuid;
  item uuid;
  price_mode text;
  job_mode text;
  qty integer;
  from_at timestamptz;
  to_at timestamptz;
  cutoff timestamptz;
  time_kind text;
  anchor extensions.geography;
  basis text;
begin
  perform private.throttle(actor,'publish',25,86400);
  d:=private.lock_draft(actor,(body->>'draftId')::uuid,(body->>'version')::int);
  if d.kind<>'NEED' or d.stage<>'READY' then perform private.fail('NOT_READY'); end if;
  select * into m from private.markets where id=d.market and state<>'CLOSED' for share;
  if not found then perform private.fail('MARKET_CLOSED'); end if;
  f:=d.facts;
  if jsonb_array_length(f->'services')<>1 or jsonb_array_length(f#>'{services,0,modes}') is distinct from 1 then
    perform private.fail('SERVICE_REQUIRED');
  end if;
  svc:=f#>'{services,0}';
  job_mode:=svc#>>'{modes,0}';
  qty:=(f->>'people')::int;
  price_mode:=f->>'priceMode';
  time_kind:=f#>>'{schedule,kind}';
  from_at:=(f#>>'{schedule,startsAt}')::timestamptz;
  to_at:=(f#>>'{schedule,endsAt}')::timestamptz;
  if qty is null or qty not between 1 and 50 or coalesce(price_mode,'') not in ('MY_PRICE','OFFERS')
    or coalesce(time_kind,'') not in ('FLEXIBLE','FIXED_WINDOW') then perform private.fail('NOT_READY'); end if;
  if (time_kind='FIXED_WINDOW' and (from_at is null or from_at<=now() or to_at is null))
    or (to_at is not null and (to_at<=now() or (from_at is not null and to_at<=from_at))) then
    perform private.fail('TIME_EXPIRED');
  end if;
  -- The start of a fixed window stops applications. Flexible work is open
  -- through its requested deadline. An unbounded listing must be renewed.
  cutoff:=case when time_kind='FIXED_WINDOW' then from_at
    else coalesce(to_at,greatest(now(),from_at)+interval '30 days') end;
  if price_mode='MY_PRICE' then
    basis:=f->>'priceBasis';
    if f#>>'{price,currency}' is distinct from m.currency or coalesce(basis,'') not in ('TOTAL','PER_PERSON','HOURLY')
      or coalesce((f#>>'{price,minor}')::bigint,0) not between (case when basis='TOTAL' then qty else 1 end) and 99999999999
      then perform private.fail('INVALID_PRICE'); end if;
  end if;
  if job_mode='ON_SITE' then
    if coalesce(jsonb_array_length(f->'locations'),0)=0 or jsonb_array_length(d.points)<>jsonb_array_length(f->'locations')
      then perform private.fail('LOCATION_REQUIRED'); end if;
    anchor:=private.approximate(private.geo((d.points#>>'{0,latitude}')::float8,(d.points#>>'{0,longitude}')::float8));
  end if;
  if cardinality(d.attachments)<>(select count(*) from private.media
      where id=any(d.attachments) and owner_id=actor and kind='TASK_PHOTO' and state='ATTACHED')
      then perform private.fail('INVALID_MEDIA'); end if;
  perform private.assert_public(f->>'title','TASK');
  perform private.assert_public(f->>'description','TASK');
  sid:=private.resolve_service(svc);
  insert into private.jobs(owner_id,draft_id,market,service_id,mode,handoff,title,description,people,free_slots,currency,
      price_mode,price_minor,basis,zone,time_kind,starts_at,ends_at,duration_minutes,closes_at,public_point,media_ids)
    values(actor,d.id,d.market,sid,job_mode,svc->'handoff',private.clean_line(f->>'title'),btrim(f->>'description'),
      qty,array(select generate_series(1,qty)),m.currency,price_mode,
      case when price_mode='MY_PRICE' then (f#>>'{price,minor}')::bigint end,basis,
      m.zone,time_kind,from_at,to_at,(f->>'durationMinutes')::int,cutoff,anchor,d.public_photos)
    returning * into j;
  if job_mode='ON_SITE' then
    insert into private.job_points(job_id,position,place_id,exact_point,note)
      select j.id,n,p->>'placeId',private.geo((p->>'latitude')::float8,(p->>'longitude')::float8),p->>'note'
      from jsonb_array_elements(d.points) with ordinality q(p,n);
  end if;
  -- Publication cannot be used to retain a hidden copy of a private photo.
  -- Deleting the history later never removes a published photo.
  foreach item in array d.attachments loop
    if not item=any(d.public_photos) then perform private.retire_media(item); end if;
  end loop;
  update private.drafts set attachments=d.public_photos,stage='PUBLISHED',result_id=j.id,updated_at=now(),version=version+1 where id=d.id;
  insert into private.publication_matches(job_id,user_id,profile_version)
    select j.id,c.user_id,c.profile_version from private.match_recipients(j) c;
  perform private.signal(actor,'tasks',j.id);
  return j.id;
end $$;
