-- Run with 00_fixture.sql inside the rollback-only contract transaction.
-- No provider, API secret or real account is involved.
create function pg_temp.catalog_node(key_id uuid) returns jsonb language sql stable as $$
  select item from jsonb_array_elements(private.interview_catalog()->'nodes') item
  where item->>'id'=$1::text
$$;
create function pg_temp.catalog_version(expected bigint) returns boolean language sql stable as $$
  select c.version=$1 and (c.snapshot->>'version')::bigint=$1
    and jsonb_array_length(c.snapshot->'nodes')=(select count(*) from private.services)
  from private.catalog_state c where c.singleton
$$;

do $$
declare
  version_now bigint:=(select version from private.catalog_state where singleton);
  parent uuid:='a1300000-0000-4000-8000-000000000003';
  plan jsonb:=jsonb_build_object('label','Obnova reljefnih svodova','modes',array['ON_SITE'],'parentId',parent,
    'path','[{"kind":"SERVICE","label":"Obnova reljefnih svodova"}]'::jsonb);
  svc uuid;
  batch uuid[];
  latest jsonb;
  actor uuid:=pg_temp.person('Jana','RS');
  sid uuid:=gen_random_uuid();
  packet jsonb;
  receipt jsonb;
  flow text;
begin
  perform pg_temp.expect(not exists(
      select from pg_trigger where tgfoid='private.sync_interview_catalog()'::regprocedure and (tgtype & 1)=1)
    and not has_function_privilege('authenticated','private.refresh_interview_catalog()','EXECUTE')
    and not has_function_privilege('anon','private.sync_interview_catalog()','EXECUTE'),
    'catalog maintenance runs per statement and is private');
  perform private.refresh_interview_catalog();
  perform pg_temp.expect(pg_temp.catalog_version(version_now),'refreshing identical nodes does not bump a version');

  svc:=private.resolve_service(plan);
  version_now:=version_now+1;
  perform pg_temp.expect(pg_temp.catalog_version(version_now) and pg_temp.catalog_node(svc)=jsonb_build_object(
    'id',svc,'parentId',parent,'kind','SERVICE','label',plan->>'label','modes',array['ON_SITE'],
    'aliases','[]'::jsonb,'discovered',true,'exchange',false),
    'the resolver, canonical insert and explicit refresh produce one complete version');
  perform pg_temp.expect(private.resolve_service(plan)=svc and pg_temp.catalog_version(version_now),
    'the same accepted branch remains idempotent');

  with inserted as (
    insert into private.services(parent_id,kind,label,modes,source)
      select parent,'SERVICE','Probni završni rad '||i,array['ON_SITE'],'SYSTEM' from generate_series(1,40) i
      returning id
  ) select array_agg(id order by id) into batch from inserted;
  version_now:=version_now+1;
  insert into private.service_names(name,service_id,canonical)
    select label,id,true from private.services where id=any(batch);
  perform pg_temp.expect(pg_temp.catalog_version(version_now) and cardinality(batch)=40
    and pg_temp.catalog_node(batch[1])->>'discovered'='false',
    'a whole insert batch and its canonical names cost one version');

  update private.services set label='Popravka reljefnih svodova' where id=svc;
  version_now:=version_now+1;
  update private.service_names set name='Popravka reljefnih svodova' where service_id=svc and canonical;
  perform pg_temp.expect(pg_temp.catalog_version(version_now)
      and pg_temp.catalog_node(svc)->>'label'='Popravka reljefnih svodova'
      and pg_temp.catalog_node(svc)->'aliases'='[]'::jsonb,
    'a rename is visible immediately without duplicating the canonical name as an alias');

  update private.services set modes='{ON_SITE,REMOTE}',exchange=true where id=any(batch);
  version_now:=version_now+1;
  update private.services set modes=modes where id=any(batch);
  perform pg_temp.expect(pg_temp.catalog_version(version_now)
      and pg_temp.catalog_node(batch[1])->'modes'='["ON_SITE","REMOTE"]'::jsonb
      and pg_temp.catalog_node(batch[40])->>'exchange'='true',
    'a batch mode change refreshes once and a no-op does not invalidate the cache');

  insert into private.service_names(name,service_id)
    values ('Uređenje reljefnih svodova',svc),('Dekoracija svodova',svc);
  version_now:=version_now+1;
  perform pg_temp.expect(pg_temp.catalog_version(version_now)
    and pg_temp.catalog_node(svc)->'aliases'='["Dekoracija svodova","Uređenje reljefnih svodova"]'::jsonb,
    'new aliases are visible in deterministic order');
  update private.service_names set name='Dekoracija lukova',service_id=batch[1] where name='Dekoracija svodova';
  version_now:=version_now+1;
  perform pg_temp.expect(pg_temp.catalog_version(version_now)
    and pg_temp.catalog_node(svc)->'aliases'='["Uređenje reljefnih svodova"]'::jsonb
    and pg_temp.catalog_node(batch[1])->'aliases'='["Dekoracija lukova"]'::jsonb,
    'renaming and moving an alias updates both nodes');
  delete from private.service_names where service_id=batch[1] and not canonical;
  version_now:=version_now+1;
  perform private.refresh_interview_catalog();
  perform pg_temp.expect(pg_temp.catalog_version(version_now)
    and pg_temp.catalog_node(batch[1])->'aliases'='[]'::jsonb,'removed aliases stay removed on explicit refresh');

  latest:=private.interview_catalog();
  begin
    delete from private.service_names where service_id=svc and not canonical;
    perform pg_temp.expect(pg_temp.catalog_version(version_now+1),'changes are visible inside the subtransaction');
    raise exception using errcode='P9901',message='rollback snapshot test';
  exception when sqlstate 'P9901' then null;
  end;
  perform pg_temp.expect(private.interview_catalog()=latest and pg_temp.catalog_version(version_now),
    'a rollback restores both the previous image and its cache version');

  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  foreach flow in array array['NEED','WORKER'] loop
    packet:=jsonb_build_object('draftId',gen_random_uuid(),'requestId',gen_random_uuid(),'version',0,
      'role',flow,'text','Popravka svodova','catalogVersion',version_now-1);
    receipt:=public.uskoci_interview_step(actor,sid,'begin',packet);
    perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->'catalog'=latest,
      flow||' receives the entire current image on stale cache');
    perform public.uskoci_interview_step(actor,sid,'fail',packet);
    packet:=packet||jsonb_build_object('draftId',gen_random_uuid(),'requestId',gen_random_uuid(),'catalogVersion',version_now);
    receipt:=public.uskoci_interview_step(actor,sid,'begin',packet);
    perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->'catalog'='null'::jsonb,
      flow||' does not retransmit an unchanged image');
    perform public.uskoci_interview_step(actor,sid,'fail',packet);
  end loop;

  delete from private.service_names where service_id=any(batch);
  delete from private.services where id=any(batch);
  perform pg_temp.expect(pg_temp.catalog_version(version_now+1) and pg_temp.catalog_node(batch[1]) is null
      and not exists(select from private.model_usage where user_id=actor),
    'removed nodes disappear together and reading the snapshot incurs no model usage');
end $$;
