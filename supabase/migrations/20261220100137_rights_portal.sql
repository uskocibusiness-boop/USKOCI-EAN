-- Own support correspondence and closure only, including after a market
-- withdrawal. Existing operators continue to use the regular audited queue.
-- A browser must verify the current mailbox in a fresh OTP session. No public
-- contact form can grant an agent role, read somebody else's case or collect
-- attachments. The application and ordinary access checks are unchanged.
create function private.portal_identity() returns uuid
language plpgsql stable set search_path = '' as $$
declare actor uuid:=private.uid(); claims jsonb:=auth.jwt();
begin
  if not exists(
    select from auth.sessions s join auth.users u on u.id=s.user_id
      join auth.mfa_amr_claims proof on proof.session_id=s.id
    where s.id=(claims->>'session_id')::uuid and s.user_id=actor
      and nullif(lower(u.email),'')=lower(claims->>'email')
      and proof.authentication_method='otp'
      and proof.created_at between now()-interval '10 minutes' and now()
      and s.created_at between now()-interval '10 minutes' and now()
      and to_timestamp((claims->>'exp')::double precision)>now()
  ) then perform private.fail('SESSION_EXPIRED'); end if;
  return actor;
end $$;

create function private.portal_appealable(c private.support_cases) returns boolean
language sql stable set search_path = '' as $$
  select (c).status in ('DECIDED','CLOSED') and
    exists (select from private.support_decisions d where d.case_id=(c).id and d.prior_id is null) and
    not exists(select from private.support_events e where e.case_id=(c).id and e.kind='APPEAL') and
    not exists(select from private.support_measures m where m.notice_case_id=(c).id and m.lifted_at is not null)
$$;

