-- Distinguish public choices, private chat attachments and unrelated objects in each snapshot.
do $check$
declare
  actor uuid:=pg_temp.person('Proba');
  peer uuid:=pg_temp.person('Uzorak');
  d uuid:=gen_random_uuid();
  sid uuid:=gen_random_uuid();
  ids uuid[]:=array(select gen_random_uuid() from generate_series(1,8));
  receipt jsonb; rows_out jsonb; item jsonb; finished jsonb; failed jsonb;
  fresh jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.export_photo_links(uuid,uuid[])','execute')
    and not has_function_privilege('anon','private.export_photo_links(uuid,uuid[])','execute')
    and not has_function_privilege('service_role','private.export_photo_links(uuid,uuid[])','execute')
    and not has_function_privilege('authenticated','private.own_records(uuid)','execute'),'no new routes');
  insert into auth.users(id,email_confirmed_at) values(actor,now());
  insert into auth.sessions(id,user_id) values(sid,actor);
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    select id,case n when 6 then peer else actor end,
      case n when 7 then 'AVATAR' else 'TASK_PHOTO' end,
      'image/jpeg',768,repeat('b',64),'READY' from unnest(ids) with ordinality x(id,n);
  perform private.write_domain(actor,'drafts.photos',jsonb_build_object('id',d,'version',0,
    'mediaIds',ids[1:3],'publicMediaIds',array[ids[3],ids[1]]));
  perform private.attach_media(actor,ids[4],'TASK_PHOTO');
  perform private.attach_media(actor,ids[5],'TASK_PHOTO');
  perform private.attach_media(peer,ids[6],'TASK_PHOTO');
  perform private.attach_media(actor,ids[7],'AVATAR');
  -- Simuliramo i nevažeće veze koje sam klijent ne sme uneti preko begin/finish.
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,chat_media_ids,started_at,finished_at,after_map_reply) values
    (actor,gen_random_uuid(),d,0,'DONE','Prva proba.','Prvi test.','GEMINI',true,
      array[ids[5],ids[6],ids[7],ids[8],ids[4]],now(),now(),'Naredni test.'),
    (actor,gen_random_uuid(),d,1,'FAILED','Druga proba.',null,null,false,
      array[ids[4]],now(),now(),null);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  receipt:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  rows_out:=public.uskoci_read('account.page',receipt)->'rows';
  reset role;
  select row->'data' into strict item from jsonb_array_elements(rows_out) row where row->>'kind'='DRAFT';
  select row->'data' into strict finished from jsonb_array_elements(rows_out) row
    where row->>'kind'='INTERVIEW' and row#>>'{data,state}'='DONE';
  select row->'data' into strict failed from jsonb_array_elements(rows_out) row
    where row->>'kind'='INTERVIEW' and row#>>'{data,state}'='FAILED';
  perform pg_temp.expect(item->'publicMediaIds'=to_jsonb(array[ids[3],ids[1]]) and item->'mediaIds'=to_jsonb(ids[1:3]),
    'order and separate public choice');
  perform pg_temp.expect(finished->'chatMediaIds'=to_jsonb(array[ids[5],ids[4]]) and failed->'chatMediaIds'='[]'
    and rows_out::text not like '%'||ids[6]::text||'%' and rows_out::text not like '%sha256%'
    and rows_out::text not like '%.jpg%' and rows_out::text like '%Naredni test.%',
    'only own attached task photos on completed turn, no other owner, pending, digest or storage key');
  perform private.retire_media(ids[5]);
  set local role authenticated;
  fresh:=public.uskoci_read('account.page',receipt)->'rows';
  reset role;
  perform pg_temp.expect(fresh=rows_out,'stable snapshot');
  set local role authenticated;
  receipt:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  fresh:=public.uskoci_read('account.page',receipt)->'rows';
  reset role;
  perform pg_temp.expect(fresh::text not like '%'||ids[5]::text||'%'
    and fresh::text like '%'||ids[4]::text||'%','new snapshot omits detached photo');
end $check$;
