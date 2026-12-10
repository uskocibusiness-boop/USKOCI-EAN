CREATE OR REPLACE FUNCTION public.rpc_ai_dispatch_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;
begin
 if p_account_id is null or p_conversation_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or t.conversation_id<>c.id or t.attempt_id is distinct from p_attempt_id
 or t.state<>'PROCESSING' or t.cancelled_at is not null or t.provider_dispatched or c.status<>'OPEN'
 or t.lease_expires_at<=clock_timestamp() or t.context_hash is distinct from (private.ai_need_turn_context(c.id)->>'sha256') then return false;end if;
 update private.ai_need_turn_commands set provider_dispatched=true,updated_at=clock_timestamp()
 where account_id=p_account_id and client_request_id=p_client_request_id;
 return true;
end $function$
