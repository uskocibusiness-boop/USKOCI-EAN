CREATE OR REPLACE FUNCTION public.rpc_get_my_safety_report(p_report_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.safety_reports;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into r from private.safety_reports where id=p_report_id and reporter_account_id=auth.uid();
 if not found then raise exception 'REPORT_NOT_AVAILABLE' using errcode='42501'; end if;
 return jsonb_build_object('reportId',r.id,'received',true,'createdAt',r.created_at,'authoritative',true);
end;
$function$
