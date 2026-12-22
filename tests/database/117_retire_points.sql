create function pg_temp.step(actor uuid,target uuid,action text,detail text default null)
returns jsonb language sql as $$
  select private.write_domain(actor,'agreements.'||action,
    jsonb_build_object('id',target,'version',(select version from private.agreements where id=target),
      'confirm',true,'detail',detail,'shareDetail',true))
$$;
do $test$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Radnik','RS',true);
  c uuid:=pg_temp.person('Partner','RS',true); j uuid:=pg_temp.task(a,2);
  p uuid:=pg_temp.pick(a,pg_temp.apply_for(b,j)); q uuid:=pg_temp.pick(a,pg_temp.apply_for(c,j));
  d uuid:=(select draft_id from private.jobs where id=j);
  shown jsonb:=private.job_locations(j); other uuid; ticket uuid; r jsonb;
begin
  update private.job_points set private_label='Samo za učesnika' where job_id=j;
  perform pg_temp.expect(private.job_locations(j,true)#>>'{0,note}'='Ulaz u dvorištu','initial exact address');
  perform pg_temp.step(b,p,'submit');
  perform pg_temp.step(a,p,'confirm');
  perform pg_temp.expect(private.prune_locations()->>'generalized'='0'
    and (select private.agreement_view(b,g,x,true)->>'exactPlaces' is null
           from private.agreements g join private.jobs x on x.id=g.job_id where g.id=p)
    and (select private.agreement_view(c,g,x,true)#>>'{exactPlaces,0,privateLabel}'='Samo za učesnika'
           from private.agreements g join private.jobs x on x.id=g.job_id where g.id=q),'second worker still active');
  perform pg_temp.step(a,q,'propose','Promena plana.');
  perform pg_temp.step(c,q,'accept');
  perform pg_temp.expect(private.prune_locations()->>'generalized'='0'
    and (select state='CLOSED' from private.jobs where id=j)
    and private.job_locations(j,true)<>'[]','can still reopen');
  update private.jobs set state='FINISHED' where id=j;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(a,'REPORT','AGREEMENT',q,c) returning id into ticket;
  r:=private.prune_locations();
  perform pg_temp.expect(r->>'deferred'='1' and private.job_locations(j,true)<>'[]','preserve active evidence');
  update private.support_cases set status='CLOSED' where id=ticket;
  update private.jobs set point_review_at=now() where id=j;
  perform pg_temp.expect(private.prune_locations(0)->>'generalized'='0','zero batch');
  r:=private.prune_locations(1);
  perform pg_temp.expect(r->>'generalized'='1' and private.job_locations(j)=shown
    and private.job_locations(j,true)='[]'
    and (select exact_point is null and note is null and private_label is null and archived_point is not null
          from private.job_points where job_id=j)
    and (select points='[]' and point_hints='[]' and not facts?'locations' from private.drafts where id=d)
    and (select private.job_summary(a,x)->'exactPlaces'='[]' and private.job_card(a,x)->'places'=shown
          from private.jobs x where x.id=j),'public pin unchanged and exact removed from all location fields');
  perform pg_temp.expect(private.prune_locations()='{"generalized":0,"removed":0,"deferred":0}','repeat');
  other:=pg_temp.task(a);
  update private.jobs set state='CANCELLED',changed_at=now() where id=other;
  r:=private.prune_locations();
  perform pg_temp.expect(r->>'generalized'='1' and private.job_locations(other,true)='[]','cancelled listing');
  update private.jobs set changed_at=now()-interval '31 days',point_review_at=now() where id=other;
  r:=private.prune_locations();
  perform pg_temp.expect(r->>'removed'='1' and not exists(select from private.job_points where job_id=other),
    'no agreement and past thirty days');
  update private.agreements set agreed_at=now()-interval '4 years',
    submitted_at=case when id=p then now()-interval '4 years'+interval '1 day' end,
    done_at=case when id=p then now()-interval '4 years'+interval '2 days' end where id in (p,q);
  update private.agreement_events set created_at=now()-interval '4 years'+interval '3 days' where agreement_id=q;
  update private.jobs set point_review_at=now() where id=j;
  r:=private.prune_locations();
  perform pg_temp.expect(r->>'removed'='1' and private.job_locations(j)='[]','retire coarse labels after basic record');
  perform pg_temp.expect(not has_function_privilege('authenticated','private.prune_locations(integer)','execute')
    and not has_function_privilege('service_role','private.prune_locations(integer)','execute'),'only the maintenance path');
end $test$;
