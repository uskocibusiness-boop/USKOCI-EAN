CREATE OR REPLACE FUNCTION public.rpc_ai_open_need_conversation_v2()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_id uuid;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  insert into public.ai_conversations(account_id,purpose,fact_schema_version)
  values(v_uid,'NEED_INTAKE','NEED_FACT_V2')
  returning id into v_id;

  return v_id;
end
$function$
