-- Synthetic data only. scripts/local/contracts.py wraps this in ROLLBACK.
create function pg_temp.no_reply(actor uuid,room uuid,ref text,attachment uuid default null)
returns void language plpgsql as $$
declare payload jsonb; before_count integer; event_count integer;
begin
  select count(*) into before_count from private.posts p where p.thread_id=room;
  select count(*) into event_count from private.alert_events a where a.data->>'threadId'=room::text;
  payload:=jsonb_build_object('id',room,'replyTo',ref)||case when attachment is null
    then '{"text":"Razumem."}'::jsonb
    else jsonb_build_object('kind','MESSAGE_PHOTO','mediaId',attachment) end;
  begin
    perform private.write_domain(actor,'messages.send',payload);
    raise exception 'Unexpected reply accepted';
  exception when raise_exception then if sqlerrm<>'REPLY_UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect((select count(*) from private.posts p where p.thread_id=room)=before_count
    and (select count(*) from private.alert_events a where a.data->>'threadId'=room::text)=event_count,
    'failing a reply rolled back the provisional send and alert');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Olga');
  ana uuid:=pg_temp.person('Ana','RS',true);
  ivo uuid:=pg_temp.person('Ivo','RS',true);
  job uuid:=pg_temp.task(host,2);
  room uuid:=pg_temp.apply_for(ana,job);
  other uuid:=pg_temp.apply_for(ivo,job);
  voice uuid:=gen_random_uuid();
  photo uuid:=gen_random_uuid();
  spare uuid:=gen_random_uuid();
  first_id uuid; second_id uuid; third_id uuid; fourth_id uuid;
  request jsonb; receipt jsonb; page jsonb; quote jsonb;
  hidden constant jsonb:='{"available":false}';
