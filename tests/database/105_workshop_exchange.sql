-- A customer can bring a portable item to a local workshop, or arrange
-- shipping. Neither option should subscribe every workshop to every city.
do $workshop$
declare
  author uuid:=pg_temp.person('Vera');
  near_worker uuid:=pg_temp.person('Minja');
  far_worker uuid:=pg_temp.person('Sofija');
  parcel_worker uuid:=pg_temp.person('Vuk');
  provider uuid; draft uuid; job_id_value uuid; service_id_value uuid;
  base_id uuid:='a1300000-0000-4000-8000-000000000313';
  base jsonb:=jsonb_build_object('id',base_id,'label','Servis bicikala','modes',jsonb_build_array('REMOTE'));
  local_option jsonb:='{"required":true,"localExchange":{"countryCode":"RS","city":"Novi Sad"}}';
  far_option jsonb:='{"required":true,"localExchange":{"countryCode":"RS","city":"Beograd"}}';
  parcel_option jsonb:='{"required":true,"shippingCountries":["RS"]}';
  plan jsonb; work_facts jsonb; requested jsonb; result_id uuid;
begin
  perform pg_temp.expect((select exchange and modes='{ON_SITE}' from private.services where id=base_id)
    and not (select exchange from private.services where id='a1300000-0000-4000-8000-000000000005'),
    'eligible object service preserves mode, building work unchanged');
  begin
    perform private.resolve_service(base);
    raise exception 'accepted digital-only execution of a physical service';
  exception when invalid_parameter_value then if sqlerrm<>'HANDOFF_REQUIRED' then raise; end if; end;
  foreach provider in array array[near_worker,far_worker,parcel_worker] loop
    draft:=gen_random_uuid();
    plan:=base||jsonb_build_object('capacity','PRIVATE','handoff',
      case provider when near_worker then local_option when far_worker then far_option else parcel_option end);
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
      values(draft,provider,'WORKER','RS','READY',1,jsonb_build_object('services',jsonb_build_array(plan)));
    perform private.write_domain(provider,'work.accept',
      jsonb_build_object('draftId',draft,'version',1,'profileVersion',0));
  end loop;
  perform pg_temp.expect((select exchange and modes='{ON_SITE,REMOTE}' from private.services where id=base_id)
    and (select count(*)=3 from private.offers where service_id=base_id and mode='REMOTE'),
    'one ID for workshops, explicit options preserved');
  work_facts:='{"title":"Podešavanje kočnica bicikla","description":"Treba podesiti obe kočnice na biciklu.",
    "people":1,"priceMode":"OFFERS","schedule":{"kind":"FLEXIBLE"}}';
  plan:=jsonb_build_object('parentId',base_id,'label','Podešavanje kočnica bicikla',
    'proposedAt',(select version from private.catalog_state where singleton),
    'path','[{"kind":"SERVICE","label":"Podešavanje kočnica bicikla"}]'::jsonb,'modes',jsonb_build_array('REMOTE'));
  foreach requested in array array[
      '{"required":true,"localExchange":{"countryCode":"RS","city":"Нови Сад"}}'::jsonb,parcel_option] loop
    draft:=gen_random_uuid();
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
      values(draft,author,'NEED','RS','READY',1,work_facts||jsonb_build_object(
        'services',jsonb_build_array(plan||jsonb_build_object('handoff',requested))));
    job_id_value:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',1))->>'id')::uuid;
    select j.service_id into strict result_id from private.jobs j where j.id=job_id_value and j.mode='REMOTE'
      and j.public_point is null and j.handoff=requested;
    perform pg_temp.expect((service_id_value is null or result_id=service_id_value)
      and exists(select from private.services where id=result_id and parent_id=base_id and exchange)
      and not exists(select from private.job_points where job_id=job_id_value),
      'new subtype, same ID on reuse, without inventing a work address');
    service_id_value:=result_id;
    perform private.dispatch_matches(100);
    perform pg_temp.expect((select count(*)=1 and bool_and(e.recipient_id=
        case requested when parcel_option then parcel_worker else near_worker end)
      from private.alert_events e where e.kind='TASK_MATCH' and e.data->>'taskId'=job_id_value::text),
      'parent offer receives a task for a future child only when city or shipping matches');
    perform pg_temp.expect(not exists(select from private.publication_matches where job_id=job_id_value
      and user_id=far_worker),'wrong workshop omitted before dispatch');
  end loop;
end $workshop$;
