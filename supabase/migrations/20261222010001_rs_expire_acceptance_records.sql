-- The three-year period starts at completed removal, not the initial
-- request, the most recent sign-in, or an individual document version.
alter table private.account_closures add column terms_review_at timestamptz;
create index rs_terms_due on private.account_closures
  (coalesce(terms_review_at,private.rs_year_after(private.rs_year_after(private.rs_year_after(completed_at)))),id)
  where completed_at is not null and terms_review_at is distinct from 'infinity'::timestamptz;

create function private.prune_acceptances(batch_size integer default 10) returns jsonb
language plpgsql set search_path='' set lock_timeout='50ms' as $$
declare
  cap integer:=greatest(0,least(coalesce(batch_size,0),40)); q private.account_closures;
  removed int:=0; deferred int:=0; changed int;
begin
  for q in select x.* from private.account_closures x
      join private.accounts a on a.id=x.user_id and a.market='RS' and a.status='REMOVED'
      where x.completed_at is not null and x.terms_review_at is distinct from 'infinity'::timestamptz
      and coalesce(x.terms_review_at,private.rs_year_after(private.rs_year_after(private.rs_year_after(x.completed_at))))
         <=transaction_timestamp()
      order by coalesce(x.terms_review_at,private.rs_year_after(private.rs_year_after(private.rs_year_after(x.completed_at)))),x.id
      limit cap for update of x skip locked
  loop
    begin
      -- A postponed check cannot shorten the period, including on leap years.
      if not pg_try_advisory_xact_lock(hashtextextended(q.user_id::text,477))
        or q.completed_at<q.requested_at or q.completed_at<q.scrubbed_at
        or private.rs_year_after(private.rs_year_after(private.rs_year_after(q.completed_at)))>transaction_timestamp()
        or private.awaiting_review(q.user_id) or private.rs_evidence('PERSON',q.user_id)
        or exists(select from private.acceptances a where a.user_id=q.user_id and a.market='RS'
          and a.agreed_at>q.completed_at)
        or exists(select from private.acceptance_proofs p where p.user_id=q.user_id and p.market='RS'
          and (p.recorded_at>q.completed_at or p.privacy_notified_at>q.completed_at))
      then
        update private.account_closures set terms_review_at=transaction_timestamp()+interval '24 hours' where id=q.id;
        deferred:=deferred+1;
        continue;
      end if;
      -- The composite key cascades only to this user's corresponding proof.
      delete from private.acceptances where user_id=q.user_id and market='RS';
      get diagnostics changed=row_count;
      update private.account_closures set terms_review_at='infinity' where id=q.id;
      removed:=removed+changed;
    exception when lock_not_available then
      update private.account_closures set terms_review_at=transaction_timestamp()+interval '1 minute' where id=q.id;
      deferred:=deferred+1;
    end;
  end loop;
  return jsonb_build_object('acceptances',removed,'deferred',deferred);
end $$;
revoke all on function private.prune_acceptances(integer) from public,anon,authenticated,service_role;
