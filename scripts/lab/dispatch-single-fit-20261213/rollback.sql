-- Restore the prior second-fit predicate after rolling back no-ranking first.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.dispatch_cheap_candidate_admitted(uuid,uuid)'::regprocedure)
    IS DISTINCT FROM '92a09f6489432f5bf80b53ab00ec9ca8'
 THEN RAISE EXCEPTION 'DISPATCH_SINGLE_FIT_ROLLBACK_PREFLIGHT_FAILED'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1
    from public.needs n
    join public.app_profiles p on p.id = pid
    left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
    where n.id = nid
      and p.kind = 'WORKER'
      and p.profile_status = 'ACTIVE'
      and coalesce(pref.proactive_notifications, true) = true
      -- Factual original membership now owns the publication boundary. A later
      -- current recheck cannot veto a worker merely because the RPC's earlier
      -- statement_timestamp preceded activation before the actual witness.
      and exists(select 1 from private.dispatch_publication_members_v1 m
       where m.need_id=n.id and m.worker_account_id=p.account_id and m.worker_profile_id=p.id)
      -- Final withdrawal is account/task scoped, not publication revision scoped.
      and (select r.status from public.marketplace_responses r
          where r.need_id = n.id and r.worker_account_id = p.account_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) is distinct from 'WITHDRAWN'
      -- F20: a committed active or accepted offer already expresses interest in this
      -- exact publication. Account identity (not a possibly replaced profile)
      -- owns the suppression; Discovery/manual application stay unchanged.
      and not exists (
        select 1 from public.marketplace_responses r
        where r.need_id = n.id
          and r.worker_account_id = p.account_id
          and r.submitted_against_need_revision = n.revision
          and r.response_kind = 'OFFER'
          and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
      -- MATCH-V1 (owner 2026-10-07): the ONE shared "Odgovara mi" rule: kind of work + area + time and the existing
      -- hard exceptions (own task, other world, identity, exclusions). Tools, vehicles, experience and the
      -- minimum fee are no longer conditions; licenses were retired by WPP01. The rule takes the ROW columns, never
      -- the bare parameters: a parameter-only call is a one-time filter that would run before the status filter above,
      -- for every draft or suspended profile the candidate loop visits.
      and private.worker_need_match_v1(n.id, p.id)
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
$function$;
COMMIT;
