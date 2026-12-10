CREATE OR REPLACE FUNCTION public.rpc_ai_open_need_conversation_owned_v2(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid();cid uuid;replayed boolean:=false;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||actor::text,0));
 select conversation_id into cid from private.ai_need_open_commands where account_id=actor and client_request_id=p_client_request_id;
 if found then
  replayed:=true;
  if not exists(select 1 from public.ai_conversations where id=cid and account_id=actor and purpose='NEED_INTAKE' and fact_schema_version='NEED_FACT_V2')
  then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 else
  if (select count(*) from private.ai_need_open_commands where account_id=actor and created_at>clock_timestamp()-interval '1 minute')>=6
  then raise exception 'AI_RATE_LIMITED' using errcode='P0001';end if;
  cid:=public.rpc_ai_open_need_conversation_v2();
  insert into private.ai_need_open_commands(account_id,client_request_id,conversation_id) values(actor,p_client_request_id,cid);
 end if;
 return jsonb_build_object('conversationId',cid,'clientRequestId',p_client_request_id,'authoritative',true,'idempotentReplay',replayed);
end $function$
