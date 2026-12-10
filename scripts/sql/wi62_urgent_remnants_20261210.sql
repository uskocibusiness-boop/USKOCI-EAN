-- WI-62 (Dopuna 10 t.37): HITNO was retired by the owner. Two client RPCs that only answer URGENT_FEATURE_RETIRED (no app caller since
-- a7cab7ed, 19.11.2026; the current APK a3203da5 is later), the uncalled decision function and its policy row are removed.
-- The needs.urgent guard trigger stays (no path may set urgent=true).
begin;
do $g$ begin if md5(pg_get_functiondef('public.rpc_urgent_activation_preview(uuid)'::regprocedure)) is distinct from '99395912d06e84e3b8166f281535c197' then raise exception 'UR_PREIMAGE_CHANGED'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('public.rpc_activate_urgent(uuid,integer)'::regprocedure)) is distinct from 'b4d44e541cde0c6dcb8ab1691d6c7b50' then raise exception 'UR_PREIMAGE_CHANGED'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.urgent_activation_decision(uuid,uuid,timestamp with time zone)'::regprocedure)) is distinct from '89ec4ed0a2ec282b18c2e8bef1bf1d83' then raise exception 'UR_PREIMAGE_CHANGED'; end if; end $g$;
drop function public.rpc_urgent_activation_preview(uuid);
drop function public.rpc_activate_urgent(uuid,integer);
drop function private.urgent_activation_decision(uuid,uuid,timestamp with time zone);
delete from private.marketplace_config where key='urgent_activation_policy';
commit;
