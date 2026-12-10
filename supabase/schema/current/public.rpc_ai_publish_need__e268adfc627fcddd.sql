CREATE OR REPLACE FUNCTION public.rpc_ai_publish_need(p_conversation_id uuid, p_profile_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_account_id uuid := auth.uid();
begin
  if v_account_id is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  raise exception 'PACKAGE_4_NOT_READY'
    using
      errcode = 'P0001',
      detail = 'AI publish is fail-closed during PRE-P4 integrity repair.',
      hint = 'Use the canonical non-AI Need flow until human review and safety validation are implemented.';
end;
$function$
