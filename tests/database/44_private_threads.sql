-- Exercise the public response against the same individual visibility
-- predicates that protect media. No live participants or permanent grants.
create function pg_temp.check_thread(viewer uuid,thread_id uuid) returns jsonb language plpgsql as $$
declare
  t private.threads:=(select k from private.threads k where k.id=thread_id);
  listing jsonb;
  detail jsonb;
  visible jsonb;
  card jsonb;
begin
  select item into listing from jsonb_array_elements(private.read_domain(viewer,'messages.list',
    jsonb_build_object('taskId',t.job_id))) item where item->>'id'=t.id::text;
  if not private.can_chat(viewer,t,false) then
    perform pg_temp.expect(listing is null,'denied conversation absent from inbox');
    begin
      perform private.read_domain(viewer,'messages.thread',jsonb_build_object('id',t.id));
      raise exception 'denied conversation opened';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
    return null;
  end if;
  detail:=private.read_domain(viewer,'messages.thread',jsonb_build_object('id',t.id));
  select coalesce(jsonb_agg(private.post_view(viewer,q) order by q.position desc),'[]') into visible
    from (select p.* from private.posts p where p.thread_id=t.id and private.post_allowed(viewer,t,p)
      order by p.position desc limit 40) q;
  card:=private.chat_card(viewer,t,false);
  perform pg_temp.expect(detail->'posts'=visible and (detail-array['posts','members'])=card-'members'
    and card->'last'=coalesce(visible->0,'null'::jsonb)
    and (case when visible='[]' then listing is null else listing=card end),
    'same latest visible message, author, receipts and permissions in detail and inbox');
  return detail;
end $$;

create function pg_temp.mask_thread(kind text,target uuid,subject uuid,peer uuid default null)
returns uuid language plpgsql as $$
declare
  staff uuid:=pg_temp.person('Kontrola');
  case_id uuid:=gen_random_uuid();
  event_id uuid:=gen_random_uuid();
  decision uuid:=gen_random_uuid();
begin
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(case_id,staff,'PRIVACY',kind,target,subject,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event_id,case_id,1,staff,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,case_id,event_id,staff,'ACCEPTED','PRIVACY','Provera skrivanja zapisa');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis,other_id)
    values(decision,subject,kind,target,'PRIVACY',peer);
  return decision;
end $$;

do $$
declare
  host uuid:=pg_temp.person('Dušanka');
  first_worker uuid:=pg_temp.person('Božidar','RS',true);
  second_worker uuid:=pg_temp.person('Zlata','RS',true);
  late_worker uuid:=pg_temp.person('Jovan','RS',true);
  newcomer uuid:=pg_temp.person('Danilo','RS',true);
  outsider uuid:=pg_temp.person('Statista');
  job uuid:=pg_temp.task(host,4);
  app uuid:=pg_temp.apply_for(first_worker,job);
  first_deal uuid:=pg_temp.pick(host,app);
  second_deal uuid:=pg_temp.pick(host,pg_temp.apply_for(second_worker,job));
  late_deal uuid;
  last_post uuid;
  detail jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.post_fields(uuid,private.posts,jsonb)','execute')
    and not has_function_privilege('service_role',
      'private.thread_fields(uuid,private.threads,private.jobs,uuid,jsonb,jsonb,integer,integer,integer,jsonb)','execute'),
    'projectors stay inaccessible to clients');
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',job,'text','Prvi dogovor ekipe'));
  late_deal:=pg_temp.pick(host,pg_temp.apply_for(late_worker,job));
  detail:=pg_temp.check_thread(late_worker,job);
  perform pg_temp.expect(detail->'posts'='[]' and detail->'last'='null' and detail->>'unread'='0',
    'joining after a post reveals neither content nor a preview or timestamp');
  update private.posts p set created_at=g.agreed_at from private.agreements g
    where g.id=late_deal and p.thread_id=job and p.position=1;
  perform pg_temp.expect(pg_temp.check_thread(late_worker,job)#>>'{last,position}'='1',
    'the exact joining instant is included');
  update private.posts p set created_at=g.agreed_at-interval '1 microsecond' from private.agreements g
    where g.id=late_deal and p.thread_id=job and p.position=1;
  perform private.write_domain(first_worker,'messages.send',jsonb_build_object('id',job,'text','Drugi dogovor ekipe'));
  perform private.write_domain(second_worker,'agreements.submit',jsonb_build_object('id',second_deal,'version',1,'confirm',true));
  perform private.write_domain(host,'agreements.confirm',jsonb_build_object('id',second_deal,'version',2,'confirm',true));
  update private.posts p set created_at=g.done_at from private.agreements g
    where g.id=second_deal and p.thread_id=job and p.position=2;
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',job,'text','Treći dogovor ekipe'));
  update private.posts p set created_at=g.done_at+interval '1 microsecond' from private.agreements g
    where g.id=second_deal and p.thread_id=job and p.position=3;
  perform pg_temp.pick(host,pg_temp.apply_for(newcomer,job));
  last_post:=(private.write_domain(newcomer,'messages.send',jsonb_build_object(
    'id',job,'text','Poruka novog člana'))->>'id')::uuid;
  detail:=pg_temp.check_thread(second_worker,job);
  perform pg_temp.expect(jsonb_array_length(detail->'posts')=2 and detail#>>'{last,position}'='2'
    and detail->>'writable'='false' and detail::text not like '%Danilo%' and detail::text not like '%Treći dogovor%',
    'completed worker retains only their interval, excluding subsequent members');
  detail:=pg_temp.check_thread(newcomer,job);
  perform pg_temp.expect(jsonb_array_length(detail->'posts')=1 and detail#>>'{last,position}'='4',
    'new member sees only their own first post');
  perform pg_temp.mask_thread('MESSAGE',last_post,newcomer);
  detail:=pg_temp.check_thread(newcomer,job);
  perform pg_temp.expect(detail->'posts'='[]' and detail->'last'='null','a hidden only post removes the preview');
  insert into private.blocks(by_user,blocked_user) values(late_worker,first_worker);
  detail:=pg_temp.check_thread(late_worker,job);
  perform pg_temp.expect(jsonb_array_length(detail->'posts')=1 and detail#>>'{last,position}'='3'
    and detail->>'unread'='1' and detail::text not like '%Božidar%','blocked author absent from group and unread count');
  update private.agreements set state='CANCELLED' where id=late_deal;
  perform pg_temp.expect(pg_temp.check_thread(late_worker,job) is null,'cancelled member loses all group history');
  perform pg_temp.expect(pg_temp.check_thread(outsider,job) is null and pg_temp.check_thread(outsider,app) is null,
    'outsider cannot query either conversation');
  perform pg_temp.mask_thread('AGREEMENT',first_deal,first_worker,host);
  perform pg_temp.expect(pg_temp.check_thread(first_worker,job) is null
    and pg_temp.check_thread(first_worker,app) is null and pg_temp.check_thread(host,app) is null,
    'agreement restrictions close group access for the worker and private access for both parties');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Ljuba');
  worker uuid:=pg_temp.person('Jana','RS',true);
  job uuid:=pg_temp.task(host);
  app uuid:=pg_temp.apply_for(worker,job);
  started timestamptz:=clock_timestamp()-interval '10 minutes';
  latest uuid;
  arg jsonb:=jsonb_build_object('taskId',job);
  detail jsonb;
  older jsonb;
