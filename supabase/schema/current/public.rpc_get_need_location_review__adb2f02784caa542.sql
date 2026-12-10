CREATE OR REPLACE FUNCTION public.rpc_get_need_location_review(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if not exists(select 1 from public.ai_conversations where id=p_conversation_id and account_id=auth.uid()
    and purpose='NEED_INTAKE' and fact_schema_version='NEED_FACT_V2') then
    raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501';
  end if;
  return private.need_location_review_document(p_conversation_id);
end;
$function$