create function private.portal_case(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  c private.support_cases;
  prev uuid; next_agent uuid; action text;
  message text:=nullif(btrim(normalize(body->>'text',NFC),E' \n\r\t'),'');
  marker integer; rows jsonb; cursor_time timestamptz; cursor_id uuid;
begin
  if op='inbox' then
    if body-'before'<>'{}' then perform private.fail('INVALID_INPUT'); end if;
    if body?'before' then
      select x.updated_at,x.id into cursor_time,cursor_id from private.support_cases x
        where x.id=(body->>'before')::uuid and x.owner_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;
    perform private.throttle(actor,'rights.list',60,600);
    select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'number',t.case_number,'topic',t.topic,
      'status',t.status,'at',t.updated_at) order by t.updated_at desc,t.id desc),'[]') into rows
      from (select x.* from private.support_cases x where x.owner_id=actor
        and (cursor_id is null or (x.updated_at,x.id)<(cursor_time,cursor_id))
        order by x.updated_at desc,x.id desc limit 20) t;
    return jsonb_build_object('items',rows);
  end if;

  if op='read' then
    if body-'caseId'-'before'<>'{}' or not body?'caseId' then perform private.fail('INVALID_INPUT'); end if;
    select * into c from private.support_cases x where x.id=(body->>'caseId')::uuid and x.owner_id=actor for share;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    perform private.throttle(actor,'support.view',120,600);
    marker:=coalesce((body->>'before')::integer,c.version+1);
    if marker<1 or marker>c.version+1 then perform private.fail('INVALID_INPUT'); end if;
    insert into private.support_views(case_id,viewer_id,session_id,version)
      values(c.id,actor,(auth.jwt()->>'session_id')::uuid,c.version);
    select coalesce(jsonb_agg(jsonb_build_object('role',e.role,'kind',e.kind,
      'text',e.body,'at',e.created_at,'position',e.version) order by e.version),'[]') into rows
      from (select x.* from private.support_events x where x.case_id=c.id and x.version<marker
        and x.kind not in ('CLAIM','CLOSE') order by x.version desc limit 25) e;
    return jsonb_build_object('id',c.id,'number',c.case_number,'version',c.version,'status',c.status,
      'topic',c.topic,'events',rows,'appealable',private.portal_appealable(c),
      'canReply',c.status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL'));
  end if;

  if jsonb_typeof(body->'text') is distinct from 'string' or message is null or length(message)>3000 or
    translate(message,E'\r\n\t','') ~ '[[:cntrl:]]' or (op<>'reply' and length(message)<5)
    then perform private.fail('INVALID_INPUT'); end if;
  if op='create' then
    if body-'text'-'topic'<>'{}' or coalesce(body->>'topic','') not in ('SERVICE','PRIVACY','TECHNICAL','SAFETY')
      then perform private.fail('INVALID_INPUT'); end if;
    perform private.throttle(actor,'support.create',6,3600);
    perform private.throttle(actor,'support.create.daily',20,86400);
    insert into private.support_cases(owner_id,topic) values(actor,body->>'topic') returning * into c;
    action:='OPEN';
  elsif op in ('reply','appeal') then
    if body-'text'-'caseId'-'version'<>'{}' or jsonb_typeof(body->'version') is distinct from 'number'
      then perform private.fail('INVALID_INPUT'); end if;
    select * into c from private.support_cases x where x.id=(body->>'caseId')::uuid and x.owner_id=actor for update;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    if c.version is distinct from (body->>'version')::integer then perform private.fail('STALE'); end if;
    perform private.throttle(actor,'support.reply',24,600);
    prev:=c.assignee_id;
    if op='reply' and c.status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL') then
      action:='COMMENT';
    elsif op='appeal' and private.portal_appealable(c) then action:='APPEAL';
    else perform private.fail('UNAVAILABLE'); end if;
    update private.support_cases set
      status=case when action='APPEAL' then 'APPEAL' when status='WAITING' then 'IN_REVIEW' else status end,
      assignee_id=case when action='APPEAL' then null else assignee_id end,
      version=version+1,updated_at=clock_timestamp() where id=c.id returning * into c;
  else perform private.fail('INVALID_INPUT'); end if;
  insert into private.support_events(case_id,version,actor_id,role,kind,body)
    values(c.id,c.version,actor,'OWNER',action,message);
  perform private.signal(actor,'support',c.id);
  if prev is not null then perform private.signal(prev,'support'); end if;
  if action in ('OPEN','APPEAL') then
    for next_agent in select a.user_id from private.support_agents a
      where a.scope=c.topic and private.support_claimable(a.user_id,c) order by a.user_id loop
      perform private.signal(next_agent,'support');
    end loop;
  end if;
  return jsonb_build_object('id',c.id,'number',c.case_number,'version',c.version);
end $$;

create function gateway.uskoci_rights(op text,body jsonb,request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid:=private.portal_identity();
  rid uuid:=request_id; answer jsonb; state text;
  digest_value bytea; prior private.receipts;
begin
  if op is null or op not in ('status','inbox','read','create','appeal','reply','close') or
     jsonb_typeof(body) is distinct from 'object' or octet_length(body::text)>16000 or
     ((op in ('create','appeal','reply','close'))<>(rid is not null))
    then perform private.fail('INVALID_INPUT'); end if;
  if op='status' then
    if body<>'{}' then perform private.fail('INVALID_INPUT'); end if;
    perform private.throttle(actor,'rights.status',60,600);
    select a.status into state from private.accounts a where a.id=actor;
    return jsonb_build_object('status',case when state='CLOSING' then 'CLOSING'
      when state in ('ACTIVE','SUSPENDED') then 'AVAILABLE' else 'UNAVAILABLE' end);
  end if;
  if op='close' then
    if body is distinct from '{"confirm":true}'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
    return gateway.uskoci_commit('account.close',body,rid);
  end if;
  perform private.require_rights(actor);
  if op in ('inbox','read') then return private.portal_case(actor,op,body); end if;
  digest_value:=extensions.digest(body::text,'sha256');
  perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,0));
  select * into prior from private.receipts x where x.user_id=actor and x.request_id=rid;
  if found then
    if prior.operation<>'rights.'||op or prior.fingerprint<>digest_value then perform private.fail('REQUEST_REUSED'); end if;
    return prior.result;
  end if;
  perform private.throttle(actor,'writes',90,60);
  if op='create' then
    -- A tab may be closed before the receipt arrives. For an identical
    -- message from the same owner, return the case number after reopening.
    perform pg_advisory_xact_lock(hashtextextended(actor::text||encode(digest_value,'hex'),481));
    select x.result into answer from private.receipts x
      where x.user_id=actor and x.operation='rights.create'
      and x.fingerprint=digest_value and x.created_at>=now()-interval '10 minutes'
      order by x.created_at desc limit 1;
  end if;
  if answer is null then answer:=private.portal_case(actor,op,body); end if;
  insert into private.receipts(user_id,request_id,operation,fingerprint,result)
    values(actor,rid,'rights.'||op,digest_value,answer);
  return answer;
exception when data_exception or not_null_violation or check_violation then
  perform private.fail('INVALID_INPUT');
end $$;

create function public.uskoci_rights(op text,body jsonb,request_id uuid) returns jsonb
language sql security invoker set search_path = '' as $$
  select gateway.uskoci_rights($1,$2,$3)
$$;
revoke all on function private.portal_identity(),private.portal_case(uuid,text,jsonb),
  private.portal_appealable(private.support_cases),gateway.uskoci_rights(text,jsonb,uuid),
  public.uskoci_rights(text,jsonb,uuid) from public,anon,authenticated,service_role;
grant execute on function gateway.uskoci_rights(text,jsonb,uuid),public.uskoci_rights(text,jsonb,uuid)
  to authenticated;
notify pgrst,'reload schema';
