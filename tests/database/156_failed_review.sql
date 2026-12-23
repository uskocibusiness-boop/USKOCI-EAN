-- A failed conversation turn does not change draft.version or revoke the
-- old proposal. No device should commit that revision by accident.
do $$
declare
  a uuid; d uuid; failed uuid; old uuid; role_name text; scenario text; op text;
  f jsonb; body jsonb; first_state text;
begin
  foreach role_name in array array['NEED','WORKER'] loop
    foreach scenario in array array['failed','timeout','later'] loop
      a:=pg_temp.person('Mina'); d:=gen_random_uuid(); old:=gen_random_uuid(); failed:=gen_random_uuid();
      op:=case when role_name='NEED' then 'tasks.publish' else 'work.accept' end;
      body:=jsonb_build_object('draftId',d,'version',2);
      if role_name='NEED' then
        f:='{"services":[{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika","modes":["REMOTE"]}],
          "title":"Časovi engleskog jezika","description":"Potreban mi je razgovor na engleskom jeziku.",
          "people":1,"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS"}';
      else
        f:='{"services":[{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika",
          "modes":["REMOTE"],"capacity":"PRIVATE"}]}';
        body:=body||'{"profileVersion":0,"confirmCapacity":true}'::jsonb;
      end if;
      insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
        values(d,a,role_name,'RS','READY',2,f);
      first_state:=case when scenario='timeout' then 'SENT' else 'FAILED' end;
      insert into private.turns(owner_id,request_id,draft_id,version,state,question,started_at)
        values(a,old,d,2,'FAILED','Prva izmena',now()-interval '100 seconds'),
          (a,failed,d,2,first_state,'Druga izmena',now()-interval '95 seconds');
      if scenario='later' then
        insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply,finished_at)
          values(a,gen_random_uuid(),d,2,'DONE','Nastavimo','Može.','GEMINI',true,now());
        update private.drafts set version=3 where id=d;
        body:=body||'{"version":3}'::jsonb;
      else
        begin
          perform private.write_domain(a,op,body);
          raise exception 'An older device accepted the wrong revision';
        exception when others then if sqlerrm<>'STALE' then raise; end if; end;
        begin
          perform private.write_domain(a,op,body||jsonb_build_object('keepAfter',old));
          raise exception 'A previous failed request cannot authorize this one';
        exception when others then if sqlerrm<>'STALE' then raise; end if; end;
        perform pg_temp.expect((select facts=f and stage='READY' and version=2 from private.drafts where id=d),
          'rejected receipt preserves the previous proposal');
        if role_name='NEED' then
          perform private.write_domain(a,'drafts.photos',jsonb_build_object('id',d,'version',2,'mediaIds','[]'::jsonb));
          body:=body||'{"version":3}'::jsonb;
          begin
            perform private.write_domain(a,op,body);
            raise exception 'A photo revision is not a reply';
          exception when others then if sqlerrm<>'STALE' then raise; end if; end;
        end if;
        begin
          perform private.write_domain(a,op,body||jsonb_build_object('keepAfter',failed));
          raise exception 'A failed message cannot be treated as an answer';
        exception when others then if sqlerrm<>'STALE' then raise; end if; end;
        continue;
      end if;
      perform private.write_domain(a,op,body);
      perform pg_temp.expect((select stage='PUBLISHED' from private.drafts where id=d)
        and (select count(*)=3 from private.turns where draft_id=d),'one acceptance preserves the transcript');
    end loop;
  end loop;
end $$;
