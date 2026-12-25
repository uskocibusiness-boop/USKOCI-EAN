-- Runs after tests/database/00_fixture.sql in the same rollback-only transaction.
-- One task, eight real counterparties, nine places, all six states and two tabs.
do $$
declare
  host uuid:=pg_temp.person('Objavljivač');
  stranger uuid:=pg_temp.person('Posmatrač');
  task uuid:=pg_temp.task(host,9);
  names text[]:=array['Anica','Boris','Čeda','Dara','Ena','Filip','Goran','Hana'];
  workers uuid[]:='{}'; deals uuid[]:='{}';
  large_photo uuid:=gen_random_uuid();
  wide_filter jsonb:='{"fromDate":"2026-10-20","toDate":"2026-10-26"}';
  title_filter jsonb:='{"query":"Krečenje"}';
  person_filter jsonb:='{"query":"Objavljivač"}';
  photo uuid:=gen_random_uuid();
  ticket uuid:=gen_random_uuid(); event uuid:=gen_random_uuid(); decision uuid:=gen_random_uuid();
  grouped jsonb:='{"byTask":true}';
  past jsonb:='{"byTask":true,"active":false}';
  day_filter jsonb:='{"fromDate":"2026-10-25","toDate":"2026-10-25"}';
  task_body jsonb:=jsonb_build_object('taskId',task,'active',true);
  data jsonb; item jsonb; summary jsonb; old_list jsonb; details jsonb;
  expiration timestamptz;
