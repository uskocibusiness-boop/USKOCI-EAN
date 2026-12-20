-- Public photos must pass review for the exact owner, use, immutable bytes
-- and policy. Attaching to a private draft does not publish a file.
create function private.photo_policy() returns text language sql immutable set search_path = ''
as $$ select 'photo.1'::text $$;

create table private.photo_settings (
  singleton boolean primary key default true check(singleton),
  enabled boolean not null default false,
  model text not null default '',
  check(not enabled or model ~ '^gemini-[a-z0-9.-]{2,55}$')
);
insert into private.photo_settings default values;

-- One current result per file and policy. A request which lost a race can
-- only read the winner's status, even after the original lease expires.
create table private.photo_reviews (
  owner_id uuid not null references private.accounts,
  request_id uuid not null,
  media_id uuid not null references private.media on delete cascade,
  kind text not null check(kind in ('TASK_PHOTO','AVATAR')),
  sha256 text not null check(sha256 ~ '^[a-f0-9]{64}$'),
  policy text not null,
  describe boolean not null default false,
  confirmed_at timestamptz not null default clock_timestamp(),
  is_current boolean not null default true,
  phase text not null check(phase in ('STARTED','SENT','ALLOW','BLOCK','REVIEW','RETRY','SKIPPED')),
  session_key uuid,
  lease uuid,
  retry_at timestamptz,
  finished_at timestamptz,
  reason text,
  subject text,
  primary key(owner_id,request_id),
  check(kind='TASK_PHOTO' or not describe),
  check(not is_current or phase<>'SKIPPED'),
  check((phase in ('STARTED','SENT'))=(lease is not null)),
  check((phase in ('STARTED','SENT'))=(session_key is not null)),
  check((phase in ('STARTED','SENT','RETRY'))=(retry_at is not null)),
  check((phase in ('STARTED','SENT'))=(finished_at is null)),
  check(case when phase='ALLOW' then reason is not distinct from 'OK'
    when phase='BLOCK' then coalesce(reason in
      ('CONTACT','PRIVATE_DATA','PRIVACY','MINOR','EXPLICIT','UNSAFE','INVALID_MEDIA'),false)
    when phase in ('REVIEW','RETRY') then reason is not distinct from 'UNCONFIRMED'
    else reason is null end),
  check(subject is null or (describe and phase='ALLOW' and subject in
    ('WALL','FLOOR','WINDOW','ROOM','FURNITURE','PIPE','SINK','APPLIANCE','VEHICLE','GARDEN','BOX','TOOL','GARMENT','DEVICE')))
);
create unique index current_photo_review on private.photo_reviews(media_id,policy) where is_current;
create index photo_review_media on private.photo_reviews(media_id);
alter table private.photo_reviews enable row level security;
alter table private.photo_settings enable row level security;
revoke all on private.photo_reviews,private.photo_settings from public,anon,authenticated,service_role;

create function private.photo_allowed(f private.media) returns boolean
language sql stable set search_path = '' as $$
  select (f).state='ATTACHED' and exists(select from private.photo_reviews r
    where r.media_id=(f).id and r.policy=private.photo_policy() and r.is_current
      and r.owner_id=(f).owner_id and r.kind=(f).kind and r.sha256=(f).sha256
      and r.phase='ALLOW' and r.reason='OK')
$$;

create function private.guard_photo_content() returns trigger language plpgsql set search_path = '' as $$
begin
  if old.kind in ('AVATAR','TASK_PHOTO') or new.kind in ('AVATAR','TASK_PHOTO') then
    if (old.id,old.owner_id,old.kind,old.mime) is distinct from (new.id,new.owner_id,new.kind,new.mime)
      or (old.state='REMOVED' and new.state<>'REMOVED')
      or ((old.bytes,old.sha256) is distinct from (new.bytes,new.sha256)
        and not (new.state='REMOVED' and new.bytes is null and new.sha256 is null))
      then perform private.fail('INVALID_MEDIA'); end if;
    if new.state='REMOVED' and old.state<>'REMOVED' then
      delete from private.photo_reviews r where r.media_id=old.id;
    end if;
  end if;
  return new;
