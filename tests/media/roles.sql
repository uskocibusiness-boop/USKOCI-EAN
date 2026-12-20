-- Run inside psql against a local database only. Synthetic rows never commit.
begin;
do $$
declare
  alice uuid := gen_random_uuid();
  bob uuid := gen_random_uuid();
  first_id uuid;
  second_id uuid;
  voice_id uuid;
  abandoned_id uuid;
  receipt jsonb;
  denied boolean;
  batch jsonb;
  img jsonb := jsonb_build_object('kind','AVATAR','mime','image/jpeg','bytes',128,'sha256',repeat('1',64));
begin
  if has_function_privilege('anon','public.uskoci_media_service(text,jsonb)','execute')
    or has_function_privilege('authenticated','public.uskoci_media_service(text,jsonb)','execute')
    or has_function_privilege('authenticated','gateway.media_service(text,jsonb)','execute')
    or not has_function_privilege('service_role','public.uskoci_media_service(text,jsonb)','execute')
    or has_table_privilege('authenticated','private.media','select')
    or not exists(select from storage.buckets where id='uskoci-media' and public=false)
    then raise exception 'Unexpected media grants'; end if;

  update private.markets set state='TRIAL',terms_version='media-proof',privacy_version='media-proof' where id='RS';
  insert into private.accounts(id,display_name,market,language) values
    (alice,'Media probe A','RS','sr-Latn'),(bob,'Media probe B','RS','sr-Latn');
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult) values
    (alice,'RS','sr-Latn','media-proof','media-proof',true),
    (bob,'RS','sr-Latn','media-proof','media-proof',true);
  receipt:=private.write_media(alice,'media.prepare',img);
  first_id:=(receipt->>'id')::uuid;
  if receipt is distinct from jsonb_build_object('id',first_id) then raise exception 'Receipt leaks material'; end if;
  if private.read_media(alice,'media.get',jsonb_build_object('mediaId',first_id))->>'state'<>'PENDING'
    then raise exception 'Expected pending'; end if;
  denied:=false;
  begin
    perform private.read_media(bob,'media.get',jsonb_build_object('mediaId',first_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Another account could read the pending file'; end if;
  denied:=false;
  begin
    perform private.attach_media(alice,first_id,'AVATAR');
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Attached an unverified file'; end if;
  denied:=false;
  begin
    perform gateway.media_service('accept',jsonb_build_object('mediaId',first_id,'sha256',repeat('1',64)));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Accepted a missing Storage object'; end if;
  -- Model only the verified post-upload state here. HTTP tests exercise actual Storage bytes.
  update private.media set state='READY' where id=first_id;
  denied:=false;
  begin perform private.attach_media(bob,first_id,'AVATAR');
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Cross-account attachment'; end if;
  denied:=false;
  begin perform private.attach_media(alice,first_id,'TASK_PHOTO');
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'File reused in a different domain'; end if;
  denied:=false;
  begin perform private.write_media(alice,'media.avatar',jsonb_build_object('mediaId',first_id,'version',1));
  exception when sqlstate 'P0001' then denied:=sqlerrm='PHOTO_REVIEW_REQUIRED'; end;
  if not denied then raise exception 'Unreviewed public avatar'; end if;
  -- Synthetic review fixtures only. The full guard and metering contract is in 56.
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
    from private.media m where m.id=first_id and m.owner_id=alice and m.state='READY';
  perform private.write_media(alice,'media.avatar',jsonb_build_object('mediaId',first_id,'version',1));
  denied:=false;
  begin perform private.attach_media(alice,first_id,'AVATAR');
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Attached one file twice'; end if;
  insert into private.blocks(by_user,blocked_user) values(alice,bob);
  denied:=false;
  begin perform private.read_media(bob,'media.get',jsonb_build_object('mediaId',first_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Blocked account could read'; end if;

  second_id:=(private.write_media(alice,'media.prepare',img)->>'id')::uuid;
  update private.media set state='READY' where id=second_id;
  denied:=false;
  begin
    perform private.write_media(alice,'media.avatar',jsonb_build_object('mediaId',second_id,'version',1));
  exception when sqlstate 'P0001' then denied:=sqlerrm='STALE'; end;
  if not denied then raise exception 'Stale profile replaced the current avatar'; end if;
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
    from private.media m where m.id=second_id and m.owner_id=alice and m.state='READY';
  perform private.write_media(alice,'media.avatar',jsonb_build_object('mediaId',second_id,'version',2));
  if not exists(select from private.accounts where id=alice and avatar_id=second_id and version=3)
    then raise exception 'Avatar replacement did not commit'; end if;
  denied:=false;
  begin perform private.read_media(alice,'media.get',jsonb_build_object('mediaId',first_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Old avatar remained readable'; end if;
  denied:=false;
  begin perform private.write_media(alice,'media.discard',jsonb_build_object('mediaId',second_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Discard removed an attached object'; end if;
  voice_id:=(private.write_media(alice,'media.prepare',
    img||jsonb_build_object('kind','MESSAGE_VOICE','mime','audio/mp4'))->>'id')::uuid;
  denied:=false;
  begin update private.media set state='READY',duration_ms=120001 where id=voice_id;
  exception when check_violation then denied:=true; end;
  if not denied then raise exception 'Accepted voice longer than two minutes'; end if;
  update private.media set state='READY',duration_ms=120000 where id=voice_id;
  perform private.write_media(alice,'media.discard',jsonb_build_object('mediaId',voice_id));

  abandoned_id:=(private.write_media(alice,'media.prepare',img)->>'id')::uuid;
  update private.media set expires_at=now()-interval '1 minute' where id=abandoned_id;
  denied:=false;
  begin perform private.read_media(alice,'media.get',jsonb_build_object('mediaId',abandoned_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Expired upload remained accessible'; end if;
  -- Restrict queue observations to our synthetic ids. No outside object is deleted.
  perform gateway.media_service('claim','{}');
  if not exists(select from private.media where id=abandoned_id and state='REMOVED' and purge_after>now())
    then raise exception 'No safe grace period'; end if;
  update private.media set purge_after=now()-interval '1 minute' where id=abandoned_id;
  select jsonb_agg(item) into batch from jsonb_array_elements(gateway.media_service('claim','{}')) item
    where item->>'path'=abandoned_id::text||'.jpg';
  if jsonb_array_length(batch) is distinct from 1 then raise exception 'Cleanup lease missing'; end if;
  if (gateway.media_service('purged',jsonb_build_object('batch',batch))->>'purged')::integer<>1
    or (gateway.media_service('purged',jsonb_build_object('batch',batch))->>'purged')::integer<>0
    then raise exception 'Cleanup lease can be replayed'; end if;
  if not exists(select from private.media where id=second_id and state='ATTACHED' and purge_after is null)
    then raise exception 'Cleanup affected attached object'; end if;
  update private.accounts set status='SUSPENDED' where id=alice;
  denied:=false;
  begin perform private.read_media(alice,'media.get',jsonb_build_object('mediaId',second_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='ACCOUNT_REQUIRED'; end;
  if not denied then raise exception 'Suspended user could read'; end if;
end $$;
rollback;
