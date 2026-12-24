-- Optional samples are selected separately. Fixtures never use a real image or a provider.
create function pg_temp.gallery_save(actor uuid, payload jsonb, reason text) returns void language plpgsql as $$
begin
  perform private.write_domain(actor,'work.photos',payload);
  raise exception 'Unexpected save for %',reason;
exception when raise_exception then if sqlerrm<>reason then raise; end if;
end $$;

do $$
declare
  painter uuid:=pg_temp.person('Tamara','RS',true);
  customer uuid:=pg_temp.person('Emil');
  other_id uuid:=pg_temp.person('Mina','RS',true);
  sid uuid:=gen_random_uuid();
  req uuid:=gen_random_uuid();
  ids uuid[]:=array(select gen_random_uuid() from generate_series(1,12));
  ref jsonb:=jsonb_build_object('userId',painter);
  call_body jsonb:='{"version":1,"previousIds":[],"mediaIds":[],"confirm":true}';
  saved jsonb;
  replayed jsonb;
  current_list jsonb;
  snap jsonb;
  started jsonb;
  public_page jsonb;
  fail_id uuid;
  draft_id uuid;
begin
  insert into auth.users(id,email_confirmed_at) values(painter,now());
  insert into auth.sessions(id,user_id) values(sid,painter);
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    select x.id,case when n=8 then other_id else painter end,
      case n when 9 then 'MESSAGE_PHOTO' when 10 then 'AVATAR' else 'TASK_PHOTO' end,
      'image/jpeg',768,repeat('c',64),'READY' from unnest(ids) with ordinality x(id,n);
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select f.owner_id,gen_random_uuid(),f.id,f.kind,f.sha256,private.photo_policy(),'ALLOW','OK',now()
      from private.media f where f.id=any(ids) and f.id not in (ids[9],ids[11]);
  perform private.attach_media(painter,ids[12],'TASK_PHOTO');
  perform pg_temp.expect(not has_function_privilege('authenticated','private.work_photo_ids(uuid,uuid[])','execute')
    and not has_function_privilege('anon','private.work_photo_ids(uuid,uuid[])','execute')
    and not has_function_privilege('service_role','private.work_photo_ids(uuid,uuid[])','execute'),
    'gallery stays in the private profile path');
  public_page:=private.read_domain(customer,'work.person',ref);
  perform pg_temp.expect(not (public_page->'work'?'photoIds'),'legacy projection with no pictures');
  perform pg_temp.gallery_save(customer,call_body,'STALE');
  perform pg_temp.gallery_save(painter,call_body-'confirm','INVALID_INPUT');
  perform pg_temp.gallery_save(painter,call_body||'{"confirm":"true"}','INVALID_INPUT');
  perform pg_temp.gallery_save(painter,call_body-'mediaIds','INVALID_INPUT');
  perform pg_temp.gallery_save(painter,call_body||'{"mediaIds":null}','INVALID_INPUT');
  perform pg_temp.gallery_save(painter,call_body||'{"mediaIds":[null]}','INVALID_INPUT');
  perform pg_temp.gallery_save(painter,call_body||jsonb_build_object('mediaIds',ids[1:7]),'INVALID_INPUT');
  perform pg_temp.gallery_save(painter,call_body||jsonb_build_object('mediaIds',array[ids[1],ids[1]]),'INVALID_INPUT');
  foreach fail_id in array array[ids[8],ids[9],ids[10],ids[12]] loop
    perform pg_temp.gallery_save(painter,call_body||jsonb_build_object('mediaIds',array[ids[1],fail_id]),'UNAVAILABLE');
  end loop;
  perform pg_temp.gallery_save(painter,call_body||jsonb_build_object('mediaIds',array[ids[1],ids[11]]),'PHOTO_REVIEW_REQUIRED');
  perform pg_temp.expect((select count(*)=11 from private.media where id=any(ids) and state='READY'),
    'failed batches preserve uploads');
  started:=private.write_domain(painter,'work.edit','{"version":1}');
  draft_id:=(started->>'id')::uuid;
  call_body:=call_body||jsonb_build_object('mediaIds',ids[1:6]);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',painter,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  saved:=public.uskoci_commit('work.photos',call_body,req);
  replayed:=public.uskoci_commit('work.photos',call_body,req);
  current_list:=public.uskoci_read('work.profile');
  reset role;
  perform pg_temp.expect(saved=jsonb_build_object('id',painter,'version',1,'photoIds',ids[1:6])
    and replayed=saved,'ordered gallery and receipt replay');
  perform pg_temp.expect(current_list->'photoIds'=saved->'photoIds','owner editor');
  perform pg_temp.expect(not (private.work_view(painter,painter)?'photoIds')
    and not (select facts?'photoIds' from private.drafts where id=draft_id)
    and (select version=1 from private.work_profiles where user_id=painter),'separate from conversation and version');
  perform pg_temp.gallery_save(painter,call_body,'STALE');
  perform pg_temp.expect((select data->'photoIds'=saved->'photoIds' from private.own_records(painter) where kind='WORK_PROFILE'),
    'owner export includes sample IDs');
  snap:=private.support_material('PERSON',painter,painter);
  perform pg_temp.expect(snap->'media'=saved->'photoIds','report covers visible work');
  public_page:=private.read_domain(customer,'work.person',ref);
  perform pg_temp.expect(public_page#>'{work,photoIds}'=saved->'photoIds'
      and not ((public_page->'work') ?| array['excludedServiceIds','radiusKm','territories','userId'])
      and public_page#>'{work,services}'='[]'::jsonb and public_page#>'{work,areas}'='[]'::jsonb,
    'public view shows only an active selection');
  perform pg_temp.expect(private.read_domain(customer,'media.get',jsonb_build_object('mediaId',ids[3]))->>'state'='ATTACHED'
    and not private.media_visible(customer,ids[12]),'owner decides which uploaded files are public');
  update private.photo_reviews set policy='photo.old' where media_id=ids[3];
  perform pg_temp.expect(not private.media_visible(customer,ids[3])
    and jsonb_array_length(private.read_domain(customer,'work.person',ref)#>'{work,photoIds}')=5
    and jsonb_array_length(private.read_domain(painter,'work.person',ref)#>'{work,photoIds}')=5
    and jsonb_array_length(private.read_domain(painter,'work.profile','{}')->'photoIds')=6,
    'old decision hidden in both public views but owner can still remove it');
  update private.photo_reviews set policy=private.photo_policy() where media_id=ids[3];
  insert into private.blocks(by_user,blocked_user) values(customer,painter);
  perform pg_temp.expect(not private.media_visible(customer,ids[2]),'block applies to work photos');
  delete from private.blocks where by_user=customer and blocked_user=painter;
  current_list:=jsonb_build_object('version',1,'previousIds',ids[1:6],'mediaIds',array[ids[5],ids[2],ids[7]],'confirm',true);
  saved:=private.write_domain(painter,'work.photos',current_list);
  perform pg_temp.expect(saved->'photoIds'=current_list->'mediaIds' and not private.media_visible(customer,ids[1])
    and (select count(*)=4 from private.media where id=any(ids[1:6]) and state='REMOVED')
    and private.media_visible(customer,ids[7]),'replacement, removal and order');
  perform private.write_domain(painter,'work.pause','{"version":1}');
  perform pg_temp.expect(not private.media_visible(customer,ids[2]) and private.media_visible(painter,ids[2])
    and private.read_domain(customer,'work.person',ref)->'work'='null'::jsonb
    and private.support_material('PERSON',painter,painter)->'media'='[]'::jsonb
    and not (private.read_domain(painter,'work.person',ref)->'work'?'photoIds'),
    'paused state hides photo IDs and bytes from viewers');
  current_list:=jsonb_build_object('version',1,'previousIds',saved->'photoIds','mediaIds',array[ids[2]],'confirm',true);
  perform pg_temp.gallery_save(painter,current_list,'STALE');
  perform private.write_domain(painter,'work.photos',current_list||'{"version":2}');
  perform pg_temp.expect(not private.media_visible(customer,ids[2]),'saving while paused does not publish');
  begin
    perform private.write_domain(painter,'work.resume','{"version":2,"confirmCapacity":true,"previousIds":[]}');
    raise exception 'Unexpected resume on stale gallery';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  perform private.write_domain(painter,'work.resume',jsonb_build_object('version',2,'confirmCapacity',true,
    'previousIds',array[ids[2]]));
  perform pg_temp.expect(private.media_visible(customer,ids[2])
    and not private.media_visible(customer,ids[7]),'resume publishes only retained photos');
  perform private.write_domain(painter,'work.photos',
    jsonb_build_object('version',3,'previousIds',array[ids[2]],'mediaIds','[]'::jsonb,'confirm',true));
  perform pg_temp.expect(not private.media_visible(customer,ids[2])
    and not (private.read_domain(painter,'work.profile','{}')?'photoIds')
    and not (private.read_domain(customer,'work.person',ref)->'work'?'photoIds'),
    'last sample removed without changing the profile');
  perform private.write_domain(other_id,'work.photos',
    jsonb_build_object('version',1,'previousIds','[]'::jsonb,'mediaIds',array[ids[8]],'confirm',true));
  insert into auth.users(id,email_confirmed_at) values(other_id,now());
  sid:=gen_random_uuid();
  insert into auth.sessions(id,user_id) values(sid,other_id);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',other_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  set local role authenticated;
  perform public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  reset role;
  perform pg_temp.expect(not private.media_visible(customer,ids[8])
    and (select state='REMOVED' from private.media where id=ids[8]),'closure retires work samples');
end $$;
