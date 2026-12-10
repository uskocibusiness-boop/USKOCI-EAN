CREATE OR REPLACE FUNCTION private.agreement_review_published_v1(p_review_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Review stars are immutable, DELETE is forbidden, and account closure keeps
 -- their rows. A later comment hide/redaction cannot undo bilateral publication.
 -- Account/profile closure, world and block gates remain in the existing readers.
 select coalesce((
  select deadline.at_time is not null and (
    statement_timestamp()>=deadline.at_time or exists(
      select 1 from private.agreement_reviews counterpart
       where counterpart.agreement_id=r.agreement_id
        and counterpart.reviewer_account_id=r.target_account_id
        and counterpart.target_account_id=r.reviewer_account_id))
  from private.agreement_reviews r
  join public.agreements a on a.id=r.agreement_id
  cross join lateral(select private.agreement_review_deadline_v1(a.id) as at_time) deadline
  where r.id=p_review_id
   and r.reviewer_account_id in(a.requester_account_id,a.worker_account_id)
   and r.target_account_id=case when r.reviewer_account_id=a.requester_account_id
     then a.worker_account_id else a.requester_account_id end
 ),false);
$function$