begin
  for n in 1..8 loop
    workers[n]:=pg_temp.person(names[n],'RS',true);
    if n=8 then
      deals[n]:=pg_temp.pick(host,pg_temp.apply_for(workers[n],task,1,'{"capacity":"BUSINESS"}'),
        '{"capacity":"BUSINESS"}');
    else
      deals[n]:=pg_temp.pick(host,pg_temp.apply_for(workers[n],task,case when n=1 then 2 else 1 end));
    end if;
  end loop;
  for n in 2..7 loop
    data:=jsonb_build_object('id',deals[n],'version',1,'confirm',true,'detail','Provera prikaza');
    if n in (2,6) then
      perform private.write_domain(workers[n],'agreements.submit',data);
      if n=6 then perform private.write_domain(host,'agreements.confirm',data||'{"version":2}'); end if;
    elsif n=3 then perform private.write_domain(host,'agreements.object',data);
    elsif n=4 then perform private.write_domain(workers[n],'agreements.propose',data);
    elsif n=5 then perform private.write_domain(host,'agreements.propose',data);
    elsif n=7 then perform private.write_domain(workers[n],'agreements.cancel',data);
    end if;
  end loop;
  for n in 1..8 loop
    update private.agreements set agreed_at=case when n=7 then timestamptz '2026-10-10 12:00:00+00'
      when n=6 then now()-interval '1 day'
      else timestamptz '2026-10-24 22:00:00+00' + (n-2)*interval '24 hours' end
      where id=deals[n];
  end loop;
  update private.agreement_events set created_at=timestamptz '2026-10-25 22:59:59.999999+00'
    where agreement_id=deals[7] and kind='CANCELLED';
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,attached_at)
    values(photo,workers[1],'AVATAR','image/jpeg',1500,repeat('a',64),'ATTACHED',now());
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,finished_at)
    values(workers[1],gen_random_uuid(),photo,'AVATAR',repeat('a',64),private.photo_policy(),false,'ALLOW','OK',now());
  update private.accounts set avatar_id=photo where id=workers[1];
  perform set_config('TimeZone','America/Los_Angeles',true);

  data:=private.read_domain(host,'agreements.list',grouped);
  item:=data->0; summary:=item->'ownerSummary';
  perform pg_temp.expect(jsonb_array_length(data)=1 and item->>'id'=task::text
    and item->>'taskId'=task::text and item->>'owner'='true'
    and item->'task'=(select private.job_card(host,j) from private.jobs j where j.id=task)
    and item#>>'{task,amount}'='100001' and item#>>'{task,basis}'='TOTAL'
    and not (item ?| array['person','applicationId','amount','state','capacity','events','exactPlaces'])
    and not (summary ? 'capacity')
    and summary @> '{"count":6,"covers":7,"problem":true,"waiting":true,"reviewUntil":null}'
    and (summary->>'actionUntil')::timestamptz=(select cancel_until from private.agreements where id=deals[4])
    and summary->'people'=jsonb_build_array(jsonb_build_object('initial','A','avatarId',photo),
      jsonb_build_object('initial','B','avatarId',null),jsonb_build_object('initial','Č','avatarId',null)),
    'single owner card, six contracts covering seven places, original budget and three public previews');
  perform pg_temp.expect(private.read_domain(host,'media.get',jsonb_build_object('mediaId',photo))->>'kind'='AVATAR',
    'the preview uses the normal visible avatar');
  old_list:=private.read_domain(host,'agreements.list','{}');
  perform pg_temp.expect(jsonb_array_length(old_list)=6 and old_list=private.read_domain(host,'agreements.list','{"byTask":false}')
    and not (old_list->0 ? 'ownerSummary'),'legacy clients still see six individual active agreements');

  perform pg_temp.expect(not (summary ? 'matchedDates'),'no period requested, no redundant dates');
  data:=private.read_domain(host,'agreements.list',grouped||'{"query":"Boris"}');
  perform pg_temp.expect(jsonb_array_length(data)=1 and data#>'{0,ownerSummary}' @>
    '{"count":1,"covers":1,"waiting":true,"problem":false}'
    and data#>'{0,ownerSummary,people}'='[{"initial":"B","avatarId":null}]'
    and not (data#>'{0,ownerSummary}' ? 'matchedDates'),
    'name alone counts only the matching agreements and places, with no unrelated preview or problem');
  data:=private.read_domain(workers[2],'agreements.list',grouped||person_filter);
  perform pg_temp.expect(data=private.read_domain(workers[2],'agreements.list',person_filter)
    and jsonb_array_length(data)=1 and data#>>'{0,id}'=deals[2]::text
    and not (data->0 ? 'ownerSummary') and data=private.read_domain(workers[2],'agreements.list',grouped||title_filter),
    'a worker can find a visible owner or title and sees only the individual agreement');

  data:=private.read_domain(host,'agreements.list',grouped||day_filter);
  perform pg_temp.expect(jsonb_array_length(data)=1 and data#>'{0,ownerSummary}' @>
    '{"count":2,"covers":2,"waiting":true,"problem":true}'
    and data#>'{0,ownerSummary,matchedDates}'='{"fromDate":"2026-10-25","toDate":"2026-10-25"}'
    and data#>'{0,ownerSummary,people}'='[{"initial":"B","avatarId":null},{"initial":"Č","avatarId":null}]',
    'both early and late agreements on the same 25-hour local day yield one calendar date');
  data:=private.read_domain(host,'agreements.list',grouped||wide_filter);
  perform pg_temp.expect(jsonb_array_length(data)=1 and data#>'{0,ownerSummary}' @>
    '{"count":4,"covers":5,"matchedDates":{"fromDate":"2026-10-24","toDate":"2026-10-26"}}'
    and jsonb_array_length(data#>'{0,ownerSummary,people}')=3,
    'the first and last actual dates are independent of bounds, preview size and task timing');
  data:=private.read_domain(host,'agreements.list',grouped||wide_filter||'{"state":"ACTIVE"}');
  perform pg_temp.expect(data#>'{0,ownerSummary}' @>
    '{"count":1,"covers":2,"matchedDates":{"fromDate":"2026-10-24","toDate":"2026-10-24"},"waiting":false,"problem":false}'
    and data#>'{0,ownerSummary,people}'=jsonb_build_array(jsonb_build_object('initial','A','avatarId',photo)),
    'a team covers two places on one matched day and uses only one portrait');

  data:=private.read_domain(host,'agreements.list',grouped||day_filter||
    '{"role":"OWNER","state":"AWAITING","query":"  bORiS  "}');
  perform pg_temp.expect(jsonb_array_length(data)=1 and data#>'{0,ownerSummary}' @>
    '{"count":1,"covers":1,"problem":false,"waiting":true,"actionUntil":null,"people":[{"initial":"B"}]}'
    and data#>'{0,ownerSummary,matchedDates}'='{"fromDate":"2026-10-25","toDate":"2026-10-25"}'
    and jsonb_array_length(data#>'{0,ownerSummary,people}')=1
    and private.read_domain(host,'agreements.list',grouped||day_filter||'{"query":"Anica"}')='[]',
    'name, role, state and local agreement date restrict contributors before counting');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',grouped||'{"query":"Krečenje"}')#>'{0,ownerSummary}'=summary
    and private.read_domain(host,'agreements.list',grouped||'{"role":"WORKER"}')='[]',
    'task title matches the whole tab and wrong role yields nothing');
  data:=private.read_domain(host,'agreements.list',grouped||'{"state":"CANCEL_PENDING"}')->0;
  select cancel_until into expiration from private.agreements where id=deals[4];
  perform pg_temp.expect(data->'ownerSummary' @> '{"count":2,"problem":false,"waiting":false}'
    and (data#>>'{ownerSummary,actionUntil}')::timestamptz=expiration
    and private.read_domain(host,'agreements.list',grouped||'{"query":"Ena"}')#>'{0,ownerSummary}' @> '{"waiting":false,"actionUntil":null}',
    'only a live incoming cancellation asks the owner to reply');
  update private.agreements set cancel_until=now()-interval '1 second' where id=deals[4];
  perform pg_temp.expect(private.read_domain(host,'agreements.list',grouped||'{"state":"CANCEL_PENDING"}')#>'{0,ownerSummary}'
    @> '{"waiting":false,"actionUntil":null}','an expired proposal is not actionable');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',grouped)#>'{0,ownerSummary}'
    @> '{"problem":true,"waiting":true,"actionUntil":null}',
    'the other agreement still needs confirmation when the proposal expires');

  data:=private.read_domain(host,'agreements.list',past);
  perform pg_temp.expect(jsonb_array_length(data)=1 and data#>>'{0,taskId}'=task::text
    and data#>'{0,ownerSummary}' @> '{"count":2,"covers":2,"problem":false,"waiting":false}'
    and (data#>>'{0,ownerSummary,reviewUntil}')::timestamptz=
      (select done_at+interval '336 hours' from private.agreements where id=deals[6]),
    'the previous tab retains both outcomes and the open review window');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',past||day_filter||'{"state":"CANCELLED","query":"Goran"}')
    #>'{0,ownerSummary}' @> '{"count":1,"covers":1,"reviewUntil":null,"people":[{"initial":"G"}]}',
    'the previous period uses the cancellation event and the job time zone');
  perform private.write_domain(host,'agreements.review',jsonb_build_object('id',deals[6],'version',3,
    'score',5,'detail','Provera ocene','confirm',true));
  perform pg_temp.expect(private.read_domain(host,'agreements.list',past)#>'{0,ownerSummary}' @> '{"reviewUntil":null}',
    'reviewed work no longer asks for a rating');

  for n in 1..8 loop
    data:=case when n in (6,7) then '{"active":false}'::jsonb else '{}'::jsonb end;
    old_list:=private.read_domain(workers[n],'agreements.list',data);
    perform pg_temp.expect(jsonb_array_length(old_list)=1 and old_list->0->>'id'=deals[n]::text
      and private.read_domain(workers[n],'agreements.list',data||grouped)=old_list
      and not (old_list->0 ? 'ownerSummary'),'workers only receive their own agreement');
  end loop;
  perform pg_temp.expect(private.read_domain(stranger,'agreements.list',grouped)='[]','outsider sees no card');
  begin
    perform private.read_domain(workers[1],'agreements.list',task_body||grouped);
    raise exception 'worker entered task-wide agreements';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;

  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,attached_at)
    values(large_photo,workers[1],'AVATAR','image/jpeg',300000,repeat('b',64),'ATTACHED',now());
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,finished_at)
    values(workers[1],gen_random_uuid(),large_photo,'AVATAR',repeat('b',64),private.photo_policy(),false,'ALLOW','OK',now());
  update private.accounts set avatar_id=large_photo where id=workers[1];
  data:=private.read_domain(host,'agreements.list',grouped);
  perform pg_temp.expect(data#>'{0,ownerSummary,people,0}'='{"initial":"A","avatarId":null}'
    and data#>'{0,ownerSummary}' @> '{"count":6,"covers":7}',
    'approved large photo is left out of previews without dropping its agreement');
  update private.acceptances set terms_version='trial.older' where user_id=workers[1];
  data:=private.read_domain(host,'agreements.list',grouped);
  perform pg_temp.expect(data#>'{0,ownerSummary,people,0}'='{"initial":null,"avatarId":null}'
    and data#>'{0,ownerSummary}' @> '{"count":6,"covers":7}'
    and private.read_domain(host,'agreements.list',grouped||'{"query":"Anica"}')='[]'
    and private.read_domain(host,'agreements.list','{"query":"Anica"}')='[]',
    'an unavailable peer retains a neutral place and no name match in either list');
  update private.acceptances set terms_version='trial.1' where user_id=workers[1];
  update private.accounts set avatar_id=photo where id=workers[1];
  perform pg_temp.expect(private.read_domain(host,'agreements.list',grouped)#>'{0,ownerSummary,people,0}'=
    jsonb_build_object('initial','A','avatarId',photo),'restoring the original fixture restores the visible preview');

  update private.acceptances set terms_version='trial.older' where user_id=host;
  data:=private.read_domain(workers[2],'agreements.list',grouped);
  perform pg_temp.expect(data=private.read_domain(workers[2],'agreements.list','{}')
    and data#>>'{0,id}'=deals[2]::text and data#>'{0,person}'='null'::jsonb
    and data#>'{0,task}' @> '{"title":"…","restricted":true,"places":[]}'
    and private.read_domain(workers[2],'agreements.list',title_filter)='[]'
    and private.read_domain(workers[2],'agreements.list',grouped||title_filter)='[]'
    and private.read_domain(workers[2],'agreements.list',person_filter)='[]'
    and private.read_domain(workers[2],'agreements.list',grouped||person_filter)='[]',
    'the unavailable owner and masked task title cannot match an invisible name or original title');
  update private.acceptances set terms_version='trial.1' where user_id=host;
  perform pg_temp.expect(private.read_domain(workers[2],'agreements.list',grouped||title_filter)#>>'{0,id}'=deals[2]::text,
    'the title is searchable again when visible');

  insert into private.blocks(by_user,blocked_user) values(workers[1],host);
  data:=private.read_domain(host,'agreements.list',grouped);
  perform pg_temp.expect(data#>'{0,ownerSummary,people,0}'='{"initial":null,"avatarId":null}'
    and data#>>'{0,ownerSummary,count}'='6' and data#>>'{0,ownerSummary,covers}'='7'
    and private.read_domain(host,'agreements.list',grouped||'{"query":"Anica"}')='[]',
    'restricted contact retains a place and cannot be found by name or preview');

  perform pg_temp.expect(private.read_domain(host,'agreements.list',grouped||title_filter)=data
    and jsonb_array_length(private.read_domain(host,'agreements.list',title_filter))=6
    and private.read_domain(workers[1],'agreements.list',title_filter)='[]'
    and private.read_domain(workers[1],'agreements.list',grouped||title_filter)='[]',
    'a contact restriction leaves the author’s own visible title searchable for all their agreements');

  -- Same synthetic moderation fixture as 65_applicant_queue.sql. The task stays reachable by its owner.
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(ticket,stranger,'PRIVACY','TASK',task,host,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event,ticket,1,stranger,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,ticket,event,stranger,'ACCEPTED','PRIVACY','Provera skrivanja zadatka');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis)
    values(decision,host,'TASK',task,'PRIVACY');
  item:=private.read_domain(host,'agreements.list',grouped)->0;
  details:=private.read_domain(host,'tasks.get',jsonb_build_object('id',item->'taskId'));
  perform pg_temp.expect(item->'task' @> '{"restricted":true,"title":"…","places":[]}'
    and details @> '{"mine":true,"restricted":true,"title":"…","places":[],"exactPlaces":null,"agreementCount":8}'
    and private.read_domain(host,'agreements.list',grouped||'{"query":"Krečenje"}')='[]',
    'a hidden job retains the owner route, redacts the title and cannot be found by its old title');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',title_filter)='[]'
    and private.read_domain(workers[2],'agreements.list',title_filter)='[]'
    and private.read_domain(workers[2],'agreements.list',grouped||title_filter)='[]'
    and private.read_domain(host,'agreements.list',grouped||'{"query":"Boris"}')#>>'{0,ownerSummary,count}'='1',
    'hidden title is not searchable in either list, while an unrelated visible name still matches');
  data:=private.read_domain(host,'agreements.list',task_body);
  perform pg_temp.expect(jsonb_array_length(data)=8 and data=private.read_domain(host,'agreements.list',task_body||grouped)
    and data=private.read_domain(host,'agreements.list',task_body||past)
    and (select count(distinct e->>'state')=6 from jsonb_array_elements(data) e),
    'task tab ignores active and byTask, showing all six states together');
  for n in 1..8 loop
    select e into strict item from jsonb_array_elements(data) e where e->>'id'=deals[n]::text;
    details:=private.read_domain(host,'agreements.get',jsonb_build_object('id',item->'id'));
    perform pg_temp.expect(not (item?'ownerSummary') and details->>'id'=deals[n]::text
      and details->'state'=item->'state' and details->'applicationId'=item->'applicationId'
      and details->'amount'=item->'amount' and details->'covers'=item->'covers'
      and item->>'capacity'=(case when n=8 then 'BUSINESS' else 'PRIVATE' end)
      and details->'capacity'=item->'capacity'
      and details->>'exactPlaces' is null and jsonb_array_length(details->'events')>0,
      'the individual agreement retains its own capacity, history, private thread key and exact terms');
  end loop;

  -- Agreed, completed, cancelled and last updated dates are deliberately different.
  update private.agreements set agreed_at=timestamptz '2026-10-02 10:00:00+00',
    done_at=timestamptz '2026-10-26 23:00:00+00',updated_at=now()+interval '3 days' where id=deals[6];
  update private.agreement_events set created_at=timestamptz '2026-10-26 23:00:00+00'
    where agreement_id=deals[6] and kind='CONFIRMED';
  wide_filter:='{"fromDate":"2026-10-21","toDate":"2026-10-31"}';
  data:=private.read_domain(host,'agreements.list',past||wide_filter);
  perform pg_temp.expect(jsonb_array_length(data)=1 and data#>'{0,ownerSummary}' @>
    '{"count":2,"covers":2,"matchedDates":{"fromDate":"2026-10-25","toDate":"2026-10-27"}}'
    and private.read_domain(host,'agreements.list',past||day_filter)#>'{0,ownerSummary}' @>
    '{"count":1,"covers":1,"matchedDates":{"fromDate":"2026-10-25","toDate":"2026-10-25"}}',
    'verified completion at midnight and cancellation before midnight use the two local terminal dates');
  insert into private.agreement_events(agreement_id,kind,actor) values(deals[7],'CANCEL_PROPOSED',host);
  perform pg_temp.expect(private.read_domain(host,'agreements.list',past||wide_filter)#>'{0,ownerSummary}' @>
    '{"count":1,"covers":1,"matchedDates":{"fromDate":"2026-10-27","toDate":"2026-10-27"}}'
    and private.read_domain(host,'agreements.list',past||day_filter)='[]'
    and private.read_domain(host,'agreements.list',past)#>>'{0,ownerSummary,count}'='2',
    'an ambiguous cancellation remains in history but contributes no guessed date to a filtered card');