end $$;
create trigger photo_content before update of id,owner_id,kind,mime,bytes,sha256,state on private.media
  for each row execute function private.guard_photo_content();

create function private.guard_public_photos() returns trigger language plpgsql set search_path = '' as $$
declare
  ids uuid[];
  actor uuid;
  purpose text;
  count_allowed integer;
begin
  if tg_table_name='accounts' then
    if new.avatar_id is null then return new; end if;
    actor:=new.id; purpose:='AVATAR'; ids:=array[new.avatar_id];
  else
    if cardinality(new.media_ids)=0 then return new; end if;
    actor:=new.owner_id; purpose:='TASK_PHOTO'; ids:=new.media_ids;
  end if;
  -- Keep the referenced media locked until the public pointer is committed.
  perform f.id from private.media f where f.id=any(ids) and f.owner_id=actor order by f.id for share;
  select count(*) into count_allowed from private.media f
    where f.id=any(ids) and f.owner_id=actor and f.kind=purpose and private.photo_allowed(f);
  if count_allowed<>cardinality(ids) then perform private.fail('PHOTO_REVIEW_REQUIRED'); end if;
  return new;
end $$;
create trigger check_public_avatar before insert or update of avatar_id,id on private.accounts
  for each row execute function private.guard_public_photos();
create trigger check_public_job_photos before insert or update of media_ids,owner_id on private.jobs
  for each row execute function private.guard_public_photos();

-- Re-check current approval for public reads, including old files existing
-- before this migration. Owner and assigned evidence access keep their
-- previous checks. No changes to private messaging or support attachments.
alter function private.media_visible(uuid,uuid) rename to media_visible_before_photos;
create function private.media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select private.media_visible_before_photos($1,$2) and exists(select from private.media f where f.id=$2
    and (f.owner_id=$1 or f.kind not in ('TASK_PHOTO','AVATAR')
      or private.photo_allowed(f) or private.support_evidence_visible($1,$2)))
$$;


create function private.photo_status(f private.media,r private.photo_reviews,lang text)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('mediaId',(f).id,'language',lang,'policy',private.photo_policy(),
    'state',case when (r).phase is null then 'UNREVIEWED'
      when (r).phase in ('STARTED','SENT') and (r).retry_at<=statement_timestamp() then 'RETRY'
      when (r).phase in ('STARTED','SENT') then 'PENDING' else (r).phase end,
    'reason',case when (r).phase in ('STARTED','SENT') and (r).retry_at<=statement_timestamp()
      then 'UNCONFIRMED' else (r).reason end,
    'subject',(r).subject,
    'retryAfter',case when (r).retry_at is not null then
      greatest(0,ceil(extract(epoch from (r).retry_at-statement_timestamp()))::integer) end)
$$;

