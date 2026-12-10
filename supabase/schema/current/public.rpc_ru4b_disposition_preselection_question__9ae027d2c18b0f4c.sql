CREATE OR REPLACE FUNCTION public.rpc_ru4b_disposition_preselection_question(p_question_id uuid, p_action text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid(); v_q private.preselection_qa_questions%rowtype; v_need public.needs%rowtype;
  v_semantic text; v_existing private.preselection_qa_commands%rowtype; v_status text; v_result jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='P0001'; end if;
  if p_action not in ('IGNORE','REPORT') then raise exception 'RU4B_DISPOSITION_INVALID' using errcode='P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text || E'\n' || p_request_id::text,4414));
  v_semantic:=encode(extensions.digest(convert_to(jsonb_build_object('command','RU4B_DISPOSITION','questionId',p_question_id,'action',p_action)::text,'UTF8'),'sha256'),'hex');
  select * into v_existing from private.preselection_qa_commands where actor_account_id=v_uid and request_id=p_request_id;
  if found then
    if v_existing.command_type<>'DISPOSITION' or v_existing.semantic_hash<>v_semantic then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='P0001'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;
  select * into v_q from private.preselection_qa_questions where id=p_question_id for update;
  if not found then raise exception 'QUESTION_NOT_FOUND' using errcode='P0001'; end if;
  select * into v_need from public.needs where id=v_q.need_id;
  if v_need.requester_account_id<>v_uid then raise exception 'NOT_NEED_OWNER' using errcode='P0001'; end if;
  if v_q.status<>'PENDING_ANSWER' then raise exception 'QUESTION_NOT_PENDING' using errcode='P0001'; end if;
  v_status:=case when p_action='IGNORE' then 'IGNORED' else 'REPORTED' end;
  update private.preselection_qa_questions set status=v_status,updated_at=statement_timestamp(),
    ignored_at=case when p_action='IGNORE' then statement_timestamp() else ignored_at end,
    reported_at=case when p_action='REPORT' then statement_timestamp() else reported_at end
    where id=v_q.id;
  v_result:=jsonb_build_object('ok',true,'questionId',v_q.id,'status',v_status,'idempotentReplay',false);
  insert into private.preselection_qa_commands(actor_account_id,request_id,command_type,semantic_hash,result)
  values(v_uid,p_request_id,'DISPOSITION',v_semantic,v_result);
  return v_result;
end;
$function$