begin
  insert into private.posts(thread_id,position,author_id,text_body,kind,created_at,hidden)
    select app,n,host,'Poruka '||n,'TEXT',started+n*interval '1 second',n=117 from generate_series(1,117) n;
  update private.threads set last_position=117,last_at=started+interval '117 seconds' where id=app;
  select p.id into latest from private.posts p where p.thread_id=app and p.position=116;
  perform pg_temp.mask_thread('MESSAGE',latest,host);
  detail:=pg_temp.check_thread(worker,app);
  perform pg_temp.expect(detail->>'unread'='100' and detail#>>'{last,position}'='115'
    and jsonb_array_length(detail->'posts')=40 and detail#>>'{posts,39,position}'='76',
    'unread cap, page size and two kinds of hidden posts');
  older:=private.read_domain(worker,'messages.thread',jsonb_build_object('id',app,'before',76));
  perform pg_temp.expect(older#>>'{posts,0,position}'='75' and older#>>'{posts,39,position}'='36'
    and older->'last'=detail->'last','older page does not replace the latest preview');
  perform pg_temp.expect(private.read_domain(worker,'messages.list',arg||jsonb_build_object(
    'beforeAt',detail#>>'{last,at}','beforeId',app))='[]','cursor uses the last visible timestamp only');
  perform private.write_domain(worker,'messages.seen',jsonb_build_object('id',app,'position',103));
  perform pg_temp.expect(pg_temp.check_thread(worker,app)->>'unread'='12'
    and pg_temp.check_thread(host,app)->>'otherReadThrough'='103','receipt counts only visible messages');
  perform pg_temp.expect(jsonb_array_length(private.read_domain(worker,'messages.list',
    arg||'{"query":"Љуба","unread":true}'))=1,'search for an allowed partner');
  perform pg_temp.mask_thread('PERSON',host,host);
  detail:=pg_temp.check_thread(worker,app);
  perform pg_temp.expect(detail#>'{partner,name}'='null' and detail#>'{last,author,name}'='null'
    and detail::text not like '%Ljuba%' and private.read_domain(worker,'messages.list',arg||'{"query":"Ljuba"}')='[]',
    'redacted names do not persist in the author lookup or search');
  perform pg_temp.mask_thread('TASK',job,host);
  detail:=pg_temp.check_thread(worker,app);
  perform pg_temp.expect(detail->>'title'='…' and detail->>'restricted'='true'
    and private.read_domain(worker,'messages.list',arg||'{"query":"Krečenje"}')='[]','hidden job title unavailable to search');
  update private.accounts set status='CLOSING' where id=host;
  detail:=pg_temp.check_thread(worker,app);
  perform pg_temp.expect(detail#>'{partner,id}'='null' and detail#>'{last,author,id}'='null'
    and detail#>'{posts,0,author,id}'='null' and detail->>'writable'='false',
    'account closure immediately anonymizes both summaries and history');
  insert into private.blocks(by_user,blocked_user) values(host,worker);
  perform pg_temp.expect(pg_temp.check_thread(worker,app) is null and pg_temp.check_thread(host,app) is null,
    'a later block takes effect on both sides immediately');
end $$;
