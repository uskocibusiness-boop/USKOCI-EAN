-- Owner previews follow the first-submitted application queue, not team size.
do $$
declare
  host uuid:=pg_temp.person('Objavljivač');
  a uuid:=pg_temp.person('Ana','RS',true);
  b uuid:=pg_temp.person('Bojan','RS',true);
  c uuid:=pg_temp.person('Čedomir','RS',true);
  d uuid:=pg_temp.person('Dara','RS',true);
  visitor uuid:=pg_temp.person('Posetilac');
  task uuid:=pg_temp.task(host,3);
  photo uuid:=gen_random_uuid();
  aa uuid; bb uuid; cc uuid; dd uuid;
  card jsonb; faces jsonb; queue jsonb;
  body jsonb:=jsonb_build_object('taskId',task,'firstSubmitted',true,'omitWithdrawn',true,'pending',true);
begin
  card:=private.read_domain(host,'tasks.mine','{}')->0;
  perform pg_temp.expect(card->>'pending'='0' and not (card?'pendingApplicants'),'empty task has no preview');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,attached_at)
    values(photo,a,'AVATAR','image/jpeg',1500,repeat('a',64),'ATTACHED',now());
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,finished_at)
    values(a,gen_random_uuid(),photo,'AVATAR',repeat('a',64),private.photo_policy(),false,'ALLOW','OK',now());
  update private.accounts set avatar_id=photo where id=a;
  aa:=pg_temp.apply_for(a,task,2);
  card:=private.read_domain(host,'home.feed','{}')#>'{tasks,0}';
  perform pg_temp.expect(card->>'pending'='1' and card->'pendingApplicants'=jsonb_build_array(
    jsonb_build_object('initial','A','avatarId',photo)), 'one application even when covering two people');
  perform pg_temp.expect(private.read_domain(host,'media.get',jsonb_build_object('mediaId',photo))->>'kind'='AVATAR',
    'avatar uses existing media authorization');
  bb:=pg_temp.apply_for(b,task);
  cc:=pg_temp.apply_for(c,task);
  update private.applications set applied_at=now()-interval '5 minutes' where id=aa;
  update private.applications set applied_at=now()-interval '3 minutes' where id=bb;
  update private.applications set applied_at=now()-interval '2 minutes' where id=cc;
  card:=private.read_domain(host,'tasks.mine','{"active":true}')->0;
  faces:=card->'pendingApplicants';
  perform pg_temp.expect(card->>'pending'='3' and jsonb_array_length(faces)=3 and
    faces#>>'{0,initial}'='A' and faces#>>'{1,initial}'='B' and faces#>>'{2,initial}'='Č',
    'queue order and non-ASCII initials');
  dd:=pg_temp.apply_for(d,task);
  card:=private.read_domain(host,'home.feed','{}')#>'{tasks,0}';
  perform pg_temp.expect(card->>'pending'='4' and card->'pendingApplicants'=faces,'only the first three');
  queue:=private.read_domain(host,'applications.list',body);
  perform pg_temp.expect(jsonb_array_length(queue)=4 and queue#>>'{0,id}'=aa::text and queue#>>'{2,id}'=cc::text,
    'queue and preview agree');
  card:=private.read_domain(visitor,'tasks.get',jsonb_build_object('id',task));
  perform pg_temp.expect(not (card?'pendingApplicants') and card->>'pending' is null,'visitor never sees applicants');
  perform pg_temp.expect(not (private.read_domain(a,'applications.mine','{}')#>'{0,task}'?'pendingApplicants')
    and not (private.read_domain(host,'tasks.get',jsonb_build_object('id',task))?'pendingApplicants'),
    'no preview in nested application or detail');
  photo:=gen_random_uuid();
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,attached_at)
    values(photo,a,'AVATAR','image/jpeg',300000,repeat('b',64),'ATTACHED',now());
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,finished_at)
    values(a,gen_random_uuid(),photo,'AVATAR',repeat('b',64),private.photo_policy(),false,'ALLOW','OK',now());
  update private.accounts set avatar_id=photo where id=a;
  faces:=private.read_domain(host,'tasks.mine','{}')#>'{0,pendingApplicants}';
  perform pg_temp.expect(faces->0='{"initial":"A","avatarId":null}'::jsonb,'no large image for a small preview');
  update private.acceptances set terms_version='trial.older' where user_id=a;
  faces:=private.read_domain(host,'tasks.mine','{}')#>'{0,pendingApplicants}';
  perform pg_temp.expect(faces->0='{"initial":null,"avatarId":null}'::jsonb,'redacted peer has a neutral placeholder');
  update private.acceptances set terms_version='trial.1' where user_id=a;
  perform private.write_domain(a,'applications.withdraw',jsonb_build_object('id',aa,'version',1));
  card:=private.read_domain(host,'tasks.mine','{}')->0;
  perform pg_temp.expect(card->>'pending'='3' and card#>>'{pendingApplicants,0,initial}'='B'
    and card#>>'{pendingApplicants,2,initial}'='D','withdrawal removed before the limit');
  insert into private.blocks(by_user,blocked_user) values(b,host);
  card:=private.read_domain(host,'tasks.mine','{}')->0;
  perform pg_temp.expect(card->>'pending'='2' and card#>>'{pendingApplicants,0,initial}'='Č','block drops applicant');
  update private.accounts set status='CLOSING' where id=c;
  card:=private.read_domain(host,'tasks.mine','{}')->0;
  perform pg_temp.expect(card->>'pending'='1' and card#>>'{pendingApplicants,0,initial}'='D' and
    jsonb_array_length(private.read_domain(host,'applications.list',body))=1,'closing account is not counted');
  perform pg_temp.pick(host,dd);
  card:=private.read_domain(host,'tasks.mine','{}')->0;
  perform pg_temp.expect(card->>'pending'='0' and not (card?'pendingApplicants') and card->>'free'='2',
    'selection updates free places and pending separately');
  update private.accounts set status='ACTIVE' where id=c;
  update private.accounts set status='SUSPENDED' where id=c;
  perform pg_temp.expect((select state='EXPIRED' from private.applications where id=cc)
    and not ((private.read_domain(host,'tasks.mine','{}')->0)?'pendingApplicants'),'suspension expires application');
  perform pg_temp.apply_for(pg_temp.person('Ema','RS',true),task);
  update private.jobs set published_at=now()-interval '1 day',ends_at=now()-interval '1 second' where id=task;
  card:=private.read_domain(host,'tasks.mine','{}')->0;
  perform pg_temp.expect(card->>'pending'='0' and not (card?'pendingApplicants'),'expired job shows no applicants');
end $$;
