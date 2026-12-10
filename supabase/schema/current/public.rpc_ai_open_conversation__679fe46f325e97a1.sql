CREATE OR REPLACE FUNCTION public.rpc_ai_open_conversation(p_purpose text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare uid uuid := auth.uid(); v_id uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_purpose not in ('NEED_INTAKE','APPLICATION','PROFILE') then
    raise exception 'BAD_PURPOSE' using errcode = 'P0001'; end if;
  insert into public.ai_conversations (account_id, purpose) values (uid, p_purpose) returning id into v_id;
  return v_id;
end;
$function$
