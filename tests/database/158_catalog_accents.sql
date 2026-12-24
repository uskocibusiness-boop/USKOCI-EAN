-- One identity across accented labels, aliases, both roles and search.
do $$
declare
  worker uuid:=pg_temp.person('Jana');
  owner_id uuid:=pg_temp.person('Petar');
  parent uuid:=(select id from private.services where label='Časovi gitare');
  new_id uuid:=gen_random_uuid();
  sid uuid; plan jsonb; offer jsonb; example text; rev bigint; result jsonb;
begin
  foreach example in array array['Časovi bulerías','Unos Würth','Žice Hörmann','São Paulo','ESPAÑOL',
    'Kurs za děti','Kurs café crème','Sviranje Crêpes','Düğün','Montaža Lancôme'] loop
    perform pg_temp.expect(private.valid_service_label(example) and private.valid_service_label(normalize(example,NFD))
      and private.catalog_key(example)=private.catalog_key(normalize(example,NFD)),'same decomposed spelling');
  end loop;
  foreach example in array array['Obuka za C#','Obuka za C++','Obuka za .NET','Sviranje ß','Tromsø','Kurs Łódź',
    U&'O\0301\0301buka',U&'O\200Bbuka','Obúka 123456','Obúka https://test.invalid'] loop
    perform pg_temp.expect(not private.valid_service_label(example),'unsupported symbol or format');
  end loop;
  perform pg_temp.expect(private.resolve_service(jsonb_build_object('label','Guítar léssons','id',parent,
    'modes',jsonb_build_array('REMOTE')))=parent,'existing alias keeps its ID');

  select version into rev from private.catalog_state where singleton;
  plan:=jsonb_build_object('parentId',parent,'label','Časovi bulerías','modes',jsonb_build_array('REMOTE'),
    'proposedAt',rev,'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label','Časovi bulerías')));
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(new_id,owner_id,'NEED','RS','READY',1,'{"intent":"REQUEST","title":"Časovi na daljinu",
      "description":"Želim da naučim osnove.","people":1,"priceMode":"OFFERS","schedule":{"kind":"FLEXIBLE"}}'::jsonb
      ||jsonb_build_object('services',jsonb_build_array(plan)));
  result:=private.write_domain(owner_id,'tasks.publish',jsonb_build_object('draftId',new_id,'version',1));
  select service_id into strict sid from private.jobs where id=(result->>'id')::uuid;
  perform pg_temp.expect(exists(select from private.services where id=sid and parent_id=parent and label='Časovi bulerías'),
    'exact display spelling');
  offer:=replace(plan::text,'bulerías','bulerias')::jsonb||'{"capacity":"PRIVATE"}'::jsonb;
  perform pg_temp.expect(not private.unresolved_service(offer,rev+1) and private.resolve_service(offer)=sid,
    'a later draft without accents resolves to the existing node');
  new_id:=gen_random_uuid();
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(new_id,worker,'WORKER','RS','READY',1,jsonb_build_object('intent','OFFER','services',jsonb_build_array(offer)));
  perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',new_id,'version',1,'profileVersion',0));
  perform pg_temp.expect(exists(select from private.offers where user_id=worker and service_id=sid),'same service in offer');
  foreach example in array array['bulerías','bulerias',normalize('bulerías',NFD)] loop
    perform pg_temp.expect((private.discover(worker,jsonb_build_object('query',example,'mode','REMOTE','forMe',true))
      ->>'total')::integer=1,'a search matches even when the title and description omit the service');
  end loop;

  begin
    insert into private.service_names(name,service_id) values('Časovi bulerias',parent);
    raise exception 'conflicting alias allowed';
  exception when unique_violation then null; end;
  perform pg_temp.expect((select service_id=sid from private.service_names where name_key='casovi bulerias'),
    'the original canonical ID survives a conflicting alias');
end $$;
