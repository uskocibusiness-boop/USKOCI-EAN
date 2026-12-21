-- Run with 00_fixture.sql in the rollback-only local harness.
create function pg_temp.export_claims(actor uuid, sid uuid, deadline timestamptz)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'session_id',sid,
    'role','authenticated','exp',extract(epoch from deadline)::bigint)::text,true);
end $$;
grant execute on function pg_temp.expect(boolean,text),
  pg_temp.export_claims(uuid,uuid,timestamptz) to authenticated;

do $$
declare
  actor_id uuid := pg_temp.person('Izvoz');
  long_sid uuid := gen_random_uuid();
  jwt_sid uuid := gen_random_uuid();
  short_sid uuid := gen_random_uuid();
  rid uuid := gen_random_uuid();
  long_jwt timestamptz := now() + interval '30 days';
  short_jwt timestamptz := date_trunc('second',now()) + interval '20 minutes';
  session_end timestamptz := now() + interval '10 minutes';
  snapshot jsonb;
  jwt_copy jsonb;
  session_copy jsonb;
  until_at timestamptz;
begin
  insert into auth.users(id,email,email_confirmed_at) values(actor_id,actor_id||'@export.invalid',now());
  insert into auth.sessions(id,user_id,not_after) values
    (long_sid,actor_id,null),(jwt_sid,actor_id,null),(short_sid,actor_id,session_end);
  perform pg_temp.expect(not has_function_privilege('authenticated','private.limit_export_deadline()','EXECUTE')
    and not has_table_privilege('authenticated','private.account_exports','UPDATE'),
    'deadline is internal');

  perform pg_temp.export_claims(actor_id,long_sid,long_jwt);
  set local role authenticated;
  snapshot := public.uskoci_commit('account.export','{"confirm":true}',rid);
  perform pg_temp.expect(jsonb_array_length(public.uskoci_read('account.page',snapshot)->'rows')>0,
    'fresh snapshot is available');
  reset role;
  select expires_at into strict until_at from private.account_exports where id=(snapshot->>'id')::uuid;
  perform pg_temp.expect((select expires_at=created_at+interval '168 hours' from private.account_exports
    where id=(snapshot->>'id')::uuid),'long JWT is capped at seven days');

  perform pg_temp.export_claims(actor_id,long_sid,long_jwt+interval '1 day');
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_commit('account.export','{"confirm":true}',rid)=snapshot,
    'request replay returns the same reference');
  perform pg_temp.export_claims(actor_id,jwt_sid,short_jwt);
  jwt_copy := public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  perform pg_temp.export_claims(actor_id,short_sid,long_jwt);
  session_copy := public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  reset role;
  perform pg_temp.expect((select expires_at=until_at from private.account_exports
    where id=(snapshot->>'id')::uuid),'replay cannot renew the deadline');
  perform pg_temp.expect((select expires_at=short_jwt from private.account_exports
    where id=(jwt_copy->>'id')::uuid),'earlier JWT deadline wins');
  perform pg_temp.expect((select expires_at=session_end from private.account_exports
    where id=(session_copy->>'id')::uuid),'earlier session deadline wins');

  update private.account_exports set expires_at=long_jwt where id=(jwt_copy->>'id')::uuid;
  perform pg_temp.expect((select expires_at=short_jwt from private.account_exports
    where id=(jwt_copy->>'id')::uuid),'even a later update cannot extend a short deadline');

  -- Moving a synthetic creation time backwards simulates entry into the expired set.
  update private.account_exports set created_at=clock_timestamp()-interval '168 hours'
    where id=(snapshot->>'id')::uuid;
  perform pg_temp.expect((select expires_at<=clock_timestamp() from private.account_exports
    where id=(snapshot->>'id')::uuid),'expired snapshot is available to existing housekeeping');
  perform pg_temp.export_claims(actor_id,long_sid,long_jwt);
  set local role authenticated;
  begin
    perform public.uskoci_read('account.page',snapshot);
    raise exception 'Expired snapshot was readable';
  exception when raise_exception then
    if sqlerrm<>'UNAVAILABLE' then raise; end if;
  end;
  reset role;

  -- The week containing the autumn clock change must not grant an extra hour.
  set local time zone 'Europe/Belgrade';
  insert into auth.sessions(id,user_id) values(gen_random_uuid(),actor_id) returning id into long_sid;
  insert into private.account_exports(user_id,session_id,created_at,expires_at)
    values(actor_id,long_sid,'2026-10-23 10:00:00+02','2026-11-23 10:00:00+01')
    returning expires_at into until_at;
  perform pg_temp.expect(until_at='2026-10-30 09:00:00+01'::timestamptz,'DST-safe 168 hours');
end $$;
