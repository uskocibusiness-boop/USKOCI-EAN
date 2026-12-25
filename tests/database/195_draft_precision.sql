-- Synthetic 00_fixture.sql, transaction rolled back by the runner.
-- These JSON numbers come from a projected inline and expanded camera.
-- Construct the input as JSONB, not as float8 output already shortened by the caller.
set local extra_float_digits = 0;
do $$
declare
  person uuid:=pg_temp.person('Mira');
  sid uuid:=gen_random_uuid();
  draft uuid; anchor uuid; rid uuid;
  offer jsonb:='{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}';
  coordinates jsonb:='[
    {"latitude":45.25999999999999,"longitude":19.819999999999993},
    {"latitude":45.26012345678911,"longitude":19.820123456789105}
  ]';
  geo jsonb; proof jsonb; points jsonb; body jsonb; receipt jsonb; doc jsonb;
  sent jsonb; stored jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  for n in 1..2 loop
    draft:=gen_random_uuid(); anchor:=gen_random_uuid(); rid:=gen_random_uuid();
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
      values(draft,person,'NEED','RS','ASK',4,
        jsonb_build_object('intent','REQUEST','services',jsonb_build_array(offer),'people',2,
          'locations',case when n=1 then '["Novi Sad"]'::jsonb else '["Novi Sad","Novi Sad"]'::jsonb end,
          'awaitingAddress',true,'mapNext',jsonb_build_object('turnId',anchor,'topic','details')),
        '["address"]');
    insert into private.turns(owner_id,request_id,draft_id,version,state,method,provider_reply,question,answer,
        map_lookup,location_shared)
      values(person,anchor,draft,3,'DONE','GEMINI',true,'Test','Test?',true,true);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    points:='[]'::jsonb;
    for i in 0..(n-1) loop
      geo:=(coordinates->i)||'{"market":"RS","placeId":"gn:3194360","territoryId":"rs:n:802883",
        "city":"Futog","area":"Stari Futog"}'::jsonb||jsonb_build_object('privateLabel','Test '||i);
      proof:=public.uskoci_geo_step(person,sid,'RESOLVE',geo);
      points:=points||jsonb_build_array((coordinates->i)||proof||jsonb_build_object('confirmed',true,
        'note',case when i=1 then 'Drugi ulaz' end));
    end loop;
    perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
    body:=jsonb_build_object('id',draft,'version',4,'points',points);
    receipt:=public.uskoci_commit('drafts.points',body,rid);
    doc:=public.uskoci_read('drafts.get',jsonb_build_object('id',draft));
    perform pg_temp.expect(doc->>'version'='5' and doc->>'stage'='ASK'
      and doc#>>'{facts,mapNext,turnId}'=anchor::text and jsonb_array_length(doc->'points')=n,
      'one complete route follows its original turn');
    for i in 0..(n-1) loop
      sent:=points->i; stored:=doc->'points'->i;
      if (stored->>'latitude')::float8 is distinct from (sent->>'latitude')::float8
        or (stored->>'longitude')::float8 is distinct from (sent->>'longitude')::float8 then
        raise exception 'DRAFT_COORDINATE_MISMATCH';
      end if;
      perform pg_temp.expect(jsonb_typeof(stored->'latitude')='number' and jsonb_typeof(stored->'longitude')='number'
        and stored->'confirmed'='true'::jsonb and stored->>'placeId'=sent->>'placeId'
        and stored->>'resolutionId'=sent->>'resolutionId' and stored->>'privateLabel'=('Test '||i)
        and (stored->>'note') is not distinct from (sent->>'note'),
        'saved coordinates keep the ordered proof, place, private label and note');
    end loop;
    perform pg_temp.expect(current_setting('extra_float_digits')='0' and receipt->>'version'='5'
      and public.uskoci_commit('drafts.points',body,rid)=receipt
      and (select d.points=doc->'points' from private.drafts d where d.id=draft),
      'caller settings and idempotent receipt survive the write');
  end loop;
  perform pg_temp.expect(exists(
      select from pg_proc p where p.oid='private.update_drafts(uuid,text,jsonb)'::regprocedure
        and not p.prosecdef and 'extra_float_digits=1'=any(p.proconfig) and 'search_path=""'=any(p.proconfig))
    and not has_function_privilege('anon','private.update_drafts(uuid,text,jsonb)','execute')
    and not has_function_privilege('authenticated','private.update_drafts(uuid,text,jsonb)','execute')
    and not has_function_privilege('service_role','private.update_drafts(uuid,text,jsonb)','execute'),
    'private writer keeps its restricted search path and original access');
end $$;
