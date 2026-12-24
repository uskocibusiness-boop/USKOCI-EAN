-- Existing on-site providers never subscribe to orders for local pickup.
do $made_to_order$
declare
  seller uuid:=pg_temp.person('Radionica');
  elsewhere uuid:=pg_temp.person('Druga radionica');
  visiting uuid:=pg_temp.person('Dolazak');
  customer uuid:=pg_temp.person('Autor');
  service uuid:='a1300000-0000-4000-8000-000000000285';
  plan jsonb:=jsonb_build_object('id',service,'label','Priprema torti i kolača','modes',array['REMOTE']);
  nearby jsonb:='{"required":true,"localExchange":{"city":"Novi Sad","countryCode":"RS"}}';
  provider uuid; current_offer jsonb; fresh uuid; pickup uuid; visit uuid;
begin
  perform pg_temp.expect((select exchange and modes='{ON_SITE}' from private.services where id=service)
    and (select not exchange from private.services where id='a1300000-0000-4000-8000-000000000287'),
    'only the preparation service gains the pickup option');
  begin
    perform private.resolve_service(plan);
    raise exception 'remote without explicit pickup or shipment';
  exception when invalid_parameter_value then if sqlerrm<>'HANDOFF_REQUIRED' then raise; end if; end;
  foreach provider in array array[visiting,seller,elsewhere] loop
    current_offer:=plan||'{"capacity":"BUSINESS"}'::jsonb||case when provider=visiting
      then '{"modes":["ON_SITE"]}'::jsonb
      else jsonb_build_object('handoff',case when provider=seller then nearby else
        '{"required":true,"localExchange":{"city":"Beograd","countryCode":"RS"}}'::jsonb end) end;
    fresh:=gen_random_uuid();
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
      values(fresh,provider,'WORKER','RS','READY',1,
        jsonb_build_object('services',jsonb_build_array(current_offer))||
        case when provider=visiting then '{"areas":["Novi Sad"],"territoryIds":["gn:3194360"]}'::jsonb
          else '{}'::jsonb end);
    perform private.write_domain(provider,'work.accept',
      jsonb_build_object('draftId',fresh,'version',1,'profileVersion',0,'confirmCapacity',true));
  end loop;
  perform pg_temp.expect((select exchange and modes='{ON_SITE,REMOTE}' from private.services where id=service)
    and (select count(*)=1 and bool_and(mode='ON_SITE') from private.offers where user_id=visiting),
    'provider selection remains independent of catalogue modes');
  fresh:=gen_random_uuid();
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(fresh,customer,'NEED','RS','READY',1,
      '{"title":"Priprema torte po porudžbini","description":"Želim tortu za deset osoba.",
        "people":1,"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS"}'::jsonb||
      jsonb_build_object('services',jsonb_build_array(plan||jsonb_build_object('handoff',nearby))));
  pickup:=(private.write_domain(customer,'tasks.publish',jsonb_build_object('draftId',fresh,'version',1))->>'id')::uuid;
  visit:=pg_temp.task(customer,1,jsonb_build_object('title','Priprema torte na proslavi',
    'description','Potrebna priprema torte na lokaciji.',
    'services',jsonb_build_array(plan||'{"modes":["ON_SITE"]}'::jsonb)));
  perform pg_temp.expect((select service_id=service and mode='REMOTE' and handoff=nearby and public_point is null
    from private.jobs where id=pickup),'the city of pickup does not become a visit or a public pin');
  perform private.dispatch_matches(20);
  foreach provider in array array[visiting,seller,elsewhere] loop
    perform pg_temp.expect((select private.fits_job(provider,j)=(provider=seller) from private.jobs j where j.id=pickup)
      and (select private.fits_job(provider,j)=(provider=visiting) from private.jobs j where j.id=visit)
      and (private.discover(provider,jsonb_build_object('ids',array[pickup,visit],'mode','ALL','forMe',true))->>'total')::int
        =case when provider=elsewhere then 0 else 1 end,'workshop, wrong city and on-site have separate matches');
  end loop;
  perform pg_temp.expect((select count(*)=2 and bool_and(case data->>'taskId'
    when pickup::text then recipient_id=seller else recipient_id=visiting end)
    from private.alert_events where kind='TASK_MATCH' and data->>'taskId' in (pickup::text,visit::text)),
    'no notifications for the wrong mode or city');
end $made_to_order$;