begin
  perform pg_temp.expect((select relrowsecurity from pg_class where oid='private.post_replies'::regclass)
    and not has_table_privilege('anon','private.post_replies','select')
    and not has_table_privilege('authenticated','private.post_replies','insert')
    and not has_function_privilege('authenticated',
      'private.reply_view(uuid,uuid,private.threads,uuid,integer,boolean)','execute'),
    'links and internal projection are unavailable to clients');

  first_id:=(private.write_domain(host,'messages.send',jsonb_build_object('id',room,'text','Da li možete?'))->>'id')::uuid;
  receipt:=private.write_domain(ana,'messages.send',jsonb_build_object('id',room,'text','Mogu.',
    'replyTo',first_id,'reply',jsonb_build_object('text','Invented')));
  second_id:=(receipt->>'id')::uuid;
  perform pg_temp.expect(receipt=jsonb_build_object('id',second_id,'position',2),'minimal send receipt');
  page:=private.read_domain(host,'messages.thread',jsonb_build_object('id',room));
  quote:=page#>'{posts,0,reply}';
  perform pg_temp.expect(quote->>'id'=first_id::text and quote->>'mine'='true' and quote->>'text'='Da li možete?'
    and not ((page->'last') ? 'reply') and not ((page#>'{posts,1}') ? 'reply'),
    'first direct answer before selection uses the authoritative source only');
  perform pg_temp.expect(private.read_domain(ana,'messages.thread',jsonb_build_object('id',room))
    #>>'{posts,0,reply,mine}'='false','the opposite participant gets their own perspective');

  perform pg_temp.pick(host,room);
  perform pg_temp.pick(host,other);
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,duration_ms) values
    (voice,ana,'MESSAGE_VOICE','audio/mp4',1024,repeat('1',64),'READY',3100),
    (photo,host,'MESSAGE_PHOTO','image/jpeg',4096,repeat('2',64),'READY',null),
    (spare,host,'MESSAGE_PHOTO','image/jpeg',4096,repeat('3',64),'READY',null);
  third_id:=(private.write_domain(host,'messages.send',jsonb_build_object('id',room,
    'kind','MESSAGE_PHOTO','mediaId',photo,'replyTo',second_id))->>'id')::uuid;
  fourth_id:=(private.write_domain(ana,'messages.send',jsonb_build_object('id',room,
    'kind','MESSAGE_VOICE','mediaId',voice,'replyTo',third_id))->>'id')::uuid;
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',room,'text','U redu.','replyTo',fourth_id));
  page:=private.read_domain(ana,'messages.thread',jsonb_build_object('id',room));
  perform pg_temp.expect(page#>>'{posts,0,reply,mediaId}'=voice::text
    and page#>>'{posts,0,reply,durationMs}'='3100' and page#>>'{posts,1,reply,mediaId}'=photo::text
    and page#>>'{posts,2,reply,text}'='Mogu.' and not ((page#>'{posts,2,reply}') ? 'reply'),
    'reply to a photo, a voice note and an earlier reply without recursive history');
  perform pg_temp.expect(not exists(select from private.alert_events e where e.kind='MESSAGE'
      and e.data->>'threadId'=room::text and (e.data ?| array['reply','replyTo','mediaId','text'])),
    'no reply text or source identifiers in message delivery');
  request:=jsonb_build_object('id',room,'replyId',fourth_id);
  perform pg_temp.expect(private.read_domain(host,'messages.original',request)#>>'{post,id}'=third_id::text
    and private.read_domain(ivo,'messages.original',request)=hidden
    and private.read_domain(host,'messages.original',request||jsonb_build_object('id',other))=hidden
    and private.read_domain(host,'messages.original',request||jsonb_build_object('replyId',first_id))=hidden,
    'a current visible reply is required for the original');

  perform pg_temp.no_reply(host,other,third_id::text,spare);
  perform pg_temp.expect((select state='READY' from private.media where id=spare),'foreign reply did not claim new photo');
  perform pg_temp.no_reply(host,job,third_id::text);
  perform pg_temp.no_reply(host,room,gen_random_uuid()::text);
  perform pg_temp.no_reply(host,room,'invalid');
  perform pg_temp.no_reply(host,room,null);

  update private.posts set hidden=true where id=third_id;
  page:=private.read_domain(ana,'messages.thread',jsonb_build_object('id',room));
  perform pg_temp.expect(page#>'{posts,1,reply}'=hidden and private.read_domain(ana,'messages.original',request)=hidden
    and not private.media_visible(ana,photo),'hidden source has no metadata, picture or original access');
  perform pg_temp.no_reply(ana,room,third_id::text);
  update private.posts set hidden=false where id=third_id;
  update private.posts set hidden=true where id=fourth_id;
  perform pg_temp.expect(private.read_domain(host,'messages.original',request)=hidden,
    'hidden parent cannot be used to recover its source');
  update private.posts set hidden=false where id=fourth_id;

  update private.media set state='REMOVED',purge_after=now() where id=photo;
  page:=private.read_domain(ana,'messages.thread',jsonb_build_object('id',room));
  perform pg_temp.expect(page#>'{posts,1,reply}'=hidden and private.read_domain(host,'messages.original',request)=hidden
    and not private.media_visible(ana,photo),'withdrawn file cannot be reproduced from an earlier quote');
  perform pg_temp.no_reply(ana,room,third_id::text);
  update private.media set state='ATTACHED',attached_at=now() where id=spare;
  update private.posts set media_id=spare where id=third_id;
  perform pg_temp.expect(private.read_domain(ana,'messages.original',request)=hidden
    and (select source_id is null from private.post_replies where message_id=fourth_id),
    'changing an attachment detaches references permanently');

  perform private.write_domain(host,'messages.send',jsonb_build_object('id',room,'text','Još nešto','replyTo',first_id));
  page:=private.read_domain(host,'messages.thread',jsonb_build_object('id',room));
  perform pg_temp.expect(page#>>'{posts,0,reply,mine}'='true','can reply to own direct post');
  update private.posts set text_body='Izmenjeno' where id=first_id;
  perform pg_temp.expect(private.read_domain(host,'messages.thread',jsonb_build_object('id',room))
    #>'{posts,0,reply}'=hidden,'do not attribute a changed text to an older quote');

  request:=jsonb_build_object('id',room,'replyId',third_id);
  perform pg_temp.expect(private.read_domain(ana,'messages.original',request)#>>'{post,id}'=second_id::text,
    'unaffected direct reference still resolves');
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',ana));
  perform pg_temp.expect(private.read_domain(ana,'messages.original',request)=hidden
    and private.read_domain(host,'messages.original',request)=hidden
    and not private.media_visible(host,voice),'blocking revokes direct access in both directions');
end $$;
