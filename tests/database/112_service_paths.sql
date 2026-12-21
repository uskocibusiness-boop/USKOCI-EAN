-- Exercise both an open draft from the old tree and new, previously
-- unknown services at its highest level. No real catalogue data survives.
do $$
declare
  root_id uuid;
  parent uuid;
  child uuid;
  next_id uuid;
  rev bigint;
  plan jsonb;
  earlier jsonb;
  known uuid;
begin
  select id into strict root_id from private.services where kind='ROOT';
  select version into rev from private.catalog_state where singleton;
  select id into strict known from private.services where label='Molerski radovi';
  earlier:=jsonb_build_object('parentId',root_id,'label','Molerski radovi',
    'proposedAt',rev-1,'modes',array['ON_SITE'],'path','[
      {"kind":"GROUP","label":"Dom, gradnja i popravke"},
      {"kind":"GROUP","label":"Završni građevinski radovi"},
      {"kind":"SERVICE","label":"Molerski radovi"}]'::jsonb);
  perform pg_temp.expect(not private.unresolved_service(earlier,rev)
    and private.resolve_service(earlier)=known,
    'existing path from an earlier draft keeps the original service without duplication');
  perform pg_temp.expect((select version=rev from private.catalog_state where singleton),
    'looking up the old service does not modify the catalogue');
  plan:=jsonb_build_object('parentId',root_id,'label','Hidroakustička merenja',
    'modes',array['ON_SITE'],'proposedAt',rev,
    'path','[{"kind":"SERVICE","label":"Hidroakustička merenja"}]'::jsonb);
  begin
    perform private.resolve_service(jsonb_set(plan,'{path,0,kind}','"GROUP"'));
    raise exception 'A grouping placeholder cannot be used as the final service';
  exception when invalid_parameter_value then
    if sqlerrm<>'INVALID_SERVICE_PATH' then raise; end if;
  end;
  parent:=private.resolve_service(plan);
  perform pg_temp.expect((select kind='SERVICE' and parent_id=root_id from private.services where id=parent)
    and not exists(select from private.service_reach where offered=root_id)
    and (select count(*)=1 from private.service_reach where requested=parent),
    'new top-level service is assignable on its own without creating a root subscription');
  next_id:=private.resolve_service(plan);
  perform pg_temp.expect(next_id=parent and not private.unresolved_service(plan,rev+1),
    'a later identical proposal resolves to the saved ID');
  plan:=jsonb_build_object('parentId',parent,'label','Podvodno merenje buke','modes',array['ON_SITE'],
    'path','[{"kind":"SERVICE","label":"Podvodno merenje buke"}]'::jsonb);
  child:=private.resolve_service(plan);
  perform pg_temp.expect((select count(*)=2 and bool_and(offered in (child,parent))
    from private.service_reach where requested=child)
    and not exists(select from private.service_reach where offered=child and requested=parent),
    'a new child is covered immediately and inheritance never reverses');
  perform pg_temp.expect((select count(*)=2 and bool_and(not exchange) from private.services
    where label in ('Čišćenje i održavanje','Nameštaj i montaža')),
    'a mixed activity does not require moving an object for every new service');
  select id into strict parent from private.services where label='Čišćenje i održavanje';
  child:=private.resolve_service(jsonb_build_object('parentId',parent,'label','Čišćenje vidikovaca',
    'modes',array['ON_SITE'],'path','[{"kind":"SERVICE","label":"Čišćenje vidikovaca"}]'::jsonb));
  perform pg_temp.expect((select not exchange and parent_id=parent from private.services where id=child),
    'a new on-site task does not inherit workshop delivery from its siblings');
end $$;
