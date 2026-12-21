-- Reused plans must still see the current role, status, row and privacy
-- choice. Exercise enough calls to pass PostgreSQL's generic plan threshold.
do $$
declare
  a uuid:=pg_temp.person('Prvi autor');
  b uuid:=pg_temp.person('Drugi autor');
  worker uuid:=pg_temp.person('Čitalac','RS',true);
  job uuid:=pg_temp.task(a);
  first_card jsonb;
  point jsonb;
  stranger uuid:=gen_random_uuid();
begin
  for round in 1..10 loop
    perform pg_temp.expect(private.person(a)->>'name'='Prvi autor'
      and private.person(b)->>'name'='Drugi autor','fresh name per id');
    perform pg_temp.expect(private.person(stranger) is null and private.job_locations(stranger)='[]'::jsonb,
      'no value from prior cards for an unknown id');

    select private.job_card(worker,j) into first_card from private.jobs j where j.id=job;
    point:=private.job_locations(job,true)->0;
    perform pg_temp.expect(point->>'note'='Ulaz u dvorištu'
      and first_card#>>'{owner,name}'='Prvi autor'
      and first_card->'places'=private.job_locations(job)
      and not ((first_card#>'{places,0}') ?| array['note','privateLabel']),
      'exact locations never change the public projection');
    perform pg_temp.expect(private.job_locations(job,false)=first_card->'places',
      'no reuse of a participant flag');
  end loop;
  update private.accounts set display_name='Izmenjeno ime' where id=a;
  perform pg_temp.expect(private.person(a)->>'name'='Izmenjeno ime','fresh after edit');
  update private.accounts set status='SUSPENDED' where id=a;
  perform pg_temp.expect(private.person(a)='{"name":null,"id":null,"avatarId":null,"reviews":0,"rating":null}'::jsonb
    and private.person(b)->>'name'='Drugi autor','hidden peer cannot be recovered from a prior result');
  perform pg_temp.expect((select private.job_card(worker,j)->'places'='[]'::jsonb
    from private.jobs j where j.id=job),'suspended owner hides location');
  update private.accounts set status='ACTIVE' where id=a;
  perform pg_temp.expect(private.person(a)->>'name'='Izmenjeno ime','reinstated peer is visible again');
end $$;
