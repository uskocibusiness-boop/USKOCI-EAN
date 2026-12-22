do $test$
declare
  a uuid:=pg_temp.person('Prvi'); b uuid:=pg_temp.person('Drugi');
  pending uuid:=pg_temp.person('Treći'); current_user_id uuid:=pg_temp.person('Četvrti');
  end_at timestamptz:=((now() at time zone 'UTC')-interval '3 years') at time zone 'UTC';
  ticket uuid; r jsonb;
begin
  if extract(month from now() at time zone 'UTC')=2 and extract(day from now() at time zone 'UTC')=29 then
    -- There was no such UTC date three years ago.
    end_at:=end_at-interval '1 day';
  end if;
  update private.acceptances set agreed_at=end_at-interval '2 years'
     where user_id in (a,b,pending,current_user_id);
  insert into private.acceptance_proofs(user_id,market,language,terms_version,privacy_version,
       terms_digest,privacy_digest,adult_confirmed,terms_accepted,privacy_notified_at,recorded_at)
    select user_id,market,language,terms_version,privacy_version,repeat('a',64),repeat('b',64),
       true,true,agreed_at,agreed_at from private.acceptances where user_id in (a,b);
  insert into private.support_cases(owner_id,topic) values(a,'PRIVACY') returning id into ticket;
  update private.accounts set status='REMOVED' where id in (a,b);
  update private.accounts set status='CLOSING' where id=pending;
  insert into private.account_closures(user_id,requested_at,scrubbed_at,completed_at)
    values (a,end_at-interval '2 days',end_at-interval '1 day',end_at),
           (b,end_at-interval '2 days',end_at-interval '1 day',case when private.rs_year_after(private.rs_year_after(private.rs_year_after(end_at)))=now() then end_at+interval '1 microsecond' else end_at+interval '3 days' end),
           (pending,end_at-interval '2 days',end_at-interval '1 day',null);
  perform pg_temp.expect(private.prune_acceptances(0)->>'deferred'='0','zero batch');
  r:=private.prune_acceptances();
  perform pg_temp.expect(r->>'deferred'='1' and r->>'acceptances'='0','active dispute protected');
  update private.support_cases set status='CLOSED' where id=ticket;
  update private.account_closures set terms_review_at=now() where user_id in (a,b);
  r:=private.prune_acceptances();
  perform pg_temp.expect(r->>'acceptances'='1' and r->>'deferred'='1'
    and not exists(select from private.acceptances where user_id=a)
    and not exists(select from private.acceptance_proofs where user_id=a)
    and (select count(*)=3 from private.acceptances where user_id in (b,pending,current_user_id))
    and exists(select from private.acceptance_proofs where user_id=b)
    and exists(select from private.acceptance_history(current_user_id)),
    'only fully removed account at the deadline');
  perform pg_temp.expect(private.prune_acceptances()='{"acceptances":0,"deferred":0}','no repeat');
  perform pg_temp.expect(not has_function_privilege('authenticated','private.prune_acceptances(integer)','execute')
    and not has_function_privilege('service_role','private.prune_acceptances(integer)','execute'),'private function');
end $test$;
