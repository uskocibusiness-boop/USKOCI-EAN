-- Optional speech transcription shares the existing model limits. Store only
-- a receipt for a metered call. Neither audio nor the transcript enter SQL.
create table private.dictation_attempts (
  user_id uuid not null,
  request_id uuid not null,
  finished_at timestamptz,
  primary key(user_id,request_id),
  foreign key(user_id,request_id) references private.model_usage on delete cascade
);
alter table private.dictation_attempts enable row level security;
revoke all on private.dictation_attempts from public,anon,authenticated,service_role;

create function gateway.dictation_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  rid uuid := (args->>'requestId')::uuid;
  limits private.model_limits;
  seconds integer;
  tokens integer;
  day_start timestamptz;
  attempt private.dictation_attempts;
  metered jsonb;
  prompt integer;
  output integer;
  thinking integer;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  if step is null or step not in ('check','reserve','finish') then perform private.fail('UNKNOWN_OPERATION'); end if;
  if step<>'check' and rid is null then perform private.fail('INVALID_INPUT'); end if;

  if step='finish' then
    select * into attempt from private.dictation_attempts where user_id=actor and request_id=rid for update;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    if attempt.finished_at is null then
      metered:=args->'usage';
      prompt:=(metered->>'promptTokenCount')::integer;
      output:=(metered->>'candidatesTokenCount')::integer;
      thinking:=(metered->>'thoughtsTokenCount')::integer;
      tokens:=(metered->>'totalTokenCount')::integer;
      if prompt>0 and output>=0 and thinking>=0 and tokens>=prompt::bigint+output+thinking then
        update private.model_usage set charged=tokens,metering=jsonb_build_object(
          'promptTokenCount',prompt,'candidatesTokenCount',output,'thoughtsTokenCount',thinking,'totalTokenCount',tokens
        ) where user_id=actor and request_id=rid;
      end if;
      update private.dictation_attempts set finished_at=clock_timestamp() where user_id=actor and request_id=rid;
    end if;
    return '{"finished":true}'::jsonb;
  end if;

  if step='reserve' then
    perform private.throttle(actor,'dictation',20,60);
    seconds:=(args->>'seconds')::integer;
    if seconds is null or seconds not between 1 and 30 then perform private.fail('INVALID_INPUT'); end if;
    select * into limits from private.model_limits where singleton for update;
  else
    seconds:=30;
    select * into limits from private.model_limits where singleton;
  end if;
  -- 32 audio tokens per rounded-up second, plus a fixed allowance for the
  -- short instruction, format, output ceiling (512) and provider overhead.
  tokens:=2048+32*seconds;
  if limits.enabled is not true or limits.model is distinct from args->>'model' or tokens>limits.max_turn_tokens
    then return '{"allowed":false}'::jsonb; end if;
  day_start:=date_trunc('day',clock_timestamp(),'UTC');
  if (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start)+tokens>limits.day_tokens
    or (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start and user_id=actor)
      +tokens>limits.user_day_tokens then return '{"allowed":false}'::jsonb; end if;
  if step='reserve' then
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,limits.model,tokens,tokens) on conflict do nothing;
    if not found then perform private.fail('REQUEST_REUSED'); end if;
    insert into private.dictation_attempts(user_id,request_id) values(actor,rid);
  end if;
  return '{"allowed":true}'::jsonb;
exception when data_exception then perform private.fail('INVALID_INPUT');
end $$;

create function public.uskoci_dictation_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql security invoker set search_path = '' as $$
  select gateway.dictation_step(actor,session_key,step,args)
$$;
revoke all on function gateway.dictation_step(uuid,uuid,text,jsonb),
  public.uskoci_dictation_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.dictation_step(uuid,uuid,text,jsonb),
  public.uskoci_dictation_step(uuid,uuid,text,jsonb) to service_role;
