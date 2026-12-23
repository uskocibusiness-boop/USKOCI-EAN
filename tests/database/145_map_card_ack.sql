-- Synthetic rollback-only. The trusted Edge can attest a map instead of
-- text, never a partial search or a location the owner has yet to allow.
do $$
declare
  person uuid:=pg_temp.person('Una'); peer uuid:=pg_temp.person('Milan');
  sid uuid:=gen_random_uuid(); draft uuid; rid uuid; proof uuid; ticket uuid;
  packet jsonb; ids jsonb; sample jsonb; location jsonb; req jsonb; response jsonb;
  result jsonb; original jsonb; reply jsonb; coords jsonb; saved jsonb;
  offer jsonb:='{"intent":"REQUEST","services":[{"id":"a1300000-0000-4000-8000-000000000005",
    "label":"Krečenje zidova","modes":["ON_SITE"]}],"title":"Krečenje","people":1}';
  reserve jsonb:='{"model":"gemini-fixture","reserve":800}';
  bill jsonb:='{"usage":{"totalTokenCount":74}}';
  second_hit jsonb; point2 uuid; which text; n int; before_count int;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=8192,
    user_day_tokens=null,day_tokens=null where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(not has_function_privilege('authenticated',
    'gateway.interview_step(uuid,uuid,text,jsonb)','execute') and
    not has_column_privilege('authenticated','private.turns','accepts_map_ack','SELECT'),
    'the capability is internal');
  foreach which in array array['one','two','ready','corrected','old','legacy-card','no-consent','wrong-role',
    'missing','ambiguous','unavailable','partial','without-flag','extra-text','old-turn','no-query',
    'informal','expired','foreign','moved','remote','unknown','supplement','empty','incomplete'] loop
    n:=case when which in ('two','partial','incomplete') then 2 else 1 end;
    point2:=gen_random_uuid();draft:=gen_random_uuid(); rid:=gen_random_uuid(); proof:=gen_random_uuid(); ticket:=gen_random_uuid();
    ids:=jsonb_build_object('draftId',draft,'requestId',rid);
    packet:=ids||jsonb_build_object('version',0,'role',case when which='wrong-role' then 'WORKER' else 'NEED' end,
      'catalogVersion',(select version from private.catalog_state where singleton),
      'text','Ogledna 17 u Novom Sadu','locationAllowed',which<>'no-consent');
    if which not in ('old','legacy-card') then packet:=packet||'{"mapAck":true}'; end if;
    perform pg_temp.expect(public.uskoci_interview_step(person,sid,'begin',packet)->>'state'='ACQUIRED','start '||which);
    perform pg_temp.expect(public.uskoci_interview_step(person,sid,'reserve',ids||reserve)->>'allowed'='true','reserve '||which);
    perform pg_temp.expect(not (private.draft_view(person,draft)#>'{turns,0}'?'mapAck'),'no premature acknowledgement');
    if which='corrected' then
      perform pg_temp.expect(public.uskoci_interview_step(person,sid,'correct',
        ids||reserve||bill||'{"issue":"INVALID_MODEL_RESPONSE"}')->>'allowed'='true','correction before a valid search');
    elsif which='supplement' then
      perform pg_temp.expect(public.uskoci_map_answer(person,sid,'reserve',ids||reserve)->>'state'='RESERVED','extra answer already started');
    end if;
    insert into private.geo_proofs(id,owner_id,place_id,pin_hash,city,private_label,expires_at)
      values(proof,case when which='foreign' then peer else person end,'gn:3194360',
        private.geo_fingerprint(person,proof,45.25,19.84),'Novi Sad','Ogledna 17',
        now()+case when which='expired' then interval '10 seconds' else interval '30 minutes' end);
    location:=jsonb_build_object('placeId','gn:3194360','latitude',45.25,'longitude',19.84,
      'resolutionId',proof,'city','Novi Sad','area',null,'privateLabel','Ogledna 17');
    if n=2 then
    insert into private.geo_proofs(id,owner_id,place_id,pin_hash,city,private_label,expires_at)
      values(point2,person,'gn:3194360',private.geo_fingerprint(person,point2,45.26,19.85),'Novi Sad','Ogledna 44',now()+interval '30 minutes');
    second_hit:=jsonb_build_object('placeId','gn:3194360','latitude',45.26,'longitude',19.85,
      'resolutionId',point2,'city','Novi Sad','area',null,'privateLabel','Ogledna 44');
    end if;
    sample:=offer||jsonb_build_object('locations',case when n=2 then '["Novi Sad","Novi Sad"]'::jsonb else '["Novi Sad"]'::jsonb end,
      'mapRequest',jsonb_build_object('turnId',rid,
        'queries',case when n=2 then '["Ogledna 17, Novi Sad","Ogledna 44, Novi Sad"]'::jsonb else '["Ogledna 17, Novi Sad"]'::jsonb end,
        'suggestions',case when n=2 then jsonb_build_array(location,second_hit) else jsonb_build_array(location) end),
      'mapNext',jsonb_build_object('turnId',rid,'topic','payment'));
    if which='ready' then sample:=(sample-'mapNext')||'{"priceMode":"OFFERS","schedule":{"kind":"FLEXIBLE"},"description":"Bela boja za dve sobe."}';
    elsif which='remote' then sample:=jsonb_set(sample,'{services,0,modes}','["REMOTE"]');
    elsif which='unknown' then sample:=jsonb_set(sample,'{services}','[]');
    elsif which='old-turn' then sample:=jsonb_set(sample,'{mapRequest,turnId}',to_jsonb(ticket));
    elsif which='no-query' then sample:=jsonb_set(sample,'{mapRequest,queries,0}','null');
    elsif which='partial' then sample:=jsonb_set(sample,'{mapRequest,suggestions,1}','null');
    elsif which='incomplete' then sample:=sample||'{"partialRoute":["Novi Sad",null]}';
    elsif which='informal' then sample:=sample-'mapRequest';
    elsif which='missing' then sample:=jsonb_set(sample,'{mapRequest,suggestions,0}','"missing"');
    elsif which='ambiguous' then sample:=jsonb_set(sample,'{mapRequest,suggestions,0}','"several"');
    elsif which='unavailable' then sample:=jsonb_set(sample,'{mapRequest,suggestions,0}','"unavailable"');
    elsif which='empty' then sample:=jsonb_set(sample,'{mapRequest,suggestions}','[]');
    elsif which='moved' then sample:=jsonb_set(sample,'{mapRequest,suggestions,0,longitude}','19.85'); end if;
    response:=bill||'{"source":"GEMINI","status":"ASK","reply":"","mapAck":true,"missing":["pin"]}'||
      jsonb_build_object('facts',sample);
    if which='ready' then response:=response||'{"status":"READY","missing":[]}'; end if;
    if which in ('old','extra-text') then response:=response||'{"reply":"Možete li da potvrdite mesto?"}'; end if;
    if which in ('old','without-flag') then response:=response-'mapAck'; end if;
    req:=ids||jsonb_build_object('result',response);
    if which not in ('one','two','ready','corrected','old') then
      begin
        perform public.uskoci_interview_step(person,sid,'finish',req||'{"mapAck":true}');
        raise exception 'unexpected map card acceptance for %',which;
      exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;
      perform pg_temp.expect(private.draft_view(person,draft)->>'version'='0','rejected unchanged '||which);
      perform public.uskoci_interview_step(person,sid,'fail',ids||bill);
      continue;
    end if;
    result:=public.uskoci_interview_step(person,sid,'finish',req);
    original:=result->'draft';
    perform pg_temp.expect(result->>'state'='DONE' and original->>'version'='1'
      and original#>>'{turns,0,state}'='DONE' and original#>>'{turns,0,placesChanged}'='true'
      and original#>>'{turns,0,reply}'=response->>'reply'
      and (original#>'{turns,0}'?'mapAck')=(which<>'old')
      and jsonb_array_length(original#>'{facts,mapRequest,suggestions}')=n
      and original->'points'='[]','a proposed map is not a confirmed pin '||which);
    perform pg_temp.expect(public.uskoci_interview_step(person,sid,'finish',req)=result
      and public.uskoci_interview_step(person,sid,'begin',packet)=result
      and private.read_domain(person,'drafts.get',jsonb_build_object('id',draft))=original
      and private.read_domain(person,'drafts.turn',ids)->>'state'='DONE'
      and private.draft_view(peer,draft) is null,'replays return the same owner-only card');
    if which in ('old','one') then
      packet:=packet||jsonb_build_object('requestId',ticket,'version',1,'locationAllowed',which='one','text','Zapravo na broju 44.');
      ids:=ids||jsonb_build_object('requestId',ticket);
      result:=public.uskoci_interview_step(person,sid,'begin',packet);
      perform pg_temp.expect(result->>'state'='ACQUIRED','same city correction');
      if which='old' then
        perform pg_temp.expect(result#>>'{history,0,0,text}'='' and result#>>'{history,0,1,text}'='' and
          result#>>'{history,0,1,privateMap}'='true','private map still withdrawn');
        perform public.uskoci_interview_step(person,sid,'fail',ids);
        continue;
      end if;
      perform pg_temp.expect(result#>>'{history,0,0,text}'='Ogledna 17 u Novom Sadu' and result#>>'{history,0,1,text}'='',
        'only human words, no fake answer');
      perform pg_temp.expect(public.uskoci_interview_step(person,sid,'reserve',ids||reserve)->>'allowed'='true','again');
      insert into private.geo_proofs(id,owner_id,place_id,pin_hash,city,private_label,expires_at)
        values(point2,person,'gn:3194360',private.geo_fingerprint(person,point2,45.26,19.85),'Novi Sad','Ogledna 44',now()+interval '30 minutes');
      second_hit:=jsonb_build_object('placeId','gn:3194360','latitude',45.26,'longitude',19.85,
        'resolutionId',point2,'city','Novi Sad','area',null,'privateLabel','Ogledna 44');
      sample:=sample||jsonb_build_object('mapRequest',jsonb_build_object('turnId',ticket,'queries',jsonb_build_array('Ogledna 44, Novi Sad'),
        'suggestions',jsonb_build_array(second_hit)), 'mapNext',jsonb_build_object('turnId',ticket,'topic','payment'),
        'locationChange',jsonb_build_object('turnId',ticket,'stops',jsonb_build_array(1)));
      result:=public.uskoci_interview_step(person,sid,'finish',ids||jsonb_build_object('result',response||jsonb_build_object('facts',sample)));
      saved:=result->'draft';
      perform pg_temp.expect(result->>'state'='DONE' and saved#>>'{turns,0,mapAck}'='true' and saved#>>'{turns,1,mapAck}'='true'
        and saved#>>'{facts,mapRequest,turnId}'=ticket::text and saved#>>'{turns,1,placesChanged}'='true'
        and saved#>>'{facts,mapRequest,suggestions,0,resolutionId}'=point2::text,'move one address in the same town');
      perform set_config('emu.change',saved::text,true);
      update private.drafts set facts=facts-'mapRequest' where id=draft and owner_id=person;
      saved:=private.read_domain(person,'drafts.get',jsonb_build_object('id',draft));
      perform set_config('emu.expired',saved::text,true);
      continue;
    end if;
    perform pg_temp.expect((select t.answer='' and t.provider_reply and t.map_lookup and t.map_answer_id is null
        from private.turns t where t.owner_id=person and t.request_id=rid)
      and (select u.charged=74 from private.model_usage u where u.user_id=person and u.request_id=rid),
      'no text or supplemental charge before explicit confirmation');
    perform set_config('emu.'||which,original::text,true); if which<>'two' then continue; end if;
    select count(*) into before_count from private.model_usage where user_id=person;
    location:=(location-'privateLabel')||'{"confirmed":true}';
    coords:=jsonb_build_array(location,(second_hit-'privateLabel')||'{"confirmed":true}');
    perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
    saved:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',1,'points',coords),ticket);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    packet:=jsonb_build_object('draftId',draft,'requestId',ticket,'version',2);
    perform pg_temp.expect(saved->>'version'='2' and public.uskoci_interview_step(person,sid,'map.begin',packet)->>'state'='ACQUIRED',
      'previous post-confirmation contract');
    result:=public.uskoci_interview_step(person,sid,'map.begin',packet||jsonb_build_object(
      'catalogVersion',(select version from private.catalog_state where singleton)));
    perform pg_temp.expect(result->>'state'='ACQUIRED' and result::text not like '%Ogledna%','approved history stays private');
    packet:=packet||jsonb_build_object('turnId',rid);
    result:=public.uskoci_interview_step(person,sid,'map.reserve',packet||reserve);
    reply:='{"reply":"Koliki budžet ste predvideli?"}';
    perform pg_temp.expect(result->>'state'='RESERVED' and public.uskoci_interview_step(person,sid,'map.finish',
      packet||jsonb_build_object('claim',result->'claim')||reply||bill)->>'state'='DONE','actual follow-up');
    saved:=private.read_domain(person,'drafts.get',jsonb_build_object('id',draft));
    perform pg_temp.expect(saved#>'{turns,0}'=original#>'{turns,0}' and not (saved->'facts'?'mapRequest')
      and saved#>>'{facts,afterMap,reply}'=reply->>'reply' and jsonb_array_length(saved->'points')=2
      and (select count(*)=before_count+1 from private.model_usage where user_id=person),
      'the original turn keeps its marker after confirmation, one follow-up, no phantom reply');
    perform set_config('emu.saved',saved::text,true); packet:=ids||jsonb_build_object('requestId',gen_random_uuid(),'role','NEED','version',2,
      'text','Želim ponude.','locationAllowed',true,'catalogVersion',(select version from private.catalog_state where singleton));
    result:=public.uskoci_interview_step(person,sid,'begin',packet);
    perform pg_temp.expect(result#>>'{history,0,1,text}'=reply->>'reply','the only model text is the real question');
  end loop;
end $$;
