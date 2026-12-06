-- Rollback of wi11_anon_execute_revoke_20261206.sql: restores the exact preimage ACL.
grant execute on function public.rpc_delete_abandoned_intake_conversation(uuid) to public, anon;
grant execute on function public.my_cloud_profile_bundle() to public, anon;
