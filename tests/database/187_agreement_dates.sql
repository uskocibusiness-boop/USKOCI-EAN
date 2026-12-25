-- Synthetic contract after tests/database/00_fixture.sql, inside its rollback-only transaction.
-- The list is read through the domain entry point. No system clock or user data is needed.
do $$
declare
  host uuid:=pg_temp.person('Lana');
  outsider uuid:=pg_temp.person('Posmatrač');
  task uuid:=pg_temp.task(host,37);
  workers uuid[]:='{}'; deals uuid[]:='{}';
  expected uuid[]; seen uuid[]; matches uuid[];
  day_span jsonb:='{"fromDate":"2026-10-25","toDate":"2026-10-25"}';
  lower_edge timestamptz:=timestamptz '2026-10-24 22:00:00+00';
  upper_edge timestamptz:=timestamptz '2026-10-25 23:00:00+00';
  instant timestamptz;
  opts jsonb; args jsonb; page jsonb; baseline jsonb; bad jsonb;
  current_tab boolean;
begin
  perform pg_temp.expect((select j.zone='Europe/Belgrade' from private.jobs j where j.id=task),
    'Serbian job has the expected time zone');
  -- Complete selection before closing any agreements, since closing may change the job.
  for n in 1..37 loop
    workers[n]:=pg_temp.person('Milica','RS',true);
    deals[n]:=pg_temp.pick(host,pg_temp.apply_for(workers[n],task));
  end loop;
  for n in 27..37 loop
    args:=jsonb_build_object('id',deals[n],'version',1,'confirm',true,'detail','Dogovorena promena');
    if n in (27,32,35) then
      perform private.write_domain(workers[n],'agreements.submit',args);
      if n<>27 then perform private.write_domain(host,'agreements.confirm',args||'{"version":2}'); end if;
    elsif n=28 then
      perform private.write_domain(host,'agreements.object',args);
    elsif n in (29,34) then
      perform private.write_domain(workers[n],'agreements.propose',args);
      if n=34 then perform private.write_domain(host,'agreements.accept',args||'{"version":2}'); end if;
    elsif n in (33,36,37) then
      perform private.write_domain(workers[n],'agreements.cancel',args);
    end if;
  end loop;

  -- A 25-hour local day. Both occurrences of 02:30 must be included.
  -- The 26 newest open agreements are outside the requested period.
  for n in 1..37 loop
    instant:=case
      when n in (1,35) then lower_edge-interval '1 microsecond'
      when n in (27,32) then lower_edge
      when n in (28,33) then upper_edge-interval '1 microsecond'
      when n=29 then timestamptz '2026-10-25 00:30:00+00'
      when n=30 then timestamptz '2026-10-25 01:30:00+00'
      when n in (31,34,37) then lower_edge+interval '10 hours'
      else upper_edge end;
    update private.agreements
      set agreed_at=case when n<=31 then instant else lower_edge-interval '7 days' end,
          done_at=case when state='DONE' then instant end,
          updated_at=upper_edge+case
            when n<27 then interval '10 days'
            when n<30 then interval '6 days'
            else interval '4 days' end
      where id=deals[n];
    if n>31 then
      update private.agreement_events set created_at=instant
        where agreement_id=deals[n] and kind in ('CONFIRMED','CANCELLED','CANCEL_ACCEPTED');
    end if;
  end loop;
  -- A later ambiguous event invalidates a cancellation timestamp without hiding its unfiltered row.
  insert into private.agreement_events(agreement_id,kind,actor) values(deals[37],'CANCEL_PROPOSED',host);
  perform pg_temp.expect((select private.rs_agreement_end(g) is null from private.agreements g where g.id=deals[37]),
    'no invented end for ambiguous history');

  perform set_config('TimeZone','America/Los_Angeles',true);
  -- Independent oracle for the unfiltered response, including exact JSON and order.
  foreach current_tab in array array[true,false] loop
    select jsonb_agg(private.agreement_view(host,p,j) order by p.updated_at desc,p.id desc)
      into baseline from (
        select x.* from private.agreements x where x.owner_id=host
          and (x.state not in ('DONE','CANCELLED'))=current_tab
          order by x.updated_at desc,x.id desc limit 25
      ) p join private.jobs j on j.id=p.job_id;
    page:=private.read_domain(host,'agreements.list',case when current_tab then '{}'::jsonb else '{"active":false}'::jsonb end);
    perform pg_temp.expect(page=baseline and jsonb_array_length(page)=case when current_tab then 25 else 6 end,
      'no dates preserves the old JSON page and sort order');
    if current_tab then
      perform pg_temp.expect(not exists(select from jsonb_array_elements(page) v where (v->>'id')::uuid=any(deals[27:31])),
        'the first unfiltered page omits every in-range active row');
    else
      perform pg_temp.expect(page @> jsonb_build_array(jsonb_build_object('id',deals[37])),
        'unfiltered history retains an undated cancellation');
    end if;
  end loop;

  perform pg_temp.expect(private.read_domain(host,'agreements.list',day_span||'{"state":"AWAITING","role":"OWNER"}')
    #>>'{0,id}'=deals[27]::text,'awaiting by creation day');
  perform pg_temp.expect(private.read_domain(workers[28],'agreements.list',day_span||'{"state":"PROBLEM","role":"WORKER","query":"zidova"}')
    #>>'{0,id}'=deals[28]::text,'worker, state, title and date together');
  perform pg_temp.expect(private.read_domain(workers[28],'agreements.list',day_span||'{"role":"OWNER"}')='[]'::jsonb
    and private.read_domain(host,'agreements.list',day_span||'{"query":"Nema takvog zadatka"}')='[]'::jsonb,
    'neither role nor query bypassed by dates');
  perform pg_temp.expect(private.read_domain(workers[32],'agreements.list',day_span||'{"active":false,"role":"WORKER","state":"DONE"}')
    #>>'{0,id}'=deals[32]::text,'worker sees a confirmed completion at local midnight');
  page:=private.read_domain(host,'agreements.list',day_span||'{"active":false,"state":"CANCELLED"}');
  perform pg_temp.expect(jsonb_array_length(page)=2
      and page @> jsonb_build_array(jsonb_build_object('id',deals[33]),jsonb_build_object('id',deals[34])),
    'unilateral cancellation and accepted proposal, excluding invalid history and next midnight');
  page:=private.read_domain(host,'agreements.list',day_span||jsonb_build_object('taskId',task));
  perform pg_temp.expect(jsonb_array_length(page)=8
    and not exists(select from jsonb_array_elements(page) v where (v->>'id')::uuid<>all(deals[27:34])),
    'owner task list chooses by each row state, independent of tab');
  perform pg_temp.expect(private.read_domain(outsider,'agreements.list',day_span)='[]'::jsonb,
    'dates do not expose unrelated agreements');
  begin
    perform private.read_domain(workers[28],'agreements.list',day_span||jsonb_build_object('taskId',task));
    raise exception 'worker cannot request owner task scope';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.read_agreements(uuid,text,jsonb)','EXECUTE')),'no direct RPC grants');

  -- On both tabs, the 26 newer non-matches must not consume the SQL page.
  -- The second pass reuses synthetic records by completing those 26 agreements outside the period.
  foreach current_tab in array array[true,false] loop
    if current_tab then
      matches:=deals[27:31];
    else
      for n in 1..26 loop
        args:=jsonb_build_object('id',deals[n],'version',1,'confirm',true);
        perform private.write_domain(workers[n],'agreements.submit',args);
        perform private.write_domain(host,'agreements.confirm',args||'{"version":2}');
        update private.agreements set done_at=upper_edge+interval '1 hour',
          updated_at=upper_edge+interval '10 days' where id=deals[n];
      end loop;
      matches:=deals[32:34];
    end if;
    page:=private.read_domain(host,'agreements.list',jsonb_build_object('active',current_tab));
    perform pg_temp.expect(jsonb_array_length(page)=25 and not exists(
        select from jsonb_array_elements(page) v where (v->>'id')::uuid=any(matches)),
      'all matches below the ordinary first 25');
    select array_agg(id order by updated_at desc,id desc) into expected from private.agreements where id=any(matches);
    opts:=day_span||jsonb_build_object('active',current_tab,'role','OWNER','query','  miLI  ','limit',2);
    seen:='{}';
    for n in 1..((cardinality(matches)+1)/2) loop
      page:=private.read_domain(host,'agreements.list',opts);
      perform pg_temp.expect(jsonb_array_length(page)=least(2,cardinality(matches)-cardinality(seen)),
        'one-day period applied before page limit');
      seen:=seen||array(select (v->>'id')::uuid from jsonb_array_elements(page) v);
      opts:=opts||jsonb_build_object('before',page#>>'{-1,updatedAt}','beforeId',page#>>'{-1,id}');
    end loop;
    perform pg_temp.expect(seen=expected and private.read_domain(host,'agreements.list',opts)='[]'::jsonb,
      'stable cursor at ties for active and historical records, no missed or repeated ids');
  end loop;
  page:=private.read_domain(host,'agreements.list',day_span||'{"active":false,"state":"DONE","role":"OWNER","query":"  miLI  "}');
  perform pg_temp.expect(jsonb_array_length(page)=1 and page#>>'{0,id}'=deals[32]::text,
    'single local day, role, status and trimmed peer search intersect before limit');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',day_span||
    '{"active":false,"state":"DONE","role":"OWNER","query":"Boris"}')='[]'::jsonb,
    'empty intersection preserves every filter');
  page:=private.read_domain(host,'agreements.list',
    '{"fromDate":"2026-10-24","toDate":"2026-10-25","active":false}');
  perform pg_temp.expect(jsonb_array_length(page)=4 and page @> jsonb_build_array(jsonb_build_object('id',deals[35])),
    'multi-day range includes both endpoints, excluding the following midnight and unknown closure');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',
    '{"fromDate":"2026-10-23","toDate":"2026-10-23","active":false}')='[]'::jsonb,
    'no matches for a different valid day');
  perform pg_temp.expect(private.read_domain(host,'agreements.list',
    '{"fromDate":"2026-10-18","toDate":"2026-10-18","active":false}')='[]'::jsonb,
    'closed agreements use end dates even when their creation dates are in range');

  -- The shorter spring day is exactly 23 hours in Serbia. Leave the session in a different zone.
  update private.agreements set agreed_at=case
    when id=deals[27] then timestamptz '2026-03-28 22:59:59.999999+00'
    when id=deals[28] then timestamptz '2026-03-28 23:00:00+00'
    when id=deals[29] then timestamptz '2026-03-29 21:59:59.999999+00'
    else timestamptz '2026-03-29 22:00:00+00' end where id=any(deals[27:30]);
  page:=private.read_domain(host,'agreements.list','{"fromDate":"2026-03-29","toDate":"2026-03-29"}');
  perform pg_temp.expect(jsonb_array_length(page)=2
    and page @> jsonb_build_array(jsonb_build_object('id',deals[28]),jsonb_build_object('id',deals[29])),
    'spring clock change and both local midnight boundaries');
  foreach bad in array array[
    '{"fromDate":"2026-10-25"}'::jsonb,
    '{"toDate":"2026-10-25"}'::jsonb,
    '{"fromDate":null,"toDate":null}'::jsonb,
    '{"fromDate":"2026-10-26","toDate":"2026-10-25"}'::jsonb,
    '{"fromDate":"2026-02-29","toDate":"2026-03-01"}'::jsonb,
    '{"fromDate":"2026-1-01","toDate":"2026-10-25"}'::jsonb,
    '{"fromDate":"2026-10-25","toDate":"2026-10-25T00:00:00Z"}'::jsonb
  ] loop
    begin
      perform private.read_domain(host,'agreements.list',bad);
      raise exception 'invalid agreement period accepted';
    exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  end loop;
  args:=jsonb_build_object('id',deals[27]);
  perform pg_temp.expect(private.read_domain(host,'agreements.get',args)
      =private.read_domain(host,'agreements.get',args||'{"fromDate":"invalid"}'),
    'unrelated read operation unchanged');
  perform private.write_domain(workers[31],'account.block',jsonb_build_object('userId',host));
  perform pg_temp.expect(private.read_domain(workers[31],'agreements.list',day_span||'{"role":"WORKER","query":"Lana"}')='[]'::jsonb
      and private.read_domain(workers[31],'agreements.list',day_span||'{"role":"WORKER","query":"zidova"}')='[]'::jsonb,
    'no name or title search through an existing restriction');
end $$;
