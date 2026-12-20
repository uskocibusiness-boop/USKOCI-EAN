-- Synthetic users, SQL approval receipts and provider accounting only.
-- The local contract harness wraps 00_fixture.sql and this file in ROLLBACK.
create function pg_temp.photo_refuse(member uuid,sid uuid,action text,payload jsonb,expected text)
returns void language plpgsql as $$
begin
  perform public.uskoci_photo_step(member,sid,action,payload);
  raise exception 'Unexpected photo access %',action;
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;

create function pg_temp.photo_input(file_id uuid,caption boolean default false)
returns jsonb language sql as $$
  select jsonb_build_object('mediaId',file_id,'requestId',gen_random_uuid(),'policy','photo.1',
    'confirm',true,'describe',caption,'model','gemini-fixture')
$$;

do $$
declare
  member uuid:=pg_temp.person('Anja');
  stranger uuid:=pg_temp.person('Anica');
  sid uuid:=gen_random_uuid();
  other_sid uuid:=gen_random_uuid();
  other_device uuid:=gen_random_uuid();
  av uuid:=gen_random_uuid(); pending uuid:=gen_random_uuid();
  good uuid:=gen_random_uuid(); blocked uuid:=gen_random_uuid(); unknown uuid:=gen_random_uuid();
  private_msg uuid:=gen_random_uuid(); evidence uuid:=gen_random_uuid(); foreign_id uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); task uuid; file_id uuid;
  key_only jsonb:=jsonb_build_object('mediaId',good);
  start_args jsonb:=pg_temp.photo_input(good,true);
  second_args jsonb:=pg_temp.photo_input(good,true);
  started jsonb; step_args jsonb; receipt jsonb; list jsonb; old_step jsonb;
  bill jsonb:='{"usage":{"promptTokenCount":510,"candidatesTokenCount":72,"thoughtsTokenCount":20,
    "totalTokenCount":602,"external":"never persist"}}';
  approved jsonb:='{"decision":"ALLOW","reason":"OK"}';
