-- Failed task turns no longer expose their attachments. Only the database
-- can compare their ordered media with a subsequent attempt.
do $test$
declare
  actor uuid:=pg_temp.person('Mila');
  outsider uuid:=pg_temp.person('Uroš');
  draft uuid:=gen_random_uuid();
  a uuid:=gen_random_uuid();
  b uuid:=gen_random_uuid();
  photo1 uuid:=gen_random_uuid();
  photo2 uuid:=gen_random_uuid();
  mode text;
  caption text;
  files uuid[];
  old_files uuid[];
  turns jsonb;
  shared boolean;
  expect_match boolean;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version)
    values(draft,actor,'NEED','RS','ASK',2);
  for mode,caption in
    select scenario,body from unnest(array['plain','same','changed','different','reverse','removed','added','grant',
      'another version','other question','focus','succeeded','twice','separate']) scenario
      cross join unnest(array['Isto','']) body
    where body<>'' or scenario not in ('plain','added','removed')
  loop
    a:=gen_random_uuid();
    b:=gen_random_uuid();
    shared:=mode<>'grant';
    old_files:=case when mode in ('plain','added') then '{}'::uuid[]
      when mode='different' then array[photo1] else array[photo1,photo2] end;
    files:=case mode when 'removed' then '{}'::uuid[] when 'added' then array[photo1]
      when 'changed' then array[photo2] when 'different' then array[photo2]
      when 'reverse' then array[photo2,photo1] else old_files end;
    insert into private.turns(owner_id,request_id,draft_id,version,state,question,chat_media_digest,
        location_shared,started_at,finished_at)
      values(actor,a,draft,2,case when mode='succeeded' then 'DONE' else 'FAILED' end,caption,
        case when cardinality(old_files)>0 then extensions.digest(old_files::text,'sha256') end,
        shared,now()-interval '3 seconds',now()-interval '2 seconds');
    if mode='separate' then
      insert into private.turns(owner_id,request_id,draft_id,version,state,question,started_at)
        values(actor,gen_random_uuid(),draft,2,'FAILED','Usput',now()-interval '1 second');
    end if;
    insert into private.turns(owner_id,request_id,draft_id,version,state,question,chat_media_digest,
        location_shared,started_at,finished_at,answer,provider_reply,method,edit_focus)
      values(actor,b,draft,case when mode='another version' then 3 else 2 end,
        case when mode='twice' then 'FAILED' else 'DONE' end,
        case when mode='other question' then 'Izmena' else caption end,
        case when cardinality(files)>0 then extensions.digest(files::text,'sha256') end,
        true,now(),now(),case when mode<>'twice' then 'Koliko ih ima?' end,mode<>'twice','GEMINI',
        case when mode='focus' then '{"field":"people"}'::jsonb end);
    turns:=private.draft_view(actor,draft)->'turns';
    expect_match:=mode in ('plain','same','twice');
    if (turns->-1->>'repeatOf') is distinct from (case when expect_match then a::text end) or
       (turns->-1->>'requestId') is distinct from b::text or turns->0?'repeatOf' or
       jsonb_array_length(turns)<>(case when mode='separate' then 3 else 2 end) or
       turns::text ~* 'digest|sha256' or turns::text like '%'||photo1::text||'%'
       or turns::text like '%'||photo2::text||'%' then
      raise exception 'unverified repeated attempt: %, photo only %',mode,caption='';
    end if;
    if private.draft_view(outsider,draft) is not null then raise exception 'owner only'; end if;
    delete from private.turns where draft_id=draft;
  end loop;
end $test$;
