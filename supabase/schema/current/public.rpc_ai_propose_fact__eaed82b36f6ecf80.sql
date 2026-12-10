CREATE OR REPLACE FUNCTION public.rpc_ai_propose_fact(p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric DEFAULT NULL::numeric, p_evidence text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception using
    errcode = '42501',
    message = 'LEGACY_RPC_RETIRED',
    hint = 'AI proposals are written only by the service-owned interview turn command.';
end
$function$
