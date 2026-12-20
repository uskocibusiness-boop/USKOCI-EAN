do $$
declare
  olga uuid:=pg_temp.person('Olga');
  ana uuid:=pg_temp.person('Ana','RS',true);
  ivo uuid:=pg_temp.person('Ivo','RS',true);
  petar uuid:=pg_temp.person('Petar','RS',true);
  job uuid:=pg_temp.task(olga,3);
  ana_app uuid; ivo_app uuid; ana_agreement uuid; third uuid;
  doc jsonb; answer jsonb;
  voice uuid:=gen_random_uuid();
  photo uuid:=gen_random_uuid();
begin
  perform private.dispatch_matches(500);
  perform private.dispatch_matches(500);
  perform pg_temp.expect((select count(*) from private.alert_events
    where recipient_id=ana and kind='TASK_MATCH' and data->>'taskId'=job::text)=1,'one match event');
  ana_app:=pg_temp.apply_for(ana,job);
  ivo_app:=pg_temp.apply_for(ivo,job);
  begin perform private.write_domain(ana,'messages.send',jsonb_build_object('id',ana_app,'text','Pitanje'));
    raise exception 'candidate opened contact first';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  perform private.write_domain(olga,'messages.send',jsonb_build_object('id',ana_app,'text','Da li imate merdevine?'));
  doc:=private.read_domain(ana,'messages.list','{"unread":true}');
  perform pg_temp.expect(doc#>>'{0,partner,name}'='Olga' and doc#>>'{0,unread}'='1','private unread');
  perform private.write_domain(ana,'messages.seen',jsonb_build_object('id',ana_app,'position',1));
  perform pg_temp.expect(private.read_domain(ana,'messages.list','{"unread":true}')='[]','read filter clears');
  perform private.write_domain(ana,'messages.send',jsonb_build_object('id',ana_app,'text','Da, imam.'));
  begin perform private.read_domain(ivo,'messages.thread',jsonb_build_object('id',ana_app));
    raise exception 'another applicant can read';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  ana_agreement:=pg_temp.pick(olga,ana_app);
  doc:=private.read_domain(olga,'messages.thread',jsonb_build_object('id',ana_app));
  perform pg_temp.expect(doc->>'kind'='AGREEMENT' and doc->>'otherReadThrough'='1'
    and doc#>>'{posts,1,text}'='Da li imate merdevine?','history and receipts survive selection');
  begin perform private.write_domain(olga,'messages.send',jsonb_build_object('id',job,'text','Zdravo'));
    raise exception 'group with one worker';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  perform pg_temp.pick(olga,ivo_app);
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,duration_ms) values
    (voice,ana,'MESSAGE_VOICE','audio/mp4',1024,repeat('1',64),'READY',3100),
    (photo,olga,'MESSAGE_PHOTO','image/jpeg',4096,repeat('0',64),'READY',null);
  perform private.write_domain(ana,'messages.send',jsonb_build_object('id',ana_app,'kind','MESSAGE_VOICE','mediaId',voice));
  perform private.write_domain(olga,'messages.send',jsonb_build_object('id',job,'kind','MESSAGE_PHOTO','mediaId',photo));
  perform pg_temp.expect(private.media_visible(olga,voice) and not private.media_visible(ivo,voice),
    'voice remains private');
  perform pg_temp.expect(private.media_visible(ivo,photo) and not private.media_visible(petar,photo),
    'photo only for present members');
  third:=pg_temp.pick(olga,pg_temp.apply_for(petar,job));
  perform pg_temp.expect(not private.media_visible(petar,photo),'photo before joining');
  perform private.write_domain(ana,'messages.send',jsonb_build_object('id',job,'text','Stižem.'));
  doc:=private.read_domain(petar,'messages.thread',jsonb_build_object('id',job));
  perform pg_temp.expect(jsonb_array_length(doc->'posts')=1 and doc#>>'{posts,0,text}'='Stižem.'
    and jsonb_array_length(doc->'members')=4,'new members see only current posts');
  perform pg_temp.expect(jsonb_array_length(private.read_domain(olga,'messages.list',
    jsonb_build_object('taskId',job)))=2,'inbox has one group and one private chat');
  perform private.write_domain(ivo,'account.block',jsonb_build_object('userId',ana));
  doc:=private.read_domain(ivo,'messages.thread',jsonb_build_object('id',job));
  perform pg_temp.expect(jsonb_array_length(doc->'posts')=1 and jsonb_array_length(doc->'members')=3
    and doc#>>'{posts,0,kind}'='MESSAGE_PHOTO','block honored in group');
  perform private.write_domain(olga,'account.block',jsonb_build_object('userId',ana));
  perform pg_temp.expect(not private.media_visible(olga,voice) and not private.media_visible(ana,photo),
    'block revokes shared media');
  begin perform private.read_domain(ana,'messages.thread',jsonb_build_object('id',job));
    raise exception 'blocked group';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  update private.agreements set state='CANCELLED' where job_id=job and worker_id=ivo;
  perform pg_temp.expect(not private.media_visible(ivo,photo),'former member loses access');
end $$;
