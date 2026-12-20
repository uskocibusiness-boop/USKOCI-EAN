-- Anonymous bootstrap has no personal fields. Version checks below are repeated
-- under a row lock at acceptance so a previously open screen cannot consent
-- to a different agreement.
create function gateway.markets() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'currency',m.currency,'zone',m.zone,
    'state',m.state,'businessEnabled',m.business_enabled,'termsVersion',m.terms_version,
    'privacyVersion',m.privacy_version) order by m.id),'[]'::jsonb)
  from private.markets m where m.state in ('TRIAL','LIVE')
$$;
grant execute on function gateway.markets() to anon, authenticated;
create function public.uskoci_markets() returns jsonb
language sql stable security invoker set search_path = '' as $$ select gateway.markets() $$;
grant execute on function public.uskoci_markets() to anon, authenticated;

create function private.read_account(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if op='account.self' then
    return jsonb_build_object(
      'userId',actor,'markets',gateway.markets(),
      'ready',private.allowed(actor),
      'profile',(select jsonb_build_object('id',a.id,'name',a.display_name,'avatarId',a.avatar_id,
          'market',a.market,'language',a.language,'status',a.status,'version',a.version,'createdAt',a.created_at)
        from private.accounts a where a.id=actor),
      'preferences',(select jsonb_build_object('messages',p.messages,'tasks',p.tasks,'agreements',p.agreements,
        'reminders',p.reminders,'quietFrom',to_char(p.quiet_from,'HH24:MI'),'quietUntil',to_char(p.quiet_until,'HH24:MI'))
        from private.preferences p where p.user_id=actor),
      'revision',coalesce((select revision from public.changes where user_id=actor),0));
  elsif op='account.blocked' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('id',b.blocked_user,'name',a.display_name,
        'since',b.created_at) order by b.created_at desc)
      from private.blocks b join private.accounts a on a.id=b.blocked_user where b.by_user=actor
    ),'[]'::jsonb);
  elsif op='account.sessions' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('current',s.id::text=auth.jwt()->>'session_id',
        'startedAt',s.created_at,'lastSeen',coalesce(s.refreshed_at,s.created_at)) order by s.created_at desc)
      from auth.sessions s where s.user_id=actor and (s.not_after is null or s.not_after>now())
    ),'[]'::jsonb);
  elsif op='account.acceptances' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('market',c.market,'language',c.language,'termsVersion',c.terms_version,
        'privacyVersion',c.privacy_version,'agreedAt',c.agreed_at) order by c.agreed_at desc)
        from private.acceptances c where c.user_id=actor
    ),'[]'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.write_account(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  existing private.accounts;
  m private.markets;
  display text := private.clean_line(body->>'name');
  counterpart uuid;
  ver integer;
begin
  if op in ('account.accept','account.rename') then
    if display is null or char_length(display) not between 2 and 60
       or display !~ '[a-zA-ZÀ-žА-яЂ-џ]' or display ~ '[0-9@:/<>{}\[\]#]'
       or display ~ '[[:cntrl:]]' then perform private.fail('INVALID_NAME'); end if;
  end if;
  if op='account.accept' then
    select * into m from private.markets where id=body->>'market' for share;
    if not found or m.state='CLOSED' then perform private.fail('MARKET_CLOSED'); end if;
    if body->'adult' is distinct from 'true'::jsonb or body->'agreed' is distinct from 'true'::jsonb
       or m.terms_version is distinct from body->>'termsVersion'
       or m.privacy_version is distinct from body->>'privacyVersion' or body->>'language' is null
       then perform private.fail('CONSENT_REQUIRED'); end if;
    insert into private.accounts(id,display_name,market,language)
      values(actor,display,m.id,body->>'language') on conflict(id) do nothing;
    select * into existing from private.accounts where id=actor for update;
    if existing.status<>'ACTIVE' or existing.market<>m.id then perform private.fail('ACCOUNT_CHANGED'); end if;
    insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
      values(actor,m.id,body->>'language',m.terms_version,m.privacy_version,true) on conflict do nothing;
    insert into private.preferences(user_id) values(actor) on conflict do nothing;
    perform private.signal(actor,'account');
    return jsonb_build_object('id',actor,'version',existing.version);
  end if;

  if op in ('account.rename','account.language','account.preferences') then
    select * into existing from private.accounts where id=actor for update;
    if existing.version is distinct from (body->>'version')::integer then perform private.fail('STALE'); end if;
    if op='account.preferences' then
      update private.preferences p set
        messages=coalesce((body->>'messages')::boolean,p.messages),
        tasks=coalesce((body->>'tasks')::boolean,p.tasks),
        agreements=coalesce((body->>'agreements')::boolean,p.agreements),
        reminders=coalesce((body->>'reminders')::boolean,p.reminders),
        quiet_from=case when body?'quietFrom' then (body->>'quietFrom')::time else p.quiet_from end,
        quiet_until=case when body?'quietUntil' then (body->>'quietUntil')::time else p.quiet_until end
      where p.user_id=actor;
    end if;
    update private.accounts set
      display_name=case when op='account.rename' then display else display_name end,
      language=case when op='account.language' then (body->>'language')::private.ui_language else language end,
      changed_at=now(),version=version+1 where id=actor returning version into ver;
    perform private.signal(actor,'account');
    return jsonb_build_object('id',actor,'version',ver);
  elsif op in ('account.block','account.unblock') then
    counterpart := (body->>'userId')::uuid;
    if actor=counterpart or not exists(select from private.accounts where id=counterpart)
      then perform private.fail('UNAVAILABLE'); end if;
    if op='account.block' then
      insert into private.blocks(by_user,blocked_user) values(actor,counterpart) on conflict do nothing;
    else
      delete from private.blocks where by_user=actor and blocked_user=counterpart;
    end if;
    perform private.signal(actor,'account');
    -- No counterpart notification and no hint about who blocked them.
    perform private.signal(counterpart,'account');
    return jsonb_build_object('id',counterpart);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

-- Explicit domain routing. No user input is interpolated into SQL or a function name.
create function private.read_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.read_account(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

create function private.write_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.write_account(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

create function gateway.uskoci_read(op text, body jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare actor uuid := private.uid();
begin
  if op is null or length(op)>64 or jsonb_typeof(body) is distinct from 'object' or octet_length(body::text)>32768
    then perform private.fail('INVALID_INPUT'); end if;
  if op not in ('account.self','account.sessions','account.acceptances') then
    perform private.check_account(actor);
  end if;
  return private.read_domain(actor,op,body);
exception when data_exception then perform private.fail('INVALID_INPUT');
end $$;
grant execute on function gateway.uskoci_read(text,jsonb) to authenticated;
create function public.uskoci_read(op text, body jsonb default '{}') returns jsonb
language sql stable security invoker set search_path = '' as $$ select gateway.uskoci_read(op,body) $$;
grant execute on function public.uskoci_read(text,jsonb) to authenticated;

create function gateway.uskoci_commit(op text, body jsonb, request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := private.uid();
  rid uuid := request_id;
  digest bytea;
  saved private.receipts;
  answer jsonb;
begin
  if op is null or length(op)>64 or rid is null or jsonb_typeof(body) is distinct from 'object'
    or octet_length(body::text)>65536 then perform private.fail('INVALID_INPUT'); end if;
  if op<>'account.accept' then perform private.check_account(actor); end if;
  digest:=extensions.digest(body::text,'sha256');
  perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,0));
  select * into saved from private.receipts r where r.user_id=actor and r.request_id=rid;
  if found then
    if saved.operation<>op or saved.fingerprint<>digest then perform private.fail('REQUEST_REUSED'); end if;
    return saved.result;
  end if;
  perform private.throttle(actor,'writes',90,60);
  answer:=private.write_domain(actor,op,body);
  insert into private.receipts(user_id,request_id,operation,fingerprint,result) values(actor,rid,op,digest,answer);
  return answer;
exception when data_exception or not_null_violation or check_violation then
  perform private.fail('INVALID_INPUT');
end $$;
grant execute on function gateway.uskoci_commit(text,jsonb,uuid) to authenticated;
create function public.uskoci_commit(op text, body jsonb, request_id uuid) returns jsonb
language sql security invoker set search_path = '' as $$ select gateway.uskoci_commit(op,body,request_id) $$;
grant execute on function public.uskoci_commit(text,jsonb,uuid) to authenticated;

notify pgrst,'reload schema';
