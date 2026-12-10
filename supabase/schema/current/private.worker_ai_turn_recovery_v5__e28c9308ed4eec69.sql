CREATE OR REPLACE FUNCTION private.worker_ai_turn_recovery_v5(aid uuid, cid uuid, request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; parent_status text; editable boolean; present boolean;
begin
 select * into s from private.worker_ai_sessions where account_id=aid and conversation_id=cid;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 select status into parent_status from public.ai_conversations where id=cid and account_id=aid and purpose='PROFILE';
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 select * into t from private.worker_ai_turns where account_id=aid and client_request_id=request_id;present:=found;
 if present and t.conversation_id is distinct from cid then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409';end if;
 editable:=parent_status='OPEN' and not private.closure_account_restricted(aid);
 return jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','accountId',aid,'conversationId',cid,'profileId',s.profile_id,
 'conversationStatus',parent_status,'clientRequestId',request_id,'turn',case when present then private.worker_ai_turn_document(t.turn_id) else null end,
 'providerDispatched',case when present then t.provider_dispatched else false end,'cancelled',case when present then t.cancelled_at is not null else false end,
 'canCancel',editable and (not present or (t.state='PROCESSING' and t.cancelled_at is null)),
 'retryAllowed',editable and not present and s.safety in('ALLOW','CLARIFY') and s.base_hash=private.worker_ai_source_hash(aid)
 and not exists(select 1 from private.worker_ai_turns x where x.conversation_id=cid and x.state='PROCESSING'),'authoritative',true);
end $function$
