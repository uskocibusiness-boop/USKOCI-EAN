CREATE OR REPLACE FUNCTION private.ai_location_turn_document(aid uuid, cid uuid, rid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare normal jsonb;binding jsonb;
begin
 normal:=private.ai_need_turn_status(aid,cid,rid);
 select receipt->'location' into binding from private.ai_need_turn_commands
 where account_id=aid and conversation_id=cid and client_request_id=rid and state='SUCCEEDED';
 return jsonb_build_object('turn',normal,'location',binding);
end $function$