end $$;

-- Two members of one task flank 26 other cards. Twenty-five card timestamps tie.
-- The middle includes both roles and distinct tasks with identical titles.
do $$
declare
  host uuid:=pg_temp.person('Nosilac','RS',true);
  one uuid:=pg_temp.person('Prvi','RS',true);
  two uuid:=pg_temp.person('Drugi','RS',true);
  offered uuid:=pg_temp.task(host,2,'{"priceMode":"OFFERS","title":"Različite ponude"}');
  high uuid:=pg_temp.pick(host,pg_temp.apply_for(one,offered,1,'{"amount":180000}'));
  low uuid:=pg_temp.pick(host,pg_temp.apply_for(two,offered,1,'{"amount":150000}'));
  hourly uuid:=pg_temp.task(host,2,'{"priceBasis":"HOURLY","durationMinutes":120,"title":"Smene ekipe"}');
  team uuid:=pg_temp.pick(host,pg_temp.apply_for(one,hourly,2));
  job uuid; deal uuid;
  ties uuid[]:='{}'; expected uuid[]; seen uuid[];
  grouped jsonb:='{"byTask":true}';
  opts jsonb; first_page jsonb; second_page jsonb; item jsonb;
begin
  for n in 1..22 loop
    job:=pg_temp.task(host,1,'{"priceBasis":"PER_PERSON"}');
    perform pg_temp.pick(host,pg_temp.apply_for(one,job));
    ties:=array_append(ties,job);
  end loop;
  for n in 1..3 loop
    job:=pg_temp.task(two);
    deal:=pg_temp.pick(two,pg_temp.apply_for(host,job));
    ties:=array_append(ties,deal);
  end loop;
  update private.agreements set updated_at=case when id=high then now()+interval '1 hour'
      when id=low then now()-interval '1 day' when id=team then now()-interval '1 hour' else now() end
    where host in (owner_id,worker_id);
  expected:=array[offered] || array(select id from unnest(ties) t(id) order by id desc) || array[hourly];
  first_page:=private.read_domain(host,'agreements.list',grouped);
  perform pg_temp.expect(jsonb_array_length(first_page)=25
    and first_page#>>'{0,id}'=offered::text and first_page#>>'{0,taskId}'=offered::text
    and (first_page#>>'{0,updatedAt}')::timestamptz=now()+interval '1 hour'
    and first_page#>'{0,task}' @> '{"priceMode":"OFFERS","amount":null}'
    and first_page#>'{0,ownerSummary}' @> '{"count":2,"covers":2}'
    and not (first_page#>'{0,ownerSummary}' ? 'amount'),
    'the first card already includes both separated offers without a made-up total');
  opts:=grouped||jsonb_build_object('before',first_page#>>'{-1,updatedAt}','beforeId',first_page#>>'{-1,id}');
  second_page:=private.read_domain(host,'agreements.list',opts);
  perform pg_temp.expect(jsonb_array_length(second_page)=2,'exactly two remaining cards');
  select array_agg((e->>'id')::uuid order by pos) into seen
    from jsonb_array_elements(first_page||second_page) with ordinality r(e,pos);
  opts:=grouped||jsonb_build_object('before',second_page#>>'{-1,updatedAt}','beforeId',second_page#>>'{-1,id}');
  perform pg_temp.expect(seen=expected and private.read_domain(host,'agreements.list',opts)='[]',
    '25 plus 2, then empty, with a strict card cursor and no duplicate from the old member');
  item:=second_page->1;
  perform pg_temp.expect(item->>'id'=hourly::text and item->'ownerSummary' @> '{"count":1,"covers":2}'
    and jsonb_array_length(item#>'{ownerSummary,people}')=1
    and item->'task' @> '{"amount":100001,"basis":"HOURLY"}'
    and private.read_domain(host,'agreements.list',grouped||'{"query":"Smene ekipe","role":"OWNER"}')=jsonb_build_array(item),
    'a single team gets one task card and keeps its original hourly unit below the first page');
  perform pg_temp.expect(jsonb_array_length(private.read_domain(host,'agreements.list',grouped||'{"role":"OWNER"}'))=24
    and jsonb_array_length(private.read_domain(host,'agreements.list',grouped||'{"role":"OWNER","query":"Krečenje"}'))=22
    and private.read_domain(host,'agreements.list',grouped||'{"role":"WORKER"}')=
      private.read_domain(host,'agreements.list','{"role":"WORKER"}'),
    'roles may be mixed, own jobs with identical names stay separate and worker rows are unchanged');
  first_page:=private.read_domain(host,'agreements.list',jsonb_build_object('taskId',offered));
  perform pg_temp.expect(jsonb_array_length(first_page)=2
    and first_page @> jsonb_build_array(jsonb_build_object('id',high,'amount',180000),jsonb_build_object('id',low,'amount',150000)),
    'opening the task restores both individual prices and agreement ids');

  -- The newer of the two offers is outside the period, as are 25 unrelated cards.
  update private.agreements set agreed_at=case when id in (low,team) then timestamptz '2026-10-24 22:00:00+00'
    else timestamptz '2026-10-24 21:59:59.999999+00' end where host in (owner_id,worker_id);
  opts:=grouped||'{"role":"OWNER","active":true,"limit":1,"fromDate":"2026-10-25","toDate":"2026-10-25"}';
  first_page:=private.read_domain(host,'agreements.list',opts);
  perform pg_temp.expect(jsonb_array_length(first_page)=1 and first_page#>>'{0,id}'=hourly::text
    and first_page#>'{0,ownerSummary}' @>
      '{"count":1,"covers":2,"matchedDates":{"fromDate":"2026-10-25","toDate":"2026-10-25"}}',
    'a new nonmatching offer cannot move the other task behind it');
  opts:=opts||jsonb_build_object('before',first_page#>>'{0,updatedAt}','beforeId',first_page#>>'{0,id}');
  second_page:=private.read_domain(host,'agreements.list',opts);
  perform pg_temp.expect(jsonb_array_length(second_page)=1 and second_page#>>'{0,id}'=offered::text
    and (second_page#>>'{0,updatedAt}')::timestamptz=now()-interval '1 day'
    and second_page#>'{0,ownerSummary}' @>
      '{"count":1,"covers":1,"matchedDates":{"fromDate":"2026-10-25","toDate":"2026-10-25"}}'
    and second_page#>'{0,ownerSummary,people}'='[{"initial":"D","avatarId":null}]',
    'cursor, date and preview refer only to the matching older offer');
  opts:=opts||jsonb_build_object('before',second_page#>>'{0,updatedAt}','beforeId',second_page#>>'{0,id}');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',opts)='[]','no further card or duplicate');
end $$;
