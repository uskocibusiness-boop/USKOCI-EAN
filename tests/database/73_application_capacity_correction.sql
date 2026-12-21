-- A correction and a selection may arrive from different devices. Exercise
-- both orders with the versions those devices would actually have seen.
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
  receipt jsonb;
  app jsonb;
  owner_rev bigint;
  worker_rev bigint;
  original_alerts integer;
  agreed uuid;
begin
  perform pg_temp.expect(private.read_domain(worker,'applications.get',details)->'capacities'='["PRIVATE","BUSINESS"]'
    and not (initial?'capacities') and not (private.read_domain(worker,'applications.mine','{}')->0?'capacities'),
    'options only for own application details');
  perform pg_temp.reject_change(author,change,'UNAVAILABLE');
  perform pg_temp.reject_change(other_id,change,'UNAVAILABLE');
  perform pg_temp.reject_change(worker,change-'confirm','CONFIRM_REQUIRED');
  perform pg_temp.reject_change(worker,change||'{"taskVersion":0}','STALE');
  perform pg_temp.reject_change(worker,change||'{"capacity":null}','CAPACITY_REQUIRED');
  perform pg_temp.reject_change(worker,change||'{"amount":1}','INVALID_INPUT');
  insert into private.blocks(by_user,blocked_user) values(author,worker);
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details)?'capacities'),'blocked');
  perform pg_temp.reject_change(worker,change,'UNAVAILABLE');
  delete from private.blocks where by_user=author and blocked_user=worker;
  update private.markets set business_enabled=false where id='RS';
  perform pg_temp.expect(private.read_domain(worker,'applications.get',details)->'capacities'='["PRIVATE"]',
    'market policy applies to corrections');
  perform pg_temp.reject_change(worker,change,'CAPACITY_REQUIRED');
  update private.markets set business_enabled=true where id='RS';

  select revision into strict owner_rev from public.changes where user_id=author;
  select revision into strict worker_rev from public.changes where user_id=worker;
  select count(*) into original_alerts from private.alert_events where recipient_id in (author,worker);
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(sid,worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',worker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  receipt:=public.uskoci_commit('applications.capacity',change,rid);
  if public.uskoci_commit('applications.capacity',change,rid) is distinct from receipt then
    raise exception 'correction retry produced a different result';
  end if;
  reset role;
  app:=private.read_domain(author,'applications.get',details);
  perform pg_temp.expect(receipt->>'id'=aid::text and app->>'capacity'='BUSINESS'
    and (app->>'version')::int=(initial->>'version')::int+1 and receipt->'version'=app->'version'
    and (app-array['version','capacity','updatedAt'])=(initial-array['version','capacity','updatedAt']),
    'exactly one revision, unchanged queue time, price, task, note and parties');
  perform pg_temp.expect((select revision=owner_rev+1 and topic='tasks' and ref=job from public.changes where user_id=author)
    and (select revision=worker_rev+1 and topic='tasks' and ref=job from public.changes where user_id=worker)
    and (select count(*)=original_alerts from private.alert_events where recipient_id in (author,worker)),
    'single invalidation per side and no extra notification');
  perform pg_temp.expect((select bool_and(capacity='PRIVATE') from private.offers where user_id=worker)
    and exists(select from private.own_records(worker) r where r.kind='APPLICATION'
      and r.data->>'id'=aid::text and r.data->>'capacity'='BUSINESS'),'correction affects only this application');
  perform pg_temp.reject_change(worker,change,'STALE');
  begin
    perform pg_temp.pick(author,aid,jsonb_build_object('version',initial->'version','capacity','PRIVATE'));
    raise exception 'selection used the pre-correction revision';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  agreed:=pg_temp.pick(author,aid,'{"capacity":"BUSINESS"}');
  app:=private.read_domain(worker,'applications.get',details);
  perform pg_temp.expect(not (app?'capacities'),'selected declaration is final');
  perform pg_temp.reject_change(worker,change||'{"capacity":"PRIVATE"}','STALE');
  perform pg_temp.reject_change(worker,change||jsonb_build_object('capacity','PRIVATE',
    'version',app->'version','taskVersion',app->'taskVersion'),'CLOSED');
  perform pg_temp.expect(private.read_domain(author,'agreements.get',jsonb_build_object('id',agreed))->>'capacity'='BUSINESS',
    'a late correction cannot affect the agreement');
end $$;
