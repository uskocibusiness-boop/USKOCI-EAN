CREATE OR REPLACE FUNCTION public.rpc_get_need_publication_context(p_need_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  return private.need_publication_context(p_need_id,p_expected_revision,auth.uid());
end;
$function$
