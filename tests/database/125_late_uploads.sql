-- Rollback only. Synthetic local Storage metadata mirrors an HTTP upload
-- completed after the previous deletion was already acknowledged.
do $test$
declare u uuid:=pg_temp.person('Proba'); file_id uuid; object_name text; batch jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('anon','private.rs_late_upload()','execute')
    and not has_function_privilege('authenticated','private.rs_late_upload()','execute'),
    'private late file recheck');
  insert into private.rs_worker_routes(lane,project_ref,enabled) values('maintenance',repeat('a',20),false);
  insert into private.media(id,owner_id,kind,mime,state,expires_at,purged_at)
    select ('00000000-0000-4400-8000-'||lpad(i::text,12,'0'))::uuid,u,'MESSAGE_PHOTO','image/jpeg',
      'REMOVED',now()-interval '2 days',now()-interval '1 day' from generate_series(1,260) i;
  select id,object_path into strict file_id,object_name from private.media where owner_id=u order by id desc limit 1;
  insert into storage.objects(bucket_id,name,owner_id) values('uskoci-media',object_name,u::text);
  perform pg_temp.expect(not private.rs_late_upload(),'disabled lane cannot do any work');
  update private.rs_worker_routes set enabled=true where lane='maintenance';
  perform pg_temp.expect(not private.rs_late_upload(),'bounded first page');
  perform pg_temp.expect((select media_after is not null and media_after<file_id from private.rs_worker_routes
    where lane='maintenance'),'position recorded');
  perform pg_temp.expect(private.rs_work_due('maintenance',clock_timestamp()),'late object wakes even without other work');
  perform pg_temp.expect(private.rs_late_upload() and (select media_after is not null
    from private.rs_worker_routes where lane='maintenance'),'failed signal can find the same file again');
  batch:=gateway.media_service('claim','{}');
  perform pg_temp.expect(exists(select from jsonb_array_elements(batch) x where x->>'path'=object_name)
    and (select purged_at is null and purge_token is not null from private.media where id=file_id),
    'usual claim handles the late file');
  perform pg_temp.expect(not private.rs_late_upload(),'an active lease never wakes twice');
  perform pg_temp.expect((select media_after is null from private.rs_worker_routes where lane='maintenance'),
    'last page wraps back once claimed');
  perform pg_temp.expect(not private.rs_late_upload(),'first page remains idle');
end $test$;
