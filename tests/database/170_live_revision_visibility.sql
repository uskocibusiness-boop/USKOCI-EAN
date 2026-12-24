-- Visibility in a subscription batch is independent of the prior session.
-- The business API still rejects every inactive session with its normal error.
grant execute on function pg_temp.expect(boolean,text) to authenticated;

do $$
declare
  a uuid:=pg_temp.person('Vida');
  b uuid:=pg_temp.person('Milan');
  phone uuid:=gen_random_uuid();
  tablet uuid:=gen_random_uuid();
  old uuid:=gen_random_uuid();
  other_device uuid:=gen_random_uuid();
  state record;
  visible uuid[];
begin
  insert into auth.users(id,email_confirmed_at) values(a,now()),(b,now());
  insert into auth.sessions(id,user_id,not_after)
    values(phone,a,null),(tablet,a,null),(old,a,now()),(other_device,b,now()+interval '1 day');
  perform private.signal(a,'messages');
  perform private.signal(b,'messages');
  perform pg_temp.expect((select relrowsecurity from pg_class where oid='public.changes'::regclass)
    and has_function_privilege('authenticated','gateway.live_user()','EXECUTE')
    and not has_function_privilege('anon','gateway.live_user()','EXECUTE')
    and not has_table_privilege('anon','public.changes','SELECT')
    and not has_table_privilege('authenticated','public.changes','UPDATE')
    and not has_schema_privilege('authenticated','private','USAGE'),
    'only authenticated reads, no direct edits or private schema access');

  delete from auth.sessions where id=tablet;
  set local role authenticated;
  for state in select * from (values
    (a,phone,true), (a,tablet,false), (b,other_device,true), (a,old,false),
    (a,other_device,false), (a,null::uuid,false), (null::uuid,phone,false),
    (a,phone,true)
  ) as cases(actor,sid,allowed) loop
    perform set_config('request.jwt.claims',jsonb_build_object(
      'role','authenticated','sub',state.actor,'session_id',state.sid,
      'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
    select array_agg(user_id) into visible from public.changes;
    if state.allowed then
      perform pg_temp.expect(visible=array[state.actor] and gateway.live_user()=state.actor,
        'the current session sees its own revision and no other');
    else
      perform pg_temp.expect(visible is null and gateway.live_user() is null,
        'no revision leaks through a missing, stale or mismatched session');
      begin
        perform public.uskoci_read('alerts.unread');
        raise exception 'inactive session read an application response';
      exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
      begin
        perform public.uskoci_commit('messages.seen','{}',gen_random_uuid());
        raise exception 'inactive session reached a business command';
      exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
    end if;
  end loop;
  reset role;
  update auth.users set banned_until=now()+interval '5 minutes' where id=a;
  set local role authenticated;
  perform pg_temp.expect(not exists(select from public.changes),'suspended account has no visibility');
  reset role;
end $$;
