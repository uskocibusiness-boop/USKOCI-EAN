-- Run after tests/database/00_fixture.sql in the same rollback-only transaction.
-- The optional field belongs solely to the owner's list for one task.
do $$
declare
  host uuid:=pg_temp.person('Objavljivač');
  first_worker uuid:=pg_temp.person('Anica','RS',true);
  second_worker uuid:=pg_temp.person('Boris','RS',true);
  silent_worker uuid:=pg_temp.person('Ceca','RS',true);
  job_key uuid:=pg_temp.task(host,4);
  note_a text:='Mogu u ponedeljak. Nosim svoj alat.';
  note_b text:='Odgovara mi utorak.';
  app_a uuid:=pg_temp.apply_for(first_worker,job_key,2,jsonb_build_object('note',note_a));
  deal_a uuid:=pg_temp.pick(host,app_a);
  app_b uuid:=pg_temp.apply_for(second_worker,job_key,1,jsonb_build_object('note',note_b,'capacity','BUSINESS'));
  deal_b uuid:=pg_temp.pick(host,app_b,'{"capacity":"BUSINESS"}');
  deal_c uuid:=pg_temp.pick(host,pg_temp.apply_for(silent_worker,job_key));
  opt jsonb:='{"withApplicationNote":true}';
  args jsonb:=jsonb_build_object('taskId',job_key);
  target jsonb:=args||opt;
  ref_a jsonb:=jsonb_build_object('id',app_a);
  ref_b jsonb:=jsonb_build_object('id',app_b);
  legacy jsonb; cards jsonb; first_page jsonb; rest jsonb; payload jsonb;
  item jsonb; done_card jsonb; cancelled_card jsonb;
  notices int;
