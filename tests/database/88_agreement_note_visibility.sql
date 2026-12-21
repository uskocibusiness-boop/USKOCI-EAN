-- A contact restriction can disappear without a new agreement version.
-- Exercise the same client API as both the legacy and the explicit-choice UI.
create function pg_temp.note_session(person uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',person,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.note_session(uuid,uuid) to authenticated;

do $$
declare
  host uuid:=pg_temp.person('Autor');
  worker uuid:=pg_temp.person('Izvršilac','RS',true);
  sh uuid:=gen_random_uuid(); sw uuid:=gen_random_uuid();
  task uuid:=pg_temp.task(host);
  legacy uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,task));
  active uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  mutual uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  blocked uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  args jsonb; result jsonb; card jsonb; request_id uuid:=gen_random_uuid();
begin
  insert into auth.users(id,email_confirmed_at) values(host,now()),(worker,now());
  insert into auth.sessions(id,user_id) values(sh,host),(sw,worker);
  set local role authenticated;
  perform pg_temp.note_session(host,sh);
  perform public.uskoci_commit('account.block',jsonb_build_object('userId',worker),gen_random_uuid());
  perform pg_temp.note_session(worker,sw);
  card:=public.uskoci_read('agreements.get',jsonb_build_object('id',legacy));
  perform pg_temp.expect(card->>'restricted'='true','legacy form was opened with a privacy notice');
  args:=jsonb_build_object('id',legacy,'version',card->'version','confirm',true,'detail','Privatna beleška');
  perform pg_temp.note_session(host,sh);
  perform public.uskoci_commit('account.unblock',jsonb_build_object('userId',worker),gen_random_uuid());
  perform pg_temp.note_session(worker,sw);
  result:=public.uskoci_commit('agreements.cancel',args,request_id);
  perform pg_temp.expect(result->>'state'='CANCELLED' and
    public.uskoci_commit('agreements.cancel',args,request_id)=result,'legacy action and its replay still work');
  card:=public.uskoci_read('agreements.get',jsonb_build_object('id',legacy));
  perform pg_temp.expect(card#>>'{cancellation,reason}'='Privatna beleška'
    and card#>>'{events,-1,detail}'='Privatna beleška','the author retains the note');
  perform pg_temp.note_session(host,sh);
  card:=public.uskoci_read('agreements.get',jsonb_build_object('id',legacy));
  perform pg_temp.expect(card->>'restricted'='false' and card->>'state'='CANCELLED'
    and card::text not like '%Privatna beleška%'
    and public.uskoci_read('agreements.list',jsonb_build_object('taskId',task))::text not like '%Privatna beleška%',
    'a restored connection never makes a legacy note visible to the other party');

  perform public.uskoci_commit('agreements.object',jsonb_build_object('id',active,'version',1,'confirm',true,
    'shareDetail',false,'detail','Privatna primedba'),gen_random_uuid());
  perform pg_temp.note_session(worker,sw);
  card:=public.uskoci_read('agreements.get',jsonb_build_object('id',active));
  perform pg_temp.expect(card->>'state'='PROBLEM' and card->>'submittedAt' is null
    and card::text not like '%Privatna primedba%','first objection has no prior submission or shared text');
  perform public.uskoci_commit('agreements.submit',jsonb_build_object('id',active,'version',2,'confirm',true,
    'shareDetail',true,'detail','Dogovorena dopuna'),gen_random_uuid());
  perform pg_temp.note_session(host,sh);
  card:=public.uskoci_read('agreements.get',jsonb_build_object('id',active));
  perform pg_temp.expect(card#>>'{events,-1,detail}'='Dogovorena dopuna'
    and card->>'dueAt' is null,'a shared note is visible without restarting automatic completion');
  perform public.uskoci_commit('agreements.confirm',jsonb_build_object('id',active,'version',3,'confirm',true),
    gen_random_uuid());
  perform public.uskoci_commit('agreements.review',jsonb_build_object('id',active,'version',4,'confirm',true,
    'score',5,'detail','Uredno završeno'),gen_random_uuid());
  perform pg_temp.note_session(worker,sw);
  perform public.uskoci_commit('agreements.review',jsonb_build_object('id',active,'version',4,'confirm',true,
    'score',4),gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('agreements.get',jsonb_build_object('id',active))->'reviews'
    @> '[{"comment":"Uredno završeno","published":true}]','review publication is independent of private notes');

  perform public.uskoci_commit('agreements.propose',jsonb_build_object('id',mutual,'version',1,'confirm',true,
    'shareDetail','true'::text,'detail','Privatni predlog'),gen_random_uuid());
  perform pg_temp.note_session(host,sh);
  perform public.uskoci_commit('agreements.accept',jsonb_build_object('id',mutual,'version',2,'confirm',true),
    gen_random_uuid());
  card:=public.uskoci_read('agreements.get',jsonb_build_object('id',mutual));
  perform pg_temp.expect(card#>>'{cancellation,kind}'='MUTUAL' and card::text not like '%Privatni predlog%',
    'a string cannot opt in, even after the proposal is accepted');

  perform public.uskoci_commit('account.block',jsonb_build_object('userId',worker),gen_random_uuid());
  perform pg_temp.note_session(worker,sw);
  perform public.uskoci_commit('agreements.cancel',jsonb_build_object('id',blocked,'version',1,'confirm',true,
    'shareDetail',true,'detail','Privatna napomena'),gen_random_uuid());
  perform pg_temp.note_session(host,sh);
  perform public.uskoci_commit('account.unblock',jsonb_build_object('userId',worker),gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('agreements.get',jsonb_build_object('id',blocked))::text
    not like '%Privatna napomena%','server checks contact again regardless of the client choice');
  reset role;
  perform pg_temp.expect(not exists(select from private.own_records(host) r where r.data::text like '%Privatna beleška%')
    and not exists(select from private.alert_events e where e.data::text like '%Privatna beleška%'),
    'neither a counterpart export nor an alert contains the legacy note');
end $$;
