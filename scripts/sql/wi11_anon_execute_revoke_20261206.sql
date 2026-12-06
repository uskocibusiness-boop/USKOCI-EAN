-- WI-11 (matrica EXECUTE po ulozi), 06.12.2026: two public functions were executable by PUBLIC and anon.
-- Both already refuse/return nothing without auth.uid(); this only removes the needless anon/PUBLIC grant
-- (defense in depth). authenticated and service_role keep EXECUTE. No body, owner or R10 digest changes.
-- STATUS: APPLIED on DEV 2026-12-06 (ledger 429->430, migration 20261206092410). R10 digests unchanged.
do $pre$
declare want text := '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}';
begin
  if (select proacl::text from pg_proc where oid='public.rpc_delete_abandoned_intake_conversation(uuid)'::regprocedure) is distinct from want
  or (select proacl::text from pg_proc where oid='public.my_cloud_profile_bundle()'::regprocedure) is distinct from want then
    raise exception 'WI11_PREFLIGHT_ACL_MISMATCH';
  end if;
end $pre$;

revoke execute on function public.rpc_delete_abandoned_intake_conversation(uuid) from public, anon;
revoke execute on function public.my_cloud_profile_bundle() from public, anon;

do $post$
declare want text := '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}';
begin
  if (select proacl::text from pg_proc where oid='public.rpc_delete_abandoned_intake_conversation(uuid)'::regprocedure) is distinct from want
  or (select proacl::text from pg_proc where oid='public.my_cloud_profile_bundle()'::regprocedure) is distinct from want
  or has_function_privilege('anon','public.rpc_delete_abandoned_intake_conversation(uuid)','execute')
  or has_function_privilege('anon','public.my_cloud_profile_bundle()','execute')
  or not has_function_privilege('authenticated','public.rpc_delete_abandoned_intake_conversation(uuid)','execute') then
    raise exception 'WI11_POSTFLIGHT_ACL_MISMATCH';
  end if;
end $post$;
