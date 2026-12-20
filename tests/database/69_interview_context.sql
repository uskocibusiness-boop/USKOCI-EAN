-- Separate chat files and publication photos. Synthetic receipts only.
do $$
declare
  member_id uuid:=pg_temp.person('Una'); peer uuid:=pg_temp.person('Vuk'); sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); public_file uuid:=gen_random_uuid(); foreign_file uuid:=gen_random_uuid();
  large_file uuid:=gen_random_uuid(); wrong_kind uuid:=gen_random_uuid(); stale uuid:=gen_random_uuid();
  batch uuid[]:=array(select gen_random_uuid() from generate_series(1,6));
  rid uuid:=gen_random_uuid(); prior uuid:=gen_random_uuid(); packet jsonb; receipt jsonb; recheck jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  done jsonb:='{"result":{"source":"GEMINI","reply":"Odgovor.","status":"READY","usage":{"totalTokenCount":85},
    "facts":{"title":"Krečenje zidova","description":"Dve prazne sobe. Bela boja.","people":1,
      "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
      "schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL",
      "price":{"minor":100001,"currency":"RSD"},"locations":["Novi Sad"]},"missing":[]}}';
  bad jsonb; job uuid;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    select file_id,member_id,'TASK_PHOTO','image/jpeg',2097152,repeat(n::text,64),'READY'
      from unnest(batch) with ordinality f(file_id,n);
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state) values
    (public_file,member_id,'TASK_PHOTO','image/jpeg',210,repeat('7',64),'READY'),
    (foreign_file,peer,'TASK_PHOTO','image/jpeg',210,repeat('8',64),'READY'),
    (large_file,member_id,'TASK_PHOTO','image/jpeg',2097153,repeat('9',64),'READY'),
    (wrong_kind,member_id,'AVATAR','image/jpeg',210,repeat('b',64),'READY'),
    (stale,member_id,'TASK_PHOTO','image/jpeg',210,repeat('a',64),'READY');
  update private.media set expires_at=now()-interval '1 second' where id=stale;
  perform private.write_domain(member_id,'drafts.photos',
    jsonb_build_object('id',draft,'version',0,'mediaIds',array[public_file],'publicMediaIds',array[public_file]));
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,subject,finished_at)
    values(member_id,gen_random_uuid(),public_file,'TASK_PHOTO',repeat('7',64),private.photo_policy(),true,
      'ALLOW','OK','WALL',clock_timestamp());
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply,map_lookup,started_at)
    values(member_id,prior,draft,0,'DONE','Ulica iz poruke 25','Odgovor.','GEMINI',true,true,now()-interval '1 minute');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  packet:=jsonb_build_object('requestId',rid,'draftId',draft,'version',1,'role','NEED','text','',
    'catalogVersion',(select version from private.catalog_state where singleton),
    'photoSubjects',jsonb_build_array('FLOOR'),'chatFiles',jsonb_build_array(public_file),'chatMediaIds',batch);
  foreach bad in array array['null'::jsonb,'{}','[null]','["invalid"]',to_jsonb(array[batch[1],batch[1]]),
    to_jsonb(array[foreign_file]),to_jsonb(array[wrong_kind]),to_jsonb(array[stale]),to_jsonb(array[public_file]),
    to_jsonb(batch||large_file),to_jsonb(batch[1:5]||large_file)] loop
    begin
      perform public.uskoci_interview_step(member_id,sid,'begin',packet||jsonb_build_object('chatMediaIds',bad));
      raise exception 'invalid chat batch accepted';
    exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  end loop;
  begin
    perform public.uskoci_interview_step(member_id,sid,'begin',packet||'{"role":"WORKER"}');
    raise exception 'profile accepted task photos';
  exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  foreach bad in array array['{"chatMediaIds":[]}'::jsonb,'{"text":"  "}'] loop
    begin
      perform public.uskoci_interview_step(member_id,sid,'begin',packet||bad);
      raise exception 'invalid empty message';
    exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  end loop;
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',packet);
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and receipt->>'text'=''
    and receipt->'chatFiles'=(select jsonb_agg(jsonb_build_object('mediaId',file_id,'sha256',repeat(n::text,64),
      'bytes',2097152) order by n) from unnest(batch) with ordinality f(file_id,n))
    and not receipt?'photoSubjects' and receipt->>'selectedPhotoCount'='0' and receipt->>'photoCount'='0'
    and strpos(receipt::text,public_file::text)=0
    and strpos(receipt::text,'Ulica iz poruke')=0 and receipt#>>'{history,0,1,text}'='Odgovor.',
    'six files at the 12 MiB limit, in request order, private chat only, no invented text or previous address');
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',packet);
  perform pg_temp.expect(receipt->>'state'='STARTED' and not receipt?'chatFiles'
    and not (receipt#>'{draft,turns,1}')?'chatMediaIds','a replay does not reacquire files');
  begin
    perform public.uskoci_interview_step(member_id,sid,'begin',packet||
      jsonb_build_object('chatMediaIds',batch[2:6]||batch[1]));
    raise exception 'reordered files accepted for the same turn';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  begin
    perform private.write_domain(member_id,'drafts.photos',jsonb_build_object('id',gen_random_uuid(),
      'version',0,'mediaIds',array[batch[1]]));
    raise exception 'pending chat file reused in another draft';
  exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',packet||reserve)->>'allowed'='true',
    'model reserved for a photo-only turn');
  -- If a file becomes unavailable during provider work, keep metering but never leave partial attachments.
  begin
    perform private.write_media(member_id,'media.discard',jsonb_build_object('mediaId',(select max(id::text)::uuid from unnest(batch) id)));
    receipt:=public.uskoci_interview_step(member_id,sid,'finish',packet||done);
    perform pg_temp.expect(receipt->>'state'='FAILED' and not exists(
      select from private.media where id=any(batch) and state='ATTACHED')
      and (select charged=85 from private.model_usage where user_id=member_id and request_id=rid)
      and (select version=1 from private.drafts where id=draft),'lost file rolls back attachments alone');
    raise sqlstate 'PT069';
  exception when sqlstate 'PT069' then null; end;
  receipt:=public.uskoci_interview_step(member_id,sid,'finish',jsonb_build_object('requestId',rid,'draftId',draft)||done);
  perform pg_temp.expect(receipt#>'{draft,turns,1,chatMediaIds}'=to_jsonb(batch) and receipt#>>'{draft,turns,1,text}'=''
    and receipt#>'{draft,mediaIds}'=to_jsonb(array[public_file]) and receipt#>'{draft,publicMediaIds}'=to_jsonb(array[public_file])
    and not receipt?'chatFiles' and strpos(receipt::text,repeat('1',64))=0
    and (select count(*)=6 from private.media where id=any(batch) and state='ATTACHED')
    and public.uskoci_interview_step(member_id,sid,'finish',packet||done)=receipt
    and public.uskoci_interview_step(member_id,sid,'begin',packet)=receipt,'finish is atomic and idempotent');
  perform pg_temp.expect(private.read_media(member_id,'media.get',jsonb_build_object('mediaId',batch[1]))->>'state'='ATTACHED',
    'private images are visible to the owner');
  begin
    perform private.read_media(peer,'media.get',jsonb_build_object('mediaId',batch[1]));
    raise exception 'private chat file disclosed';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin
    perform private.write_domain(member_id,'drafts.photos',jsonb_build_object('id',draft,'version',2,
      'mediaIds',array[batch[1]],'publicMediaIds',array[batch[1]]));
    raise exception 'attached chat file reused in publication';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin
    perform private.write_domain(member_id,'drafts.remove',jsonb_build_object('id',draft,'version',2));
    perform pg_temp.expect((select count(*)=6 from private.media where id=any(batch) and state='REMOVED'
      and purge_after is not null),'removal retires the entire chat');
    raise sqlstate 'PT069';
  exception when sqlstate 'PT069' then null; end;
  begin
    perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,'role','authenticated')::text,true);
    perform private.close_account(member_id,'{"confirm":true}');
    perform pg_temp.expect(not exists(select from private.turns where owner_id=member_id)
      and (select count(*)=6 from private.media where id=any(batch) and state='REMOVED' and sha256 is null),
      'closing the account removes private photos and their hashes');
    raise sqlstate 'PT069';
  exception when sqlstate 'PT069' then null; end;
  perform private.write_domain(member_id,'drafts.points',jsonb_build_object('id',draft,'version',2,
    'points','[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]'::jsonb));
  job:=(private.write_domain(member_id,'tasks.publish',jsonb_build_object('draftId',draft,'version',3))->>'id')::uuid;
  recheck:=public.uskoci_interview_step(member_id,sid,'begin',packet);
  perform pg_temp.expect((select media_ids=array[public_file] from private.jobs where id=job)
    and (select count(*)=6 from private.media where id=any(batch) and state='REMOVED' and purge_after is not null)
    and recheck->>'state'='DONE' and not (recheck#>'{draft,turns,1}')?'chatMediaIds'
    and (select state='ATTACHED' from private.media where id=public_file),'publication retains only explicitly chosen public images');
  perform private.write_domain(member_id,'drafts.remove',jsonb_build_object('id',draft,'version',4));
  perform pg_temp.expect((select state='ATTACHED' from private.media where id=public_file),
    'removing published history never retires a job file');
end $$;

-- Keep a confirmed point independent of a pending map proposal.
do $$
declare
  actor uuid:=pg_temp.person('Neda'); draft uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  proof uuid:=gen_random_uuid(); ts bigint:=floor(extract(epoch from now())*1000)::bigint;
  proposal jsonb; receipt jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,actor,'NEED','RS','ASK',1,'{"services":[],"locations":["Novi Sad"]}');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply)
    values(actor,rid,draft,1,'DONE','Promena mesta','Pogledajte mesto.','GEMINI',true);
  insert into private.geo_proofs(id,owner_id,place_id,pin_hash,city,private_label)
    values(proof,actor,'gn:3194360',private.geo_fingerprint(actor,proof,45.25,19.84),'Novi Sad','Primer 17');
  proposal:=jsonb_build_object('turnId',rid,'queries',jsonb_build_array('Primer 17, Novi Sad'),
    'suggestions',jsonb_build_array(jsonb_build_object('latitude',45.25,'longitude',19.84,'placeId','gn:3194360',
      'resolutionId',proof,'city','Novi Sad','area',null,'privateLabel','Primer 17')));
  begin
    update private.drafts set facts=facts||jsonb_build_object('mapRequest',
      jsonb_set(proposal,'{suggestions,0,longitude}','19.85')) where id=draft;
    raise exception 'unbound map suggestion accepted';
  exception when raise_exception then if sqlerrm<>'INVALID_DRAFT' then raise; end if; end;
  update private.drafts set facts=facts||jsonb_build_object('mapRequest',proposal),version=2
    where id=draft returning facts into receipt;
  perform pg_temp.expect((receipt#>>'{mapRequest,expiresAt}')::bigint between ts+3100000 and ts+3500000
    and private.draft_view(actor,draft)#>>'{facts,mapRequest,suggestions,0,privateLabel}'='Primer 17',
    'a verified map proposal gets server time');
  perform pg_temp.expect(not(private.active_interview_facts(jsonb_set(receipt,'{mapRequest,expiresAt}','1'))?'mapRequest'),
    'expiry removes both query and suggestion from reads');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(gen_random_uuid(),actor,'NEED','RS','ASK',1,jsonb_set(receipt,'{mapRequest,expiresAt}','1'));
  perform private.geo_purge();
  perform pg_temp.expect((select count(*)=1 from private.drafts where owner_id=actor and facts?'mapRequest'),
    'purge removes expired private lookups only');
end $$;