-- The Edge worker verifies the JWT. Repeat session, account, file and policy
-- verification in SQL on every step, particularly just before a paid request.
create function gateway.photo_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  f private.media;
  r private.photo_reviews;
  prior private.photo_reviews;
  lang text;
  ids uuid[];
  list jsonb;
  rid uuid;
  lease_id uuid;
  wants_description boolean;
  cfg private.photo_settings;
  limits private.model_limits;
  day_start timestamptz;
  ceiling_tokens constant integer:=8192;
  policy_id text:=private.photo_policy();
  phase_now text;
  reason_now text;
  subject_now text;
  metered jsonb;
  prompt integer;
  output integer;
  thinking integer;
  tokens integer;
  bill private.model_usage;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=clock_timestamp()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  perform private.account_guard(actor);
  if step is null or step not in ('status','statuses','begin','reserve','finish','abort')
    or jsonb_typeof(args) is distinct from 'object' or octet_length(args::text)>4096
    then perform private.fail('INVALID_INPUT'); end if;
  select a.language into strict lang from private.accounts a where a.id=actor;
  if step in ('status','statuses') then
    perform private.throttle(actor,'photo.status',120,60);
    if step='status' then
      if args-'mediaId'<>'{}'::jsonb or args->>'mediaId' is null then perform private.fail('INVALID_INPUT'); end if;
      ids:=array[(args->>'mediaId')::uuid];
    else
      if args-'mediaIds'<>'{}'::jsonb or jsonb_typeof(args->'mediaIds') is distinct from 'array'
        then perform private.fail('INVALID_INPUT'); end if;
      if jsonb_array_length(args->'mediaIds') not between 1 and 6 then perform private.fail('INVALID_INPUT'); end if;
      select array_agg(x::uuid order by pos) into ids
        from jsonb_array_elements_text(args->'mediaIds') with ordinality a(x,pos);
      if (select count(distinct e) from unnest(ids) e)<>cardinality(ids) then perform private.fail('INVALID_INPUT'); end if;
    end if;
    select coalesce(jsonb_agg(private.photo_status(m,v,lang) order by a.pos),'[]'::jsonb) into list
      from unnest(ids) with ordinality a(mid,pos)
      join private.media m on m.id=a.mid and m.owner_id=actor and m.kind in ('AVATAR','TASK_PHOTO')
        and (m.state='ATTACHED' or (m.state='READY' and m.expires_at>clock_timestamp()))
      left join private.photo_reviews v on v.media_id=m.id and v.policy=policy_id and v.is_current
        and v.owner_id=m.owner_id and v.kind=m.kind and v.sha256=m.sha256;
    if step='statuses' then return jsonb_build_object('items',list); end if;
    if jsonb_array_length(list)<>1 then perform private.fail('UNAVAILABLE'); end if;
    return list->0;
  end if;

  rid:=(args->>'requestId')::uuid;
  if rid is null or args->>'policy' is distinct from policy_id then perform private.fail('INVALID_INPUT'); end if;
  select * into f from private.media m where m.id=(args->>'mediaId')::uuid and m.owner_id=actor
    and m.kind in ('AVATAR','TASK_PHOTO') and m.mime='image/jpeg'
    and (m.state='ATTACHED' or (m.state='READY' and m.expires_at>clock_timestamp())) for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into r from private.photo_reviews v where v.media_id=f.id and v.policy=policy_id and v.is_current
    and v.owner_id=actor and v.sha256=f.sha256 and v.kind=f.kind for update;
  if step='begin' then
    if args->'confirm' is distinct from 'true'::jsonb or jsonb_typeof(args->'describe') is distinct from 'boolean'
      or (f.kind='AVATAR' and args->'describe'='true'::jsonb)
      then perform private.fail('INVALID_INPUT'); end if;
    wants_description:=(args->>'describe')::boolean;
    select * into prior from private.photo_reviews v where v.owner_id=actor and v.request_id=rid;
    if found then
      if (prior.media_id,prior.policy,prior.describe) is distinct from (f.id,policy_id,wants_description)
        then perform private.fail('REQUEST_REUSED'); end if;
      return private.photo_status(f,r,lang);
    end if;
    if r.phase in ('ALLOW','BLOCK','REVIEW') then return private.photo_status(f,r,lang); end if;
    perform private.throttle(actor,'photo.begin',24,600);
    if r.retry_at>clock_timestamp() then
      insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,is_current,phase,finished_at)
        values(actor,rid,f.id,f.kind,f.sha256,policy_id,wants_description,false,'SKIPPED',clock_timestamp());
      return private.photo_status(f,r,lang);
    end if;
    if r.media_id is not null then
      update private.photo_reviews v set is_current=false,phase='RETRY',lease=null,session_key=null,
        reason='UNCONFIRMED',finished_at=coalesce(v.finished_at,clock_timestamp())
        where v.owner_id=actor and v.request_id=r.request_id;
    end if;
    select * into cfg from private.photo_settings where singleton;
    if cfg.enabled is not true or cfg.model is distinct from args->>'model'
      or not exists(select from private.model_limits l where l.singleton and l.enabled and l.max_turn_tokens>=ceiling_tokens)
      then
      insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,retry_at,finished_at)
        values(actor,rid,f.id,f.kind,f.sha256,policy_id,wants_description,'RETRY','UNCONFIRMED',
          clock_timestamp()+interval '30 seconds',clock_timestamp()) returning * into r;
      return private.photo_status(f,r,lang);
    end if;
    insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,session_key,lease,retry_at)
      values(actor,rid,f.id,f.kind,f.sha256,policy_id,wants_description,'STARTED',session_key,gen_random_uuid(),
        clock_timestamp()+interval '60 seconds') returning * into r;
    return jsonb_build_object('state','ACQUIRED','mediaId',f.id,'kind',f.kind,'language',lang,'bytes',f.bytes,
      'sha256',f.sha256,'lease',r.lease,'policy',r.policy);
  end if;


  lease_id:=(args->>'lease')::uuid;
  if r.media_id is null or r.request_id<>rid or r.session_key is distinct from session_key
    or lease_id is null or r.lease is distinct from lease_id or r.retry_at<=clock_timestamp()
    or args->>'sha256' is distinct from f.sha256 then perform private.fail('UNAVAILABLE'); end if;
  if step='reserve' then
    if r.phase<>'STARTED' then perform private.fail('REQUEST_REUSED'); end if;
    -- Serialize global and per-account usage across all model features.
    select * into cfg from private.photo_settings where singleton for share;
    select * into limits from private.model_limits where singleton for update;
    day_start:=date_trunc('day',clock_timestamp(),'UTC');
    if cfg.enabled is not true or cfg.model is distinct from args->>'model'
      or limits.enabled is not true or ceiling_tokens>limits.max_turn_tokens
      or r.retry_at<=clock_timestamp()
      or (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start)
        +ceiling_tokens>limits.day_tokens
      or (select coalesce(sum(charged),0) from private.model_usage where user_id=actor and started_at>=day_start)
        +ceiling_tokens>limits.user_day_tokens then
      update private.photo_reviews v set phase='RETRY',reason='UNCONFIRMED',session_key=null,lease=null,
        retry_at=clock_timestamp()+interval '60 seconds',finished_at=clock_timestamp()
        where v.owner_id=actor and v.request_id=rid;
      return '{"allowed":false}'::jsonb;
    end if;
    insert into private.model_usage(user_id,request_id,model,reserved,charged,started_at)
      values(actor,lease_id,cfg.model,ceiling_tokens,ceiling_tokens,clock_timestamp());
    update private.photo_reviews v set phase='SENT' where v.owner_id=actor and v.request_id=rid;
    return '{"allowed":true}'::jsonb;
  end if;

  if step='abort' then
    -- The provider may have accepted an interrupted request. Retain the
    -- entire charge, and never resend on a read or a repeated request id.
    if r.phase='STARTED' and args->>'reason'='INVALID_MEDIA' then
      phase_now:='BLOCK'; reason_now:='INVALID_MEDIA';
    else
      phase_now:='RETRY'; reason_now:='UNCONFIRMED';
    end if;
  else
    if r.phase<>'SENT' then perform private.fail('UNAVAILABLE'); end if;
    select * into bill from private.model_usage u where u.user_id=actor and u.request_id=lease_id for update;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    phase_now:=args->>'decision'; reason_now:=args->>'reason'; subject_now:=args->>'subject';
    if (phase_now='ALLOW' and reason_now='OK' or phase_now='REVIEW' and reason_now='UNCONFIRMED'
      or phase_now='BLOCK' and reason_now in ('CONTACT','PRIVATE_DATA','PRIVACY','MINOR','EXPLICIT','UNSAFE'))
      is not true then perform private.fail('INVALID_INPUT'); end if;
    if subject_now is not null and (phase_now<>'ALLOW' or r.describe is not true) then
      perform private.fail('INVALID_INPUT');
    end if;
    metered:=args->'usage';
    prompt:=(metered->>'promptTokenCount')::integer;
    output:=(metered->>'candidatesTokenCount')::integer;
    thinking:=(metered->>'thoughtsTokenCount')::integer;
    tokens:=(metered->>'totalTokenCount')::integer;
    if prompt>0 and output>=0 and thinking>=0 and tokens>=prompt::bigint+output+thinking then
      update private.model_usage set charged=tokens,metering=jsonb_build_object(
        'promptTokenCount',prompt,'candidatesTokenCount',output,'thoughtsTokenCount',thinking,'totalTokenCount',tokens
      ) where user_id=actor and request_id=lease_id;
    else
      tokens:=null;
    end if;
    if tokens is null or tokens>bill.reserved or output not between 1 and 1024
      or not exists(select from private.photo_settings s where s.singleton and s.enabled and s.model=bill.model)
      or not exists(select from private.model_limits l where l.singleton and l.enabled)
      then phase_now:='REVIEW'; reason_now:='UNCONFIRMED'; subject_now:=null; end if;
  end if;
  update private.photo_reviews v set phase=phase_now,subject=subject_now,reason=reason_now,lease=null,
    session_key=null,finished_at=clock_timestamp(),
    retry_at=case when phase_now='RETRY' then clock_timestamp()+
      case when r.phase='SENT' then interval '90 seconds' else interval '30 seconds' end end
    where v.owner_id=actor and v.request_id=rid returning * into r;
  return private.photo_status(f,r,lang);
