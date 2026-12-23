-- A phone can be the object of work. It cannot be a contact channel
-- in the shared service catalogue. Exercise the actual insertion as well.
do $$
declare
  parent uuid:=(select id from private.services where label='Servis mobilnih telefona');
  item uuid; service_name text; plan jsonb; revision bigint;
begin
  foreach service_name in array array[
    'Prebacivanje podataka na telefon','Podešavanje aplikacije za telefon',
    'Postavljanje zaštitnog stakla na telefon','Пренос слика на телефон',
    'Obuka za pametne telefone'
  ] loop
    perform pg_temp.expect(private.valid_service_label(service_name),'admit a device as the object of work');
    plan:=jsonb_build_object('parentId',parent,'label',service_name,'modes',jsonb_build_array('ON_SITE'),
      'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',service_name)));
    item:=private.resolve_service(plan);
    perform pg_temp.expect((select label=service_name and parent_id=parent from private.services where id=item)
      and private.resolve_service(plan)=item,'insert once at the specified parent');
  end loop;
  select version into revision from private.catalog_state where singleton;
  foreach service_name in array array[
    'Telefon 00 00 00 00','Телефон нула шест нула два три четири пет шест',
    'Dajte mi telefon','Broj telefona','Moj broj telefona','Telefon 00000000',
    'Kontakt putem telefona','Telefon demo@example.invalid','Servis putem WhatsApp'
  ] loop
    perform pg_temp.expect(not private.valid_service_label(service_name),'block direct or disguised contact');
    begin
      perform private.resolve_service(jsonb_build_object('parentId',parent,'label',service_name,'modes',jsonb_build_array('ON_SITE'),
        'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label',service_name))));
      raise exception 'contact in service name';
    exception when invalid_parameter_value then if sqlerrm<>'INVALID_SERVICE_NAME' then raise; end if; end;
  end loop;
  perform pg_temp.expect((select version=revision from private.catalog_state where singleton),'no unsafe service was stored');
end $$;
