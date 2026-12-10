CREATE OR REPLACE FUNCTION public.rpc_ai_cancel_need_turn_v2(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c public.ai_conversations;t private.ai_need_turn_commands;
begin
 if a is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(a);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||a::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=a for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=a and client_request_id=p_client_request_id for update;
 if found and t.conversation_id<>c.id then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 if t.cancelled_at is not null then return public.rpc_ai_recover_need_turn_v2(c.id,p_client_request_id);end if;
 if c.status<>'OPEN' or t.state='SUCCEEDED' or (t.provider_dispatched and t.state<>'PROCESSING') then
  return public.rpc_ai_recover_need_turn_v2(c.id,p_client_request_id);end if;
 if t.turn_id is null then
  -- Tombstone a request not yet visible to readback. A delayed Edge claim sees
  -- this same account/key under the same lock and can never obtain an attempt.
  insert into private.ai_need_turn_commands(account_id,conversation_id,client_request_id,request_hash,state,cancelled_at)
  values(a,c.id,p_client_request_id,repeat('0',64),'FAILED',clock_timestamp());
 else
  update private.ai_need_turn_commands set state='FAILED',cancelled_at=clock_timestamp(),updated_at=clock_timestamp()
  where account_id=a and client_request_id=p_client_request_id;
 end if;
 return public.rpc_ai_recover_need_turn_v2(c.id,p_client_request_id);
end $function$
