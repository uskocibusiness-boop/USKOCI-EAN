CREATE OR REPLACE FUNCTION public.rpc_ru4b_answer_preselection_question(p_question_id uuid, p_answer_text text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_q private.preselection_qa_questions%rowtype;
  v_need public.needs%rowtype;
  v_text text:=btrim(coalesce(p_answer_text,''));
  v_floor text;
  v_fp text;
  v_materiality text;
  v_semantic text;
  v_existing private.preselection_qa_commands%rowtype;
  v_version integer;
  v_result jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='P0001'; end if;
  if p_request_id is null then raise exception 'REQUEST_ID_REQUIRED' using errcode='P0001'; end if;
  if v_text='' then raise exception 'ANSWER_REQUIRED' using errcode='P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text || E'\n' || p_request_id::text,4413));
  v_semantic:=encode(extensions.digest(convert_to(jsonb_build_object(
    'command','RU4B_ANSWER','questionId',p_question_id,'answer',v_text
  )::text,'UTF8'),'sha256'),'hex');
  select * into v_existing from private.preselection_qa_commands where actor_account_id=v_uid and request_id=p_request_id;
  if found then
    if v_existing.command_type<>'ANSWER' or v_existing.semantic_hash<>v_semantic then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='P0001'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;
  select * into v_q from private.preselection_qa_questions where id=p_question_id for update;
  if not found then raise exception 'QUESTION_NOT_FOUND' using errcode='P0001'; end if;
  if v_q.status in ('IGNORED','REPORTED') then raise exception 'QUESTION_NOT_ANSWERABLE' using errcode='P0001'; end if;
  select * into v_need from public.needs where id=v_q.need_id for share;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0001'; end if;
  if v_need.requester_account_id<>v_uid then raise exception 'NOT_NEED_OWNER' using errcode='P0001'; end if;
  if v_need.revision<>v_q.need_revision then raise exception 'QUESTION_STALE_AFTER_NEED_REVISION' using errcode='P0001'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_PUBLIC' using errcode='P0001'; end if;
  perform private.ru4b_assert_block_authority_ready(v_q.asker_account_id,v_uid);
  perform private.ru4b_assert_numeric_policy_v5(v_uid,'ANSWER',v_q.need_id,v_q.need_revision,v_q.id,v_text);
  v_floor:=private.ru4b_public_floor_reason(v_text);
  if v_floor is not null then raise exception '%',v_floor using errcode='P0001'; end if;
  v_fp:=private.ru4b_content_fingerprint('ANSWER',v_q.need_id,v_q.need_revision,v_q.id,v_text);
  v_materiality:=private.ru4b_exact_materiality(v_q.id,v_q.need_id,v_q.need_revision,v_fp);
  if v_materiality is null then raise exception 'RU4B_MATERIALITY_NOT_READY' using errcode='P0001'; end if;
  if v_materiality='MATERIAL' then raise exception 'RU4B_MATERIAL_REQUIRES_RU4_EDIT' using errcode='P0001'; end if;
  if not private.ru4b_has_exact_policy_allow('ANSWER',v_q.need_id,v_q.need_revision,v_q.id,v_fp) then
    raise exception 'PRESELECTION_QA_POLICY_NOT_READY' using errcode='P0001';
  end if;
  select coalesce(max(answer_version),0)+1 into v_version from private.preselection_qa_answer_versions where question_id=v_q.id;
  insert into private.preselection_qa_answer_versions(question_id,answer_version,answer_text,answer_fingerprint,answered_by_account_id)
  values(v_q.id,v_version,v_text,v_fp,v_uid);
  update private.preselection_qa_questions
    set status='ANSWERED_PUBLIC',answered_at=statement_timestamp(),updated_at=statement_timestamp()
    where id=v_q.id;
  perform private.emit_event(
    v_q.asker_account_id,'WORKER','CLARIFICATION_ANSWERED','CLARIFICATION',v_q.id,v_version,
    'Odgovor na pitanje','Naručilac je odgovorio na Vaše pitanje.',
    'ru4b:clarification:'||v_q.id::text||':answer:'||v_version::text,'NORMAL',
    jsonb_build_object('needId',v_q.need_id,'needRevision',v_q.need_revision,'questionId',v_q.id,'answerVersion',v_version),null
  );
  v_result:=jsonb_build_object('ok',true,'questionId',v_q.id,'status','ANSWERED_PUBLIC','answerVersion',v_version,'edited',v_version>1,'idempotentReplay',false);
  insert into private.preselection_qa_commands(actor_account_id,request_id,command_type,semantic_hash,result)
  values(v_uid,p_request_id,'ANSWER',v_semantic,v_result);
  return v_result;
end;
$function$
