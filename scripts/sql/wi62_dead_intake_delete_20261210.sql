-- WI-62 (Dopuna 7 t.1, Dopuna 9 t.22): rpc_delete_abandoned_intake_conversation deletes from public.need_facts_v2, a table that
-- no longer exists, so every call fails; no app or Edge caller has ever used it (git history). The live way to leave an
-- unpublished conversation is rpc_ai_abandon_need_conversation_v2. The R01 anon refusal now targets that live function.
begin;
do $g$ begin
  if md5(pg_get_functiondef('public.rpc_delete_abandoned_intake_conversation(uuid)'::regprocedure)) is distinct from '7dbde5135f188385a767b379ee51d1ba'
    or to_regclass('public.need_facts_v2') is not null then raise exception 'WI62_DEAD_INTAKE_PREIMAGE_CHANGED'; end if;
end $g$;
drop function public.rpc_delete_abandoned_intake_conversation(uuid);
commit;
