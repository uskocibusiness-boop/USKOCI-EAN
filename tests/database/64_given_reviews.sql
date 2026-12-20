-- Transaction-only fixture 00. Simulated participants use the public read
-- contract, including the same authentication and role checks as the app.
create function pg_temp.review_member(member_id uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.review_denied(body jsonb,expected text) returns void language plpgsql as $$
begin
  perform public.uskoci_read('agreements.reviews',body);
  raise exception 'Unexpected review access';
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;
create function pg_temp.review_step(member_id uuid,gid uuid,action text,note text default null) returns void
language plpgsql as $$
begin
  perform private.write_domain(member_id,'agreements.'||action,jsonb_build_object(
    'id',gid,'version',(select version from private.agreements where id=gid),
    'confirm',true,'detail',note,'score',case when action='review' then 5 end));
end $$;
grant execute on function pg_temp.review_member(uuid,uuid),pg_temp.review_denied(jsonb,text),
  pg_temp.expect(boolean,text) to authenticated;

do $$
declare
  host uuid:=pg_temp.person('Jovan');
  first_worker uuid:=pg_temp.person('Neda','RS',true);
  second_worker uuid:=pg_temp.person('Lena','RS',true);
  observer uuid:=pg_temp.person('Stefan');
  task uuid:=pg_temp.task(host,2);
  a uuid:=pg_temp.pick(host,pg_temp.apply_for(first_worker,task));
  b uuid:=pg_temp.pick(host,pg_temp.apply_for(second_worker,task));
  sh uuid:=gen_random_uuid(); sw uuid:=gen_random_uuid(); so uuid:=gen_random_uuid();
  given jsonb:=jsonb_build_object('id',host,'direction','GIVEN');
  received jsonb:=jsonb_build_object('id',first_worker);
  page jsonb; later jsonb;
begin
  insert into auth.users(id,email,email_confirmed_at)
    select x,x::text||'@uskoci.test',now() from unnest(array[host,first_worker,observer]) x;
  insert into auth.sessions(id,user_id) values(sh,host),(sw,first_worker),(so,observer);
  perform pg_temp.review_step(first_worker,a,'submit');
  perform pg_temp.review_step(host,a,'confirm');
  perform pg_temp.review_step(second_worker,b,'submit');
  perform pg_temp.review_step(host,b,'confirm');
  perform pg_temp.review_step(host,a,'review','Odlična saradnja');

  set local role authenticated;
  perform pg_temp.review_member(host,sh);
  page:=public.uskoci_read('agreements.reviews',given);
  perform pg_temp.expect(page->>'direction'='GIVEN' and jsonb_array_length(page->'items')=1
    and page#>>'{items,0,recipient,id}'=first_worker::text and page#>>'{items,0,recipient,name}'='Neda'
    and page#>>'{items,0,comment}'='Odlična saradnja' and page#>'{items,0,published}'='false'
    and (page#>'{items,0,recipient}')-array['id','name','avatarId']='{}'
    and (page#>'{items,0}')-array['agreementId','recipient','score','comment','at','published']='{}',
    'the author can identify the recipient without additional personal or agreement information');
  perform pg_temp.expect(public.uskoci_read('agreements.reviews',received)->'items'='[]',
    'a pending rating is absent even from a received list opened by its author');
  perform pg_temp.review_denied(given||'{"direction":"OTHER"}','INVALID_INPUT');
  perform pg_temp.review_member(first_worker,sw);
  perform pg_temp.review_denied(given,'UNAVAILABLE');
  perform pg_temp.expect(public.uskoci_read('agreements.reviews',received||'{"direction":"RECEIVED"}')->'items'='[]',
    'no reciprocal hint before publication');
  perform pg_temp.review_member(observer,so);
  perform pg_temp.review_denied(given||jsonb_build_object('authorId',host),'UNAVAILABLE');
  reset role;

  perform pg_temp.review_step(first_worker,a,'review','Sve po dogovoru');
  perform pg_temp.review_step(host,b,'review','Veoma uredno');
  -- Reviews share now() inside the test transaction. The second cursor key
  -- must still let both entries through exactly once.
  set local role authenticated;
  perform pg_temp.review_member(host,sh);
  page:=public.uskoci_read('agreements.reviews',given||'{"limit":1}');
  later:=public.uskoci_read('agreements.reviews',given||jsonb_build_object('limit',1,
    'before',page#>>'{items,0,at}','beforeId',page#>>'{items,0,agreementId}'));
  perform pg_temp.expect(jsonb_array_length(page->'items')=1 and jsonb_array_length(later->'items')=1
    and page#>>'{items,0,agreementId}'=greatest(a,b)::text and later#>>'{items,0,agreementId}'=least(a,b)::text,
    'stable cursor for given reviews with equal timestamps');
  page:=public.uskoci_read('agreements.reviews',given);
  perform pg_temp.expect(exists(select from jsonb_array_elements(page->'items') x
    where x->>'agreementId'=a::text and x->'published'='true')
    and page::text not like '%Sve po dogovoru%','a given page never mixes in the other opinion');
  perform pg_temp.review_member(first_worker,sw);
  page:=public.uskoci_read('agreements.reviews',received||'{"direction":"GIVEN"}');
  perform pg_temp.expect(page#>>'{items,0,recipient,name}'='Jovan' and page#>>'{items,0,comment}'='Sve po dogovoru',
    'the worker can also view the recipient of their own review');
  perform pg_temp.review_member(observer,so);
  page:=public.uskoci_read('agreements.reviews',received);
  perform pg_temp.expect(page#>>'{items,0,author,id}'=host::text and page#>>'{items,0,comment}'='Odlična saradnja',
    'published received reviews remain readable via the original contract');
  perform pg_temp.review_denied(given,'UNAVAILABLE');
  reset role;

  insert into private.blocks(by_user,blocked_user) values(first_worker,host);
  page:=private.read_domain(host,'agreements.reviews',given||'{"limit":1}');
  perform pg_temp.expect(page#>>'{items,0,recipient,id}'=second_worker::text
    and private.read_domain(first_worker,'agreements.reviews',received||'{"direction":"GIVEN"}')->'items'='[]',
    'inaccessible recipients are removed in both directions before pagination');
  update private.accounts set status='SUSPENDED' where id=second_worker;
  perform pg_temp.expect(private.read_domain(host,'agreements.reviews',given)->'items'='[]',
    'a disabled recipient cannot be identified');
  update private.accounts set status='ACTIVE' where id=second_worker;
  update private.reviews set hidden=true where agreement_id=b and author_id=host;
  perform pg_temp.expect(private.read_domain(host,'agreements.reviews',given)->'items'='[]',
    'suppressed reviews cannot be recovered through a different list');
end $$;
