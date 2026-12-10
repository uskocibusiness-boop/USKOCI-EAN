CREATE OR REPLACE FUNCTION public.rpc_submit_safety_report(p_target_account_id uuid, p_need_id uuid, p_agreement_id uuid, p_category text, p_reason text, p_narrative text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.safety_reports; h text;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_target_account_id is null or p_target_account_id=u or p_client_request_id is null or p_category is null
 or p_category not in('HARASSMENT','FRAUD','UNSAFE_WORK','DISCRIMINATION','OTHER')
 or p_reason is null or length(btrim(p_reason)) not between 1 and 200 or octet_length(p_reason)>800
 or p_narrative is null or length(p_narrative)>2000 or octet_length(p_narrative)>8000 then raise exception 'SAFETY_REPORT_INPUT_INVALID' using errcode='22023'; end if;
 h:=encode(extensions.digest(jsonb_build_object('target',p_target_account_id,'need',p_need_id,'agreement',p_agreement_id,
 'category',p_category,'reason',btrim(p_reason),'narrative',btrim(p_narrative))::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended('uskoci:report:'||u::text||':'||p_client_request_id::text,8318));
 select * into r from private.safety_reports where reporter_account_id=u and client_request_id=p_client_request_id;
 if found then
  if r.input_hash<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  return jsonb_build_object('reportId',r.id,'clientRequestId',p_client_request_id,'received',true,'createdAt',r.created_at,'idempotentReplay',true,'authoritative',true);
 end if;
 if not private.safety_report_context_allowed(u,p_target_account_id,p_need_id,p_agreement_id) then raise exception 'SAFETY_CONTEXT_NOT_AVAILABLE' using errcode='42501'; end if;
 insert into private.safety_reports(reporter_account_id,target_account_id,need_id,agreement_id,category,reason,narrative,client_request_id,input_hash)
 values(u,p_target_account_id,p_need_id,p_agreement_id,p_category,btrim(p_reason),btrim(p_narrative),p_client_request_id,h) returning * into r;
 perform private.audit_marketplace(u,'SAFETY_REPORT_RECEIVED','SAFETY_REPORT',r.id,1,'{}');
 return jsonb_build_object('reportId',r.id,'clientRequestId',p_client_request_id,'received',true,'createdAt',r.created_at,'idempotentReplay',false,'authoritative',true);
end;
$function$
