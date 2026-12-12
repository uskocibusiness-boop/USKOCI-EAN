-- AI-007: use the current fit already computed by dispatch_candidates_v2.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE dispatch_single_fit_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
 private.closure_erasure_program_digest_v5() erasure_digest,
 private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.dispatch_cheap_candidate_admitted(uuid,uuid)'::regprocedure)
    IS DISTINCT FROM '3108a17a81b2239d4ca855a552cceaf1'
 THEN RAISE EXCEPTION 'DISPATCH_SINGLE_FIT_PREFLIGHT_FAILED'; END IF;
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
      -- The caller has already computed match_detail for this exact pair; its
      -- dispatchEligible bit includes the canonical fit and fixed calendar.
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
$function$;
DO $postflight$
BEGIN
 IF EXISTS(SELECT 1 FROM dispatch_single_fit_r10_before b WHERE
   b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
   OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
   OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
 THEN RAISE EXCEPTION 'DISPATCH_SINGLE_FIT_R10_CHANGED'; END IF;
END $postflight$;
COMMIT;
SELECT jsonb_build_object('status','DISPATCH_SINGLE_FIT_PASS',
 'bodyMd5',(SELECT md5(prosrc) FROM pg_proc WHERE oid='private.dispatch_cheap_candidate_admitted(uuid,uuid)'::regprocedure),
 'secondFit',(SELECT position('worker_need_match_v1' in prosrc)>0 FROM pg_proc
  WHERE oid='private.dispatch_cheap_candidate_admitted(uuid,uuid)'::regprocedure));
