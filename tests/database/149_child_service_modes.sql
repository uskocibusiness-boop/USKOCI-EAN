-- Only the chosen offer is recorded. A catalogue mode does not give
-- providers any extra territory, mode, service or delivery authority.
do $$
declare
  worker uuid:=pg_temp.person('Milena');
  author_id uuid:=pg_temp.person('Ognjen');
  dance uuid:=(select id from private.services where label='Časovi plesa');
  restricted uuid:=(select id from private.services where label='Molerski radovi');
  workshop uuid:=(select id from private.services where label='Servis bicikala');
  parent_id_before uuid; service_key uuid; fresh uuid; task_id uuid;
  pending jsonb; parent_row jsonb; request jsonb; rows jsonb; result jsonb;
  revision bigint; scenario text;
begin
  parent_id_before:=private.resolve_service(jsonb_build_object('parentId',dance,
    'label','Časovi latino plesa','modes',jsonb_build_array('ON_SITE'),
    'path','[{"kind":"SERVICE","label":"Časovi latino plesa"}]'::jsonb));
  select version into revision from private.catalog_state where singleton;
  parent_row:=jsonb_build_object('id',parent_id_before,'label','Časovi latino plesa',
    'modes',jsonb_build_array('REMOTE'),'capacity','PRIVATE');
  pending:=jsonb_build_object('parentId',parent_id_before,'label','Časovi salse','proposedAt',revision,
    'modes',jsonb_build_array('REMOTE'),'capacity','PRIVATE',
    'path','[{"kind":"SERVICE","label":"Časovi salse"}]'::jsonb);
  foreach scenario in array array['child','first','last','task'] loop
    begin
      rows:=case scenario when 'first' then jsonb_build_array(pending,parent_row)
        when 'last' then jsonb_build_array(parent_row,pending) else jsonb_build_array(pending) end;
      fresh:=gen_random_uuid();
      if scenario='task' then
        request:='{"title":"Ples na daljinu","description":"Želim da naučim osnovne korake.",
          "people":1,"priceMode":"OFFERS","schedule":{"kind":"FLEXIBLE"}}';
        insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
          values(fresh,author_id,'NEED','RS','READY',1,request||jsonb_build_object('services',jsonb_build_array(pending-'capacity')));
        result:=private.write_domain(author_id,'tasks.publish',jsonb_build_object('draftId',fresh,'version',1));
        task_id:=(result->>'id')::uuid;
        perform pg_temp.expect((select mode='REMOTE' from private.jobs where id=task_id),'a single remote task');
      else
        insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
          values(fresh,worker,'WORKER','RS','READY',1,jsonb_build_object('services',rows));
        perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',fresh,'version',1,'profileVersion',0));
        perform pg_temp.expect((select count(*)=jsonb_array_length(rows) and bool_and(mode='REMOTE')
          from private.offers where user_id=worker),'only explicitly offered rows and modes '||scenario);
      end if;
      select id into strict service_key from private.services where label='Časovi salse';
      perform pg_temp.expect((select parent_id=parent_id_before and modes='{REMOTE}' from private.services where id=service_key)
        and private.resolve_service(pending)=service_key
        and private.service_matches(service_key,parent_id_before,'REMOTE')
        and private.service_matches(service_key,dance,'REMOTE')
        and not private.service_matches(service_key,parent_id_before,'ON_SITE')
        and not private.service_matches(parent_id_before,service_key,'REMOTE'),
        'one identity under the chosen parent, direction and mode '||scenario);
      if scenario='child' then
        perform pg_temp.expect(not exists(select from private.offers where user_id=worker and service_id=parent_id_before),
          'a narrower profile never opts in to the whole branch');
      end if;
      raise sqlstate 'UC149';
    exception when sqlstate 'UC149' then null;
    end;
    perform pg_temp.expect((select modes='{ON_SITE}' from private.services where id=parent_id_before)
      and (select version=revision from private.catalog_state where singleton),'isolated, rollback-safe scenario');
  end loop;
  -- Failure after a valid first step rolls back that step and any metadata.
  begin
    perform private.resolve_service(pending||'{"label":"Molerski radovi","path":[
      {"kind":"SERVICE","label":"Časovi salse"},{"kind":"SERVICE","label":"Molerski radovi"}]}');
    raise exception 'wrong branch accepted';
  exception when invalid_parameter_value then if sqlerrm<>'SERVICE_BRANCH_CONFLICT' then raise; end if; end;
  perform pg_temp.expect((select modes='{ON_SITE}' from private.services where id=parent_id_before)
    and not exists(select from private.services where label='Časovi salse')
    and (select version=revision from private.catalog_state where singleton),'atomic failure');
  service_key:=private.resolve_service(jsonb_build_object('parentId',restricted,'label','Popravka zidne boje',
    'modes',jsonb_build_array('ON_SITE'),'path','[{"kind":"SERVICE","label":"Popravka zidne boje"}]'::jsonb));
  foreach fresh in array array[restricted,service_key] loop
    begin
      perform private.resolve_service(pending||jsonb_build_object('parentId',fresh));
      raise exception 'forbidden mode accepted';
    exception when invalid_parameter_value then if sqlerrm<>'INVALID_BRANCH_MODES' then raise; end if; end;
  end loop;
  pending:=jsonb_build_object('parentId',workshop,'label','Popravka kočnica bicikla',
    'modes',jsonb_build_array('REMOTE'),'path','[{"kind":"SERVICE","label":"Popravka kočnica bicikla"}]'::jsonb);
  begin
    perform private.resolve_service(pending);
    raise exception 'workshop child without a handoff';
  exception when invalid_parameter_value then if sqlerrm not in ('HANDOFF_REQUIRED','INVALID_BRANCH_MODES') then raise; end if; end;
  service_key:=private.resolve_service(pending||'{"handoff":{"required":true,"shippingCountries":["RS"]}}');
  perform pg_temp.expect((select exchange from private.services where id=service_key),'a workshop child still requires handoff');
end $$;
