-- The last editable package might still have the panel open. Old calls
-- fail without modifying the application or placing another notification.
create function pg_temp.reject_change(who uuid,payload jsonb,reason text) returns void
language plpgsql as $$
begin
  perform private.write_domain(who,'applications.capacity',payload);
  raise exception 'accepted invalid application correction';
exception when raise_exception then if sqlerrm<>reason then raise; end if;
end $$;

do $$
declare
  author uuid:=pg_temp.person('Luka');
  worker uuid:=pg_temp.person('Irena','RS',true);
  other_id uuid:=pg_temp.person('Mia','RS',true);
  job uuid:=pg_temp.task(author);
  aid uuid:=pg_temp.apply_for(worker,job);
  details jsonb:=jsonb_build_object('id',aid);
  initial jsonb:=private.read_domain(author,'applications.get',details);
  change jsonb:=details||jsonb_build_object('version',initial->'version','taskVersion',initial->'taskVersion',
    'capacity','BUSINESS','confirm',true);
  sid uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  app jsonb;
  owner_rev bigint;
  worker_rev bigint;
  original_alerts integer;
  agreed uuid;
begin
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details)?'capacities')
    and not (initial?'capacities') and not (private.read_domain(worker,'applications.mine','{}')->0?'capacities')
    and initial->>'capacity'='PRIVATE','no edit affordance in the old or new reader');
  perform pg_temp.reject_change(author,change,'STALE');
  perform pg_temp.reject_change(other_id,change,'STALE');
  perform pg_temp.reject_change(worker,change-'confirm','STALE');
  perform pg_temp.reject_change(worker,change||'{"taskVersion":0}','STALE');
  perform pg_temp.reject_change(worker,change||'{"capacity":"PRIVATE"}','STALE');
  insert into private.blocks(by_user,blocked_user) values(author,worker);
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details)?'capacities'),'blocked');
  perform pg_temp.reject_change(worker,change,'STALE');
  delete from private.blocks where by_user=author and blocked_user=worker;
  update private.markets set business_enabled=false where id='RS';
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details)?'capacities'),
    'no changes after market rules change');
  update private.markets set business_enabled=true where id='RS';

  select revision into strict owner_rev from public.changes where user_id=author;
  select revision into strict worker_rev from public.changes where user_id=worker;
  select count(*) into original_alerts from private.alert_events where recipient_id in (author,worker);
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(sid,worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',worker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  for attempt in 1..2 loop
    begin
      perform public.uskoci_commit('applications.capacity',change,rid);
      raise exception 'a previous client edited a submitted declaration';
    exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  end loop;
  reset role;
  app:=private.read_domain(author,'applications.get',details);
  perform pg_temp.expect(app=initial,'no change to revision, status, declaration, note or amount');
  perform pg_temp.expect((select revision=owner_rev from public.changes where user_id=author)
    and (select revision=worker_rev from public.changes where user_id=worker)
    and (select count(*)=original_alerts from private.alert_events where recipient_id in (author,worker)),
    'no invalidation or notification for a rejected edit');
  perform pg_temp.expect((select bool_and(capacity='PRIVATE') from private.offers where user_id=worker)
    and exists(select from private.own_records(worker) r where r.kind='APPLICATION'
      and r.data->>'id'=aid::text and r.data->>'capacity'='PRIVATE'),'original declaration in the export');
  begin
    perform pg_temp.pick(author,aid,'{"capacity":"BUSINESS"}');
    raise exception 'owner substituted a different capacity';
  exception when raise_exception then if sqlerrm<>'CAPACITY_REQUIRED' then raise; end if; end;
  agreed:=pg_temp.pick(author,aid,'{"capacity":"PRIVATE"}');
  perform pg_temp.reject_change(worker,change,'STALE');
  perform pg_temp.expect(private.read_domain(author,'agreements.get',jsonb_build_object('id',agreed))->>'capacity'='PRIVATE',
    'agreed on the actual original declaration');

  job:=pg_temp.task(author);
  aid:=pg_temp.apply_for(worker,job,1,'{"capacity":"BUSINESS"}');
  details:=jsonb_build_object('id',aid);
  app:=private.read_domain(worker,'applications.get',details);
  perform pg_temp.reject_change(worker,details||jsonb_build_object('version',app->'version',
    'taskVersion',app->'taskVersion','capacity','PRIVATE','confirm',true),'STALE');
  perform pg_temp.expect(private.read_domain(worker,'applications.get',details)=app and app->>'capacity'='BUSINESS'
    and not (app?'capacities'),'business is equally final');
  agreed:=pg_temp.pick(author,aid,'{"capacity":"BUSINESS"}');
  perform pg_temp.expect(private.read_domain(author,'agreements.get',jsonb_build_object('id',agreed))->>'capacity'='BUSINESS',
    'a business declaration can differ from the profile without editing either');
end $$;
