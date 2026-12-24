-- The private choice must survive a fresh begin even when no biography is
-- published. This uses the same worker result shape as the interview decoder.
do $$
declare
  actor_id uuid:=pg_temp.person('Mila');
  viewer uuid:=pg_temp.person('Nina');
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  packet jsonb; result jsonb; reply jsonb; profile jsonb; i integer;
  service jsonb:='{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika",
    "modes":["REMOTE"],"capacity":"PRIVATE"}';
  skipped jsonb:=jsonb_build_object('services',jsonb_build_array(service),'intent','OFFER','bioSkipped',true);
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor_id,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=65536,
    day_tokens=null,user_day_tokens=null where singleton;
  for i in 0..1 loop
    packet:=jsonb_build_object('draftId',draft,'requestId',gen_random_uuid());
    reply:=public.uskoci_interview_step(actor_id,sid,'begin',packet||jsonb_build_object(
      'role','WORKER','version',i,'text',case when i=0 then 'Držim časove engleskog na daljinu. Bez opisa.'
        else 'Želim da pregledam profil.' end));
    perform pg_temp.expect(reply->>'state'='ACQUIRED' and (i=0 or reply->'facts'=skipped),
      'new worker input carries the explicit decision');
    perform pg_temp.expect(public.uskoci_interview_step(actor_id,sid,'reserve',packet||
      '{"model":"gemini-fixture","reserve":42000}')->>'allowed'='true','reserved once');
    result:=jsonb_build_object('source','GEMINI','status','READY','reply','Pogledajte profil.',
      'facts',skipped,'missing','[]'::jsonb,'usage','{"promptTokenCount":7500,"candidatesTokenCount":122,
        "thoughtsTokenCount":14,"totalTokenCount":7636}'::jsonb);
    reply:=public.uskoci_interview_step(actor_id,sid,'finish',packet||jsonb_build_object('includeDraft',true,'result',result));
    perform pg_temp.expect(reply->>'state'='DONE' and reply#>'{draft,facts}'=skipped
      and private.read_domain(actor_id,'drafts.get',jsonb_build_object('id',draft))->'facts'=skipped,
      'saved owner draft keeps only the intended facts');
  end loop;
  perform private.write_domain(actor_id,'work.accept',
    jsonb_build_object('draftId',draft,'version',2,'profileVersion',0,'confirmCapacity',true));
  profile:=private.read_domain(viewer,'work.profile',jsonb_build_object('userId',actor_id));
  perform pg_temp.expect(profile->'services' is not null and profile->>'bio' is null
    and strpos(profile::text,'bioSkipped')=0 and strpos(profile::text,'bioSuggestion')=0
    and (select active and bio is null from private.work_profiles where user_id=actor_id),
    'no biography or private decisions visible on the active profile');
end $$;