begin
  select count(*) into notices from private.alert_events where recipient_id in (host,first_worker,second_worker,silent_worker);
  legacy:=private.read_domain(host,'agreements.list',args);
  cards:=private.read_domain(host,'agreements.list',target);
  perform pg_temp.expect(jsonb_array_length(cards)=3 and legacy=(
    select jsonb_agg(r.card-'applicationNote' order by r.pos)
      from jsonb_array_elements(cards) with ordinality r(card,pos)),
    'original order, covers, amounts, identities and all other fields survive unchanged');
  select r.card into item from jsonb_array_elements(cards) r(card) where r.card->>'id'=deal_a::text;
  perform pg_temp.expect(item#>>'{person,id}'=first_worker::text and item->>'applicationId'=app_a::text
    and item @> '{"owner":true,"restricted":false,"covers":2,"capacity":"PRIVATE"}'
    and item->>'applicationNote'=note_a
    and item->'applicationNote'=private.read_domain(host,'applications.get',ref_a)->'note',
    'original complete text belongs to the selected worker covering two places');
  select r.card into item from jsonb_array_elements(cards) r(card) where r.card->>'id'=deal_b::text;
  perform pg_temp.expect(item#>>'{person,id}'=second_worker::text and item->>'applicationId'=app_b::text
    and item @> '{"owner":true,"restricted":false,"covers":1,"capacity":"BUSINESS"}'
    and item->>'applicationNote'=note_b
    and item->'applicationNote'=private.read_domain(host,'applications.get',ref_b)->'note'
    and private.read_domain(host,'agreements.list',target||'{"query":"Boris"}')=jsonb_build_array(item),
    'a different selected worker, declaration and search result keep their own note');
  select r.card into item from jsonb_array_elements(cards) r(card) where r.card->>'id'=deal_c::text;
  perform pg_temp.expect(item is not null and not (item ? 'applicationNote')
    and private.read_domain(host,'agreements.list',target||'{"query":"ponedeljak"}')='[]',
    'missing note produces no key and note text is not a new search field');

  first_page:=private.read_domain(host,'agreements.list',target||'{"limit":1}');
  rest:=private.read_domain(host,'agreements.list',target||jsonb_build_object(
    'before',first_page#>'{0,updatedAt}','beforeId',first_page#>'{0,id}'));
  perform pg_temp.expect(jsonb_array_length(first_page)=1 and jsonb_array_length(rest)=2 and first_page||rest=cards,
    'the same cursor and page boundaries reconstruct the ordered result without duplicates');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',args||'{"withApplicationNote":false}')=legacy
    and private.read_domain(host,'agreements.list',args||'{"withApplicationNote":"true"}')=legacy
    and private.read_domain(host,'agreements.list',args||'{"withApplicationNote":null}')=legacy
    and private.read_domain(host,'agreements.list',opt)=private.read_domain(host,'agreements.list','{}')
    and private.read_domain(host,'agreements.list',opt||'{"byTask":true}')=private.read_domain(host,'agreements.list','{"byTask":true}')
    and private.read_domain(host,'home.feed',opt||'{"byTask":true}')->'agreements'=
        private.read_domain(host,'home.feed','{"byTask":true}')->'agreements'
    and not (private.read_domain(host,'agreements.get',target||jsonb_build_object('id',deal_a)) ? 'applicationNote'),
    'only a task-specific list with explicit boolean true may opt in');
  perform pg_temp.expect(private.read_domain(first_worker,'agreements.list',opt)=private.read_domain(first_worker,'agreements.list','{}')
    and jsonb_array_length(private.read_domain(first_worker,'agreements.list',opt))=1
    and not (private.read_domain(first_worker,'agreements.list',opt)->0 ? 'applicationNote'),
    'worker still receives only their individual agreement in the ordinary list');
  begin
    perform private.read_domain(first_worker,'agreements.list',target);
    raise exception 'worker entered the owner-only task list';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect(not exists(select from private.posts p where p.thread_id in (app_a,app_b))
    and (select count(*)=notices from private.alert_events where recipient_id in (host,first_worker,second_worker,silent_worker)),
    'reading an application note adds no chat post or alert');

  payload:=jsonb_build_object('id',deal_a,'version',1,'confirm',true,'detail','Provera prikaza');
  perform private.write_domain(first_worker,'agreements.submit',payload);
  perform private.write_domain(host,'agreements.confirm',payload||'{"version":2}');
  perform private.write_domain(second_worker,'agreements.cancel',payload||jsonb_build_object('id',deal_b));
  done_card:=private.read_domain(host,'agreements.list',target||'{"state":"DONE"}')->0;
  cancelled_card:=private.read_domain(host,'agreements.list',target||'{"state":"CANCELLED"}')->0;
  perform pg_temp.expect(done_card->>'id'=deal_a::text and done_card->>'applicationNote'=note_a
    and done_card->'applicationNote'=private.read_domain(host,'applications.get',ref_a)->'note'
    and cancelled_card->>'id'=deal_b::text and cancelled_card->>'applicationNote'=note_b
    and cancelled_card->'applicationNote'=private.read_domain(host,'applications.get',ref_b)->'note'
    and jsonb_array_length(private.read_domain(host,'agreements.list',target||'{"active":true}'))=3
    and private.read_domain(host,'agreements.list',opt||'{"active":false}')=
        private.read_domain(host,'agreements.list','{"active":false}'),
    'the task retains both visible historical notes while the main history stays unchanged');

  insert into private.blocks(by_user,blocked_user) values(second_worker,host);
  item:=private.read_domain(host,'agreements.list',target||'{"state":"CANCELLED"}')->0;
  perform pg_temp.expect(item->>'id'=deal_b::text and item @> '{"restricted":true}' and not (item ? 'applicationNote')
    and (private.read_domain(host,'applications.get',ref_b)->>'note') is null
    and (select a.note=note_b from private.applications a where a.id=app_b)
    and private.read_domain(host,'agreements.list',target||'{"state":"DONE"}')=jsonb_build_array(done_card),
    'blocked contact hides only the affected note even while the original text still exists');

  -- Model the existing visibility states on synthetic rows, not an account-closure procedure.
  update private.acceptances set terms_version='trial.older' where user_id=first_worker;
  item:=private.read_domain(host,'agreements.list',target||'{"state":"DONE"}')->0;
  perform pg_temp.expect(item->>'id'=deal_a::text and item @> '{"restricted":true}' and not (item ? 'applicationNote'),
    'the agreement retains its stricter restriction when the participant is no longer eligible');
  update private.acceptances set terms_version='trial.1' where user_id=first_worker;
  update private.accounts set status='CLOSING' where id=first_worker;
  item:=private.read_domain(host,'agreements.list',target||'{"state":"DONE"}')->0;
  perform pg_temp.expect(item->>'id'=deal_a::text and not (item ? 'applicationNote')
    and (private.read_domain(host,'applications.get',ref_a)->>'note') is null
    and (select a.note=note_a from private.applications a where a.id=app_a),
    'a closing participant is hidden even if the source text has not yet been cleared');
  update private.accounts set status='ACTIVE' where id=first_worker;
  perform pg_temp.expect(private.read_domain(host,'agreements.list',target||'{"state":"DONE"}')->0=done_card,
    'reinstating only the synthetic visibility fixture restores the original card');
  update private.applications set note=null where id=app_a;
  perform pg_temp.expect(private.read_domain(host,'agreements.list',target||'{"state":"DONE"}')->0=
    (done_card-'applicationNote') and (private.read_domain(host,'applications.get',ref_a)->>'note') is null,
    'retiring the source removes the note with no other card change');
end $$;