begin
  perform pg_temp.expect(not has_function_privilege('anon','public.uskoci_photo_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('authenticated','gateway.photo_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('authenticated','public.uskoci_photo_step(uuid,uuid,text,jsonb)','EXECUTE')
    and has_function_privilege('service_role','public.uskoci_photo_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_table_privilege('authenticated','private.photo_reviews','SELECT')
    and not has_table_privilege('service_role','private.photo_reviews','UPDATE')
    and not has_table_privilege('authenticated','private.photo_settings','UPDATE'),
    'only the verified service can perform photo steps');
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member,now(),false),(stranger,now(),false);
  insert into auth.sessions(id,user_id,created_at)
    values(sid,member,now()),(other_sid,stranger,now()),(other_device,member,now());
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state) values
    (av,member,'AVATAR','image/jpeg',210,repeat('1',64),'READY'),
    (pending,member,'AVATAR','image/jpeg',210,repeat('2',64),'PENDING'),
    (good,member,'TASK_PHOTO','image/jpeg',210,repeat('3',64),'READY'),
    (blocked,member,'TASK_PHOTO','image/jpeg',210,repeat('4',64),'READY'),
    (unknown,member,'TASK_PHOTO','image/jpeg',210,repeat('5',64),'READY'),
    (private_msg,member,'MESSAGE_PHOTO','image/jpeg',210,repeat('6',64),'READY'),
    (evidence,member,'SUPPORT_PHOTO','image/jpeg',210,repeat('7',64),'READY'),
    (foreign_id,stranger,'TASK_PHOTO','image/jpeg',210,repeat('3',64),'READY');
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
  perform pg_temp.photo_refuse(member,sid,'begin',start_args,'SESSION_EXPIRED');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.photo_refuse(member,other_sid,'begin',start_args,'SESSION_EXPIRED');
  perform pg_temp.photo_refuse(stranger,other_sid,'status',key_only,'UNAVAILABLE');
  perform pg_temp.photo_refuse(stranger,other_sid,'begin',start_args,'UNAVAILABLE');
  perform pg_temp.photo_refuse(member,sid,'begin',start_args-'confirm','INVALID_INPUT');
  perform pg_temp.photo_refuse(member,sid,'begin',start_args||'{"confirm":false}','INVALID_INPUT');
  perform pg_temp.photo_refuse(member,sid,'begin',pg_temp.photo_input(av,true),'INVALID_INPUT');
  perform pg_temp.photo_refuse(member,sid,'begin',start_args||'{"policy":"old"}','INVALID_INPUT');
  foreach file_id in array array[pending,private_msg,evidence,foreign_id] loop
    perform pg_temp.photo_refuse(member,sid,'begin',pg_temp.photo_input(file_id),'UNAVAILABLE');
  end loop;
  list:=public.uskoci_photo_step(member,sid,'statuses',
    jsonb_build_object('mediaIds',array[private_msg,good,evidence,foreign_id,pending,av]));
  perform pg_temp.expect(jsonb_array_length(list->'items')=2 and list#>>'{items,0,mediaId}'=good::text
    and list#>>'{items,1,mediaId}'=av::text and list#>>'{items,0,state}'='UNREVIEWED'
    and list::text not like '%sha256%' and list::text not like '%lease%','batch is ordered and owner-only');
  perform pg_temp.photo_refuse(member,sid,'statuses',jsonb_build_object('mediaIds',array[good,good]),'INVALID_INPUT');
  perform pg_temp.photo_refuse(member,sid,'statuses',
    jsonb_build_object('mediaIds',array[good,av,blocked,unknown,pending,evidence,private_msg]),'INVALID_INPUT');

  update private.photo_settings set enabled=false;
  receipt:=public.uskoci_photo_step(member,sid,'begin',pg_temp.photo_input(av));
  perform pg_temp.expect(receipt->>'state'='RETRY' and not exists(
    select from private.model_usage where user_id=member),'disabled gate cannot spend or approve');
  begin
    perform private.write_domain(member,'media.avatar',jsonb_build_object('mediaId',av,'version',1));
    raise exception 'unapproved profile picture attached';
  exception when raise_exception then if sqlerrm<>'PHOTO_REVIEW_REQUIRED' then raise; end if; end;
  perform pg_temp.expect((select state='READY' from private.media where id=av),'avatar attachment rolled back');
  perform private.write_domain(member,'drafts.photos',
    jsonb_build_object('id',draft,'version',0,'mediaIds',array[good,blocked]));
  perform pg_temp.expect(private.media_visible(member,good) and not private.media_visible(stranger,good),
    'unreviewed photos can stay on the private draft');
  task:=pg_temp.task(member);
  begin
    update private.jobs set media_ids=array[good] where id=task;
    raise exception 'unreviewed listing photo visible';
  exception when raise_exception then if sqlerrm<>'PHOTO_REVIEW_REQUIRED' then raise; end if; end;
  perform private.attach_media(member,private_msg,'MESSAGE_PHOTO');
  perform private.attach_media(member,evidence,'SUPPORT_PHOTO');
  begin
    update private.jobs set media_ids=array[private_msg] where id=task;
    raise exception 'message attachment reused as listing photo';
  exception when raise_exception then if sqlerrm<>'PHOTO_REVIEW_REQUIRED' then raise; end if; end;

  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=8192,
    user_day_tokens=90000,day_tokens=999999999 where singleton;
  update private.photo_settings set enabled=true,model='gemini-fixture' where singleton;
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  perform pg_temp.expect(started->>'state'='ACQUIRED' and started->>'sha256'=repeat('3',64),'acquired exact bytes');
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  perform pg_temp.expect(public.uskoci_photo_step(member,sid,'begin',start_args)->>'state'='PENDING'
    and public.uskoci_photo_step(member,other_device,'begin',second_args)->>'state'='PENDING',
    'same and competing requests cannot obtain another lease');
  perform pg_temp.photo_refuse(member,sid,'begin',start_args||'{"describe":false}','REQUEST_REUSED');
  perform pg_temp.photo_refuse(member,sid,'begin',start_args||jsonb_build_object('mediaId',blocked),'REQUEST_REUSED');
  perform pg_temp.photo_refuse(member,other_device,'reserve',step_args,'UNAVAILABLE');
  perform pg_temp.photo_refuse(member,sid,'reserve',step_args||'{"sha256":"wrong"}','UNAVAILABLE');
  perform pg_temp.photo_refuse(member,sid,'finish',step_args||approved||bill,'UNAVAILABLE');
  perform pg_temp.expect(public.uskoci_photo_step(member,sid,'reserve',step_args)->>'allowed'='true','reservation');
  perform pg_temp.photo_refuse(member,sid,'reserve',step_args,'REQUEST_REUSED');
  perform pg_temp.photo_refuse(member,sid,'finish',step_args||bill||'{"decision":"ALLOW","reason":"CONTACT"}','INVALID_INPUT');
  perform pg_temp.photo_refuse(member,sid,'finish',step_args||bill||approved||'{"subject":"user input"}','INVALID_INPUT');
  receipt:=public.uskoci_photo_step(member,sid,'finish',step_args||bill||approved||'{"subject":"WALL"}');
  perform pg_temp.expect(receipt->>'state'='ALLOW' and receipt->>'subject'='WALL'
    and (select count(*)=1 and max(charged)=602 and bool_and(not metering?'external')
      from private.model_usage where user_id=member)
    and public.uskoci_photo_step(member,sid,'status',key_only)=receipt
    and public.uskoci_photo_step(member,sid,'begin',second_args)=receipt
    and public.uskoci_photo_step(member,sid,'begin',pg_temp.photo_input(good))=receipt,
    'one approval, one cost and stable read-only receipt');
  perform pg_temp.photo_refuse(member,sid,'finish',step_args||bill||approved,'UNAVAILABLE');
  update private.jobs set media_ids=array[good] where id=task;
  perform pg_temp.expect(private.media_visible(stranger,good),'approved public attachment');
  begin
    update private.media set sha256=repeat('f',64) where id=good;
    raise exception 'digest changed under an approval';
  exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  begin
    update private.media set owner_id=stranger where id=good;
    raise exception 'photo owner changed';
  exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  begin
    update private.accounts set avatar_id=good where id=member;
    raise exception 'task approval promoted to avatar';
  exception when raise_exception then if sqlerrm<>'PHOTO_REVIEW_REQUIRED' then raise; end if; end;
  update private.photo_reviews set policy='photo.old' where media_id=good and is_current;
  perform pg_temp.expect(not private.media_visible(stranger,good) and private.media_visible(member,good)
    and public.uskoci_photo_step(member,sid,'status',key_only)->>'state'='UNREVIEWED',
    'an old policy cannot grant public access');
  update private.photo_reviews set policy='photo.1' where media_id=good and is_current;

  start_args:=pg_temp.photo_input(blocked);
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  perform public.uskoci_photo_step(member,sid,'reserve',step_args);
  receipt:=public.uskoci_photo_step(member,sid,'finish',step_args||bill||'{"decision":"BLOCK","reason":"CONTACT"}');
  perform pg_temp.expect(receipt->>'state'='BLOCK' and
    public.uskoci_photo_step(member,sid,'begin',pg_temp.photo_input(blocked))=receipt,'no paid rerun on a refusal');
  begin
    update private.jobs set media_ids=array[good,blocked] where id=task;
    raise exception 'one refused image joined a public set';
  exception when raise_exception then if sqlerrm<>'PHOTO_REVIEW_REQUIRED' then raise; end if; end;
  perform pg_temp.expect((select media_ids=array[good] from private.jobs where id=task),'all-or-none publication');
  perform private.retire_media(blocked);
  perform pg_temp.expect(not exists(select from private.photo_reviews where media_id=blocked),
    'retired file loses private review data');

  start_args:=pg_temp.photo_input(unknown);
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  update private.model_limits set user_day_tokens=8192 where singleton;
  perform pg_temp.expect(public.uskoci_photo_step(member,sid,'reserve',step_args)->>'allowed'='false'
    and (select count(*)=2 from private.model_usage where user_id=member),'shared per-user daily ceiling');
  update private.model_limits set user_day_tokens=90000 where singleton;
  perform pg_temp.expect(public.uskoci_photo_step(member,sid,'begin',start_args)->>'state'='RETRY',
    'retry cannot reuse a previous request');
  update private.photo_reviews set retry_at=now()-interval '1 minute' where media_id=unknown and is_current;
  start_args:=pg_temp.photo_input(unknown);
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  perform public.uskoci_photo_step(member,sid,'reserve',step_args);
  update private.photo_reviews set retry_at=now()-interval '1 minute' where media_id=unknown and is_current;
  perform pg_temp.expect(public.uskoci_photo_step(member,sid,'status',jsonb_build_object('mediaId',unknown))->>'state'='RETRY',
    'expired provider lease never authorizes attachment');
  perform pg_temp.photo_refuse(member,sid,'finish',step_args||bill||approved,'UNAVAILABLE');
  perform pg_temp.expect((select charged=reserved and metering is null from private.model_usage
    where user_id=member and request_id=(started->>'lease')::uuid),'uncertain charge stays reserved');
  old_step:=step_args;
  start_args:=pg_temp.photo_input(unknown);
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  perform pg_temp.photo_refuse(member,sid,'finish',old_step||bill||approved,'UNAVAILABLE');
  perform public.uskoci_photo_step(member,sid,'reserve',step_args);
  receipt:=public.uskoci_photo_step(member,sid,'finish',step_args||approved);
  perform pg_temp.expect(receipt->>'state'='REVIEW' and receipt->>'reason'='UNCONFIRMED',
    'missing provider counters cannot approve a photo');
  perform private.write_media(member,'media.discard',jsonb_build_object('mediaId',unknown));
  perform pg_temp.expect(not exists(select from private.photo_reviews where media_id=unknown),
    'discard removes review history, including older attempts');

  update private.photo_reviews set retry_at=now()-interval '1 minute' where media_id=av and is_current;
  start_args:=pg_temp.photo_input(av);
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  receipt:=public.uskoci_photo_step(member,sid,'abort',step_args);
  perform pg_temp.expect(receipt->>'state'='RETRY' and (receipt->>'retryAfter')::integer>0
    and not exists(select from private.model_usage where user_id=member and request_id=(started->>'lease')::uuid),
    'unavailable storage costs nothing before reservation');
  update private.photo_reviews set retry_at=now()-interval '1 minute' where media_id=av and is_current;
  start_args:=pg_temp.photo_input(av);
  started:=public.uskoci_photo_step(member,sid,'begin',start_args);
  step_args:=start_args||jsonb_build_object('lease',started->'lease','sha256',started->'sha256');
  perform public.uskoci_photo_step(member,sid,'reserve',step_args);
  perform pg_temp.photo_refuse(member,sid,'finish',step_args||bill||approved||'{"subject":"WALL"}','INVALID_INPUT');
  perform public.uskoci_photo_step(member,sid,'finish',step_args||bill||approved);
  perform private.write_domain(member,'media.avatar',jsonb_build_object('mediaId',av,'version',1));
  perform pg_temp.expect(private.media_visible(stranger,av),'approved avatar reachable under existing rules');
  perform private.write_domain(member,'media.avatar','{"mediaId":null,"version":2}');
  perform pg_temp.expect(not private.media_visible(stranger,av)
    and not exists(select from private.photo_reviews where media_id=av),'withdrawal removes approval');
  delete from auth.sessions where id=sid;
  perform pg_temp.photo_refuse(member,sid,'status',key_only,'SESSION_EXPIRED');
end $$;
