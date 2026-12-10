-- WI-34 F-144/F-373: the settings screen and the DEV auto-enrollment wrote the two notification sets (REQUESTER, WORKER) one after
-- the other, each in its own transaction; a failure between them left one set changed and the other not. This adds ONE call that
-- writes both sets (or only the one that changed) in a single transaction: either both writes stand or neither does.
-- It reuses the existing rpc_set_notification_preferences for each set (same validation, owner check, revision and replay rule),
-- in a fixed order (REQUESTER, then WORKER), so its advisory locks are always taken in the same order.
-- Old APKs keep calling rpc_set_notification_preferences, which is unchanged.
-- R10: no sealed body or table changes; a new public function only.
-- STATUS: APPLIED on DEV 2026-12-06 (ledger 432->433, migration 20261206112938); rolled-back readback: pair 3->4 both; stale second set left the first unwritten; worker-only write; anon no EXECUTE; R10 schema digest unchanged.
do $pre$
begin
  if private.data_export_policy_binding() is not null or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null or private.retention_execution_binding() is not null
  or private.retention_ai_source_ready() then raise exception 'WI34_PREFLIGHT_GATES_OPEN'; end if;
  if to_regprocedure('public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)') is not null
  then raise exception 'WI34_PREFLIGHT_UNEXPECTED_STATE'; end if;
  if (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)'))
       is distinct from 'd07d80e3c9f689482fb2edf6b95587b4'
  or (select proacl::text from pg_proc where oid=to_regprocedure('public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)'))
       is distinct from '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  then raise exception 'WI34_PREFLIGHT_SINGLE_WRITER_DRIFT'; end if;
end $pre$;

create function public.rpc_set_notification_preferences_pair_v1(
  p_expected_user_id uuid,
  p_requester_settings jsonb, p_requester_revision bigint,
  p_worker_settings jsonb, p_worker_revision bigint)
returns jsonb language plpgsql security invoker set search_path = '' as $function$
declare
  v_requester jsonb; v_worker jsonb;
begin
  -- A set that is not written comes as (null, null); one half of a pair is invalid, and so is a call that writes nothing.
  if (p_requester_settings is null) <> (p_requester_revision is null)
  or (p_worker_settings is null) <> (p_worker_revision is null)
  or (p_requester_settings is null and p_worker_settings is null) then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  if p_requester_settings is not null then
    v_requester := public.rpc_set_notification_preferences(p_expected_user_id, 'REQUESTER', p_requester_settings, p_requester_revision);
  end if;
  if p_worker_settings is not null then
    v_worker := public.rpc_set_notification_preferences(p_expected_user_id, 'WORKER', p_worker_settings, p_worker_revision);
  end if;
  return jsonb_build_object('REQUESTER', v_requester, 'WORKER', v_worker);
end
$function$;
revoke all on function public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint) from public, anon;
grant execute on function public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint) to authenticated, service_role;

do $post$
declare v_acl text := (select proacl::text from pg_proc
  where oid=to_regprocedure('public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)'));
begin
  if v_acl is distinct from '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)'))
       is distinct from 'd07d80e3c9f689482fb2edf6b95587b4'
  or private.retention_ai_source_ready() then raise exception 'WI34_POSTFLIGHT_MISMATCH: %', v_acl; end if;
end $post$;