exception
  when data_exception or not_null_violation or check_violation then perform private.fail('INVALID_INPUT');
  when unique_violation then perform private.fail('REQUEST_REUSED');
end $$;

create function public.uskoci_photo_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql set search_path = '' as $$
  select gateway.photo_step(actor,session_key,step,args)
$$;
revoke all on function private.photo_policy(),private.photo_allowed(private.media),private.guard_photo_content(),
  private.guard_public_photos(),private.media_visible(uuid,uuid),private.media_visible_before_photos(uuid,uuid),
  private.photo_status(private.media,private.photo_reviews,text) from public,anon,authenticated,service_role;
revoke all on function gateway.photo_step(uuid,uuid,text,jsonb),public.uskoci_photo_step(uuid,uuid,text,jsonb)
  from public,anon,authenticated;
grant execute on function gateway.photo_step(uuid,uuid,text,jsonb),public.uskoci_photo_step(uuid,uuid,text,jsonb)
  to service_role;

-- Existing media cleanup also releases stale review leases in small batches.
-- No provider request or second charge can be initiated here.
create index photo_review_deadline on private.photo_reviews(retry_at)
  where phase in ('STARTED','SENT');
alter function gateway.media_service(text,jsonb) rename to media_service_before_photos;
create function gateway.media_service(action text,body jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb:=gateway.media_service_before_photos(action,body);
begin
  if action='claim' then
    with expired as (
      select owner_id,request_id from private.photo_reviews
        where phase in ('STARTED','SENT') and retry_at<=clock_timestamp()
        order by retry_at limit 50 for update skip locked
    )
    update private.photo_reviews v set phase='RETRY',reason='UNCONFIRMED',session_key=null,
      lease=null,finished_at=clock_timestamp()
      from expired x where (x.owner_id,x.request_id)=(v.owner_id,v.request_id);
  end if;
  return result;
end $$;
revoke all on function gateway.media_service_before_photos(text,jsonb) from public,anon,authenticated,service_role;
revoke all on function gateway.media_service(text,jsonb) from public,anon,authenticated;
grant execute on function gateway.media_service(text,jsonb) to service_role;
notify pgrst,'reload schema';
