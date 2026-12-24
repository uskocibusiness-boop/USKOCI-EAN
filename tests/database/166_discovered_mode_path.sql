-- Creating or revisiting a specialization must be independent of the order
-- in which one person declares the same offer for the two execution modes.
do $mode_path$
declare
  worker uuid:=pg_temp.person('Maja');
  author uuid:=pg_temp.person('Vera');
  dance uuid:=(select id from private.services where label='Časovi plesa');
  paint uuid:=(select id from private.services where label='Molerski radovi');
  anchor uuid; specialist uuid; sibling uuid; original uuid; fresh uuid; service_id_seen uuid;
  site jsonb; remote jsonb; plans jsonb; request jsonb; combo text; prior boolean;
  revision bigint;
begin
  anchor:=private.resolve_service(jsonb_build_object('parentId',dance,'label','Časovi latino plesa',
    'modes',array['ON_SITE'],'path','[{"kind":"SERVICE","label":"Časovi latino plesa"}]'::jsonb));
  sibling:=private.resolve_service(jsonb_build_object('parentId',anchor,'label','Časovi bačate',
    'modes',array['ON_SITE'],'path','[{"kind":"SERVICE","label":"Časovi bačate"}]'::jsonb));
  select version into revision from private.catalog_state where singleton;
  foreach prior in array array[false,true] loop
    foreach combo in array array['OR','O+R','R+O'] loop
      begin
        site:=jsonb_build_object('id',null,'parentId',anchor,'label','Časovi salse','capacity','PRIVATE',
          'modes',array['ON_SITE'],'proposedAt',revision,'path','[{"kind":"SERVICE","label":"Časovi salse"}]'::jsonb);
        if prior then
          original:=private.resolve_service(site);
          site:=(site-array['parentId','path','proposedAt'])||jsonb_build_object('id',original);
        end if;
        remote:=site||'{"modes":["REMOTE"]}';
        plans:=case combo
          when 'O+R' then jsonb_build_array(site,remote)
          when 'R+O' then jsonb_build_array(remote,site)
          else jsonb_build_array(site||'{"modes":["ON_SITE","REMOTE"]}') end;
        fresh:=gen_random_uuid();
        insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
          values(fresh,worker,'WORKER','RS','READY',1,jsonb_build_object('services',plans,
            'areas',array['Novi Sad'],'territoryIds',array['gn:3194360']));
        perform private.write_domain(worker,'work.accept',jsonb_build_object(
          'draftId',fresh,'version',1,'profileVersion',0,'confirmCapacity',true));
        select id into strict service_id_seen from private.services where label='Časovi salse';
        perform pg_temp.expect((not prior or original=service_id_seen)
          and (select count(*)=2 and bool_and(service_id=service_id_seen) and count(distinct mode)=2
            from private.offers where user_id=worker)
          and (select count(*)=2 and bool_and(modes='{ON_SITE,REMOTE}') from private.services
            where id in (anchor,service_id_seen))
          and (select modes='{ON_SITE}' from private.services where id=sibling),
          'one ID, both explicit modes, no sibling or broader subscription');
        request:=jsonb_build_object('id',service_id_seen,'label','Časovi salse','modes',array['REMOTE']);
        fresh:=pg_temp.task(author,1,jsonb_build_object('title','Privatan čas salse',
          'description','Potreban je jedan čas za dve osobe.','services',jsonb_build_array(site)));
        perform pg_temp.expect((select private.fits_job(worker,j) from private.jobs j where j.id=fresh)
          and private.resolve_service(request)=service_id_seen,'existing reference and matching');
        raise sqlstate 'UC166';
      exception when sqlstate 'UC166' then null;
      end;
      perform pg_temp.expect((select version=revision from private.catalog_state where singleton)
        and (select modes='{ON_SITE}' from private.services where id=anchor),'atomic rollback');
    end loop;
  end loop;

  -- A fixed ancestor lacking the mode cannot be bypassed by repeated creation.
  specialist:=private.resolve_service(jsonb_build_object('parentId',paint,'label','Uzorci boja',
    'modes',array['ON_SITE'],'path','[{"kind":"SERVICE","label":"Priprema površina"},
      {"kind":"SERVICE","label":"Uzorci boja"}]'::jsonb));
  select version into revision from private.catalog_state where singleton;
  begin
    perform private.resolve_service(jsonb_build_object('id',specialist,'label','Uzorci boja','modes',array['REMOTE']));
    raise exception 'unsupported mode through a fixed service';
  exception when invalid_parameter_value then if sqlerrm<>'SERVICE_MODE_CONFLICT' then raise; end if; end;
  perform pg_temp.expect((select version=revision from private.catalog_state where singleton)
    and (select modes='{ON_SITE}' from private.services where id=specialist),'fixed parent denies all changes');
end $mode_path$;
