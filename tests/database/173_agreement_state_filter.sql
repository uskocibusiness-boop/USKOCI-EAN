-- Shared fixture, rollback only. Exercise the existing read path with real
-- selections and transitions. Newer non-matches must not consume a page.
do $$
declare
  actor uuid:=pg_temp.person('Lana','RS',true);
  other_owner uuid:=pg_temp.person('Milica');
  outsider uuid:=pg_temp.person('Posmatrač');
  task uuid:=pg_temp.task(actor,11);
  worker uuid; deal uuid; other_deal uuid;
  matches uuid[]:='{}'; expected uuid[]; seen uuid[]:='{}';
  options jsonb:='{"active":true,"role":"OWNER","state":"AWAITING","query":"  miLI  ","limit":2}';
  page jsonb; args jsonb; wanted text;
begin
  for i in 1..11 loop
    worker:=pg_temp.person(case when i=6 then 'Boris' else 'Milica' end,'RS',true);
    deal:=pg_temp.pick(actor,pg_temp.apply_for(worker,task));
    args:=jsonb_build_object('id',deal,'version',1,'confirm',true,'detail','Dogovorena promena');
    if i<=5 then matches:=array_append(matches,deal); end if;
    if i<=6 or i=10 then
      perform private.write_domain(worker,'agreements.submit',args);
      if i=10 then perform private.write_domain(actor,'agreements.confirm',args||'{"version":2}'); end if;
    elsif i=8 then perform private.write_domain(actor,'agreements.object',args);
    elsif i=9 then perform private.write_domain(worker,'agreements.propose',args);
    elsif i=11 then perform private.write_domain(worker,'agreements.cancel',args);
    end if;
  end loop;
  other_deal:=pg_temp.pick(other_owner,pg_temp.apply_for(actor,pg_temp.task(other_owner)));
  perform private.write_domain(actor,'agreements.submit',jsonb_build_object('id',other_deal,'version',1,'confirm',true));

  -- Two tied groups with a tie spanning page one and two.
  update private.agreements set updated_at=case when id=any(matches[1:3]) then now()-interval '1 minute'
    else now()-interval '2 minutes' end where id=any(matches);
  select array_agg(id order by updated_at desc,id desc) into expected from private.agreements where id=any(matches);
  for n in 1..3 loop
    page:=private.read_domain(actor,'agreements.list',options);
    perform pg_temp.expect(jsonb_array_length(page)=case when n=3 then 1 else 2 end,'state before page size');
    seen:=seen||array(select (v->>'id')::uuid from jsonb_array_elements(page) v);
    options:=options||jsonb_build_object('before',page#>>'{-1,updatedAt}','beforeId',page#>>'{-1,id}');
  end loop;
  perform pg_temp.expect(seen=expected and private.read_domain(actor,'agreements.list',options)='[]'::jsonb,
    'ordered state and role and peer search across pages, no skipped or repeated ids');
  perform pg_temp.expect(private.read_domain(actor,'agreements.list',
    '{"role":"WORKER","state":"AWAITING","query":"zidova"}')#>>'{0,id}'=other_deal::text,'worker and title');
  perform pg_temp.expect(jsonb_array_length(private.read_domain(actor,'agreements.list','{}'))=10 and
    jsonb_array_length(private.read_domain(actor,'agreements.list','{"active":false}'))=2,'unfiltered lists');
  foreach wanted in array array['ACTIVE','PROBLEM','CANCEL_PENDING','DONE','CANCELLED'] loop
    page:=private.read_domain(actor,'agreements.list',jsonb_build_object('state',wanted,'role','OWNER',
      'active',wanted not in ('DONE','CANCELLED')));
    perform pg_temp.expect(jsonb_array_length(page)=1 and page#>>'{0,state}'=wanted,'exact state '||wanted);
  end loop;
  perform pg_temp.expect(private.read_domain(actor,'agreements.list','{"state":"DONE"}')='[]'::jsonb and
    private.read_domain(actor,'agreements.list','{"active":false,"state":"ACTIVE"}')='[]'::jsonb and
    private.read_domain(actor,'agreements.list','{"state":"UNKNOWN"}')='[]'::jsonb,'incompatible or unknown state');
  args:=jsonb_build_object('taskId',task,'state','CANCELLED');
  perform pg_temp.expect(private.read_domain(actor,'agreements.list',args)#>>'{0,id}'=deal::text,
    'owner task scope still includes ended agreements');
  perform pg_temp.expect(private.read_domain(outsider,'agreements.list','{"state":"AWAITING"}')='[]'::jsonb,
    'no unrelated agreements');
  begin
    perform private.read_domain(worker,'agreements.list',args);
    raise exception 'worker cannot request the owner task list';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform private.write_domain(actor,'account.block',jsonb_build_object('userId',other_owner));
  perform pg_temp.expect(private.read_domain(actor,'agreements.list',
    '{"state":"AWAITING","role":"WORKER","query":"mili"}')='[]'::jsonb and
    private.read_domain(actor,'agreements.list',
    '{"state":"AWAITING","role":"WORKER","query":"zidova"}')='[]'::jsonb,'no search by hidden peer or title');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.read_agreements(uuid,text,jsonb)','EXECUTE')),'no direct RPC grants');
end $$;
