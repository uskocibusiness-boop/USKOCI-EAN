-- Catalogue identity is independent of the names of protocols, apps or
-- objects. Exercise actual writes through both user roles and the trigger.
do $$
declare
  worker uuid:=pg_temp.person('Jana');
  author_id uuid:=pg_temp.person('Milan');
  root_id uuid:=(select id from private.services where kind='ROOT');
  name text; fresh uuid; sid uuid; plan jsonb; body jsonb; rev bigint; result jsonb;
begin
  foreach name in array array[
    'Obuka za HTTP protokol','Implementacija HTTPS protokola','Kurs izrade www stranica',
    'Servis putem WhatsApp','Dostava iz drogerije','Обука за рад на телефону','Snimanje 360 stepeni',
    'Kontrola po ISO 9001','3D štampa','Kontakt sa klijentima','Administracija poslovne pošte',repeat('A',84)
  ] loop
    perform pg_temp.expect(private.valid_service_label(name),'plain catalogue name');
  end loop;

  -- The same proposed name goes through the insert trigger in each role.
  -- Roll back the first write to avoid resolving it as an existing alias.
  foreach name in array array['Obuka za HTTP protokol','Obuka za WhatsApp'] loop
    select version into rev from private.catalog_state where singleton;
    plan:=jsonb_build_object('parentId',root_id,'label',name,'modes',jsonb_build_array('REMOTE'),
      'proposedAt',rev,'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',name)));
    begin
      fresh:=gen_random_uuid();
      insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
        values(fresh,worker,'WORKER','RS','READY',1,jsonb_build_object('intent','OFFER',
          'services',jsonb_build_array(plan||'{"capacity":"PRIVATE"}'::jsonb)));
      perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',fresh,'version',1,'profileVersion',0));
      perform pg_temp.expect(exists(select from private.services s join private.offers o on s.id=o.service_id
        where s.parent_id=root_id and s.label=name and o.user_id=worker and o.mode='REMOTE'),'worker published the offer');
      raise exception 'undo_worker';
    exception when raise_exception then if sqlerrm<>'undo_worker' then raise; end if; end;

    fresh:=gen_random_uuid();
    body:='{"intent":"REQUEST","title":"Časovi na daljinu","description":"Želim da naučim osnove.",
      "people":1,"priceMode":"OFFERS","schedule":{"kind":"FLEXIBLE"}}';
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
      values(fresh,author_id,'NEED','RS','READY',1,body||jsonb_build_object('services',jsonb_build_array(plan)));
    result:=private.write_domain(author_id,'tasks.publish',jsonb_build_object('draftId',fresh,'version',1));
    select id into strict sid from private.services where label=name and parent_id=root_id;
    perform pg_temp.expect(private.resolve_service(plan)=sid
      and exists(select from private.jobs where id=(result->>'id')::uuid and service_id=sid),
      'one new identity for the requested service');
  end loop;

  select version into rev from private.catalog_state where singleton;
  foreach name in array array[
    'Telefon 00 00 00 00','Telefon 00000000','Telefon demo@example.invalid','//demo',
    'https://primer.invalid','Dve  reči',U&'Zero\200b\200dwidth',E'Primer\tteksta',E'Primer\nteksta',
    '12345','ŠĐ',repeat('A',85),'Pranje 12-34/56',' Slovo','Naziv ','-Naziv','Naziv-'
  ] loop
    perform pg_temp.expect(not private.valid_service_label(name),'malformed label');
    begin
      update private.services set label=name where id=sid;
      raise exception 'invalid direct rename succeeded';
    exception when invalid_parameter_value then if sqlerrm<>'INVALID_SERVICE_NAME' then raise; end if; end;
  end loop;
  perform pg_temp.expect((select version=rev from private.catalog_state where singleton),'invalid labels cannot change the catalogue');
end $$;
