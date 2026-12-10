CREATE OR REPLACE FUNCTION public.rpc_read_my_safety_report_command(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.safety_reports;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null then raise exception 'SAFETY_REPORT_INPUT_INVALID' using errcode='22023'; end if;
 select * into r from private.safety_reports where reporter_account_id=u and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',found,'authoritative',true,
  'receipt',case when r.id is not null then jsonb_build_object('reportId',r.id,'received',true,'createdAt',r.created_at,
   'clientRequestId',p_client_request_id,'idempotentReplay',true,'authoritative',true) else null end);
end;
$function$
