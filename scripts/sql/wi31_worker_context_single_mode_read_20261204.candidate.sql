-- STATUS: SOURCE candidate, NOT applied. Blocked on the R10 re-seal: this body is sealed by private.closure_erasure_program_digest_v5
-- (md5(prosrc)) and private.retention_ai_source_ready() holds the approved digest literal. Apply only inside the R10 re-seal package.
-- Expected post md5 d45bbf5aa2ab75a399e4839ae998ad91 (the R10 re-seal must record this source md5)
-- WI-31: the Worker AI context read computed private.worker_ai_service_mode_context_v1 twice per call (~91 ms each on DEV,
-- 9 real conversations); the context is read at claim, at completion and by the R06 prepared-input owner. Compute it once and
-- pass the same value to the provider-capacity context. Same STABLE snapshot, same checks, same order, same output.
do $preflight$
begin
  if md5(pg_get_functiondef('public.rpc_read_worker_ai_context_service(uuid,uuid)'::regprocedure)) <> '94b1cd81c5fcf1775638f2c3f0ea4aa7' then
    raise exception 'WI31_PREIMAGE_DRIFT';
  end if;
end
$preflight$;
CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_context_service(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare doc jsonb; v_mode jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if not exists(select 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id)
 then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 doc:=private.worker_ai_document(p_conversation_id);
 if doc is null or doc->>'status'<>'OPEN' or doc->>'safety' in ('BLOCK','REVIEW') or doc->'stale'='true'::jsonb then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- One service-mode context per read; the capacity context receives exactly the same value.
 v_mode:=private.worker_ai_service_mode_context_v1(p_account_id,p_conversation_id);
 -- Keep owned history intact. Only the exact USER message attached by a new
 -- claim and subsequently cancelled before dispatch is excluded from provider
 -- context. Legacy rows have no fabricated timestamp-based association.
 return jsonb_set(doc-array['review','saved'],'{messages}',coalesce((
  select jsonb_agg(m.value order by m.ordinality) from jsonb_array_elements(doc->'messages') with ordinality m(value,ordinality)
  where not exists(select 1 from private.worker_ai_turns t where t.account_id=p_account_id and t.conversation_id=p_conversation_id
   and t.cancelled_at is not null and t.user_message_id=(m.value->>'id')::uuid)), '[]'::jsonb)) || jsonb_build_object('serviceModeContext',
   v_mode) || jsonb_build_object('providerCapacityContext',private.worker_provider_capacity_context_v1(p_account_id,p_conversation_id,v_mode));
end $function$;
