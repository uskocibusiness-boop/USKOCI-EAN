SET check_function_bodies = off;
SET ROLE postgres;
CREATE SCHEMA rls_private AUTHORIZATION postgres;
GRANT USAGE ON SCHEMA rls_private TO authenticated;
CREATE OR REPLACE FUNCTION rls_private.need_participant_can_read(p_need_id uuid)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
  select auth.uid() is not null
     and (
       exists (
         select 1
           from public.agreements a
          where a.need_id = p_need_id
            and a.worker_account_id = auth.uid()
            and a.status in ('CONFIRMED', 'COMPLETED')
       )
       or exists (
         select 1
           from public.need_selections s
          where s.need_id = p_need_id
            and s.worker_account_id = auth.uid()
            and s.status = 'SELECTED'
       )
     );
$function$;
CREATE OR REPLACE FUNCTION rls_private.p6_discovery_test_world_accounts()
 RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(array_agg(l.account_id order by l.account_id),array[]::uuid[])
  from private.account_lineage_v5 l
  where private.account_visibility_world(l.account_id)='TEST'
$function$;
CREATE OR REPLACE FUNCTION rls_private.viewer_block_counterparties()
 RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
  -- Accounts in an ACTIVE block with the caller, in either direction (private.safety_pair_blocked semantics).
  -- Used only inside RLS as an InitPlan; the caller sees rows disappear, never a reason.
  select coalesce(array_agg(distinct x.other order by x.other), array[]::uuid[])
  from (
    select b.blocked_account_id as other from private.account_blocks b
     where b.active and b.blocker_account_id = auth.uid()
    union all
    select b.blocker_account_id from private.account_blocks b
     where b.active and b.blocked_account_id = auth.uid()
  ) x
  $function$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA rls_private FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA rls_private TO authenticated;
